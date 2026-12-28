/// Address changes this panel saw in the PLC panel registry (cluster spec
/// §3.2). A heartbeat needs no login, so an address can be changed by anything
/// on the network; the change cannot make a peer trusted, but it is shown.
library;

import '../domain/hmi_panel.dart';

class PanelAddressChange {
  final String panelName;
  final String from;
  final String to;
  final DateTime at;
  const PanelAddressChange(this.panelName, this.from, this.to, this.at);
}

class PanelAddressLog {
  static const int capacity = 50;

  final List<PanelAddressChange> _changes = [];
  final Map<String, String> _known = {};

  /// Newest first; since this app started.
  List<PanelAddressChange> get changes => List.unmodifiable(_changes);

  void observe(PanelRegistry registry, DateTime now) {
    for (final row in registry.rows) {
      final address = '${row.address}:${row.port}';
      final before = _known[row.panelId];
      _known[row.panelId] = address;
      if (before == null || before == address) continue;
      _changes.insert(0, PanelAddressChange(row.name, before, address, now));
      if (_changes.length > capacity) _changes.removeLast();
    }
    _known.removeWhere((id, _) => registry.byId(id) == null);
  }
}
