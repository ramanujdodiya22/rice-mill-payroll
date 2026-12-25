import 'enums.dart';

class Worker {
  final String id;
  final String workerCode;
  final String name;
  final String? phone;
  final String joiningDate; // YYYY-MM-DD
  final String? leavingDate; // YYYY-MM-DD or null
  final WorkerStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const Worker({
    required this.id,
    required this.workerCode,
    required this.name,
    this.phone,
    required this.joiningDate,
    this.leavingDate,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });

  /// Returns true if the worker is eligible to work on [isoDate] (`YYYY-MM-DD`).
  bool isEligibleOnDate(String isoDate) {
    if (isDeleted || status != WorkerStatus.active) return false;
    if (isoDate.compareTo(joiningDate) < 0) return false;
    if (leavingDate != null && isoDate.compareTo(leavingDate!) > 0) {
      return false;
    }
    return true;
  }

  /// Returns true if [isoDate] is outside the worker's employment window
  /// (before joiningDate or after leavingDate).
  bool isOutsideEmploymentWindow(String isoDate) {
    if (isoDate.compareTo(joiningDate) < 0) return true;
    if (leavingDate != null && isoDate.compareTo(leavingDate!) > 0) {
      return true;
    }
    return false;
  }
}
