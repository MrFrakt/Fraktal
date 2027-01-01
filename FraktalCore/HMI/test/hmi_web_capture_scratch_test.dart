// A capture in the browser is released once it is read. Needs a browser; see
// P0A_DEPENDENCY_REVIEW.md for running it where `--platform chrome` does not load.
@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/ui/field_notes/capture_scratch.dart';
import 'package:web/web.dart' as web;

Future<bool> _readable(String url) async {
  try {
    await web.window.fetch(url.toJS).toDart;
    return true;
  } on Object {
    return false;
  }
}

void main() {
  test('a capture gives its bytes and then frees the browser memory', () async {
    final url = web.URL.createObjectURL(
        web.Blob([Uint8List.fromList([1, 2, 3]).toJS].toJS));
    expect(await _readable(url), isTrue);
    expect(await takeCaptureBytes(XFile(url)), [1, 2, 3]);
    expect(await _readable(url), isFalse);
  });
}
