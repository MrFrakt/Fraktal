/// App-wide state (pure ChangeNotifier — no packages). Holds the forest, tree
/// selection/expansion, theme index (level-gated), and the collapsed-rail flag.
library;

import 'dart:async';
import 'module_view_state.dart';
import 'package:flutter/foundation.dart';
import '../data/panel_platform.dart';
import '../data/plc_repository.dart';
import '../domain/hmi_panel.dart';
import '../domain/module_node.dart';
import '../domain/fieldbus.dart';
import '../domain/connection_settings.dart'
    show ConnectionSettings, kDefaultThemeIndex;
import '../domain/types.dart';
import '../localization/reason_catalog.g.dart';
import '../content/module_content_controller.dart';
import '../diagnostics/hmi_log.dart';
import 'field_notes_controller.dart';
import 'hmi_clock.dart';
import 'cluster_controller.dart';
import 'content_sync.dart';
import 'panel_address_log.dart';
import '../localization/localization_controller.dart';
import '../ui/on_screen_keyboard.dart';
import '../ui/app_theme.dart' show ControlScale, UiMetrics;

class HmiConfig {
  /// Theme changing is HMI-local config, gated by a minimum access level
  /// (default: open) — HMI_CONTRACT 'Tree & theming'.
  final AccessLevel themeMinLevel;

  /// Closing the application is deliberately gated higher than theming: on a
  /// machine panel it removes the operator's view of the process. The level is
  /// editable per deployment (a locked cabinet may want ADMIN; a desk station
  /// may want it open) and defaults to TECHNICIAN.
  final AccessLevel closeAppMinLevel;

  /// **Additional** HMI-local floors for two machine actions the PLC already
  /// gates (§7.7 `MANUAL` / `ALARM_RESET`).
  ///
  /// These can only ever *tighten*: the published PLC policy is still consulted
  /// and the PLC re-checks every request, so a panel can require more than the
  /// PLC does but never less. That matters because a shared panel on the shop
  /// floor may warrant stricter rules than the same PLC allows from an
  /// engineering station. Default `NONE` = defer entirely to the PLC, which is
  /// the behaviour before these existed.
  final AccessLevel manualMinLevel;
  final AccessLevel alarmResetMinLevel;

  const HmiConfig({
    this.themeMinLevel = AccessLevel.none,
    this.closeAppMinLevel = AccessLevel.technician,
    this.manualMinLevel = AccessLevel.none,
    this.alarmResetMinLevel = AccessLevel.none,
  });

  /// The HMI-local floor for [action], or null when this panel adds none.
  AccessLevel? localFloor(GatedAction action) => switch (action) {
        GatedAction.manual => manualMinLevel,
        GatedAction.alarmReset => alarmResetMinLevel,
        _ => null,
      };
}

class AppState extends ChangeNotifier {
  final _moduleViews = <String, ModuleViewState>{};
  final trends = ModuleTrendCache();

  ModuleViewState moduleView(String path) =>
      _moduleViews.putIfAbsent(path, ModuleViewState.new);

  final PlcRepository repo;
  final HmiConfig config;
  final LocalizationController localization;
  final ModuleContentController content;

  /// Field notes and their media (cluster spec §6, §7). Kept apart from
  /// [content]: saving a note is not a layout publish.
  final FieldNotesController notes;

  /// Display target captured from the settings that created this repository.
  /// It changes only with a new connection, never with edits in the wizard.
  final String? connectedEndpoint;

  /// Persisted UI prefs change hook — the bootstrap wires this to save settings,
  /// so a theme/keyboard change survives reconnect (AppState is rebuilt/connect).
  final VoidCallback? _onUiPrefsChanged;
  bool floatingKeyboard;

  /// Operator-selectable control size (touch targets, icons, rail, tree rows).
  /// Panel pixel density varies widely, so the same 48 px target is comfortable
  /// on one screen and fiddly on another — gloves make it worse.
  ControlScale controlScale;

