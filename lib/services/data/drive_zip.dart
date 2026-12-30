import 'dart:typed_data';

import 'package:archive/archive.dart' deferred as arch;
import 'package:http/http.dart' as http;

import '../../models/acad_file.dart';
import '../../utils/download_failure.dart';
import 'acad_drives_service.dart';

typedef DownloadFailure = ({String path, String? url, String reason});

/// Fetches Acad Drives files into one zip, keeping a plain reason for every
/// file that doesn't make it, so the student sees exactly what is missing.
class DriveZip {
  DriveZip(Iterable<({String path, AcadFile file})> files) {
    for (final (:path, :file) in files) {
      final url = file.url;
      final uri = url == null ? null : Uri.tryParse(url);
      if (uri == null || uri.scheme == 'https' && uri.host.isEmpty) {
        failures.add((path: path, url: null, reason: downloadFailureReason()));
      } else if (uri.scheme != 'https') {
        failures.add((path: path, url: null, reason: downloadFailureReason(insecure: true)));
      } else {
        _wanted.add((path: path, uri: uri));
      }
    }
  }

  final List<DownloadFailure> failures = [];
  final List<({String path, Uri uri})> _wanted = [];
  final List<({String path, Uint8List bytes})> _fetched = [];

  final List<({String path, Uri uri})> _retryable = [];

  /// Separate archive so a retry never holds on to downloaded bytes.
  DriveZip retryBatch() => DriveZip(const []).._wanted.addAll(_retryable);

  /// Set to stop before the next file.
  bool cancelled = false;

  /// Files with a link that can be tried.
  int get total => _wanted.length;
  int get fetched => _fetched.length;

  Future<void> fetch(void Function(int done) onProgress) async {
    // First, so a failed load costs nobody a long download.
    await arch.loadLibrary();
    var daySpent = false;
    for (final (i, (:path, :uri)) in _wanted.indexed) {
      if (cancelled) return;
      void failed(String reason) =>
          failures.add((path: path, url: '$uri', reason: reason));
      if (daySpent) {
        // Every further request would be refused, and refusals count too.
        failed(downloadFailureReason(status: 429, daily: true));
        continue;
      }
      try {
        final response = await http
            .get(Uri.parse(AcadDrivesService.withToken('$uri')))
            .timeout(const Duration(minutes: 2));
        if (cancelled) return;
        if (response.statusCode == 200) {
          _fetched.add((path: path, bytes: response.bodyBytes));
        } else {
          daySpent = response.headers['x-limit'] == 'day';
          final status = response.statusCode;
          if (daySpent) {
            _retryable.clear();
          } else if (status == 408 || status == 429 || status >= 500) {
            _retryable.add((path: path, uri: uri));
          }
          failed(downloadFailureReason(status: response.statusCode, daily: daySpent));
        }
      } catch (e) {
        if (cancelled) return;
        _retryable.add((path: path, uri: uri));
        failed(downloadFailureReason(error: e));
      }
      onProgress(i + 1);
    }
  }

  /// Names come from other people's drives; none may point outside the folder
  /// the zip is opened in.
  static String _inside(String path) => path
      .split(RegExp(r'[/\\]'))
      .where((part) => part.isNotEmpty && part != '.' && part != '..')
      .join('/');

  /// Call after [fetch].
  Future<Uint8List?> encode() async {
    final archive = arch.Archive();
    for (final (:path, :bytes) in _fetched) {
      archive.addFile(arch.ArchiveFile(_inside(path), bytes.length, bytes));
    }
    final zip = arch.ZipEncoder().encode(archive);
    return zip == null ? null : Uint8List.fromList(zip);
  }
}
