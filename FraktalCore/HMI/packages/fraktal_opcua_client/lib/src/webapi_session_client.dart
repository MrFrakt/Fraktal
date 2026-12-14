library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'opcua_session_client.dart';
import 'sha256.dart';

/// Siemens S7 **Web API** (JSON-RPC 2.0 over HTTPS) implementation of the
/// transport-neutral session contract — the licence-free Fraktal/TIA path
/// (Part IV §1 transport decision, §11.1a). Like [AdsSessionClient] it emits the
/// SAME `fraktal.opcua.snapshot.v1` browse-path document, so the repository,
/// the snapshot mapper and every view are unchanged.
///
/// Facts this client is built on, all measured on a CPU 1214C V4.7.3
/// (Specification/Siemens/Evidence/TIA_S1W_WEBAPI_2026-10-08.md):
/// * reads are **leaf-only** — a structure or `DTL` read whole is `204`, so
///   discovery expands every structure and array to its scalar leaves;
/// * cost is ≈ 57 ms per request + ≈ 15 ms per leaf, and the CPU serves one
///   request at a time across sessions — batches stay small so a mailbox
///   acknowledgement never queues behind a large snapshot;
/// * an idle keep-alive connection is closed after 1–2 s, while the login token
///   outlives it — connections are disposable, the session is not;
/// * a second `Api.Login` on a live token answers `101`; an expired token (2.5 min
///   idle) answers `2 Permission denied` — the client logs in again once.
class WebApiSessionClient
    implements
        OpcUaBulkReadClient,
        OpcUaTieredReadClient,
        OpcUaBatchSessionClient,
        OpcUaPathDiscoveryClient {
  /// Synthetic prefix, as the ADS client uses `PLC1/MAIN`: server-specific
  /// prefixes never enter Fraktal identity (OPCUA_TRANSPORT "Snapshot").
  static const String pathPrefix = 'PLC1';

  final WebApiTransport _transport;
  final String _user;
  final String _password;
  final List<String> _roots;
  final int _batchSize;
  final int _maxLeaves;
  final Duration _slowPeriod;
  final DateTime Function() _now;

  static const loginRejectedCode = 's7webLoginRejected';
  final void Function()? _onLoginRejected;
  bool _loginRejected = false;
  String? _token;
  Future<void>? _loginInFlight;
  DateTime? _lastRenewal;
  static const _renewalInterval = Duration(seconds: 5);
  bool _closed = false;
  List<WebApiLeaf> _leaves = const [];
  Map<String, WebApiLeaf> _leafByPath = const {};
  bool _truncated = false;
  Set<String> _slow = const {};
  Set<String> _excluded = const {};
  final Map<String, Map<String, Object?>> _slowCache = {};
  DateTime? _slowReadAt;
  bool _slowForced = true;
  final Map<String, _HistoryArray> _historyArrays = {};
  bool _pathsDirty = true;

  WebApiSessionClient._(
    this._transport, {
    required String user,
    required String password,
    required List<String> roots,
    required int batchSize,
    required int maxLeaves,
    required Duration slowPeriod,
    required DateTime Function() now,
    required void Function()? onLoginRejected,
  })  : _onLoginRejected = onLoginRejected,
        _user = user,
        _password = password,
        _roots = List.unmodifiable(roots),
        _batchSize = batchSize,
        _maxLeaves = maxLeaves,
        _slowPeriod = slowPeriod,
        _now = now;

  /// Logs in and discovers the published tree. [roots] names the deployed root
  /// DBs (TIA §3.10.1); empty means every DB whose top level has a `Status`
  /// structure. Discovery runs here so a missing right or an unreachable CPU
  /// fails the connect, not the first operator view.
  static Future<WebApiSessionClient> connect({
    required WebApiTransport transport,
    required String user,
    required String password,
    List<String> roots = const [],
    int batchSize = 20,
    int maxLeaves = 20000,
    Duration slowPeriod = const Duration(seconds: 10),
    DateTime Function()? now,
    void Function()? onLoginRejected,
  }) async {
    if (batchSize < 1 || batchSize > 200) {
      throw ArgumentError.value(batchSize, 'batchSize', 'must be 1..200');
    }
    final client = WebApiSessionClient._(
      transport,
      user: user,
      password: password,
      roots: roots,
      batchSize: batchSize,
      maxLeaves: maxLeaves,
      slowPeriod: slowPeriod,
      now: now ?? DateTime.now,
      onLoginRejected: onLoginRejected,
    );
    try {
      await client._login();
      await client._discover();
      return client;
    } on Object {
      await transport.close();
      rethrow;
    }
  }

  // ---------------------------------------------------------------- session

  Future<void> _login({String? retireToken}) async {
    if (_loginRejected) {
      throw const OpcUaRemoteException('CPU web login was rejected.', code: loginRejectedCode);
    }
    final pending = _loginInFlight;
    if (pending != null) return pending;
    final login = _loginOnce(retireToken);
    _loginInFlight = login;
    try {
      await login;
    } on Object {
      _token = null;
      rethrow;
    } finally {
      _loginInFlight = null;
    }
  }

  Future<void> _loginOnce(String? retireToken) async {
    if (retireToken != null) {
      // Variable-level permissions can also answer code 2. Retire the
      // previous session if it remains active before allocating another.
      await _send([const _Request('Api.Logout', null)], token: retireToken);
    }
    final reply = (await _send([
      _Request('Api.Login', {'user': _user, 'password': _password}),
    ], token: null)).single;
    if (reply.error != null) {
      if (reply.code == 100) {
        _loginRejected = true;
        _onLoginRejected?.call();
        throw const OpcUaRemoteException('CPU web login was rejected.', code: loginRejectedCode);
      }
      throw OpcUaRemoteException(reply.describe('Api.Login'));
    }
    final result = reply.result;
    final token = result is Map ? result['token'] : null;
    if (token is! String || token.isEmpty) {
      throw const OpcUaTransportException('Web API login returned no token.');
    }
    _token = token;
  }

  /// One JSON-RPC call. A remote error is an [OpcUaRemoteException]; transport
  /// failures stay [OpcUaTransportException]. An expired token is renewed once.
  Future<Object?> _call(String method, Object? params, {bool relogin = true}) async {
    final replies = await _batch([_Request(method, params)], relogin: relogin);
    final reply = replies.single;
    if (reply.error != null) throw OpcUaRemoteException(reply.describe(method));
    return reply.result;
  }

  int _nextId = 1;

  Future<List<_Reply>> _batch(List<_Request> requests, {bool relogin = true}) async {
    if (_closed) throw const OpcUaTransportException('Web API client closed.');
    if (requests.isEmpty) return const [];
    if (!relogin) return _send(requests, token: _token);

    if (_loginInFlight != null || _token == null) await _login();
    final sentToken = _token;
    final replies = await _send(requests, token: sentToken);
    // A partial permission denial may include applied writes. Only an
    // explicitly refused batch can be sent again.
    if (!replies.every((reply) => reply.code == 2)) return replies;
    if (_loginInFlight != null) {
      await _login();
    } else if (sentToken == _token || _token == null) {
      final now = _now();
      final lastRenewal = _lastRenewal;
      if (_token != null && lastRenewal != null &&
          now.difference(lastRenewal) < _renewalInterval) {
        return replies;
      }
      _lastRenewal = now;
      await _login(retireToken: sentToken);
    }
    return _send(requests, token: _token);
  }

  Future<List<_Reply>> _send(List<_Request> requests, {required String? token}) async {
    final ids = [for (var i = 0; i < requests.length; i++) _nextId++];
    final payload = [
      for (var i = 0; i < requests.length; i++)
        {
          'jsonrpc': '2.0',
          'id': ids[i],
          'method': requests[i].method,
          if (requests[i].params != null) 'params': requests[i].params,
        },
    ];
    final decoded = await _transport.post(payload, token: token);
    final byId = <int, _Reply>{};
    for (final item in decoded is List ? decoded : [decoded]) {
      if (item is! Map) continue;
      final id = item['id'];
      if (id is int) {
        byId[id] = _Reply(item['result'], item['error']);
      } else if (id == null && item['error'] != null) {
        throw OpcUaRemoteException(_Reply(null, item['error']).describe('batch'));
      }
    }
    return [
      for (final id in ids)
        byId[id] ?? const _Reply(null, {'code': -1, 'message': 'no reply'}),
    ];
  }

  // -------------------------------------------------------------- discovery

  Future<void> _discover() async {
    final previousPaths = _leafByPath.keys.toSet();
    final historyArrays = <String, _HistoryArray>{};
    final roots = _roots.isNotEmpty ? _roots : await _findRoots();
    final leaves = <WebApiLeaf>[];
    var truncated = false;
    // Breadth-first, one browse request per batch of open nodes: shallow
    // contract members are found before implementation detail (OPCUA_TRANSPORT).
    var level = [for (final root in roots) _Node.root(root)];
    while (level.isNotEmpty && !truncated) {
      final next = <_Node>[];
      for (var i = 0; i < level.length && !truncated; i += _batchSize) {
        final chunk = level.sublist(i, i + _batchSize > level.length ? level.length : i + _batchSize);
        final replies = await _batch([
          for (final node in chunk)
            _Request('PlcProgram.Browse', {'var': node.webVar, 'mode': 'children'}),
        ]);
        for (var k = 0; k < chunk.length; k++) {
          final reply = replies[k];
          if (reply.error != null) {
            throw OpcUaRemoteException(reply.describe('PlcProgram.Browse ${chunk[k].webVar}'));
          }
          for (final child in reply.result is List ? reply.result as List : const []) {
            if (child is! Map) continue;
            final name = child['name'];
            if (name is! String || name.isEmpty) continue;
            if (!_Node.validName(name)) {
              throw const OpcUaRemoteException('Invalid Web API browse identifier');
            }
            final datatype = '${child['datatype'] ?? ''}';
            final structured = child['has_children'] == true;
            var dimensions = child['array_dimensions'];
            if (name == 'History' && chunk[k].segments.last.name == 'Profiler' &&
                dimensions is List && dimensions.length == 1 && dimensions.single is Map) {
              final dimension = dimensions.single as Map;
              final start = (dimension['start_index'] as num?)?.toInt();
              final capacity = (dimension['count'] as num?)?.toInt();
              if (start == 1 && capacity != null && capacity > 0) {
                final counter = chunk[k].child('LastCycle').child('CycleNo');
                final extent = _historyExtent(await _call('PlcProgram.Read', {'var': counter.webVar}), capacity);
                historyArrays[counter.snapshotPath] = _HistoryArray(counter, capacity, extent);
                dimensions = [{'start_index': start, 'count': extent}];
              }
            }
            for (final suffix in _indexSuffixes(dimensions)) {
              final node = chunk[k].child(name, suffix);
              if (structured) {
                next.add(node);
              } else if (datatype != 'unsupported') {
                if (leaves.length >= _maxLeaves) {
                  truncated = true;
                  break;
                }
                leaves.add(WebApiLeaf(node.snapshotPath, node.webVar, datatype));
              }
            }
          }
        }
      }
      level = next;
    }
    _historyArrays
      ..clear()
      ..addAll(historyArrays);
    _leaves = List.unmodifiable(leaves);
    _leafByPath = {for (final leaf in leaves) leaf.path: leaf};
    _truncated = truncated;
    _pathsDirty = true;
    if (previousPaths.isNotEmpty) {
      // Newly occupied rows stay excluded until the consuming repository has
      // received the changed paths and applied its view-specific read plan.
      _excluded = {..._excluded, ..._leafByPath.keys.where((path) => !previousPaths.contains(path))};
    }
    _slowCache.clear();
    _slowForced = true;
  }

  /// Every DB whose top level carries a `Status` structure is a module root.
  /// A DB whose top level carries a `Topology` structure is the station's
  /// Core §10.5.1 fieldbus table (TwinCAT publishes it the same way, beside
  /// the roots); it is discovered with them but never counts as a root.
  Future<List<String>> _findRoots() async {
    final top = await _call('PlcProgram.Browse', {'mode': 'children'});
    final dbs = [
      for (final entry in top is List ? top : const [])
        if (entry is Map && entry['datatype'] == 'datablock' && entry['name'] is String)
          entry['name'] as String,
    ];
    final roots = <String>[];
    final topology = <String>[];
    for (var i = 0; i < dbs.length; i += _batchSize) {
      final chunk = dbs.sublist(i, i + _batchSize > dbs.length ? dbs.length : i + _batchSize);
      final replies = await _batch([
        for (final db in chunk)
          _Request('PlcProgram.Browse', {'var': _Node.root(db).webVar, 'mode': 'children'}),
      ]);
      for (var k = 0; k < chunk.length; k++) {
        final children = replies[k].result;
        if (children is! List) continue; // an inaccessible DB is not a root
        bool structure(String name) => children.any(
            (c) => c is Map && c['name'] == name && c['has_children'] == true);
        if (structure('Status')) {
          roots.add(chunk[k]);
        } else if (structure('Topology')) {
          topology.add(chunk[k]);
        }
      }
    }
    if (roots.isEmpty) {
      throw const OpcUaTransportException(
          'Web API discovery found no DB with a Status structure: no deployed '
          'root is accessible to this user, or none is published.');
    }
    return [...roots, ...topology];
  }

  /// `Rows` with dimensions [{start_index: 0, count: 2}] → `Rows[0]`, `Rows[1]`;
  /// a multi-dimensional array uses TIA's `Name[i,j]` form.
  static Iterable<String> _indexSuffixes(Object? dimensions) sync* {
    if (dimensions is! List || dimensions.isEmpty) {
      yield '';
      return;
    }
    final ranges = <List<int>>[];
    for (final d in dimensions) {
      if (d is! Map) return;
      final start = (d['start_index'] as num?)?.toInt() ?? 0;
      final count = (d['count'] as num?)?.toInt() ?? 0;
      ranges.add([for (var i = 0; i < count; i++) start + i]);
    }
    Iterable<List<int>> product(int depth) sync* {
      if (depth == ranges.length) {
        yield const [];
        return;
      }
      for (final head in ranges[depth]) {
        for (final tail in product(depth + 1)) {
          yield [head, ...tail];
        }
      }
    }

    for (final index in product(0)) {
      yield '[${index.join(',')}]';
    }
  }

  // --------------------------------------------------------------- snapshot

  @override
  Future<Map<String, Object?>> snapshot() async {
    if (_historyArrays.isNotEmpty) {
      final arrays = _historyArrays.values.toList();
      final replies = <_Reply>[];
      for (var i = 0; i < arrays.length; i += _batchSize) {
        final chunk = arrays.skip(i).take(_batchSize);
        replies.addAll(await _batch([
          for (final array in chunk) _Request('PlcProgram.Read', {'var': array.counter.webVar}),
        ]));
      }
      var changed = false;
      for (var i = 0; i < arrays.length; i++) {
        if (replies[i].error != null) {
          throw OpcUaRemoteException(replies[i].describe('PlcProgram.Read ${arrays[i].counter.webVar}'));
        }
        changed |= _historyExtent(replies[i].result, arrays[i].capacity) != arrays[i].extent;
      }
      if (changed) await _discover();
    }
    final now = _now();
    final slowDue = _slowForced ||
        _slowReadAt == null ||
        now.difference(_slowReadAt!) >= _slowPeriod;
    final toRead = [
      for (final leaf in _leaves)
        if (!_excluded.contains(leaf.path) &&
            (slowDue || !_slow.contains(leaf.path) || !_slowCache.containsKey(leaf.path))) leaf,
    ];
    final read = await _readLeaves(toRead);
    if (slowDue) {
      _slowReadAt = now;
      _slowForced = false;
      _slowCache.clear();
    }
    _slowCache.addAll({
      for (final entry in read.entries)
        if (_slow.contains(entry.key)) entry.key: entry.value,
    });
    final values = <String, Object?>{};
    final dataValues = <String, Object?>{};
    for (final leaf in _leaves) {
      if (_excluded.contains(leaf.path)) continue;
      final dataValue = read[leaf.path] ?? _slowCache[leaf.path];
      if (dataValue == null) continue;
      dataValues[leaf.path] = dataValue;
      if (dataValue['status'] == 0) values[leaf.path] = dataValue['value'];
    }
    final paths = _pathsDirty ? [for (final leaf in _leaves) leaf.path] : const <String>[];
    _pathsDirty = false;
    return {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': _leaves.length,
      'truncated': _truncated,
      'paths': paths,
      'namespaces': const <String>[],
      'values': values,
      'dataValues': dataValues,
    };
  }

  static int _historyExtent(Object? cycleNo, int capacity) {
    if (cycleNo is! int || cycleNo < 0 || cycleNo > 0xffffffff) {
      throw const OpcUaTransportException('Profiler.LastCycle.CycleNo is not a valid UDInt.');
    }
    return cycleNo < capacity ? cycleNo : capacity;
  }

  @override
  Future<Map<String, Object?>> readValues(List<String> browsePaths) async {
    final leaves = [
      for (final path in browsePaths)
        if (_leafByPath[path] case final leaf?) leaf,
    ];
    final read = await _readLeaves(leaves);
    return {
      for (final entry in read.entries)
        if (entry.value['status'] == 0) entry.key: entry.value['value'],
    };
  }

  @override
  Future<List<String>> discoverPaths() async => [for (final leaf in _leaves) leaf.path];

  /// Reads leaves in small batches. A per-leaf error is that leaf's Bad
  /// quality, never a stale Good value (OPCUA_TRANSPORT "Snapshot").
  Future<Map<String, Map<String, Object?>>> _readLeaves(List<WebApiLeaf> leaves) async {
    final out = <String, Map<String, Object?>>{};
    var allDenied = leaves.isNotEmpty;
    for (var i = 0; i < leaves.length; i += _batchSize) {
      final chunk = leaves.sublist(i, i + _batchSize > leaves.length ? leaves.length : i + _batchSize);
      final replies = await _batch([
        for (final leaf in chunk) _Request('PlcProgram.Read', {'var': leaf.webVar}),
      ]);
      allDenied = allDenied && replies.every((reply) => reply.code == 2);
      for (var k = 0; k < chunk.length; k++) {
        final leaf = chunk[k];
        final reply = replies[k];
        if (reply.error != null) {
          out[leaf.path] = {'status': _badStatus, 'type': leaf.opcUaType,
            'error': reply.describe('PlcProgram.Read')};
          continue;
        }
        try {
          out[leaf.path] = {'status': 0, 'type': leaf.opcUaType,
            'value': leaf._decode(reply.result)};
        } on FormatException catch (error) {
          out[leaf.path] = {'status': _badStatus, 'type': leaf.opcUaType,
            'error': error.message};
        }
      }
    }
    if (allDenied) {
      throw const OpcUaRemoteException('PlcProgram.Read: permission denied for every leaf');
    }
    return out;
  }

  static const int _badStatus = 0x80000000;

  // ------------------------------------------------------------------ writes

  Future<void> _writeTail = Future<void>.value();

  Future<bool> _queueWrite(Future<bool> Function() action) {
    final result = _writeTail.then((_) => action());
    _writeTail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) => _queueWrite(() async {
    final leaf = _leafByPath[path];
    if (leaf == null) return false;
    final replies = await _batch([_writeRequest(leaf, type, value)]);
    return replies.single.error == null;
  });

  /// A commit-last mailbox transaction (Core §3.10(a″)): write argument
  /// batches first, then send the commit marker alone after all were accepted.
  @override
  Future<bool> writeBatch(List<OpcUaWrite> writes) {
    final batch = List<OpcUaWrite>.of(writes);
    return _queueWrite(() => _writeBatch(batch));
  }

  Future<bool> _writeBatch(List<OpcUaWrite> writes) async {
    if (writes.isEmpty) return true;
    final leaves = [for (final w in writes) _leafByPath[w.path]];
    if (leaves.any((leaf) => leaf == null)) return false;
    final arguments = [
      for (var i = 0; i < writes.length - 1; i++)
        _writeRequest(leaves[i]!, writes[i].type, writes[i].value),
    ];
    for (var offset = 0; offset < arguments.length; offset += _batchSize) {
      final replies = await _batch(arguments.skip(offset).take(_batchSize).toList());
      if (replies.any((r) => r.error != null)) return false;
    }
    final commit = writes.last;
    final replies = await _batch([_writeRequest(leaves.last!, commit.type, commit.value)]);
    return replies.single.error == null;
  }

  _Request _writeRequest(WebApiLeaf leaf, OpcUaWriteType type, Object value) {
    final Object json = leaf._isWideInteger ? leaf._wideInteger(value) : switch (type) {
      OpcUaWriteType.boolean => value == true,
      OpcUaWriteType.int32 || OpcUaWriteType.uint32 || OpcUaWriteType.int64 => (value as num).toInt(),
      OpcUaWriteType.doubleValue => (value as num).toDouble(),
      OpcUaWriteType.string => '$value',
    };
    return _Request('PlcProgram.Write', {'var': leaf.webVar, 'value': json});
  }

  // ------------------------------------------------------------------- tiers

  @override
  Future<void> setSlowPaths(Iterable<String> browsePaths) async {
    _slow = browsePaths.toSet();
    _slowCache.removeWhere((path, _) => !_slow.contains(path));
  }

  @override
  Future<void> refreshSlowPaths() async {
    _slowForced = true;
  }

  @override
  Future<void> setExcludedPaths(Iterable<String> browsePaths) async {
    _excluded = browsePaths.toSet();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    try {
      if (_token != null) await _call('Api.Logout', null, relogin: false);
    } on Object {
      // logout is best effort; the token expires on its own
    }
    _closed = true;
    await _transport.close();
  }
}

