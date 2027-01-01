/// Export one deterministic presentation from the same scans as the live app.
import 'dart:convert';
import 'dart:io';
import 'package:fraktal_hmi/data/line_engine.dart';

void main(List<String> args) {
  final line = LineEngine(epoch: DateTime.utc(2027));
  for (var i = 0; i < 480; i++) {
    line.scan();
  }
  final frames = <Object>[];
  for (var i = 0; i < 640; i++) {
    frames.add(line.frame(trace: false));
    line.scan();
  }
  File(args.single).writeAsStringSync(jsonEncode(frames));
}
