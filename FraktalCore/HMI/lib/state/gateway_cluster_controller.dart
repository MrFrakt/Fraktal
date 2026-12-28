/// The HMI cluster as a browser takes part in it: through its gateway, which
/// is the panel in the controller's list (cluster spec §4.4). To this browser
/// the gateway is the one other member; the gateway talks to the rest.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../data/plc_repository.dart';
import '../domain/hmi_panel.dart';
import '../peer/gateway_link.dart';
import '../peer/peer_runtime.dart';
import 'cluster_controller.dart';

class GatewayClusterController extends ClusterController {
  final GatewayLink link;

  /// How often the browser looks for news: the gateway cannot call it.
  final Duration pollInterval;

  GatewayClusterController(this.link,
      {this.pollInterval = const Duration(seconds: 10), super.heartbeatInterval})
      : super(runtime: const UnsupportedPeerRuntime());

  /// The gateway's row as it says itself; null = this gateway has no part.
  HmiPanel? _gateway;
  Timer? _poll;
  Timer? _beatTimer;

  @override
  bool get available => _gateway != null;
  @override
  bool get serving => available;
  @override
  bool get viaGateway => true;
  @override
  String get memberId => _gateway?.panelId ?? '';

  @override
  void configure({required String panelId, required ClusterSettings settings}) {
    // Whether it takes part is the gateway's setting, not this browser's.
    super.configure(panelId: panelId, settings: const ClusterSettings());
    _poll ??= Timer.periodic(pollInterval, (_) => unawaited(poll()));
    _beatTimer ??=
        Timer.periodic(heartbeatInterval, (_) => unawaited(beat()));
    unawaited(poll());
  }

  @override
  void observe(PlcRepository repo, PanelRegistry? registry,
          {required bool live}) =>
      attach(repo, registry, live: live);

