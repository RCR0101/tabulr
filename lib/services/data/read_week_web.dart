import 'dart:js_interop';
import 'dart:typed_data';

@JS('tabulrReadWeek')
external JSPromise<JSString> _read(JSUint8Array data);

Future<String> readWeek(Uint8List bytes) async =>
    (await _read(bytes.toJS).toDart).toDart;
