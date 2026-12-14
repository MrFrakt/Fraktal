library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'native_worker_channel.dart';
import 'opcua_session_client.dart';

const String kOpcUaBasic256Sha256 =
    'http://opcfoundation.org/UA/SecurityPolicy#Basic256Sha256';

enum OpcUaSecurityProfile {
  production,
  secureAnonymous,
  commissioningAnonymous,
  isolatedAnonymous,
}

class OpcUaSecurityOptions {
  final OpcUaSecurityProfile profile;
  final String securityPolicyUri;
  final String applicationUri;
  final String clientCertificatePath;
  final String clientPrivateKeyPath;
  final String clientPrivateKeyPassword;
  final String trustListPath;
  final String revocationListPath;

  const OpcUaSecurityOptions({
    required this.profile,
    this.securityPolicyUri = kOpcUaBasic256Sha256,
    this.applicationUri = '',
    this.clientCertificatePath = '',
    this.clientPrivateKeyPath = '',
    this.clientPrivateKeyPassword = '',
    this.trustListPath = '',
    this.revocationListPath = '',
  });

  const OpcUaSecurityOptions.commissioningAnonymous()
      : this(profile: OpcUaSecurityProfile.commissioningAnonymous);

  const OpcUaSecurityOptions.isolatedAnonymous()
      : this(profile: OpcUaSecurityProfile.isolatedAnonymous);

  bool get encrypted =>
      profile == OpcUaSecurityProfile.production ||
      profile == OpcUaSecurityProfile.secureAnonymous;

  int get nativeProfile => switch (profile) {
        OpcUaSecurityProfile.production => 1,
        OpcUaSecurityProfile.secureAnonymous => 2,
        OpcUaSecurityProfile.commissioningAnonymous ||
        OpcUaSecurityProfile.isolatedAnonymous =>
          0,
      };

  void validate({required String username}) {
    if (!encrypted) return;
    if (securityPolicyUri.isEmpty ||
        applicationUri.isEmpty ||
        clientCertificatePath.isEmpty ||
        clientPrivateKeyPath.isEmpty ||
        trustListPath.isEmpty) {
      throw ArgumentError(
        'Secure OPC UA requires a security policy, application URI, client '
        'certificate, private key, and trust-list paths.',
      );
    }
    if (profile == OpcUaSecurityProfile.production && username.isEmpty) {
      throw ArgumentError(
        'The production OPC UA profile requires an authenticated user.',
      );
    }
    // The native bridge refuses this too: an anonymous profile never sends
    // a user token, so a configured user would otherwise be ignored silently.
    if (profile == OpcUaSecurityProfile.secureAnonymous &&
        username.isNotEmpty) {
      throw ArgumentError(
        'The secure anonymous OPC UA profile takes no user name.',
      );
    }
  }
}

