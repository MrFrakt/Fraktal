/// The published panel registry out of browse-path values, as the HMI's
/// snapshot and the gateway's own read both hold them.
library;

import 'hmi_panel.dart';

/// Normalizes the two deployed transport encodings: OPC UA DateTime is a
/// 100-ns count from 1601, while ADS exposes TwinCAT DT as Unix seconds.
DateTime? plcDateTime(Object? value) {
  if (value is String && value.contains(RegExp(r'[^0-9-]'))) {
    return DateTime.tryParse(value)?.toUtc();
  }
  final raw = value is num && value.isFinite
      ? value.toInt()
      : value is String
          ? int.tryParse(value)
          : null;
  if (raw == null || raw == 0) return null;
  try {
    if (raw.abs() >= 10000000000000000) {
      const uaUnixOffset100ns = 116444736000000000;
      return DateTime.fromMicrosecondsSinceEpoch(
          (raw - uaUnixOffset100ns) ~/ 10,
          isUtc: true);
    }
    if (raw.abs() >= 100000000000000) {
      return DateTime.fromMicrosecondsSinceEpoch(raw, isUtc: true);
    }
    if (raw.abs() >= 100000000000) {
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    }
    return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
  } on Object {
    return null;
  }
}

/// Core §3.10.3. Null when the root publishes no `Panels` at all; present with
/// an empty owner when it publishes the member but references no registry.
/// [rowPrefix] gives the path of the n-th published row, counted from 1, or
/// null past the last: TwinCAT and TIA index from 1, Allen-Bradley from 0.
PanelRegistry? panelRegistryOf(Map<String, Object?> values, String base,
    String? Function(int position) rowPrefix) {
  final panels = '$base/Panels';
  if (!values.containsKey('$panels/OwnerPath')) return null;
  String text(Object? value) => switch (value) {
        final String text => text,
        _ => '',
      };
  int number(Object? value) => switch (value) {
        final num number when number.isFinite => number.toInt(),
        _ => 0,
      };
  final count = number(values['$panels/Count']).clamp(0, 256);
  final rows = <HmiPanel>[];
  var capacity = 0;
  for (var i = 1; i <= 256; i++) {
    final prefix = rowPrefix(i);
    if (prefix == null) break;
    capacity = i;
    if (i > count) continue;
    final id = text(values['$prefix/PanelId']);
    if (id.isEmpty) continue;
    rows.add(HmiPanel(
      panelId: id,
      name: text(values['$prefix/Name']),
      address: text(values['$prefix/Address']),
      port: number(values['$prefix/Port']),
      peerKey: text(values['$prefix/PeerKey']),
      contentHash: text(values['$prefix/ContentHash']),
      flags: number(values['$prefix/Flags']),
      lastSeen: plcDateTime(values['$prefix/LastSeen']),
      timeSynchronized: values['$prefix/TimeSynchronized'] == true,
      keyChanged: plcDateTime(values['$prefix/KeyChanged']),
    ));
  }
  return PanelRegistry(
    ownerPath: text(values['$panels/OwnerPath']),
    capacity: capacity,
    generation: number(values['$panels/Generation']),
    rows: List.unmodifiable(rows),
  );
}
