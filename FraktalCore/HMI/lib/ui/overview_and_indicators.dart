/// Widgets closing the audit gaps: current-step card (§6.5/§6.9), step Pareto
/// (§8.11.4), plant overview dashboard, global alarm banner, connection chip.
library;

import 'dart:async';

import '../localization/localized_text.dart';
import 'package:flutter/material.dart';
import 'theme_surfaces.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../state/app_state.dart';
import 'app_theme.dart';
import 'timing_chart_filters.dart';
import 'control_readout.dart';
import '../content/module_layout.dart';
import 'theme_chrome.dart';
import 'hmi_icons.dart';
import 'field_notes/fault_notes.dart';
import 'field_notes/note_sheets.dart' show NoteBadge;
import '../localization/reason_catalog.g.dart' show isCommissioningGateReason;

/// §6.5/§6.9 — what the Unit is doing right now, and what it waits for.
class CurrentStepCard extends StatelessWidget {
  final StepInfo step;
  const CurrentStepCard({super.key, required this.step});
  @override
  Widget build(BuildContext context) {
    if (!step.active) return const SizedBox.shrink();
    final waiting = step.awaitingLabel.isNotEmpty;
    final failing = step.conds.where((c) => !c.ok).toList();
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.directions_run),
            const SizedBox(width: 8),
            // A step title is whatever the chain named it, so it wraps rather
            // than pushing the STARVED/BLOCKED chips off a narrow card.
            Expanded(
              child: LText('std.step.current',
                  args: {
                    'number': step.stepNo,
                    'name': context.tr(step.stepName),
                  },
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            // Fixed pastels need an explicit paired label: the themed one is
            // resolved for the default surfaces and goes white on a dark theme.
            if (step.starved)
              Chip(
                  label: const LText('std.step.starved'),
                  backgroundColor: const Color(0xFFBBDEFB),
                  labelStyle: TextStyle(
                      color: foregroundOn(context, const Color(0xFFBBDEFB)))),
            if (step.blocked)
              Chip(
                  label: const LText('std.step.blocked'),
                  backgroundColor: const Color(0xFFE1BEE7),
                  labelStyle: TextStyle(
                      color: foregroundOn(context, const Color(0xFFE1BEE7)))),
          ]),
          if (waiting)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LText('std.step.awaitingModule',
                  args: {'module': context.trLabel(step.awaitingLabel)}),
            ),
          for (final c in failing)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Icon(Icons.pending_outlined,
                    size: 16, color: Theme.of(context).colorScheme.tertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: LText('std.step.awaitingCondition',
                      args: {'condition': context.tr(c.label)}),
                ),
              ]),
            ),
          if (step.expected > Duration.zero)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LText('std.step.expectedMaximum',
                  args: {
                    'seconds':
                        (step.expected.inMilliseconds / 1000).toStringAsFixed(1)
                  },
                  style: Theme.of(context).textTheme.labelMedium),
            ),
        ]),
      ),
    );
  }
}

/// §8.11.4 — step Pareto: per-step Avg (bar) with Max marker, worst-first, so the
/// dominant cycle-time contributor is obvious. Complements the cycle Gantt.
class StepParetoView extends StatelessWidget {
  final List<StepStat> stats;
  final Set<TimeClass>? hiddenTimeClasses;
  const StepParetoView({super.key, required this.stats, this.hiddenTimeClasses});
  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty) return const SizedBox.shrink();
    return TimingChartFilters<TimeClass>(
      hiddenOptions: hiddenTimeClasses,
      options: [
        for (final c in TimeClass.values)
          if (stats.any((s) => s.timeClass == c))
            TimingChartOption(c, timeClassLabel(c), timeClassColor(c))
      ],
      builder: _chart,
    );
  }

  Widget _chart(BuildContext context, Set<TimeClass> hidden, Widget legend) {
    final sorted = stats.where((s) => !hidden.contains(s.timeClass)).toList()
      ..sort((a, b) => b.avg.inMilliseconds - a.avg.inMilliseconds);
    final maxMs = sorted
        .map((s) => s.max.inMilliseconds)
        .fold<int>(1, (a, b) => a > b ? a : b);
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.bar_chart),
            const SizedBox(width: 8),
            Expanded(
              child: LText('std.timing.stepPareto',
                  style: Theme.of(context).textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis),
            ),
          ]),
          const SizedBox(height: 8),
          if (sorted.isEmpty) const LText('std.timing.allFiltered'),
          for (final s in sorted) _bar(context, s, maxMs),
          const SizedBox(height: 8),
          legend,
        ]),
      ),
    );
  }

  Widget _bar(BuildContext ctx, StepStat s, int maxMs) {
    final avgFrac = s.avg.inMilliseconds / maxMs;
    final maxFrac = s.max.inMilliseconds / maxMs;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        // The label is a catalog key (the step's `M_Step` title); translate it
        // before prefixing the number, or the concatenation is no key at all
        // and the raw `project.step.*` text reaches the operator.
        SizedBox(
            width: 130,
            child: Text('${s.stepNo} ${ctx.tr(s.label)}',
                overflow: TextOverflow.ellipsis)),
        Expanded(
          child: TimingBar(
              avgFraction: avgFrac,
              maxFraction: maxFrac,
              height: 20,
              radius: 4,
              color: timeClassColor(s.timeClass),
              tickColor: Theme.of(ctx).colorScheme.onSurface),
        ),
        const SizedBox(width: 8),
        SizedBox(
            width: 88,
            child: LText(
                '${(s.avg.inMilliseconds / 1000).toStringAsFixed(1)}/${(s.max.inMilliseconds / 1000).toStringAsFixed(1)}s',
                textAlign: TextAlign.right,
                style: Theme.of(ctx).textTheme.labelMedium)),
      ]),
    );
  }
}

