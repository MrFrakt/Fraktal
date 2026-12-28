library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:fraktal_opcua_client/user_seal.dart';

import '../content/atomic_file_io.dart';
import '../content/hmi_data_dir_io.dart';
import 'panel_key_store_base.dart';
import 's7web_vault_libsecret.dart';

/// The platform's store. Tests never touch the operator's real one.
PanelKeyStore createPanelKeyStore() {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return const UnavailablePanelKeyStore();
  }
  if (Platform.isWindows) {
    return DpapiPanelKeyStore(hmiDataFile('panel_key.json'));
  }
  if (Platform.isLinux) {
    return LinuxPanelKeyStore(hmiDataFile('panel_key'));
  }
  if (Platform.isAndroid || Platform.isIOS) return PlatformPanelKeyStore();
  return const UnavailablePanelKeyStore();
}

/// Windows: sealed with DPAPI for the current Windows user.
class DpapiPanelKeyStore implements PanelKeyStore {
  final File file;
  DpapiPanelKeyStore(this.file);

  static const _purpose = 'Fraktal.HMI.panelKey.v1';

  @override
  Future<String?> load() async {
    Object? failure;
    // The previous generation survives an update cut off between the two
    // renames of the atomic write.
    for (final generation in [file, atomicBackupFile(file)]) {
      if (!generation.existsSync()) continue;
      try {
        final document = jsonDecode(generation.readAsStringSync());
        final plain = UserSeal.unprotect(
            base64Decode((document as Map)['sealed'] as String), _purpose);
        if (plain != null) return utf8.decode(plain);
        failure = StateError('the panel key does not open for this user');
      } on Object catch (error) {
        failure = error;
      }
    }
    if (failure != null) throw failure;
    return null;
  }

  @override
  Future<void> save(String seedHex) async {
    final blob = UserSeal.protect(utf8.encode(seedHex), _purpose);
    if (blob == null) throw StateError('could not seal the panel key');
    writeFileAtomicallySync(
        file, jsonEncode({'version': 1, 'sealed': base64Encode(blob)}));
  }
}

/// Linux: the desktop keyring, or a file only this user may read on a kiosk
/// panel that has no keyring session.
class LinuxPanelKeyStore implements PanelKeyStore {
  final File file;
  final LibsecretItem keyring;
  LinuxPanelKeyStore(this.file, {LibsecretItem? keyring})
      : keyring = keyring ??
            LibsecretItem(
                schema: 'org.fraktal.hmi.PanelKey',
                kind: 'panel-key',
                label: 'Fraktal HMI panel key');

  @override
  Future<String?> load() async {
    // The file wins: it exists only where the keyring could not be used.
    if (file.existsSync()) return file.readAsStringSync().trim();
    return keyring.available ? keyring.lookup() : null;
  }

  @override
  Future<void> save(String seedHex) async {
    if (keyring.available) {
      try {
        keyring.store(seedHex);
        if (file.existsSync()) file.deleteSync();
        return;
      } on Object {
        // Locked or absent keyring service: use the file.
      }
    }
    file.parent.createSync(recursive: true);
    final fresh = File('${file.path}.new');
    if (fresh.existsSync()) fresh.deleteSync();
    fresh.createSync(exclusive: true);
    // Closed to others before it holds anything.
    final mode = await Process.run('chmod', ['600', fresh.path]);
    if (mode.exitCode != 0) {
      fresh.deleteSync();
      throw FileSystemException('could not protect the panel key', fresh.path);
    }
    fresh
      ..writeAsStringSync(seedHex, flush: true)
      ..renameSync(file.path);
  }
}

/// Android Keystore or iOS Keychain through the app's own channel.
class PlatformPanelKeyStore implements PanelKeyStore {
  static const _channel = MethodChannel('fraktal/secure_store');
  static const _key = 'panel_key';

  @override
  Future<String?> load() =>
      _channel.invokeMethod<String>('read', {'key': _key});

  @override
  Future<void> save(String seedHex) => _channel
      .invokeMethod<void>('write', {'key': _key, 'value': seedHex});
}
