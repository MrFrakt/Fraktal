library;

import 'dart:io';

import '../content/hmi_data_dir_io.dart';

/// Rotated past this so a panel that runs for months keeps a bounded file.
const int _maxBytes = 1024 * 1024;

final String logPath = () {
  // `flutter test` must not write into the operator's real log.
  if (Platform.environment.containsKey('FLUTTER_TEST')) return '';
  return hmiDataFile('hmi.log').path;
}();

bool _ready = false;

void append(String line) {
  if (logPath.isEmpty) return;
  final file = File(logPath);
  if (!_ready) {
    file.parent.createSync(recursive: true);
    _ready = true;
  }
  try {
    if (file.existsSync() && file.lengthSync() > _maxBytes) {
      final previous = File('$logPath.1');
      if (previous.existsSync()) previous.deleteSync();
      file.renameSync(previous.path);
    }
  } on Object {
    // A locked previous generation must not silence every later diagnostic.
    // Leave the generations alone and still try to append below.
  }
  // Synchronous and flushed: the point is that the line is on disk before the
  // next statement runs, so a hang after it cannot lose it.
  file.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
}
