library;

import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'legacy_reason_codes.dart';
import '../domain/fieldbus.dart';
import '../domain/hmi_panel.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import 'opcua_config_manifest.dart';
import 'opcua_field_tier.dart';
import 'opcua_freshness.dart';
import 'opcua_session_client.dart';
import 'opcua_snapshot_mapper.dart';
import 'plc_repository.dart';

enum _HmiRequestKind {
  none,
  login,
  logout,
  setMode,
  setModel,
  start,
  stop,
  controlOn,
  controlOff,
  operatorReset,
  decisionAnswer,
  manualCommand,
  setRunStyle,
  stepRequest,
  setHoldRun,
  releaseStart,
  releaseManual,
  releaseAction,
  resetOee,
  writeConfig,
  shelveAlarm,
  unshelveAlarm,
  forceChannel,
  queryConfig,
  setAccessLevel,
  setSessionTimeout,
  lampTest,
  // Core §3.8c / §3.8b. Ordinals are the PLC transport contract
  // (E_HmiRequestKind), so these are appended in the PLC's order and never
  // reordered. No HMI control drives them yet, but they are declared here
  // because plc_lint rule E1 compares the two enums member for member: an
  // ordinal that exists on the PLC and not here is how a client ends up sending
  // LOAD_CONFIG_SET when it meant LAMP_TEST. The ignores are deliberate and
  // come off as each control is built.
  // ignore: unused_field
  captureConfig,
  saveConfigSet,
  loadConfigSet,
  listConfigSets,
  ackConfigRestore,
  exportConfigSet,
  importConfigSet,
  // ignore: unused_field
  manualHeld,
  deleteConfigSet,
  setClassLevel,
  createModel,
  exportCurrentConfig,
  // HMI cluster SPEC §3.2: the panel registry.
  registerPanel,
  removePanel,
  panelHeartbeat,
}

/// Direct native OPC UA repository for Dart-native Flutter platforms. The
/// client browses the Fraktal contract generically; no module type or station
/// screen is compiled into this adapter.
class OpcUaRepository implements PlcRepository, PlcRepositoryWritePolicy {
  @override
  bool get readOnly =>
      _client is OpcUaWritePolicyClient &&
      (_client as OpcUaWritePolicyClient).readOnly;
  List<Map<String, Object?>> _readServices = [];
  final OpcUaSessionClient _client;
  final OpcUaSnapshotMapper _mapper;
  final Duration refreshInterval;
  final _forestController = StreamController<List<ModuleNode>>.broadcast();
  final _fieldbusController = StreamController<List<BusNode>>.broadcast();
  final _linkController = StreamController<LinkState>.broadcast();
  Timer? _timer;
  Duration? _pollPeriod;
  Duration? _refreshStarted;
  Timer? _freshnessTimer;
  final Stopwatch _clock;
  final DateTime Function() _now;
  OpcUaFreshnessBudget? _freshness;
  Duration _sampleTick = Duration.zero, _receivedAge = Duration.zero;
  Duration get _sampleAge => _receivedAge + _clock.elapsed - _sampleTick;
  Future<void>? _refreshInFlight;
  // Counts refreshes as they start, so an acknowledgement can tell whether
  // the refresh in flight sampled the station before or after it.
  var _refreshSerial = 0;
  var _refreshInFlightSerial = 0;
  bool _disposed = false;
  final Map<String, int> _requestSequenceByMailbox = {};
  late DateTime _lastGood = _now();
  LinkState _link = LinkState.connecting;
  OpcUaProjection _projection = const OpcUaProjection(
      forest: [], fieldbus: [], browsePathByModulePath: {});
  Map<String, Object?> _values = const {};
  List<String> _discoveredPaths = const [];
  // On-demand (view-gated) paths grouped by activation scope: the fieldbus scope
  // key, or a root Unit's browse base for that root's drill-down rings/trends.
  Map<String, List<String>> _onDemandByScope = const {};
  final Set<String> _activeOnDemandScopes = {};
  final Map<String, Set<String>> _onDemandContainersByScope = {};
  static const _moduleIoScope = '#moduleIo';
  bool _fieldbusViewActive = false;
  String? _moduleIoPath;
  Set<String> _moduleIoChannels = const {};
  Set<String> _moduleIoNodes = const {};
  bool? _fieldbusScanRequested;
  Future<void> _fieldbusGateUpdate = Future<void>.value();
  Timer? _onDemandContinuation;
  List<String> _tierSlowPaths = const [];
  List<String> _tierExcludedPaths = const [];
  Future<void> _tierUpdate = Future<void>.value();
  Set<String>? _sentSlowPaths, _sentExcludedPaths;

  // A budgeted tiered transport can renew the visible detail in its complete
  // snapshots. Leaf-by-leaf targeted sweeps otherwise outlive the Good window
  // even though the native source reads each whole record at once.
  bool get _streamsDetail =>
      _freshness != null && _client is OpcUaTieredReadClient;
  // A declared freshness budget keeps detail work off the complete-sample
  // refresh. Retain each bounded read's own start tick; reading another batch
  // must never renew an older batch or the station's liveness.
  final _onDemandSamples =
      <String, ({Object? value, Duration started, int status})>{};
  bool _onDemandReadInFlight = false;
  int _onDemandGeneration = 0;
  List<String> _lastTierPaths = const [];
  List<String> _lastTierRoots = const [];
  Set<String> _lastTierManifestPaths = const {};
  bool _lastTierConfigurationHeartbeat = false;
  // Interactive (operator-initiated) requests in flight. While > 0 the periodic
  // full-tree refresh yields the single native worker so the command's small
  // ack polls are not queued behind a full snapshot (Core §14 responsiveness).
  int _interactiveInFlight = 0;
  // §3.10.2 config manifest: synthesized browse-path values overlaid under the
  // live snapshot so the mapper sees the same tree a full publication would give.
  Map<String, Object?> _manifestValues = const {};
  Map<String, List<CfgField>> _manifestConfigByModule = const {};
  String? _manifestRevSignature; // null = never hydrated
  bool _manifestFetchInFlight = false;
  DateTime _manifestRetryAfter = DateTime.fromMillisecondsSinceEpoch(0);
  // §3.10.2 refetch coalescing: the signature we are waiting to settle, and when
  // it last moved. See [_configRevSettle].
  String? _manifestSettlingSignature;
  DateTime _manifestSignatureMovedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _rootChildren = '';
  String _namespaceUris = '';
  String _aliasSignature = '';
  final List<_MailboxOperation<dynamic>> _mailboxPending = [];
  bool _mailboxDraining = false;
  int _mailboxGeneration = 0;
  final Set<String> _activeHoldRunPaths = {};
  final Set<String> _pendingHoldRunReleases = {};
  final Set<({String unitPath, String targetPath, int value})>
      _activeManualHolds = {};
  final Set<({String unitPath, String targetPath, int value})>
      _pendingManualReleases = {};
  // One counter per hold target, bumped by every press and release. Only the
  // newest call may change that target's pending-release bookkeeping: a stale
  // acknowledgement from an earlier release must never clear a release that a
  // later press/release pair still owes the controller.
  final Map<String, int> _holdRunEpoch = {};
  final Map<({String unitPath, String targetPath, int value}), int>
      _manualHoldEpoch = {};
  bool _flushingReleases = false;

  OpcUaRepository._(this._client, this._mapper, this.refreshInterval,
      this._clock, this._now);

  /// [refreshInterval] is the cyclic poll period, and it — not the work per
  /// cycle — is what sets observed I/O staleness: a change is seen after
  /// ~interval/2 on average, ~interval worst case.
  ///
  /// 250 ms (4 Hz) measured against a live 15k-symbol PLC over ADS: the full
  /// snapshot costs ~24 ms and the on-demand fieldbus read ~5 ms, so ~29 ms of
  /// a 250 ms budget is real work — the rest was idle wait. Emission cadence
  /// tracked the requested period exactly at 500/250/125 ms, so this is not
  /// riding a limit. It was 500 ms, chosen when mapping cost ~1.1 s per refresh
  /// and dominated the cycle; that cost is now ~17 ms (see
  /// `_buildParentPaths`), which is what makes the faster poll affordable.
  ///
  /// [clock] and [now] exist so a test can own time: sample ages decide whether
  /// a value is usable, and a loaded machine must not decide that for the test.
  /// [scheme] is the endpoint's, so a failed discovery can name what to check.
  static Future<OpcUaRepository> connectWithClient(
    OpcUaSessionClient client, {
    String scheme = '',
    Duration refreshInterval = const Duration(milliseconds: 250),
    Stopwatch? clock,
    DateTime Function() now = DateTime.now,
  }) async {
    final repository = OpcUaRepository._(client, OpcUaSnapshotMapper(),
        refreshInterval, (clock ?? Stopwatch())..start(), now);
    try {
      // Apply view gating before the first acquisition. Reading the complete
      // discovered tree just to establish tiers can time out a large station
      // and expose history before its consuming view opens.
      if (client is OpcUaPathDiscoveryClient &&
          client is OpcUaTieredReadClient) {
        repository._discoveredPaths = await client.discoverPaths();
        repository._maybeUpdatePathTiers();
        await repository._tierUpdate;
      }
      await repository._refresh(propagateFailure: true);
      if (repository._projection.forest.isEmpty) {
        final keys = repository._values.keys.take(8).join(', ');
        const rule = 'The root must publish Status : ST_ModuleStatus. ';
        final snapshot =
            'Snapshot contained ${repository._values.length} value nodes'
            '${keys.isEmpty ? '' : '; first browse paths: $keys'}.';
        final onlyStandardServer = repository._values.isEmpty &&
            repository._rootChildren == '0:Server(Object)';
        // OPC UA publication rules apply to an OPC UA server only: the direct
        // one, or one behind a gateway that shows nothing but its Server node.
        if (scheme != 'opc.tcp' && !onlyStandardServer) {
          throw StateError('The controller answers, but no Fraktal root Unit '
              'was discovered. Check that the endpoint names the right '
              'controller (and port or slot) and that the Fraktal project is '
              'downloaded and running. $rule$snapshot');
        }
        final accessFiltered = onlyStandardServer &&
            repository._namespaceUris
                .contains('urn:BeckhoffAutomation:Ua:PLC1');
        throw StateError('The OPC UA server is reachable, but no Fraktal root '
            'Unit was discovered. '
            '${accessFiltered ? 'TF6100 reports that the PLC1 Data Access namespace is loaded, but the current OPC UA identity cannot browse it. Assign this identity to a TF6100 group/role with recursive browse/read access to PLC1; grant write only to the HmiRequest command mailbox. ' : 'For TF6100 TMC-Filtered publication, verify ${onlyStandardServer ? 'that this OPC UA identity has browse/read access to the configured PLC Data Access namespace, ' : ''}that the root Unit instance has the OPC.UA.DA publication attribute and that the updated Port_<ADS port>.tmc was downloaded and reloaded. '}'
            '$rule$snapshot '
            'Objects folder children: '
            '${repository._rootChildren.isEmpty ? '(none)' : repository._rootChildren}. '
            'Server namespaces: '
            '${repository._namespaceUris.isEmpty ? '(unavailable)' : repository._namespaceUris}.');
      }
      repository._startPolling();
      return repository;
    } on Object {
      await repository._close();
      rethrow;
    }
  }

  void _startPolling() {
    final period = _freshness?.pollPeriod ?? refreshInterval;
    if (_disposed || (_pollPeriod == period && (_timer?.isActive ?? false)))
      return;
    _timer?.cancel();
    _pollPeriod = period;
    if (_freshness != null) {
      final elapsed = _refreshStarted == null
          ? Duration.zero
          : _clock.elapsed - _refreshStarted!;
      final remaining = period - elapsed;
      if (const bool.fromEnvironment('fraktal.cip.trace')) {
        debugPrint('[Fraktal/Freshness] stage=poll-scheduled '
            'remainingUs=${remaining.inMicroseconds}');
      }
      _timer = Timer(remaining > Duration.zero ? remaining : Duration.zero, () {
        _timer = null;
        unawaited(_pollBudgeted());
      });
      return;
    }
    _timer = Timer.periodic(period, (_) {
      _checkFreshness();
      // Older transports yield their single worker during initial hydration
      // and operator requests. A declared budget requires periodic complete
      // samples even then: partial Ack reads cannot keep a station live.
      if (_freshness == null &&
          _manifestFetchInFlight &&
          _manifestRevSignature == null) return;
      if (_interactiveInFlight > 0 &&
          (_freshness == null || _sampleAge < _freshness!.pollPeriod)) return;
      unawaited(_refresh());
    });
  }

