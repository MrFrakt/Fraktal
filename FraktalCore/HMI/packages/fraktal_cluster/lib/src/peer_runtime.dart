/// The seam between the cluster logic and the sockets that carry it: a native
/// panel runs `fraktal_peer`, a browser has no service of its own (its gateway
/// is the cluster panel, cluster spec §4.4).
library;

import 'dart:typed_data';

import 'hmi_panel.dart';

/// A request another cluster panel proved it sent.
class ClusterRequest {
  final String method;
  final Uri uri;

  /// The sender's panel id: a registry row that proved its key.
  final String sender;
  final Uint8List body;
  const ClusterRequest(this.method, this.uri, this.sender, this.body);
}

class ClusterReply {
  final int status;
  final Object? json;

  /// Media instead of JSON. The asker names it by its hash and checks that.
  final ClusterMedia? media;
  const ClusterReply(this.status, this.json) : media = null;
  const ClusterReply.stream(ClusterMedia this.media)
      : status = 200,
        json = null;
  ClusterReply.media(Uint8List bytes) : this.stream(ClusterMedia.bytes(bytes));
}

/// A media body that is read as it is sent: a video never lies in memory once
/// per panel that asks for it.
class ClusterMedia {
  final int length;

  /// The bytes from [start] up to, not including, [end].
  final Stream<List<int>> Function(int start, int end) open;
  const ClusterMedia(this.length, this.open);

  ClusterMedia.bytes(Uint8List bytes)
      : this(bytes.length,
            (start, end) => Stream.value(Uint8List.sublistView(bytes, start, end)));
}

typedef ClusterHandler = Future<ClusterReply> Function(ClusterRequest request);

/// What asking a peer who it is came to.
enum PeerState {
  checking,

  /// It answered and proved the key of its registry row.
  reachable,

  /// Nothing answered there: ordinary, a panel may be switched off.
  unreachable,

  /// Something answered that is not that panel.
  untrusted,
}

/// A panel did not take part in an exchange: off, or not the one registered.
class PeerUnavailable extends ClusterException {
  final PeerState state;
  const PeerUnavailable(this.state) : super('std.panels.peerUnreachable');
}

/// A failure the operator can act on, as a localization key.
class ClusterException implements Exception {
  final String messageKey;
  const ClusterException(this.messageKey);

  @override
  String toString() => 'ClusterException($messageKey)';
}

abstract class PeerRuntime {
  /// Whether this platform can take part itself.
  bool get supported;
  bool get running;

  /// A new private key.
  String newKey();

  /// Starts the service and returns the panel's public key.
  Future<String> start({
    required String panelId,
    required String key,
    required int port,
    required String? Function(String panelId) keyOf,
    required Map<String, Object?> Function() describe,
    required ClusterHandler handler,
  });
  Future<void> stop();

  /// This host's addresses other panels could use, best first. [towards] is
  /// the controller's address when it is known.
  Future<List<String>> localAddresses({String towards = ''});

  Future<PeerState> probe(HmiPanel peer);

  /// One signed exchange. [target] is the route below the protocol's base path.
  /// Throws [PeerUnavailable] when there was no answer to trust.
  Future<ClusterReply> request(HmiPanel peer, String method, String target,
      {Object? json});

  /// A media object by hash, or null when that panel does not hold it. The
  /// bytes are not yet checked.
  Future<Uint8List?> fetchMedia(HmiPanel peer, String sha256,
      {required int maxBytes});
}

class UnsupportedPeerRuntime implements PeerRuntime {
  const UnsupportedPeerRuntime();

  @override
  bool get supported => false;
  @override
  bool get running => false;
  @override
  String newKey() => throw const ClusterException('std.panels.unsupported');
  @override
  Future<String> start({
    required String panelId,
    required String key,
    required int port,
    required String? Function(String panelId) keyOf,
    required Map<String, Object?> Function() describe,
    required ClusterHandler handler,
  }) =>
      throw const ClusterException('std.panels.unsupported');
  @override
  Future<void> stop() async {}
  @override
  Future<List<String>> localAddresses({String towards = ''}) async => const [];
  @override
  Future<PeerState> probe(HmiPanel peer) async => PeerState.unreachable;
  @override
  Future<ClusterReply> request(HmiPanel peer, String method, String target,
          {Object? json}) async =>
      throw const PeerUnavailable(PeerState.unreachable);
  @override
  Future<Uint8List?> fetchMedia(HmiPanel peer, String sha256,
          {required int maxBytes}) async =>
      throw const PeerUnavailable(PeerState.unreachable);
}