/// One discovered scalar leaf: its snapshot browse path, its Web API name and
/// its Web API datatype.
final class WebApiLeaf {
  static final _ldtDecimal = RegExp(r'^-?[0-9]+$');
  static final _ldtMinimum = -(BigInt.one << 63);
  static final _ldtMaximum = -_ldtMinimum - BigInt.one;
  static final _nanosPerSecond = BigInt.from(1000000000);
  final String path;
  final String webVar;
  final String datatype;

  const WebApiLeaf(this.path, this.webVar, this.datatype);

  /// OPC UA built-in type name, as the OPC UA bridge reports it in dataValues.
  String get opcUaType => switch (datatype) {
        'bool' => 'Boolean',
        'byte' || 'usint' => 'Byte',
        'sint' => 'SByte',
        'int' => 'Int16',
        'word' || 'uint' => 'UInt16',
        'dint' => 'Int32',
        'dword' || 'udint' => 'UInt32',
        'lint' => 'Int64',
        'lword' || 'ulint' => 'UInt64',
        'real' => 'Float',
        'lreal' => 'Double',
        'time' => 'Int32',
        'ltime' => 'Int64',
        'ldt' => 'DateTime',
        'string' || 'wstring' || 'char' || 'wchar' => 'String',
        _ => datatype,
      };