  Future<void> _pollBudgeted() async {
    if (_disposed) return;
    if (const bool.fromEnvironment('fraktal.cip.trace')) {
      debugPrint('[Fraktal/Freshness] stage=poll-start '
          'effectiveAgeUs=${_sampleAge.inMicroseconds}');
    }
    _checkFreshness();
    final period = _freshness!.pollPeriod;
    if (_interactiveInFlight > 0 && _sampleAge < period) {
      _timer = Timer(period - _sampleAge, () {
        _timer = null;
        unawaited(_pollBudgeted());
      });
      return;
    }
    // One acquisition at a time. If it overruns its period, resume as soon as
    // it completes rather than skipping to a later periodic-timer boundary.
    // Fast acquisitions still wait out the declared minimum period.
    await _refresh();
    _startPolling();
  }

  Future<void> _refresh({bool propagateFailure = false}) {
    if (_disposed) return Future<void>.value();
    final active = _refreshInFlight;
    if (active != null) {
      if (const bool.fromEnvironment('fraktal.cip.trace')) {
        debugPrint('[Fraktal/Freshness] stage=refresh-coalesced');
      }
      return active;
    }
    final refresh = _performRefresh(propagateFailure: propagateFailure);
    _refreshInFlight = refresh;
    _refreshInFlightSerial = ++_refreshSerial;
    return refresh.whenComplete(() {
      if (identical(_refreshInFlight, refresh)) _refreshInFlight = null;
    });
  }

  Future<void> _performRefresh({required bool propagateFailure}) async {
    try {
      // A tier promotion has several transport calls. Queue no snapshot
      // between removing its exclusion and installing its slow tier. Recheck
      // the tail in case another view changed while this update was awaited.
      final session = _client;
      final atomicTiers = session is OpcUaReadTierBatchClient &&
          (session as OpcUaReadTierBatchClient).readTiersAreAtomic;
      if (!atomicTiers) {
        Future<void> tiers;
        do {
          tiers = _tierUpdate;
          await tiers;
        } while (!identical(tiers, _tierUpdate));
      }
      if (_disposed) return;
      if (const bool.fromEnvironment('fraktal.cip.trace')) {
        debugPrint('[Fraktal/Freshness] stage=refresh-tiers-ready '
            'atomicProfile=$atomicTiers');
      }
      final started = _clock.elapsed;
      _refreshStarted = started;
      var document = await _client.snapshot();
      final snapshotReturned = _clock.elapsed;
      final readServices = [
        for (final row in document['readServices'] as List? ?? const [])
          Map<String, Object?>.from(row as Map)
      ];
      if (_disposed) return;
      final validationStarted = _clock.elapsed;
      validateCompleteOpcUaSnapshot(document);
      final validationFinished = _clock.elapsed;
      final freshness = OpcUaFreshnessBudget.parse(document);
      if (_freshness != null && freshness == null) {
        throw const FormatException('Freshness budget disappeared.');
      }
      final rpcElapsed = _clock.elapsed - started;
      final transitAge =
          freshness?.transitAllowance(document, rpcElapsed) ?? Duration.zero;
      final receivedAge = freshness == null
          ? Duration.zero
          : OpcUaFreshnessBudget.age(document['sampleAgeMs']) + transitAge;
      final receivedTick = _clock.elapsed;
      if (freshness != null) {
        document = freshness.ageDocument(document, transitAge);
      }
      final raw = document['values'];
      if (raw is! Map) throw const FormatException('Snapshot values missing.');
      var incomingValues = {
        for (final entry in raw.entries) '${entry.key}': entry.value,
      };
      // The bridge emits the full discovered `paths` once per (re)discovery;
      // subsequent snapshots carry an empty list. Keep the last non-empty set so
      // path-tier classification and the topology-base lookup stay valid between
      // discoveries. A rediscovery (reconnect/online change) always re-emits.
      final paths = document['paths'];
      var discoveredPaths = _discoveredPaths;
      if (paths is List && paths.isNotEmpty) {
        discoveredPaths = [for (final p in paths) '$p'];
      }
      final root = document['rootChildren'];
      final rootChildren = root is List ? root.join(', ') : '';
      final namespaces = document['namespaces'];
      final namespaceUris = namespaces is List ? namespaces.join(', ') : '';
      // On-demand (view-gated) data: target-read only active scopes' paths and
      // overlay under the live snapshot so the mapper sees a complete tree.
      final onDemandOverlay =
          freshness == null ? await _readActiveOnDemand() : null;
      if (_disposed) return;
      if (freshness != null) {
        final effectiveAge = receivedAge + _clock.elapsed - receivedTick;
        if (effectiveAge >= freshness.fastGood) {
          debugPrint('[Fraktal/Freshness] stage=complete-sample-rejected '
              'snapshotAwaitUs=${(snapshotReturned - started).inMicroseconds} '
              'serviceDecodeUs=${(validationStarted - snapshotReturned).inMicroseconds} '
              'validationUs=${(validationFinished - validationStarted).inMicroseconds} '
              'sourceAgeUs=${OpcUaFreshnessBudget.age(document['sampleAgeMs']).inMicroseconds} '
              'rpcUs=${rpcElapsed.inMicroseconds} '
              'responseProcessingMs=${document['responseProcessingMs']} '
              'transitUs=${transitAge.inMicroseconds} '
              'receivedAgeUs=${receivedAge.inMicroseconds} '
              'localProcessingUs=${(effectiveAge - receivedAge).inMicroseconds} '
              'effectiveAgeUs=${effectiveAge.inMicroseconds} '
              'fastGoodUs=${freshness.fastGood.inMicroseconds}'
              '${document['requestDelayUs'] is int ? ' requestDelayUs=${document['requestDelayUs']}' : ''}'
              '${document['replyWaitUs'] is int ? ' replyWaitUs=${document['replyWaitUs']}' : ''}');
          _checkFreshness();
          throw const FormatException(
              'Complete station sample is late or expired.');
        }
        // Include local processing before mapping the complete tree.
        document =
            freshness.ageDocument(document, _clock.elapsed - receivedTick);
        final current = document['values'] as Map;
        incomingValues = {
          for (final item in current.entries) '${item.key}': item.value,
        };
      }
      // §3.10.2 — overlay the hydrated config manifest UNDER the live snapshot
      // so the mapper sees the same flat tree a full publication would give
      // (live values win on any collision). _values stays raw: mailbox reads
      // and the slow-path tier must only ever see real published nodes.
      final detail = freshness == null ? null : _agedOnDemand(freshness);
      final merged = <String, Object?>{
        ..._manifestValues,
        if (onDemandOverlay != null) ...onDemandOverlay,
        if (detail != null)
          ...(detail['values'] as Map).cast<String, Object?>(),
        ...incomingValues,
      };
      final projection = _mapper.map(
        onDemandOverlay == null && _manifestValues.isEmpty && detail == null
            ? document
            : <String, Object?>{
                ...document,
                'values': merged,
                if (detail != null)
                  'dataValues': {
                    ...(detail['dataValues'] as Map),
                    ...(document['dataValues'] as Map),
                  },
              },
        configByModulePath: _manifestConfigByModule,
      );
      if (freshness != null && projection.forest.isEmpty) {
        throw const FormatException(
          'No current Good root Unit in the complete sample.',
        );
      }
      // Commit one coherent sample only after every rejection check and the
      // complete mapping have succeeded. Rejected samples retain the previous
      // timestamps, allowing the normal freshness deadline to reach DOWN.
      _readServices = readServices;
      _values = incomingValues;
      _discoveredPaths = discoveredPaths;
      _rootChildren = rootChildren;
      _namespaceUris = namespaceUris;
      if (freshness != null) {
        _freshness = freshness;
        _sampleTick = receivedTick;
        _receivedAge = receivedAge;
      }
      _projection = projection;
      if (freshness != null &&
          const bool.fromEnvironment('fraktal.cip.trace')) {
        // Qualification needs successful ages as well as refusals. Observe
        // after mapping; this never renews a timestamp or changes a limit.
        debugPrint('[Fraktal/Freshness] stage=complete-sample-mapped '
            'effectiveAgeUs=${_sampleAge.inMicroseconds} '
            'receivedAgeUs=${receivedAge.inMicroseconds} '
            'fastGoodUs=${freshness.fastGood.inMicroseconds}'
            '${document['requestDelayUs'] is int ? ' requestDelayUs=${document['requestDelayUs']}' : ''}'
            '${document['replyWaitUs'] is int ? ' replyWaitUs=${document['replyWaitUs']}' : ''}');
      }
      final aliases = _projection.discardedAliases;
      final aliasSignature = aliases.join('|');
      if (aliases.isNotEmpty && aliasSignature != _aliasSignature) {
        debugPrint('[Fraktal/Connection] stage=opcua-aliases-discarded '
            'count=${aliases.length} paths=${aliases.take(12).join(', ')}');
      }
      _aliasSignature = aliasSignature;
      _lastGood = _now();
      _maybeUpdatePathTiers();
      _updateModuleIoPaths(merged);
      _maybeFetchConfigManifest();
      _setLink(LinkState.live);
      _scheduleFreshness();
      if (_timer != null) _startPolling();
      // Same race as _setLink: this refresh may have been disposed across one of
      // the awaits above (snapshot / on-demand read / manifest hydration).
      if (_disposed) return;
      _forestController.add(_projection.forest);
      _fieldbusController.add(_projection.fieldbus);
      if (freshness != null) unawaited(_readBudgetedOnDemand());
    } on Object catch (error) {
      final age = _now().difference(_lastGood);
      _setLink((_freshness != null
              ? _sampleAge >= _freshness!.fastExpiry
              : age >= const Duration(seconds: 5))
          ? LinkState.down
          : LinkState.stale);
      if (_freshness != null) _withdrawData();
      debugPrint(
          '[Fraktal/Connection] stage=opcua-refresh-failed error=$error');
      if (propagateFailure) rethrow;
    }
  }

