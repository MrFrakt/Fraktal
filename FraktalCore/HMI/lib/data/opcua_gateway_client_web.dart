library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart';

import 'opcua_session_client.dart';

/// Browser implementation of the Fraktal OPC UA gateway protocol. The gateway
/// owns the native OPC UA session and returns the exact same flat snapshot used
/// by the open62541 adapter.
class WebGatewayOpcUaClient
    implements
        OpcUaBatchSessionClient,
        OpcUaBulkReadClient,
        OpcUaDataValueReadClient,
        OpcUaConfigurationReadPolicyClient,
        OpcUaReadOnlyConfigurationClient,
        OpcUaPathDiscoveryClient,
        OpcUaTieredReadClient,
        OpcUaReadTierBatchClient {
  final WebSocket _socket;
  final Map<int, Completer<Object?>> _pending = {};
  late final StreamSubscription<MessageEvent> _messageSub;
  late final StreamSubscription<CloseEvent> _closeSub;
  late final StreamSubscription<Event> _errorSub;
  int _nextId = 1;
  bool _closed = false;
  bool _disposed = false;
  bool _configurationHeartbeat = false;
  @override
  bool get configurationContainersUseHeartbeat => _configurationHeartbeat;
  int _discoveryRevision = 0;
  List<String> _discoveredPaths = const [];
  Map<String, int> _pathIndex = const {};
  Set<String> _slowPaths = const {};
  Set<String> _excludedPaths = const {};

  WebGatewayOpcUaClient._(this._socket) {
    _messageSub = _socket.onMessage.listen(_onMessage);
    _closeSub = _socket.onClose.listen((event) {
      final reason = event.reason;
      _terminate(
        OpcUaTransportException(
          'Gateway connection closed with code ${event.code}: '
          '${reason.isEmpty ? '(no reason)' : reason}.',
        ),
      );
    });
    _errorSub = _socket.onError.listen((_) {
      _terminate(const OpcUaTransportException('Gateway WebSocket failed.'));
    });
  }

  static Future<WebGatewayOpcUaClient> connect(
    Uri endpoint, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final socket = WebSocket(endpoint.toString());
    final opened = Completer<void>();
    late StreamSubscription<Event> openSub;
    late StreamSubscription<Event> errorSub;
    openSub = socket.onOpen.listen((_) {
      if (!opened.isCompleted) opened.complete();
    });
    errorSub = socket.onError.listen((_) {
      if (!opened.isCompleted) {
        opened.completeError(const OpcUaTransportException(
          'Could not open Fraktal OPC UA WebSocket gateway.',
        ));
      }
    });
    try {
      await opened.future.timeout(timeout);
    } on TimeoutException catch (error) {
      socket.close();
      throw OpcUaTransportException(
        'Gateway connection timed out.',
        error,
      );
    } on Object {
      socket.close();
      rethrow;
    } finally {
      await openSub.cancel();
      await errorSub.cancel();
    }
    return WebGatewayOpcUaClient._(socket);
  }

  Future<Object?> _call(String method, [Map<String, Object?>? parameters]) {
    if (_closed) {
      return Future.error(
        const OpcUaTransportException('Gateway client is closed.'),
      );
    }
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    try {
      _socket.send(jsonEncode({
        'protocol': 'fraktal.opcua.gateway.v1',
        'id': id,
        'method': method,
        'params': parameters ?? const <String, Object?>{},
      }).toJS);
    } on Object catch (error) {
      _pending.remove(id);
      final transport = OpcUaTransportException(
        'Could not send gateway $method request.',
        error,
      );
      _terminate(transport);
      return Future.error(transport);
    }
    return completer.future.timeout(const Duration(seconds: 5), onTimeout: () {
      _pending.remove(id);
      final error = OpcUaTransportException(
        'Gateway $method request timed out.',
      );
      _terminate(error);
      // A page may close only with 1000 or 3000-4999; any other code throws
      // here, which would replace the timeout and leave the socket open.
      _socket.close(4001, 'request timeout');
      throw error;
    });
  }

  void _onMessage(MessageEvent event) {
    try {
      final data = event.data.dartify();
      if (data is! String) {
        throw const FormatException('Gateway message is not text.');
      }
      final decoded = jsonDecode(data);
      if (decoded is! Map) return;
      final id = decoded['id'];
      if (id is! int) return;
      final completer = _pending.remove(id);
      if (completer == null) return;
      if (decoded['ok'] == true) {
        completer.complete(decoded['result']);
      } else {
        completer.completeError(OpcUaRemoteException('${decoded['error']}',
            code: '${decoded['code'] ?? ''}'));
      }
    } on Object catch (error) {
      _terminate(
        OpcUaTransportException('Invalid gateway response.', error),
      );
      _socket.close(4002, 'bad response');
    }
  }

  void _terminate(Object error) {
    if (_closed) return;
    _closed = true;
    _failAll(error);
  }

  void _failAll(Object error) {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) completer.completeError(error);
    }
    _pending.clear();
  }

  @override
  Future<Map<String, Object?>> snapshot() async {
    final result = await _call('snapshot');
    if (result is! Map)
      throw const FormatException('Gateway snapshot missing.');
    final document = Map<String, Object?>.from(result);
    _configurationHeartbeat =
        document['configurationContainersUseHeartbeat'] == true;
    _rememberDiscovery(document);
    return document;
  }

  @override
  Future<List<String>> discoverPaths() async {
    final result = await _call('discoverPaths');
    if (result is! Map || result['paths'] is! List) {
      throw const FormatException('Gateway discovery result is invalid.');
    }
    _installDiscovery(
      result['revision'],
      result['paths'] as List,
    );
    return _discoveredPaths;
  }

  @override
  Future<Map<String, Object?>> readValues(List<String> browsePaths) async {
    return _readTargetValues(browsePaths, withMetadata: false);
  }

  @override
  Future<Map<String, Object?>> readDataValues(List<String> browsePaths) =>
      _readTargetValues(browsePaths, withMetadata: true);

  @override
  Future<Map<String, Object?>?> readConfigurationPage(
          String root, int modelOrdinal) =>
      readOpcUaGatewayConfigurationPage(_call, root, modelOrdinal);

  Future<Map<String, Object?>> _readTargetValues(List<String> browsePaths,
      {required bool withMetadata}) async {
    if (browsePaths.isEmpty)
      return withMetadata
          ? {'values': <String, Object?>{}, 'dataValues': <String, Object?>{}}
          : const {};
    await _ensureDiscovery();
    // One discovery generation for the whole read: a rediscovery between
    // batches must not tag indices of the old list with the new revision,
    // which would read different PLC nodes. The gateway refuses a stale
    // revision instead.
    final revision = _discoveryRevision;
    final pathIndex = _pathIndex;
    final indices = <int>[];
    // Each path once: the gateway refuses a repeated index (L-14).
    for (final path in {...browsePaths}) {
      final index = pathIndex[path];
      if (index == null) {
        throw FormatException(
            'Browse path is outside gateway discovery: $path');
      }
      indices.add(index);
    }
    final values = <String, Object?>{};
    final metadata = <String, Object?>{};
    for (var offset = 0;
        offset < indices.length;
        offset += opcUaTargetReadBatchSize) {
      final end = offset + opcUaTargetReadBatchSize < indices.length
          ? offset + opcUaTargetReadBatchSize
          : indices.length;
      final result = await _call('readValues', {
        'revision': revision,
        'indices': indices.sublist(offset, end),
        if (withMetadata) 'includeDataValues': true,
      });
      if (result is! Map) {
        throw const FormatException('Gateway targeted-read result is invalid.');
      }
      if (withMetadata) {
        final envelope = decodeTargetedDataValues(result);
        values.addAll((envelope['values'] as Map).cast<String, Object?>());
        metadata
            .addAll((envelope['dataValues'] as Map).cast<String, Object?>());
      } else {
        for (final entry in result.entries) {
          values['${entry.key}'] = entry.value;
        }
      }
    }
    return withMetadata ? {'values': values, 'dataValues': metadata} : values;
  }

  @override
  bool get readTiersAreAtomic => true;

  @override
  Future<void> setReadTiers(
      Iterable<String> slowPaths, Iterable<String> excludedPaths) async {
    final slow = Set<String>.unmodifiable(slowPaths);
    final excluded = Set<String>.unmodifiable(excludedPaths);
    if (slow.intersection(excluded).isNotEmpty) {
      throw const FormatException('Read tiers overlap.');
    }
    await _publishReadTiers(slow, excluded);
  }

  @override
  Future<void> setSlowPaths(Iterable<String> browsePaths) =>
      _publishReadTiers(Set.unmodifiable(browsePaths), _excludedPaths);

  @override
  Future<void> setExcludedPaths(Iterable<String> browsePaths) =>
      _publishReadTiers(_slowPaths, Set.unmodifiable(browsePaths));

  @override
  Future<void> refreshSlowPaths() =>
      _publishReadTiers(_slowPaths, _excludedPaths, refreshSlow: true);

  // The cached tiers are what the gateway holds, so they change only once it
  // has accepted them: a refused publish leaves both sides on the old tiers.
  Future<void> _publishReadTiers(Set<String> slow, Set<String> excluded,
      {bool refreshSlow = false}) async {
    await _ensureDiscovery();
    final revision = _discoveryRevision;
    final pathIndex = _pathIndex;
    List<int> indices(Set<String> paths) {
      final result = <int>[];
      for (final path in paths) {
        final index = pathIndex[path];
        if (index == null) {
          throw FormatException(
            'Tier path is outside gateway discovery: $path',
          );
        }
        result.add(index);
      }
      result.sort();
      return result;
    }

    await _call('setReadTiers', {
      'revision': revision,
      'slow': indices(slow),
      'excluded': indices(excluded),
      'refreshSlow': refreshSlow,
    });
    _slowPaths = slow;
    _excludedPaths = excluded;
  }

  Future<void> _ensureDiscovery() async {
    if (_discoveredPaths.isEmpty) await discoverPaths();
  }

  void _rememberDiscovery(Map<String, Object?> document) {
    final paths = document['paths'];
    if (paths is List && paths.isNotEmpty) {
      _installDiscovery(document['discoveryRevision'], paths);
    }
  }

  void _installDiscovery(Object? revision, List rawPaths) {
    if (revision is! int || revision <= 0) {
      throw const FormatException('Gateway discovery revision is invalid.');
    }
    final paths = decodeGatewayDiscoveryPaths(rawPaths);
    _discoveryRevision = revision;
    _discoveredPaths = List.unmodifiable(paths);
    _pathIndex = Map.unmodifiable({
      for (var index = 0; index < paths.length; index++) paths[index]: index,
    });
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) async =>
      (await _call('write', {
        'path': path,
        'valueType': type.name,
        'value': value,
      })) ==
      true;

  @override
  Future<bool> writeBatch(List<OpcUaWrite> writes) async =>
      (await _call('writeBatch', {
        'writes': [
          for (final writeValue in writes)
            {
              'path': writeValue.path,
              'valueType': writeValue.type.name,
              'value': writeValue.value,
            },
        ],
      })) ==
      true;

  @override
  Future<void> close() async {
    if (_disposed) return;
    _disposed = true;
    _closed = true;
    try {
      await _messageSub.cancel();
    } finally {
      try {
        await _closeSub.cancel();
      } finally {
        try {
          await _errorSub.cancel();
        } finally {
          try {
            _socket.close();
          } finally {
            _failAll(StateError('Gateway client closed.'));
          }
        }
      }
    }
  }
}
