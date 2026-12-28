import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<bool> tryShare(String text) async {
  try {
    await web.window.navigator.share(web.ShareData(title: 'Tabulr', text: text)).toDart;
    return true;
  } catch (e) {
    // Closing the share sheet is intentional. Do not overwrite the clipboard.
    return e.toString().contains('AbortError');
  }
}
