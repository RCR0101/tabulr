import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../models/cdc_slot.dart';
import '../../models/elective_pool.dart';
import '../../utils/branch_constants.dart' as constants;
import '../../constants/app_constants.dart';
import '../ui/secure_logger.dart';
import 'local_cache_service.dart';
import 'student_batch.dart';

class BranchStructure {
  final String branchCode;

  /// Raw per-semester entries. An entry may be a single course code or an
  /// encoded [CdcSlot] choice, so read it through [slotsForSemester] or
  /// [cdcsForSemester] rather than treating elements as course codes.
  final Map<String, List<String>> cdcs;
  final List<String> dels;
  final List<String> huels;

  /// Semesters that differ from [cdcs] for a batch, keyed by [batchKey]. BITS
  /// changed first year in 2025 and the whole curriculum in 2026. An empty
  /// semester is one that batch's chart hasn't been published for.
  final Map<String, Map<String, List<String>>> byBatch;

  BranchStructure({
    required this.branchCode,
    required this.cdcs,
    required this.dels,
    required this.huels,
    this.byBatch = const {},
  });

  factory BranchStructure.fromMap(Map<String, dynamic> data) {
    Map<String, List<String>> semesters(dynamic raw) => {
      for (final e in (raw as Map? ?? const {}).entries)
        e.key as String: List<String>.from(e.value as List? ?? []),
    };

    return BranchStructure(
      branchCode: data['branch_code'] as String? ?? '',
      cdcs: semesters(data['cdcs']),
      dels: List<String>.from(data['dels'] as List? ?? []),
      huels: List<String>.from(data['huels'] as List? ?? []),
      byBatch: {
        for (final e in (data['by_batch'] as Map? ?? const {}).entries)
          e.key as String: semesters(e.value),
      },
    );
  }

  /// '2024' covers every batch up to 2024, and '2026' every one from 2026.
  static String batchKey(int batch) => '${batch.clamp(2024, 2026)}';

  /// This branch as the [batch] that joined that year takes it. Unchanged when
  /// the year isn't known.
  BranchStructure forBatch(int? batch) {
    final own = batch == null ? null : byBatch[batchKey(batch)];
    if (own == null) return this;
    return BranchStructure(
      branchCode: branchCode,
      cdcs: {...cdcs, ...own},
      dels: dels,
      huels: huels,
      byBatch: byBatch,
    );
  }

  /// Every batch's core courses, choices flattened. For the branch as stored:
  /// [forBatch] drops the semesters a batch replaces.
  List<String> get everyCdc => CdcSlot.expandAll([
    ...cdcs.values.expand((v) => v),
    for (final semesters in byBatch.values) ...semesters.values.expand((v) => v),
  ]);

  /// Every course code required at [semester], with any choice flattened to all
  /// of its alternatives — the right answer for "is this a core course?", which
  /// is what every caller of this asks.
  List<String> cdcsForSemester(String semester) =>
      CdcSlot.expandAll(cdcs[semester] ?? const []);

  /// The requirements at [semester], choices intact. For anything that has to
  /// show or resolve a choice rather than just recognise its courses.
  List<CdcSlot> slotsForSemester(String semester) =>
      CdcSlot.parseAll(cdcs[semester] ?? const []);
}

class BranchStructureService {
  static final BranchStructureService _instance = BranchStructureService._();
  factory BranchStructureService() => _instance;
  BranchStructureService._();

  /// Test seam: an in-memory Firestore. Resolved on use, so a screen that shows
  /// charts can be built before Firebase is up.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();
  final Map<String, BranchStructure> _cache = {};
  List<String>? _availableBranches;
  bool _loaded = false;

  static const _cacheKey = 'branch_structures';

  CollectionReference<Map<String, dynamic>> get _branchesRef =>
      _firestore.collection(FirestoreCollections.reference).doc(FirestoreCollections.branches).collection(FirestoreCollections.data);

  DocumentReference<Map<String, dynamic>> get _metadataRef =>
      _branchesRef.doc('_metadata');

