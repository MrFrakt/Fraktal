library;

import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:isolate';
import 'dart:typed_data';

import 'cip_manifest.dart';
import 'cip_command_writer.dart';
import 'cip_config_read_view.dart';
import 'cip_namespace.dart';
import 'cip_publication.dart';
import 'cip_read_coherence.dart';
import 'cip_operation_queue.dart';
import 'cip_read_plan.dart';
import 'cip_read_pool.dart';
import 'cip_slow_acquisition.dart';
import 'cip_transport.dart';
import 'opcua_session_client.dart';

const _traceCipTiming = bool.fromEnvironment('fraktal.cip.trace');

/// A request refused for its own input; the shared session is unaffected (H-28).
///
/// Every other worker failure reaches the caller as an
/// [OpcUaTransportException], which makes a reconnecting client tear the
/// session down for every client it serves. A malformed write or an
/// over-budget path list is the requester's problem alone, so it stays a
/// [FormatException], which is what callers already treat as a refused request.
final class CipRequestRefused extends FormatException {
  const CipRequestRefused(super.message);
}

/// Worker operations whose FormatException describes published data, not the
/// wire: they reach the caller as [CipRequestRefused] (M-30). The clock is not
/// one: its request can fail on the wire, so only its decode refuses (below).
const _answersFromData = {'configurationDescriptor', 'configurationAssemble'};