  Object? _decoded(Uint8List bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      // A page of the site proxy, not the gateway's own answer.
      return null;
    }
  }

  void _take(Object? status) {
    if (status is! Map || status['panelId'] is! String) return;
    final name = '${status['name'] ?? ''}';
    final address = '${status['address'] ?? ''}';
    final port = status['port'];
    _gateway = HmiPanel(
      panelId: status['panelId'] as String,
      name: name,
      address: address,
      port: port is int ? port : 0,
      peerKey: '${status['peerKey'] ?? ''}',
      flags: HmiPanel.flagPeerServiceUp | HmiPanel.flagViaGateway,
    );
    final on = status['enabled'] == true;
    final peers = status['peers'];
    adopt(
      ClusterSettings(
          enabled: on,
          name: name,
          address: address,
          port: _gateway!.port),
      problem: on && registry != null && registry!.byId(memberId) == null
          ? 'std.panels.removed'
          : null,
      peers: {
        if (on && peers is Map)
          for (final MapEntry(:key, :value) in peers.entries)
            '$key': PeerState.values
                    .where((state) => state.name == value)
                    .firstOrNull ??
                PeerState.checking,
      },
    );
  }

  Future<void> _readStatus() async {
    final (status, body) = await link.call('GET', '/status');
    if (status == 200) _take(_decoded(body));
  }

  bool _polling = false;

  /// What is new at the gateway.
  Future<void> poll() async {
    if (_polling || busy) return;
    _polling = true;
    try {
      await _readStatus();
      if (enabled) await syncPeers();
    } on Object {
      // The gateway is away; the HMI's own link says so.
    } finally {
      _polling = false;
    }
  }

  @override
  Future<String> detectedAddress() async => _gateway?.address ?? '';

  HmiPanel _row(String name) => _gateway!
      .copyWith(name: name, contentHash: contentHash());

  @override
  Future<String> switchOn(ClusterSettings wanted) async {
    if (busy) return 'std.panels.busy';
    if (enabled) return '';
    if (_gateway == null) return 'std.panels.unsupported';
    final repo = this.repo, registry = this.registry;
    if (repo == null || !live) return kPanelNoAnswer;
    if (registry == null) return 'std.error.panelRegistryAbsent';
    if (!PanelRequest.isName(wanted.name)) return 'std.panels.nameInvalid';
    setBusy(true);
    try {
      final refusal =
          await repo.registerPanel(registry.ownerPath, _row(wanted.name));
      if (refusal.isNotEmpty) return refusal;
      final switched = await _switch(true, wanted.name);
      if (switched.isNotEmpty) {
        await repo.removePanel(registry.ownerPath, memberId);
      }
      return switched;
    } finally {
      setBusy(false);
    }
  }

  @override
  Future<String> switchOff() async {
    if (busy) return 'std.panels.busy';
    if (!enabled) return '';
    final repo = this.repo, registry = this.registry;
    if (repo == null || registry == null || !live) return kPanelNoAnswer;
    setBusy(true);
    try {
      final refusal = await repo.removePanel(registry.ownerPath, memberId);
      if (refusal.isNotEmpty && refusal != 'std.error.panelUnknown') {
        return refusal;
      }
      return await _switch(false, settings.name);
    } finally {
      setBusy(false);
    }
  }

  Future<String> _switch(bool on, String name) async {
    try {
      final (status, body) = await link.call('POST', '/switch',
          body: utf8.encode(jsonEncode({'enabled': on, 'name': name})));
      if (status == 403) return 'std.settings.adminOnly';
      if (status != 200) return 'std.panels.gatewayNoAnswer';
      _take(_decoded(body));
      return '';
    } on Object {
      return 'std.panels.gatewayNoAnswer';
    }
  }

  /// The gateway cannot write to the controller itself; whichever browser is
  /// open says that it is here.
  @override
  Future<void> beat() async {
    final repo = this.repo, registry = this.registry;
    final row = registry?.byId(memberId);
    if (!enabled || !live || repo == null || row == null || row.isStatic) {
      return;
    }
    await repo.panelHeartbeat(registry!.ownerPath, _row(settings.name));
  }

  @override
  List<HmiPanel> get otherPanels => [if (_gateway case final row?) row];

  @override
  Future<void> checkPeers() => poll();

  @override
  Future<ClusterReply> request(HmiPanel peer, String method, String target,
      {Object? json}) async {
    final body = json == null ? null : utf8.encode(jsonEncode(json));
    var reply = await _call(method, target, body);
    final answer = reply.json;
    final missing = answer is Map ? answer['missing'] : null;
    if (method != 'POST' || missing is! List || missing.isEmpty) return reply;
    // The gateway cannot fetch from a browser: it names what it lacks.
    for (final sha in missing) {
      final bytes = sha is String ? await readMedia(sha) : null;
      if (bytes != null) await _call('PUT', '/media/$sha', bytes);
    }
    if (answer is Map && answer['result'] == 'waiting') {
      reply = await _call(method, target, body);
    }
    return reply;
  }

  Future<ClusterReply> _call(
      String method, String target, Uint8List? body) async {
    try {
      final (status, bytes) = await link.call(method, target, body: body);
      return ClusterReply(status, _decoded(bytes));
    } on Object {
      throw const PeerUnavailable(PeerState.unreachable);
    }
  }

  @override
  Future<Uint8List?> fetchMedia(HmiPanel peer, String sha256,
      {required int maxBytes}) async {
    try {
      final (status, bytes) = await link.call('GET', '/media/$sha256');
      return status == 200 && bytes.length <= maxBytes ? bytes : null;
    } on Object {
      throw const PeerUnavailable(PeerState.unreachable);
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _beatTimer?.cancel();
    super.dispose();
  }
}

/// How this HMI takes part: a browser through its gateway, a panel itself.
ClusterController createClusterController() => switch (createGatewayLink()) {
      final link? => GatewayClusterController(link),
      null => ClusterController(),
    };
