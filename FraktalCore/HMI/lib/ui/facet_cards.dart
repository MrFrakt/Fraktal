/// Optional facet cards — each renders only when the module publishes that facet
/// (Core 3.10 self-description). Covers the data-bearing annexes:
///   D link supervision · E traceability/verdict · F PackML · G/I motion.
library;

import '../localization/localized_text.dart';
import 'package:flutter/material.dart';
import 'theme_surfaces.dart';
import '../domain/types.dart';
import '../state/hmi_clock.dart';
import 'app_theme.dart';
import 'hmi_icons.dart';

class SystemHealthCard extends StatelessWidget {
  final SystemHealthFacet? health;
  final SignalTowerFacet? tower;
  final bool canLampTest;
  final Future<bool> Function() onLampTest;
  final VoidCallback onExplain;
  const SystemHealthCard({
    super.key,
    required this.health,
    this.tower,
    required this.canLampTest,
    required this.onLampTest,
    required this.onExplain,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final health = this.health;
    final healthy = health?.healthy ?? true;
    final clockOk =
        health != null && health.time.available && health.time.synchronized;
    return FraktalCard(
      color: healthy ? null : cs.errorContainer,
      child: onContainer(
        context,
        healthy ? cs.surface : cs.errorContainer,
        Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
                spacing: kInlineItemGap,
                runSpacing: kInlineItemGap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(health == null
                      ? Icons.lightbulb_outline
                      : Icons.monitor_heart_outlined),
                  LText(health == null ? 'std.health.signalTower' : 'std.module.card.systemHealth',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (health != null)
                    Chip(label: LText(healthy ? 'std.health.healthy' : 'std.health.attention')),
                  if (tower != null) ...[
                    OutlinedButton.icon(
                      onPressed: tower!.testActive
                          ? null
                          : () async {
                              if (!canLampTest || !await onLampTest())
                                onExplain();
                            },
                      icon: const Icon(Icons.lightbulb_outline, size: 18),
                      label: LText(tower!.testActive ? 'std.health.testing' : 'std.health.lampTest'),
                    ),
                  ],
                ]),
            const SizedBox(height: kInlineItemGap),
            if (health != null)
              Wrap(
                  spacing: kInlineItemGap,
                  runSpacing: kInlineItemGap,
                  children: [
                    Tooltip(
                      message: context.tr(!health.time.available
                          ? 'std.clock.qualityUnavailable.note'
                          : clockOk
                              ? 'std.clock.synchronized.note'
                              : 'std.clock.unsynchronized.note'),
                      child: Chip(
                          avatar: Icon(
                              !health.time.available
                                  ? Icons.timer_off_outlined
                                  : clockOk
                                      ? Icons.more_time
                                      : Icons.sync_problem,
                              size: 18),
                          label: LText(!health.time.available
                              ? 'std.clock.qualityUnavailable'
                              : clockOk
                                  ? '${health.time.source} ${health.time.offsetUs} µs'
                                  : 'std.clock.unsynchronizedChip')),
                    ),
                    Chip(label: LText('std.health.task',
                            args: {'value': health.taskCycleUs})),
                    Chip(label: LText('std.health.jitter',
                            args: {'value': health.taskJitterUs})),
                    if (health.controllerAvailable)
                      Chip(
                          label: LText('std.health.cpu', args: {
                        'value': health.cpuLoadPct.toStringAsFixed(1)
                      })),
                    if (health.controllerAvailable)
                      Chip(
                          label:
                              LText('std.health.memory',
                                  args: {'value': health.memoryAvailableMb})),
                    if (health.ipcAvailable && health.fanAvailable)
                      Chip(
                          label: LText(health.fanHealthy
                              ? 'std.health.fanOk'
                              : 'std.health.fanFault')),
                    if (health.ipcAvailable && health.storageAvailable)
                      Chip(
                          label: LText('std.health.storage', args: {
                        'percent': health.storageHealthPct.toStringAsFixed(0)
                      })),
                  ]),
            if (tower != null) ...[
              const SizedBox(height: kInlineItemGap),
              Row(children: [
                const LText('std.health.signalTower'),
                const SizedBox(width: kInlineItemGap),
                _lamp(Colors.red, tower!.red),
                _lamp(Colors.amber, tower!.amber),
                _lamp(Colors.green, tower!.green),
                _lamp(Colors.blue, tower!.blue),
                _lamp(Colors.white, tower!.white),
                if (tower!.horn) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.volume_up, size: 18),
                ],
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _lamp(Color color, bool active) => Container(
        width: 18,
        height: 18,
        margin: const EdgeInsets.only(right: kInlineItemGap),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? color : color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.7)),
        ),
      );
}

class SafetyCard extends StatelessWidget {
  final SafetyFacet safety;
  const SafetyCard({super.key, required this.safety});
  @override
  Widget build(BuildContext context) {
    final warning = safety.demandActive ||
        safety.resetRequired ||
        safety.faultActive ||
        safety.bridgeActive ||
        safety.mutingActive;
    final cs = Theme.of(context).colorScheme;
    return FraktalCard(
      color: warning ? cs.errorContainer : null,
      child: onContainer(
        context,
        warning ? cs.errorContainer : cs.surface,
        Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.health_and_safety_outlined),
                const SizedBox(width: kInlineItemGap),
                LText('std.module.card.safety', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                Chip(label: LText(safety.allSafe ? 'std.safety.ready' : 'std.safety.safeState'))
              ]),
              if (safety.bridgeActive)
                const ListTile(
                    dense: true,
                    leading: Icon(Icons.key),
                    title: LText('std.safety.bridgeActive')),
              if (safety.mutingActive)
                const ListTile(
                    dense: true,
                    leading: Icon(Icons.visibility_off_outlined),
                    title: LText('std.safety.mutingActive')),
              if (safety.resetRequired)
                const ListTile(
                    dense: true,
                    leading: Icon(Icons.restart_alt),
                    title: LText('std.safety.resetRequired')),
              for (final d in safety.devices)
                ListTile(
                    dense: true,
                    leading: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(safetyDeviceIcon(d.kind),
                          color: d.ready ? okColor(context) : cs.error),
                      const SizedBox(width: 4),
                      Icon(
                          d.ready
                              ? Icons.check_circle_outline
                              : Icons.gpp_bad_outlined,
                          size: 14,
                          color: d.ready ? okColor(context) : cs.error),
                    ]),
                    title: LText(d.name),
                    subtitle: LText(
                        '${context.tr('std.safetyDevice.${d.kind.name}')} · ${context.tr('std.safetyState.${d.state.name}')}${d.description.isEmpty ? '' : '\n${context.tr(d.description)}'}'),
                    trailing: d.affectedPowerMask == 0
                        ? null
                        : LText('std.safety.zones', args: {
                            'mask':
                                '0x${d.affectedPowerMask.toRadixString(16)}'
                          })),
            ])),
      ),
    );
  }
}

