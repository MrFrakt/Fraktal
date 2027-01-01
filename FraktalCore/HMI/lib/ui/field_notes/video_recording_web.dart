/// Browsers: `camera_web` asks `MediaRecorder.isTypeSupported` for WebM first
/// and has no setting for the format. Asked for plain MP4, a browser may still
/// put VP9 inside. So while a recording starts, this stands in for the
/// browser's `MediaRecorder`: it offers MP4 only and records H.264.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

const _name = 'MediaRecorder';

/// H.264 profiles in the order of preference, baseline first because every
/// panel plays it. Not every browser records every profile, and some take
/// only the codec's bare name.
const _h264 = [
  'video/mp4;codecs="avc1.42E01F"',
  'video/mp4;codecs="avc1.4D401F"',
  'video/mp4;codecs="avc1.64001F"',
  'video/mp4;codecs="avc1"',
];

JSFunction? get _recorder => globalContext[_name] as JSFunction?;

String? _typeOf(JSFunction? recorder) {
  if (recorder == null) return null;
  for (final type in _h264) {
    if (recorder
        .callMethod<JSBoolean>('isTypeSupported'.toJS, type.toJS)
        .toDart) {
      return type;
    }
  }
  return null;
}

bool get canRecordMp4 => _typeOf(_recorder) != null;

Future<void> startMp4Recording(Future<void> Function() start) async {
  final original = _recorder;
  final type = _typeOf(original);
  if (original == null || type == null) {
    throw UnsupportedError('This browser does not record H.264 MP4');
  }
  final handler = JSObject()
    ..['get'] = ((JSObject target, JSAny key, JSAny? _) {
      if (key.typeofEquals('string') && (key as JSString).toDart == 'isTypeSupported') {
        return ((String type) => type == 'video/mp4').toJS;
      }
      return target.getProperty<JSAny?>(key);
    }).toJS
    ..['construct'] = ((JSFunction target, JSArray<JSAny?> arguments) {
      final given = arguments.toDart;
      // A copy, so that the caller's options stay as they were. The bit rate
      // is one of them.
      final options = (globalContext['Object'] as JSFunction)
          .callMethod<JSObject>('assign'.toJS, JSObject(),
              given.length > 1 ? given[1] : null);
      options['mimeType'] = type.toJS;
      return target.callAsConstructor<JSObject>(given.firstOrNull, options);
    }).toJS;
  globalContext[_name] = (globalContext['Proxy'] as JSFunction)
      .callAsConstructor<JSObject>(original, handler);
  try {
    await start();
  } finally {
    globalContext[_name] = original;
  }
}
