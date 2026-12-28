library;

/// Where this panel's private key lives between starts (cluster spec §4.5):
/// protected by the platform, never in the settings file, a bundle or an
/// export.
abstract class PanelKeyStore {
  /// The stored key, or null when there is none. Throws when a store exists but
  /// cannot be read now, so a passing fault is never taken for "no key".
  Future<String?> load();

  /// Returns only once the key is stored; throws when it cannot be.
  Future<void> save(String seedHex);
}

/// Web builds and platforms without a store: such a panel cannot join.
class UnavailablePanelKeyStore implements PanelKeyStore {
  const UnavailablePanelKeyStore();

  @override
  Future<String?> load() async => null;

  @override
  Future<void> save(String seedHex) async =>
      throw UnsupportedError('no key store on this platform');
}

/// For tests and embedded hosts.
class MemoryPanelKeyStore implements PanelKeyStore {
  String? value;

  @override
  Future<String?> load() async => value;

  @override
  Future<void> save(String seedHex) async => value = seedHex;
}