  Future<void> _ensureLoaded() async {
    if (_loaded) return;

    final sw = Stopwatch()..start();
    var cacheHit = false;
    final cached = await _localCache.readIfFresh(
      _cacheKey,
      metadataRef: _metadataRef,
    );
    if (cached != null) {
      cacheHit = true;
      _populateFromRawDocs(cached);
      sw.stop();
      SecureLogger.performance('fetch_branch_structures', sw.elapsed, {
        'cache_hit': cacheHit,
      });
      return;
    }

    final readAt = DateTime.now();
    final snapshot = await _branchesRef.get();
    final rawDocs = <Map<String, dynamic>>[];
    for (final doc in snapshot.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      data['_docId'] = doc.id;
      rawDocs.add(data);
    }
    await _localCache.write(_cacheKey, rawDocs, readAt: readAt);
    _populateFromRawDocs(rawDocs);
    sw.stop();
    SecureLogger.performance('fetch_branch_structures', sw.elapsed, {
      'cache_hit': cacheHit,
    });
  }

  void _populateFromRawDocs(List<Map<String, dynamic>> rawDocs) {
    _cache.clear();
    final branches = <String>[];
    for (final raw in rawDocs) {
      final docId = raw['_docId'] as String? ?? '';
      if (docId == '_metadata') {
        _availableBranches = List<String>.from(raw['branches'] as List? ?? []);
        continue;
      }
      final structure = BranchStructure.fromMap(raw);
      _cache[docId] = structure;
      if (docId.isNotEmpty) branches.add(docId);
    }
    _availableBranches ??= branches..sort();
    _loaded = true;
  }

  Future<List<String>> getAvailableBranches() async {
    await _ensureLoaded();
    if (_availableBranches != null) return _availableBranches!;
    _availableBranches = constants.branchCodeToName.keys.toList()..sort();
    return _availableBranches!;
  }

  /// [branchCode] as [batch] takes it: the signed-in student's own batch unless
  /// one is given.
  Future<BranchStructure> getBranchData(String branchCode, {int? batch}) async {
    await _ensureLoaded();
    return _cache[branchCode]?.forBatch(batch ?? currentStudentBatch()) ?? BranchStructure(
      branchCode: branchCode,
      cdcs: {},
      dels: [],
      huels: [],
    );
  }

  Future<List<String>> getCDCs(String branchCode, String? semester) async {
    if (semester != null) {
      return (await getBranchData(branchCode)).cdcsForSemester(semester);
    }
    // "Is this one of my branch's cores?", for elective pools: whichever batch.
    await _ensureLoaded();
    return _cache[branchCode]?.everyCdc ?? const [];
  }

  Future<List<String>> getDELs(String branchCode) async {
    final data = await getBranchData(branchCode);
    return data.dels;
  }

  Future<List<String>> getHUELs(String branchCode) async {
    final data = await getBranchData(branchCode);
    return data.huels;
  }

  /// The DEL / HUEL / CDC code sets for a degree, in one pass.
  ///
  /// The same three lookups [OpenElectivesService] makes, kept together so a
  /// caller that wants to ask "which pool is this course in?" for a whole
  /// catalogue resolves them once instead of per course. All CDC semesters are
  /// included: none of your cores is an open elective, whichever term it falls
  /// in.
  ///
  /// Returns [ElectivePools.empty] when no branch is known — a filter that
  /// cannot classify has to pass everything rather than hide the catalogue.
  Future<ElectivePools> electivePoolsFor(List<String?> branchCodes) async {
    final codes = branchCodes.whereType<String>().where((b) => b.isNotEmpty);
    if (codes.isEmpty) return ElectivePools.empty;

    final cdcs = <String>{};
    final dels = <String>{};
    final huels = <String>{};
    for (final branch in codes) {
      cdcs.addAll(await getCDCs(branch, null));
      dels.addAll(await getDELs(branch));
      huels.addAll(await getHUELs(branch));
    }
    return ElectivePools(cdcs: cdcs, dels: dels, huels: huels);
  }

  Future<Map<String, List<String>>> getMergedCDCs(
    String mscBranch,
    String beBranch, {
    int? batch,
  }) async {
    final overrideKey = '${mscBranch}_$beBranch';
    final overrideData = await getBranchData(overrideKey, batch: batch);
    if (overrideData.cdcs.isNotEmpty) return overrideData.cdcs;

    final mscData = await getBranchData(mscBranch, batch: batch);
    final beData = await getBranchData(beBranch, batch: batch);

    final merged = <String, List<String>>{};

    for (final entry in mscData.cdcs.entries) {
      merged[entry.key] = List<String>.from(entry.value);
    }

    const semesterShift = {
      '2-1': '3-1',
      '2-2': '3-2',
      '3-1': '4-1',
      '3-2': '4-2',
    };

    for (final entry in beData.cdcs.entries) {
      final targetSem = semesterShift[entry.key];
      if (targetSem == null) continue;

      final existing = merged[targetSem] ?? [];
      final combined = <String>{...existing, ...entry.value};
      merged[targetSem] = combined.toList();
    }

    return merged;
  }

