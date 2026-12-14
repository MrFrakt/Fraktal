library;

import 'dart:async';
import 'dart:typed_data';

import 'cip_transport.dart';
import 'opcua_session_client.dart';

/// Optional capability: a complete guarded row owns one read-only connection.
/// Transports without this capability retain their serial behavior.
abstract interface class CipGroupedReadTransport implements CipReadTransport {
  int get groupConcurrency;
  Future<T> withGroup<T>(Future<T> Function(CipReadTransport) work);
}

/// Optional capacity for combining bounded rows on one leased connection.
/// Null preserves the original reader when any connection lacks read batching.
abstract interface class CipBatchedGroupReadTransport
    implements CipGroupedReadTransport {
  int? get groupBatchBytes;
}

final class CipReadPool implements CipBatchedGroupReadTransport {
  static const _maximumConnections = 4;
  final List<CipReadTransport> _transports;
  final List<CipReadTransport> _available;
  final Future<CipReadTransport> Function()? _open;
  final List<Completer<CipReadTransport>> _waiting = [];
  bool _closed = false;

  CipReadPool.fromConnected(List<CipReadTransport> transports)
      : this._(transports, null);

  /// Connected transports, and how to open one more to the same controller,
  /// as [connect] builds them: a connection a pool closes or loses can be
  /// replaced.
  CipReadPool.reopening(List<CipReadTransport> transports,
      Future<CipReadTransport> Function() open)
      : this._(transports, open);

  CipReadPool._(List<CipReadTransport> transports, this._open)
      : _transports = List.of(transports),
        _available = List.of(transports) {
    if (transports.isEmpty ||
        transports.length > _maximumConnections ||
        transports.toSet().length != transports.length) {
      throw ArgumentError('One to four distinct read transports required.');
    }
  }

  static Future<CipReadPool> connect(
      {required String host,
      int port = 44818,
      int slot = 0,
      String? expectSerial}) async {
    final opened = <CipReadTransport>[];
    try {
      final first = await CipSocketTransport.connect(
          host: host, port: port, slot: slot, expectSerial: expectSerial);
      opened.add(first);
      final serial = first.controllerSerial.toRadixString(16).padLeft(8, '0');
      for (var i = 1; i < _maximumConnections; i++) {
        opened.add(await CipSocketTransport.connect(
            host: host, port: port, slot: slot, expectSerial: serial));
      }
      return CipReadPool._(
          opened,
          () => CipSocketTransport.connect(
              host: host, port: port, slot: slot, expectSerial: serial));
    } on Object {
      await Future.wait(opened.map((transport) => transport.close()));
      rethrow;
    }
  }

  @override
  int get groupConcurrency => _transports.length;

  @override
  int? get groupBatchBytes {
    int? capacity;
    for (final transport in _transports) {
      if (transport is! CipBatchReadTransport) return null;
      final bytes = transport.readBatchBytes;
      if (capacity == null || bytes < capacity) capacity = bytes;
    }
    return capacity;
  }

  @override
  Future<T> withGroup<T>(Future<T> Function(CipReadTransport) work) async {
    if (_closed) throw const OpcUaTransportException('CIP read pool closed.');
    late CipReadTransport transport;
    if (_available.isNotEmpty) {
      transport = _available.removeAt(0);
    } else {
      if (_waiting.length >= 64) {
        throw const OpcUaTransportException('CIP read queue exceeded.');
      }
      final waiter = Completer<CipReadTransport>();
      _waiting.add(waiter);
      transport = await waiter.future;
    }
    try {
      if (_closed) throw const OpcUaTransportException('CIP read pool closed.');
      // Renew only before starting work: no counter/body read is retried and
      // every replacement checks the originally discovered controller serial.
      // A transport that failed during an earlier lease (abort, timeout,
      // malformed reply) is terminal too: handing it out again would fail
      // every later lease on it, so it is replaced like an idle close (L13).
      if (transport is CipSocketTransport &&
          (transport.closedWhileIdle || transport.isClosed) &&
          _open != null) {
        final index = _transports.indexOf(transport);
        final replacement = await _open!();
        if (_closed) {
          await replacement.close();
          throw const OpcUaTransportException('CIP read pool closed.');
        }
        _transports[index] = replacement;
        transport = replacement;
      }
      final result = await work(transport);
      if (_closed) throw const OpcUaTransportException('CIP read pool closed.');
      return result;
    } finally {
      if (!_closed) {
        if (_waiting.isNotEmpty) {
          _waiting.removeAt(0).complete(transport);
        } else {
          _available.add(transport);
        }
      }
    }
  }

  @override
  Future<CipReply> request(int service, Uint8List path, [Uint8List? data]) =>
      _boundedRequest(service, path, data, withGroup);

  static Future<CipReply> _boundedRequest(
      int service,
      Uint8List path,
      Uint8List? data,
      Future<CipReply> Function(Future<CipReply> Function(CipReadTransport))
          lease) {
    if (path.length > 510 || (data?.length ?? 0) > 4000)
      return Future.error(
          const FormatException('CIP read request exceeds bounds.'));
    path = Uint8List.fromList(path);
    data = data == null ? null : Uint8List.fromList(data);
    if (!cipReadRequestAllowed(service, path, data)) {
      return Future.error(const FormatException(
          'Only bounded CIP read services are available.'));
    }
    return lease((transport) => transport.request(service, path, data));
  }