/// Isolate-owned native OPC UA session. Every potentially blocking call stays
/// off Flutter's UI isolate; request/reply messages contain only Dart values.
class NativeOpcUaClient
    implements OpcUaTieredReadClient, OpcUaBulkReadClient {
  final NativeWorkerChannel _channel;

  NativeOpcUaClient._(this._channel);

  static Future<NativeOpcUaClient> connect(
    Uri endpoint, {
    String username = '',
    String password = '',
    Duration timeout = const Duration(seconds: 5),
    OpcUaSecurityOptions security =
        const OpcUaSecurityOptions.commissioningAnonymous(),
  }) async {
    security.validate(username: username);
    final channel = await NativeWorkerChannel.spawn(
      _opcUaWorkerMain,
      label: 'OPC UA',
      debugName: 'fraktal-opcua',
      readyTimeout: timeout,
      error: StateError.new,
    );
    try {
      // The native connect has its own timeout per service call; a secure
      // handshake makes several, so the bound here is deliberately wider. A
      // connect that still does not return leaves the worker stuck in native
      // code, and the channel then kills it.
      await channel.call('connect',
          arguments: {
            'endpoint': checkNativeText(endpoint.toString(), 'endpoint'),
            'username': checkNativeText(username, 'username'),
            'password': checkNativeText(password, 'password'),
            'timeoutMs': timeout.inMilliseconds,
            'securityProfile': security.nativeProfile,
            'securityPolicyUri':
                checkNativeText(security.securityPolicyUri, 'securityPolicyUri'),
            'applicationUri':
                checkNativeText(security.applicationUri, 'applicationUri'),
            'clientCertificatePath':
                checkNativeText(security.clientCertificatePath, 'clientCertificatePath'),
            'clientPrivateKeyPath':
                checkNativeText(security.clientPrivateKeyPath, 'clientPrivateKeyPath'),
            'clientPrivateKeyPassword': checkNativeText(
                security.clientPrivateKeyPassword, 'clientPrivateKeyPassword'),
            'trustListPath':
                checkNativeText(security.trustListPath, 'trustListPath'),
            'revocationListPath':
                checkNativeText(security.revocationListPath, 'revocationListPath'),
          },
          timeout: timeout * 3 + const Duration(seconds: 5));
      return NativeOpcUaClient._(channel);
    } on Object {
      // The worker already released the native handle of a failed connect;
      // close also covers a channel the bound above aborted.
      await channel.close();
      rethrow;
    }
  }

  @override
  Future<Map<String, Object?>> snapshot() async {
    final value = await _channel.call('snapshot');
    if (value is! Map) throw StateError('Native OPC UA snapshot is not a map.');
    return Map<String, Object?>.from(value);
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) async {
    checkNativeText(path, 'path');
    if (value is String) checkNativeText(value, 'value');
    return (await _channel.call('write', arguments: {
          'path': path,
          'valueType': type.name,
          'value': value,
        })) ==
        true;
  }

  @override
  Future<Map<String, Object?>> readValues(List<String> browsePaths) async {
    final value = await _channel
        .call('readValues', arguments: {'paths': joinNativePaths(browsePaths)});
    if (value is! Map) return const {};
    final raw = value['values'];
    if (raw is! Map) return const {};
    return {for (final entry in raw.entries) '${entry.key}': entry.value};
  }

  @override
  Future<void> setSlowPaths(Iterable<String> browsePaths) async {
    await _channel.call('setSlowPaths',
        arguments: {'paths': joinNativePaths(browsePaths)});
  }

  @override
  Future<void> refreshSlowPaths() async {
    await _channel.call('refreshSlow');
  }

  @override
  Future<void> setExcludedPaths(Iterable<String> browsePaths) async {
    await _channel.call('setExcludedPaths',
        arguments: {'paths': joinNativePaths(browsePaths)});
  }

  @override
  Future<void> close() => _channel.close();
}

