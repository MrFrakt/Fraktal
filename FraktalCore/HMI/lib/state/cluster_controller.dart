/// This panel's part in the HMI cluster (cluster spec §3.2, §4, §5.0): the
/// "Cluster update" switch, its registry row, the heartbeat and the state of
/// the other panels.
///
/// The row in the controller IS the membership. Switching on registers it and
/// switching off removes it; a refused request leaves the switch as it was.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

import '../data/panel_key_store.dart';
import '../data/plc_repository.dart';
import '../domain/connection_settings.dart';
import '../domain/hmi_panel.dart';
import '../peer/peer_runtime.dart';

const Duration kPanelHeartbeatInterval = Duration(seconds: 60);

/// What the panel keeps in its own settings. Never exported (§2).
class ClusterSettings {
  final bool enabled;
  final String name;

  /// Empty = the address of the interface on the controller's network.
  final String address;
  final int port;
  const ClusterSettings({
    this.enabled = false,
    this.name = '',
    this.address = '',
    this.port = ConnectionSettings.defaultPeerPort,
  });
}

class ClusterController extends ChangeNotifier {
  final PeerRuntime runtime;
  final PanelKeyStore keyStore;
  final Duration heartbeatInterval;

  ClusterController({
    PeerRuntime? runtime,
    PanelKeyStore? keyStore,
    this.heartbeatInterval = kPanelHeartbeatInterval,
  })  : runtime = runtime ?? createPeerRuntime(),
        keyStore = keyStore ?? createPanelKeyStore();

  /// Persists [settings]; set by the owner of the panel's settings file.
  VoidCallback? onSettingsChanged;

  final List<Future<void> Function(HmiPanel peer)> _syncs = [];

  /// Serves requests below [prefix] (`/notes`, `/media/`). `/info` is answered
  /// underneath.
  void addRoute(String prefix, ClusterHandler handler) =>
      _routes[prefix] = handler;

  late final Map<String, ClusterHandler> _routes = {'/media/': _serveMedia};

  final List<Future<Uint8List?> Function(String sha)> _media = [];

  /// Adds a source of what `/media/{sha256}` serves.
  void addMedia(Future<Uint8List?> Function(String sha) read) =>
      _media.add(read);

  Future<ClusterReply> _serveMedia(ClusterRequest request) async {
    final sha = request.uri.pathSegments.last;
    if (request.method != 'GET' || !PanelRequest.isKey(sha)) {
      return const ClusterReply(400, {'error': 'peer.malformed'});
    }
    final bytes = await readMedia(sha);
    return bytes == null
        ? const ClusterReply(404, {'error': 'peer.noMedia'})
        : ClusterReply.media(bytes);
  }

  /// A media object this panel holds.
  @protected
  Future<Uint8List?> readMedia(String sha) async {
    for (final read in _media) {
      if (await read(sha) case final bytes?) return bytes;
    }
    return null;
  }

  /// Media from the first of [from] (every other panel when omitted) that has
  /// it. Bytes that are not what [sha] names are refused.
  Future<Uint8List?> findMedia(String sha,
      {required int maxBytes, Iterable<HmiPanel>? from}) async {
    for (final peer in from ?? otherPanels) {
      try {
        final bytes = await fetchMedia(peer, sha, maxBytes: maxBytes);
        if (bytes != null && sha256Hex(bytes) == sha) return bytes;
      } on ClusterException {
        continue;
      }
    }
    return null;
  }

  /// Adds one content stream to bring in step with each other panel, at every
  /// heartbeat.
  void addSync(Future<void> Function(HmiPanel peer) sync) => _syncs.add(sync);

  Future<ClusterReply> _serve(ClusterRequest request) async {
    // The receiver's own switch is the only authority (§5.1).
    if (!enabled) {
      return const ClusterReply(409, {'error': 'peer.clusterUpdateOff'});
    }
    for (final MapEntry(key: prefix, value: handler) in _routes.entries) {
      if (request.uri.path.startsWith('/fraktal/peer/v1$prefix')) {
        return handler(request);
      }
    }
    return const ClusterReply(404, {'error': 'peer.unknownRoute'});
  }