/// Canonical CIP session. Desktop callers keep the default read-only policy;
/// the authenticated gateway explicitly enables its separate command socket.
final class CipSessionClient
    implements
        OpcUaBulkReadClient,
        OpcUaPathDiscoveryClient,
        OpcUaTieredReadClient,
        OpcUaReadTierBatchClient,
        OpcUaConfigurationReadPolicyClient,
        OpcUaBatchSessionClient,
        OpcUaWritePolicyClient,
        OpcUaDataValueReadClient,
        OpcUaReadOnlyConfigurationClient,
        OpcUaControllerClockClient {
  final Isolate _isolate;
  final SendPort _worker;
  final ReceivePort _responses;
  final StreamSubscription<Object?> _subscription;
  final Map<int, Completer<Object?>> _pending = {};
  final Map<String, Object?> _endpoint;
  int _nextId = 1;
  bool _closed = false;
  late final _slowPump = CipSlowAcquisitionPump(
      acquireChunk: () async => await _call('acquireSlow') as bool,
      onError: _dispose);
  final _configurationCaches = <String, CipConfigurationCache>{};
  int _generation = 0;
  CipSessionClient._(this._isolate, this._worker, this._responses,
      this._subscription, this._endpoint);
  @override
  bool get readOnly => _endpoint['commandWrites'] != true;
  @override
  bool get configurationContainersUseHeartbeat => true;

  static Future<CipSessionClient> connect(
      {required String host,
      int port = 44818,
      int slot = 0,
      String? expectSerial,
      bool commandWrites = false,
      Duration timeout = const Duration(seconds: 60)}) async {
    if (commandWrites &&
        (expectSerial == null ||
            !RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(expectSerial)))
      throw const FormatException('CIP commands require a pinned serial.');
    final responses = ReceivePort(), ready = Completer<SendPort>();
    CipSessionClient? client;
    Isolate? isolate;
    // A death reported after the handshake but before the client exists
    // (L-12) is kept for it, not dropped while the connect waits it out.
    OpcUaTransportException? died;
    final subscription = responses.listen((message) {
      if (message is SendPort) {
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      // The worker is gone (L-12): onExit sends null, onError [error, stack].
      // Everything waiting on it fails now, not when its deadline expires.
      if (message == null || message is List && message.length == 2) {
        final error = OpcUaTransportException(message == null
            ? 'CIP worker exited.'
            : 'CIP worker failed: ${(message as List).first}');
        if (!ready.isCompleted) ready.completeError(error);
        if (client == null) died ??= error;
        client?._dispose(error);
        return;
      }
      if (message is List && (message.length == 3 || message.length == 4)) {
        final pending = client?._pending.remove(message[0]);
        if (pending != null) {
          if (message[1] == true)
            pending.complete(message[2]);
          else
            pending.completeError(message.length == 4 && message[3] == true
                ? CipRequestRefused(message[2] as String)
                : OpcUaTransportException(message[2] as String));
        }
      }
    });
    try {
      isolate = await Isolate.spawn(_cipWorker, responses.sendPort,
          debugName: 'fraktal-cip',
          onError: responses.sendPort,
          onExit: responses.sendPort);
      final worker = await ready.future.timeout(timeout);
      client = CipSessionClient._(isolate, worker, responses, subscription, {
        'host': host,
        'port': port,
        'slot': slot,
        'expectSerial': expectSerial,
        'commandWrites': commandWrites,
      });
      if (died != null) {
        client._dispose(died!);
        throw died!;
      }
      await client._call('connect', client._endpoint, timeout);
      return client;
    } on Object {
      await subscription.cancel();
      responses.close();
      isolate?.kill(priority: Isolate.immediate);
      rethrow;
    }
  }

  Future<Object?> _call(String operation,
      [Object? argument, Duration timeout = const Duration(seconds: 60)]) {
    if (_closed)
      return Future.error(const OpcUaTransportException('CIP client closed.'));
    final id = _nextId++, pending = Completer<Object?>();
    _pending[id] = pending;
    _worker.send([id, operation, argument]);
    return pending.future.timeout(timeout, onTimeout: () {
      _dispose(const OpcUaTransportException('CIP worker deadline exceeded.'));
      throw const OpcUaTransportException('CIP worker deadline exceeded.');
    });
  }

  @override
  Future<ControllerClockSample?> readControllerClock() async {
    final sample = List<int>.from(await _call('clock') as List);
    return ControllerClockSample(sample[1], sample[0], sample[2]);
  }

  Future<void> reconnect() async {
    _generation++;
    _slowPump.cancel();
    _configurationCaches.clear();
    await _call('connect', _endpoint);
  }

  @override
  Future<Map<String, Object?>> snapshot() async {
    final sentUs = _traceCipTiming ? Timeline.now : null;
    final document = Map<String, Object?>.from(await _call('snapshot') as Map);
    // Trace-only delivery brackets (WP4b.3). Timeline.now is one monotonic
    // clock across isolates, so the differences need no offset handshake.
    if (sentUs != null) {
      final received = document['workerReceivedTimelineUs'],
          workerSent = document['workerSentTimelineUs'];
      if (received is int && workerSent is int) {
        document['requestDelayUs'] = received - sentUs;
        document['replyWaitUs'] = Timeline.now - workerSent;
      }
    }
    // Each due group is a separate queued operation. Continue between polls:
    // charging only one group per snapshot let large rings age past Good even
    // though their native reads were short. Slow timestamps remain independent
    // of the fast sample's acquisition and liveness envelope.
    _slowPump.request();
    return document;
  }

  @override
  Future<Map<String, Object?>> readValues(List<String> browsePaths) async =>
      Map<String, Object?>.from(
          (await readDataValues(browsePaths))['values'] as Map);
  @override
  Future<Map<String, Object?>> readDataValues(List<String> browsePaths) async =>
      Map<String, Object?>.from(await _call('read', browsePaths) as Map);
  @override
  Future<Map<String, Object?>?> readConfigurationPage(
      String root, int modelOrdinal) async {
    final generation = _generation;
    void sameGeneration() {
      if (_closed || generation != _generation)
        throw const OpcUaTransportException(
            'Configuration session changed during acquisition.');
    }

    final descriptor = Map<String, Object?>.from(
        await _call('configurationDescriptor', root) as Map);
    sameGeneration();
    return cipAcquireConfiguration(
        root: root,
        modelOrdinal: modelOrdinal,
        descriptor: descriptor,
        cache: _configurationCaches.putIfAbsent(
            root,
            () => CipConfigurationCache(
                maxSilence: Duration(
                    milliseconds: CipReadPlan.freshnessBudget['slowGoodMs']!))),
        fetch: (paths) async {
          sameGeneration();
          final result = await readValues(paths);
          sameGeneration();
          return result;
        },
        assemble: (values) async {
          sameGeneration();
          final result = Map<String, Object?>.from(await _call(
              'configurationAssemble', {
            'root': root,
            'model': modelOrdinal,
            'descriptor': descriptor,
            'values': values
          }) as Map);
          sameGeneration();
          return result;
        });
  }

  @override
  Future<List<String>> discoverPaths() async =>
      List<String>.from(await _call('paths') as List);
  @override
  Future<void> setSlowPaths(Iterable<String> paths) async {
    await _call('slow', paths.toList());
  }

  @override
  bool get readTiersAreAtomic => true;
  @override
  Future<void> setReadTiers(
      Iterable<String> slowPaths, Iterable<String> excludedPaths) async {
    await _call('tiers', [slowPaths.toList(), excludedPaths.toList()]);
  }

  @override
  Future<void> setExcludedPaths(Iterable<String> paths) async {
    await _call('excluded', paths.toList());
  }

  @override
  Future<void> refreshSlowPaths() async {
    await _call('refresh');
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) async =>
      false;
  @override
  Future<bool> writeBatch(List<OpcUaWrite> writes) async {
    if (readOnly) return false;
    return await _call('writeBatch', [
      for (final w in writes) [w.path, w.type.index, w.value]
    ]) as bool;
  }

  void _dispose(Object error) {
    if (_closed) return;
    _generation++;
    _slowPump.cancel();
    _configurationCaches.clear();
    _closed = true;
    _isolate.kill(priority: Isolate.immediate);
    for (final pending in _pending.values) {
      if (!pending.isCompleted) pending.completeError(error);
    }
    _pending.clear();
    unawaited(_subscription.cancel());
    _responses.close();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    try {
      await _call('close', null, const Duration(seconds: 6));
    } finally {
      _dispose(const OpcUaTransportException('CIP client closed.'));
    }
  }
}

/// Also used by protocol qualification without an isolate. The transport can
/// be substituted by a captured-wire peer; station facts cannot be injected.
final class CipSessionEngine {
  final CipReadTransport wire;
  final CipReadPlan plan;
  final String manifestSymbol;
  final int manifestHandle;
  bool _progressProved = false;
  bool _readScheduleQualified = false;
  // The transport contract sends the discovered path vector once per
  // discovery (OPCUA_TRANSPORT.md); later snapshots carry an empty list and
  // the repository keeps the last non-empty set. A new engine — what every
  // reconnect builds through discover() — starts unsent.
  bool _pathsSent = false;
  CipSessionEngine._(
      this.wire, this.plan, this.manifestSymbol, this.manifestHandle);

  /// Offline replay seam mirroring [discover] for a captured publication (as
  /// [CipNamespace.fromCapture] shapes it): the manifest comes from the
  /// capture's decoded manifest instead of the wire, and the wire serves tag
  /// reads exactly as a live one does. Replay tests and rehearsal tooling use
  /// this; a live client always goes through [discover].
  static CipSessionEngine fromCapture(Map capture, CipReadTransport wire,
      {int Function()? clockUs, CipReadCoherenceGuard? guard}) {
    final namespace = CipNamespace.fromCapture(capture);
    final candidates = namespace.symbols.values
        .where((s) =>
            s.structured &&
            s.rank == 0 &&
            CipManifest.looksLike(namespace.templates[s.handle]!.members
                .map((m) => m['name'] as String)
                .toSet()))
        .toList();
    if (candidates.length != 1)
      throw const FormatException(
          'Exactly one canonical publication manifest is required.');
    final symbol = candidates.single;
    final normalized = Map<String, Object?>.from(capture['manifest'] as Map);
    final CipManifest manifest;
    if (normalized['schemaMinor'] == 13) {
      final physical = capture['nativeManifest'];
      if (physical is! Map || physical['handle'] != symbol.handle ||
          physical['rawHex'] is! String) {
        throw const FormatException('Native replay requires its verified physical image.');
      }
      final hex = physical['rawHex'] as String;
      if (hex.length.isOdd || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
        throw const FormatException('Invalid native replay image.');
      }
      final raw = Uint8List.fromList([for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16)]);
      manifest = CipManifest.fromImage(raw, symbol.handle, namespace.decoderFor([symbol.handle]));
      if (cipCanonicalJson(manifest.document) != cipCanonicalJson(normalized)) {
        throw const FormatException('Native replay metadata differs from its image.');
      }
    } else {
      manifest = CipManifest.fromNormalized(normalized);
    }
    final publication = CipPublication(namespace, manifest),
        plan = CipReadPlan(publication, wire, clockUs: clockUs, guard: guard);
    plan.excludedPaths = {
      for (final s in manifest.rows('readServices'))
        s['CanonicalRoot'] as String
    };
    return CipSessionEngine._(wire, plan, symbol.name, symbol.handle)
      .._readScheduleQualified = true; // explicit captured-wire replay seam
  }

  static Future<CipSessionEngine> discover(CipReadTransport wire) async {
    try {
      final namespace = await CipNamespace.discover(wire);
      final candidates = namespace.symbols.values
          .where((s) =>
              s.structured &&
              s.rank == 0 &&
              CipManifest.looksLike(namespace.templates[s.handle]!.members
                  .map((m) => m['name'] as String)
                  .toSet()))
          .toList();
      if (candidates.length != 1)
        throw const FormatException(
            'Exactly one canonical publication manifest is required.');
      final symbol = candidates.single,
          decoder = namespace.decoderFor([symbol.handle]);
      final first =
          await namespace.readStruct(wire, symbol.name, symbol.handle);
      final second =
          await namespace.readStruct(wire, symbol.name, symbol.handle);
      if (first.length != second.length ||
          [for (var i = 0; i < first.length; i++) first[i] == second[i]]
              .any((v) => !v))
        throw const FormatException('Manifest changed during discovery.');
      final manifest = CipManifest.fromImage(first, symbol.handle, decoder);
      final publication = CipPublication(namespace, manifest),
          plan = CipReadPlan(publication, wire);
      plan.excludedPaths = {
        for (final s in manifest.rows('readServices'))
          s['CanonicalRoot'] as String
      };
      return CipSessionEngine._(wire, plan, symbol.name, symbol.handle);
    } on Object {
      wire.abort();
      rethrow;
    }
  }

  Future<void> _checkManifest() async {
    final p = plan.publication;
    final valid = await CipNamespace.readExact(wire, '$manifestSymbol.Valid', 1,
        atomic: 0xc1);
    final revision =
        await CipNamespace.readDint(wire, '$manifestSymbol.ConfigRevision');
    if (valid.single == 0 || revision != p.manifest.revision) {
      wire.abort();
      throw const FormatException(
          'Canonical publication invalidated; rediscovery required.');
    }
  }

  Future<void> qualifyReadSchedule() async {
    if (_readScheduleQualified) return;
    final qualification = await plan.qualifyConcurrency();
    _readScheduleQualified = true;
    if (_traceCipTiming) {
      // Timing/counts only; trial values never become consumer samples.
      // ignore: avoid_print
      print(jsonEncode({
        'cipReadQualification': qualification,
        'selectedConcurrentGroups': plan.groupConcurrency,
        'publishedTrialSamples': 0
      }));
    }
  }

  Future<Map<String, Object?>> snapshot(
      {void Function(Map<String, Object?>)? trace,
      Stopwatch? requestClock,
      bool fastOnly = false}) async {
    final timer = Stopwatch()..start();
    final responseClock = requestClock ?? timer;
    await qualifyReadSchedule();
    final qualificationUs = timer.elapsedMicroseconds;
    final previousAcquisition = trace == null || plan.acquisitions.isEmpty
        ? null
        : plan.acquisitions.last;
    await _checkManifest();
    final checkedBeforeUs = timer.elapsedMicroseconds;
    await _ensureProgress();
    final progressProvedUs = timer.elapsedMicroseconds;
    await plan.acquire(fastOnly: fastOnly);
    final acquiredUs = timer.elapsedMicroseconds;
    await _checkManifest();
    final checkedAfterUs = timer.elapsedMicroseconds;
    // End the bracket before calculating ages. Projection and serialization
    // after this boundary remain part of the conservative transit allowance.
    final responseProcessingMs = responseClock.elapsedMicroseconds / 1000;
    final result = plan.snapshot(),
        samples = (result['dataValues'] as Map).values.cast<Map>();
    final projectedUs = timer.elapsedMicroseconds;
    final fastAges = [
      for (final s in samples)
        if (s['tier'] == 'fast' && s['status'] == 0) s['ageMs'] as double
    ];
    if (fastAges.isEmpty)
      throw const FormatException('No Good cyclic CIP sample.');
    final agesSelectedUs = timer.elapsedMicroseconds;
    final paths =
        _pathsSent ? const <String>[] : plan.publication.discoverPaths();
    final pathsExpandedUs = timer.elapsedMicroseconds;
    final document = <String, Object?>{
      ...result,
      'paths': paths,
      'rootChildren': plan.publication.roots.toList(),
      'namespaces': ['fraktal.ab.canonical'],
      'sampleAgeMs': fastAges.reduce((a, b) => a > b ? a : b),
      'responseProcessingMs': responseProcessingMs,
      'freshnessBudget': CipReadPlan.freshnessBudget
    };
    if (trace != null) {
      final previousIndex = previousAcquisition == null
          ? -1
          : plan.acquisitions
              .indexWhere((row) => identical(row, previousAcquisition));
      final groups = plan.acquisitions.skip(previousIndex + 1).toList();
      final slowest = List<Map<String, Object?>>.of(groups)
        ..sort((a, b) =>
            (b['acquisitionUs'] as int).compareTo(a['acquisitionUs'] as int));
      trace({
        'qualificationUs': qualificationUs,
        'manifestBeforeUs': checkedBeforeUs - qualificationUs,
        'progressProofUs': progressProvedUs - checkedBeforeUs,
        'acquireUs': acquiredUs - progressProvedUs,
        'manifestAfterUs': checkedAfterUs - acquiredUs,
        'projectionUs': projectedUs - checkedAfterUs,
        'ageSelectionUs': agesSelectedUs - projectedUs,
        if (!_pathsSent) 'pathExpansionUs': pathsExpandedUs - agesSelectedUs,
        'assemblyUs': timer.elapsedMicroseconds - pathsExpandedUs,
        'groups': groups.length,
        'groupHistoryTruncated':
            previousAcquisition != null && previousIndex < 0,
        'slowestGroups': slowest.take(8).toList(),
        if (!_pathsSent) 'pathCount': paths.length,
        if (plan.lastWalkTrace != null) 'walk': plan.lastWalkTrace!,
      });
    }
    _pathsSent = true;
    return document;
  }

  Future<void> acquireSlowChunk() async {
    if (!plan.slowAcquisitionDue) return;
    await _checkManifest();
    await plan.acquireSlowChunk();
    await _checkManifest();
  }

  Future<void> _ensureProgress() async {
    if (_progressProved) return;
    if (!await plan.proveProgress())
      throw const FormatException('CIP publisher is not progressing.');
    _progressProved = true;
  }

  Future<Map<String, Object?>> readValues(List<String> paths) async {
    if (paths.length > 100000 || paths.any((p) => p.length > 2048))
      throw const CipRequestRefused('Targeted read budget exceeded.');
    await _checkManifest();
    await _ensureProgress();
    await plan.acquire(paths: paths.toSet());
    await _checkManifest();
    final snapshot = plan.snapshot(includeExcluded: true);
    bool wanted(String p) =>
        paths.any((v) => p == v || p.startsWith('$v/') || p.startsWith('$v['));
    for (final key in ['values', 'types', 'dataValues'])
      snapshot[key] = {
        for (final e in (snapshot[key] as Map).entries)
          if (wanted(e.key as String)) e.key as String: e.value
      };
    return {...snapshot, 'protocol': 'fraktal.opcua.read-values.v1'};
  }

  Map<String, Object?> configurationDescriptor(String root) {
    final descriptors = plan.publication.manifest
        .rows('readServices')
        .where((r) => r['RootSymbol'] == root)
        .toList();
    if (descriptors.length != 1)
      throw const FormatException('Configuration read service is unavailable.');
    final prefix = descriptors.single['CanonicalRoot'] as String;
    return {
      ...descriptors.single,
      for (final pair in [
        ('Definitions', 'DefinitionCapacity'),
        ('Values', 'ValueCapacity')
      ])
        pair.$2: plan.publication.fields['$prefix/${pair.$1}']!
            .annotation['elementCount']
    };
  }
}

