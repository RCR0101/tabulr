import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants/app_constants.dart';
import '../../models/campus.dart';

export '../../models/campus.dart';

class CampusService {
  
  static Campus _currentCampus = Campus.hyderabad;
  static final StreamController<Campus> _campusChangeController = StreamController<Campus>.broadcast();
  
  static Campus get currentCampus {
    return _currentCampus;
  }
  
  static Stream<Campus> get campusChangeStream => _campusChangeController.stream;
  
  /// The current campus's code (`hyderabad`, `pilani`, `goa`), also used as its
  /// Firestore path segment.
  static String get campusId => _currentCampus.code;

  static String get currentCampusDisplayName => _currentCampus.displayName;

  static CollectionReference<Map<String, dynamic>> coursesMasterRef(FirebaseFirestore firestore) {
    return firestore.collection(FirestoreCollections.campuses).doc(campusId).collection(FirestoreCollections.coursesMaster);
  }

  static CollectionReference<Map<String, dynamic>> timetableRef(FirebaseFirestore firestore, [String? campus]) {
    return firestore.collection(FirestoreCollections.campuses).doc(campus ?? campusId).collection(FirestoreCollections.timetable);
  }

  /// The whole timetable collection as one document. See
  /// CourseDataService._readBundle.
  static DocumentReference<Map<String, dynamic>> timetableBundleRef(FirebaseFirestore firestore, String campus) {
    return firestore.collection(FirestoreCollections.campuses).doc(campus).collection(FirestoreCollections.catalog).doc(FirestoreCollections.timetable);
  }

  /// One curriculum's own timetable, in the bundle's format. It exists only
  /// while the campus metadata lists [batch] under `curricula`; everyone else
  /// reads the shared timetable.
  static DocumentReference<Map<String, dynamic>> curriculumTimetableRef(FirebaseFirestore firestore, String campus, int batch) {
    return firestore.collection(FirestoreCollections.campuses).doc(campus).collection(FirestoreCollections.catalog).doc('${FirestoreCollections.timetable}_$batch');
  }

  /// The `updatedAt` of [batch]'s own timetable, or null when it uses the
  /// shared one. One made for an earlier semester no longer counts.
  static String? curriculumStamp(Map<String, dynamic>? metadata, int? batch, String currentTerm) {
    final entry = batch == null ? null : (metadata?['curricula'] as Map?)?['$batch'];
    if (entry is! Map) return null;
    final term = entry['term'] as String? ?? '';
    if (term.isNotEmpty && currentTerm.isNotEmpty && term != currentTerm) return null;
    return entry['updatedAt'] as String?;
  }

  static CollectionReference<Map<String, dynamic>> examSeatingRef(FirebaseFirestore firestore, [String? campus]) {
    return firestore.collection(FirestoreCollections.campuses).doc(campus ?? campusId).collection(FirestoreCollections.examSeating);
  }

  static DocumentReference<Map<String, dynamic>> metadataDocRef(FirebaseFirestore firestore, [String? campus]) {
    return firestore.collection(FirestoreCollections.campuses).doc(campus ?? campusId).collection(FirestoreCollections.metadata).doc(FirestoreCollections.current);
  }
  
  static Future<void> initializeCampus() async {
    final prefs = await SharedPreferences.getInstance();
    final campusIndex = prefs.getInt(StorageKeys.selectedCampus) ?? Campus.hyderabad.index;
    if (campusIndex >= 0 && campusIndex < Campus.values.length) {
      _currentCampus = Campus.values[campusIndex];
    } else {
      _currentCampus = Campus.hyderabad;
    }
    
    _campusChangeController.add(_currentCampus); // Notify initial state
  }
  
  static Future<void> setCampus(Campus campus) async {
    _currentCampus = campus;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(StorageKeys.selectedCampus, campus.index);
    _campusChangeController.add(campus); // Notify listeners
  }
  
  static List<Campus> get allCampuses => Campus.values;
  
  static String getCampusDisplayName(Campus campus) => campus.displayName;
  static String getCampusCode(Campus campus) => campus.code;
}