  bool get _isWideInteger => switch (datatype) {
        'lint' || 'ulint' || 'lword' || 'ltime' => true,
        _ => false,
      };

  String _wideInteger(Object? value) {
    final text = value is int || value is BigInt || value is String ? '$value' : '';
    if (!_ldtDecimal.hasMatch(text)) {
      throw const FormatException('S7 wide integer must be a decimal integer');
    }
    final number = BigInt.parse(text);
    final unsigned = datatype == 'ulint' || datatype == 'lword';
    final minimum = unsigned ? BigInt.zero : _ldtMinimum;
    final maximum = unsigned ? (BigInt.one << 64) - BigInt.one : _ldtMaximum;
    if (number < minimum || number > maximum) {
      throw const FormatException('S7 wide integer exceeds its 64-bit range');
    }
    return number.toString();
  }

  Object? _decode(Object? value) {
    if (_isWideInteger) return _wideInteger(value);
    if (datatype != 'ldt') return value;
    // S7 LDT is signed Unix nanoseconds, sent as a decimal string. Decode
    // using integer arithmetic; the generic mapper's numeric epoch heuristic
    // belongs to OPC UA/TwinCAT and cannot identify this encoding by magnitude.
    if (value is! String || !_ldtDecimal.hasMatch(value)) {
      throw const FormatException('LDT must be a decimal int64 string');
    }
    final nanos = BigInt.parse(value);
    if (nanos < _ldtMinimum || nanos > _ldtMaximum) {
      throw const FormatException('LDT exceeds signed int64 range');
    }
    // Core's zero timestamp is unset, as on the other transports.
    if (nanos == BigInt.zero) return 0;
    final fraction = nanos % _nanosPerSecond;
    final seconds = (nanos - fraction) ~/ _nanosPerSecond;
    final instant = DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000,
        isUtc: true);
    final whole = instant.toIso8601String().split('.').first;
    return '$whole.${fraction.toString().padLeft(9, '0')}Z';
  }
}

