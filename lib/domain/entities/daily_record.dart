import 'enums.dart';

class DailyRecord {
  final String id;
  final String workDate; // YYYY-MM-DD (unique)
  final DailyRecordStatus status;
  final int totalBags;
  final int grandTotalPaise;
  final int presentCount;
  final String? finalizedAt;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const DailyRecord({
    required this.id,
    required this.workDate,
    required this.status,
    required this.totalBags,
    required this.grandTotalPaise,
    required this.presentCount,
    this.finalizedAt,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });
}
