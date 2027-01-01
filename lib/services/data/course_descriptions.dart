import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../../utils/course_code.dart';
import '../ui/secure_logger.dart';

/// What each course is about, in the Bulletin's own words. The file comes from
/// scripts/extract-bulletin-descriptions.py.
class CourseDescriptions {
  const CourseDescriptions(this._byCode);

  final Map<String, String> _byCode;

  static const empty = CourseDescriptions({});
  static Future<CourseDescriptions>? _loading;

  @visibleForTesting
  static set forTest(Map<String, String>? byCode) =>
      _loading =
          byCode == null
              ? null
              : Future.value(
                CourseDescriptions({
                  for (final e in byCode.entries)
                    normalizeCourseCode(e.key): e.value,
                }),
              );

  /// Fetched the first time a screen needs it. Search and course pages work
  /// without it, so a failure gives [empty] and is tried again next time.
  static Future<CourseDescriptions> load() =>
      _loading ??= () async {
        try {
          final raw = await rootBundle.loadString(
            'assets/course_descriptions.json',
            cache: false,
          );
          return CourseDescriptions({
            for (final MapEntry(:key, :value)
                in (jsonDecode(raw) as Map<String, dynamic>).entries)
              normalizeCourseCode(key): value as String,
          });
        } catch (e) {
          SecureLogger.warning('CATALOG', 'Course descriptions unavailable', {
            'error': e.toString(),
          });
          _loading = null;
          return empty;
        }
      }();

  String? operator [](String code) => _byCode[normalizeCourseCode(code)];

  /// The part of the description that mentions every word of [query], or null.
  /// Words match from their start, so "learn" finds "learning" but "art" does
  /// not find "start".
  String? mention(String code, String query) {
    final text = this[code];
    final words = query.toLowerCase().split(_betweenWords)
      ..removeWhere((w) => w.isEmpty);
    // One or two letters are the start of a code, not a topic.
    if (text == null || words.every((w) => w.length < 3)) return null;
    final lower = text.toLowerCase();
    // The whole phrase if it is there, else each word on its own.
    var at = _wordStart(lower, words.join(' '));
    if (at < 0) {
      for (final word in words) {
        final i = _wordStart(lower, word);
        if (i < 0) return null;
        if (at < 0) at = i;
      }
    }
    // From the start of that topic: they are separated by punctuation.
    final from = at < 60 ? 0 : text.lastIndexOf(RegExp(r'[,;:.]\s'), at) + 1;
    return '${from > 0 ? '…' : ''}${text.substring(from).trim()}';
  }

  static final _betweenWords = RegExp(r'[^a-z0-9+#]+');
  static final _wordPart = RegExp('[a-z0-9]');

  static int _wordStart(String text, String word) {
    for (
      var i = text.indexOf(word);
      i >= 0;
      i = text.indexOf(word, i + 1)
    ) {
      if (i == 0 || !_wordPart.hasMatch(text[i - 1])) return i;
    }
    return -1;
  }
}