  // Classify the FULL discovered contract (emitted once per discovery as
  // `paths`) and push the excluded (on-demand) set to the native client. These
  // paths are never read in the cyclic snapshot — only when their owning view
  // activates the scope. Every non-excluded, non-config leaf is fast (live).
  // Re-runs when the discovered path set or the discovered root set changes
  // (first snapshot, online change, reconnect). The classifier runs over
  // `paths`, not `_values`, since excluded paths are absent from the values.
  void _maybeUpdatePathTiers() {
    // The DEPLOYED root Units only — browsePathByModulePath carries every
    // module, and the published-contract boundary is drawn at the roots
    // TF6100 publishes (`OPC.UA.DA := '1'`), not at each module under one.
    final rootBases = <String>[
      for (final root in _projection.forest)
        if (_browseBase(root.path) case final base?) base,
    ];
    // Re-run on a new path set OR on a new root set. The roots come from the
    // mapped projection, so a first snapshot that discovers paths before it
    // resolves the forest would otherwise pin an unscoped classification for
    // the whole session.
    final manifestPaths = _manifestValues.keys.toSet();
    final session = _client;
    final configurationHeartbeat = _streamsDetail &&
        session is OpcUaConfigurationReadPolicyClient &&
        (session as OpcUaConfigurationReadPolicyClient)
            .configurationContainersUseHeartbeat;
    if (listEquals(_lastTierPaths, _discoveredPaths) &&
        listEquals(_lastTierRoots, rootBases) &&
        _lastTierConfigurationHeartbeat == configurationHeartbeat &&
        setEquals(_lastTierManifestPaths, manifestPaths)) {
      return;
    }
    _lastTierPaths = List.unmodifiable(_discoveredPaths);
    _lastTierRoots = List.unmodifiable(rootBases);
    _lastTierManifestPaths = manifestPaths;
    _lastTierConfigurationHeartbeat = configurationHeartbeat;
    if (_discoveredPaths.isEmpty) return;
    final slow = <String>[];
    final excluded = <String>[];
    final onDemandByScope = <String, List<String>>{};
    var offContract = 0;
    var manifestServed = 0;
    for (final path in _discoveredPaths) {
      // Match what TF6100 publishes before asking which tier a leaf is in: a
      // path outside the published roots has no tier, because over OPC UA it has
      // no node. Excluded, never scoped — no view can ask for it.
      if (OpcUaFieldTier.isOutsidePublishedRoots(path, rootBases)) {
        excluded.add(path);
        offContract++;
        continue;
      }
      if (OpcUaFieldTier.isRequestPayload(path)) {
        excluded.add(path);
        continue;
      }
      // Exclude published static data only after its exact replacement is
      // hydrated. Bindings need not serve every static container in their
      // pages; guessing from the name removed the AB model list entirely.
      if (OpcUaFieldTier.isManifestServed(path, hydratedPaths: manifestPaths)) {
        excluded.add(path);
        manifestServed++;
        continue;
      }
      switch (OpcUaFieldTier.classify(path)) {
        case FieldTier.slow:
          slow.add(path);
        case FieldTier.onDemand:
          // On-demand data is never in the cyclic snapshot — exclude it whether
          // or not it maps to an activatable scope. A path with a scope is served
          // when its owning view activates; one without an owner (e.g. an ADS-only
          // internal sub-FB's ring) is simply never read. Previously the no-scope
          // case fell through and leaked into the fast tier — invisible over OPC UA
          // (unpublished) but ~3.5k extra cyclic reads over ADS.
          excluded.add(path);
          final scope = OpcUaFieldTier.onDemandScopeOf(path, rootBases);
          if (scope != null) {
            onDemandByScope.putIfAbsent(scope, () => []).add(path);
          }
        case FieldTier.config:
          // O8: opt-in transport policy, using the shared static-container
          // classifier. Identity/capability heuristics alone remain fast.
          if (configurationHeartbeat && OpcUaFieldTier.isManifestServed(path)) {
            slow.add(path);
          }
        case FieldTier.live:
          // Published configuration without an exact hydrated replacement
          // stays fast, as do live identity and capability leaves.
          break;
      }
    }
    _onDemandByScope = onDemandByScope;
    _invalidateOnDemand();
    debugPrint('[Fraktal/Connection] stage=opcua-read-tiers '
        'discovered=${_discoveredPaths.length} '
        'fast=${_discoveredPaths.length - slow.length - excluded.length} '
        'slow=${slow.length} excluded=${excluded.length} '
        'offContract=$offContract manifest=$manifestServed '
        'scopes=${onDemandByScope.length}');
    _tierSlowPaths = slow;
    _tierExcludedPaths = excluded;
    _publishPathTiers();
  }

  void _publishPathTiers() {
    final baseSlow = List<String>.of(_tierSlowPaths);
    final demanded =
        _streamsDetail ? _requestedOnDemandPaths().toSet() : const <String>{};
    final slow = {...baseSlow, ...demanded};
    final excluded =
        _tierExcludedPaths.where((path) => !demanded.contains(path)).toSet();
    if (setEquals(_sentSlowPaths, slow) &&
        setEquals(_sentExcludedPaths, excluded)) return;
    _sentSlowPaths = Set.unmodifiable(slow);
    _sentExcludedPaths = Set.unmodifiable(excluded);
    // Serialize updates and remove the previous promotion first. No interim
    // request may contain the same path in both slow and excluded sets.
    _tierUpdate = _tierUpdate.then((_) async {
      if (_disposed) return;
      final session = _client;
      if (session is OpcUaReadTierBatchClient &&
          (session as OpcUaReadTierBatchClient).readTiersAreAtomic) {
        await (session as OpcUaReadTierBatchClient)
            .setReadTiers(slow, excluded);
        return;
      }
      await _client.setSlowPaths(baseSlow);
      await _client.setExcludedPaths(excluded);
      await _client.setSlowPaths(slow);
    }).catchError((Object error) {
      // A refused update cannot satisfy a later identical publication.
      _sentSlowPaths = _sentExcludedPaths = null;
      _lastTierPaths = const [];
      debugPrint(
          '[Fraktal/Connection] stage=opcua-read-tiers-failed error=$error');
    });
  }

  @override
  void setFieldbusViewActive(bool active) {
    if (_disposed || _fieldbusViewActive == active) return;
    _fieldbusViewActive = active;
    _setOnDemandScopeActive(OpcUaFieldTier.fieldbusScope, active);
    // Core §10.5.1 is a diagnostic surface, so demand-gating is end-to-end: not
    // reading the topology here is only half of it — without this the PLC would
    // still poll the EtherCAT master over ADS every cycle to maintain data
    // nobody is looking at. Best-effort: a PLC that does not publish the flag
    // (older library, or a project that leaves it unmapped) simply keeps its own
    // cadence, so this must never surface as a user-visible failure.
    _syncFieldbusScanRequest();
  }

  @override
  void setModuleIoViewActive(String? modulePath) {
    if (_disposed || _moduleIoPath == modulePath) return;
    _moduleIoPath = modulePath;
    _updateModuleIoPaths({..._manifestValues, ..._values});
    _setOnDemandScopeActive(_moduleIoScope, modulePath != null);
    _syncFieldbusScanRequest();
  }

  // The full bus page and module card are independent consumers. Closing one
  // must not turn off the other, and serialized writes preserve their order.
  void _syncFieldbusScanRequest() {
    final active = _fieldbusViewActive ||
        (_moduleIoPath != null && _moduleIoChannels.isNotEmpty);
    if (_fieldbusScanRequested == active) return;
    _fieldbusScanRequested = active;
    _fieldbusGateUpdate =
        _fieldbusGateUpdate.then((_) => _setFieldbusScanRequested(active));
  }

  void _updateModuleIoPaths(Map<String, Object?> source) {
    final channels = <String>{};
    final nodes = <String>{};
    if (_moduleIoPath != null) {
      for (final entry in source.entries) {
        if (entry.value == _moduleIoPath &&
            entry.key.contains('/Topology/') &&
            entry.key.contains('/Channels') &&
            entry.key.endsWith('/ModulePath')) {
          final base = entry.key.substring(0, entry.key.lastIndexOf('/'));
          channels.add(base);
          nodes.add(base.substring(0, base.indexOf('/Channels')));
        }
      }
      // Read health only along the owning terminal's parent chain. Static
      // ParentIdx/ownership comes from the same manifest the mapper consumes.
      final nodeByIndex = <String, Map<int, String>>{};
      final parents = <String, int>{};
      for (final entry in source.entries) {
        // A non-finite index is not a parent; toInt() would throw after the
        // refresh has already committed its sample time (H4).
        if (!entry.key.contains('/Topology/') ||
            !entry.key.endsWith('/ParentIdx') ||
            entry.value is! num ||
            !(entry.value as num).isFinite) continue;
        final base = entry.key.substring(0, entry.key.lastIndexOf('/'));
        final index = RegExp(r'(?:\[|/)(\d+)\]?$').firstMatch(base);
        if (index == null) continue;
        final topology = base.substring(0, base.indexOf('/Topology/') + 9);
        nodeByIndex.putIfAbsent(
            topology, () => {})[int.parse(index.group(1)!)] = base;
        parents[base] = (entry.value as num).toInt();
      }
      for (final leaf in nodes.toList()) {
        var current = leaf;
        final visited = <String>{};
        while (visited.add(current)) {
          final parent = parents[current] ?? 0;
          if (parent == 0) break;
          final topology =
              current.substring(0, current.indexOf('/Topology/') + 9);
          final indexed = nodeByIndex[topology];
          final ancestor =
              indexed?[indexed.containsKey(0) ? parent - 1 : parent];
          if (ancestor == null) break;
          nodes.add(ancestor);
          current = ancestor;
        }
      }
    }
    if (setEquals(channels, _moduleIoChannels) &&
        setEquals(nodes, _moduleIoNodes)) return;
    _moduleIoChannels = channels;
    _moduleIoNodes = nodes;
    _syncFieldbusScanRequest();
    _invalidateOnDemand();
    _publishPathTiers();
  }

  bool _moduleIoConsumes(String path) {
    if (_moduleIoChannels.any((base) => path.startsWith('$base/'))) {
      return !path.endsWith('/Forceable'); // this surface is read-only
    }
    if (_moduleIoNodes.any(
        (base) => path == '$base/State' || path == '$base/LinkOk')) return true;
    return path.endsWith('/Topology/MappingValid') ||
        path.endsWith('/Topology/MappingDiagnostic');
  }

  /// Publishes the fieldbus-view demand gate to the PLC (`MAIN.FieldbusViewActive`).
  Future<void> _setFieldbusScanRequested(bool active) async {
    final base = _fieldbusScanFlagPath();
    if (base == null) return;
    try {
      await _write(
        base,
        OpcUaWriteType.boolean,
        active,
        // Disposal marks the link down before releasing this demand gate. The
        // shutdown OFF write must still reach the still-open transport.
        allowUnavailable: _disposed && !active,
      );
    } on Object catch (error) {
      debugPrint('[Fraktal/Connection] stage=fieldbus-gate-write-skipped '
          'active=$active error=$error');
    }
  }

  /// Browse path of the PLC's fieldbus demand gate, or null when the running PLC
  /// does not expose one. Derived from the discovered contract rather than
  /// hardcoded, so it works for any project that publishes the flag.
  String? _fieldbusScanFlagPath() {
    for (final path in _discoveredPaths) {
      if (path.endsWith('/FieldbusViewActive')) return path;
    }
    return null;
  }

  @override
  void setModuleDetailActive(String rootPath, bool active,
      {Set<String>? containers}) {
    final base = _browseBase(rootPath);
    if (base != null) {
      _setOnDemandScopeActive(base, active, containers: containers);
    }
  }

  /// Activates an on-demand data scope so the repository target-reads its paths
  /// each refresh (e.g. while the fieldbus diagnostic page is visible). A scope
  /// that is not active is never read cyclically.
  void _setOnDemandScopeActive(String scope, bool active,
      {Set<String>? containers}) {
    final next = active && containers != null
        ? Set<String>.unmodifiable(containers)
        : null;
    var changed = !setEquals(_onDemandContainersByScope[scope], next);
    if (next == null) {
      _onDemandContainersByScope.remove(scope);
    } else {
      _onDemandContainersByScope[scope] = next;
    }
    changed = (active
            ? _activeOnDemandScopes.add(scope)
            : _activeOnDemandScopes.remove(scope)) ||
        changed;
    if (changed) {
      _invalidateOnDemand();
      _publishPathTiers();
      unawaited(_refresh());
    }
  }

  /// The browse base of the fieldbus `ST_FieldbusTopology` instance, from the
  /// full discovered path set (its live members are on-demand/excluded, so it is
  /// not in `_values`). Null when no fieldbus topology is published.
  String? _discoveredTopologyBase() {
    for (final path in _discoveredPaths) {
      final index = path.indexOf('/Topology/');
      if (index >= 0) return path.substring(0, index + '/Topology'.length);
    }
    return null;
  }

  @override
  bool get fieldbusExpected => _discoveredTopologyBase() != null;

  List<String> _requestedOnDemandPaths() => <String>{
        for (final scope in _activeOnDemandScopes)
          for (final path in _onDemandByScope[scope] ?? const <String>[])
            if (_onDemandContainersByScope[scope] == null ||
                OpcUaFieldTier.demandedContainers([path])
                    .any(_onDemandContainersByScope[scope]!.contains))
              path,
        if (_moduleIoPath != null)
          for (final path in _onDemandByScope[OpcUaFieldTier.fieldbusScope] ??
              const <String>[])
            if (_moduleIoConsumes(path)) path,
      }.toList(growable: false);

  /// Target-reads the excluded paths of every active on-demand scope in one
  /// batch (bulk-read capable clients only), returning them for the snapshot
  /// overlay. Null when nothing is active or the client cannot bulk-read (the
  /// gateway keeps publishing these paths cyclically, so no overlay is needed).
  Future<Map<String, Object?>?> _readActiveOnDemand() async {
    if (_activeOnDemandScopes.isEmpty) return null;
    final session = _client;
    if (session is! OpcUaBulkReadClient) return null;
    final paths = _requestedOnDemandPaths();
    if (paths.isEmpty) return null;
    try {
      return await session.readValues(paths);
    } on Object {
      return null; // a failed on-demand read degrades to no overlay, not a fault
    }
  }