  /// A view of this pool for one startup concurrency trial (review Wave 6).
  CipReadPoolTrial trial() => CipReadPoolTrial._(this);

  /// Keeps [count] connections and closes the rest (review Wave 6).
  ///
  /// Startup qualification calls it, before any sample is published, when
  /// parallel rows read no faster or failed outright: a controller that
  /// serializes its connections (Logix Echo) gains nothing from them, and an
  /// idle extra contends with the session's own requests. A connection in
  /// [failed], aborted by a failed trial, is never kept: one is opened, to
  /// the controller serial the pool was discovered with, in its place.
  /// While any connection is leased nothing changes, and the answer is false.
  Future<bool> retainConnections(int count,
      {Set<CipReadTransport> failed = const {}}) async {
    if (_closed) throw const OpcUaTransportException('CIP read pool closed.');
    if (count < 1 || count > _maximumConnections) {
      throw ArgumentError('One to four read connections required.');
    }
    if (_available.length != _transports.length || _waiting.isNotEmpty) {
      return false;
    }
    final keep = [
      for (final transport in _transports)
        if (!failed.contains(transport)) transport
    ].take(count).toList();
    final drop = [
      for (final transport in _transports)
        if (!keep.contains(transport)) transport
    ];
    _available.clear(); // a lease waits while the pool changes
    try {
      while (keep.length < count) {
        final open = _open;
        if (open == null) {
          throw const OpcUaTransportException(
              'No CIP read connection survived qualification.');
        }
        final replacement = await open();
        if (_closed) {
          await replacement.close();
          throw const OpcUaTransportException('CIP read pool closed.');
        }
        keep.add(replacement);
      }
    } on Object {
      for (final transport in keep) {
        if (!_transports.contains(transport)) transport.abort();
      }
      abort();
      rethrow;
    }
    _transports
      ..clear()
      ..addAll(keep);
    _available.addAll(keep);
    while (_waiting.isNotEmpty && _available.isNotEmpty) {
      _waiting.removeAt(0).complete(_available.removeAt(0));
    }
    await Future.wait(drop.map((transport) => transport.close()));
    return true;
  }

  void _stop() {
    _closed = true;
    _available.clear();
    for (final waiter in _waiting) {
      waiter.completeError(
          const OpcUaTransportException('CIP read pool closed.'));
    }
    _waiting.clear();
  }

  @override
  void abort() {
    if (_closed) return;
    _stop();
    for (final transport in _transports) {
      transport.abort();
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _stop();
    await Future.wait(_transports.map((transport) => transport.close()));
  }
}

/// One startup concurrency trial over a [CipReadPool] (review Wave 6).
///
/// Its rows lease the pool's connections as a plan's rows do, but its abort
/// ends only the trial: the connections its rows hold are aborted - a
/// timed-out read may still be in flight on them - and no row of the trial
/// leases again. The pool stays open, so a controller that serializes its
/// connections, whose parallel rows time out (Logix Echo), keeps the session
/// a one-connection trial has just proved instead of losing it whole.
final class CipReadPoolTrial implements CipBatchedGroupReadTransport {
  final CipReadPool _pool;
  final Set<CipReadTransport> _leased = {};
  final List<Future<void>> _work = [];
  bool _ended = false;

  /// The connections this trial aborted: never kept by the pool.
  final Set<CipReadTransport> aborted = {};

  CipReadPoolTrial._(this._pool);

  @override
  int get groupConcurrency => _pool.groupConcurrency;

  @override
  int? get groupBatchBytes => _pool.groupBatchBytes;

  @override
  Future<T> withGroup<T>(Future<T> Function(CipReadTransport) work) {
    if (_ended) {
      return Future.error(
          const OpcUaTransportException('CIP qualification trial ended.'));
    }
    final run = _pool.withGroup((transport) async {
      if (_ended) {
        throw const OpcUaTransportException('CIP qualification trial ended.');
      }
      _leased.add(transport);
      try {
        return await work(transport);
      } on Object {
        // A row that failed on this connection (a timeout, a broken frame)
        // leaves it in no known state, and the pool takes it back as soon as
        // this lease ends, before the trial is aborted: it is recorded now,
        // so the pool never keeps it (review Wave 6 follow-up).
        aborted.add(transport);
        transport.abort();
        rethrow;
      } finally {
        _leased.remove(transport);
      }
    });
    _work.add(run.then((_) {}, onError: (Object _) {}));
    return run;
  }

  @override
  Future<CipReply> request(int service, Uint8List path, [Uint8List? data]) =>
      CipReadPool._boundedRequest(service, path, data, withGroup);

  @override
  void abort() {
    _ended = true;
    for (final transport in List.of(_leased)) {
      aborted.add(transport);
      transport.abort();
    }
  }

  /// A trial never closes its pool: closing it ends the trial.
  @override
  Future<void> close() async => abort();

  /// Completes once no row of this trial holds or awaits a connection.
  Future<void> settle() => Future.wait(List.of(_work));
}
