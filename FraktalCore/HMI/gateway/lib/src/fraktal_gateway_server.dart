library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fraktal_cluster/fraktal_cluster.dart';
import 'package:fraktal_opcua_client/opcua_session_client.dart';

import 'gateway_cluster.dart';

const String kFraktalGatewayProtocol = 'fraktal.opcua.gateway.v1';
const int _maxRequestBytes = 256 * 1024;

/// Bounds on what browsers can make the gateway hold (H49). A panel opens
/// one socket; the cap leaves room for many viewers without letting a
/// misbehaving client exhaust the process.
const int _maxSockets = 64;

/// Requests one socket may have queued behind its own in-flight request.
/// An HMI waits for each answer, so a deep queue only comes from a client
/// that does not, and it is closed rather than buffered without limit.
const int _maxQueuedRequestsPerSocket = 32;

/// How long close() waits for one socket to say goodbye (H52).
const Duration _socketCloseTimeout = Duration(seconds: 2);
const int _maxStringValueLength = 8192;
const int _maxBatchWrites = 32;
const int _maxTargetReadPaths = 512;
const int _maxTierIndices = 20000;
final RegExp _validInstanceName = RegExp(r'^[A-Za-z0-9._-]{1,32}$');

typedef GatewayLog = void Function(String message);

/// Deployment policy for the browser-to-OPC-UA gateway.
///
/// The server is deliberately loopback-only. A remote browser reaches it
/// through a same-host reverse proxy that owns TLS and authentication. Origin
/// checks remain here as a second, application-layer boundary.
class FraktalGatewayConfig {
  final InternetAddress address;
  final int port;
  final String webSocketPath;

  /// Names this gateway process when several serve one host, one per PLC. It
  /// is a label only — the listener, the PLC session, and the write scope are
  /// still one per process — but it is the only thing that tells an operator
  /// reading `/healthz` or a log line WHICH PLC answered. Empty when a single
  /// gateway serves the host.
  final String instanceName;
  final Set<String> allowedOrigins;
  final Set<String> readRoots;
  final Set<String> writeRoots;
  final bool allowAllRootMailboxes;
  final bool allowMailboxConfigurationQueries;
  final bool initialPlcReady;

  /// An open connection does not prove that a PLC program runs: a TwinCAT
  /// router or an OPC UA server accepts it without one. With an interval, the
  /// gateway starts not ready, reads the PLC itself, and tries again at this
  /// interval while it is not ready and no browser reads. Zero disables it.
  final Duration readinessProbeInterval;
  final Duration socketPingInterval;
  final Directory? webRoot;

  /// How often a transport that can read the controller's wall clock is
  /// sampled for `/healthz` (AB §2.7). Zero disables the observation.
  final Duration controllerClockInterval;

  FraktalGatewayConfig({
    InternetAddress? address,
    this.port = 8080,
    this.webSocketPath = '/fraktal',
    this.instanceName = '',
    Set<String> allowedOrigins = const {},
    Set<String> readRoots = const {},
    Set<String> writeRoots = const {},
    this.allowAllRootMailboxes = false,
    this.allowMailboxConfigurationQueries = true,
    this.initialPlcReady = false,
    this.readinessProbeInterval = Duration.zero,
    this.socketPingInterval = const Duration(seconds: 2),
    Directory? webRoot,
    this.controllerClockInterval = const Duration(seconds: 30),
  })  : address = address ?? InternetAddress.loopbackIPv4,
        webRoot = _canonicalWebRoot(webRoot),
        allowedOrigins = Set.unmodifiable(
          allowedOrigins.map(_normalizeOrigin),
        ),
        readRoots = Set.unmodifiable(
          readRoots.map(_normalizeBrowseRoot),
        ),
        writeRoots = Set.unmodifiable(
          writeRoots.map(_normalizeBrowseRoot),
        ) {
    if (!this.address.isLoopback) {
      throw ArgumentError.value(
        this.address.address,
        'address',
        'The gateway is loopback-only. Use an authenticated TLS reverse proxy '
            'for remote browsers.',
      );
    }
    if (port < 0 || port > 65535) {
      throw RangeError.range(port, 0, 65535, 'port');
    }
    if (socketPingInterval <= Duration.zero) {
      throw ArgumentError.value(
        socketPingInterval,
        'socketPingInterval',
        'WebSocket heartbeat interval must be positive.',
      );
    }
    if (!webSocketPath.startsWith('/') ||
        webSocketPath.contains('?') ||
        webSocketPath.contains('#')) {
      throw ArgumentError.value(
        webSocketPath,
        'webSocketPath',
        'Expected an absolute path without query or fragment.',
      );
    }
    // The same charset the deployment uses for an instance folder name, so one
    // value names the folder, the log directory, and the health field.
    if (instanceName.isNotEmpty && !_validInstanceName.hasMatch(instanceName)) {
      throw ArgumentError.value(
        instanceName,
        'instanceName',
        'Expected 1-32 letters, digits, dots, underscores, or hyphens.',
      );
    }
  }

  bool acceptsOrigin(String? value) {
    if (value == null || value == 'null') return false;
    Uri origin;
    try {
      origin = Uri.parse(value);
    } on FormatException {
      return false;
    }
    if (origin.scheme != 'http' && origin.scheme != 'https') return false;
    // A browser's Origin never carries credentials (M-31): a userinfo part
    // would otherwise pass as loopback on its host alone.
    if (origin.path.isNotEmpty && origin.path != '/' ||
        origin.hasQuery ||
        origin.hasFragment ||
        origin.userInfo.isNotEmpty ||
        origin.host.isEmpty) {
      return false;
    }
    final normalized = _normalizeOrigin(value);
    if (allowedOrigins.contains(normalized)) return true;
    return _isLoopbackHost(origin.host);
  }

  bool permitsWrite(String path) {
    final parts = path.split('/');
    final mailbox = parts.lastIndexOf('HmiRequest');
    if (mailbox <= 0 || mailbox >= parts.length - 1) return false;
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      return false;
    }
    if (writeRoots.isEmpty) return allowAllRootMailboxes;
    final root = parts.take(mailbox).join('/');
    return writeRoots.contains(root);
  }

  /// Read scoping is optional because the upstream OPC UA/ADS identity remains
  /// the primary browse authorization boundary. When configured, it is exact
  /// and applies to snapshots, discovery, tier setup, and targeted reads.
  bool permitsRead(String path) {
    if (!_validBrowsePath(path)) return false;
    if (readRoots.isEmpty) return true;
    return readRoots.any(
      (root) => path == root || path.startsWith('$root/'),
    );
  }
}

/// A standalone WebSocket gateway sharing one native OPC UA session across
/// browser clients. Writes are globally serialized and are attempted once.
class FraktalGatewayServer implements ClusterStation {
  final OpcUaSessionClient _client;

  /// This gateway's part in the HMI cluster; null = none configured.
  GatewayCluster? _cluster;
  final FraktalGatewayConfig config;
  final GatewayLog _log;
  final Set<WebSocket> _sockets = {};
  final Map<WebSocket, _SocketReadProfile> _readProfiles = {};