  /// In-app on-screen keyboard for touch panels (Core O9: minimum surface, no
  /// package). Owned here so the Shell overlay and every TouchTextField share one.
  final OnScreenKeyboardController keyboard = OnScreenKeyboardController();

  /// Panel-host services (close app, fullscreen, keep-awake). Injectable so a
  /// test can substitute a recording double.
  final PanelPlatform panel;

  /// This panel's part in the HMI cluster. Owned by the app's start screen, as
  /// it outlives a reconnect. Null in an embedded host without one.
  final ClusterController? cluster;

  /// Layouts and settings between the cluster's panels; comes with [cluster].
  final ContentSync? contentSync;

  /// §7.7-style gate for quitting the HMI — see [HmiConfig.closeAppMinLevel].
  bool get mayCloseApp =>
      panel.canCloseApp && session.level.index >= config.closeAppMinLevel.index;

  /// The PLC's published policy for [action] AND this panel's local floor.
  ///
  /// **Always use this instead of `session.permits(...)` for a gated machine
  /// action.** The PLC remains authoritative — it re-checks every request and
  /// can still refuse — but a panel may be configured to require more (see
  /// [HmiConfig.manualMinLevel]). Because both must pass, an HMI-local setting
  /// can never grant something the PLC denies.
  bool permitsLocal(GatedAction action, {AccessSession? forSession}) {
    if (repo.readOnly &&
        action != GatedAction.dataRead &&
        action != GatedAction.alarmHistory) return false;
    final active = forSession ?? session;
    if (!active.permits(action)) return false;
    final floor = config.localFloor(action);
    return floor == null || active.level.index >= floor.index;
  }

  /// Quit the application. Returns false when refused (insufficient level or an
  /// unsupported host), so the caller can explain rather than silently no-op.
  Future<bool> closeApp() async {
    if (!mayCloseApp) return false;
    await panel.closeApp();
    return true;
  }

  factory AppState(
    PlcRepository repo, {
    HmiConfig config = const HmiConfig(),
    LocalizationController? localization,
    ModuleContentController? content,
    FieldNotesController? notes,
    int initialThemeIndex = kDefaultThemeIndex,
    bool initialFloatingKeyboard = true,
    ControlScale initialControlScale = ControlScale.compact,
    VoidCallback? onUiPrefsChanged,
    PanelPlatform? panel,
    String? connectedEndpoint,
    ClusterController? cluster,
    ContentSync? contentSync,
  }) {
    final resolvedLocalization = localization ?? LocalizationController();
    return AppState._(
      repo,
      config,
      resolvedLocalization,
      content ?? ModuleContentController(localization: resolvedLocalization),
      notes ?? FieldNotesController(),
      initialThemeIndex,
      initialFloatingKeyboard,
      initialControlScale,
      onUiPrefsChanged,
      panel ?? createPanelPlatform(),
      connectedEndpoint,
      cluster,
      contentSync,
    );
  }

