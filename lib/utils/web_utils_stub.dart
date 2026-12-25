void openUrl(String url) {
  // No-op on non-web platforms; use url_launcher instead.
}

void addBeforeUnloadListener(bool Function() shouldWarn) {}

void removeBeforeUnloadListener() {}

void setThemeColor(String hex) {}

void setLocalStorageItem(String key, String value) {}

void usePathUrlStrategy() {}

double msSinceNavigationStart() => 0;

String? get userAgent => null;

void reloadIfUpdated() {}

void downloadBlob(List<int> bytes, String filename) {}

String? takeLocalStorageItem(String key) => null;

String installOffer() => '';

void installTabulr() {}