/// Core §7.5.2 — the standing commissioning/engineering-gate annunciation.
///
/// This is the lowest-priority alarm the framework raises (LOW/SYSTEM), and that
/// is exactly why it needs its own strip: [GlobalAlarmBanner] shows the single
/// WORST active event, so during commissioning — the phase that generates the
/// most process alarms — a severity-ordered banner would bury the one message
/// that says the machine is not running its production software.
///
/// Three properties are deliberate and must not be "improved" away:
///   * no dismiss control — no operator action closes the underlying event, and
///     a banner the operator could tap away would give back exactly the
///     capability §7.5.2 removes;
///   * shown regardless of shelving — the reason is rationalized as not
///     suppressible (§8.9), so shelving cannot reach it either;
///   * a low-risk visual register — warning-tinted, not error-tinted. The
///     station is not faulted: this reports how the software was BUILT, and
///     dressing it as a fault would train operators to ignore real ones.
///
/// It disappears only when the PLC stops reporting a gate, which — gates being
/// build constants (§7.5.1) — means a new download.
class EngineeringModeBanner extends StatelessWidget {
  final AppState app;
  const EngineeringModeBanner({super.key, required this.app});
  @override
  Widget build(BuildContext context) {
    final gates = app.activeEngineeringGates;
    if (gates.isEmpty) return const SizedBox.shrink();
    final c = warningColor(context);
    return Material(
      color: c.withValues(alpha: 0.14),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
            border: Border(left: BorderSide(width: 4, color: c))),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // The sentence shade, like the text beside it: the glyph shade
          // (amber-800) is 4.2:1 on white and less on this tint.
          Icon(Icons.construction,
              color: severityTextColor(context, Severity.medium)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LText('std.engineering.banner',
                      // A sentence, not a glyph: the 4.5:1 shade (app_theme).
                      style: TextStyle(
                          color: severityTextColor(context, Severity.medium),
                          fontWeight: FontWeight.w700)),
                  for (final gate in gates)
                    LText('• ${context.tr(gate.description)}',
                        style: TextStyle(
                            color: severityTextColor(context, Severity.medium))),
                ]),
          ),
        ]),
      ),
    );
  }
}

