import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'gateway_link.dart';

GatewayLink? createGatewayLink() => _FetchLink();

class _FetchLink implements GatewayLink {
  @override
  Future<(int, Uint8List)> call(String method, String route,
      {Uint8List? body}) async {
    final headers = web.Headers()
      ..set('x-fraktal-cluster', '1')
      ..set('content-type', 'application/octet-stream');
    final response = await web.window
        .fetch(
            '/fraktal/cluster/v1$route'.toJS,
            web.RequestInit(
              method: method,
              headers: headers,
              body: body?.toJS,
              cache: 'no-store',
              redirect: 'error',
              signal: web.AbortSignal.timeout(
                  const Duration(minutes: 5).inMilliseconds),
            ))
        .toDart;
    final bytes = (await response.arrayBuffer().toDart).toDart.asUint8List();
    return (response.status, bytes);
  }
}
