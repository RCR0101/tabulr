import 'dart:js_interop';

@JS('tabulrErp.available')
external JSPromise<JSBoolean> _available();

Future<bool> available() async {
  try {
    return (await _available().toDart).toDart;
  } catch (_) {
    return false;
  }
}

@JS('tabulrErp.connect')
external void _connect(JSString plan, JSFunction receive, JSBoolean open);
@JS('tabulrErp.disconnect')
external void disconnect();

void connect(String plan, void Function(String) receive, {required bool open}) {
  void accept(JSString data) => receive(data.toDart);
  _connect(plan.toJS, accept.toJS, open.toJS);
}
