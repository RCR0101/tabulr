import 'package:web/web.dart' as web;

const _key = 'tabulr.offline.week.v1';

String? readCard() => web.window.localStorage.getItem(_key);

void writeCard(String? value) {
  if (value == null) {
    web.window.localStorage.removeItem(_key);
  } else {
    web.window.localStorage.setItem(_key, value);
  }
}
