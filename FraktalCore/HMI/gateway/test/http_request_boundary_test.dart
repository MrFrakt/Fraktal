// H-27: an exception escaping one unawaited HTTP handler ended the gateway
// process for every HMI it served. serveHttpRequest is the boundary.
import 'dart:async';
import 'dart:io';

import 'package:fraktal_gateway/fraktal_gateway.dart';
import 'package:test/test.dart';

void main() {
  test('a failing handler is logged and its response closed', () async {
    final request = _Request();
    final log = <String>[];
    await serveHttpRequest(request,
        (_) async => throw const HttpException('client went away'), log.add);
    expect(log.single, contains('stage=http-request-failed'));
    expect(log.single, contains('path=/main.dart.js'));
    expect(request.closed, isTrue);
  });

  test('a response that can no longer close does not escape either', () async {
    final request = _Request(closeError: const SocketException('reset'));
    final uncaught = <Object>[];
    await runZonedGuarded(
      () => serveHttpRequest(
          request, (_) async => throw StateError('mid-stream'), (_) {}),
      (error, _) => uncaught.add(error),
    );
    expect(uncaught, isEmpty);
  });

  test('a handler that succeeds is not logged', () async {
    final log = <String>[];
    await serveHttpRequest(_Request(), (_) async {}, log.add);
    expect(log, isEmpty);
  });
}

class _Request implements HttpRequest {
  _Request({this.closeError});

  final Object? closeError;
  bool closed = false;

  @override
  final Uri uri = Uri.parse('/main.dart.js');

  @override
  late final HttpResponse response = _Response(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response implements HttpResponse {
  _Response(this._request);

  final _Request _request;

  @override
  Future<void> close() async {
    final error = _request.closeError;
    if (error != null) throw error;
    _request.closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