class ControlPowerCard extends StatelessWidget {
  final ControlPowerFacet power;
  final String domainId;
  final String domainName;
  final List<String> memberUnits;
  final bool canControl;
  final Future<bool> Function() onControlOn, onControlOff;
  final VoidCallback onExplain;
  const ControlPowerCard(
      {super.key,
      required this.power,
      this.domainId = '',
      this.domainName = '',
      this.memberUnits = const [],
      required this.canControl,
      required this.onControlOn,
      required this.onControlOff,
      required this.onExplain});

  Future<void> _request(Future<bool> Function() action) async {
    if (!canControl || !await action()) onExplain();
  }

  @override
  Widget build(BuildContext context) => FraktalCard(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
                spacing: kInlineItemGap,
                runSpacing: kInlineItemGap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(Icons.power_settings_new),
                  LText('std.module.card.controlPower',
                      style: Theme.of(context).textTheme.titleMedium),
                  FilledButton.tonal(
                      onPressed:
                          !power.controlOn ? () => _request(onControlOn) : null,
                      child: const LText('std.power.controlOn')),
                  OutlinedButton(
                      onPressed:
                          power.controlOn ? () => _request(onControlOff) : null,
                      child: const LText('std.power.controlOff'))
                ]),
            if (domainId.isNotEmpty)
              ListTile(
                dense: true,
                leading: const Icon(Icons.fence_outlined),
                title: LText(domainName.isEmpty ? domainId : domainName),
                subtitle: LText('std.power.domain', args: {
                  'domain': domainId,
                  'units': memberUnits.isEmpty
                      ? context.tr('std.power.thisUnit')
                      : memberUnits.join(', '),
                }),
              ),
            if (power.rearmRequired)
              const ListTile(
                  dense: true,
                  leading: Icon(Icons.warning_amber),
                  title: LText('std.power.rearmRequired')),
            for (final g in power.groups)
              ListTile(
                  dense: true,
                  leading: Icon(powerGroupIcon(g.kind),
                      color: g.powerOn ? okColor(context) : null),
                  title: LText(g.name),
                  subtitle: LText(
                      [
                    'std.powerGroup.${g.kind.name}',
                    'std.powerState.${g.state.name}',
                    g.safetyPermit
                        ? 'std.power.safetyPermitted'
                        : 'std.power.safetyWithheld',
                    g.fieldbusHealthy
                        ? 'std.power.busHealthy'
                        : 'std.power.busFault',
                  ].map(context.tr).join(' · ')),
                  trailing: g.rearmRequired
                      ? const Chip(label: LText('std.power.rearm'))
                      : null),
          ])));
}