void _opcUaWorkerMain(SendPort host) async {
  final inbox = ReceivePort();
  host.send(inbox.sendPort);
  _NativeBindings? bindings;
  Pointer<Void> handle = nullptr;

  await for (final message in inbox) {
    if (message is! Map) continue;
    final id = message['id'];
    final operation = message['operation'];
    if (id is! int || operation is! String) continue;
    try {
      bindings ??= _NativeBindings.open();
      // Closing a worker that holds no client (a failed connect released
      // it) only ends the worker: allocating one just to destroy it is waste.
      if (operation == 'close' && handle == nullptr) {
        host.send({'id': id, 'ok': true, 'value': true});
        inbox.close();
        continue;
      }
      if (handle == nullptr) {
        handle = bindings.create();
        if (handle == nullptr) {
          throw StateError('Could not allocate a native OPC UA client.');
        }
      }
      switch (operation) {
        case 'connect':
          final endpoint = '${message['endpoint']}'.toNativeUtf8();
          final username = '${message['username'] ?? ''}'.toNativeUtf8();
          final password = '${message['password'] ?? ''}'.toNativeUtf8();
          final policy = '${message['securityPolicyUri'] ?? ''}'.toNativeUtf8();
          final applicationUri =
              '${message['applicationUri'] ?? ''}'.toNativeUtf8();
          final certificatePath =
              '${message['clientCertificatePath'] ?? ''}'.toNativeUtf8();
          final privateKeyPath =
              '${message['clientPrivateKeyPath'] ?? ''}'.toNativeUtf8();
          final privateKeyPassword =
              '${message['clientPrivateKeyPassword'] ?? ''}'.toNativeUtf8();
          final trustListPath =
              '${message['trustListPath'] ?? ''}'.toNativeUtf8();
          final revocationListPath =
              '${message['revocationListPath'] ?? ''}'.toNativeUtf8();
          try {
            final connected = bindings.connectSecure(
                  handle,
                  endpoint,
                  username,
                  password,
                  (message['timeoutMs'] as num).toInt(),
                  (message['securityProfile'] as num).toInt(),
                  policy,
                  applicationUri,
                  certificatePath,
                  privateKeyPath,
                  privateKeyPassword,
                  trustListPath,
                  revocationListPath,
                ) ==
                1;
            if (!connected) {
              final reason = bindings.error(handle);
              // A failed connect leaves nothing worth keeping: release the
              // native client now rather than when the isolate is killed.
              bindings.disconnect(handle);
              bindings.destroy(handle);
              handle = nullptr;
              throw StateError(reason);
            }
          } finally {
            malloc.free(endpoint);
            malloc.free(username);
            freeNativeSecret(password);
            malloc.free(policy);
            malloc.free(applicationUri);
            malloc.free(certificatePath);
            malloc.free(privateKeyPath);
            freeNativeSecret(privateKeyPassword);
            malloc.free(trustListPath);
            malloc.free(revocationListPath);
          }
          host.send({'id': id, 'ok': true, 'value': true});
        case 'snapshot':
          final pointer = bindings.snapshot(handle);
          if (pointer == nullptr) throw StateError(bindings.error(handle));
          try {
            final decoded = jsonDecode(pointer.toDartString());
            host.send({'id': id, 'ok': true, 'value': decoded});
          } finally {
            bindings.freeString(pointer);
          }
        case 'write':
          final path = '${message['path']}'.toNativeUtf8();
          try {
            final type =
                OpcUaWriteType.values.byName('${message['valueType']}');
            final value = message['value'];
            final accepted = switch (type) {
              OpcUaWriteType.boolean =>
                bindings.writeBool(handle, path, value == true ? 1 : 0),
              OpcUaWriteType.int32 =>
                bindings.writeInt32(handle, path, (value as num).toInt()),
              OpcUaWriteType.uint32 =>
                bindings.writeUint32(handle, path, (value as num).toInt()),
              OpcUaWriteType.int64 =>
                bindings.writeInt64(handle, path, (value as num).toInt()),
              OpcUaWriteType.doubleValue =>
                bindings.writeDouble(handle, path, (value as num).toDouble()),
              OpcUaWriteType.string =>
                _writeNativeString(bindings, handle, path, '$value'),
            };
            if (accepted != 1) throw StateError(bindings.error(handle));
            host.send({'id': id, 'ok': true, 'value': true});
          } finally {
            malloc.free(path);
          }
        case 'readValues':
          final pathsBlob = '${message['paths'] ?? ''}'.toNativeUtf8();
          try {
            final pointer = bindings.readValues(handle, pathsBlob);
            if (pointer == nullptr) throw StateError(bindings.error(handle));
            try {
              final decoded = jsonDecode(pointer.toDartString());
              host.send({'id': id, 'ok': true, 'value': decoded});
            } finally {
              bindings.freeString(pointer);
            }
          } finally {
            malloc.free(pathsBlob);
          }
        case 'setSlowPaths':
          final blob = '${message['paths'] ?? ''}'.toNativeUtf8();
          try {
            bindings.setSlowPaths(handle, blob);
            host.send({'id': id, 'ok': true, 'value': true});
          } finally {
            malloc.free(blob);
          }
        case 'refreshSlow':
          bindings.refreshSlow(handle);
          host.send({'id': id, 'ok': true, 'value': true});
        case 'setExcludedPaths':
          final blob = '${message['paths'] ?? ''}'.toNativeUtf8();
          try {
            bindings.setExcludedPaths(handle, blob);
            host.send({'id': id, 'ok': true, 'value': true});
          } finally {
            malloc.free(blob);
          }
        case 'close':
          bindings.disconnect(handle);
          bindings.destroy(handle);
          handle = nullptr;
          host.send({'id': id, 'ok': true, 'value': true});
          inbox.close();
        default:
          throw UnsupportedError('Unknown native OPC UA operation: $operation');
      }
    } on Object catch (error, stackTrace) {
      host.send({
        'id': id,
        'ok': false,
        'error': '$error',
        'stack': '$stackTrace',
      });
    }
  }
  if (handle != nullptr && bindings != null) {
    bindings.disconnect(handle);
    bindings.destroy(handle);
  }
}