  /// Hash of this panel's field notes (§5.5).
  String Function() notesHash = () => '';

  /// Hash of this panel's published customization (§5.5); '' = none yet.
  String Function() contentHash = () => '';

  ClusterSettings _settings = const ClusterSettings();
  ClusterSettings get settings => _settings;
  bool get enabled => _settings.enabled;

  String _panelId = '';
  String get panelId => _panelId;

  /// The controller's address when known: the panel's own address is the one on
  /// that network.
  String controllerHost = '';
  String _publicKey = '';

  bool _busy = false;
  bool get busy => _busy;

  /// Why the panel is not fully taking part although the switch is on; a
  /// localization key, or null.
  String? get problem => _problem;
  String? _problem;

  final Map<String, PeerState> _peers = {};
  Map<String, PeerState> get peers => Map.unmodifiable(_peers);

  /// Whether this HMI can take part at all.
  bool get available => runtime.supported;

  /// Whether exchanges with the others run now.
  bool get serving => runtime.running;

  /// A browser: its one other member is the gateway, which holds the
  /// cluster's state for it and cannot ask it for anything.
  bool get viaGateway => false;

  /// The registry row that stands for this HMI.
  String get memberId => _panelId;

  @protected
  PlcRepository? get repo => _repo;
  @protected
  PanelRegistry? get registry => _registry;
  @protected
  bool get live => _live;

  PlcRepository? _repo;
  PanelRegistry? _registry;
  bool _live = false;
  Timer? _heartbeat;
  bool _disposed = false;

  void configure({
    required String panelId,
    required ClusterSettings settings,
  }) {
    _panelId = panelId;
    _settings = settings;
  }

  /// The station as it is now. Called on every snapshot; cheap when nothing
  /// changed. Trust follows the newest table.
  void observe(PlcRepository repo, PanelRegistry? registry,
      {required bool live}) {
    attach(repo, registry, live: live);
    if (enabled &&
        live &&
        registry != null &&
        !runtime.running &&
        !_busy &&
        _problem == null) {
      unawaited(_resume());
    }
  }

  @protected
  void attach(PlcRepository repo, PanelRegistry? registry,
      {required bool live}) {
    _repo = repo;
    _live = live;
    if (registry != null) _registry = registry;
  }

  /// Takes what the gateway says about its part.
  @protected
  void adopt(ClusterSettings settings,
      {required String? problem, required Map<String, PeerState> peers}) {
    final same = settings.enabled == _settings.enabled &&
        settings.name == _settings.name &&
        problem == _problem &&
        mapEquals(peers, _peers);
    _settings = settings;
    _problem = problem;
    _peers
      ..clear()
      ..addAll(peers);
    if (!same && !_disposed) notifyListeners();
  }

  /// The connection is gone; the service keeps answering peers it knows.
  void detach(PlcRepository repo) {
    if (!identical(_repo, repo)) return;
    _repo = null;
    _live = false;
  }

  Future<String> _resolveAddress(String configured) async {
    if (configured.isNotEmpty) return configured;
    final found = await runtime.localAddresses(towards: controllerHost);
    return found.isEmpty ? '' : found.first;
  }

  /// The address the panel would register by itself.
  Future<String> detectedAddress() => _resolveAddress('');

  HmiPanel _row(ClusterSettings settings, String address) => HmiPanel(
        panelId: _panelId,
        name: settings.name,
        address: address,
        port: settings.port,
        peerKey: _publicKey,
        contentHash: contentHash(),
        flags: HmiPanel.flagPeerServiceUp,
      );

  Future<void> _startService(int port, String key) async {
    _publicKey = await runtime.start(
      panelId: _panelId,
      key: key,
      port: port,
      keyOf: (id) => _registry?.byId(id)?.peerKey,
      describe: () => {
        'name': _settings.name,
        'clusterUpdate': _settings.enabled,
        'contentHash': contentHash(),
        'notesHash': notesHash(),
      },
      handler: _serve,
    );
  }