/// Annex D — external device link status.
class LinkCard extends StatelessWidget {
  final LinkFacet link;
  const LinkCard({super.key, required this.link});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FraktalCard(
      child: ListTile(
        leading: Icon(link.linked ? Icons.link : Icons.link_off,
            color: link.linked ? okColor(context) : cs.error),
        title: LText(link.linked ? 'std.link.linked' : 'std.link.lost'),
        subtitle: link.linked
            ? LText('std.link.lastSeen',
                args: {'time': _ago(context, link.lastSeen)})
            : LText(link.linkReason.isEmpty
                ? 'std.link.noHeartbeat'
                : link.linkReason),
      ),
    );
  }

  String _ago(BuildContext context, DateTime? t) {
    if (t == null) return '—';
    final s = hmiNow().difference(t).inSeconds;
    return s <= 1
        ? context.tr('std.link.justNow')
        : context.tr('std.link.secondsAgo', {'seconds': s});
  }
}

/// Annex F — PackML state chip row (ISA-TR88.00.02).
class PackMLCard extends StatelessWidget {
  final PackMLState state;
  const PackMLCard({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          const Icon(Icons.account_tree_outlined),
          const SizedBox(width: kInlineItemGap),
          LText('PackML', style: Theme.of(context).textTheme.titleSmall),
          const Spacer(),
          // A custom chip fill needs its own label colour: the themed label is
          // resolved for the DEFAULT surfaces, and these fixed pastels left
          // white-on-pastel at 1.3:1 on the high-contrast dark theme.
          Builder(builder: (context) {
            final fill = _bg(context);
            return Chip(
              label: LText(state.name.toUpperCase()),
              backgroundColor: fill,
              labelStyle: fill == null
                  ? null
                  : TextStyle(color: foregroundOn(context, fill)),
            );
          }),
        ]),
      ),
    );
  }

  Color? _bg(BuildContext ctx) {
    switch (state) {
      case PackMLState.execute:
        return const Color(0xFFC8E6C9);
      case PackMLState.held:
      case PackMLState.holding:
      case PackMLState.suspended:
        return const Color(0xFFFFE0B2);
      case PackMLState.aborted:
      case PackMLState.stopped:
        return Theme.of(ctx).colorScheme.errorContainer;
      default:
        return null;
    }
  }
}

