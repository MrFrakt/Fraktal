library;

import 'peer_runtime_base.dart';
import 'peer_runtime_stub.dart' if (dart.library.io) 'peer_runtime_io.dart'
    as platform;

export 'peer_runtime_base.dart';

PeerRuntime createPeerRuntime() => platform.createPeerRuntime();