  void _invalidateOnDemand() {
    _onDemandContinuation?.cancel();
    _onDemandContinuation = null;
    _onDemandGeneration++;
    _onDemandSamples.clear();
  }

  Map<String, Object?>? _agedOnDemand(OpcUaFreshnessBudget budget) {
    if (_onDemandSamples.isEmpty) return null;
    final now = _clock.elapsed;
    return budget.ageDocument({
      'values': {
        for (final item in _onDemandSamples.entries) item.key: item.value.value,
      },
      'dataValues': {
        for (final item in _onDemandSamples.entries)
          item.key: {
            'value': item.value.value,
            'type': PublishedTagValue.good(item.value.value).typeName,
            // Bulk reads return usable scalars, or null for unavailable data.
            'status': item.value.status,
            'tier': 'slow',
            'ageMs': (now - item.value.started).inMicroseconds / 1000,
          },
      },
    }, Duration.zero);
  }

  Future<void> _readBudgetedOnDemand() async {
    final session = _client;
    if (_disposed ||
        _streamsDetail ||
        _onDemandReadInFlight ||
        _onDemandContinuation != null ||
        _interactiveInFlight > 0 ||
        _link != LinkState.live ||
        _activeOnDemandScopes.isEmpty ||
        session is! OpcUaBulkReadClient) return;
    final paths = _requestedOnDemandPaths();
    if (paths.isEmpty) return;
    _onDemandReadInFlight = true;
    final generation = _onDemandGeneration;
    final sweepStarted = _clock.elapsed;
    var completed = false;
    try {
      // One bounded RPC at a time leaves the shared transport able to serve
      // periodic complete snapshots and operator acknowledgements between
      // batches. Each reply becomes visible at the next complete snapshot.
      for (var offset = 0;
          offset < paths.length;
          offset += opcUaTargetReadBatchSize) {
        if (_disposed ||
            generation != _onDemandGeneration ||
            _interactiveInFlight > 0 ||
            _link != LinkState.live) return;
        final started = _clock.elapsed;
        final end = offset + opcUaTargetReadBatchSize < paths.length
            ? offset + opcUaTargetReadBatchSize
            : paths.length;
        final batch = paths.sublist(offset, end);
        final envelope = session is OpcUaDataValueReadClient
            ? await (session as OpcUaDataValueReadClient).readDataValues(batch)
            : null;
        final values = envelope == null
            ? await session.readValues(batch)
            : (envelope['values'] as Map).cast<String, Object?>();
        if (_disposed || generation != _onDemandGeneration) return;
        for (final path in batch) {
          var sourceAge = Duration.zero;
          var status = values[path] == null ? 0x80320000 : 0;
          if (envelope != null) {
            final source = (envelope['dataValues'] as Map)[path];
            final age = source is Map ? source['ageMs'] : null;
            final quality = source is Map ? source['status'] : null;
            if (age is! num ||
                !age.isFinite ||
                age < 0 ||
                // Beyond what a Duration holds (and a JS-safe integer).
                age > opcUaMaxDurationMicroseconds / 1000 ||
                quality is! int ||
                quality < 0 ||
                quality > 0xffffffff) {
              status = 0x80000000;
            } else {
              sourceAge = Duration(microseconds: (age * 1000).ceil());
              status = values[path] == null ? 0x80320000 : quality;
            }
          }
          _onDemandSamples[path] = (
            value: values[path],
            started: started - sourceAge,
            status: status
          );
        }
      }
      completed = true;
    } on Object {
      // Detail failure does not invalidate a separately current station
      // sample. Previously obtained detail still ages out on its own budget.
    } finally {
      _onDemandReadInFlight = false;
      // Do not add a full poll-period gap to a successful detail sweep. The
      // event-loop timer lets complete samples/commands run between bounded
      // RPCs. A fast sweep still respects the declared slow period. Failure
      // keeps the existing complete-refresh retry cadence.
      if (completed && !_disposed && generation == _onDemandGeneration) {
        final due = sweepStarted + _freshness!.slowPeriod;
        _onDemandContinuation?.cancel();
        void continueWhenDue() {
          if (_disposed || generation != _onDemandGeneration) return;
          final remaining = due - _clock.elapsed;
          if (remaining > Duration.zero) {
            // Timer durations have millisecond resolution. Round up and
            // recheck the monotonic deadline instead of starting a sweep early.
            _onDemandContinuation = Timer(
                Duration(
                    milliseconds: (remaining.inMicroseconds + 999) ~/ 1000),
                continueWhenDue);
            return;
          }
          _onDemandContinuation = null;
          unawaited(_readBudgetedOnDemand());
        }

        _onDemandContinuation = Timer(Duration.zero, continueWhenDue);
      }
    }
  }

  /// How long the published `ConfigRev` signature must hold still before a
  /// REFETCH is charged. Long enough to swallow a burst of §3.13 row
  /// discoveries at mode entry, short enough that a config write the operator
  /// just made comes back within one interaction. The first hydration ignores it.
  static const Duration _configRevSettle = Duration(milliseconds: 750);

  // §3.10.2 — fetch (or refetch) the config manifest when a root forest exists
  // and the published ConfigRev signature differs from the hydrated one. The
  // revision is seeded from PLC boot time and bumped on config writes, model
  // changes, and re-activation, so PLC restarts and config edits both refetch;
  // a reconnect alone keeps the still-valid manifest.
  void _maybeFetchConfigManifest() {
    if (readOnly && _readServices.isEmpty) return;
    if (_disposed || _manifestFetchInFlight || _projection.forest.isEmpty) {
      return;
    }
    final signature = _configRevSignature();
    // No published ConfigRev = a PLC library without the manifest protocol
    // (it still publishes everything cyclically) — nothing to fetch.
    if (signature.isEmpty) return;
    if (signature == _manifestRevSignature) return;
    if (_now().isBefore(_manifestRetryAfter)) return;
    // Coalesce a BURST of revisions into one fetch. §3.13 rows are discovered by
    // visit and each newly appended row bumps the Unit's ConfigRev, so entering a
    // mode with a long chain used to charge one full paged refetch per row —
    // AUTO (15 steps) paid roughly eight times what HOME (2 steps) did, which is
    // exactly the asymmetry the operator feels. The PLC coalesces this too
    // (FB_UnitBase._M_ChartRevCyclic), but the HMI cannot assume the PLC in front
    // of it has that library, so the client holds its own guard.
    //
    // The first hydration is exempt: there is no manifest yet, nothing to
    // coalesce, and delaying it would delay the first complete tree.
    if (_manifestRevSignature != null) {
      if (signature != _manifestSettlingSignature) {
        _manifestSettlingSignature = signature;
        _manifestSignatureMovedAt = _now();
        return; // still moving — refetch once it stops
      }
      if (_now().difference(_manifestSignatureMovedAt) <
          _configRevSettle) {
        return;
      }
    }
    _manifestFetchInFlight = true;
    unawaited(_fetchConfigManifest(signature).whenComplete(() {
      _manifestFetchInFlight = false;
    }));
  }

  String _configRevSignature() {
    final parts = <String>[];
    for (final base in _projection.browsePathByModulePath.values.toSet()) {
      // A saved record may also contain ConfigRev. Only an actual module's
      // authoritative revision invalidates the hydrated configuration.
      // Canonical Status wins; retain the direct member for older bindings.
      for (final path in ['$base/Status/ConfigRev', '$base/ConfigRev']) {
        if (_values.containsKey(path)) {
          parts.add('$path=${_values[path]}');
          break;
        }
      }
    }
    parts.sort();
    return parts.join('|');
  }

  Future<void> _fetchConfigManifest(String revSignature) async {
    final entries = <ConfigManifestEntry>[];
    for (final root in _projection.forest) {
      final base = _browseBase(root.path);
      if (base == null) continue;
      final pageBase = '$base/HmiResponse/ConfigPage';
      if (readOnly || _hasConfigurationView(root.path)) {
        final view = await _readConfigurationView(root.path);
        if (view == null) {
          _manifestRetryAfter = _now().add(const Duration(seconds: 5));
          return;
        }
        entries.addAll(_readConfigPage(pageBase,
            {for (final e in view.entries) '$pageBase/${e.key}': e.value}));
        continue;
      }
      var page = 0;
      var pageCount = 1;
      while (page < pageCount) {
        // Background fetch: generous ack window — under load (fresh handle
        // pool, large live tree) a single snapshot poll can exceed the default
        // interactive deadline, and a false timeout restarts the whole fetch.
        final response = await _queryConfigPage(root.path, page);
        if (response == null) {
          debugPrint('[Fraktal/Connection] stage=config-manifest-failed '
              'root=${root.path} page=$page');
          _manifestRetryAfter = _now().add(const Duration(seconds: 5));
          return; // signature not stored -> retried after the backoff
        }
        pageCount = _integer(response['$pageBase/PageCount']);
        entries.addAll(_readConfigPage(pageBase, response));
        page++;
      }
    }
    // A conforming Unit always exports at least its counts/policy, so an empty
    // result means the pages were not readable (naming/transport fault): do not
    // store the signature — a later refresh retries instead of silently keeping
    // an empty manifest until the next ConfigRev change.
    if (entries.isEmpty) {
      debugPrint('[Fraktal/Connection] stage=config-manifest-empty '
          'detail=pages acked but no entries parsed; will retry');
      _manifestRetryAfter = _now().add(const Duration(seconds: 5));
      return;
    }
    await _applyConfigManifest(entries, revSignature);
  }

  @override
  Future<List<CfgField>?> queryModelConfig(
      String rootPath, int modelIndex) async {
    final base = _browseBase(rootPath);
    if (base == null || modelIndex < 0) return null;
    final pageBase = '$base/HmiResponse/ConfigPage';
    if (readOnly || _hasConfigurationView(rootPath)) {
      final view =
          await _readConfigurationView(rootPath, modelOrdinal: modelIndex);
      if (view == null) return null;
      final entries = _readConfigPage(pageBase, {
        for (final e in view.entries) '$pageBase/${e.key}': e.value
      }).where((e) => e.scope == rootPath && e.modelScoped).toList();
      return configFieldsFromManifest(entries)[rootPath] ?? const [];
    }
    final entries = <ConfigManifestEntry>[];
    var page = 0;
    var pageCount = 1;
    while (page < pageCount) {
      final response =
          await _queryConfigPage(rootPath, page, model: modelIndex);
      if (response == null) return null;
      pageCount = _integer(response['$pageBase/PageCount']);
      entries.addAll(_readConfigPage(pageBase, response)
          .where((entry) => entry.scope == rootPath && entry.modelScoped));
      page++;
    }
    return configFieldsFromManifest(entries)[rootPath] ?? const [];
  }

  Future<Map<String, Object?>?> _readConfigurationView(String root,
      {int modelOrdinal = 0}) async {
    final services = _readServices
        .where((s) =>
            s['Kind'] == 1 && s['Version'] == 1 && s['RootSymbol'] == root)
        .toList();
    final client = _client;
    if (services.length != 1 || client is! OpcUaReadOnlyConfigurationClient)
      return null;
    try {
      return await (client as OpcUaReadOnlyConfigurationClient)
          .readConfigurationPage(root, modelOrdinal);
    } on Object {
      return null;
    }
  }

  bool _hasConfigurationView(String root) => _readServices.any((service) =>
      service['Kind'] == 1 &&
      service['Version'] == 1 &&
      service['RootSymbol'] == root);

  /// Capture this query's page before cleanup or a cyclic snapshot can replace
  /// the shared values. Both manifest hydration and model selection use it.
  Future<Map<String, Object?>?> _queryConfigPage(String rootPath, int page,
      {int model = 0}) async {
    final base = _browseBase(rootPath);
    if (base == null) return null;
    Map<String, Object?>? response;
    final accepted = await _request(rootPath, _HmiRequestKind.queryConfig,
        intValue: page,
        durationMs: model,
        ackTimeout: const Duration(seconds: 10),
        onResponseValues: (values) => response = Map.unmodifiable(values));
    final pageBase = '$base/HmiResponse/ConfigPage';
    if (!accepted || response == null) return null;
    final pageCount = response!['$pageBase/PageCount'];
    final entryCount = response!['$pageBase/EntryCount'];
    // The page window belongs to the binding. TwinCAT publishes 16 slots;
    // manifest gateways may publish a larger window. Bound the count by the
    // rows in this freshly read, discovered response instead of a PLC-specific
    // constant, and reject incomplete rows before hydrating any configuration.
    final capacity = response!.keys
        .where((path) =>
            path.startsWith('$pageBase/Entries') && path.endsWith('/Scope'))
        .length;
    if (pageCount is! int ||
        pageCount < 1 ||
        entryCount is! int ||
        entryCount < 0 ||
        entryCount > capacity) return null;
    final prefixes = <String>{};
    for (var i = 1; i <= entryCount; i++) {
      final prefix = _indexedPrefix(response!, '$pageBase/Entries', i);
      if (prefix == null ||
          !prefixes.add(prefix) ||
          response!['$prefix/Scope'] is! String ||
          response!['$prefix/Item'] is! String ||
          response!['$prefix/ValueText'] is! String) return null;
    }
    return response;
  }