/// Annex G / I — axis / robot published motion.
class MotionCard extends StatelessWidget {
  final MotionFacet m;
  const MotionCard({super.key, required this.m});
  @override
  Widget build(BuildContext context) {
    final range = (m.targetPosition == 0) ? 1.0 : m.targetPosition;
    // A NaN position would reach the progress bar unclamped (L2).
    final ratio = m.actualPosition / range;
    final frac = ratio.isFinite ? ratio.clamp(0.0, 1.0) : 0.0;
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(m.moving
                ? Icons.play_circle_outline
                : Icons.pause_circle_outline),
            const SizedBox(width: kInlineItemGap),
            LText('std.module.card.motion', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            if (m.homed)
              const Chip(label: LText('std.motion.homed'))
            else
              const Chip(label: LText('std.motion.notHomed')),
          ]),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: frac),
          const SizedBox(height: 6),
          Text([
            context.tr('std.motion.actual', {
              'value': '${m.actualPosition.toStringAsFixed(2)} ${m.unit}'
            }),
            context.tr('std.motion.target', {
              'value': '${m.targetPosition.toStringAsFixed(2)} ${m.unit}'
            }),
            'v ${m.actualVelocity.toStringAsFixed(1)} ${m.unit}/s',
          ].join('  ·  ')),
        ]),
      ),
    );
  }
}

/// Annex E — part context, verdict, and measured records with limits.
class PartCard extends StatelessWidget {
  final PartFacet part;
  const PartCard({super.key, required this.part});
  @override
  Widget build(BuildContext context) {
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.inventory_2_outlined),
            const SizedBox(width: kInlineItemGap),
            LText('std.part.title',
                args: {
                  'uid': part.uid.isEmpty
                      ? context.tr('std.part.none')
                      : part.uid
                },
                style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            _verdictChip(context, part.verdict),
          ]),
          if (part.verdict == Verdict.nok && part.reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: LText(part.reason,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 6),
          for (final parent in part.parents)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                const Icon(Icons.account_tree_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(child: SelectableText(parent)),
              ]),
            ),
          for (final r in part.records) _measRow(context, r),
        ]),
      ),
    );
  }

  Widget _verdictChip(BuildContext ctx, Verdict v) {
    final (label, color) = switch (v) {
      Verdict.ok => ('OK', okColor(ctx)),
      Verdict.nok => ('NOK', Theme.of(ctx).colorScheme.error),
      Verdict.rework => ('std.verdict.rework', warningColor(ctx)),
      Verdict.none => ('—', Theme.of(ctx).colorScheme.onSurfaceVariant),
    };
    // The fill is a 15% tint, so it reads as the page surface: keep the themed
    // label colour (which pairs with that surface) and let the border carry the
    // status hue. Forcing the status colour here would be low-contrast on both.
    return Chip(
        label: LText(label),
        backgroundColor: color.withValues(alpha: 0.15),
        labelStyle: TextStyle(color: Theme.of(ctx).colorScheme.onSurface),
        side: BorderSide(color: color));
  }

  Widget _measRow(BuildContext ctx, MeasRecord r) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        SizedBox(
            width: 120, child: LText(r.name, overflow: TextOverflow.ellipsis)),
        Expanded(
          child: LText('${r.value.toStringAsFixed(2)} ${r.unit}  '
              '(${r.min.toStringAsFixed(1)}–${r.max.toStringAsFixed(1)})'),
        ),
        Icon(r.inTol ? Icons.check_circle_outline : Icons.error_outline,
            size: 18,
            color: r.inTol ? okColor(ctx) : Theme.of(ctx).colorScheme.error),
      ]),
    );
  }
}

