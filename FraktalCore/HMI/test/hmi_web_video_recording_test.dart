// The stand-in for the browser's MediaRecorder, run in a real browser:
//   flutter test --platform chrome test/hmi_web_video_recording_test.dart
//   flutter test --platform chrome --wasm test/hmi_web_video_recording_test.dart
// Where that never loads (Windows, P0A_DEPENDENCY_REVIEW), build it as a page
// and read the results in the browser's console:
//   flutter build web --profile -t test/hmi_web_video_recording_test.dart
// The VM suite skips it.
@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/ui/field_notes/video_recording.dart';

@JS('eval')
external JSAny? _eval(String source);

/// A MediaRecorder that knows only the codecs containing [codec] and notes
/// what it is created with.
void _install(String codec) => _eval('''
  globalThis.made = [];
  globalThis.MediaRecorder = class {
    constructor(...args) { globalThis.made.push(args); }
    static isTypeSupported(type) {
      return type === 'video/webm' || type.includes('$codec');
    }
  };
''');

JSAny? _run(String source) => _eval(source);

void main() {
  late JSAny? real;
  setUp(() => real = globalContext['MediaRecorder']);
  tearDown(() => globalContext['MediaRecorder'] = real);

  test('offers MP4 only, and keeps the bit rate', () async {
    _install('avc1.42E01F');
    expect(canRecordMp4, isTrue);
    await startMp4Recording(() async {
      expect((_run("MediaRecorder.isTypeSupported('video/webm')")! as JSBoolean).toDart, isFalse);
      expect((_run("MediaRecorder.isTypeSupported('video/mp4')")! as JSBoolean).toDart, isTrue);
      _run("globalThis.asked = {mimeType: 'video/mp4', videoBitsPerSecond: 2500000};"
          "new MediaRecorder('stream', globalThis.asked)");
    });
    expect((_run('made[0][1].mimeType')! as JSString).toDart, contains('avc1.42E01F'));
    expect((_run('made[0][1].videoBitsPerSecond')! as JSNumber).toDartInt, 2500000);
    expect((_run('asked.mimeType')! as JSString).toDart, 'video/mp4',
        reason: "the caller's own options stay as they were");
  });

  test('a recorder created without options records MP4 too', () async {
    _install('avc1.42E01F');
    await startMp4Recording(() async {
      _run("new MediaRecorder('stream')");
    });
    expect((_run('made[0][1].mimeType')! as JSString).toDart, startsWith('video/mp4;codecs='));
  });

  test('a browser with another H.264 profile records with that one', () async {
    for (final codec in ['avc1.4D', 'avc1.64', '"avc1"']) {
      _install(codec);
      expect(canRecordMp4, isTrue, reason: codec);
      await startMp4Recording(() async {
        _run("new MediaRecorder('stream', {})");
      });
      expect((_run('made[0][1].mimeType')! as JSString).toDart, contains(codec));
    }
  });

  test('a browser without H.264, or without a recorder, is refused', () async {
    _install('vp09');
    expect(canRecordMp4, isFalse);
    await expectLater(startMp4Recording(() async {}), throwsUnsupportedError);
    globalContext['MediaRecorder'] = null;
    expect(canRecordMp4, isFalse);
    await expectLater(startMp4Recording(() async {}), throwsUnsupportedError);
  });

  test('the browser gets its own recorder back, also after a failure', () async {
    _install('avc1.42E01F');
    final own = globalContext['MediaRecorder'];
    await expectLater(startMp4Recording(() async => throw StateError('no')), throwsStateError);
    expect(globalContext['MediaRecorder'].strictEquals(own).toDart, isTrue);
  });
}