  /// The entries of the immutable configuration page this query answered.
  List<ConfigManifestEntry> _readConfigPage(
      String pageBase, Map<String, Object?> values) {
    final entries = <ConfigManifestEntry>[];
    // Never trust the published count for the loop bound: a page holds at most
    // one entry per published Scope leaf (H5).
    final capacity = values.keys
        .where((path) =>
            path.startsWith('$pageBase/Entries') && path.endsWith('/Scope'))
        .length;
    final entryCount = min(_integer(values['$pageBase/EntryCount']), capacity);
    for (var i = 1; i <= entryCount; i++) {
      final prefix = _indexedPrefix(values, '$pageBase/Entries', i);
      if (prefix == null) continue;
      entries.add(ConfigManifestEntry(
        '${values['$prefix/Scope'] ?? ''}',
        '${values['$prefix/Item'] ?? ''}',
        '${values['$prefix/ValueText'] ?? ''}',
        writeKey: '${values['$prefix/WriteKey'] ?? ''}',
        writeRevision: _integer(values['$prefix/WriteRevision']),
        configKind: _integer(values['$prefix/ConfigKind']),
        valueType: _integer(values['$prefix/ValueType']),
        writable: values['$prefix/Writable'] == true,
        requiresReady: values['$prefix/RequiresReady'] == true,
        hasMinimum: values['$prefix/HasMinimum'] == true,
        hasMaximum: values['$prefix/HasMaximum'] == true,
        minimum: _real(values['$prefix/Minimum']),
        maximum: _real(values['$prefix/Maximum']),
        unit: '${values['$prefix/Unit'] ?? ''}',
        labelKey: '${values['$prefix/LabelKey'] ?? ''}',
        enumDomain: '${values['$prefix/EnumDomain'] ?? ''}',
        // Absent OR unread (an older PLC has no such member): legacy text.
        unitCode: values['$prefix/UnitCode'] == null
            ? null
            : _integer(values['$prefix/UnitCode']),
        enumLabelKey: '${values['$prefix/EnumLabelKey'] ?? ''}',
        // §3.8d. A PLC older than data classes publishes none of these:
        // an ABSENT level must read as unknown (-1), never as NONE, or an
        // old controller would appear to open every value to everyone.
        classId: '${values['$prefix/ClassId'] ?? ''}',
        readLevel: values.containsKey('$prefix/ReadLevel')
            ? _integer(values['$prefix/ReadLevel'])
            : -1,
        writeLevel: values.containsKey('$prefix/WriteLevel')
            ? _integer(values['$prefix/WriteLevel'])
            : -1,
        readable: values['$prefix/Readable'] != false,
        modelScoped: values['$prefix/ModelScoped'] == true,
      ));
    }
    return entries;
  }

  Future<void> _applyConfigManifest(
      List<ConfigManifestEntry> entries, String revSignature) async {
    // Derive the topology base from the DISCOVERED path set, not from _values:
    // the topology's live members (NodeCount, node State/LinkOk) are on-demand
    // and therefore excluded from _values, so scanning _values would miss it and
    // drop every #Fieldbus manifest entry.
    final topologyBase = _discoveredTopologyBase();
    _manifestValues = synthesizeManifestValues(
      entries,
      browseBaseByModulePath: _projection.browsePathByModulePath,
      topologyBase: topologyBase,
      discoveredPaths: _discoveredPaths,
    );
    _manifestConfigByModule = configFieldsFromManifest(entries);
    _manifestRevSignature = revSignature;
    debugPrint('[Fraktal/Connection] stage=config-manifest-hydrated '
        'entries=${entries.length} values=${_manifestValues.length}');
    await _refresh(); // re-map immediately with the hydrated overlay
  }

  void _setLink(LinkState value) {
    final previous = _link;
    if (_link != value) _mailboxGeneration++;
    if (_link == value) return;
    _link = value;
    if (value == LinkState.live && previous != LinkState.live) {
      unawaited(_flushMissedReleases());
    }
    // A refresh is async, so dispose() can close the controllers while one is
    // still in flight (e.g. the user leaves the page mid-request). The
    // _disposed check when the refresh STARTS cannot cover that — the state can
    // change across every await inside it — so re-check at each emit.
    if (_disposed) return;
    _linkController.add(value);
  }

  void _checkFreshness() {
    final budget = _freshness;
    if (_disposed || budget == null) return;
    if (_sampleAge < budget.fastGood) {
      // Timer durations have millisecond granularity. An early callback must
      // re-arm the deadline rather than abandon freshness during a stalled RPC.
      _scheduleFreshness();
      return;
    }
    _setLink(
        _sampleAge >= budget.fastExpiry ? LinkState.down : LinkState.stale);
    // Withdraw cached Good data as well as the operator shell. Keep canonical
    // aliases for recovery; no command may use them while the link is stale.
    _withdrawData();
    _scheduleFreshness();
  }

  void _withdrawData() {
    if (_disposed) return;
    _invalidateOnDemand();
    if (_projection.forest.isNotEmpty || _projection.fieldbus.isNotEmpty) {
      _values = const {};
      _projection = OpcUaProjection(
          forest: const [],
          fieldbus: const [],
          browsePathByModulePath: _projection.browsePathByModulePath);
      _forestController.add(const []);
      _fieldbusController.add(const []);
    }
  }

  void _scheduleFreshness() {
    _freshnessTimer?.cancel();
    final budget = _freshness;
    if (_disposed || budget == null || _sampleAge >= budget.fastExpiry) return;
    final limit =
        _sampleAge < budget.fastGood ? budget.fastGood : budget.fastExpiry;
    final remainingUs = (limit - _sampleAge).inMicroseconds;
    _freshnessTimer = Timer(
        Duration(milliseconds: (remainingUs + 999) ~/ 1000), _checkFreshness);
  }

  @override
  Stream<List<ModuleNode>> forest() async* {
    _checkFreshness();
    yield _projection.forest;
    yield* _forestController.stream;
  }

  @override
  Stream<List<BusNode>> fieldbus() async* {
    _checkFreshness();
    yield _projection.fieldbus;
    yield* _fieldbusController.stream;
  }

  @override
  Stream<LinkState> linkState() async* {
    _checkFreshness();
    yield _link;
    yield* _linkController.stream;
  }

  String? _browseBase(String modulePath) =>
      _projection.browsePathByModulePath[modulePath];

  Future<bool> _write(
    String path,
    OpcUaWriteType type,
    Object value, {
    bool allowUnavailable = false,
  }) async {
    if (readOnly) return false;
    if (!allowUnavailable) _checkFreshness();
    if (!allowUnavailable && _link != LinkState.live) return false;
    try {
      final written = await _client.write(path, type, value);
      if (!written) {
        debugPrint('[Fraktal/Connection] stage=opcua-write-refused path=$path');
      }
      return written;
    } on Object catch (error) {
      debugPrint('[Fraktal/Connection] stage=opcua-write-failed '
          'path=$path error=$error');
      return false;
    }
  }

  Future<bool> _writeBatch(
    List<OpcUaWrite> writes, {
    bool allowUnavailable = false,
    void Function(String)? onRefusal,
  }) async {
    // A refusal explains only the request that drew it.
    onRefusal?.call('');
    if (readOnly) return false;
    if (!allowUnavailable) _checkFreshness();
    if (!allowUnavailable && _link != LinkState.live) return false;
    try {
      final written = await _client.writeBatch(writes);
      if (!written) {
        debugPrint('[Fraktal/Connection] stage=opcua-write-batch-refused '
            'commit=${writes.last.path}');
      }
      return written;
    } on OpcUaRemoteException catch (error) {
      // The gateway's write-root scope refused the request before the PLC saw
      // it: a configuration answer, not a transport fault (OPCUA_TRANSPORT,
      // "WebSocket gateway protocol").
      if (error.code == 'writeScope') {
        onRefusal?.call('std.release.gatewayReadOnly');
      }
      debugPrint('[Fraktal/Connection] stage=opcua-write-batch-failed '
          'commit=${writes.last.path} error=$error');
      return false;
    } on Object catch (error) {
      debugPrint('[Fraktal/Connection] stage=opcua-write-batch-failed '
          'commit=${writes.last.path} error=$error');
      return false;
    }
  }

  Future<bool> _request(
    String unitPath,
    _HmiRequestKind kind, {
    String targetPath = '',
    String nameValue = '',
    String textValue = '',
    String user = '',
    String secret = '',
    int intValue = 0,
    bool boolValue = false,
    int durationMs = 0,
    bool serialized = true,
    bool priority = false,
    bool allowUnavailable = false,
    Duration ackTimeout = const Duration(seconds: 2),
    void Function(int)? onSequenceReserved,
    void Function(Map<String, Object?>)? onResponseValues,
    void Function(String)? onRefusal,
    void Function()? onUnconfirmed,
  }) {
    if (readOnly) return Future.value(false);
    Future<bool> perform() => _performRequest(
          unitPath,
          kind,
          targetPath: targetPath,
          nameValue: nameValue,
          textValue: textValue,
          user: user,
          secret: secret,
          intValue: intValue,
          boolValue: boolValue,
          durationMs: durationMs,
          ackTimeout: ackTimeout,
          allowUnavailable: allowUnavailable,
          onSequenceReserved: onSequenceReserved,
          onResponseValues: onResponseValues,
          onRefusal: onRefusal,
          onUnconfirmed: onUnconfirmed,
        );
    if (!serialized) return perform();
    return _queueMailbox(
      perform,
      interactive: kind != _HmiRequestKind.queryConfig || durationMs != 0,
      priority: priority,
    );
  }

  Future<T> _queueMailbox<T>(
    Future<T> Function() operation, {
    required bool interactive,
    bool priority = false,
  }) {
    if (interactive) _interactiveInFlight++;
    final queued = _MailboxOperation<T>(operation, interactive, priority);
    if (priority) {
      final lastPriority = _mailboxPending.lastIndexWhere(
        (operation) => operation.priority,
      );
      _mailboxPending.insert(lastPriority + 1, queued);
    } else {
      _mailboxPending.add(queued);
    }
    // Match the former Future-chain boundary: callers may finish committing the
    // refresh (including LinkState.live) before the operation examines state.
    scheduleMicrotask(_drainMailbox);
    return queued.result.future;
  }

  Future<void> _drainMailbox() async {
    if (_mailboxDraining) return;
    _mailboxDraining = true;
    try {
      while (_mailboxPending.isNotEmpty) {
        final queued = _mailboxPending.removeAt(0);
        try {
          queued.complete(await queued.operation());
        } on Object catch (error, stackTrace) {
          queued.completeError(error, stackTrace);
        } finally {
          if (queued.interactive) _interactiveInFlight--;
          if (queued.interactive &&
              _interactiveInFlight == 0 &&
              _link == LinkState.live &&
              _client is OpcUaBulkReadClient) {
            unawaited(_refresh());
          }
        }
      }
    } finally {
      _mailboxDraining = false;
      // An operation may have been queued between the empty check and here.
      if (_mailboxPending.isNotEmpty) scheduleMicrotask(_drainMailbox);
    }
  }

