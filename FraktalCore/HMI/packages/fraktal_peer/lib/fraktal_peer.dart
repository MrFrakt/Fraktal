/// Panel-to-panel service of the Fraktal HMI cluster (cluster spec §4).
///
/// Each panel has one Ed25519 key pair; the public key is its row in the PLC
/// panel registry, and that row is the whole trust anchor. TLS carries the
/// bytes under a throwaway certificate, signatures say who sent them.
///
/// `dart:io` only: a browser takes part through its gateway.
library;

export 'src/peer_auth.dart';
export 'src/peer_client.dart';
export 'src/peer_identity.dart';
export 'src/peer_server.dart';
export 'src/self_signed_certificate.dart';
