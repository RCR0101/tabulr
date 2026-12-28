import 'toast_service.dart';
import 'native_share_stub.dart' if (dart.library.js_interop) 'native_share_web.dart';

Future<void> shareText(String text) async {
  if (!await tryShare(text)) await ToastService.copy(text, 'Copied to clipboard');
}
