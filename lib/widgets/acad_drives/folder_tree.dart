import '../../models/acad_file.dart';


class FolderTree {
  final Map<String, FolderTree> subfolders = {};
  final List<AcadFile> files = [];

  void addFile(List<String> folderPath, AcadFile file) {
    if (folderPath.isEmpty) {
      files.add(file);
    } else {
      subfolders
          .putIfAbsent(folderPath.first, FolderTree.new)
          .addFile(folderPath.sublist(1), file);
    }
  }

  // Read on every build of a visible row; the tree is immutable once built.
  late final int totalFileCount = files.length +
      subfolders.values.fold(0, (n, f) => n + f.totalFileCount);
  late final List<String> sortedFolderNames =
      subfolders.keys.toList()..sort(naturalSort);

  List<({String path, AcadFile file})> collectAllFiles([
    String prefix = '',
  ]) {
    final result = <({String path, AcadFile file})>[];
    // A zip keeps one file per path, and drives share names like "Midsem.pdf".
    final used = <String>{};
    for (final file in files) {
      final full = file.name;
      final dot = full.lastIndexOf('.');
      final at = dot > 0 ? dot : full.length;
      var name = full;
      for (var n = 2; !used.add(name.toLowerCase()); n++) {
        name = '${full.substring(0, at)} ($n)${full.substring(at)}';
      }
      result.add((path: prefix.isEmpty ? name : '$prefix/$name', file: file));
    }
    for (final entry in subfolders.entries) {
      final subPrefix = prefix.isEmpty ? entry.key : '$prefix/${entry.key}';
      result.addAll(entry.value.collectAllFiles(subPrefix));
    }
    return result;
  }
}

int naturalSort(String a, String b) {
  final regex = RegExp(r'(\d+|\D+)');
  final aParts =
      regex.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final bParts =
      regex.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();

  final minLength =
      aParts.length < bParts.length ? aParts.length : bParts.length;

  for (int i = 0; i < minLength; i++) {
    final aPart = aParts[i];
    final bPart = bParts[i];

    final aNum = int.tryParse(aPart);
    final bNum = int.tryParse(bPart);

    if (aNum != null && bNum != null) {
      final comparison = aNum.compareTo(bNum);
      if (comparison != 0) return comparison;
    } else {
      final comparison = aPart.compareTo(bPart);
      if (comparison != 0) return comparison;
    }
  }

  return aParts.length.compareTo(bParts.length);
}