  Future<bool> _performRequest(
    String unitPath,
    _HmiRequestKind kind, {
    required String targetPath,
    required String nameValue,
    required String textValue,
    required String user,
    required String secret,
    required int intValue,
    required bool boolValue,
    required int durationMs,
    required Duration ackTimeout,
    required bool allowUnavailable,
    void Function(int)? onSequenceReserved,
    void Function(Map<String, Object?>)? onResponseValues,
    void Function(String)? onRefusal,
    void Function()? onUnconfirmed,
  }) async {
    _checkFreshness();
    final base = _browseBase(unitPath);
    if (base == null || (!allowUnavailable && _link != LinkState.live)) {
      debugPrint(
        '[Fraktal/Connection] stage=opcua-request-unavailable '
        'kind=${kind.name} unit=$unitPath link=${_link.name}',
      );
      return false;
    }
    final request = '$base/HmiRequest';
    final observedRequest = _integer(_values['$request/Sequence']);
    final observedAck = _integer(_values['$base/HmiResponse/AckSequence']);
    var previous = _requestSequenceByMailbox.putIfAbsent(
      request,
      // Request is the committed input, possibly awaiting its ack. Counters
      // wrap, so numeric max would choose the old 0xffffffff over the new 0.
      () =>
          (_values.containsKey('$request/Sequence')
              ? observedRequest
              : observedAck) &
          0xffffffff,
    );
    if (_values.containsKey('$request/Sequence')) {
      final distance = (observedRequest - previous) & 0xffffffff;
      if (distance > 0 && distance < 0x80000000) {
        previous = observedRequest & 0xffffffff;
      }
    }
    // Reserve before the attempt. If the connection is lost after commit, the
    // outcome is ambiguous and this sequence must never be reused or replayed.
    final sequence = (previous + 1) & 0xffffffff;
    _requestSequenceByMailbox[request] = sequence;
    onSequenceReserved?.call(sequence);
    debugPrint('[Fraktal/Connection] stage=opcua-request-start '
        'kind=${kind.name} unit=$unitPath sequence=$sequence');
    final writes = <OpcUaWrite>[
      OpcUaWrite('$request/Kind', OpcUaWriteType.int32, kind.index),
      OpcUaWrite('$request/TargetPath', OpcUaWriteType.string, targetPath),
      OpcUaWrite('$request/NameValue', OpcUaWriteType.string, nameValue),
      OpcUaWrite('$request/TextValue', OpcUaWriteType.string, textValue),
      OpcUaWrite('$request/User', OpcUaWriteType.string, user),
      OpcUaWrite('$request/Secret', OpcUaWriteType.string, secret),
      OpcUaWrite('$request/IntValue', OpcUaWriteType.int32, intValue),
      OpcUaWrite('$request/BoolValue', OpcUaWriteType.boolean, boolValue),
      OpcUaWrite('$request/DurationMs', OpcUaWriteType.uint32, durationMs),
      // Sequence is the commit marker and is deliberately written last.
      OpcUaWrite('$request/Sequence', OpcUaWriteType.uint32, sequence),
    ];
    if (!await _writeBatch(
      writes,
      allowUnavailable: allowUnavailable,
      onRefusal: onRefusal,
    )) {
      debugPrint(
        '[Fraktal/Connection] stage=opcua-request-commit-failed '
        'kind=${kind.name} sequence=$sequence',
      );
      return false;
    }
    // A degraded-link release is best-effort: once the commit is written its
    // purpose is achieved, but no acknowledgement can be collected until LIVE.
    // The caller is told the commit was not acknowledged, so a hold release
    // stays pending and is confirmed again once the link is LIVE.
    if (allowUnavailable && (_link != LinkState.live || _disposed)) {
      onUnconfirmed?.call();
      return true;
    }

    // A bulk-read-capable client polls the three ack leaves in one targeted
    // service call — a full snapshot per poll costs seconds on a large live
    // tree and starves the ack window. Other transports keep the legacy
    // shared-refresh poll.
    final session = _client;
    final bulk = session is OpcUaBulkReadClient ? session : null;
    final ackPath = '$base/HmiResponse/AckSequence';
    final acceptedPath = '$base/HmiResponse/Accepted';
    final diagnosticPath = '$base/HmiResponse/Diagnostic';
    final deadline = _now().add(ackTimeout);
    while (_now().isBefore(deadline) &&
        _link == LinkState.live &&
        !_disposed) {
      int ack;
      bool accepted;
      String diagnostic;
      if (bulk != null) {
        Map<String, Object?> read;
        try {
          read = await bulk.readValues([ackPath, acceptedPath, diagnosticPath]);
        } on Object {
          read = const {};
        }
        ack = _integer(read[ackPath]);
        accepted = read[acceptedPath] == true;
        diagnostic = '${read[diagnosticPath] ?? ''}';
      } else {
        await _refresh();
        ack = _integer(_values[ackPath]);
        accepted = _values[acceptedPath] == true;
        diagnostic = '${_values[diagnosticPath] ?? ''}';
      }
      if (ack == sequence) {
        debugPrint('[Fraktal/Connection] stage=opcua-request-ack '
            'kind=${kind.name} sequence=$sequence accepted=$accepted '
            'diagnostic=$diagnostic');
        // Fast-path consumers read the response payload from _values; pull the
        // kind's payload subtree in one more targeted read so they see THIS
        // acknowledgement's data, not the last snapshot's.
        Map<String, Object?> responseValues = const {};
        if (bulk != null && accepted) {
          final followUp = _ackFollowUpPaths(kind, base);
          if (followUp.isNotEmpty) {
            try {
              final extra = await bulk.readValues(followUp);
              responseValues = extra;
              if (extra.isNotEmpty) _values = {..._values, ...extra};
            } on Object {
              // Page consumers receive no payload and report unavailable;
              // an earlier model's values cannot stand in for this reply.
            }
          }
        }
        if (accepted && onResponseValues != null) {
          onResponseValues(bulk == null ? _values : responseValues);
        }
        // Keep what the PLC SAID, not just whether it agreed. A refusal
        // carries a reason, and reporting "the transport is unavailable" for a
        // request the controller answered promptly sends everyone looking at
        // the network instead of reading the answer.
        onRefusal?.call(accepted ? '' : diagnostic);
        await _write(
            '$request/Kind', OpcUaWriteType.int32, _HmiRequestKind.none.index);
        return accepted;
      }
      await Future<void>.delayed(
          Duration(milliseconds: bulk != null ? 20 : 30));
    }
    debugPrint('[Fraktal/Connection] stage=opcua-request-timeout '
        'kind=${kind.name} sequence=$sequence');
    // No acknowledgement at all: this one really is a transport answer.
    onRefusal?.call('');
    return false;
  }

  @override
  Future<bool> login(String rootPath, String user, String secret) async {
    if (readOnly) return false;
    // A LOGIN mailbox acknowledgement means the PLC consumed the request; it
    // does not mean the access provider accepted the credentials. The access
    // manager publishes the authoritative outcome. A bounded asynchronous
    // provider may publish LoginBusy while checking the sampled credentials.
    int? loginSequence;
    final consumed = await _request(
      rootPath,
      _HmiRequestKind.login,
      user: user,
      secret: secret,
      onSequenceReserved: (sequence) => loginSequence = sequence,
    );
    if (!consumed) {
      throw StateError('Login request was not consumed by the access provider');
    }
    final base = _browseBase(rootPath);
    if (base == null) return false;
    final hasResultSequence =
        _values.containsKey('$base/Access/LoginResultSequence');
    final paths = [
      '$base/Access/CurrentUser',
      '$base/Access/CurrentLevel',
      '$base/Access/LoginFailed',
      if (_values.containsKey('$base/Access/LoginBusy'))
        '$base/Access/LoginBusy',
      if (hasResultSequence) '$base/Access/LoginResultSequence',
    ];
    // Background providers declare their result budget. Synchronous/older
    // providers keep the existing six-second wait; cap malformed budgets.
    final declaredTimeout = _integer(_values['$base/Access/LoginTimeoutMs']);
    final timeoutMs = declaredTimeout > 0 && declaredTimeout <= 600000
        ? declaredTimeout
        : 6000;
    final budget = Duration(milliseconds: timeoutMs);
    final elapsed = Stopwatch()..start();
    while (elapsed.elapsed < budget && _link == LinkState.live && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final remaining = budget - elapsed.elapsed;
      if (remaining <= Duration.zero) break;
      final client = _client;
      if (client is OpcUaBulkReadClient) {
        try {
          final read = await client.readValues(paths).timeout(remaining);
          if (paths.any((p) => !read.containsKey(p))) continue;
          _values = {..._values, ...read};
        } on Object {
          continue;
        }
      } else {
        await _refresh().timeout(remaining);
      }
      if (_values['$base/Access/LoginBusy'] == true) continue;
      if (hasResultSequence &&
          (_integer(_values['$base/Access/LoginResultSequence']) &
                  0xffffffff) !=
              loginSequence) {
        continue;
      }
      final failed = _values['$base/Access/LoginFailed'] == true;
      final level = _integer(_values['$base/Access/CurrentLevel']);
      final currentUser = '${_values['$base/Access/CurrentUser'] ?? ''}';
      final authenticated =
          !failed && level > AccessLevel.none.index && currentUser == user;
      // An empty/old session is not a credential rejection. Only an explicit
      // provider failure settles failure, including correlated providers.
      if (!authenticated && !failed) continue;
      debugPrint('[Fraktal/Connection] stage=opcua-login-result '
          'authenticated=$authenticated level=$level loginFailed=$failed');
      return authenticated;
    }
    if (_link != LinkState.live) {
      throw StateError('Connection lost while waiting for the login result');
    }
    throw TimeoutException('Access provider login result timed out', budget);
  }

  @override
  Future<void> logout(String rootPath) async {
    await _request(rootPath, _HmiRequestKind.logout);
  }

  @override
  Future<bool> setMode(String unitPath, UnitMode mode) =>
      _request(unitPath, _HmiRequestKind.setMode, intValue: mode.index);

  @override
  Future<bool> setModel(String rootPath, String modelCode) async {
    final ok = await _request(rootPath, _HmiRequestKind.setModel,
        textValue: modelCode);
    // A changeover rewrites recipe/config leaves (the slow tier); pull them now.
    if (ok) {
      unawaited(_client.refreshSlowPaths().then((_) {}, onError: (_, __) {}));
    }
    return ok;
  }

  @override
  Future<bool> start(String unitPath) =>
      _request(unitPath, _HmiRequestKind.start);

  @override
  Future<bool> stop(String unitPath) =>
      _request(unitPath, _HmiRequestKind.stop, priority: true);

  @override
  Future<bool> controlOn(String unitPath) =>
      _request(unitPath, _HmiRequestKind.controlOn);

  @override
  Future<bool> controlOff(String unitPath) =>
      _request(unitPath, _HmiRequestKind.controlOff, priority: true);

  @override
  Future<bool> operatorReset(String unitPath) async {
    var ackedDuringRefresh = 0;
    final accepted = await _request(unitPath, _HmiRequestKind.operatorReset,
        onResponseValues: (_) => ackedDuringRefresh = _refreshSerial);
    // The PLC acknowledged the reset before any snapshot shows the closed
    // alarm. The refresh that follows every interactive request coalesces
    // into one already in flight, and a refresh that started before the
    // acknowledgement may have sampled the station before the reset: the Run
    // button would stay amber on it for a whole poll period. Take one more
    // complete sample after it.
    final active = _refreshInFlight;
    if (accepted &&
        active != null &&
        _refreshInFlightSerial <= ackedDuringRefresh &&
        !_disposed) {
      unawaited(active.then((_) => null, onError: (Object _) => null).then(
          (_) => _disposed || _link != LinkState.live ? null : _refresh()));
    }
    return accepted;
  }

  @override
  Future<bool> lampTest(String unitPath) =>
      _request(unitPath, _HmiRequestKind.lampTest);

  @override
  Future<bool> setDecisionAnswer(String unitPath, int option) =>
      _request(unitPath, _HmiRequestKind.decisionAnswer, intValue: option);

  @override
  Future<bool> setAccessLevel(
          String rootPath, GatedAction action, AccessLevel level) =>
      _request(rootPath, _HmiRequestKind.setAccessLevel,
          intValue: action.index, textValue: '${level.index}');

  @override
  Future<bool> setSessionTimeout(String rootPath, Duration timeout) =>
      _request(rootPath, _HmiRequestKind.setSessionTimeout,
          durationMs: timeout.inMilliseconds);

  @override
  Future<bool> manualCommand(String unitPath, String targetPath, int value) =>
      _request(unitPath, _HmiRequestKind.manualCommand,
          targetPath: targetPath, intValue: value);

