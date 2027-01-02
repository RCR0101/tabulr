import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../models/cdc_slot.dart';
import '../../models/elective_pool.dart';
import '../../utils/branch_constants.dart' as constants;
import '../../utils/course_code.dart';
import '../../constants/app_constants.dart';
import '../ui/secure_logger.dart';
import 'campus_service.dart';
import 'local_cache_service.dart';
import 'student_batch.dart';
import 'server_reads.dart';

class BranchStructure {
  final String branchCode;

  /// Raw entries, which may be an encoded [CdcSlot] choice. Read them through
  /// [cdcsForSemester].
  final Map<String, List<String>> cdcs;
  final List<String> dels;
  final List<String> huels;

  /// Semesters that differ from [cdcs] for a batch, keyed by [batchKey]. BITS
  /// changed first year in 2025 and the whole curriculum in 2026. An empty
  /// semester is one that batch's chart hasn't been published for.
  final Map<String, Map<String, List<String>>> byBatch;

  /// Semesters a campus runs differently, keyed by campus id: Hyderabad gives
  /// second-year Pharmacy the courses Pilani gives a semester earlier.
  final Map<String, Map<String, List<String>>> byCampus;

  BranchStructure({
    required this.branchCode,
    required this.cdcs,
    required this.dels,
    required this.huels,
    this.byBatch = const {},
    this.byCampus = const {},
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
      byCampus: {
        for (final e in (data['by_campus'] as Map? ?? const {}).entries)
          e.key as String: semesters(e.value),
      },
    );
  }

  /// '2024' covers every batch up to 2024, and '2026' every one from 2026.
  static String batchKey(int batch) => '${batch.clamp(2024, 2026)}';

  /// This branch as the [batch] that joined that year takes it at [campus].
  /// The batch has the last word: a semester not yet published for it is
  /// unpublished everywhere. Unchanged when neither has its own.
  BranchStructure forStudent({int? batch, String? campus}) {
    final here = byCampus[campus];
    final own = batch == null ? null : byBatch[batchKey(batch)];
    if (here == null && own == null) return this;
    return BranchStructure(
      branchCode: branchCode,
      cdcs: {...cdcs, ...?here, ...?own},
      dels: dels,
      huels: huels,
      byBatch: byBatch,
      byCampus: byCampus,
    );
  }

  /// Every batch's and campus's core courses, choices flattened. For the branch
  /// as stored: [forStudent] drops the semesters they replace.
  List<String> get everyCdc => CdcSlot.expandAll([
    ...cdcs.values.expand((v) => v),
    for (final semesters in [...byBatch.values, ...byCampus.values])
      ...semesters.values.expand((v) => v),
  ]);

  /// Every core course at [semester], including all alternatives of a choice.
  List<String> cdcsForSemester(String semester) =>
      CdcSlot.expandAll(cdcs[semester] ?? const []);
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

  /// Moves on every edit, so a load from before one is not kept.
  int _generation = 0;

  static const _cacheKey = 'branch_structures';

  CollectionReference<Map<String, dynamic>> get _branchesRef =>
      _firestore.collection(FirestoreCollections.reference).doc(FirestoreCollections.branches).collection(FirestoreCollections.data);

  DocumentReference<Map<String, dynamic>> get _metadataRef =>
      _branchesRef.doc('_metadata');

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final generation = _generation;

    final sw = Stopwatch()..start();
    void log({required bool cacheHit}) => SecureLogger.performance(
      'fetch_branch_structures',
      sw.elapsed,
      {'cache_hit': cacheHit},
    );
    final cached = await _localCache.readIfFresh(
      _cacheKey,
      metadataRef: _metadataRef,
    );
    if (generation != _generation) return _ensureLoaded();
    if (cached != null) {
      _populateFromRawDocs(cached);
      log(cacheHit: true);
      return;
    }

