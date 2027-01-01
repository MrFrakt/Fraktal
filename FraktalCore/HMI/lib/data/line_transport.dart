import 'automatic_line.dart';

/// A transfer ID survives a lost acknowledgement. The sequence distinguishes
/// two laps of the same pill across the same pair of stops.
typedef CarrierTransfer = ({int id, String uid, String from, String to});

/// Single-lane occupancy for the simulation. The station owns permission to
/// release tooling. This ledger owns space and validates transfer feedback.
class LineTransport {
  final Map<String, String> _at;
  final Map<String, CarrierTransfer> _inbound = {};
  final Set<int> _departed = {};
  int _sequence = 0;

  LineTransport(Map<String, String> initial) : _at = Map.of(initial) {
    if (_at.length >= AutomaticLine.slots.length ||
        _at.keys.any((slot) => !AutomaticLine.slots.contains(slot)) ||
        _at.values.any((uid) => uid.trim().isEmpty) ||
        _at.values.toSet().length != _at.length) {
      throw ArgumentError(
          'Expected unique carriers and at least one free slot');
    }
  }

  String? occupant(String slot) => _at[slot];
  bool available(String slot) =>
      AutomaticLine.slots.contains(slot) &&
      !_at.containsKey(slot) &&
      !_inbound.containsKey(slot);

  /// A snapshot of fixtures between sensors, excluding grants still at source.
  List<CarrierTransfer> get travelling => [
        for (final transfer in _inbound.values)
          if (_departed.contains(transfer.id)) transfer,
      ];

  /// Only the next physical position can be reserved. Repeated scans return
  /// the same outstanding grant. No passing, even at transit-only docks.
  CarrierTransfer? reserve(String from) {
    final uid = _at[from];
    if (uid == null) return null;
    final route = AutomaticLine.slots;
    final to = route[(route.indexOf(from) + 1) % route.length];
    final prior = _inbound[to];
    if (prior != null) {
      // A following carrier may already be at the same source.
      return prior.uid == uid ? prior : null;
    }
    if (!available(to)) return null;
    return _inbound[to] = (id: ++_sequence, uid: uid, from: from, to: to);
  }

  bool cancel(CarrierTransfer transfer) {
    if (_inbound[transfer.to] != transfer || _departed.contains(transfer.id)) {
      return false;
    }
    _inbound.remove(transfer.to);
    return true;
  }

  bool confirmExit(CarrierTransfer transfer) {
    if (_inbound[transfer.to] != transfer ||
        _at[transfer.from] != transfer.uid ||
        !_departed.add(transfer.id)) {
      return false;
    }
    _at.remove(transfer.from);
    return true;
  }

  /// Call on positive arrival feedback. At an equipped WP require a good
  /// RFID read before committing identity. Entry gates have no reader.
  bool confirmArrival(CarrierTransfer transfer, {String? readUid}) {
    if (_inbound[transfer.to] != transfer ||
        !_departed.contains(transfer.id) ||
        (AutomaticLine.readerStops.contains(transfer.to) && readUid == null) ||
        (readUid != null && readUid != transfer.uid)) {
      return false;
    }
    _departed.remove(transfer.id);
    _inbound.remove(transfer.to);
    _at[transfer.to] = transfer.uid;
    return true;
  }
}
