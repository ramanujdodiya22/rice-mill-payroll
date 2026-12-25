/// 5 distinct attendance states. Missing records ALWAYS default to [notRecorded].
enum AttendanceStatus {
  present('Present'),
  absent('Absent'),
  noWork('No Work'),
  notRecorded('Not Recorded'),
  notApplicable('Not Applicable');

  final String label;
  const AttendanceStatus(this.label);

  bool get isPayable => this == AttendanceStatus.present;
}

/// Lifecycle states for a daily work/attendance record.
enum DailyRecordStatus {
  draft('Draft'),
  finalized('Finalized'),
  settled('Settled');

  final String label;
  const DailyRecordStatus(this.label);
}

enum WorkerStatus {
  active('Active'),
  inactive('Inactive');

  final String label;
  const WorkerStatus(this.label);
}

enum AdjustmentType {
  advance('Advance'),
  deduction('Deduction'),
  bonus('Bonus'),
  allowance('Allowance');

  final String label;
  const AdjustmentType(this.label);

  /// Positive for earnings additions, negative for subtractions.
  bool get isAddition =>
      this == AdjustmentType.bonus || this == AdjustmentType.allowance;
}

enum SettlementStatus {
  unpaid('Unpaid'),
  partiallyPaid('Partially Paid'),
  paid('Paid');

  final String label;
  const SettlementStatus(this.label);
}

enum PaymentMethod {
  cash('Cash'),
  upi('UPI'),
  bankTransfer('Bank Transfer'),
  cheque('Cheque'),
  other('Other');

  final String label;
  const PaymentMethod(this.label);
}

/// Phase 2 synchronization state for every syncable entity.
enum SyncStatus {
  pending('pending'),
  synced('synced'),
  conflict('conflict');

  final String value;
  const SyncStatus(this.value);
}