/// §3.10.1 digital nameplate facet — asset identity, versions, documentation link.
class NameplateCard extends StatelessWidget {
  final Nameplate plate;
  const NameplateCard({super.key, required this.plate});
  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (plate.manufacturer.isNotEmpty) ('std.nameplate.manufacturer', plate.manufacturer),
      if (plate.designation.isNotEmpty) ('std.nameplate.product', plate.designation),
      if (plate.serial.isNotEmpty) ('std.nameplate.serial', plate.serial),
      if (plate.year.isNotEmpty) ('std.nameplate.year', plate.year),
      if (plate.hwVersion.isNotEmpty) ('std.nameplate.hardware', plate.hwVersion),
      if (plate.fwVersion.isNotEmpty) ('std.nameplate.firmware', plate.fwVersion),
      if (plate.swVersion.isNotEmpty) ('std.nameplate.software', plate.swVersion),
      if (plate.orderCode.isNotEmpty) ('std.nameplate.orderCode', plate.orderCode),
    ];
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.badge_outlined),
            const SizedBox(width: kInlineItemGap),
            LText('std.module.card.nameplate', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            if (plate.docUrl.isNotEmpty)
              Tooltip(
                message: plate.docUrl,
                child: TextButton.icon(
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const LText('std.nameplate.docs'),
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: LText('std.nameplate.documentation',
                              args: {'url': plate.docUrl}))),
                ),
              ),
          ]),
          const SizedBox(height: 4),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                SizedBox(
                    width: 110,
                    child:
                        LText(k, style: Theme.of(context).textTheme.bodySmall)),
                Expanded(child: LText(v)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// §8.5.1 OEE facet — A/P/Q + OEE with exception-based colouring (muted at/above
/// target, colour only below — ISA-101 style) and a sparkline of recent samples.
/// Invalid factors render as '—', never 100%.
/// Core §8.5.2 - the shift in force and the shifts already closed, newest first.
/// Times arrive as UTC and are shown in this HMI's local time; a record taken on
/// an unsynchronized clock or after a hand reset says so, never silently.
class ShiftCard extends StatelessWidget {
  final ShiftFacet shift;
  final int goodCount;
  const ShiftCard({super.key, required this.shift, this.goodCount = 0});

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _time(DateTime? utc) {
    if (utc == null) return '--:--';
    final t = utc.toLocal();
    return '${_two(t.hour)}:${_two(t.minute)}';
  }

  static String _day(DateTime? utc) {
    if (utc == null) return '';
    final t = utc.toLocal();
    return '${t.year}-${_two(t.month)}-${_two(t.day)}';
  }

  String _name(BuildContext context, int index) => index == 0
      ? context.tr('std.shift.unscheduled')
      : '${context.tr('std.module.card.shift')} $index';

  String _factor(double value, bool valid) =>
      valid ? '${(value * 100).toStringAsFixed(1)}%' : '—';

  String _seconds(Duration value) =>
      '${(value.inMilliseconds / 1000).toStringAsFixed(1)} s';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final target = shift.productionTarget ?? 0;
    final hasTargets = shift.history.any((r) => r.productionTarget != null);
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: kInlineItemGap,
            runSpacing: kInlineItemGap,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.schedule_outlined),
                const SizedBox(width: kInlineItemGap),
                // Flexible: an exit transition squeezes this card's width
                // through values smaller than the title's natural size, and a
                // Wrap child cannot shrink below it (measured in the publish
                // flow when the simulator's shift card animates out). The
                // shift text needs no guard: it wraps within the Wrap's width.
                Flexible(
                  child: LText('std.shift.title',
                      style: theme.textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
              Text(
                  '${_name(context, shift.currentShift)} · '
                  '${context.tr('std.shift.since')} ${_time(shift.startedAt)}',
                  style: theme.textTheme.titleSmall),
            ],
          ),
          if (shift.endsAt != null)
            LText('std.shift.endsAt', args: {'time': _time(shift.endsAt)}),
          if (shift.timeSynchronized &&
              shift.startedAt != null &&
              shift.endsAt != null)
            LText('std.shift.elapsedRemaining', args: {
              'elapsed': hmiNow()
                  .toUtc()
                  .difference(shift.startedAt!)
                  .inMinutes
                  .clamp(0, 2147483647),
              'remaining': shift.endsAt!
                  .difference(hmiNow().toUtc())
                  .inMinutes
                  .clamp(0, 2147483647),
            }),
          if (shift.calendarPending) const LText('std.shift.calendarPending'),
          if (target > 0) ...[
            const SizedBox(height: kInlineItemGap),
            LText('std.shift.productionProgress', args: {
              'good': goodCount,
              'target': target,
              'percent': (goodCount * 100 / target).toStringAsFixed(1),
            }),
            LinearProgressIndicator(
                value: (goodCount / target).clamp(0.0, 1.0)),
          ] else if (shift.productionTarget != null && shift.currentShift > 0)
            const LText('std.shift.targetUnset'),
          if (!shift.timeSynchronized) const LText('std.shift.clockQuality'),
          if (shift.history.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LText('std.shift.noneClosed',
                  style: theme.textTheme.bodySmall),
            )
          else ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 32,
                dataRowMinHeight: 28,
                dataRowMaxHeight: 32,
                columns: [
                  const DataColumn(label: LText('std.module.card.shift')),
                  if (hasTargets)
                    const DataColumn(
                        label: LText('std.shift.productionTarget'),
                        numeric: true),
                  if (hasTargets)
                    const DataColumn(
                        label: LText('std.shift.targetAchievement'),
                        numeric: true),
                  const DataColumn(label: LText('std.shift.from')),
                  const DataColumn(label: LText('std.shift.to')),
                  const DataColumn(label: LText('std.shift.good'), numeric: true),
                  const DataColumn(label: LText('NOK'), numeric: true),
                  const DataColumn(label: LText('std.shift.rework'), numeric: true),
                  const DataColumn(label: LText('std.oee.availability'), numeric: true),
                  const DataColumn(label: LText('std.oee.performance'), numeric: true),
                  const DataColumn(label: LText('std.oee.quality'), numeric: true),
                  const DataColumn(label: LText('std.module.card.oee'), numeric: true),
                  const DataColumn(
                      label: LText('std.shift.runTime'), numeric: true),
                  const DataColumn(
                      label: LText('std.shift.downTime'), numeric: true),
                  const DataColumn(
                      label: LText('std.shift.idleTime'), numeric: true),
                  const DataColumn(label: SizedBox.shrink()),
                ],
                rows: [
                  for (final r in shift.history)
                    DataRow(cells: [
                      DataCell(Text(_name(context, r.shiftIndex))),
                      if (hasTargets)
                        DataCell(Text((r.productionTarget ?? 0) > 0
                            ? '${r.productionTarget}'
                            : '—')),
                      if (hasTargets)
                        DataCell(Text((r.productionTarget ?? 0) > 0
                            ? '${(r.good * 100 / r.productionTarget!).toStringAsFixed(1)}%'
                            : '—')),
                      DataCell(Text('${_day(r.startAt)} ${_time(r.startAt)}')),
                      DataCell(Text('${_day(r.endAt)} ${_time(r.endAt)}')),
                      DataCell(Text('${r.good}')),
                      DataCell(Text('${r.nok}')),
                      DataCell(Text('${r.rework}')),
                      DataCell(Text(_factor(r.availability, r.availValid))),
                      DataCell(Text(_factor(r.performance, r.perfValid))),
                      DataCell(Text(_factor(r.quality, r.qualValid))),
                      DataCell(Text(_factor(r.oee, r.oeeValid))),
                      DataCell(Text(_seconds(r.runTime))),
                      DataCell(Text(_seconds(r.downTime))),
                      DataCell(Text(_seconds(r.idleTime))),
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        if (!r.timeSynchronized)
                          Tooltip(
                              message: context.tr(
                                  'std.shift.boundaryUnsynchronized'),
                              child: Icon(Icons.history_toggle_off,
                                  size: 18, color: warningColor(context))),
                        if (r.manualReset)
                          Tooltip(
                              message: context.tr(
                                  'std.shift.manualReset'),
                              child: Icon(Icons.pan_tool_outlined,
                                  size: 18, color: warningColor(context))),
                      ])),
                    ]),
                ],
              ),
            ),
            if (shift.truncated)
              LText('std.shift.truncated',
                  style: theme.textTheme.bodySmall),
          ],
        ]),
      ),
    );
  }
}