int _writeNativeString(_NativeBindings bindings, Pointer<Void> handle,
    Pointer<Utf8> path, String value) {
  final nativeValue = value.toNativeUtf8();
  try {
    return bindings.writeString(handle, path, nativeValue);
  } finally {
    malloc.free(nativeValue);
  }
}

typedef _CreateNative = Pointer<Void> Function();
typedef _DestroyNative = Void Function(Pointer<Void>);
typedef _ConnectNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Uint32);
typedef _ConnectSecureNative = Int32 Function(
    Pointer<Void>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Uint32,
    Int32,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>);
typedef _DisconnectNative = Void Function(Pointer<Void>);
typedef _LastErrorNative = Pointer<Utf8> Function(Pointer<Void>);
typedef _SnapshotNative = Pointer<Utf8> Function(Pointer<Void>);
typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _WriteBoolNative = Int32 Function(Pointer<Void>, Pointer<Utf8>, Int32);
typedef _WriteInt32Native = Int32 Function(Pointer<Void>, Pointer<Utf8>, Int32);
typedef _WriteUint32Native = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Uint32);
typedef _WriteInt64Native = Int32 Function(Pointer<Void>, Pointer<Utf8>, Int64);
typedef _WriteDoubleNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Double);
typedef _WriteStringNative = Int32 Function(
    Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>);
typedef _SetSlowPathsNative = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _RefreshSlowNative = Void Function(Pointer<Void>);
typedef _SetExcludedPathsNative = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _ReadValuesNative = Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>);