  AppState._(
      this.repo,
      this.config,
      this.localization,
      this.content,
      this.notes,
      int initialThemeIndex,
      bool initialFloatingKeyboard,
      ControlScale initialControlScale,
      this._onUiPrefsChanged,
      this.panel,
      this.connectedEndpoint,
      this.cluster,
      this.contentSync)
      : themeIndex = initialThemeIndex,
        floatingKeyboard = initialFloatingKeyboard,
        controlScale = initialControlScale {
    keyboard.enabled = floatingKeyboard;
    keyboard.applyMetrics(UiMetrics.of(controlScale));
    _sub = repo.forest().listen((f) {
      final byPath = <String, ModuleNode>{};
      final duplicatePaths = <String>[];
      for (final root in f) {
        if (byPath.containsKey(root.path)) {
          duplicatePaths.add(root.path);
        } else {
          byPath[root.path] = root;
        }
      }
      if (duplicatePaths.isNotEmpty) {
        debugPrint('[Fraktal/Forest] duplicate root paths discarded: '
            '${duplicatePaths.join(', ')}');
      }
      forest = byPath.values.toList(growable: false);
      if (forest.isEmpty) {
        trends.pauseAll();
      } else {
        final present = <String, bool>{};
        bool exists(String path) => present.putIfAbsent(
            path, () => forest.any((root) => root.find(path) != null));
        trends.removeWhere((path, tab, buffer) => !exists(path));
        _moduleViews.removeWhere((path, _) => !exists(path));
      }
      // A scoped root the PLC no longer publishes leaves the scope, or the
      // tree's scope picker would hold a value none of its items carry (H11).
      if (_scopedRoot != null &&
          forest.isNotEmpty &&
          !forest.any((root) => root.path == _scopedRoot)) {
        scopedRoot = null;
      }
      final selectionVisible = forest.any(
          (root) => selectedPath != null && root.find(selectedPath!) != null);
      // An empty forest can be a temporary withdrawal of stale PLC values.
      // Keep navigation intent, never cached nodes or session permissions: the
      // connection owner gates the shell and selected/session derive from f.
      // Only a populated replacement forest proves the selection was removed.
      if (!selectionVisible && forest.isNotEmpty) {
        selectedPath = forest.first.path;
        scopedRoot = null;
        showOverview = true;
      }
      final panels = panelRegistry;
      if (panels != null) panelAddressLog.observe(panels, hmiNow());
      cluster?.observe(repo, panels, live: link == LinkState.live);
      _syncOnDemandScopes();
      notifyListeners();
    });
    content.addListener(_pruneTrends);
    _linkSub = repo.linkState().listen((s) {
      link = s;
      if (s != LinkState.live) trends.pauseAll();
      cluster?.observe(repo, panelRegistry, live: s == LinkState.live);
      notifyListeners();
    });
    _busSub = repo.fieldbus().listen((b) {
      fieldbus = b;
      notifyListeners();
    });
  }

  late final dynamic _sub;
  late final dynamic _linkSub;
  late final dynamic _busSub;
  List<BusNode> fieldbus = const [];
  bool showFieldbus = false; // Modules view vs Fieldbus view
  ReleaseReport?
      releaseReport; // §7.8 active 'why blocked' report (null = panel hidden)
  String releaseTitle = '';
  bool releaseLoading = false;
  Future<ReleaseReport> Function()?
      _releaseQuery; // re-run at a controlled rate while the panel is open
  Timer? _releaseTimer;
  // The query whose fetch is in flight. A different query (another control
  // tapped) starts at once instead of being dropped behind it (M23).
  Future<ReleaseReport> Function()? _releaseInFlight;
  bool _disposed = false;
  LinkState link = LinkState.connecting;
  bool showOverview =
      true; // land on the plant overview (dashboard-first pattern)
  List<ModuleNode> forest = const [];
  String? selectedPath;
  String? _scopedRoot;
  // Null shows the entire forest. A scope change retires local chart data.
  String? get scopedRoot => _scopedRoot;
  set scopedRoot(String? path) {
    if (path != _scopedRoot) trends.clear();
    _scopedRoot = path;
  }
  final Set<String> expanded = {};

  /// Roots the operator folded. A root starts open, so it is tracked by the
  /// opposite set from [expanded].
  final Set<String> collapsedRoots = {};

  /// Whether the tree shows [path]'s children. A root is open until folded.
  bool isExpanded(String path) => rootOf(path)?.path == path
      ? !collapsedRoots.contains(path)
      : expanded.contains(path);
  bool railCollapsed = false;
  int themeIndex; // index into kThemes (app_theme.dart); see kDefaultThemeIndex

  ModuleNode? get selected {
    for (final r in visibleRoots) {
      final hit = r.find(selectedPath ?? '');
      if (hit != null) return hit;
    }
    return null;
  }

  ModuleNode? rootOf(String path) {
    for (final r in forest) {
      if (path == r.path || path.startsWith('${r.path}.')) return r;
    }
    return null;
  }

