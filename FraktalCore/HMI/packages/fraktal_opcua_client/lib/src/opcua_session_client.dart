library;

enum OpcUaWriteType { boolean, int32, uint32, int64, doubleValue, string }

final class OpcUaWrite {
  final String path;
  final OpcUaWriteType type;
  final Object value;

  const OpcUaWrite(this.path, this.type, this.value);
}

class OpcUaTransportException implements Exception {
  final String message;
  final Object? cause;

  const OpcUaTransportException(this.message, [this.cause]);

  @override
  String toString() => cause == null
      ? 'OPC UA transport error: $message'
      : 'OPC UA transport error: $message ($cause)';
}

class OpcUaRemoteException implements Exception {
  final String message;

  /// The gateway's machine-readable reason, '' when it names none (an older
  /// gateway, or a remote error that is not a gateway policy answer).
  final String code;

  const OpcUaRemoteException(this.message, {this.code = ''});

  @override
  String toString() => 'OPC UA remote error: $message';
}

/// Transport-neutral snapshot/write session used by the generic repository.
/// Native platforms implement it with open62541; Web implements it over the
/// Fraktal WebSocket gateway because browsers cannot open OPC UA TCP sockets.
abstract class OpcUaSessionClient {
  Future<Map<String, Object?>> snapshot();
  Future<bool> write(String path, OpcUaWriteType type, Object value);

  Future<void> close();
}

abstract class OpcUaBatchSessionClient implements OpcUaSessionClient {
  Future<bool> writeBatch(List<OpcUaWrite> writes);
}

/// Optional connection policy, enforced by a transport before any wire write.
/// Existing secured transports retain their own configured authorization.
abstract interface class OpcUaWritePolicyClient implements OpcUaSessionClient {
  bool get readOnly;
}

/// Targeted values retain the source's quality and monotonic age.
abstract interface class OpcUaDataValueReadClient {
  Future<Map<String, Object?>> readDataValues(List<String> browsePaths);
}

/// One read of the controller's own UTC wall clock, bracketed by host UTC.
final class ControllerClockSample {
  final int controllerUtcUs;
  final int hostBeforeUs;
  final int hostAfterUs;
  const ControllerClockSample(
      this.controllerUtcUs, this.hostBeforeUs, this.hostAfterUs);

  /// Controller minus the host midpoint; positive when the controller is ahead.
  int get offsetUs => controllerUtcUs - (hostBeforeUs + hostAfterUs) ~/ 2;
  int get roundTripUs => hostAfterUs - hostBeforeUs;
}

/// Optional capability (AB §2.7): read-only observation of the controller's
/// wall clock against the host's. Never sets the clock. A transport whose
/// controller has no such clock, or a session that cannot serve it now,
/// answers null.
abstract interface class OpcUaControllerClockClient {
  Future<ControllerClockSample?> readControllerClock();
}

/// PLC-published configuration read service; no mailbox query or page write.
abstract interface class OpcUaReadOnlyConfigurationClient {
  Future<Map<String, Object?>?> readConfigurationPage(
      String root, int modelOrdinal);
}

/// Optional capability: a client that can read a small set of browse paths in
/// one service call, without paying for a full snapshot. Used for mailbox
/// acknowledgement polling, config-manifest page reads, and on-demand facets;
/// a client without it is served by the legacy snapshot-poll path.
abstract class OpcUaBulkReadClient implements OpcUaSessionClient {
  Future<Map<String, Object?>> readValues(List<String> browsePaths);
}

/// Optional capability: returns the stable, complete browse-path set used by
/// tier configuration and bounded targeted reads. A gateway implements this
/// explicitly because the shared native session emits its path list only once
/// per discovery, while each browser connection needs the same contract.
abstract class OpcUaPathDiscoveryClient implements OpcUaSessionClient {
  Future<List<String>> discoverPaths();
}

/// Optional capability: a client that reads config-tier browse paths at a slow
/// rate instead of on every snapshot. Native clients and the bounded Web
/// gateway implement it; other transports keep reading everything through the
/// no-op [OpcUaSessionClientTiering] extension below, so adding a client type
/// never has to know about tiering.
abstract class OpcUaTieredReadClient implements OpcUaSessionClient {
  Future<void> setSlowPaths(Iterable<String> browsePaths);
  Future<void> refreshSlowPaths();

  /// Marks browse paths as on-demand: never read in the snapshot, served only
  /// by [OpcUaBulkReadClient.readValues] when the owning view is visible.
  Future<void> setExcludedPaths(Iterable<String> browsePaths);
}

