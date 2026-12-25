import 'enums.dart';

class DailyAttendance {
  final String id;
  final String dailyRecordId;
  final String workerId;
  final String workDate; // YYYY-MM-DD
  final AttendanceStatus status;
  final int earnedWagePaise; // Always 0 unless status == AttendanceStatus.present
  final bool isRemainderRecipient; // True if this worker received +1 paisa reconciliation
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const DailyAttendance({
    required this.id,
    required this.dailyRecordId,
    required this.workerId,
    required this.workDate,
    required this.status,
    required this.earnedWagePaise,
    required this.isRemainderRecipient,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });
}