  /// Every course that counts as core for this degree at these semesters.
  ///
  /// A choice contributes *all* of its alternatives: the callers are elective
  /// pools and clash filters, which must not offer — or ignore — a course just
  /// because the student might end up taking the other half of the choice. Use
  /// [getCoreCourseSlots] where the choice itself matters.
  Future<Set<String>> getCoreCourseCodes(
    String primarySemester,
    String primaryBranch,
    String? secondarySemester,
    String? secondaryBranch, {
    int? batch,
  }) async {
    final slots = await getCoreCourseSlots(
      primarySemester,
      primaryBranch,
      secondarySemester,
      secondaryBranch,
      batch: batch,
    );
    return {for (final slot in slots) ...slot.options};
  }

  /// [getCoreCourseCodes] with choices intact, in listed order.
  Future<List<CdcSlot>> getCoreCourseSlots(
    String primarySemester,
    String primaryBranch,
    String? secondarySemester,
    String? secondaryBranch, {
    int? batch,
  }) async {
    final raw = <String>[];
    final pair = constants.dualDegreePair(primaryBranch, secondaryBranch);
    if (pair != null) {
      final merged = await getMergedCDCs(pair.msc, pair.be, batch: batch);
      raw.addAll(merged[primarySemester] ?? const []);
      if (secondarySemester != null && secondarySemester != primarySemester) {
        raw.addAll(merged[secondarySemester] ?? const []);
      }
    } else {
      final primaryData = await getBranchData(primaryBranch, batch: batch);
      raw.addAll(primaryData.cdcs[primarySemester] ?? const []);

      if (secondaryBranch != null && secondarySemester != null) {
        final secondaryData = await getBranchData(secondaryBranch, batch: batch);
        raw.addAll(secondaryData.cdcs[secondarySemester] ?? const []);
      }
    }

    // Two branches can require the same course, and the same choice can appear
    // in both halves of a dual degree; either way the student takes it once.
    final seen = <String>{};
    return [
      for (final slot in CdcSlot.parseAll(raw))
        if (seen.add(slot.encode())) slot,
    ];
  }

  /// Every core requirement of a degree, choices intact, grouped by semester in
  /// academic order. Merges a dual degree's two halves the way the editor does.
  /// Foundation for the degree audit (P1) — one place that knows the full core
  /// map, so the auditor stays a pure diff.
  Future<Map<String, List<CdcSlot>>> coreSlotsBySemester(
    String primaryBranch, {
    String? secondaryBranch,
    int? batch,
  }) async {
    final pair = constants.dualDegreePair(primaryBranch, secondaryBranch);
    final Map<String, List<String>> raw;
    if (pair != null) {
      raw = await getMergedCDCs(pair.msc, pair.be, batch: batch);
    } else {
      raw = {...(await getBranchData(primaryBranch, batch: batch)).cdcs};
      if (secondaryBranch != null && secondaryBranch.isNotEmpty) {
        final sec = await getBranchData(secondaryBranch, batch: batch);
        for (final e in sec.cdcs.entries) {
          raw[e.key] = [...(raw[e.key] ?? const []), ...e.value];
        }
      }
    }

    final ordered = <String, List<CdcSlot>>{};
    // A course/choice can be listed under two semesters or both halves of a dual
    // degree; the student takes it once, so dedupe within a semester.
    for (final sem in SemesterConstants.all) {
      final entries = raw[sem];
      if (entries == null) continue;
      final seen = <String>{};
      ordered[sem] = [
        for (final slot in CdcSlot.parseAll(entries))
          if (seen.add(slot.encode())) slot,
      ];
    }
    // Semesters named outside the catalogue keep their order after the known ones.
    for (final e in raw.entries) {
      if (!SemesterConstants.all.contains(e.key)) {
        ordered[e.key] = CdcSlot.parseAll(e.value);
      }
    }
    return ordered;
  }

  void clearCache() {
    _cache.clear();
    _availableBranches = null;
    _loaded = false;
    _localCache.invalidate(_cacheKey);
  }
}
