library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fraktal_peer/fraktal_peer.dart';

import 'hmi_panel.dart';
import 'peer_runtime.dart';

/// Asking other panels: signed, and each one held to the key of its row.
class PeerConnections {
  /// Null = this member is not taking part.
  PeerIdentity? identity;

  void closeAll() {
    for (final client in _clients.values) {
      client.close();
    }
    _clients.clear();
  }

  /// One client per panel, for as long as its row stays the same: the proof of
  /// its key and the open connection serve the next exchange too.
  final Map<String, PeerClient> _clients = {};

  /// Forgets the panels that left the cluster.
  void retain(Set<String> panelIds) => _clients.removeWhere((id, client) {
        final gone = !panelIds.contains(id);
        if (gone) client.close();
        return gone;
      });

  PeerClient _client(HmiPanel peer) {
    final identity = this.identity;
    // A row filled in offline may hold anything; one that names no place is a
    // panel that cannot be reached, not a failure of the whole exchange.
    if (identity == null ||
        !PanelRequest.isAddress(peer.address) ||
        !PanelRequest.isPort(peer.port)) {
      throw const PeerUnavailable(PeerState.unreachable);
    }
    final target = PeerTarget(
        panelId: peer.panelId,
        address: peer.address,
        port: peer.port,
        publicKey: peer.peerKey);
    final known = _clients[peer.panelId];
    if (known != null && known.target == target) return known;
    known?.close();
    return _clients[peer.panelId] = PeerClient(identity, target);
  }

  Future<T> _exchange<T>(
      HmiPanel peer, Future<T> Function(PeerClient client) call) async {
    try {
      return await call(_client(peer));
    } on PeerException catch (error) {
      throw PeerUnavailable(error.failure == PeerFailure.untrusted
          ? PeerState.untrusted
          : PeerState.unreachable);
    } on FormatException {
      // An address that passes the registry's rule and is still no host.
      throw const PeerUnavailable(PeerState.unreachable);
    } on ArgumentError {
      throw const PeerUnavailable(PeerState.unreachable);
    }
  }

  Future<PeerState> probe(HmiPanel peer) async {
    try {
      await _exchange(peer, (client) => client.info());
      return PeerState.reachable;
    } on PeerUnavailable catch (error) {
      return error.state;
    }
  }

  Future<ClusterReply> request(HmiPanel peer, String method, String target,
          {Object? json}) =>
      _exchange(peer, (client) async {
        final answer = await client.send(
            method, '${PeerProtocol.basePath}$target',
            body: json == null ? const [] : utf8.encode(jsonEncode(json)),
            headers: {
              if (json != null) 'content-type': 'application/json; charset=utf-8'
            });
        try {
          return ClusterReply(answer.status, answer.json);
        } on FormatException {
          return ClusterReply(answer.status, null);
        }
      });

  Future<Uint8List?> fetchMedia(HmiPanel peer, String sha256,
          {required int maxBytes}) =>
      _exchange(peer, (client) async {
        final answer = await client.send(
            'GET', '${PeerProtocol.basePath}/media/$sha256',
            unsigned: true,
            maxBytes: maxBytes,
            // 50 MiB of video over a slow plant network.
            within: const Duration(minutes: 5));
        return answer.status == 200 ? answer.body : null;
      });
}

/// Serves cluster routes to panels that proved who they are.
PeerHandler peerHandlerOf(ClusterHandler handler) => (request) async {
      final reply = await handler(ClusterRequest(
          request.method, request.uri, request.sender, request.body));
      final media = reply.media;
      return media == null
          ? PeerResponse.json(reply.status, reply.json)
          : PeerResponse.media(media.open(0, media.length), media.length,
              contentType: 'application/octet-stream');
    };

/// The panel's own HTTPS peer service and its client.
class NativePeerRuntime extends PeerConnections implements PeerRuntime {
  PeerServer? _server;

  @override
  bool get supported => true;

  @override
  bool get running => _server != null;

  @override
  String newKey() => PeerIdentity.newSeed();

  @override
  Future<String> start({
    required String panelId,
    required String key,
    required int port,
    required String? Function(String panelId) keyOf,
    required Map<String, Object?> Function() describe,
    required ClusterHandler handler,
  }) async {
    await stop();
    final PeerIdentity identity;
    try {
      identity = await PeerIdentity.fromSeed(panelId, key);
    } on ArgumentError {
      throw const ClusterException('std.panels.keyStoreFailed');
    }
    try {
      _server = await PeerServer.start(
        address: InternetAddress.anyIPv4,
        port: port,
        service: (certificate) => PeerService(
          identity: identity,
          guard: PeerRequestGuard(panelId: panelId, keyOf: keyOf),
          describe: describe,
          tlsFingerprint: () async => certificate.fingerprint,
          handler: peerHandlerOf(handler),
        ),
      );
    } on SocketException {
      throw const ClusterException('std.panels.portInUse');
    }
    this.identity = identity;
    return identity.publicKey;
  }

  @override
  Future<void> stop() async {
    final server = _server;
    _server = null;
    identity = null;
    closeAll();
    await server?.close();
  }

  @override
  Future<List<String>> localAddresses({String towards = ''}) async {
    final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
        type: InternetAddressType.IPv4);
    return rankAddresses([
      for (final interface in interfaces)
        for (final address in interface.addresses) address.address,
    ], towards);
  }
}

/// The address on the controller's own network first (cluster spec §3.3): the
/// one sharing the longest prefix with it. Otherwise the order as listed.
List<String> rankAddresses(List<String> addresses, String towards) {
  final target = InternetAddress.tryParse(towards)?.rawAddress;
  if (target == null || target.length != 4) return addresses;
  int shared(String address) {
    final raw = InternetAddress(address).rawAddress;
    var bits = 0;
    for (var i = 0; i < 4; i++) {
      final difference = raw[i] ^ target[i];
      if (difference == 0) {
        bits += 8;
        continue;
      }
      return bits + 8 - difference.bitLength;
    }
    return bits;
  }

  final ranked = [
    for (final (index, address) in addresses.indexed)
      (address: address, bits: shared(address), index: index),
  ]..sort((a, b) =>
      a.bits != b.bits ? b.bits - a.bits : a.index - b.index);
  return [for (final entry in ranked) entry.address];
}
