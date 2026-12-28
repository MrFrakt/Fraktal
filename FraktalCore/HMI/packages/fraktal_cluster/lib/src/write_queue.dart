library;

import 'dart:async';

/// Runs asynchronous operations one at a time, in the order they were asked
/// for. A failed operation reports to its own caller and does not stop the
/// ones queued behind it.
///
/// With nothing in flight the operation starts at once, in the caller's
/// zone, rather than behind an already-completed future: a completed future
/// delivers to its own zone, so a queue first used inside
/// `WidgetTester.runAsync` would otherwise run every later operation on the
/// real event loop, where a widget test's `pump` never reaches it.
class WriteQueue {
  Future<void> _tail = Future<void>.value();
  int _pending = 0;

  /// Whether an operation is queued or running.
  bool get busy => _pending > 0;

  Future<T> run<T>(FutureOr<T> Function() operation) {
    // Claim the slot BEFORE the operation runs: Future.sync runs its first
    // synchronous part immediately, and a busy check or a nested run() in
    // that part must already see this operation and queue behind it.
    final idle = _pending == 0;
    _pending++;
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    final Future<T> next =
        idle ? Future.sync(operation) : previous.then((_) => operation());
    void settle() {
      _pending--;
      done.complete();
    }

    unawaited(next.then((_) => settle(), onError: (Object _, StackTrace __) => settle()));
    return next;
  }
}