  /// The selected device follows its nearest Unit's mode. Access and model
  /// ownership stay with the root. Only resolve paths in the current snapshot.
  ModuleNode? owningUnitOf(String path) {
    ModuleNode? visit(ModuleNode node, ModuleNode? owner) {
      final unit = node.isUnit ? node : owner;
      if (node.path == path) return unit;
      for (final child in node.children) {
        final found = visit(child, unit);
        if (found != null) return found;
      }
      return null;
    }

    for (final root in visibleRoots) {
      final found = visit(root, null);
      if (found != null) return found;
    }
    return null;
  }

  List<ModuleNode> get visibleRoots => scopedRoot == null
      ? forest
      : forest.where((r) => r.path == scopedRoot).toList();

  /// Core §3.10.3 - the controller's panel registry, read once however many
  /// roots publish it. Null when the station keeps none.
  PanelRegistry? get panelRegistry {
    for (final root in forest) {
      final panels = root.panels;
      if (panels != null && panels.present) return panels;
    }
    return null;
  }

  final PanelAddressLog panelAddressLog = PanelAddressLog();

  // The owner may lie outside this panel's assignment; then its session is not
  // visible here and the PLC alone decides.
  AccessSession? get _registrySession =>
      rootOf(panelRegistry?.ownerPath ?? '')?.access;

  /// Whether the PLC would accept a registry change from this session.
  bool get permitsRegistryChange =>
      _registrySession?.permits(GatedAction.accessPolicy) ?? true;

  /// ACCESS_POLICY is at its shipped NONE: anybody on the network can register
  /// a panel, so cluster trust is network trust (cluster spec §3.2).
  bool get registryIsOpen {
    final required = _registrySession?.required ?? const <AccessLevel>[];
    final gate = GatedAction.accessPolicy.index;
    return gate < required.length && required[gate] == AccessLevel.none;
  }

  bool get repoReadOnly {
    final source = repo;
    return source is PlcRepositoryWritePolicy &&
        (source as PlcRepositoryWritePolicy).readOnly;
  }

  AccessSession get session =>
      rootOf(selectedPath ?? '')?.access ?? const AccessSession();

  void select(String path, {String? tabId}) {
    if (tabId != null) {
      final view = moduleView(path);
      view.selectedTabId = tabId;
      view.navigationRevision++;
    }
    selectedPath = path;
    showOverview = false;
    // An alarm or a link can select a module outside the Fieldbus page or
    // the scoped root; showing it means leaving both (M9).
    showFieldbus = false;
    if (_scopedRoot != null && rootOf(path)?.path != _scopedRoot) {
      scopedRoot = null;
    }
    _syncOnDemandScopes();
    notifyListeners();
  }

  void openOverview() {
    showOverview = true;
    showFieldbus = false;
    _syncOnDemandScopes();
    notifyListeners();
  }

  void setFieldbusView(bool on) {
    showFieldbus = on;
    showOverview = false;
    _syncOnDemandScopes();
    notifyListeners();
  }

  // Activates the on-demand (view-gated) read scopes for the current view so the
  // direct OPC UA transport only reads a module's large drill-down rings/trends
  // while its detail is open, and I/O only for a visible consuming view.
  // A no-op on transports that publish everything cyclically. Idempotent — the
  // repository ignores unchanged scopes.
  String? _activeDetailRoot;
  String? _activeDetailModule;
  void _syncOnDemandScopes() {
    // A module detail is shown when a specific module is selected and neither
    // the plant overview nor the fieldbus page is active.
    final detailRoot = (!showOverview && !showFieldbus)
        ? rootOf(selectedPath ?? '')?.path
        : null;
    final detailModule = detailRoot == null ? null : selectedPath;
    if (detailRoot == _activeDetailRoot && detailModule == _activeDetailModule)
      return;
    repo.setModuleIoViewActive(null);
    if (_activeDetailRoot != null) {
      repo.setModuleDetailActive(_activeDetailRoot!, false);
    }
    if (detailRoot != null) {
      // The selected tab declares its demand after mounting. Do not fetch
      // every closed tab's rings while waiting for that first frame.
      repo.setModuleDetailActive(detailRoot, true, containers: const {});
    }
    _activeDetailRoot = detailRoot;
    _activeDetailModule = detailModule;
  }