  /// Joins: key, service, then the registry row. Returns '' when the panel is
  /// in the cluster, else why not, with everything as it was before.
  Future<String> switchOn(ClusterSettings wanted) async {
    if (_busy) return 'std.panels.busy';
    if (enabled) return '';
    if (!runtime.supported) return 'std.panels.unsupported';
    final repo = _repo;
    final registry = _registry;
    if (repo == null || !_live) return kPanelNoAnswer;
    if (registry == null) return 'std.error.panelRegistryAbsent';
    setBusy(true);
    try {
      final address = await _resolveAddress(wanted.address);
      if (!PanelRequest.isName(wanted.name)) return 'std.panels.nameInvalid';
      if (!PanelRequest.isAddress(address)) return 'std.panels.addressInvalid';
      if (!PanelRequest.isPort(wanted.port)) return 'std.panels.portInvalid';
      final key = await _loadOrCreateKey();
      await _startService(wanted.port, key);
      final refusal =
          await repo.registerPanel(registry.ownerPath, _row(wanted, address));
      if (refusal.isNotEmpty) {
        await runtime.stop();
        return refusal;
      }
      _settings = ClusterSettings(
          enabled: true,
          name: wanted.name,
          address: wanted.address,
          port: wanted.port);
      _problem = null;
      onSettingsChanged?.call();
      _armHeartbeat();
      unawaited(syncPeers());
      return '';
    } on ClusterException catch (error) {
      await runtime.stop();
      return error.messageKey;
    } finally {
      setBusy(false);
    }
  }

  Future<String> _loadOrCreateKey() async {
    try {
      final stored = await keyStore.load();
      if (stored != null) return stored;
      final fresh = runtime.newKey();
      await keyStore.save(fresh);
      return fresh;
    } on Object catch (error) {
      debugPrint('[Fraktal/Cluster] stage=key-store-failed '
          'error=${error.runtimeType}');
      throw const ClusterException('std.panels.keyStoreFailed');
    }
  }

  /// Leaves: the row first, and only then the service.
  Future<String> switchOff() async {
    if (_busy) return 'std.panels.busy';
    if (!enabled) return '';
    final repo = _repo;
    final registry = _registry;
    if (repo == null || registry == null || !_live) return kPanelNoAnswer;
    setBusy(true);
    try {
      final refusal = await repo.removePanel(registry.ownerPath, _panelId);
      // Somebody already removed it: that is the state asked for.
      if (refusal.isNotEmpty && refusal != 'std.error.panelUnknown') {
        return refusal;
      }
      _heartbeat?.cancel();
      _heartbeat = null;
      await runtime.stop();
      _settings = ClusterSettings(
          name: _settings.name,
          address: _settings.address,
          port: _settings.port);
      _problem = null;
      _peers.clear();
      onSettingsChanged?.call();
      return '';
    } finally {
      setBusy(false);
    }
  }

  /// The app started with the switch on.
  Future<void> _resume() async {
    setBusy(true);
    try {
      final key = await keyStore.load();
      if (key == null) {
        throw const ClusterException('std.panels.keyMissing');
      }
      await _startService(_settings.port, key);
      _armHeartbeat();
      await _beat();
      unawaited(syncPeers());
    } on ClusterException catch (error) {
      _problem = error.messageKey;
    } on Object catch (error) {
      debugPrint('[Fraktal/Cluster] stage=resume-failed '
          'error=${error.runtimeType}');
      _problem = 'std.panels.keyStoreFailed';
    } finally {
      setBusy(false);
    }
  }

