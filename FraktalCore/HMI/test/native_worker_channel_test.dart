import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_opcua_client/src/native_worker_channel.dart';

/// A stand-in for a native worker: answers 'echo', never answers 'hang',
/// exits on 'exit', throws an uncaught error on 'crash' and acknowledges
/// 'close'.
void _fakeWorker(SendPort host) {
  final inbox = ReceivePort();
  host.send(inbox.sendPort);
  inbox.listen((message) {
    if (message is! Map) return;
    final id = message['id'];
    switch (message['operation']) {
      case 'echo':
        host.send({'id': id, 'ok': true, 'value': message['value']});
      case 'fail':
        host.send({'id': id, 'ok': false, 'error': 'refused'});
      case 'hang':
        break;
      case 'exit':
        Isolate.exit();
      case 'crash':
        unawaited(Future<void>.microtask(() => throw StateError('worker crashed')));
      case 'close':
        host.send({'id': id, 'ok': true, 'value': true});
        inbox.close();
    }
  });
}

class _ChannelError implements Exception {
  final String message;
  const _ChannelError(this.message);
  @override
  String toString() => message;
}

Future<NativeWorkerChannel> _spawn() => NativeWorkerChannel.spawn(
      _fakeWorker,
      label: 'Fake',
      debugName: 'fake-native-worker',
      readyTimeout: const Duration(seconds: 10),
      error: _ChannelError.new,
    );

void main() {
  test('answers and refusals reach the caller', () async {
    final channel = await _spawn();
    addTearDown(channel.close);

    expect(await channel.call('echo', arguments: {'value': 7}), 7);
    await expectLater(channel.call('fail'), throwsA(isA<_ChannelError>()));
    expect(channel.closed, isFalse);
  });

  test('a hung call aborts the channel and fails every call in flight',
      () async {
    final channel = await _spawn();
    addTearDown(channel.close);

    final other = channel.call('hang');
    await expectLater(
      channel.call('hang', timeout: const Duration(milliseconds: 100)),
      throwsA(isA<_ChannelError>()
          .having((e) => e.message, 'message', contains('timed out'))),
    );
    await expectLater(other, throwsA(isA<_ChannelError>()));
    expect(channel.closed, isTrue);
    await expectLater(channel.call('echo'), throwsA(isA<_ChannelError>()));
  });

  test('a worker that exits fails pending calls instead of hanging them',
      () async {
    final channel = await _spawn();
    addTearDown(channel.close);

    final pending = channel.call('hang');
    unawaited(channel.call('exit').then((_) {}, onError: (_) {}));
    await expectLater(
      pending.timeout(const Duration(seconds: 10)),
      throwsA(isA<_ChannelError>()
          .having((e) => e.message, 'message', contains('stopped'))),
    );
    expect(channel.closed, isTrue);
  });

  test('a worker that crashes fails pending calls with its error', () async {
    final channel = await _spawn();
    addTearDown(channel.close);

    final pending = channel.call('hang');
    unawaited(channel.call('crash').then((_) {}, onError: (_) {}));
    await expectLater(
      pending.timeout(const Duration(seconds: 10)),
      throwsA(isA<_ChannelError>()
          .having((e) => e.message, 'message', contains('worker crashed'))),
    );
    expect(channel.closed, isTrue);
  });

  test('concurrent closes share one close and refuse new calls at once',
      () async {
    final channel = await _spawn();

    final first = channel.close();
    final second = channel.close();
    expect(identical(first, second), isTrue);
    await expectLater(channel.call('echo'), throwsA(isA<_ChannelError>()));
    await first;
    expect(channel.closed, isTrue);
  });

  test('close completes for a channel whose worker already stopped',
      () async {
    final channel = await _spawn();
    await expectLater(
      channel.call('hang', timeout: const Duration(milliseconds: 50)),
      throwsA(isA<_ChannelError>()),
    );
    await channel.close().timeout(const Duration(seconds: 5));
  });

  test('paths and C strings that native code would misread are refused', () {
    expect(joinNativePaths(['A/B', 'C']), 'A/B\nC');
    expect(() => joinNativePaths(['A\nB']), throwsArgumentError);
    expect(() => joinNativePaths(['A\u0000B']), throwsArgumentError);
    expect(() => checkNativeText('pass\u0000word', 'password'),
        throwsArgumentError);
    expect(checkNativeText('plain', 'value'), 'plain');
  });

  test('a native secret is overwritten before it is freed', () {
    final secret = 'hunter2'.toNativeUtf8(allocator: calloc);
    try {
      wipeNativeSecret(secret);
      expect(secret.cast<Uint8>().asTypedList(7), everyElement(0));
    } finally {
      calloc.free(secret);
    }
    // The freeing form accepts a malloc'd secret and a null pointer.
    freeNativeSecret('hunter2'.toNativeUtf8());
    freeNativeSecret(nullptr);
  });
}