  void setModuleDetailContainers(String modulePath, Set<String> containers,
      {bool includeIo = false}) {
    if (_activeDetailRoot == null || _activeDetailModule != modulePath) return;
    repo.setModuleDetailActive(_activeDetailRoot!, true,
        containers: containers);
    repo.setModuleIoViewActive(includeIo ? modulePath : null);
  }

  /// §7.8 — surface why an action is blocked (persistent panel). Pure query.
  Future<void> showReleaseReportStart(String unitPath) async {
    await _showReleaseReport(
      title: 'std.release.startBlocked',
      query: () => repo.releaseReportStart(unitPath),
    );
  }

  Future<void> showReleaseReportManual(
      String unitPath, String targetPath, int commandValue) async {
    await _showReleaseReport(
      title: 'std.release.manualBlocked',
      query: () => repo.releaseReportManual(unitPath, targetPath, commandValue),
    );
  }

  Future<void> showReleaseReportAction(
      String unitPath, GatedAction action, String title) async {
    await _showReleaseReport(
      title: title,
      query: () => repo.releaseReportAction(unitPath, action),
    );
  }

  /// Explain an unavailable authored action without querying a missing target.
  void showLocalReleaseReason(String title, String reason) {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    final report = ReleaseReport(false, [ReleaseReason(reason, ReleaseKind.other)]);
    _releaseQuery = () async => report;
    releaseTitle = title;
    releaseReport = report;
    releaseLoading = false;
    notifyListeners();
  }

  bool get releasePanelVisible => _releaseQuery != null;

