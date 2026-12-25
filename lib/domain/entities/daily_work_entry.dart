import 'enums.dart';

class DailyWorkEntry {
  final String id;
  final String dailyRecordId;
  final String workDate; // YYYY-MM-DD
  final String rateCardId;
  final String workTypeNameSnapshot;
  final int ratePaiseSnapshot; // Immutable snapshot of rate at time of entry
  final int bagCount;
  final int lineTotalPaise; // bagCount * ratePaiseSnapshot
  final String? remarks;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const DailyWorkEntry({
    required this.id,
    required this.dailyRecordId,
    required this.workDate,
    required this.rateCardId,
    required this.workTypeNameSnapshot,
    required this.ratePaiseSnapshot,
    required this.bagCount,
    required this.lineTotalPaise,
    this.remarks,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });
}
