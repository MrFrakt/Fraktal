/// The one place the native HMI's own data folders are decided.
///
/// [hmiDataDirectory] holds small settings-like files that follow the user
/// (customization, field notes): `%APPDATA%\Fraktal\HMI` on Windows,
/// `~/Library/Application Support/Fraktal/HMI` on macOS,
/// `$XDG_CONFIG_HOME/Fraktal/HMI` elsewhere. [hmiLocalDataDirectory] holds
/// bulk data that stays on the machine (the media store):
/// `%LOCALAPPDATA%\Fraktal\HMI` on Windows, `$XDG_DATA_HOME/Fraktal/HMI` on
/// Linux, the same folder as [hmiDataDirectory] on macOS.
///
/// An environment variable set to the empty string counts as unset, so a
/// stripped service environment never yields a path at the filesystem root.
///
/// Android and iOS take both folders from the platform instead
/// (`path_provider`'s application support directory, plus `Fraktal/HMI`),
/// because their app folders are not in the environment. That lookup is
/// asynchronous, so `main` awaits [resolveHmiDataDirectories] once before any
/// store is created; the desktop paths above never consult the plugin, so no
/// existing desktop data folder moves.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart' as paths;

bool get _mobile => Platform.isAndroid || Platform.isIOS;

String? _mobileBase;

/// Resolves the mobile app folder once. A no-op on desktop.
Future<void> resolveHmiDataDirectories() async {
  if (!_mobile || _mobileBase != null) return;
  _mobileBase = (await paths.getApplicationSupportDirectory()).path;
}

/// Pins the mobile base folder for a test.
@visibleForTesting
set debugHmiMobileBase(String? value) => _mobileBase = value;

String _mobileFolder() {
  final base = _mobileBase;
  if (base == null) {
    throw StateError('resolveHmiDataDirectories() has not completed');
  }
  return base;
}

String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

String _home() => _env('HOME') ?? Directory.current.path;

Directory _folder(String base) {
  final sep = Platform.pathSeparator;
  return Directory('$base${sep}Fraktal${sep}HMI');
}

Directory hmiDataDirectory() {
  if (_mobile) return _folder(_mobileFolder());
  if (Platform.isWindows) {
    return _folder(
        _env('APPDATA') ?? _env('LOCALAPPDATA') ?? Directory.current.path);
  }
  if (Platform.isMacOS) {
    return _folder('${_home()}/Library/Application Support');
  }
  return _folder(_env('XDG_CONFIG_HOME') ?? '${_home()}/.config');
}

Directory hmiLocalDataDirectory() {
  if (_mobile) return hmiDataDirectory();
  if (Platform.isWindows) {
    return _folder(
        _env('LOCALAPPDATA') ?? _env('APPDATA') ?? Directory.current.path);
  }
  if (Platform.isMacOS) return hmiDataDirectory();
  return _folder(_env('XDG_DATA_HOME') ?? '${_home()}/.local/share');
}

File hmiDataFile(String name) =>
    File('${hmiDataDirectory().path}${Platform.pathSeparator}$name');
