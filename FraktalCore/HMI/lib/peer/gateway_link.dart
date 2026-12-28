/// A browser's way to the gateway that serves it, for its part in the HMI
/// cluster (cluster spec §4.4). Same origin only.
library;

import 'dart:typed_data';

import 'gateway_link_stub.dart'
    if (dart.library.js_interop) 'gateway_link_web.dart' as platform;

abstract class GatewayLink {
  /// One request below `/fraktal/cluster/v1`. Throws when nothing answered.
  Future<(int status, Uint8List body)> call(String method, String route,
      {Uint8List? body});
}

/// Null on a native panel: it takes part itself.
GatewayLink? createGatewayLink() => platform.createGatewayLink();