class _NativeBindings {
  final Pointer<Void> Function() create;
  final void Function(Pointer<Void>) destroy;
  final int Function(
      Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int) connect;
  final int Function(
      Pointer<Void>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      int,
      int,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>) connectSecure;
  final void Function(Pointer<Void>) disconnect;
  final Pointer<Utf8> Function(Pointer<Void>) _lastError;
  final Pointer<Utf8> Function(Pointer<Void>) snapshot;
  final void Function(Pointer<Utf8>) freeString;
  final int Function(Pointer<Void>, Pointer<Utf8>, int) writeBool;
  final int Function(Pointer<Void>, Pointer<Utf8>, int) writeInt32;
  final int Function(Pointer<Void>, Pointer<Utf8>, int) writeUint32;
  final int Function(Pointer<Void>, Pointer<Utf8>, int) writeInt64;
  final int Function(Pointer<Void>, Pointer<Utf8>, double) writeDouble;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>) writeString;
  final int Function(Pointer<Void>, Pointer<Utf8>) setSlowPaths;
  final void Function(Pointer<Void>) refreshSlow;
  final int Function(Pointer<Void>, Pointer<Utf8>) setExcludedPaths;
  final Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>) readValues;

  _NativeBindings(DynamicLibrary library)
      : create = library
            .lookupFunction<_CreateNative, _CreateNative>('frk_opcua_create'),
        destroy = library.lookupFunction<_DestroyNative,
            void Function(Pointer<Void>)>('frk_opcua_destroy'),
        connect = library.lookupFunction<
            _ConnectNative,
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>,
                Pointer<Utf8>, int)>('frk_opcua_connect'),
        connectSecure = library.lookupFunction<
            _ConnectSecureNative,
            int Function(
                Pointer<Void>,
                Pointer<Utf8>,
                Pointer<Utf8>,
                Pointer<Utf8>,
                int,
                int,
                Pointer<Utf8>,
                Pointer<Utf8>,
                Pointer<Utf8>,
                Pointer<Utf8>,
                Pointer<Utf8>,
                Pointer<Utf8>,
                Pointer<Utf8>)>('frk_opcua_connect_secure'),
        disconnect = library.lookupFunction<_DisconnectNative,
            void Function(Pointer<Void>)>('frk_opcua_disconnect'),
        _lastError = library.lookupFunction<_LastErrorNative,
            Pointer<Utf8> Function(Pointer<Void>)>('frk_opcua_last_error'),
        snapshot = library.lookupFunction<_SnapshotNative,
            Pointer<Utf8> Function(Pointer<Void>)>('frk_opcua_snapshot_json'),
        freeString = library.lookupFunction<_FreeStringNative,
            void Function(Pointer<Utf8>)>('frk_opcua_free_string'),
        writeBool = library.lookupFunction<_WriteBoolNative,
            int Function(Pointer<Void>, Pointer<Utf8>, int)>(
          'frk_opcua_write_bool',
        ),
        writeInt32 = library.lookupFunction<_WriteInt32Native,
            int Function(Pointer<Void>, Pointer<Utf8>, int)>(
          'frk_opcua_write_int32',
        ),
        writeUint32 = library.lookupFunction<_WriteUint32Native,
            int Function(Pointer<Void>, Pointer<Utf8>, int)>(
          'frk_opcua_write_uint32',
        ),
        writeInt64 = library.lookupFunction<_WriteInt64Native,
            int Function(Pointer<Void>, Pointer<Utf8>, int)>(
          'frk_opcua_write_int64',
        ),
        writeDouble = library.lookupFunction<_WriteDoubleNative,
            int Function(Pointer<Void>, Pointer<Utf8>, double)>(
          'frk_opcua_write_double',
        ),
        writeString = library.lookupFunction<_WriteStringNative,
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>)>(
          'frk_opcua_write_string',
        ),
        setSlowPaths = library.lookupFunction<_SetSlowPathsNative,
            int Function(Pointer<Void>, Pointer<Utf8>)>(
          'frk_opcua_set_slow_paths',
        ),
        refreshSlow = library.lookupFunction<_RefreshSlowNative,
            void Function(Pointer<Void>)>(
          'frk_opcua_refresh_slow',
        ),
        setExcludedPaths = library.lookupFunction<_SetExcludedPathsNative,
            int Function(Pointer<Void>, Pointer<Utf8>)>(
          'frk_opcua_set_excluded_paths',
        ),
        readValues = library.lookupFunction<_ReadValuesNative,
            Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>)>(
          'frk_opcua_read_values_json',
        );

  static _NativeBindings open() {
    final name = Platform.isWindows
        ? 'fraktal_opcua.dll'
        : Platform.isMacOS
            ? 'libfraktal_opcua.dylib'
            : 'libfraktal_opcua.so';
    final override = Platform.environment['FRAKTAL_OPCUA_LIBRARY'];
    if (override != null && override.isNotEmpty) {
      return _NativeBindings(DynamicLibrary.open(override));
    }
    final executableDirectory = File(Platform.resolvedExecutable).parent.path;
    final separator = Platform.pathSeparator;
    final candidates = <String>[
      '$executableDirectory$separator$name',
      '${Directory.current.path}$separator$name',
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        return _NativeBindings(DynamicLibrary.open(candidate));
      }
    }
    return _NativeBindings(DynamicLibrary.open(name));
  }

  String error(Pointer<Void> handle) {
    final pointer = _lastError(handle);
    return pointer == nullptr
        ? 'Unknown native OPC UA error.'
        : pointer.toDartString();
  }
}
