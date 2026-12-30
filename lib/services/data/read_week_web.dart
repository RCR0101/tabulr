import 'dart:js_interop';
import 'dart:typed_data';

@JS('tabulrReadWeek')
external JSPromise<JSString> _read(JSUint8Array data);

Future<String> readWeek(Uint8List bytes) async =>
    (await _read(bytes.toJS).toDart).toDart;

@JS('tabulrReadPdf')
external JSPromise<JSString> _readPdf(JSUint8Array data);

/// The words in a PDF that is only a picture, as JSON: see web/read-week.js.
Future<String> readPdfPicture(Uint8List bytes) async =>
    (await _readPdf(bytes.toJS).toDart).toDart;