void _cipWorker(SendPort owner) async {
  final commands = ReceivePort();
  owner.send(commands.sendPort);
  CipSessionEngine? engine;
  CipCommandWriter? writer;
  final queue = CipOperationQueue();
  commands.listen((message) {
    // Server processing includes time queued before acquisition, per the
    // transport envelope. The source/leaf ages still start at their own I/O.
    final requestClock = Stopwatch()..start();
    if (message is! List || message.length != 3 || message[1] is! String)
      return;
    final id = message[0],
        operation = message[1] as String,
        argument = message[2];
    unawaited(queue.schedule<void>(operation, () async {
      final queueUs = requestClock.elapsedMicroseconds;
      if (_traceCipTiming) {
        // Observe command starvation without recording argument values or
        // changing serialization, priority, clocks or request boundaries.
        // A distinct tag keeps existing snapshot-trace parsers unchanged.
        // ignore: avoid_print
        print(jsonEncode({
          'cipOperation': 'started',
          'id': id,
          'operation': operation,
          'queueUs': queueUs,
          if (argument is List) 'paths': argument.length
        }));
      }
      final receivedTimelineUs =
          _traceCipTiming && operation == 'snapshot' ? Timeline.now : null;
      try {
        Object? result;
        if (operation == 'connect') {
          await writer?.close();
          writer = null;
          await engine?.wire.close();
          engine = null;
          final a = argument as Map;
          final wire = await CipReadPool.connect(
              host: a['host'] as String,
              port: a['port'] as int,
              slot: a['slot'] as int,
              expectSerial: a['expectSerial'] as String?);
          engine = await CipSessionEngine.discover(wire);
          if (a['commandWrites'] == true) {
            final publication = engine!.plan.publication;
            final bounds = publication.manifest
                .rows('commandBindings')
                .map((r) => r['ConnectionBytes'] as int)
                .toList();
            if (bounds.isEmpty)
              throw const FormatException('No command binding.');
            final connectionBytes = bounds.reduce((a, b) => a > b ? a : b);
            writer = CipCommandWriter(publication,
                connectionBytes: connectionBytes,
                open: () => CipCommandSocketTransport.connect(
                    host: a['host'] as String,
                    port: a['port'] as int,
                    slot: a['slot'] as int,
                    expectSerial: a['expectSerial'] as String,
                    connectionBytes: connectionBytes),
                verifyPublication: engine!._checkManifest);
          }
        } else if (operation == 'close') {
          // Teardown needs no engine (M-24): after a failed discovery, or a
          // write failure that dropped it, close still has to succeed.
          await writer?.close();
          writer = null;
          await engine?.wire.close();
          engine = null;
        } else {
          if (engine == null)
            throw const OpcUaTransportException('CIP discovery required.');
          switch (operation) {
            case 'writeBatch':
              if (writer == null) {
                result = false;
              } else {
                try {
                  result = await writer!.writeBatch([
                    for (final w in argument as List)
                      OpcUaWrite(w[0] as String,
                          OpcUaWriteType.values[w[1] as int], w[2] as Object)
                  ]);
                } on FormatException catch (error) {
                  // The plan validates the request before any wire I/O; a
                  // refusal there leaves the writer open (H-28). A failure on
                  // the wire closes it, and only rediscovery replaces it.
                  if (!writer!.requiresRediscovery)
                    throw CipRequestRefused(error.message);
                  await writer!.close();
                  writer = null;
                  await engine!.wire.close();
                  engine = null;
                  rethrow;
                } on Object {
                  if (writer!.requiresRediscovery) {
                    await writer!.close();
                    writer = null;
                    await engine!.wire.close();
                    engine = null;
                  }
                  rethrow;
                }
              }
            case 'snapshot':
              result = await engine!.snapshot(
                  fastOnly: true,
                  requestClock: requestClock,
                  trace: _traceCipTiming
                      // Opt-in qualification stdout; normal builds omit it.
                      // ignore: avoid_print
                      ? (timing) => print(jsonEncode({
                            'cipTiming': 'snapshot',
                            'id': id,
                            'queueUs': queueUs,
                            ...timing,
                          }))
                      : null);
            case 'acquireSlow':
              await engine!.acquireSlowChunk();
              result = engine!.plan.slowAcquisitionDue;
            case 'read':
              result =
                  await engine!.readValues(List<String>.from(argument as List));
            case 'configurationDescriptor':
              result = engine!.configurationDescriptor(argument as String);
            case 'configurationAssemble':
              final a = argument as Map, root = a['root'] as String;
              final descriptor = engine!.configurationDescriptor(root);
              if (cipCanonicalJson(descriptor) !=
                  cipCanonicalJson(a['descriptor']))
                throw const FormatException(
                    'Read service changed during acquisition.');
              result = cipConfigurationPage(
                  values: Map<String, Object?>.from(a['values'] as Map),
                  canonicalRoot: descriptor['CanonicalRoot'] as String,
                  rootSymbol: root,
                  modelOrdinal: a['model'] as int);
            case 'clock':
              // Read-only: Get_Attribute_Single, bracketed by host UTC.
              final before = DateTime.now().toUtc().microsecondsSinceEpoch;
              final reply =
                  await engine!.wire.request(0x0e, cipWallClockUtcPath);
              final after = DateTime.now().toUtc().microsecondsSinceEpoch;
              // A framing or sequence failure in the request has already
              // closed the socket: that is the transport's, and retires the
              // session. A reply that decodes to no clock is the request's
              // own refusal (M-30), and so is a CIP error status: the
              // controller answered on a session that works (Wave 6).
              if (reply.status != 0) {
                throw CipRequestRefused('Wall clock refused (CIP status '
                    '0x${reply.status.toRadixString(16)}).');
              }
              final int micros;
              try {
                micros = cipWallClockUtcMicros(reply);
              } on FormatException catch (error) {
                throw CipRequestRefused(error.message);
              }
              result = [before, micros, after];
            case 'paths':
              result = engine!.plan.publication.discoverPaths();
            case 'slow':
              engine!.plan.slowPaths =
                  List<String>.from(argument as List).toSet();
            case 'tiers':
              final a = argument as List;
              final slow = List<String>.from(a[0] as List).toSet(),
                  excluded = List<String>.from(a[1] as List).toSet();
              if (slow.intersection(excluded).isNotEmpty)
                throw const CipRequestRefused('Read tiers overlap.');
              // Both assignments complete within this worker operation. No
              // cyclic or configuration request can observe an interim tier.
              engine!.plan.slowPaths = slow;
              engine!.plan.excludedPaths = {
                ...excluded,
                for (final s
                    in engine!.plan.publication.manifest.rows('readServices'))
                  s['CanonicalRoot'] as String
              };
              // Initial consumers publish tiers before their first snapshot.
              // Qualify that workload, rather than unused history/configuration.
              await engine!.qualifyReadSchedule();
            case 'excluded':
              engine!.plan.excludedPaths = {
                ...List<String>.from(argument as List),
                for (final s
                    in engine!.plan.publication.manifest.rows('readServices'))
                  s['CanonicalRoot'] as String
              };
            case 'refresh':
              engine!.plan.refreshSlow();
            default:
              throw const FormatException('Unknown CIP worker operation.');
          }
        }
        final deliveryClock = _traceCipTiming && operation == 'snapshot'
            ? (Stopwatch()..start())
            : null;
        if (_traceCipTiming && operation == 'snapshot' && result is Map) {
          result['workerSentTimelineUs'] = Timeline.now;
          if (receivedTimelineUs != null)
            result['workerReceivedTimelineUs'] = receivedTimelineUs;
        }
        owner.send([id, true, result]);
        if (_traceCipTiming) {
          // ignore: avoid_print
          print(jsonEncode({
            'cipOperation': 'completed',
            'id': id,
            'operation': operation,
            'elapsedUs': requestClock.elapsedMicroseconds,
            'success': true
          }));
        }
        if (deliveryClock != null) {
          // Opt-in qualification stdout; normal builds omit it.
          // ignore: avoid_print
          print(jsonEncode({
            'cipTiming': 'delivery',
            'id': id,
            'sendUs': deliveryClock.elapsedMicroseconds,
          }));
        }
      } on Object catch (error) {
        if (_traceCipTiming) {
          // ignore: avoid_print
          print(jsonEncode({
            'cipOperation': 'completed',
            'id': id,
            'operation': operation,
            'elapsedUs': requestClock.elapsedMicroseconds,
            'success': false,
            // This parser reports schema/member names, never payload values.
            if (operation == 'configurationAssemble' &&
                error is FormatException)
              'configurationRefusal': error.message,
          }));
        }
        // A refusal is the request's own; anything else is the transport's.
        // What configuration decodes from published data is deterministic
        // too: a reconnect cannot change it, and treating it as transport
        // loss would retire the session on every request (M-30).
        final refused = error is CipRequestRefused ||
            error is FormatException && _answersFromData.contains(operation);
        owner.send(refused
            ? [id, false, (error as FormatException).message, true]
            : [id, false, error.toString()]);
      }
    }));
  });
}