/// Optional single-operation installation of a disjoint read profile. While
/// supported, a snapshot can see either complete profile, never an interim tier.
abstract interface class OpcUaReadTierBatchClient {
  bool get readTiersAreAtomic;
  Future<void> setReadTiers(
      Iterable<String> slowPaths, Iterable<String> excludedPaths);
}

/// Optional transport policy for published activation-static configuration
/// that has no exact manifest replacement. Other transports retain fast reads.
abstract interface class OpcUaConfigurationReadPolicyClient {
  bool get configurationContainersUseHeartbeat;
}

extension OpcUaSessionClientBatch on OpcUaSessionClient {
  /// Writes one commit-last mailbox transaction. Direct clients use this
  /// conservative sequential fallback; gateway clients implement one protocol
  /// request so different HMI connections cannot interleave mailbox fields.
  Future<bool> writeBatch(List<OpcUaWrite> writes) async {
    final session = this;
    if (session is OpcUaBatchSessionClient) {
      return session.writeBatch(writes);
    }
    for (final writeValue in writes) {
      if (!await session.write(
        writeValue.path,
        writeValue.type,
        writeValue.value,
      )) {
        return false;
      }
    }
    return true;
  }
}

extension OpcUaSessionClientTiering on OpcUaSessionClient {
  /// Marks browse paths as low-frequency "config" reads if this client tiers its
  /// reads ([OpcUaTieredReadClient]); otherwise a no-op — the transport keeps
  /// reading everything.
  Future<void> setSlowPaths(Iterable<String> browsePaths) async {
    final session = this;
    if (session is OpcUaTieredReadClient) {
      await session.setSlowPaths(browsePaths);
    }
  }

  /// Forces the next snapshot to re-read the slow paths, if supported.
  Future<void> refreshSlowPaths() async {
    final session = this;
    if (session is OpcUaTieredReadClient) {
      await session.refreshSlowPaths();
    }
  }

  /// Marks browse paths as on-demand (never read in the snapshot), if supported.
  Future<void> setExcludedPaths(Iterable<String> browsePaths) async {
    final session = this;
    if (session is OpcUaTieredReadClient) {
      await session.setExcludedPaths(browsePaths);
    }
  }
}

/// Maximum targeted-read batch in version 1 of the Web gateway contract.
/// Repository detail scheduling uses the same bound as both gateway clients.
const opcUaTargetReadBatchSize = 512;

/// A gateway's discovered browse paths, refused unless each is a distinct,
/// non-empty string (L-14). Stringifying each entry made a browse path of a
/// `null`, and a repeated path silently kept only its last index.
List<String> decodeGatewayDiscoveryPaths(List<Object?> raw) {
  final seen = <String>{};
  for (final path in raw) {
    if (path is! String || path.isEmpty || !seen.add(path)) {
      throw const FormatException('Gateway discovery paths are invalid.');
    }
  }
  return List.unmodifiable(seen);
}

Map<String, Object?> decodeTargetedDataValues(Object? result) {
  if (result is! Map) {
    throw const FormatException('Gateway targeted-read result is invalid.');
  }
  if (result['protocol'] == 'fraktal.opcua.read-values.v1') {
    if (result['values'] is! Map || result['dataValues'] is! Map) {
      throw const FormatException('Gateway targeted-read envelope is invalid.');
    }
    return Map<String, Object?>.from(result);
  }
  if (result.containsKey('protocol')) {
    throw const FormatException('Unknown targeted-read envelope version.');
  }
  // Older gateways force a native targeted read and return scalars only.
  // Preserve that read-start aging behavior until they support the envelope.
  return {
    'values': Map<String, Object?>.from(result),
    'dataValues': {
      for (final item in result.entries)
        '${item.key}': {
          'ageMs': 0,
          'status': item.value == null ? 0x80320000 : 0,
        },
    },
  };
}

/// Shared optional RPC behavior for native and browser WebSocket clients.
/// An older gateway makes this service unavailable; it never grants a write.
Future<Map<String, Object?>?> readOpcUaGatewayConfigurationPage(
    Future<Object?> Function(String, Map<String, Object?>) call,
    String root,
    int modelOrdinal) async {
  try {
    final result = await call(
        'readConfigurationPage', {'root': root, 'model': modelOrdinal});
    if (result == null) return null;
    if (result is! Map)
      throw const FormatException('Invalid configuration page response.');
    return Map<String, Object?>.from(result);
  } on OpcUaRemoteException catch (error) {
    if (error.message == 'Unsupported gateway method.') return null;
    rethrow;
  }
}