final class _Node {
  final List<({String name, String suffix})> segments;

  const _Node(this.segments);

  factory _Node.root(String name) {
    if (!validName(name)) throw ArgumentError('Invalid S7 root identifier');
    return _Node([(name: name, suffix: '')]);
  }

  static bool validName(String name) =>
      name.isNotEmpty && !name.contains(RegExp(r'["/\x00-\x1f\x7f]'));

  _Node child(String name, [String suffix = '']) =>
      _Node([...segments, (name: name, suffix: suffix)]);

  String get snapshotPath => [
        WebApiSessionClient.pathPrefix,
        for (final segment in segments) '${segment.name}${segment.suffix}',
      ].join('/');

  String get webVar => [
        for (final segment in segments) '"${segment.name}"${segment.suffix}',
      ].join('.');
}

final class _HistoryArray {
  final _Node counter;
  final int capacity;
  final int extent;
  const _HistoryArray(this.counter, this.capacity, this.extent);
}

final class _Request {
  final String method;
  final Object? params;

  const _Request(this.method, this.params);
}

final class _Reply {
  final Object? result;
  final Object? error;

  const _Reply(this.result, this.error);

  int? get code {
    final e = error;
    return e is Map && e['code'] is num ? (e['code'] as num).toInt() : null;
  }