  void _armHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat =
        Timer.periodic(heartbeatInterval, (_) {
      unawaited(_beat());
      unawaited(syncPeers());
    });
  }

  /// Tells the controller this panel is here, now instead of at the next beat.
  Future<void> beat() => _beat();

  bool _beating = false;
  Future<void> _beat() async {
    final repo = _repo;
    final registry = _registry;
    if (_beating || !enabled || !_live || repo == null || registry == null) {
      return;
    }
    // A fixed row is an engineer's: this panel never writes it (§3.6).
    if (registry.byId(_panelId)?.isStatic ?? false) return;
    _beating = true;
    try {
      final address = await _resolveAddress(_settings.address);
      final refusal = PanelRequest.isAddress(address)
          ? await repo.panelHeartbeat(
              registry.ownerPath, _row(_settings, address))
          : 'std.panels.addressInvalid';
      if (_disposed || !enabled) return;
      final next = switch (refusal) {
        // One lost beat says nothing; the link has its own display.
        kPanelNoAnswer => _problem,
        '' => null,
        'std.error.panelUnknown' => 'std.panels.removed',
        _ => refusal,
      };
      if (next != _problem) {
        _problem = next;
        notifyListeners();
      }
    } finally {
      _beating = false;
    }
  }

  /// The other panels of the cluster, in panel-id order (§5.0).
  List<HmiPanel> get otherPanels => [
        for (final row in _registry?.rows ?? const <HmiPanel>[])
          if (row.panelId != _panelId && PanelRequest.isKey(row.peerKey)) row,
      ]..sort((a, b) => a.panelId.compareTo(b.panelId));

  void _mark(HmiPanel peer, PeerState state) {
    if (_disposed || !enabled || _peers[peer.panelId] == state) return;
    _peers[peer.panelId] = state;
    notifyListeners();
  }

  /// Asks every other panel of the table who it is (§4.3).
  Future<void> checkPeers() async {
    if (!runtime.running) return;
    final others = otherPanels;
    _peers
      ..clear()
      ..addEntries(
          [for (final row in others) MapEntry(row.panelId, PeerState.checking)]);
    notifyListeners();
    await Future.wait([
      for (final row in others)
        runtime.probe(row).then((state) => _mark(row, state)),
    ]);
  }

  /// One exchange with [peer]; its state in the list follows the outcome.
  Future<ClusterReply> request(HmiPanel peer, String method, String target,
          {Object? json}) =>
      _observed(peer, () => runtime.request(peer, method, target, json: json));

  Future<Uint8List?> fetchMedia(HmiPanel peer, String sha256,
          {required int maxBytes}) =>
      _observed(
          peer, () => runtime.fetchMedia(peer, sha256, maxBytes: maxBytes));

  Future<T> _observed<T>(HmiPanel peer, Future<T> Function() call) async {
    try {
      final result = await call();
      _mark(peer, PeerState.reachable);
      return result;
    } on PeerUnavailable catch (error) {
      _mark(peer, error.state);
      rethrow;
    }
  }

  /// Runs [action] for every other panel side by side. One that is away is
  /// skipped, never waited for by the others.
  Future<void> forEachPeer(Future<void> Function(HmiPanel peer) action) async {
    if (!enabled || !serving) return;
    await Future.wait([
      for (final peer in otherPanels)
        action(peer).then<void>((_) {}, onError: (Object error) {
          if (error is! ClusterException) {
            debugPrint('[Fraktal/Cluster] stage=exchange-failed '
                'error=${error.runtimeType}');
          }
        }),
    ]);
  }

  bool _syncing = false;

  /// Brings every content stream in step with every panel that answers.
  Future<void> syncPeers() async {
    if (_syncing) return;
    _syncing = true;
    try {
      await forEachPeer((peer) async {
        for (final sync in _syncs) {
          await sync(peer);
        }
      });
    } finally {
      _syncing = false;
    }
  }

  @protected
  void setBusy(bool value) {
    _busy = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _heartbeat?.cancel();
    unawaited(runtime.stop());
    super.dispose();
  }
}

/// The controller's address out of its endpoint, to pick the interface on its
/// network. An AMS Net ID starts with one by convention.
String controllerHostOf(String endpoint) {
  final host = Uri.tryParse(endpoint)?.host ?? '';
  // A local runtime says nothing about the plant network.
  if (host == 'localhost' || host.startsWith('127.')) return '';
  return RegExp(r'^\d+\.\d+\.\d+\.\d+(?=\.\d+\.\d+$)').stringMatch(host) ??
      host;
}
