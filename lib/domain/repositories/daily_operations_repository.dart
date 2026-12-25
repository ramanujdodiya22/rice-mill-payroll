import '../entities/daily_attendance.dart';
import '../entities/daily_record.dart';
import '../entities/daily_work_entry.dart';
import '../entities/enums.dart';

abstract class DailyOperationsRepository {
  Future<DailyRecord> getOrCreateDailyRecord(String workDate);
  Future<DailyRecord?> getDailyRecord(String workDate);
  Future<List<DailyRecord>> getDailyRecordsInRange(String fromDate, String toDate);

  Future<List<DailyWorkEntry>> getWorkEntriesForDate(String workDate);
  Future<void> addWorkEntry({
    required String workDate,
    required String rateCardId,
    required int bagCount,
    String? remarks,
    String? overrideReason,
  });
  Future<void> updateWorkEntry({
    required String entryId,
    required String rateCardId,
    required int bagCount,
    int? ratePaiseOverride,
    String? remarks,
    String? overrideReason,
  });
  Future<void> deleteWorkEntry({
    required String entryId,
    String? overrideReason,
  });

  Future<Map<String, List<String>>> getCrewMapForDate(String workDate);
  Future<void> setCrewForEntry({
    required String entryId,
    required List<String> workerIds,
    String? overrideReason,
  });

  Future<void> saveDay({
    required String workDate,
    required Map<String, AttendanceStatus> attendanceByWorker,
    String? notes,
    String? overrideReason,
  });

  Future<List<DailyAttendance>> getAttendanceForDate(String workDate);
  Future<List<DailyAttendance>> getAttendanceInRange(
    String fromDate,
    String toDate,
  );
  Future<void> setWorkerAttendance({
    required String workDate,
    required String workerId,
    required AttendanceStatus status,
    String? overrideReason,
  });
  Future<void> markAllEligiblePresent({
    required String workDate,
    String? overrideReason,
  });

  Future<void> finalizeDay(String workDate, {String? notes});
  Future<void> reopenDayToDraft(String workDate, {required String reason});
}