/// Core §3.8b — durability is displayed, never assumed.
///
/// Transport acknowledgement and `Accepted` mean a configuration value is
/// LIVE. They say nothing about whether it is DURABLE, and a station that
/// cannot persist is one that will silently revert at its next restart. The
/// whole point of this strip is that the operator learns that BEFORE the
/// restart rather than discovering it after.
///
/// A merely PENDING write is deliberately not shown: it is the normal state
/// for the declared window after every accepted write, and a strip that
/// appears on each edit would be noise that trains people to ignore it. Only
/// a write that MISSED its window, and a lost image nobody has accepted yet.
///
/// Acknowledging is ENGINEER-gated and re-checked by the PLC. It accepts the
/// LOSS - it restores nothing - so the button says so, and under
/// `blockUntilAcknowledged` it is also what releases Start.
class ConfigDurabilityBanner extends StatelessWidget {
  final AppState app;
  const ConfigDurabilityBanner({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    final roots = app.rootsNeedingDurabilityAttention;
    if (roots.isEmpty) return const SizedBox.shrink();
    // A configuration that will not survive a restart is a defect, not a
    // process condition: HIGH, and the sentence shade rather than the glyph one
    // (app_theme).
    final c = severityColor(context, Severity.high);
    final text = severityTextColor(context, Severity.high);
    return Material(
      color: c.withValues(alpha: 0.14),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
            border: Border(left: BorderSide(width: 4, color: c))),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.sd_card_alert, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LText('std.config.durability.banner',
                    style:
                        TextStyle(color: text, fontWeight: FontWeight.w700)),
                for (final root in roots)
                  _DurabilityLine(app: app, root: root, textColor: text),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _DurabilityLine extends StatelessWidget {
  final AppState app;
  final ModuleNode root;
  final Color textColor;
  const _DurabilityLine(
      {required this.app, required this.root, required this.textColor});

  @override
  Widget build(BuildContext context) {
    final status = root.configPersist!;
    final style = TextStyle(color: textColor);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (status.failed)
        LText('• ${root.name}: ${context.tr('std.config.durability.failed')}',
            style: style),
      if (status.restoreLost && !status.restoreAcknowledged) ...[
        LText(
            '• ${root.name}: ${context.tr('std.config.durability.restoreLost')}'
            '${status.lostPath.isEmpty ? '' : ' (${status.lostPath})'}',
            style: style),
        if (status.blocksStart)
          LText('   ${context.tr('std.config.durability.blocksStart')}',
              style: style),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => app.acknowledgeConfigRestore(root.path),
            child: const LText('std.config.durability.acknowledge'),
          ),
        ),
      ],
    ]);
  }
}

/// The station message bar (§8.3, §7.5.2): one strip, visible from any screen,
/// for every active message — faults, warnings, information and the
/// commissioning-gate annunciation.
///
/// It leads with the single worst active process event (standard HMI safety
/// pattern); tapping it opens that module's Events tab. The `+N` chip opens the
/// whole list of active messages, worst first; picking one does the same.
///
/// The §7.5.2 gate keeps its own segment in the bar instead of competing for
/// the lead: it is the lowest-priority event the framework raises, so a
/// severity-ordered lead would bury it on exactly the builds where it matters.
/// The segment is permanent, has no dismiss control, ignores shelving and
/// names every active gate. With no process event active the bar is the gate
/// annunciation alone ([EngineeringModeBanner]).
class GlobalAlarmBanner extends StatelessWidget {
  final AppState app;
  const GlobalAlarmBanner({super.key, required this.app});

  /// Every message the bar can list, worst first: §8.10 shelved process events
  /// are left out (shelved = no annunciation); a gate never is.
  static List<AlarmEvent> listed(AppState app) => app.allActiveEvents
      .where((e) => !e.shelved || isCommissioningGateReason(e.reasonCode))
      .toList();

  @override
  Widget build(BuildContext context) {
    final all = listed(app);
    final gates = app.activeEngineeringGates;
    final process =
        all.where((e) => !isCommissioningGateReason(e.reasonCode)).toList();
    if (process.isEmpty) {
      if (gates.isEmpty) return const SizedBox.shrink();
      return Row(children: [
        Expanded(child: EngineeringModeBanner(app: app)),
        if (all.length > 1) _MessageListButton(app: app, count: all.length),
      ]);
    }
    final worst = process.first;
    final c = severityColor(context, worst.severity);
    final more = all.length - 1;
    final fill = FraktalChromeTheme.of(context)?.eventFill(worst.severity);
    final foreground = fill == null
        ? severityTextColor(context, worst.severity) : Colors.white;
    return Material(
      color: fill ?? c.withValues(alpha: 0.14),
      child: InkWell(
        onTap: () => openEventsOf(app, worst.sourcePath),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            Icon(severityIcon(worst.severity),
                // Same ink as the sentence: the icon lands on the same tint.
                color: foreground),
            const SizedBox(width: 10),
            Expanded(
                child: LText(
                    '${context.tr(worst.description)}  ·  ${worst.sourcePath}',
                    overflow: TextOverflow.ellipsis,
                    // Body text, so the text-weight shade — the icon-weight one
                    // is only held to 3:1 and read 3.4:1 here.
                    style: TextStyle(
                        color: foreground,
                        fontWeight: FontWeight.w600))),
            // Cluster spec §6.6: the worst fault's field notes, one tap away.
            ListenableBuilder(
              listenable: app.notes,
              builder: (context, _) {
                final count = notesForEvent(app, worst).length;
                return count == 0
                    ? const SizedBox.shrink()
                    : NoteBadge(
                        count: count,
                        color: foreground,
                        onTap: () => openFaultNotes(context, app, worst));
              },
            ),
            if (gates.isNotEmpty) _GateSegment(gates: gates),
            if (more > 0)
              _MessageListButton(
                app: app,
                count: all.length,
                // The bar paints a severity tint over the surface, so a default
                // Chip lands fill-on-fill: its own surfaceContainerLow sits on
                // an already-tinted background and the label keeps the ambient
                // onSurface. On high-contrast dark that measured ~1.9:1 and the
                // count vanished. Fill it with the severity colour and pair the
                // label with foregroundOn, like every other fixed-colour fill.
                labelColor: fill ?? foregroundOn(context, c),
                background: fill == null ? c : Colors.white,
              ),
          ]),
        ),
      ),
    );
  }
}

