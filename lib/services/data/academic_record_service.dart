import '../../models/academic_record.dart';
import '../ui/secure_logger.dart';
import 'cgpa_service.dart';

/// Shared read-only view over the CGPA record for screens that only care about
/// what has been completed — minors, prerequisites, course browsers.
class AcademicRecordService {
  static final AcademicRecordService _instance = AcademicRecordService._();
  factory AcademicRecordService() => _instance;
  AcademicRecordService._();

  /// A failure just means no record, unless [orThrow]. Not cached here, because
  /// [CGPAService.loadAllCGPAData] already is.
  Future<AcademicRecord> load({bool orThrow = false}) async {
    try {
      final data = await CGPAService().loadAllCGPAData();
      if (data.semesters.isEmpty) return AcademicRecord.empty;

      return AcademicRecord.fromData(data);
    } catch (e) {
      SecureLogger.warning('ACADEMIC_RECORD', 'Could not load CGPA record', {
        'error': e.toString(),
      });
      if (orThrow) rethrow;
      return AcademicRecord.empty;
    }
  }
}
