import 'daily_attendance.dart';
import 'enums.dart';
import 'worker.dart';
import 'worker_adjustment.dart';

class DayCellSummary {
  final String date; // YYYY-MM-DD
  final AttendanceStatus status;
  final int earnedWagePaise;
  final bool isAlreadySettled;

  const DayCellSummary({
    required this.date,
    required this.status,
    required this.earnedWagePaise,
    required this.isAlreadySettled,
  });
}

class PayrollSummaryRow {
  final Worker worker;
  final String fromDate;
  final String toDate;
  final List<DayCellSummary> dayBreakdown;
  final int daysPresent;
  final int daysAbsent;
  final int daysNoWork;
  final int daysNotRecorded;
  final int grossEarningsPaise; // Unsettled earnings in range
  final int alreadySettledEarningsPaise; // Protected from overlap double-pay
  final int allowancesPaise;
  final int bonusesPaise;
  final int deductionsPaise;
  final int advancesPaise;
  final int priorCarryForwardPaise; // Positive = unpaid due, Negative = unrecovered advance
  final int netPayablePaise;
  final int paidInRangePaise;
  final int balanceDuePaise;
  final SettlementStatus settlementStatus;
  final List<String> unsettledAttendanceIds;
  final List<WorkerAdjustment> unsettledAdjustments;

  const PayrollSummaryRow({
    required this.worker,
    required this.fromDate,
    required this.toDate,
    required this.dayBreakdown,
    required this.daysPresent,
    required this.daysAbsent,
    required this.daysNoWork,
    required this.daysNotRecorded,
    required this.grossEarningsPaise,
    required this.alreadySettledEarningsPaise,
    required this.allowancesPaise,
    required this.bonusesPaise,
    required this.deductionsPaise,
    required this.advancesPaise,
    required this.priorCarryForwardPaise,
    required this.netPayablePaise,
    required this.paidInRangePaise,
    required this.balanceDuePaise,
    required this.settlementStatus,
    required this.unsettledAttendanceIds,
    required this.unsettledAdjustments,
  });
}

class SettlementRecord {
  final String id;
  final String workerId;
  final String periodFrom;
  final String periodTo;
  final int grossEarningsPaise;
  final int adjustmentsNetPaise;
  final int priorCarryForwardPaise;
  final int netPayablePaise;
  final int paidAmountPaise;
  final int balanceDuePaise; // Carries forward (can be >0 unpaid or <0 unrecovered advance)
  final SettlementStatus status;
  final String paymentDate; // YYYY-MM-DD
  final PaymentMethod paymentMethod;
  final String? remarks;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const SettlementRecord({
    required this.id,
    required this.workerId,
    required this.periodFrom,
    required this.periodTo,
    required this.grossEarningsPaise,
    required this.adjustmentsNetPaise,
    required this.priorCarryForwardPaise,
    required this.netPayablePaise,
    required this.paidAmountPaise,
    required this.balanceDuePaise,
    required this.status,
    required this.paymentDate,
    required this.paymentMethod,
    this.remarks,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });
}

class WorkerStatement {
  final PayrollSummaryRow summary;
  final List<DailyAttendance> attendanceRecords;
  final List<WorkerAdjustment> allAdjustmentsInRange;
  final List<SettlementRecord> settlementHistory;

  const WorkerStatement({
    required this.summary,
    required this.attendanceRecords,
    required this.allAdjustmentsInRange,
    required this.settlementHistory,
  });
}