IconData severityIcon(Severity severity) => switch (severity) {
      Severity.high => Icons.error,
      Severity.medium => Icons.warning_amber,
      Severity.low => Icons.info_outline,
    };

/// Shows [path]'s module on its Events tab, from wherever the operator is.
void openEventsOf(AppState app, String path) {
  if (app.showFieldbus) app.setFieldbusView(false);
  app.select(path, tabId: 'events');
}

/// §7.5.2 inside the message bar: the gate annunciation beside a worse process
/// event. Not a button — no operator action closes a gate — and warning-tinted
/// like the standalone strip. It names every gate (in its tooltip, and in the
/// message list one tap away); on a narrow panel only the icon stays.
class _GateSegment extends StatelessWidget {
  final List<AlarmEvent> gates;
  const _GateSegment({required this.gates});

  @override
  Widget build(BuildContext context) {
    final c = warningColor(context);
    final ink = severityTextColor(context, Severity.medium);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return Tooltip(
      key: const Key('alarmBar.gate'),
      message: [
        context.tr('std.engineering.banner'),
        for (final g in gates) '• ${context.tr(g.description)}',
      ].join('\n'),
      child: Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Color.alphaBlend(c.withValues(alpha: 0.18),
              Theme.of(context).colorScheme.surface),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.construction, size: 18, color: ink),
          if (wide) ...[
            const SizedBox(width: 6),
            LText('std.engineering.short',
                style: TextStyle(color: ink, fontWeight: FontWeight.w600)),
          ],
        ]),
      ),
    );
  }
}

/// The `+N` chip: opens every active message as a list, worst first. Picking
/// one opens its module on the Events tab; the note button adds a field note
/// (cluster spec §6.2) without leaving the screen.
class _MessageListButton extends StatefulWidget {
  final AppState app;
  final int count;
  final Color? labelColor;
  final Color? background;
  const _MessageListButton(
      {required this.app,
      required this.count,
      this.labelColor,
      this.background});

  @override
  State<_MessageListButton> createState() => _MessageListButtonState();
}

class _MessageListButtonState extends State<_MessageListButton> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final width = MediaQuery.sizeOf(context).width;
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
          maximumSize: WidgetStatePropertyAll(
              Size(width - 16, MediaQuery.sizeOf(context).height * 0.6))),
      menuChildren: [
        for (final e in GlobalAlarmBanner.listed(app)) _row(context, e, width),
      ],
      builder: (context, menu, _) => Padding(
        padding: const EdgeInsets.only(left: 8),
        child: ActionChip(
          key: const Key('alarmBar.more'),
          tooltip: context.tr('std.alarm.showAllActive'),
          label: LText('+${widget.count - 1}',
              style: TextStyle(
                  color: widget.labelColor, fontWeight: FontWeight.w600)),
          backgroundColor: widget.background,
          side: BorderSide.none,
          visualDensity: VisualDensity.compact,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, AlarmEvent e, double width) {
    final app = widget.app;
    final gate = isCommissioningGateReason(e.reasonCode);
    final canAdd = !gate && mayAddFaultNote(app, e.sourcePath);
    final notes = gate ? 0 : notesForEvent(app, e).length;
    return MenuItemButton(
      key: Key('alarmBar.item.${e.sourcePath}.${e.reasonCode}'),
      leadingIcon: Icon(gate ? Icons.construction : severityIcon(e.severity),
          color: gate
              ? severityTextColor(context, Severity.medium)
              : severityColor(context, e.severity)),
      trailingIcon: (!canAdd && notes == 0)
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (notes > 0)
                NoteBadge(
                    count: notes,
                    onTap: () {
                      _menu.close();
                      unawaited(openFaultNotes(this.context, app, e));
                    }),
              if (canAdd)
                IconButton(
                  key: const Key('alarmBar.addNote'),
                  tooltip: context.tr('std.notes.add'),
                  icon: const Icon(Icons.add_comment_outlined),
                  onPressed: () {
                    _menu.close();
                    unawaited(addFaultNote(this.context, app, e));
                  },
                ),
            ]),
      onPressed: () => openEventsOf(app, e.sourcePath),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (width - 200).clamp(160, 560)),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              LText(context.tr(e.description),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(e.sourcePath,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
      ),
    );
  }
}

