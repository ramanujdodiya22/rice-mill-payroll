import 'enums.dart';

class WorkerAdjustment {
  final String id;
  final String workerId;
  final String adjustmentDate; // YYYY-MM-DD
  final AdjustmentType type;
  final int amountPaise; // Always positive integer paise
  final String? remarks;
  final bool isSettled;
  final String? settledInSettlementId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const WorkerAdjustment({
    required this.id,
    required this.workerId,
    required this.adjustmentDate,
    required this.type,
    required this.amountPaise,
    this.remarks,
    required this.isSettled,
    this.settledInSettlementId,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });

  /// Signed contribution to Net Payable:
  /// +amountPaise for bonus/allowance, -amountPaise for advance/deduction.
  int get signedAmountPaise => type.isAddition ? amountPaise : -amountPaise;
}
