library;

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

String get logPath => '';

void append(String line) {
  // hmiLog already uses debugPrint in debug builds. In release Web this sink
  // is the only remaining copy, so do not silently discard the diagnostic.
  if (!kDebugMode) debugPrint(line);
}