  Future<void> _showReleaseReport({
    required String title,
    required Future<ReleaseReport> Function() query,
  }) async {
    _releaseTimer?.cancel();
    _releaseQuery = query;
    releaseTitle = title;
    releaseReport = null;
    releaseLoading = true;
    notifyListeners();
    await _refreshRelease();
    if (!_disposed && identical(_releaseQuery, query)) {
      _releaseTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _refreshRelease(),
      );
    }
  }

  /// §7.8 — keep the panel live without coupling a mailbox query to every
  /// repository snapshot. OPC UA query acknowledgements themselves publish a
  /// snapshot, so snapshot-driven re-querying creates an unbounded feedback loop.
  Future<void> _refreshRelease() async {
    final query = _releaseQuery;
    if (_disposed || query == null || identical(_releaseInFlight, query)) {
      return;
    }
    _releaseInFlight = query;
    try {
      final r = await query();
      if (!_disposed && identical(_releaseQuery, query)) {
        releaseReport = r;
        releaseLoading = false;
        notifyListeners();
      }
    } on Object {
      if (!_disposed && identical(_releaseQuery, query)) {
        releaseReport = const ReleaseReport(false, [
          ReleaseReason('std.release.transportUnavailable', ReleaseKind.other),
        ]);
        releaseLoading = false;
        notifyListeners();
      }
    } finally {
      if (identical(_releaseInFlight, query)) _releaseInFlight = null;
    }
  }

  void clearRelease() {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    releaseReport = null;
    _releaseQuery = null;
    releaseLoading = false;
    notifyListeners();
  }

  /// All active events across the forest, worst-first — for the global banner.
  List<AlarmEvent> get allActiveEvents {
    final out = <AlarmEvent>[];
    void walk(ModuleNode n) {
      out.addAll(n.activeEvents.where((e) => e.state != AlarmState.closed));
      for (final c in n.children) walk(c);
    }

    for (final r in forest) walk(r);
    out.sort((a, b) => b.severity.index - a.severity.index);
    return out;
  }

  /// Core §7.5.2 — the station's ACTIVE commissioning/engineering gates, one
  /// entry per gate, for the permanent banner.
  ///
  /// Matched by the generated reason SYMBOL rather than by a literal code, so
  /// the number stays owned by the PLC `E_Reason` enum (§8.8) and this cannot
  /// drift from it. Deliberately does NOT filter shelved events: the reason is
  /// rationalized as not suppressible (§8.9), and a banner that could be
  /// silenced would defeat the one property this annunciation exists to have.
  ///
  /// Every root raises its own event for a station-wide gate, so entries are
  /// deduplicated by gate description — a two-Unit station shows one line per
  /// gate, not one per Unit.
  List<AlarmEvent> get activeEngineeringGates {
    final seen = <String>{};
    final out = <AlarmEvent>[];
    for (final event in allActiveEvents) {
      if (!isCommissioningGateReason(event.reasonCode)) continue;
      if (seen.add(event.description)) out.add(event);
    }
    return out;
  }

  /// §3.8b — every root whose durability needs saying, in tree order.
  ///
  /// Not deduplicated the way [activeEngineeringGates] is: a gate is a
  /// station-wide build constant, but durability is per root. Two roots can
  /// lose different images from different stores, and collapsing them would
  /// hide one of the two paths an engineer has to go and look at.
  ///
  /// Scoped to [visibleRoots], so an HMI assigned a subset of the forest never
  /// annunciates a root it does not own and could not acknowledge anyway.
  List<ModuleNode> get rootsNeedingDurabilityAttention => [
        for (final root in visibleRoots)
          if (root.configPersist?.needsAttention ?? false) root,
      ];

  /// §3.8b — accept that a root's retained image is gone. ENGINEER-gated and
  /// re-checked by the PLC, which is the authority; this only asks.
  Future<bool> acknowledgeConfigRestore(String rootPath) =>
      repo.acknowledgeConfigRestore(rootPath);

  void toggleExpand(String path) {
    final set = rootOf(path)?.path == path ? collapsedRoots : expanded;
    set.contains(path) ? set.remove(path) : set.add(path);
    notifyListeners();
  }

  void toggleRail() {
    railCollapsed = !railCollapsed;
    notifyListeners();
  }

  void _pruneTrends() {
    trends.removeWhere((path, tabId, buffer) {
      final node = rootOf(path)?.find(path);
      if (node == null) return forest.isNotEmpty;
      final tab = content.tabsFor(path, const ModuleTabCapabilities(),
          typeKey: node.typeKey).where((item) => item.id == tabId).firstOrNull;
      return tab?.controls.any(buffer.matches) != true;
    });
  }

  void scopeTo(String? rootPath) {
    if (rootPath != null && !forest.any((root) => root.path == rootPath)) {
      return;
    }
    scopedRoot = rootPath;
    // The selection follows the scope, so the detail, its on-demand reads
    // and the access session all belong to the root on screen (H11).
    if (rootPath != null && rootOf(selectedPath ?? '')?.path != rootPath) {
      selectedPath = rootPath;
    }
    _syncOnDemandScopes();
    notifyListeners();
  }

  /// Level-gated theme change (returns false when the session is insufficient).
  bool setTheme(int i) {
    if (session.level.index < config.themeMinLevel.index) return false;
    if (i == themeIndex) return true;
    themeIndex = i;
    notifyListeners();
    _onUiPrefsChanged?.call();
    return true;
  }

  /// Level-gated control-size change — same gate as the theme, since both are
  /// HMI-local presentation config (HMI_CONTRACT 'Tree & theming').
  bool setControlScale(ControlScale scale) {
    if (session.level.index < config.themeMinLevel.index) return false;
    if (scale == controlScale) return true;
    controlScale = scale;
    keyboard.applyMetrics(UiMetrics.of(scale));
    notifyListeners();
    _onUiPrefsChanged?.call();
    return true;
  }

  /// Toggle the floating on-screen keyboard. Persisted alongside the theme.
  /// Cluster spec §2: an ADMIN on this panel switches camera capture; the
  /// change is logged with user and time and saved with the panel settings,
  /// never with the customization bundle.
  bool setMediaCaptureEnabled(bool enabled) {
    if (session.level != AccessLevel.admin) return false;
    if (notes.captureEnabled == enabled) return true;
    notes.captureEnabled = enabled;
    hmiLog('settings: media capture ${enabled ? 'enabled' : 'disabled'} by '
        '${session.user.isEmpty ? 'admin' : session.user} at '
        '${DateTime.now().toUtc().toIso8601String()}');
    notifyListeners();
    _onUiPrefsChanged?.call();
    return true;
  }

  /// The "Cluster update" switch (cluster spec §2, §5.0): ADMIN on this panel,
  /// logged. '' when it is as asked, else why it was not changed.
  ///
  /// Switching on brings this panel together with the others first; [ask]
  /// answers what they changed differently. Declined, the panel leaves again
  /// and shows what it showed before.
  Future<String> setClusterUpdate(bool enabled,
      {ClusterSettings? as, ReviewAsk? ask}) async {
    final controller = cluster;
    if (controller == null) return 'std.panels.unsupported';
    if (session.level != AccessLevel.admin) return 'std.settings.adminOnly';
    final user = session.user.isEmpty ? 'admin' : session.user;
    final refusal = enabled
        ? await _joinCluster(controller, as ?? controller.settings, ask)
        : await controller.switchOff();
    hmiLog('settings: cluster update ${enabled ? 'on' : 'off'} by $user at '
        '${DateTime.now().toUtc().toIso8601String()}: '
        '${refusal.isEmpty ? 'done' : refusal}');
    return refusal;
  }

  Future<String> _joinCluster(ClusterController controller,
      ClusterSettings settings, ReviewAsk? ask) async {
    final sync = contentSync;
    if (sync == null) return controller.switchOn(settings);
    final refusal =
        await sync.whileJoining(() => controller.switchOn(settings));
    if (refusal.isNotEmpty) return refusal;
    if (await sync.reconcile(ask ?? (_) async => null)) return '';
    final stays = await controller.switchOff();
    return stays.isEmpty ? 'std.panels.joinDeclined' : stays;
  }

  /// The panel's media quota (cluster spec §6.4), ADMIN only, logged.
  bool setMediaQuotaMiB(int mib) {
    if (session.level != AccessLevel.admin) return false;
    // The same bounds a restart applies, so the value set is the value kept
    // and a quota of zero or less is never configured (L10).
    mib = mib.clamp(ConnectionSettings.minMediaQuotaMiB,
        ConnectionSettings.maxMediaQuotaMiB);
    final bytes = mib * 1024 * 1024;
    if (bytes == notes.quotaBytes) return true;
    notes.configure(
        panelId: notes.panelId,
        quotaBytes: bytes,
        captureEnabled: notes.captureEnabled);
    hmiLog('settings: media quota set to $mib MiB by '
        '${session.user.isEmpty ? 'admin' : session.user}');
    notifyListeners();
    _onUiPrefsChanged?.call();
    return true;
  }

  void setFloatingKeyboard(bool enabled) {
    if (floatingKeyboard == enabled) return;
    floatingKeyboard = enabled;
    keyboard.setEnabled(enabled);
    notifyListeners();
    _onUiPrefsChanged?.call();
  }

  @override
  void dispose() {
    // A release query still awaiting must neither notify nor start its
    // refresh timer once the state is gone (H10).
    _disposed = true;
    _releaseQuery = null;
    content.removeListener(_pruneTrends);
    _releaseTimer?.cancel();
    _sub.cancel();
    _linkSub.cancel();
    _busSub.cancel();
    cluster?.detach(repo);
    repo.dispose();
    super.dispose();
  }
}