  String describe(String method) {
    final e = error;
    final message = e is Map ? e['message'] : null;
    return '$method -> ${code ?? '?'} ${message ?? ''}'.trim();
  }
}

/// The wire: POSTs one JSON-RPC payload and returns the decoded reply. Kept
/// separate so the protocol logic above is tested without a controller.
abstract interface class WebApiTransport {
  Future<Object?> post(Object payload, {String? token});
  Future<void> close();
}

/// HTTPS to `https://<host>:<port>/api/jsonrpc` over ONE persistent TLS
/// connection, trusting EXACTLY one pinned server certificate — never the
/// system roots, never "accept any". Every new connection is checked against
/// the pin.
///
/// Why not `dart:io` HttpClient: the 1214C needs ~2.75 s for every TLS
/// handshake, and HttpClient opened a new connection for every request to it
/// (a new local port each time, measured) although the CPU keeps the
/// connection open for a second request on the same socket (measured, ~60 ms).
/// A request then cost ~2.8 s instead of ~60 ms. This minimal HTTP/1.1 client
/// keeps one connection, serializes requests on it (the CPU serves one request
/// at a time anyway) and keeps it warm with `Api.Ping` before the CPU's 1–2 s
/// idle close.
final class HttpsWebApiTransport implements WebApiTransport {
  final String _host;
  final int _port;
  final List<int>? _pinnedDer;
  final String? _pinnedSha256;
  final Duration _timeout;
  final Duration? _keepAlive;

