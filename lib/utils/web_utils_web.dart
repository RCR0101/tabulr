import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;
import '../services/ui/secure_logger.dart';

void openUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  final allowed = {'http', 'https', 'mailto', 'tel'};
  if (!allowed.contains(uri.scheme.toLowerCase())) return;
  web.window.open(url, '_blank', 'noopener,noreferrer');
}

@JS('reloadIfUpdated')
external JSPromise<JSAny?> _reloadIfUpdated();

/// Reloads the page when a newer version is live and nothing is unsaved.
void reloadIfUpdated() {
  try {
    _reloadIfUpdated();
  } catch (e) {
    SecureLogger.ignored('WEB', 'Could not check for a newer version')(e);
  }
}

@JS('installOffer')
external String _installOffer();

/// How this browser can add Tabulr to the home screen: 'prompt', 'apple' (by
/// hand), or '' when it can't or already has.
String installOffer() {
  try {
    return _installOffer();
  } catch (_) {
    return '';
  }
}

/// Shows the browser's own install prompt.
@JS('installTabulr')
external void installTabulr();

web.EventListener? _beforeUnloadListener;

void addBeforeUnloadListener(bool Function() shouldWarn) {
  _beforeUnloadListener =
      ((web.BeforeUnloadEvent event) {
        if (!shouldWarn()) return;

        // Browsers provide their own message, but both calls are still needed for
        // broad beforeunload compatibility.
        event.preventDefault();
        event.returnValue = 'You have unsaved changes.';
      }).toJS;
  web.window.addEventListener('beforeunload', _beforeUnloadListener);
}

void removeBeforeUnloadListener() {
  final listener = _beforeUnloadListener;
  if (listener == null) return;
  web.window.removeEventListener('beforeunload', listener);
  _beforeUnloadListener = null;
}

/// The phone's status bar around the installed app.
void setThemeColor(String hex) => web.document
    .querySelector('meta[name=theme-color]')
    ?.setAttribute('content', hex);

void setLocalStorageItem(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (e) {
    SecureLogger.ignored('WEB', 'Browser storage refused')(e);
  }
}

/// Reads and removes an item.
String? takeLocalStorageItem(String key) {
  try {
    final value = web.window.localStorage.getItem(key);
    web.window.localStorage.removeItem(key);
    return value;
  } catch (_) {
    return null;
  }
}

void usePathUrlStrategy() {
  setUrlStrategy(PathUrlStrategy());
}

/// Milliseconds since the browser started navigating to the page.
double msSinceNavigationStart() => web.window.performance.now();

String? get userAgent => web.window.navigator.userAgent;

void downloadBlob(List<int> bytes, String filename) {
  final blob = web.Blob(<web.BlobPart>[Uint8List.fromList(bytes).toJS].toJS);
  final url = web.URL.createObjectURL(blob);
  final anchor =
      web.HTMLAnchorElement()
        ..href = url
        ..download = filename
        ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