    final rawDocs = await _localCache.readShared(
      _cacheKey,
      firestore: _firestore,
      bundle: 'branches',
      scan: () async => [
        for (final doc in (await _branchesRef.read()).docs)
          {...doc.data(), '_docId': doc.id},
      ],
    );
    if (generation != _generation) return _ensureLoaded();
    _populateFromRawDocs(rawDocs);
    log(cacheHit: false);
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
    return _cache[branchCode]?.forStudent(
      batch: batch ?? currentStudentBatch(),
      campus: CampusService.campusId,
    ) ?? BranchStructure(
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

  /// Every course a degree makes compulsory for the student's batch, both
  /// halves of a dual, normalized. Empty when no branch is known.
  Future<Set<String>> compulsoryCodes(Iterable<String?> branchCodes) async => {
    for (final branch in branchCodes.nonNulls)
      for (final code in CdcSlot.expandAll(
        (await getBranchData(branch)).cdcs.values.expand((v) => v),
      ))
        normalizeCourseCode(code),
  };

  Future<List<String>> getDELs(String branchCode) async {
    final data = await getBranchData(branchCode);
    return data.dels;
  }

  Future<List<String>> getHUELs(String branchCode) async {
    final data = await getBranchData(branchCode);
    return data.huels;
  }

  /// The DEL, HUEL and CDC codes for a degree, across all semesters.
  /// [ElectivePools.empty] when no branch is known.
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

    // Mathematics III and a few more are in both halves, a year apart once the
    // second is moved. They are taken once, with the first.
    final done = {for (final list in mscData.cdcs.values) ...list};
    for (final entry in beData.cdcs.entries) {
      final targetSem = semesterShift[entry.key];
      if (targetSem == null) continue;

      merged[targetSem] = <String>{
        ...?merged[targetSem],
        for (final slot in entry.value)
          // Or a choice, one side of which the first half already asks for.
          if (!done.contains(slot) && !slot.split('|').any((c) => done.contains(c.trim()))) slot,
      }.toList();
    }

    return merged;
  }

  /// Every core course for this degree at these semesters, in listed order,
  /// with choices intact.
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

  /// Every core requirement of a degree by semester, choices intact, with a
  /// dual degree's halves merged.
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

  /// Dual degrees with a chart of their own, read fresh for the editor.
  Future<List<String>> dualDegreeOverrides() async => [
    for (final d in (await _branchesRef.get()).docs)
      if (d.id.contains('_') && !d.id.startsWith('_')) d.id,
  ]..sort();

  /// One branch as stored now, past every cache: an admin is about to edit it.
  Future<BranchStructure> readForEditing(String branchCode) async =>
      BranchStructure.fromMap((await _branchesRef.doc(branchCode).get()).data() ?? {});

  Future<void> save(BranchStructure branch) async {
    final batch = _firestore.batch();
    batch.set(_branchesRef.doc(branch.branchCode), {
      'branch_code': branch.branchCode,
      'cdcs': branch.cdcs,
      'dels': branch.dels,
      'huels': branch.huels,
      'by_batch': {
        for (final e in branch.byBatch.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      },
      'by_campus': {
        for (final e in branch.byCampus.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      },
      // Whole fields, not a deep merge: a semester handed back to the shared
      // chart has to leave these.
    }, SetOptions(mergeFields: ['branch_code', 'cdcs', 'dels', 'huels', 'by_batch', 'by_campus']));
    // Without this, clients keep serving cached branch data for up to 60
    // days.
    batch.set(_metadataRef, {
      'lastUpdated': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    await batch.commit();
    clearCache();
  }

  Future<void> createOverride(String code) async {
    final batch = _firestore.batch()
      ..set(_branchesRef.doc(code), {'branch_code': code, 'cdcs': {}})
      ..set(_metadataRef, {
        'lastUpdated': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));
    await batch.commit();
    clearCache();
  }

  void clearCache() {
    _generation++;
    _cache.clear();
    _availableBranches = null;
    _loaded = false;
    _localCache.invalidate(_cacheKey);
  }
}