  @override
  Future<bool> manualHeld(
    String unitPath,
    String targetPath,
    int value,
    bool held,
  ) =>
      _manualHeld(unitPath, targetPath, value, held);

  Future<bool> _manualHeld(
    String unitPath,
    String targetPath,
    int value,
    bool held, {
    bool serialized = true,
  }) async {
    // A read-only HMI never commands, so it never owes a release either.
    if (readOnly) return false;
    final hold = (unitPath: unitPath, targetPath: targetPath, value: value);
    final epoch = (_manualHoldEpoch[hold] ?? 0) + 1;
    _manualHoldEpoch[hold] = epoch;
    if (held) {
      _activeManualHolds.add(hold);
      _pendingManualReleases.remove(hold);
    } else {
      _activeManualHolds.remove(hold);
      _pendingManualReleases.add(hold);
    }
    var unconfirmed = false;
    final accepted = await _request(
      unitPath,
      _HmiRequestKind.manualHeld,
      targetPath: targetPath,
      intValue: value,
      boolValue: held,
      priority: true,
      serialized: serialized,
      allowUnavailable: !held,
      onUnconfirmed: () => unconfirmed = true,
    );
    if (_manualHoldEpoch[hold] == epoch) {
      _settleHoldRelease(
        _pendingManualReleases,
        hold,
        held: held,
        confirmed: accepted && !unconfirmed,
      );
    }
    return accepted;
  }

  /// Settles a target's pending release after the NEWEST call for it answered.
  /// A press that may have latched, or a release that was not acknowledged,
  /// leaves a release owed; only an acknowledged release clears it.
  void _settleHoldRelease<T>(
    Set<T> pending,
    T target, {
    required bool held,
    required bool confirmed,
  }) {
    if (!confirmed) {
      // A press: the latch outcome is ambiguous. A release: it may not have
      // reached the controller.
      pending.add(target);
    } else if (!held) {
      pending.remove(target);
    }
  }

  @override
  Future<bool> setRunStyle(String unitPath, RunStyle style) =>
      _request(unitPath, _HmiRequestKind.setRunStyle, intValue: style.index);

  @override
  Future<void> stepRequest(String unitPath) async {
    await _request(unitPath, _HmiRequestKind.stepRequest);
  }

  @override
  Future<void> setHoldRun(String unitPath, bool held) =>
      _setHoldRun(unitPath, held);

  Future<void> _setHoldRun(
    String unitPath,
    bool held, {
    bool serialized = true,
  }) async {
    if (readOnly) return;
    final epoch = (_holdRunEpoch[unitPath] ?? 0) + 1;
    _holdRunEpoch[unitPath] = epoch;
    if (held) {
      _activeHoldRunPaths.add(unitPath);
      _pendingHoldRunReleases.remove(unitPath);
    } else {
      _activeHoldRunPaths.remove(unitPath);
      _pendingHoldRunReleases.add(unitPath);
    }
    var unconfirmed = false;
    final accepted = await _request(
      unitPath,
      _HmiRequestKind.setHoldRun,
      boolValue: held,
      priority: true,
      serialized: serialized,
      allowUnavailable: !held,
      onUnconfirmed: () => unconfirmed = true,
    );
    // A failed acknowledgement has an ambiguous commit outcome. Remember a
    // release rather than assuming the request never reached the controller.
    if (_holdRunEpoch[unitPath] == epoch) {
      _settleHoldRelease(
        _pendingHoldRunReleases,
        unitPath,
        held: held,
        confirmed: accepted && !unconfirmed,
      );
    }
  }

  // One failed target does not abandon the rest, and a target the operator
  // pressed again since the snapshot is skipped: its new hold owns it now.
  Future<void> _flushMissedReleases() async {
    if (_flushingReleases || _disposed || _link != LinkState.live) return;
    _flushingReleases = true;
    try {
      for (final path in _pendingHoldRunReleases.toList()) {
        if (_disposed || _link != LinkState.live) return;
        if (!_pendingHoldRunReleases.contains(path) ||
            _activeHoldRunPaths.contains(path)) {
          continue;
        }
        await setHoldRun(path, false);
      }
      for (final hold in _pendingManualReleases.toList()) {
        if (_disposed || _link != LinkState.live) return;
        if (!_pendingManualReleases.contains(hold) ||
            _activeManualHolds.contains(hold)) {
          continue;
        }
        await manualHeld(hold.unitPath, hold.targetPath, hold.value, false);
      }
    } finally {
      _flushingReleases = false;
    }
  }

  @override
  Future<ReleaseReport> releaseReportStart(String unitPath) async {
    Map<String, Object?>? response;
    var refusal = '';
    final accepted = await _request(
      unitPath,
      _HmiRequestKind.releaseStart,
      onResponseValues: (values) => response = Map.unmodifiable(values),
      onRefusal: (value) => refusal = value,
    );
    return _readReleaseReport(
      unitPath,
      accepted,
      values: response,
      refusal: refusal,
    );
  }

  @override
  Future<ReleaseReport> releaseReportManual(
      String unitPath, String targetPath, int commandValue) async {
    Map<String, Object?>? response;
    var refusal = '';
    final accepted = await _request(
      unitPath,
      _HmiRequestKind.releaseManual,
      targetPath: targetPath,
      intValue: commandValue,
      onResponseValues: (values) => response = Map.unmodifiable(values),
      onRefusal: (value) => refusal = value,
    );
    return _readReleaseReport(
      unitPath,
      accepted,
      values: response,
      refusal: refusal,
    );
  }

  @override
  Future<ReleaseReport> releaseReportAction(
      String unitPath, GatedAction action) async {
    Map<String, Object?>? response;
    var refusal = '';
    final accepted = await _request(
      unitPath,
      _HmiRequestKind.releaseAction,
      intValue: action.index,
      onResponseValues: (values) => response = Map.unmodifiable(values),
      onRefusal: (value) => refusal = value,
    );
    return _readReleaseReport(
      unitPath,
      accepted,
      values: response,
      refusal: refusal,
    );
  }

  /// Response payloads follow the exact discovered subtree. Bindings may use
  /// flat or container array names and publish different optional members.
  List<String> _ackFollowUpPaths(_HmiRequestKind kind, String base) {
    final String subtree;
    switch (kind) {
      case _HmiRequestKind.releaseStart:
      case _HmiRequestKind.releaseManual:
      case _HmiRequestKind.releaseAction:
        subtree = '$base/HmiResponse/Report/';
      case _HmiRequestKind.queryConfig:
        subtree = '$base/HmiResponse/ConfigPage/';
      case _HmiRequestKind.operatorReset:
        // The block the reset closed, and the Unit status it releases, so
        // anything reading _values before the next snapshot sees them.
        final published =
            _discoveredPaths.isEmpty ? _values.keys : _discoveredPaths;
        return [
          for (final path in published)
            if (path == '$base/AlarmLog/Blocking' ||
                path.startsWith('$base/Status/'))
              path
        ];
      default:
        return const [];
    }
    final published =
        _discoveredPaths.isEmpty ? _values.keys : _discoveredPaths;
    return [
      for (final path in published)
        if (path.startsWith(subtree)) path
    ];
  }

  ReleaseReport _readReleaseReport(
    String unitPath,
    bool requestAccepted, {
    Map<String, Object?>? values,
    String refusal = '',
  }) {
    final base = _browseBase(unitPath);
    if (base == null || !requestAccepted) {
      // A station that answered and refused told us why. Saying "the
      // transport is unavailable" there is not a vaguer version of the truth,
      // it is a different and wrong claim - the PLC is reachable and
      // answering, and the operator is sent to look at the network.
      final reason =
          refusal.isNotEmpty ? refusal : 'std.release.transportUnavailable';
      return ReleaseReport(false, [ReleaseReason(reason, ReleaseKind.other)]);
    }
    final payload = values ?? const <String, Object?>{};
    final response = '$base/HmiResponse/Report';
    final released = payload['$response/Released'] == true;
    final count = _integer(payload['$response/Count']).clamp(0, payload.length);
    final reasons = <ReleaseReason>[];
    for (var i = 1; i <= count; i++) {
      final prefix = _indexedPrefix(payload, '$response/Reasons', i);
      if (prefix == null) continue;
      reasons.add(ReleaseReason(
        '${payload['$prefix/Description'] ?? ''}',
        _enumAt(ReleaseKind.values, _integer(payload['$prefix/Kind']),
            ReleaseKind.other),
        bypassable: payload['$prefix/Bypassable'] == true,
        reasonCode: currentReasonCode(_integer(payload['$prefix/ReasonCode']),
            '${payload['$prefix/Description'] ?? ''}'),
        sourcePath: '${payload['$prefix/SourcePath'] ?? ''}',
      ));
    }
    debugPrint('[Fraktal/Connection] stage=opcua-release-report '
        'unit=$unitPath released=$released count=$count '
        'mappedReasons=${reasons.length}');
    return ReleaseReport(released, reasons);
  }

  @override
  Future<bool> resetOee(String unitPath) =>
      _request(unitPath, _HmiRequestKind.resetOee);

  @override
  Future<bool> writeConfig(String nodePath, CfgField field, String value,
      {int modelIndex = 0}) async {
    final capability = _configCapability(nodePath, field.writeKey);
    if (capability == null ||
        capability.writeRevision != field.writeRevision ||
        !capability.hasWriteCapability ||
        !capability.accepts(value)) {
      return false;
    }
    // Another model's record is not the running recipe: READY does not apply
    // to it (the PLC decides the same way).
    final model = capability.modelScoped ? modelIndex : 0;
    final root = _findModule(_owningRoot(nodePath));
    if (capability.requiresReady &&
        model == 0 &&
        root?.state != ExecState.ready) return false;
    final ok = await _request(
        _owningRoot(nodePath), _HmiRequestKind.writeConfig,
        targetPath: nodePath,
        intValue: capability.writeRevision,
        nameValue: capability.writeKey,
        textValue: value.trim(),
        durationMs: model);
    // A config write changes a slow-tier leaf; refresh it now instead of waiting
    // for the heartbeat so the operator sees the new value promptly.
    if (ok) {
      unawaited(_client.refreshSlowPaths().then((_) {}, onError: (_, __) {}));
    }
    return ok;
  }

  CfgField? _configCapability(String nodePath, String writeKey) {
    final node = _findModule(nodePath);
    if (node == null) return null;
    for (final field in node.config) {
      if (field.writeKey == writeKey) return field;
    }
    return null;
  }

  ModuleNode? _findModule(String path) {
    ModuleNode? visit(ModuleNode node) {
      if (node.path == path) return node;
      for (final child in node.children) {
        final found = visit(child);
        if (found != null) return found;
      }
      return null;
    }

    for (final root in _projection.forest) {
      final found = visit(root);
      if (found != null) return found;
    }
    return null;
  }

  @override
  Future<bool> shelveAlarm(String unitPath, String sourcePath,
          String description, Duration duration) =>
      _request(unitPath, _HmiRequestKind.shelveAlarm,
          targetPath: sourcePath,
          textValue: description,
          durationMs: duration.inMilliseconds);

  @override
  Future<bool> unshelveAlarm(
          String unitPath, String sourcePath, String description) =>
      _request(unitPath, _HmiRequestKind.unshelveAlarm,
          targetPath: sourcePath, textValue: description);

  @override
  Future<bool> forceChannel(String rootPath, String channelPath,
          {required bool force,
          bool boolValue = false,
          double analogValue = 0}) =>
      _request(rootPath, _HmiRequestKind.forceChannel,
          targetPath: channelPath,
          boolValue: force,
          textValue: boolValue ? 'true' : 'false',
          nameValue: '$analogValue');

  @override
  Future<String> registerPanel(String rootPath, HmiPanel panel) async {
    final refusal = await _panelRequest(
        rootPath, _HmiRequestKind.registerPanel, PanelRequest.ident(panel),
        panel: panel, text: PanelRequest.endpoint(panel));
    if (refusal.isEmpty) _refreshPanels();
    return refusal;
  }

  @override
  Future<String> removePanel(String rootPath, String panelId) async {
    final refusal = await _panelRequest(
        rootPath, _HmiRequestKind.removePanel, panelId);
    if (refusal.isEmpty) _refreshPanels();
    return refusal;
  }

