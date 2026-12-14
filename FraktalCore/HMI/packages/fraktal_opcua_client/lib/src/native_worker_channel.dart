library;

import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// Builds the error a failed or aborted call completes with, so each client
/// keeps the exception type its callers already handle.
typedef NativeWorkerError = Object Function(String message);

/// The request channel to one isolate that owns a native session (OPC UA or
/// ADS). Every native call can block, so it runs in the worker; this side owns
/// the isolate, its ports and the table of calls in flight.
///
/// Written once for both native clients: spawn, bounded calls, a worker that
/// dies or hangs, and close all release the same resources the same way.
class NativeWorkerChannel {
  final String _label;
  final NativeWorkerError _error;
  final Isolate _isolate;
  final SendPort _worker;
  final ReceivePort _responses;
  final StreamSubscription<Object?> _subscription;
  final Map<int, Completer<Object?>> _pending = {};
  int _nextId = 1;
  bool _closed = false;
  Future<void>? _closing;

  NativeWorkerChannel._(this._label, this._error, this._isolate, this._worker,
      this._responses, this._subscription);

  /// Whether calls are refused: closed, aborted after a hung call, or the
  /// worker isolate exited or failed.
  bool get closed => _closed;

  /// Spawns [entryPoint] and waits up to [readyTimeout] for its request port.
  /// The worker must send its own [SendPort] first, then one map per request
  /// `{'id': int, 'ok': bool, 'value' | 'error': …}`.
  static Future<NativeWorkerChannel> spawn(
    void Function(SendPort host) entryPoint, {
    required String label,
    required String debugName,
    required Duration readyTimeout,
    required NativeWorkerError error,
  }) async {
    // A ReceivePort is single-subscription: the same listener carries the
    // handshake, every response and the isolate's exit and error events.
    final responses = ReceivePort();
    final ready = Completer<SendPort>();
    NativeWorkerChannel? channel;
    var stoppedEarly = false;
    final subscription = responses.listen((message) {
      if (message is SendPort) {
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      if (message is Map) {
        channel?._onResponse(message);
        return;
      }
      // null is the isolate's exit notice, a two-element list its uncaught
      // error. Either way nothing will answer the calls still in flight.
      final reason = message is List && message.isNotEmpty
          ? '$label worker failed: ${message.first}'
          : '$label worker stopped.';
      if (channel == null) {
        stoppedEarly = true;
        if (!ready.isCompleted) ready.completeError(error(reason));
      } else {
        channel._stop(reason);
      }
    });
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(
        entryPoint,
        responses.sendPort,
        debugName: debugName,
        onExit: responses.sendPort,
        onError: responses.sendPort,
        errorsAreFatal: true,
      );
      final worker = await ready.future.timeout(readyTimeout);
      channel = NativeWorkerChannel._(
          label, error, isolate, worker, responses, subscription);
      if (stoppedEarly) channel._stop('$label worker stopped.');
      return channel;
    } on Object {
      await subscription.cancel();
      responses.close();
      isolate?.kill(priority: Isolate.immediate);
      rethrow;
    }
  }

  /// Sends one request. With [timeout], a call the worker does not answer in
  /// time is treated as a worker stuck in a synchronous native call: the
  /// channel is aborted (isolate killed, every call failed) and the call fails.
  Future<Object?> call(String operation,
      {Map<String, Object?>? arguments, Duration? timeout}) {
    if (_closed) return Future.error(_error('$_label client is closed.'));
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _worker.send({'id': id, 'operation': operation, ...?arguments});
    if (timeout == null) return completer.future;
    return completer.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      _abort('$_label client aborted.');
      throw _error('$_label $operation timed out after '
          '${timeout.inSeconds}s (target unreachable or unresponsive).');
    });
  }

  void _onResponse(Map<Object?, Object?> message) {
    final id = message['id'];
    if (id is! int) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;
    if (message['ok'] == true) {
      completer.complete(message['value']);
    } else {
      completer.completeError(_error('${message['error']}'));
    }
  }

  void _failPending(String reason) {
    final pending = _pending.values.toList();
    _pending.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) completer.completeError(_error(reason));
    }
  }

  // The worker is gone (exited or failed): release this side.
  void _stop(String reason) {
    _closed = true;
    _failPending(reason);
    _release();
  }

  // The worker is stuck in native code and cannot be reused.
  void _abort(String reason) {
    _closed = true;
    _isolate.kill(priority: Isolate.immediate);
    _failPending(reason);
    _release();
  }

  void _release() {
    unawaited(_subscription.cancel());
    _responses.close();
  }

  /// Asks the worker to close its native session (bounded by [graceful]),
  /// then kills the isolate. Concurrent callers share one close; a channel
  /// that was aborted or whose worker stopped still releases its ports.
  Future<void> close({Duration graceful = const Duration(seconds: 2)}) =>
      _closing ??= _close(graceful);

  Future<void> _close(Duration graceful) async {
    if (!_closed) {
      final id = _nextId++;
      final completer = Completer<Object?>();
      _pending[id] = completer;
      // Refuse new calls from here on; only this close request is in flight.
      _closed = true;
      _worker.send({'id': id, 'operation': 'close'});
      try {
        await completer.future.timeout(graceful);
      } on Object {
        // The isolate is killed below even if the native close failed.
      }
    }
    _failPending('$_label client closed.');
    await _subscription.cancel();
    _responses.close();
    _isolate.kill(priority: Isolate.immediate);
  }
}

/// Joins browse paths into the newline-separated list the native bridges
/// read. A path holding a newline or NUL would be split or cut short and
/// address a different symbol, so it is refused.
String joinNativePaths(Iterable<String> paths) {
  for (final path in paths) {
    checkNativeText(path, 'browse path');
    if (path.contains('\n')) {
      throw ArgumentError.value(path, 'path', 'contains a newline');
    }
  }
  return paths.join('\n');
}

/// Refuses text a C string cannot carry: everything after a NUL is lost.
String checkNativeText(String value, String what) {
  if (value.contains('\u0000')) {
    throw ArgumentError.value(value, what, 'contains a NUL character');
  }
  return value;
}

/// Frees a native copy of a secret after overwriting it, so the password is
/// not left behind in freed heap memory.
void freeNativeSecret(Pointer<Utf8> secret) {
  if (secret == nullptr) return;
  wipeNativeSecret(secret);
  malloc.free(secret);
}

/// Overwrites a NUL-terminated native string with zero bytes in place.
void wipeNativeSecret(Pointer<Utf8> secret) {
  if (secret == nullptr) return;
  final length = secret.length;
  secret.cast<Uint8>().asTypedList(length).fillRange(0, length, 0);
}
