/// dart run tool/automatic_line_manifest.dart <output.json>
/// Write directly to the file so Dart build hook logs cannot enter the JSON.
import 'dart:convert';
import 'dart:io';

import 'package:fraktal_hmi/data/automatic_line.dart';

void main(List<String> arguments) {
  if (arguments.length != 1 || !arguments.single.endsWith('.json')) {
    stderr.writeln('Expected one output path ending in .json');
    exitCode = 64;
    return;
  }
  final json =
      const JsonEncoder.withIndent('  ').convert(AutomaticLine.manifest());
  File(arguments.single).writeAsStringSync('$json\n');
}