class OeeCard extends StatelessWidget {
  final OeeSnapshot oee;
  final VoidCallback onReset; // act-or-explain handled by the caller
  const OeeCard({super.key, required this.oee, required this.onReset});

  static const _target = 0.85;

  Color _tone(BuildContext ctx, double v, bool valid) {
    if (!valid) return Theme.of(ctx).colorScheme.outline;
    if (v >= _target)
      return Theme.of(ctx).colorScheme.onSurfaceVariant; // muted = good
    if (v >= 0.6) return warningColor(ctx);
    return Theme.of(ctx).colorScheme.error;
  }

  String _pct(double v, bool valid) =>
      valid ? '${(v * 100).toStringAsFixed(1)}%' : '—';

  @override
  Widget build(BuildContext context) {
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.speed_outlined),
            const SizedBox(width: kInlineItemGap),
            LText('std.module.card.oee', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            LText(_pct(oee.oee, oee.oeeValid),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: _tone(context, oee.oee, oee.oeeValid),
                    fontWeight: FontWeight.w700)),
            IconButton(
                tooltip: context.tr('std.oee.reset'),
                icon: const Icon(Icons.restart_alt, size: 20),
                onPressed: onReset),
          ]),
          Row(children: [
            _factor(context, 'std.oee.availability', oee.availability, oee.availValid),
            _factor(context, 'std.oee.performance', oee.performance, oee.perfValid),
            _factor(context, 'std.oee.quality', oee.quality, oee.qualValid),
          ]),
          if (oee.trend.length >= 2) ...[
            const SizedBox(height: 8),
            SizedBox(
                height: 36,
                width: double.infinity,
                child: CustomPaint(
                    painter: _Sparkline(
                        oee.trend, Theme.of(context).colorScheme.primary))),
          ],
        ]),
      ),
    );
  }

  Widget _factor(BuildContext context, String label, double v, bool valid) {
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LText(label, style: Theme.of(context).textTheme.bodySmall),
        LText(_pct(v, valid),
            style: TextStyle(
                fontWeight: FontWeight.w600, color: _tone(context, v, valid))),
        // Performance can exceed 1 (a fast cycle) or be NaN (L2).
        LinearProgressIndicator(
            value: valid && v.isFinite ? v.clamp(0.0, 1.0) : 0,
            minHeight: 4,
            color: _tone(context, v, valid)),
      ]),
    );
  }
}

class _Sparkline extends CustomPainter {
  final List<double> data;
  final Color color;
  _Sparkline(this.data, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final path = Path();
    if (data.length < 2) return;
    var started = false;
    for (var i = 0; i < data.length; i++) {
      // A non-finite sample is a gap in the line, not a point at NaN (L2):
      // the next finite sample starts a new segment instead of bridging it.
      if (!data[i].isFinite) {
        started = false;
        continue;
      }
      final x = i / (data.length - 1) * size.width;
      final y = size.height - (data[i].clamp(0.0, 1.0)) * size.height;
      if (!started) {
        started = true;
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _Sparkline old) =>
      old.data != data || old.color != color;
}