  /// Bounds on what the CPU may send back. A reply beyond them is not a Web
  /// API reply; reading it would hold memory without limit.
  static const int maxHeaderLineBytes = 8 * 1024;
  static const int maxHeaderLines = 64;
  static const int maxBodyBytes = 16 * 1024 * 1024;

  SecureSocket? _socket;
  StreamIterator<List<int>>? _incoming;
  List<int> _buffer = const [];
  int _offset = 0;
  Future<void> _tail = Future.value();
  Timer? _keepAliveTimer;
  bool _closed = false;
  String? _pinFailure;

  /// [pinnedCertificate] is the CPU's web server certificate as PEM or DER
  /// (captured once at commissioning, e.g. by `tia_webapi.py --trust-first`).
  /// [keepAlive] null disables the idle ping.
  HttpsWebApiTransport({
    required String host,
    int port = 443,
    required List<int> pinnedCertificate,
    Duration timeout = const Duration(seconds: 10),
    Duration? keepAlive = const Duration(milliseconds: 700),
  })  : _host = host,
        _port = port,
        _pinnedDer = certificateDer(pinnedCertificate),
        _pinnedSha256 = null,
        _timeout = timeout,
        _keepAlive = keepAlive;

  /// Pins the CPU's web server certificate by its SHA-256 fingerprint instead
  /// of the certificate file: the 64 hexadecimal digits TIA Portal and
  /// `tia_webapi.py --trust-first` show, separators and case ignored. Same
  /// trust rule: no system roots, exactly one acceptable certificate.
  HttpsWebApiTransport.fingerprint({
    required String host,
    int port = 443,
    required String sha256Fingerprint,
    Duration timeout = const Duration(seconds: 10),
    Duration? keepAlive = const Duration(milliseconds: 700),
  })  : _host = host,
        _port = port,
        _pinnedDer = null,
        _pinnedSha256 = normalizeSha256Fingerprint(sha256Fingerprint),
        _timeout = timeout,
        _keepAlive = keepAlive;

