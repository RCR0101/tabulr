import 'package:cloud_firestore/cloud_firestore.dart';
import '../../constants/app_constants.dart';
import '../../models/branch_group.dart';
import '../../utils/branch_constants.dart' as constants;
import 'branch_structure_service.dart';
import 'server_reads.dart';

export '../../models/branch_group.dart';

/// Stores branch groups in `reference/branches/data/_groups`. Saving also
/// copies each group's CDCs to its member branches, which the Course Guide
/// reads.
class BranchGroupService {
  static final BranchGroupService _instance = BranchGroupService._();
  factory BranchGroupService() => _instance;
  BranchGroupService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final BranchStructureService _branchService = BranchStructureService();

  /// Doc id of the group definitions. The underscore keeps it out of branch
  /// lists.
  static const String groupsDocId = '_groups';
  static const String sem11 = '1-1';
  static const String sem12 = '1-2';

  CollectionReference<Map<String, dynamic>> get _branchesRef => _firestore
      .collection(FirestoreCollections.reference)
      .doc(FirestoreCollections.branches)
      .collection(FirestoreCollections.data);

  /// Loads the saved groups. If there are none, proposes some by clustering
  /// branches with the same first-year CDCs, unsaved.
  Future<List<BranchGroup>> loadGroups() async {
    final doc = await _branchesRef.doc(groupsDocId).read();
    final raw = doc.data()?['groups'] as List?;
    if (raw != null && raw.isNotEmpty) {
      final groups = raw
          .map((g) => BranchGroup.fromMap(Map<String, dynamic>.from(g as Map)))
          .toList();
      return _reconcileBranches(groups);
    }
    return _reconcileBranches(await _bootstrapFromSignatures());
  }

  Future<List<BranchGroup>> _bootstrapFromSignatures() async {
    final snap = await _branchesRef.read();
    final bySignature = <String, BranchGroup>{};
    var index = 0;
    for (final doc in snap.docs) {
      final code = doc.id;
      if (!constants.branchCodeToName.containsKey(code)) continue;
      final cdcs = doc.data()['cdcs'] as Map<String, dynamic>? ?? {};
      final s11 = List<String>.from(cdcs[sem11] as List? ?? [])..sort();
      final s12 = List<String>.from(cdcs[sem12] as List? ?? [])..sort();
      final signature = '${s11.join(',')}||${s12.join(',')}';

      final existing = bySignature[signature];
      if (existing != null) {
        existing.branches.add(code);
      } else {
        bySignature[signature] = BranchGroup(
          id: 'g${DateTime.now().millisecondsSinceEpoch}_$index',
          name: 'Group ${String.fromCharCode(65 + index)}',
          sem11: s11,
          sem12: s12,
          branches: [code],
        );
        index++;
      }
    }
    return bySignature.values.toList();
  }

  /// Puts every known branch in at most one group and drops unknown codes.
  List<BranchGroup> _reconcileBranches(List<BranchGroup> groups) {
    final seen = <String>{};
    for (final g in groups) {
      g.branches = g.branches
          .where((c) =>
              constants.branchCodeToName.containsKey(c) && seen.add(c))
          .toList();
    }
    return groups;
  }

  /// Branch codes not assigned to any group.
  List<String> ungroupedBranches(List<BranchGroup> groups) {
    final assigned = groups.expand((g) => g.branches).toSet();
    return constants.branchCodeToName.keys
        .where((c) => !assigned.contains(c))
        .toList()
      ..sort();
  }

  /// Saves the groups and copies their first-year CDCs to member branches.
  /// Other semesters are kept.
  Future<void> saveGroups(List<BranchGroup> groups) async {
    final batch = _firestore.batch();

    final now = DateTime.now().toIso8601String();

    batch.set(_branchesRef.doc(groupsDocId), {
      'groups': groups.map((g) => g.toMap()).toList(),
      'updated_at': now,
    });

    for (final group in groups) {
      for (final code in group.branches) {
        batch.set(
          _branchesRef.doc(code),
          {
            'branch_code': code,
            'cdcs': {sem11: group.sem11, sem12: group.sem12},
          },
          SetOptions(merge: true),
        );
      }
    }

    // Bump the freshness marker so other devices' cached branch data is
    // treated as stale on next open (see LocalCacheService.readIfFresh).
    batch.set(
      _branchesRef.doc('_metadata'),
      {'lastUpdated': now},
      SetOptions(merge: true),
    );

    await batch.commit();
    // Course Guide caches branch data; invalidate so students see the change.
    _branchService.clearCache();
  }
}