/// Connection liveness chip for the app bar — shown **only when something is
/// wrong**. `ConnectionBootstrap` removes the whole operator shell on STALE/DOWN
/// and blocks it until LIVE, so a working panel would permanently display a
/// "Live" badge that can never say anything else: chrome with no information.
/// The degraded states stay, because those the operator does need to see (and
/// they can appear briefly before the shell is torn down).
class ConnectionChip extends StatelessWidget {
  final LinkState state;
  const ConnectionChip({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    if (state == LinkState.live) return const SizedBox.shrink();
    final (label, color, icon) = switch (state) {
      LinkState.live => (
          'std.link.live',
          okColor(context),
          Icons.cloud_done_outlined
        ),
      LinkState.connecting => (
          'std.link.connecting',
          warningColor(context),
          Icons.cloud_sync_outlined
        ),
      LinkState.stale => (
          'std.link.stale',
          warningColor(context),
          Icons.cloud_off_outlined
        ),
      LinkState.down => (
          'std.link.offline',
          Theme.of(context).colorScheme.error,
          Icons.cloud_off
        ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Chip(
          // Follows the size preset like the rest of the bar (app_theme).
          avatar: Icon(icon,
              size: ControlScaleScope.of(context).iconSize * 0.9, color: color),
          label: LText(label),
          visualDensity: VisualDensity.compact),
    );
  }
}

/// The overview cell's width/height once tiles carry authored slots.
const double kAuthoredTileAspect = 1.35;

/// Plant overview dashboard — the at-a-glance landing screen: one card per root
/// with state, model, mode, counters, and worst active severity. Tap to drill in.
class PlantOverview extends StatelessWidget {
  final AppState app;
  const PlantOverview({super.key, required this.app});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      // Wider cells keep enlarged labels/chip rows inside the fixed tile
      // geometry, including while the landing screen is first connecting.
      final cols = box.maxWidth ~/ (340 * ControlScaleScope.of(context).textScale);
      final tiles = [
        for (final r in app.forest)
          (r, app.content.tileFor(r.path, typeKey: r.typeKey)),
      ];
      // One geometry for every tile (LOCALIZATION §7.5), tall enough for the
      // largest profile a tile may carry - three metrics and two badges under
      // the built-in chips - once any station has authored slots. At 1.7 a
      // full profile overflowed a minimum-width cell.
      final authored = tiles.any((t) => t.$2 != null && !t.$2!.isEmpty);
      return GridView.count(
        padding: const EdgeInsets.all(16),
        crossAxisCount: cols.clamp(1, 4),
        childAspectRatio: authored ? kAuthoredTileAspect : 1.7,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        children: [
          for (final (r, tile) in tiles)
            StationCard(
              node: r,
              tile: tile,
              onTap: () => app.select(r.path),
            ),
        ],
      );
    });
  }

}