  @override
  Future<String> panelHeartbeat(String rootPath, HmiPanel panel) =>
      _panelRequest(
          rootPath, _HmiRequestKind.panelHeartbeat, panel.panelId,
          panel: panel, text: PanelRequest.heartbeat(panel));

  Future<String> _panelRequest(
      String rootPath, _HmiRequestKind kind, String ident,
      {HmiPanel? panel, String text = ''}) async {
    if (readOnly) return 'std.release.gatewayReadOnly';
    var refusal = '';
    final accepted = await _request(rootPath, kind,
        nameValue: ident,
        textValue: text,
        intValue: panel?.port ?? 0,
        durationMs: panel?.flags ?? 0,
        onRefusal: (value) => refusal = value);
    if (accepted) return '';
    return refusal.isEmpty ? kPanelNoAnswer : refusal;
  }

  /// The table is on the slow tier; show the change an operator just made.
  void _refreshPanels() =>
      unawaited(_client.refreshSlowPaths().then((_) {}, onError: (_, __) {}));

  @override
  Future<bool> setClassLevel(String rootPath, String classId, AccessLevel level,
          {required bool forWrite}) =>
      _request(rootPath, _HmiRequestKind.setClassLevel,
          nameValue: classId, intValue: level.index, boolValue: forWrite);

  // ---- Core §3.8b parameter sets ----------------------------------------------
  // Each operation is a CONFIG_SET-gated mailbox request; the answer (the listing,
  // one export line) is published on the root and target-read right after the
  // acknowledgement - it is on-demand data, never part of the cyclic snapshot.

  Future<Map<String, Object?>> _readRootLeaves(
      String rootPath, List<String> leaves) async {
    final base = _browseBase(rootPath);
    if (base == null) return const {};
    final candidates = <String>{
      ..._onDemandByScope[base] ?? const <String>[],
      ..._values.keys,
    };
    final paths = [
      for (final path in candidates)
        if (leaves.any((leaf) => path.startsWith('$base/$leaf'))) path,
    ];
    if (paths.isEmpty) return const {};
    final session = _client;
    if (session is OpcUaBulkReadClient) {
      try {
        return await session.readValues(paths);
      } on Object {
        return const {};
      }
    }
    return {for (final path in paths) path: _values[path]};
  }

  @override
  Future<List<ConfigSetInfo>?> listConfigSets(String rootPath) {
    return _queueMailbox(() async {
      final base = _browseBase(rootPath);
      if (base == null) return null;
      if (!await _request(
        rootPath,
        _HmiRequestKind.listConfigSets,
        serialized: false,
      )) {
        return null;
      }
      final values = await _readRootLeaves(rootPath, const ['ConfigSet']);
      final reportedCount = _integer(values['$base/ConfigSetCount']);
      if (reportedCount < 0) {
        return null; // the answer was not readable: say so, not "none"
      }
      final count = reportedCount.clamp(0, values.length);
      final sets = <ConfigSetInfo>[];
      for (var i = 1; i <= count; i++) {
        final prefix = _indexedPrefix(values, '$base/ConfigSets', i);
        if (prefix == null) continue;
        final created = values['$prefix/CreatedAt'];
        sets.add(
          ConfigSetInfo(
            name: '${values['$prefix/SetName'] ?? ''}',
            rootIdentity: '${values['$prefix/RootIdentity'] ?? ''}',
            kind: _enumAt(
              CfgKind.values,
              _integer(values['$prefix/Kind']),
              CfgKind.stationCfg,
            ),
            modelCode: '${values['$prefix/ModelCode'] ?? ''}',
            recordCount: _integer(values['$prefix/RecordCount']),
            configRev: _integer(values['$prefix/ConfigRev']),
            createdAt: parsePlcDateTime(created),
            timeSynchronized: values['$prefix/TimeSynchronized'] == true,
          ),
        );
      }
      return sets;
    }, interactive: true);
  }

  @override
  Future<bool> saveConfigSet(String rootPath, String name, CfgKind kind) =>
      _request(rootPath, _HmiRequestKind.saveConfigSet,
          textValue: name, intValue: kind.index);

  @override
  Future<bool> loadConfigSet(String rootPath, String name) =>
      _request(rootPath, _HmiRequestKind.loadConfigSet, textValue: name);

  @override
  Future<bool> deleteConfigSet(String rootPath, String name) =>
      _request(rootPath, _HmiRequestKind.deleteConfigSet, textValue: name);

  @override
  Future<bool> createModel(String rootPath, String code,
          {int sourceModel = 0, String sourceSet = ''}) =>
      _request(rootPath, _HmiRequestKind.createModel,
          nameValue: code,
          intValue: sourceModel,
          textValue: sourceSet,
          boolValue: sourceSet.isNotEmpty);

  @override
  Future<String?> exportCurrentConfig(String rootPath, CfgKind kind,
          {int modelIndex = 0}) =>
      _export(rootPath, 'current-${kind.name}',
          kind: kind, modelIndex: modelIndex);

  @override
  Future<String?> exportConfigSet(String rootPath, String name) =>
      _export(rootPath, name);

  static final _exportRandom = Random.secure();

  Future<String?> _export(String rootPath, String name,
      {CfgKind? kind, int modelIndex = 0}) {
    final generation = _mailboxGeneration;
    return _queueMailbox(
        () => _exportDocument(rootPath, name,
            kind: kind, modelIndex: modelIndex, generation: generation),
        interactive: true);
  }

  Future<String?> _exportDocument(String rootPath, String name,
      {CfgKind? kind, int modelIndex = 0, required int generation}) async {
    final base = _browseBase(rootPath);
    if (base == null) return null;
    final token = kind == null
        ? ''
        : List.generate(
            4,
            (_) => _exportRandom
                .nextInt(0x100000000)
                .toRadixString(16)
                .padLeft(8, '0')).join();
    final lines = <String>[];
    var total = 0;
    for (var line = 0; line <= total; line++) {
      if (_disposed ||
          generation != _mailboxGeneration ||
          _link != LinkState.live) return null;
      final current = kind != null && line == 0;
      if (!await _request(
          rootPath,
          current
              ? _HmiRequestKind.exportCurrentConfig
              : _HmiRequestKind.exportConfigSet,
          serialized: false,
          textValue: name,
          nameValue: token,
          intValue: current ? kind.index : line,
          durationMs: current ? modelIndex : 0)) {
        return null; // refused - an export is never shipped with a hole
      }
      final values =
          await _readRootLeaves(rootPath, const ['ConfigSetDocument']);
      final text = '${values['$base/ConfigSetDocument'] ?? ''}';
      if (text.isEmpty) return null;
      if (line == 0) total = _integer(values['$base/ConfigSetDocumentLines']);
      // A defensive bound, not a binding's set size: TwinCAT ships
      // PL_Fraktal.MAX_SET_RECORDS = 32 but a station may raise it, and the
      // Allen-Bradley host adapter serves up to 64 records.
      if (total < 0 || total > _maxConfigSetDocumentLines) return null;
      lines.add(text);
    }
    return lines.join('\n');
  }

  @override
  Future<bool> importConfigSet(String rootPath, String document) {
    final generation = _mailboxGeneration;
    return _queueMailbox(
        () => _importConfigSetDocument(rootPath, document, generation),
        interactive: true);
  }

  Future<bool> _importConfigSetDocument(
      String rootPath, String document, int generation) async {
    final lines = document
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty ||
        lines.any((line) => line.length > kConfigSetImportLineMax)) {
      return false;
    }
    for (var i = 0; i < lines.length; i++) {
      final pieces = configSetLinePieces(lines[i]);
      for (var p = 0; p < pieces.length; p++) {
        if (_disposed ||
            generation != _mailboxGeneration ||
            _link != LinkState.live) return false;
        final last = p == pieces.length - 1;
        if (!await _request(rootPath, _HmiRequestKind.importConfigSet,
            serialized: false,
            textValue: pieces[p],
            intValue: last ? 0 : 1,
            boolValue: last && i == lines.length - 1)) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  Future<bool> acknowledgeConfigRestore(String rootPath) =>
      _request(rootPath, _HmiRequestKind.ackConfigRestore);

  @override
  Future<String> configSetRejection(String rootPath) async {
    final base = _browseBase(rootPath);
    if (base == null) return '';
    // A refusal can precede the next cyclic snapshot. Read its named record
    // directly so the dialog explains this attempt, including over AB.
    var values = _values;
    final session = _client;
    if (session is OpcUaBulkReadClient) {
      try {
        values = {
          ...values,
          ...await session.readValues([
            '$base/ConfigPersist/LastRejectScope',
            '$base/ConfigPersist/LastRejectKey',
          ])
        };
      } on Object {
        // Retain the last available explanation when the connection drops.
      }
    }
    final scope = '${values['$base/ConfigPersist/LastRejectScope'] ?? ''}';
    final key = '${values['$base/ConfigPersist/LastRejectKey'] ?? ''}';
    return [scope, key].where((part) => part.isNotEmpty).join(' / ');
  }

  String _owningRoot(String path) {
    for (final root in _projection.forest) {
      if (path == root.path || path.startsWith('${root.path}.'))
        return root.path;
    }
    return path;
  }

  @override
  void dispose() => unawaited(_close());

  Future<void> _close() async {
    if (_disposed) return;
    _disposed = true;
    _link = LinkState.down;
    _mailboxGeneration++;
    _invalidateOnDemand();
    _timer?.cancel();
    _freshnessTimer?.cancel();
    // Releases are the only writes allowed after disposal begins. They go
    // straight to the transport, not behind a slow mailbox request that is
    // still in flight, inside a bounded best-effort window; the controller
    // deadline remains the backstop if the transport is already gone.
    try {
      await Future.wait<void>([
        for (final path in {..._activeHoldRunPaths, ..._pendingHoldRunReleases})
          _setHoldRun(path, false, serialized: false),
        for (final hold in {..._activeManualHolds, ..._pendingManualReleases})
          _manualHeld(hold.unitPath, hold.targetPath, hold.value, false,
              serialized: false),
      ]).timeout(const Duration(seconds: 2));
    } on Object {
      // Disposal must continue even when the release transport fails.
    }
    unawaited(_forestController.close());
    unawaited(_fieldbusController.close());
    unawaited(_linkController.close());
    _fieldbusViewActive = false;
    _moduleIoPath = null;
    if (_fieldbusScanRequested == true) _syncFieldbusScanRequest();
    try {
      await _fieldbusGateUpdate.timeout(const Duration(seconds: 2));
    } on Object {
      // A stalled gate write must not keep the session open.
    }
    await _client.close();
  }
}

class _MailboxOperation<T> {
  final Future<T> Function() operation;
  final bool interactive;
  final bool priority;
  final Completer<T> result = Completer<T>();

  _MailboxOperation(this.operation, this.interactive, this.priority);

  void complete(T value) {
    if (!result.isCompleted) result.complete(value);
  }

  void completeError(Object error, StackTrace stackTrace) {
    if (!result.isCompleted) result.completeError(error, stackTrace);
  }
}

/// A defensive upper bound on one exported parameter-set document's lines.
const _maxConfigSetDocumentLines = 1024;

int _integer(Object? value) =>
    value is num && value.isFinite ? value.toInt() : -1;
double _real(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : 0;
T _enumAt<T>(List<T> values, int index, T fallback) =>
    index >= 0 && index < values.length ? values[index] : fallback;

String? _indexedPrefix(
  Map<String, Object?> values,
  String base,
  int oneBasedIndex,
) {
  bool hasChildren(String candidate) =>
      values.keys.any((key) => key.startsWith('$candidate/'));
  final zeroBased = _repositoryIndexedAlternatives(base, 0).any(hasChildren);
  final index = zeroBased ? oneBasedIndex - 1 : oneBasedIndex;
  for (final candidate in _repositoryIndexedAlternatives(base, index)) {
    if (hasChildren(candidate)) return candidate;
  }
  return null;
}

List<String> _repositoryIndexedAlternatives(String base, int index) {
  final separator = base.lastIndexOf('/');
  final member = separator < 0 ? base : base.substring(separator + 1);
  return [
    '$base/$index',
    '$base[$index]',
    // TF6100 inserts an ARRAY container before repeating the member browse
    // name on each element: Entries/Entries[1], Reasons/Reasons[1], and so on.
    '$base/$member[$index]',
    '$base/$member/$index',
  ];
}
