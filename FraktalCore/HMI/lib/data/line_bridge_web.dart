import 'dart:convert';
import 'dart:js_interop';

@JS('fraktalScenario')
external set _handler(JSFunction? callback);
@JS('fraktalFrame')
external JSFunction? get _sink;

void attach(void Function(String) command) {
  _handler = ((JSString name) => command(name.toDart)).toJS;
}

void detach() => _handler = null;
void send(Map<String, Object?> frame) {
  _sink?.callAsFunction(null, jsonEncode(frame).toJS);
}