/// A tile's authored slots in FIXED columns (LOCALIZATION §7.5): metric N is
/// always in column N, on every station, so twelve tiles read as one table.
/// A tile is an operating view, so an OK badge draws neutral - colour on the
/// overview means something is abnormal.
class _TileSlots extends StatelessWidget {
  final ModuleNode node;
  final ModuleTileProfile tile;
  const _TileSlots({required this.node, required this.tile});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (tile.metrics.isNotEmpty)
        Row(children: [
          for (var i = 0; i < ModuleTileProfile.maxMetrics; i++)
            Expanded(
              child: i < tile.metrics.length
                  ? _metric(context, tile.metrics[i], text, colors)
                  : const SizedBox.shrink(),
            ),
        ]),
      if (tile.badges.isNotEmpty) ...[
        const SizedBox(height: 6),
        Wrap(
          spacing: kInlineItemGap,
          runSpacing: kInlineItemGap,
          children: [
          for (final badge in tile.badges) _badge(context, badge, text),
        ]),
      ],
    ]);
  }

  Widget _metric(BuildContext context, ModuleControlDefinition slot,
      TextTheme text, ColorScheme colors) {
    final tag = node.tagAt(slot.primaryBinding);
    final field = node.configAt(slot.primaryBinding);
    final usable = controlValueUsable(tag) &&
        field?.canReadIn(node.access ?? const AccessSession()) != false;
    final label = controlUnit(context, slot, field, tag);
    final unit = label.isEmpty ? '' : ' $label';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LText(slot.label.isEmpty ? slot.primaryBinding : slot.label,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelSmall),
      Text(
        usable ? '${formatBoundControlValue(context, slot, tag, field)}$unit' : '—',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.titleMedium?.copyWith(
            color: usable ? colors.onSurface : colors.error),
      ),
    ]);
  }

  Widget _badge(
      BuildContext context, ModuleControlDefinition slot, TextTheme text) {
    final tags = [for (final b in slot.linkedBindings) node.tagAt(b)];
    final usable = tags.isNotEmpty && tags.every((tag) => tag?.usable == true);
    final token = usable
        ? slot.resolveState([for (final tag in tags) tag!.value])
        : null;
    final color = token == null
        ? Theme.of(context).colorScheme.error
        : stateTokenColor(
            context,
            token == ModuleStateToken.ok ? ModuleStateToken.neutral : token);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(token == null ? Icons.help_outline : Icons.circle,
          size: 12, color: color),
      const SizedBox(width: 4),
      LText(slot.label.isEmpty ? slot.primaryBinding : slot.label,
          style: text.labelMedium),
    ]);
  }
}

/// One root station's summary tile on the plant overview.
///
/// Extracted from `PlantOverview` so a card can be driven straight from a
/// [ModuleNode] in a test. It could not be before, and the consequence was a
/// chip that rendered empty on any station without a changeover model with
/// nothing able to catch it: the simulator always sets one.
class StationCard extends StatelessWidget {
  final ModuleNode node;
  final VoidCallback? onTap;

  /// The authored slot contents (LOCALIZATION §7.5); null = built-in tile.
  final ModuleTileProfile? tile;
  const StationCard({super.key, required this.node, this.onTap, this.tile});

  @override
  Widget build(BuildContext context) {
    final r = node;
    final sev = r.effectiveSeverity;
    final tint = sev == null ? null : severityColor(context, sev);
    return FraktalCard(
      color: tint?.withValues(alpha: 0.08),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ModuleIcon(node: r, color: tint),
              const SizedBox(width: 8),
              Expanded(
                  child: LText(
                      r.displayNameKey.isEmpty ? r.name : r.displayNameKey,
                      style: Theme.of(context).textTheme.titleLarge,
                      overflow: TextOverflow.ellipsis)),
              Container(
                  width: 12,
                  height: 12,
                  decoration: moduleStateDot(context, r)),
            ]),
            const Spacer(),
            Wrap(
              spacing: kInlineItemGap,
              runSpacing: kInlineItemGap,
              children: [
              // Three cases, and they are genuinely different things to say.
              //
              // A station with no changeover at all shows nothing: an empty
              // chip does not read as "no model", it reads as a control that
              // failed to load.
              //
              // A station that HAS changeover and has not run one yet is not
              // the same as one that cannot - it is waiting for a decision
              // the operator has to make, so it says so rather than going
              // quiet. Hiding it there loses the one fact worth knowing.
              if (r.modelCode.isNotEmpty || r.availableModels.isNotEmpty)
                Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.qr_code_2, size: 16),
                    label: r.modelCode.isNotEmpty
                        ? LText(r.modelCode)
                        : const LText('std.model.notSelected')),
              Chip(
                  visualDensity: VisualDensity.compact,
                  label: LText(r.modeActive?.name.toUpperCase() ?? '-')),
              Chip(
                  visualDensity: VisualDensity.compact,
                  label: LText('std.counter.good',
                      args: {'count': r.goodCount})),
              if (r.nokCount > 0)
                Chip(
                    visualDensity: VisualDensity.compact,
                    label: LText('std.counter.nok',
                        args: {'count': r.nokCount})),
            ]),
            if (tile != null && !tile!.isEmpty) ...[
              const SizedBox(height: 8),
              _TileSlots(node: r, tile: tile!),
            ],
            const SizedBox(height: 6),
            if (sev != null)
              LText(r.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: severityTextColor(context, sev),
                      fontWeight: FontWeight.w600))
            else
              LText(r.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}
