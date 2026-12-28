/// The PLC panel registry as the HMI sees it (Core §3.10.3, HMI cluster spec
/// §3): one row per cluster panel, published read-only under every root Unit
/// that references the registry and written only through the owner's mailbox.
library;

/// One panel that takes part in the cluster.
class HmiPanel {
  /// `Flags` bits. Bit 1 is advisory: a heartbeat may change it. Bits 2 and 3
  /// change only at the access-policy level.
  static const int flagPeerServiceUp = 0x2;
  static const int flagViaGateway = 0x4;
  static const int flagStaticEntry = 0x8;

  /// Identity: a UUID the panel created once. Never the address.
  final String panelId;
  final String name;
  final String address;
  final int port;

  /// The panel's Ed25519 public key, 64 hex characters: what a peer trusts.
  final String peerKey;

  /// Hash of the customization the panel last published. Advisory.
  final String contentHash;
  final int flags;

  /// PLC clock (UTC). Null = never seen, as in a row an engineer filled in.
  final DateTime? lastSeen;
  final bool timeSynchronized;
  final DateTime? keyChanged;

  const HmiPanel({
    required this.panelId,
    this.name = '',
    this.address = '',
    this.port = 0,
    this.peerKey = '',
    this.contentHash = '',
    this.flags = 0,
    this.lastSeen,
    this.timeSynchronized = false,
    this.keyChanged,
  });

  bool get peerServiceUp => flags & flagPeerServiceUp != 0;
  bool get viaGateway => flags & flagViaGateway != 0;

  /// A row an engineer fixed: heartbeats never change it, and it never goes
  /// stale (§3.6).
  bool get isStatic => flags & flagStaticEntry != 0 || lastSeen == null;

  /// Not heard from for [age]. Stale rows are marked, never removed by the HMI.
  bool isStale(DateTime now, {Duration age = kPanelStaleAge}) {
    final seen = lastSeen;
    return !isStatic && seen != null && now.toUtc().difference(seen) > age;
  }

  HmiPanel copyWith({
    String? name,
    String? address,
    int? port,
    String? peerKey,
    String? contentHash,
    int? flags,
    DateTime? lastSeen,
    bool? timeSynchronized,
    DateTime? keyChanged,
  }) =>
      HmiPanel(
        panelId: panelId,
        name: name ?? this.name,
        address: address ?? this.address,
        port: port ?? this.port,
        peerKey: peerKey ?? this.peerKey,
        contentHash: contentHash ?? this.contentHash,
        flags: flags ?? this.flags,
        lastSeen: lastSeen ?? this.lastSeen,
        timeSynchronized: timeSynchronized ?? this.timeSynchronized,
        keyChanged: keyChanged ?? this.keyChanged,
      );
}

/// The PLC gave no answer to a registry request: link lost, or timed out.
const String kPanelNoAnswer = 'std.panels.noAnswer';

const Duration kPanelStaleAge = Duration(days: 30);

/// The table, as one root publishes it. The rows are the same data under every
/// root, so a client reads them once and sends requests to [ownerPath] only.
class PanelRegistry {
  /// The one root whose mailbox accepts registry requests. Empty means that no
  /// registry is attached: the station offers no cluster.
  final String ownerPath;

  /// Rows the table can hold on this controller.
  final int capacity;
  final int generation;
  final List<HmiPanel> rows;

  const PanelRegistry({
    this.ownerPath = '',
    this.capacity = 0,
    this.generation = 0,
    this.rows = const [],
  });

  bool get present => ownerPath.isNotEmpty;

  HmiPanel? byId(String panelId) {
    for (final row in rows) {
      if (row.panelId == panelId) return row;
    }
    return null;
  }
}

/// Request text of the registry (fixed order, `|`-separated ASCII, §3.2). The
/// PLC refuses a field that does not fit; the HMI checks first so an operator
/// is told before anything is sent.
class PanelRequest {
  const PanelRequest._();

  static final _name = RegExp(r'^[\x20-\x7e]{1,32}$');
  static final _address = RegExp(r'^[A-Za-z0-9.:-]{1,64}$');
  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');

  static bool isName(String value) =>
      _name.hasMatch(value) && !value.contains('|') && value.trim() == value;
  static bool isAddress(String value) => _address.hasMatch(value);
  static bool isKey(String value) => _hex64.hasMatch(value);
  static bool isHash(String value) => value.isEmpty || isKey(value);
  static bool isPort(int value) => value >= 1 && value <= 65535;

  static bool isValid(HmiPanel panel) =>
      isName(panel.name) &&
      isAddress(panel.address) &&
      isPort(panel.port) &&
      isKey(panel.peerKey) &&
      isHash(panel.contentHash);

  static String ident(HmiPanel panel) => '${panel.panelId}|${panel.name}';
  static String endpoint(HmiPanel panel) =>
      '${panel.address}|${panel.peerKey}|${panel.contentHash}';
  static String heartbeat(HmiPanel panel) =>
      '${panel.address}|${panel.contentHash}';
}