  HttpServer? _server;
  bool _starting = false;
  Future<void> _writeTail = Future<void>.value();
  Future<void> _configurationTail = Future<void>.value();
  Future<void> _tierTail = Future<void>.value();
  final Stopwatch _clock = Stopwatch()..start();
  int _tierGeneration = 0;
  _SnapshotFlight? _snapshotFlight;
  final Map<String, int> _lastCommittedSequenceByMailbox = {};
  List<String> _discoveredPaths = const [];
  int _discoveryRevision = 0;
  bool _closing = false;

  /// Upgrades accepted against the cap but not yet in [_sockets]. Counted
  /// with them, or a burst of upgrades all pass the check before any of
  /// them is added.
  int _pendingUpgrades = 0;
  bool _plcReady;
  bool _proving = false;
  Timer? _readinessTimer;
  DateTime? _lastOpcUaSuccess;
  Object? _lastOpcUaFailure;
  Timer? _controllerClockTimer;
  bool _controllerClockSampling = false;
  ControllerClockSample? _controllerClock;
  DateTime? _controllerClockSampledAt;
  int? _loggedClockOffsetUs;
  bool _controllerClockFailing = false;

  FraktalGatewayServer(
    this._client, {
    required this.config,
    GatewayLog? log,
  })  : _plcReady = config.initialPlcReady &&
            config.readinessProbeInterval == Duration.zero,
        _log = log ?? _discardLog;

  int get port => _server?.port ?? config.port;

  Future<void> start() async {
    if (_server != null || _starting) {
      throw StateError('Gateway is already running.');
    }
    _starting = true;
    // The running guard is _server; _starting only covers the start itself, so
    // a start that fails (a port in use) may be tried again.
    try {
      // A CIP session qualifies its read schedule in its first tier update
      // (seconds on a slow controller) and runs one operation at a time. So the
      // tiers a newly connected client publishes (none slow, none excluded) are
      // installed before anyone is served: a client's first command never waits
      // behind that qualification (review Wave 6). A failure is logged as on an
      // upgrade, and the gateway still serves, not ready: an initialPlcReady
      // gateway would otherwise answer /readyz 200 over a session that failed.
      try {
        await _queueAggregateTiers();
      } on Object catch (error) {
        _log('[Fraktal/Gateway] stage=read-tier-reset-failed error=$error');
        _markOpcUaFailure(error);
      }
      // close() may run while the tiers are qualified or the port is bound. It
      // found no server then, so this start must not leave one, or a clock
      // timer on the closed client.
      if (_closing) return;
      final server = await HttpServer.bind(config.address, config.port);
      if (_closing) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.listen(
        (request) => unawaited(serveHttpRequest(request, _handleHttp, _log)),
        onError: (Object error, StackTrace stackTrace) {
          _log('[Fraktal/Gateway] stage=http-error error=$error');
        },
      );
      _log('[Fraktal/Gateway] stage=listen '
          'instance=${config.instanceName.isEmpty ? '-' : config.instanceName} '
          'address=${config.address.address} port=${server.port} '
          'path=${config.webSocketPath} '
          'webRoot=${config.webRoot?.path ?? '-'}');
      if (config.readinessProbeInterval > Duration.zero) {
        unawaited(_proveReady());
        _readinessTimer = Timer.periodic(
            config.readinessProbeInterval, (_) => unawaited(_proveReady()));
      }
      final client = _client;
      if (client is OpcUaControllerClockClient &&
          config.controllerClockInterval > Duration.zero) {
        unawaited(_sampleControllerClock(client as OpcUaControllerClockClient));
        _controllerClockTimer = Timer.periodic(
            config.controllerClockInterval,
            (_) => unawaited(
                _sampleControllerClock(client as OpcUaControllerClockClient)));
      }
    } finally {
      _starting = false;
    }
  }

  /// Starts [create]'s cluster member. Its failure is its own: the gateway
  /// goes on serving the HMI without it.
  Future<void> startCluster(
      GatewayCluster Function(ClusterStation station) create) async {
    try {
      final cluster = create(this);
      await cluster.start();
      _closing ? cluster.close() : _cluster = cluster;
    } on Object catch (error) {
      _log('[Fraktal/Cluster] stage=start-failed error=$error');
    }
  }

  Future<Map<String, Object?>> _readClusterPaths(
      bool Function(String path) wanted) async {
    final client = _client;
    if (client is! OpcUaBulkReadClient) return const {};
    await _ensureDiscovery();
    final paths = _allowedDiscoveredPaths().where(wanted).toList();
    if (paths.isEmpty) return const {};
    final values = await client.readValues(paths);
    final plain = values['protocol'] == 'fraktal.opcua.read-values.v1'
        ? decodeTargetedDataValues(values)['values']
        : values;
    return (plain as Map).cast<String, Object?>();
  }

  static final _panelRow = RegExp(r'^.+/Panels/Rows(?:/Rows)?[/\[](\d+)\]?/\w+$');

  /// Every root shows the same table; the first that names an owner is read.
  @override
  Future<PanelRegistry?> readRegistry() async {
    const owner = '/Panels/OwnerPath';
    final owners = await _readClusterPaths((path) => path.endsWith(owner));
    final base = [
      for (final MapEntry(:key, :value) in owners.entries)
        if (value is String && value.isNotEmpty)
          key.substring(0, key.length - owner.length),
    ].firstOrNull;
    if (base == null) return null;
    final values =
        await _readClusterPaths((path) => path.startsWith('$base/Panels/'));
    final prefixes = <int, String>{
      for (final path in values.keys)
        if (_panelRow.firstMatch(path) case final row?)
          int.parse(row[1]!): path.substring(0, path.lastIndexOf('/')),
    };
    final order = prefixes.keys.toList()..sort();
    return panelRegistryOf(values, base,
        (i) => i <= order.length ? prefixes[order[i - 1]] : null);
  }

  /// The controller has one session per root, and the browsers all see the
  /// same ones: what any of them may do, a browser may do.
  @override
  Future<List<ClusterSession>> readSessions() async {
    const level = '/Access/CurrentLevel', user = '/Access/CurrentUser';
    final values = await _readClusterPaths(
        (path) => path.endsWith(level) || path.endsWith(user));
    return [
      for (final MapEntry(:key, :value) in values.entries)
        if (key.endsWith(level) &&
            value is num &&
            value.isFinite &&
            value == value.truncate() &&
            value > 0 &&
            value < AccessLevel.values.length)
          (
            level: AccessLevel.values[value.toInt()],
            user: switch (values[
                '${key.substring(0, key.length - level.length)}$user']) {
              final String name => name,
              _ => '',
            },
          ),
    ];
  }

  @override
  bool get readOnly =>
      config.writeRoots.isEmpty && !config.allowAllRootMailboxes;

  /// AB §2.7: observe the controller's wall clock against the host's. Read
  /// only, never sets the clock, and says nothing about PLC readiness, which
  /// the snapshot path owns. A change of a second or more is logged.
  /// Reads the PLC once when nobody else does, so that /readyz reports what
  /// was observed. A failure keeps the gateway not ready.
  Future<void> _proveReady() async {
    if (_closing || _plcReady || _proving || _sockets.isNotEmpty) return;
    _proving = true;
    try {
      await _tierTail;
      final snapshot = (await _sharedSnapshot()).document;
      _rememberDiscovery(snapshot);
      if (_discoveredPaths.isEmpty) {
        throw const FormatException('The PLC exposed no discoverable paths.');
      }
      _seedMailboxSequences(snapshot);
      _markOpcUaSuccess();
      _log('[Fraktal/Gateway] stage=plc-ready');
    } on Object catch (error) {
      if (_closing) return;
      if (_lastOpcUaFailure == null) {
        _log('[Fraktal/Gateway] stage=plc-not-ready error=$error');
      }
      _markOpcUaFailure(error);
    } finally {
      _proving = false;
    }
  }

