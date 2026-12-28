import 'dart:js_interop';

@JS('tabulrRegistration.open')
external JSPromise<JSString> _open(JSString json, JSFunction callback, JSBoolean popup);
@JS('tabulrRegistration.render')
external void _render(JSString json);
@JS('tabulrRegistration.close')
external void closeWindow();

Future<String> openWindow(String json, void Function(String, String) action, bool popup) async {
  void receive(JSString id, JSString state) => action(id.toDart, state.toDart);
  return (await _open(json.toJS, receive.toJS, popup.toJS).toDart).toDart;
}

void renderWindow(String json) => _render(json.toJS);