  @override
  Future<Object?> post(Object payload, {String? token}) {
    final requests = payload is List ? payload : [payload];
    final readOnly = requests.every((request) =>
        request is Map && const {'Api.Ping', 'PlcProgram.Read', 'PlcProgram.Browse'}
            .contains(request['method']));
    return _serialized(() => _postWithRetry(
        utf8.encode(jsonEncode(payload)), token, readOnly: readOnly));
  }

  /// One request at a time on the one connection.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<Object?> _postWithRetry(List<int> body, String? token, {required bool readOnly}) async {
    if (_closed) throw const OpcUaTransportException('Web API transport closed.');
    _keepAliveTimer?.cancel();
    final reused = _socket != null;
    try {
      return await _exchange(body, token);
    } on _ConnectionLost {
      _drop();
      // The CPU can close an idle connection. Reconnect once for observations
      // on a reused socket. A lost write reply leaves the outcome unknown.
      if (!readOnly || !reused) {
        throw const OpcUaTransportException('Web API connection lost.');
      }
      try {
        return await _exchange(body, token);
      } on _ConnectionLost {
        _drop();
        throw const OpcUaTransportException('Web API connection lost.');
      }
    } finally {
      _armKeepAlive();
    }
  }

  void _armKeepAlive() {
    final period = _keepAlive;
    if (period == null || _closed || _socket == null) return;
    _keepAliveTimer = Timer(period, () {
      // Through the same queue: never interleaves with a real request.
      unawaited(_serialized<Object?>(() async {
        if (_closed || _socket == null) return null;
        try {
          return await _postWithRetry(
              utf8.encode('{"jsonrpc":"2.0","method":"Api.Ping","id":0}'), null, readOnly: true);
        } on Object {
          return null; // the next real request reconnects
        }
      }));
    });
  }

  // A header value written into the request: CR, LF or any other control or
  // non-ASCII byte would end the header and let the value inject its own.
  static final _headerUnsafe = RegExp(r'[^\x20-\x7e]');

  Future<Object?> _exchange(List<int> body, String? token) async {
    if (_headerUnsafe.hasMatch(_host) || _host.contains(' ')) {
      throw const OpcUaTransportException('Web API host is not a valid host.');
    }
    if (token != null && _headerUnsafe.hasMatch(token)) {
      throw const OpcUaTransportException(
          'Web API session token is not a valid header value.');
    }
    final socket = _socket ?? await _connect();
    final host = _host.contains(':') ? '[$_host]' : _host;
    final authority = _port == 443 ? host : '$host:$_port';
    final head = StringBuffer()
      ..write('POST /api/jsonrpc HTTP/1.1\r\n')
      ..write('Host: $authority\r\n')
      ..write('Content-Type: application/json\r\n')
      ..write('Content-Length: ${body.length}\r\n');
    if (token != null) head.write('X-Auth-Token: $token\r\n');
    head.write('\r\n');
    try {
      socket.add([...latin1.encode(head.toString()), ...body]);
      await socket.flush().timeout(_timeout);
    } on TimeoutException {
      _drop();
      throw const OpcUaTransportException('Web API request timed out (send).');
    } on IOException {
      throw const _ConnectionLost();
    }
    final List<int> responseBody;
    final int status;
    final bool closeAfter;
    try {
      final statusLine = latin1.decode(await _readLine());
      final parts = statusLine.split(' ');
      status = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      final headers = <String, String>{};
      var headerLines = 0;
      while (true) {
        final line = latin1.decode(await _readLine());
        if (line.isEmpty) break;
        if (++headerLines > maxHeaderLines) {
          throw const FormatException('too many reply headers');
        }
        final colon = line.indexOf(':');
        if (colon > 0) {
          headers[line.substring(0, colon).trim().toLowerCase()] = line.substring(colon + 1).trim();
        }
      }
      closeAfter = headers['connection']?.toLowerCase() == 'close';
      if (headers['transfer-encoding']?.toLowerCase().contains('chunked') == true) {
        final out = <int>[];
        while (true) {
          final sizeLine = latin1.decode(await _readLine());
          final size = int.parse(sizeLine.split(';').first.trim(), radix: 16);
          if (size < 0) throw const FormatException('negative chunk size');
          if (size == 0) {
            var trailers = 0;
            // Trailers, then the blank line.
            while ((await _readLine()).isNotEmpty) {
              if (++trailers > maxHeaderLines) {
                throw const FormatException('too many reply trailers');
              }
            }
            break;
          }
          if (size > maxBodyBytes - out.length) {
            throw const FormatException('reply body exceeds its bound');
          }
          out.addAll(await _readExactly(size));
          // Each chunk ends with an empty line; anything else means the
          // stream is out of step and the connection cannot be reused.
          if ((await _readLine()).isNotEmpty) {
            throw const FormatException('chunk is not terminated');
          }
        }
        responseBody = out;
      } else {
        final length = int.tryParse(headers['content-length'] ?? '');
        if (length == null || length < 0) {
          throw const FormatException('invalid Content-Length');
        }
        if (length > maxBodyBytes) {
          throw const FormatException('reply body exceeds its bound');
        }
        responseBody = await _readExactly(length);
      }
    } on TimeoutException {
      _drop(); // the connection's state is unknown: never reuse it
      throw const OpcUaTransportException('Web API request timed out (reply).');
    } on IOException {
      // A dead keep-alive socket fails here as often as on send: report it as
      // a lost connection so a read-only request is retried once on a fresh
      // socket (H35). _postWithRetry drops the socket.
      throw const _ConnectionLost();
    } on FormatException catch (error) {
      _drop();
      throw OpcUaTransportException('Web API reply is not valid HTTP', error);
    }
    if (closeAfter) _drop();
    if (status != 200) throw OpcUaTransportException('Web API HTTP $status');
    try {
      return jsonDecode(utf8.decode(responseBody));
    } on FormatException catch (error) {
      throw OpcUaTransportException('Web API reply is not JSON', error);
    }
  }

  Future<SecureSocket> _connect() async {
    _pinFailure = null;
    try {
      // No trusted roots: every certificate reaches onBadCertificate, which
      // accepts exactly the pinned one. A CA-signed certificate cannot bypass it.
      var timedOut = false;
      final connect = SecureSocket.connect(
        _host,
        _port,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (certificate) {
          final presented = sha256Hex(certificate.der);
          final pinnedDer = _pinnedDer;
          final ok = pinnedDer != null
              ? _sameBytes(certificate.der, pinnedDer)
              : presented == _pinnedSha256;
          // The presented fingerprint is public; naming it lets a commissioning
          // engineer compare it with TIA Portal before deliberately re-pinning.
          if (!ok) {
            _pinFailure = 'server certificate "${certificate.subject}" '
                '(SHA-256 $presented) is not the pinned one';
          }
          return ok;
        },
        timeout: _timeout,
      );
      final socket = await connect.then((socket) {
        if (timedOut) socket.destroy();
        return socket;
      }).timeout(_timeout, onTimeout: () {
        timedOut = true;
        throw TimeoutException('Web API TLS timed out', _timeout);
      });
      try {
        socket.setOption(SocketOption.tcpNoDelay, true);
      } on Object {
        socket.destroy();
        rethrow;
      }
      _socket = socket;
      _incoming = StreamIterator(socket);
      _buffer = const [];
      _offset = 0;
      return socket;
    } on HandshakeException catch (error) {
      throw OpcUaTransportException(_pinFailure ?? 'TLS handshake failed', error);
    } on TimeoutException catch (error) {
      throw OpcUaTransportException('Web API connect timed out', error);
    } on SocketException catch (error) {
      throw OpcUaTransportException('Web API connect failed', error);
    }
  }

  Future<bool> _fill() async {
    final incoming = _incoming;
    if (incoming == null) return false;
    final more = await incoming.moveNext().timeout(_timeout);
    if (!more) return false;
    _buffer = [..._buffer.sublist(_offset), ...incoming.current];
    _offset = 0;
    return true;
  }

  Future<List<int>> _readLine() async {
    while (true) {
      // The bound applies to the line, not only to what is still unscanned:
      // a long line arriving in one read must not pass because its CR LF
      // came with it.
      final end = math.min(_buffer.length, _offset + maxHeaderLineBytes + 2);
      for (var i = _offset; i + 1 < end; i++) {
        if (_buffer[i] == 13 && _buffer[i + 1] == 10) {
          final line = _buffer.sublist(_offset, i);
          _offset = i + 2;
          return line;
        }
      }
      if (_buffer.length - _offset > maxHeaderLineBytes) {
        throw const FormatException('reply line exceeds its bound');
      }
      if (!await _fill()) throw const _ConnectionLost();
    }
  }

  Future<List<int>> _readExactly(int count) async {
    while (_buffer.length - _offset < count) {
      if (!await _fill()) throw const _ConnectionLost();
    }
    final out = _buffer.sublist(_offset, _offset + count);
    _offset += count;
    return out;
  }

  void _drop() {
    _socket?.destroy();
    _socket = null;
    _incoming = null;
    _buffer = const [];
    _offset = 0;
  }

  @override
  Future<void> close() async {
    _closed = true;
    _keepAliveTimer?.cancel();
    await _tail;
    _drop();
  }

  /// PEM (`-----BEGIN CERTIFICATE-----`) or DER bytes → DER.
  static List<int> certificateDer(List<int> bytes) {
    final text = latin1.decode(bytes, allowInvalid: true);
    const begin = '-----BEGIN CERTIFICATE-----';
    const end = '-----END CERTIFICATE-----';
    final start = text.indexOf(begin);
    if (start < 0) return List.unmodifiable(bytes);
    final stop = text.indexOf(end, start);
    if (stop < 0) throw const FormatException('PEM certificate has no END line.');
    final base64Body = text.substring(start + begin.length, stop).replaceAll(RegExp(r'\s'), '');
    return List.unmodifiable(base64.decode(base64Body));
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// The server closed the connection before a complete reply.
final class _ConnectionLost implements Exception {
  const _ConnectionLost();
}
