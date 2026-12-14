library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

final Object _cacheZoneKey = Object();

/// Runs one content load/import with a temporary, bundle-scoped image cache.
/// The cache dies with the operation and is bounded by the bundle's asset
/// budget, so repeated references cost one base64 decode, not one per control.
R withModuleImageDecodeCache<R>(R Function() body) => runZoned(body,
    zoneValues: {_cacheZoneKey: <String, Uint8List>{}});

List<int> decodeModuleImage(String encoded) {
  final cache = Zone.current[_cacheZoneKey] as Map<String, Uint8List>?;
  if (cache == null) return base64Decode(encoded);
  return cache.putIfAbsent(encoded, () => base64Decode(encoded));
}