  Future<void> _sampleControllerClock(OpcUaControllerClockClient client) async {
    if (_closing || _controllerClockSampling) return;
    _controllerClockSampling = true;
    try {
      final sample = await client.readControllerClock();
      if (sample == null || _closing) return;
      _controllerClock = sample;
      _controllerClockSampledAt = DateTime.now().toUtc();
      _controllerClockFailing = false;
      final logged = _loggedClockOffsetUs;
      if (logged == null || (sample.offsetUs - logged).abs() >= 1000000) {
        _loggedClockOffsetUs = sample.offsetUs;
        _log('[Fraktal/Gateway] stage=controller-clock '
            'offsetMs=${(sample.offsetUs / 1000).round()} '
            'roundTripMs=${(sample.roundTripUs / 1000).round()}');
      }
    } on Object catch (error) {
      if (!_controllerClockFailing) {
        _controllerClockFailing = true;
        _log('[Fraktal/Gateway] stage=controller-clock-failed error=$error');
      }
    } finally {
      _controllerClockSampling = false;
    }
  }

  Future<void> _handleHttp(HttpRequest request) async {
    if (request.method == 'GET' &&
        const {'/healthz', '/livez', '/readyz'}.contains(request.uri.path)) {
      final isLiveness = request.uri.path == '/livez';
      final isReadiness = request.uri.path == '/readyz';
      final ready = !_closing && _plcReady;
      if (isReadiness && !ready) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'protocol': kFraktalGatewayProtocol,
        if (config.instanceName.isNotEmpty) 'instance': config.instanceName,
        'status': _closing
            ? 'stopping'
            : isLiveness
                ? 'live'
                : ready
                    ? 'ready'
                    : 'degraded',
        'plcReady': _plcReady,
        // Configured mutation policy; PLC readiness is reported separately.
        // QUERY_CONFIG may fetch a read-only page without enabling commands.
        'writeAccess': {
          'enabled':
              config.writeRoots.isNotEmpty || config.allowAllRootMailboxes,
          'roots': config.writeRoots.toList()..sort(),
          'allRootMailboxes':
              config.writeRoots.isEmpty && config.allowAllRootMailboxes,
        },
        if (_lastOpcUaSuccess != null)
          'lastOpcUaSuccess': _lastOpcUaSuccess!.toUtc().toIso8601String(),
        if (_lastOpcUaFailure != null)
          'lastOpcUaFailure': _lastOpcUaFailure.toString(),
        // Read-only observation; never a claim of synchronized time (AB §2.7).
        if (_controllerClock != null)
          'controllerClock': {
            'offsetMs': (_controllerClock!.offsetUs / 1000).round(),
            'roundTripMs': (_controllerClock!.roundTripUs / 1000).round(),
            'sampledAt': _controllerClockSampledAt!.toIso8601String(),
          },
      }));
      await request.response.close();
      return;
    }

    final cluster = _cluster;
    if (cluster != null && cluster.owns(request.uri)) {
      return cluster.handle(request, acceptsOrigin: config.acceptsOrigin);
    }

    if (request.uri.path != config.webSocketPath ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      if (config.webRoot != null &&
          request.uri.path != config.webSocketPath &&
          (request.method == 'GET' || request.method == 'HEAD')) {
        await _serveWebAsset(request, config.webRoot!);
        return;
      }
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    // No new socket while stopping, and none past the cap (H49, H52).
    if (_closing || _sockets.length + _pendingUpgrades >= _maxSockets) {
      _log('[Fraktal/Gateway] stage=upgrade-refused '
          'reason=${_closing ? 'stopping' : 'socket-limit'}');
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }

    final origin = request.headers.value('origin');
    if (!config.acceptsOrigin(origin)) {
      _log('[Fraktal/Gateway] stage=upgrade-refused reason=origin');
      request.response.statusCode = HttpStatus.forbidden;
      request.response.write('WebSocket origin is not allowed.');
      await request.response.close();
      return;
    }

    _pendingUpgrades++;
    try {
      final WebSocket socket;
      try {
        socket = await WebSocketTransformer.upgrade(request);
      } finally {
        _pendingUpgrades--;
      }
      if (_closing || _sockets.length >= _maxSockets) {
        // close() began while the upgrade ran and will not see this socket,
        // or the cap was reached meanwhile.
        await _closeSocket(socket, WebSocketStatus.goingAway);
        return;
      }
      socket.pingInterval = config.socketPingInterval;
      _sockets.add(socket);
      _readProfiles[socket] = _SocketReadProfile();
      unawaited(_queueAggregateTiers().then(
        (_) {},
        onError: (Object error, StackTrace stackTrace) {
          _log('[Fraktal/Gateway] stage=read-tier-reset-failed error=$error');
        },
      ));
      _serveSocket(socket);
    } on Object catch (error) {
      _log('[Fraktal/Gateway] stage=upgrade-failed error=$error');
    }
  }

  Future<void> _serveWebAsset(HttpRequest request, Directory root) async {
    File? asset;
    try {
      asset = _resolveWebAsset(root, request.uri);
    } on FormatException {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }
    if (asset == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    request.response.headers
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('Referrer-Policy', 'no-referrer')
      ..set('X-Frame-Options', 'DENY')
      ..set(
        HttpHeaders.cacheControlHeader,
        asset.uri.pathSegments.last == 'index.html'
            ? 'no-cache'
            : 'public, max-age=3600',
      )
      ..contentType = _webContentType(asset.path);
    final length = await asset.length();
    request.response.contentLength = length;
    if (request.method == 'GET') {
      await request.response.addStream(asset.openRead());
    }
    await request.response.close();
  }

  void _serveSocket(WebSocket socket) {
    Future<void> requestTail = Future<void>.value();
    var queued = 0;
    socket.listen(
      (message) {
        final receivedUs = _clock.elapsedMicroseconds;
        if (queued >= _maxQueuedRequestsPerSocket) {
          // A client that does not wait for answers is not an HMI (H49).
          if (queued == _maxQueuedRequestsPerSocket) {
            queued++;
            _log('[Fraktal/Gateway] stage=socket-refused reason=queue-limit');
            _sendError(socket, null, 'Too many requests are queued.');
            unawaited(_closeSocket(socket, WebSocketStatus.policyViolation));
          }
          return;
        }
        queued++;
        final incoming = _decodeRequest(message);
        final configuration =
            incoming.value?['protocol'] == kFraktalGatewayProtocol &&
                incoming.value?['method'] == 'readConfigurationPage';
        // Configuration reads may span many bounded upstream operations.
        // Keep one service owner, but do not hold this socket's cyclic/control
        // queue behind the entire page. Prior control requests still fence it.
        final prior = requestTail;
        final ready =
            configuration ? _configurationTail.then((_) => prior) : prior;
        final operation = ready
            .then((_) => _handleMessage(socket, incoming, receivedUs))
            .onError((Object error, StackTrace stackTrace) {
          _log('[Fraktal/Gateway] stage=request-error error=$error');
        }).whenComplete(() {
          if (queued <= _maxQueuedRequestsPerSocket) queued--;
        });
        if (configuration) {
          _configurationTail = operation;
        } else {
          requestTail = operation;
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        _log('[Fraktal/Gateway] stage=socket-error error=$error');
      },
      onDone: () {
        _sockets.remove(socket);
        _readProfiles.remove(socket);
        unawaited(_queueAggregateTiers().then(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            _log(
                '[Fraktal/Gateway] stage=read-tier-update-failed error=$error');
          },
        ));
        _log('[Fraktal/Gateway] stage=socket-closed '
            'code=${socket.closeCode} reason=${socket.closeReason ?? '-'}');
      },
      cancelOnError: true,
    );
  }

  Future<void> _handleMessage(
      WebSocket socket, _IncomingRequest incoming, int receivedUs) async {
    if (_closing) {
      _sendError(socket, null, 'Gateway is stopping.');
      return;
    }
    final error = incoming.error;
    if (error != null) {
      _sendError(socket, null, error);
      if (incoming.tooLarge) {
        await socket.close(WebSocketStatus.messageTooBig, 'Request too large');
      }
      return;
    }
    final request = incoming.value!;
    final id = request['id'];
    if (id is! int || id < 0 || id > 0x7fffffff) {
      _sendError(socket, null, 'Request id must be a non-negative integer.');
      return;
    }
    if (request['protocol'] != kFraktalGatewayProtocol) {
      _sendError(socket, id, 'Unsupported gateway protocol.');
      return;
    }
    final parameters = request['params'];
    if (parameters is! Map) {
      _sendError(socket, id, 'Request params must be an object.');
      return;
    }

    switch (request['method']) {
      case 'snapshot':
        await _snapshot(socket, id, receivedUs);
      case 'discoverPaths':
        await _discoverPaths(socket, id);
      case 'setReadTiers':
        await _setReadTiers(
          socket,
          id,
          Map<Object?, Object?>.from(parameters),
        );
      case 'readValues':
        await _readValues(
          socket,
          id,
          Map<Object?, Object?>.from(parameters),
        );
      case 'readConfigurationPage':
        await _readConfigurationPage(
            socket, id, Map<Object?, Object?>.from(parameters));
      case 'write':
        await _write(socket, id, Map<Object?, Object?>.from(parameters));
      case 'writeBatch':
        await _writeBatch(socket, id, Map<Object?, Object?>.from(parameters));
      default:
        _sendError(socket, id, 'Unsupported gateway method.');
    }
  }

  Future<void> _snapshot(WebSocket socket, int id, int receivedUs) async {
    try {
      Future<void> tiers;
      do {
        tiers = _tierTail;
        await tiers;
      } while (!identical(tiers, _tierTail));
      final acquired = await _sharedSnapshot();
      var snapshot = acquired.document;
      final boundary = acquired.earliestSourceBoundaryUs;
      if (boundary != null) {
        // Only the portion before the proven source boundary that overlaps
        // THIS request is server processing. A late joiner must not inherit
        // another caller's earlier processing interval. Leaf ages never move.
        final processingMs = (boundary - receivedUs) / 1000;
        snapshot = {
          ...snapshot,
          'responseProcessingMs': processingMs > 0 ? processingMs : 0,
        };
      }
      _rememberDiscovery(snapshot);
      _markOpcUaSuccess();
      _seedMailboxSequences(snapshot);
      _sendResult(socket, id, _projectSnapshot(snapshot, socket));
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'OPC UA snapshot failed: $error');
    }
  }

  Future<_AcquiredSnapshot> _sharedSnapshot() {
    final active = _snapshotFlight;
    if (active != null && active.generation == _tierGeneration) {
      return active.acquisition;
    }
    final next = _SnapshotFlight(_tierGeneration, _acquireSnapshot());
    _snapshotFlight = next;
    void clear() {
      if (identical(_snapshotFlight, next)) _snapshotFlight = null;
    }

    unawaited(next.acquisition.then<void>((_) => clear(),
        onError: (Object _, StackTrace __) => clear()));
    return next.acquisition;
  }

  Future<_AcquiredSnapshot> _acquireSnapshot() async {
    final startedUs = _clock.elapsedMicroseconds;
    final document = await _client.snapshot();
    validateCompleteOpcUaSnapshot(document);
    final processing = document['responseProcessingMs'];
    // Native processing starts no earlier than this call. This lower bound
    // on the native age boundary keeps any upstream delivery delay as transit.
    final boundary = processing is num && processing.isFinite && processing >= 0
        ? startedUs + processing * 1000
        : null;
    return _AcquiredSnapshot(document, boundary);
  }

  Future<void> _readConfigurationPage(
      WebSocket socket, int id, Map<Object?, Object?> parameters) async {
    final root = parameters['root'], model = parameters['model'];
    if (parameters.keys.toSet().difference({'root', 'model'}).isNotEmpty ||
        root is! String ||
        root.isEmpty ||
        model is! int ||
        model < 0 ||
        model > 0x7fffffff) {
      _sendError(socket, id, 'Invalid configuration root or model.');
      return;
    }
    // Enforce deployment scope before discovery or a potentially costly read.
    if (!config.permitsRead('$root/HmiResponse/ConfigPage')) {
      _sendError(
          socket, id, 'Configuration page is outside the readable Unit scope.');
      return;
    }
    if (_client is! OpcUaReadOnlyConfigurationClient) {
      _sendResult(socket, id, null);
      return;
    }
    try {
      await _ensureDiscovery();
    } on Object catch (error) {
      // Discovery that fails, with a FormatException too (a snapshot that
      // exposes no paths), is the PLC's failure, not this request's: it
      // degrades readiness (Wave 6).
      _markOpcUaFailure(error);
      _sendError(socket, id, 'Configuration page read failed: $error');
      return;
    }
    if (!_discoveredPaths.contains('$root/HmiResponse/AckSequence')) {
      _sendError(socket, id, 'Configuration root is not a discovered Unit.');
      return;
    }
    final Object? page;
    try {
      page = await (_client as OpcUaReadOnlyConfigurationClient)
          .readConfigurationPage(root, model);
    } on FormatException catch (error) {
      // The request's own refusal (a page the published data cannot
      // assemble): the PLC answered, so readiness stays as it was (H-28).
      _sendError(
          socket, id, 'Configuration page read refused: ${error.message}');
      return;
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'Configuration page read failed: $error');
      return;
    }
    _markOpcUaSuccess();
    _sendResult(socket, id, page);
  }

  Future<void> _discoverPaths(WebSocket socket, int id) async {
    try {
      await _ensureDiscovery();
      final allowed = _allowedDiscoveredPaths();
      _sendResult(socket, id, {
        'revision': _discoveryRevision,
        'nodeCount': allowed.length,
        'paths': allowed,
      });
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'OPC UA discovery failed: $error');
    }
  }

  Future<void> _setReadTiers(
    WebSocket socket,
    int id,
    Map<Object?, Object?> parameters,
  ) async {
    if (!await _discovered(socket, id, 'OPC UA tier configuration failed')) {
      return;
    }
    try {
      final revision = parameters['revision'];
      if (revision != _discoveryRevision) {
        throw const FormatException(
          'Discovery revision is stale; discover paths again.',
        );
      }
      final allowed = _allowedDiscoveredPaths();
      final slow = _validatePathIndices(parameters['slow'], allowed.length);
      final excluded =
          _validatePathIndices(parameters['excluded'], allowed.length);
      if (slow.any(excluded.contains)) {
        throw const FormatException(
          'A browse path cannot be both slow and excluded.',
        );
      }
      final profile = _readProfiles[socket];
      if (profile == null) {
        throw const FormatException('WebSocket read profile is unavailable.');
      }
      // The profile feeds the aggregate tiers, so it is applied for the
      // upstream update and put back if that fails (M49).
      final previous = (
        configured: profile.configured,
        slow: profile.slowPaths,
        excluded: profile.excludedPaths,
      );
      profile
        ..configured = true
        ..slowPaths = {for (final index in slow) allowed[index]}
        ..excludedPaths = {for (final index in excluded) allowed[index]};
      try {
        await _queueAggregateTiers(
          refreshSlow: parameters['refreshSlow'] == true,
        );
      } on Object {
        // Only into the discovery the previous tiers belong to: after a
        // rediscovery they name paths that may no longer exist, and the
        // rediscovery has already reset the profile.
        if (_discoveryRevision == revision) {
          profile
            ..configured = previous.configured
            ..slowPaths = previous.slow
            ..excludedPaths = previous.excluded;
          // A client that is not atomic may have applied part of the
          // update (slow paths set, excluded paths refused): push the
          // rolled-back aggregate again so the PLC matches the profiles.
          unawaited(_queueAggregateTiers().then(
            (_) {},
            onError: (Object error, StackTrace stackTrace) {
              _log('[Fraktal/Gateway] stage=read-tier-resync-failed '
                  'error=$error');
            },
          ));
        }
        rethrow;
      }
      _markOpcUaSuccess();
      _sendResult(socket, id, true);
    } on FormatException catch (error) {
      _sendError(socket, id, error.message);
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'OPC UA tier configuration failed: $error');
    }
  }

  Future<void> _readValues(
    WebSocket socket,
    int id,
    Map<Object?, Object?> parameters,
  ) async {
    if (!await _discovered(socket, id, 'OPC UA targeted read failed')) return;
    try {
      if (parameters['revision'] != _discoveryRevision) {
        throw const FormatException(
          'Discovery revision is stale; discover paths again.',
        );
      }
      final allowed = _allowedDiscoveredPaths();
      final indices = _validatePathIndices(
        parameters['indices'],
        allowed.length,
        maximum: _maxTargetReadPaths,
        requireNonEmpty: true,
      );
      final bulk = _client;
      if (bulk is! OpcUaBulkReadClient) {
        throw const FormatException(
          'The configured PLC transport does not support targeted reads.',
        );
      }
      final paths = [for (final index in indices) allowed[index]];
      // H-30: a client that asks for each value's quality and age receives
      // them, from the session's own DataValue read where it has one. Without
      // the flag it receives plain values, even from a session whose plain
      // read is already the envelope: its keys are not browse paths.
      final Object? result;
      if (parameters['includeDataValues'] == true) {
        final envelope = bulk is OpcUaDataValueReadClient
            ? await (bulk as OpcUaDataValueReadClient).readDataValues(paths)
            : decodeTargetedDataValues(await bulk.readValues(paths));
        result = {
          'protocol': 'fraktal.opcua.read-values.v1',
          'values': envelope['values'],
          'dataValues': envelope['dataValues'],
        };
      } else {
        final values = await bulk.readValues(paths);
        result = values['protocol'] == 'fraktal.opcua.read-values.v1'
            ? decodeTargetedDataValues(values)['values']
            : values;
      }
      _markOpcUaSuccess();
      _sendResult(socket, id, result);
    } on FormatException catch (error) {
      _sendError(socket, id, error.message);
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'OPC UA targeted read failed: $error');
    }
  }

  /// Discovers the PLC's paths for a request, or answers it with discovery's
  /// failure. Discovery that fails, with a FormatException too (a snapshot
  /// that exposes no paths), is the PLC's failure, not the request's: it
  /// degrades readiness (review Wave 6), as for a configuration page.
  Future<bool> _discovered(WebSocket socket, int id, String failure) async {
    try {
      await _ensureDiscovery();
      return true;
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id,
          error is FormatException ? error.message : '$failure: $error');
      return false;
    }
  }

  Future<void> _ensureDiscovery() async {
    if (_discoveredPaths.isNotEmpty) return;
    await _tierTail;
    final discovery = _client;
    if (discovery is OpcUaPathDiscoveryClient) {
      _rememberDiscovery({
        'paths': await discovery.discoverPaths(),
      });
      if (_discoveredPaths.isNotEmpty) return;
    }
    final snapshot = await _client.snapshot();
    validateCompleteOpcUaSnapshot(snapshot);
    _rememberDiscovery(snapshot);
    _seedMailboxSequences(snapshot);
    // A snapshot without paths is discovery's failure (_discovered): it is no
    // success to stamp on /healthz first.
    if (_discoveredPaths.isEmpty) {
      throw const FormatException(
        'The PLC snapshot did not expose any discoverable browse paths.',
      );
    }
    _markOpcUaSuccess();
  }

  void _rememberDiscovery(Map<String, Object?> snapshot) {
    final rawPaths = snapshot['paths'];
    final candidate = <String>[];
    if (rawPaths is List && rawPaths.isNotEmpty) {
      for (final path in rawPaths) {
        final text = '$path';
        if (_validBrowsePath(text)) candidate.add(text);
      }
    } else if (_discoveredPaths.isEmpty) {
      final values = snapshot['values'];
      if (values is Map) {
        for (final path in values.keys) {
          final text = '$path';
          if (_validBrowsePath(text)) candidate.add(text);
        }
      }
    }
    if (candidate.isEmpty) return;
    final unique = candidate.toSet().toList(growable: false);
    if (_sameStrings(unique, _discoveredPaths)) return;
    _discoveredPaths = unique;
    _discoveryRevision = (_discoveryRevision + 1) & 0x7fffffff;
    if (_discoveryRevision == 0) _discoveryRevision = 1;
    for (final profile in _readProfiles.values) {
      profile
        ..configured = false
        ..slowPaths = profile.slowPaths.intersection(unique.toSet())
        ..excludedPaths = profile.excludedPaths.intersection(unique.toSet());
    }
    _log('[Fraktal/Gateway] stage=discovery '
        'revision=$_discoveryRevision paths=${unique.length}');
    unawaited(_queueAggregateTiers().then(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        _log('[Fraktal/Gateway] stage=read-tier-reset-failed error=$error');
      },
    ));
  }

  List<String> _allowedDiscoveredPaths() => [
        for (final path in _discoveredPaths)
          if (config.permitsRead(path)) path,
      ];

  Map<String, Object?> _projectSnapshot(
    Map<String, Object?> snapshot,
    WebSocket socket,
  ) {
    final allowed = _allowedDiscoveredPaths();
    final allowedSet = allowed.toSet();
    Map<String, Object?> filter(Object? raw) {
      if (raw is! Map) return const {};
      return {
        for (final entry in raw.entries)
          if (entry.key is String && allowedSet.contains(entry.key))
            entry.key as String: entry.value,
      };
    }

    final profile = _readProfiles[socket];
    return <String, Object?>{
      ...snapshot,
      'configurationContainersUseHeartbeat':
          _client is OpcUaConfigurationReadPolicyClient &&
              (_client as OpcUaConfigurationReadPolicyClient)
                  .configurationContainersUseHeartbeat,
      'discoveryRevision': _discoveryRevision,
      'nodeCount': allowed.length,
      'truncated': false,
      // The repository needs the full contract only until it has installed a
      // tier profile. Thereafter an empty list avoids retransmitting thousands
      // of static path strings on every cyclic snapshot.
      'paths': profile?.configured == true ? const <String>[] : allowed,
      'values': filter(snapshot['values']),
      if (snapshot.containsKey('dataValues'))
        'dataValues': filter(snapshot['dataValues']),
    };
  }

  Future<void> _queueAggregateTiers({bool refreshSlow = false}) {
    // Nothing more goes upstream once stopping: close() is about to close
    // the client this would use.
    if (_closing) return Future<void>.value();
    final operation = _tierTail.then((_) async {
      if (_closing) return;
      // The profiles are read when this update runs, not when it was
      // queued: an earlier update that failed and rolled its profile back
      // must not leave a later one pushing tiers computed before it.
      final profiles = _readProfiles.values.toList(growable: false);
      final excluded = _profileIntersection(
        profiles,
        (profile) => profile.excludedPaths,
      );
      // A consumer that excludes a path adds no refresh demand. A slow
      // reader therefore remains slow when another tab excludes that path;
      // only an actual fast reader may promote it. All-excluded paths stay
      // excluded.
      final slow = _profileIntersection(
        profiles,
        (profile) => {...profile.slowPaths, ...profile.excludedPaths},
      ).difference(excluded);
      final client = _client;
      if (client is OpcUaReadTierBatchClient &&
          (client as OpcUaReadTierBatchClient).readTiersAreAtomic) {
        await (client as OpcUaReadTierBatchClient).setReadTiers(slow, excluded);
      } else {
        await client.setSlowPaths(slow);
        await client.setExcludedPaths(excluded);
      }
      if (refreshSlow) await _client.refreshSlowPaths();
      _tierGeneration++;
      _log('[Fraktal/Gateway] stage=read-tiers '
          'clients=${profiles.length} slow=${slow.length} '
          'onDemand=${excluded.length} refreshSlow=$refreshSlow');
    });
    _tierTail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  Future<void> _write(
    WebSocket socket,
    int id,
    Map<Object?, Object?> parameters,
  ) async {
    _ValidatedWrite write;
    try {
      write = _validateWrite(parameters);
    } on FormatException catch (error) {
      _sendError(socket, id, error.message);
      return;
    }
    if (!config.permitsWrite(write.path)) {
      _refuseScope(socket, id, write.path,
          'Write path is outside the allowed HmiRequest scope.');
      return;
    }
    if (write.path.endsWith('/HmiRequest/Sequence')) {
      _sendError(
        socket,
        id,
        'Sequence is a commit field and requires writeBatch.',
      );
      return;
    }

    try {
      final accepted = await _enqueueWrite(write);
      if (!accepted) {
        _sendError(socket, id, 'OPC UA server refused the write.');
        return;
      }
      _markOpcUaSuccess();
      _sendResult(socket, id, true);
    } on FormatException catch (error) {
      // The session refused this request's input (H-28), as the read paths
      // already report: the PLC link is not what failed.
      _sendError(socket, id, error.message);
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'OPC UA write failed: $error');
    }
  }

  Future<void> _writeBatch(
    WebSocket socket,
    int id,
    Map<Object?, Object?> parameters,
  ) async {
    _ValidatedBatch batch;
    try {
      batch = _validateBatch(parameters);
    } on FormatException catch (error) {
      _sendError(socket, id, error.message);
      return;
    }
    final query =
        config.allowMailboxConfigurationQueries && _isConfigQuery(batch);
    if (query) {
      // D5: a page query is a read operation. It may use the mailbox in a
      // viewer, but only for a discovered, readable Unit's response page.
      if (!await _discovered(socket, id, 'OPC UA discovery failed')) return;
      final root = batch.mailbox.substring(
        0,
        batch.mailbox.length - '/HmiRequest'.length,
      );
      if (!config.permitsRead('$root/HmiResponse/ConfigPage') ||
          !_discoveredPaths.contains('$root/HmiResponse/AckSequence')) {
        _sendError(socket, id,
            'Configuration query is outside the readable Unit scope.');
        return;
      }
    } else if (batch.writes.any((write) => !config.permitsWrite(write.path))) {
      _refuseScope(socket, id, batch.mailbox,
          'A write path is outside the allowed HmiRequest scope.');
      return;
    }

    try {
      final accepted = await _enqueueBatch(batch);
      if (!accepted) {
        _sendResult(socket, id, false);
        return;
      }
      _markOpcUaSuccess();
      _sendResult(socket, id, true);
    } on FormatException catch (error) {
      _sendError(socket, id, error.message);
    } on Object catch (error) {
      _markOpcUaFailure(error);
      _sendError(socket, id, 'OPC UA write batch failed: $error');
    }
  }

  Future<bool> _enqueueWrite(_ValidatedWrite write) {
    final operation = _writeTail.then(
      (_) => _client.write(write.path, write.type, write.value),
    );
    _writeTail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  Future<bool> _enqueueBatch(_ValidatedBatch batch) {
    final operation = _writeTail.then((_) async {
      final previous = _lastCommittedSequenceByMailbox[batch.mailbox];
      final distance =
          previous == null ? null : (batch.sequence - previous) & 0xffffffff;
      if (distance != null && (distance == 0 || distance >= 0x80000000)) {
        _log('[Fraktal/Gateway] stage=write-refused reason=sequence '
            'mailbox=${batch.mailbox} after=$previous '
            'received=${batch.sequence}');
        return false;
      }
      // Reserve before I/O: interrupted arguments and ambiguous commits are
      // never replayed. A fresh request may skip burned sequence numbers.
      _lastCommittedSequenceByMailbox[batch.mailbox] = batch.sequence;
      final accepted = await _client.writeBatch(
        batch.writes
            .map((write) => OpcUaWrite(write.path, write.type, write.value))
            .toList(growable: false),
      );
      return accepted;
    });
    _writeTail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  void _seedMailboxSequences(Map<String, Object?> snapshot) {
    final values = snapshot['values'];
    if (values is! Map) return;
    for (final entry in values.entries) {
      final path = entry.key;
      final value = entry.value;
      if (path is String &&
          path.endsWith('/HmiRequest/Sequence') &&
          value is int &&
          value >= 0 &&
          value <= 0xffffffff) {
        final mailbox = path.substring(0, path.length - '/Sequence'.length);
        // Zero is an ordinary wrapped/lagging value, never proof of a new
        // program. Restart the gateway after download. Trusted observations
        // may advance the guard, but cannot regress a reserved request.
        final known =
            _lastCommittedSequenceByMailbox.putIfAbsent(mailbox, () => value);
        final distance = (value - known) & 0xffffffff;
        if (distance > 0 && distance < 0x80000000) {
          _lastCommittedSequenceByMailbox[mailbox] = value;
        }
      }
    }
  }

  void _markOpcUaSuccess() {
    _plcReady = true;
    _lastOpcUaSuccess = DateTime.now();
    _lastOpcUaFailure = null;
  }

  void _markOpcUaFailure(Object error) {
    _plcReady = false;
    _lastOpcUaFailure = error;
  }

  void _sendResult(WebSocket socket, int id, Object? result) {
    socket.add(jsonEncode({'id': id, 'ok': true, 'result': result}));
  }

  void _sendError(WebSocket socket, int? id, String error, {String? code}) {
    socket.add(jsonEncode(
        {'id': id, 'ok': false, 'error': error, if (code != null) 'code': code}));
  }

  /// A request the write-root scope refuses never reaches the PLC. Name it to
  /// the client (`code`) and in the log, so a read-only viewer is not mistaken
  /// for a transport fault.
  void _refuseScope(WebSocket socket, int? id, String path, String error) {
    final mailbox = path.lastIndexOf('/HmiRequest');
    final root = mailbox > 0 ? path.substring(0, mailbox) : path;
    _log('[Fraktal/Gateway] stage=write-refused reason=scope root=$root');
    _sendError(socket, id, error, code: 'writeScope');
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    _readinessTimer?.cancel();
    _controllerClockTimer?.cancel();
    _cluster?.close();
    final server = _server;
    _server = null;
    final sockets = List<WebSocket>.from(_sockets);
    _sockets.clear();
    try {
      // Inside the try: a listener that fails to close must still let the
      // PLC session close below.
      try {
        if (server != null) await server.close(force: true);
      } on Object catch (error) {
        _log('[Fraktal/Gateway] stage=listener-close-failed error=$error');
      }
      // One socket that hangs or throws must not keep the PLC session open
      // (H52).
      await Future.wait(
        sockets.map((socket) => _closeSocket(socket, WebSocketStatus.goingAway)),
      );
      // Every queue that may still use the client finishes first.
      await _settled(_writeTail);
      await _settled(_tierTail);
      await _settled(_configurationTail);
      final flight = _snapshotFlight;
      if (flight != null) await _settled(flight.acquisition);
    } finally {
      await _client.close();
      _log('[Fraktal/Gateway] stage=stopped');
    }
  }

  Future<void> _closeSocket(WebSocket socket, int code) async {
    try {
      await socket.close(code).timeout(_socketCloseTimeout);
    } on Object catch (error) {
      _log('[Fraktal/Gateway] stage=socket-close-failed error=$error');
    }
  }

  static Future<void> _settled(Future<Object?> work) =>
      work.then((_) {}, onError: (Object _, StackTrace __) {});
}

class _ValidatedWrite {
  final String path;
  final OpcUaWriteType type;
  final Object value;

  const _ValidatedWrite(this.path, this.type, this.value);
}

typedef _IncomingRequest = ({
  Map<Object?, Object?>? value,
  String? error,
  bool tooLarge,
});

_IncomingRequest _decodeRequest(Object? message) {
  if (message is! String) {
    return (
      value: null,
      error: 'Binary requests are not supported.',
      tooLarge: false
    );
  }
  // A string longer than the limit in code units is longer in bytes too, so
  // the common oversized frame is refused without encoding it (H49). Only a
  // string that could be over the limit once encoded is measured.
  if (message.length > _maxRequestBytes ||
      (message.length * 3 > _maxRequestBytes &&
          utf8.encode(message).length > _maxRequestBytes)) {
    return (
      value: null,
      error: 'Request exceeds the 256 KiB limit.',
      tooLarge: true
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(message);
  } on FormatException {
    return (value: null, error: 'Request is not valid JSON.', tooLarge: false);
  }
  if (decoded is! Map) {
    return (
      value: null,
      error: 'Request must be a JSON object.',
      tooLarge: false
    );
  }
  return (
    value: Map<Object?, Object?>.from(decoded),
    error: null,
    tooLarge: false
  );
}

class _AcquiredSnapshot {
  final Map<String, Object?> document;
  final num? earliestSourceBoundaryUs;
  _AcquiredSnapshot(this.document, this.earliestSourceBoundaryUs);
}

class _SnapshotFlight {
  final int generation;
  final Future<_AcquiredSnapshot> acquisition;
  _SnapshotFlight(this.generation, this.acquisition);
}

class _SocketReadProfile {
  bool configured = false;
  Set<String> slowPaths = const {};
  Set<String> excludedPaths = const {};
}

class _ValidatedBatch {
  final List<_ValidatedWrite> writes;
  final String mailbox;
  final int sequence;

  const _ValidatedBatch(this.writes, this.mailbox, this.sequence);
}

_ValidatedBatch _validateBatch(Map<Object?, Object?> parameters) {
  final rawWrites = parameters['writes'];
  if (rawWrites is! List || rawWrites.isEmpty) {
    throw const FormatException('writeBatch requires a non-empty writes list.');
  }
  if (rawWrites.length > _maxBatchWrites) {
    throw const FormatException('writeBatch exceeds the 32-write limit.');
  }
  final writes = <_ValidatedWrite>[];
  for (final rawWrite in rawWrites) {
    if (rawWrite is! Map) {
      throw const FormatException('Each batch write must be an object.');
    }
    writes.add(_validateWrite(Map<Object?, Object?>.from(rawWrite)));
  }
  final paths = writes.map((write) => write.path).toSet();
  if (paths.length != writes.length) {
    throw const FormatException('Batch write paths must be unique.');
  }
  final commit = writes.last;
  if (!commit.path.endsWith('/HmiRequest/Sequence') ||
      commit.type != OpcUaWriteType.uint32 ||
      commit.value is! int) {
    throw const FormatException(
      'The final batch write must be the uint32 HmiRequest/Sequence commit.',
    );
  }
  if (writes.take(writes.length - 1).any(
        (write) => write.path.endsWith('/HmiRequest/Sequence'),
      )) {
    throw const FormatException('Sequence may appear only as the final write.');
  }
  final mailbox =
      commit.path.substring(0, commit.path.length - '/Sequence'.length);
  if (writes.any((write) => !write.path.startsWith('$mailbox/'))) {
    throw const FormatException(
        'All batch writes must use one HmiRequest mailbox.');
  }
  return _ValidatedBatch(writes, mailbox, commit.value as int);
}

// Core E_HmiRequestKind.QUERY_CONFIG = 23. The exception is a complete
// transaction; a Kind write on its own never obtains read authority.
bool _isConfigQuery(_ValidatedBatch batch) {
  if (!_validBrowsePath(batch.mailbox) ||
      batch.writes.any(
        (w) => w.path != '${batch.mailbox}/${w.path.split('/').last}',
      )) return false;
  final fields = {for (final w in batch.writes) w.path.split('/').last: w};
  const required = {'Kind', 'IntValue', 'DurationMs', 'Sequence'};
  const inert = {
    'TargetPath',
    'NameValue',
    'TextValue',
    'User',
    'Secret',
    'BoolValue'
  };
  if (!fields.keys.toSet().containsAll(required) ||
      fields.keys
          .any((key) => !required.contains(key) && !inert.contains(key))) {
    return false;
  }
  final kind = fields['Kind']!;
  if (kind.type != OpcUaWriteType.int32 || kind.value != 23) return false;
  for (final name in ['IntValue', 'DurationMs']) {
    final w = fields[name]!;
    if ((w.type != OpcUaWriteType.int32 && w.type != OpcUaWriteType.uint32) ||
        w.value is! int ||
        (w.value as int) < 0) return false;
  }
  for (final name in inert) {
    final w = fields[name];
    if (w == null) continue;
    if (name == 'BoolValue') {
      if (w.type != OpcUaWriteType.boolean || w.value != false) return false;
    } else if (w.type != OpcUaWriteType.string || w.value != '') {
      return false;
    }
  }
  return true;
}

_ValidatedWrite _validateWrite(Map<Object?, Object?> parameters) {
  final path = parameters['path'];
  final typeName = parameters['valueType'];
  final value = parameters['value'];
  if (path is! String ||
      path.isEmpty ||
      path.length > 2048 ||
      path.runes.any((rune) => rune < 0x20)) {
    throw const FormatException('Write path is invalid.');
  }
  if (typeName is! String) {
    throw const FormatException('Write valueType is invalid.');
  }
  OpcUaWriteType type;
  try {
    type = OpcUaWriteType.values.byName(typeName);
  } on ArgumentError {
    throw const FormatException('Write valueType is unsupported.');
  }
  final valid = switch (type) {
    OpcUaWriteType.boolean => value is bool,
    OpcUaWriteType.int32 =>
      value is int && value >= -0x80000000 && value <= 0x7fffffff,
    OpcUaWriteType.uint32 => value is int && value >= 0 && value <= 0xffffffff,
    OpcUaWriteType.int64 => value is int,
    OpcUaWriteType.doubleValue => value is num && value.isFinite,
    OpcUaWriteType.string =>
      value is String && value.length <= _maxStringValueLength,
  };
  if (!valid || value == null) {
    throw const FormatException('Write value does not match valueType.');
  }
  final normalized =
      type == OpcUaWriteType.doubleValue ? (value as num).toDouble() : value;
  return _ValidatedWrite(path, type, normalized);
}

Set<int> _validatePathIndices(
  Object? raw,
  int pathCount, {
  int maximum = _maxTierIndices,
  bool requireNonEmpty = false,
}) {
  if (raw is! List || (requireNonEmpty && raw.isEmpty)) {
    throw const FormatException('Browse-path indices are invalid.');
  }
  if (raw.length > maximum) {
    throw FormatException(
      'Browse-path request exceeds the $maximum-path limit.',
    );
  }
  final result = <int>{};
  for (final value in raw) {
    if (value is! int || value < 0 || value >= pathCount) {
      throw const FormatException('Browse-path index is out of range.');
    }
    if (!result.add(value)) {
      throw const FormatException('Browse-path indices must be unique.');
    }
  }
  return result;
}

Set<String> _profileIntersection(
  List<_SocketReadProfile> profiles,
  Set<String> Function(_SocketReadProfile profile) select,
) {
  if (profiles.isEmpty || profiles.any((profile) => !profile.configured)) {
    return const {};
  }
  final result = Set<String>.from(select(profiles.first));
  for (final profile in profiles.skip(1)) {
    result.retainAll(select(profile));
  }
  return result;
}

bool _sameStrings(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

String _normalizeOrigin(String value) {
  final uri = Uri.parse(value);
  if ((uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
    throw FormatException('Invalid allowed origin: $value');
  }
  final defaultPort = uri.scheme == 'http' ? 80 : 443;
  final port = uri.port == defaultPort ? '' : ':${uri.port}';
  return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$port';
}

Directory? _canonicalWebRoot(Directory? value) {
  if (value == null) return null;
  if (!value.existsSync()) {
    throw ArgumentError.value(
      value.path,
      'webRoot',
      'The Web HMI directory does not exist.',
    );
  }
  return Directory(value.resolveSymbolicLinksSync());
}

/// Serves one HTTP request behind an error boundary (H-27).
///
/// Requests are dispatched unawaited, so an exception escaping a handler (a
/// client that disconnects while an asset streams, a file that changed while
/// it was served) reached the root zone and ended the gateway for every HMI it
/// served. The boundary logs it, closes the response if it still can, and the
/// failure ends with that one request.
Future<void> serveHttpRequest(HttpRequest request,
    Future<void> Function(HttpRequest request) handler, GatewayLog log) async {
  try {
    await handler(request);
  } on Object catch (error) {
    log('[Fraktal/Gateway] stage=http-request-failed '
        'path=${request.uri.path} error=$error');
    try {
      await request.response.close();
    } on Object {
      // The connection is already gone: there is nobody left to answer.
    }
  }
}

File? _resolveWebAsset(Directory root, Uri uri) {
  final segments = uri.pathSegments;
  if (segments.any(
    (segment) =>
        segment == '.' ||
        segment == '..' ||
        segment.contains('\\') ||
        segment.contains('/') ||
        segment.runes.any((rune) => rune < 0x20),
  )) {
    throw const FormatException('Invalid Web asset path.');
  }
  final relative = segments.where((segment) => segment.isNotEmpty).join(
        Platform.pathSeparator,
      );
  var candidate = File(
    relative.isEmpty
        ? '${root.path}${Platform.pathSeparator}index.html'
        : '${root.path}${Platform.pathSeparator}$relative',
  );
  if (!candidate.existsSync()) {
    final last = segments.isEmpty ? '' : segments.last;
    if (last.contains('.')) return null;
    candidate = File('${root.path}${Platform.pathSeparator}index.html');
    if (!candidate.existsSync()) return null;
  }
  final resolved = candidate.resolveSymbolicLinksSync();
  final rootPath = Platform.isWindows ? root.path.toLowerCase() : root.path;
  final resolvedPath = Platform.isWindows ? resolved.toLowerCase() : resolved;
  if (resolvedPath != rootPath &&
      !resolvedPath.startsWith('$rootPath${Platform.pathSeparator}')) {
    throw const FormatException('Web asset escaped the configured root.');
  }
  return File(resolved);
}

ContentType _webContentType(String path) {
  final extension = path.toLowerCase().split('.').last;
  return switch (extension) {
    'html' => ContentType.html,
    'js' || 'mjs' => ContentType('text', 'javascript', charset: 'utf-8'),
    'css' => ContentType('text', 'css', charset: 'utf-8'),
    'json' || 'webmanifest' => ContentType.json,
    'svg' => ContentType('image', 'svg+xml'),
    'png' => ContentType('image', 'png'),
    'jpg' || 'jpeg' => ContentType('image', 'jpeg'),
    'ico' => ContentType('image', 'x-icon'),
    'wasm' => ContentType('application', 'wasm'),
    'woff' => ContentType('font', 'woff'),
    'woff2' => ContentType('font', 'woff2'),
    'ttf' => ContentType('font', 'ttf'),
    'otf' => ContentType('font', 'otf'),
    _ => ContentType.binary,
  };
}

String _normalizeBrowseRoot(String value) {
  var result = value.trim();
  while (result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  if (!_validBrowsePath(result)) {
    throw FormatException('Invalid browse root: $value');
  }
  return result;
}

bool _validBrowsePath(String path) {
  if (path.isEmpty ||
      path.length > 2048 ||
      path.runes.any((rune) => rune < 0x20)) {
    return false;
  }
  return !path
      .split('/')
      .any((part) => part.isEmpty || part == '.' || part == '..');
}

bool _isLoopbackHost(String host) {
  if (host.toLowerCase() == 'localhost') return true;
  return InternetAddress.tryParse(host)?.isLoopback == true;
}

void _discardLog(String _) {}
