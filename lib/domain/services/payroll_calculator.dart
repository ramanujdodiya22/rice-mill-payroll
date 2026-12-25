import '../../core/utils/date_utils.dart';
import '../entities/daily_attendance.dart';
import '../entities/enums.dart';
import '../entities/payroll_models.dart';
import '../entities/worker.dart';
import '../entities/worker_adjustment.dart';
import 'wage_calculator.dart';

/// Pure payroll aggregation engine with overlap protection, double-application
/// prevention, and balance carry-forward.
class PayrollCalculator {
  final WageCalculator _wageCalculator;

  const PayrollCalculator({
    WageCalculator wageCalculator = const WageCalculator(),
  }) : _wageCalculator = wageCalculator;

  List<PayrollSummaryRow> computePayroll({
    required String fromDate,
    required String toDate,
    required List<Worker> workers,
    required List<DailyAttendance> attendanceInRange,
    required Set<String> settledAttendanceIds,
    required List<WorkerAdjustment> unsettledAdjustments,
    required List<SettlementRecord> allSettlements,
  }) {
    final dates = AppDateUtils.enumerateDates(fromDate, toDate);

    // Group attendance by workerId -> date
    final attendanceByWorker = <String, Map<String, DailyAttendance>>{};
    for (final att in attendanceInRange) {
      if (att.isDeleted) continue;
      attendanceByWorker.putIfAbsent(att.workerId, () => {})[att.workDate] = att;
    }

    // Group unsettled adjustments by workerId (double-application guard: only !isSettled)
    final adjustmentsByWorker = <String, List<WorkerAdjustment>>{};
    for (final adj in unsettledAdjustments) {
      if (adj.isDeleted || adj.isSettled) continue;
      if (adj.adjustmentDate.compareTo(toDate) > 0) continue;
      adjustmentsByWorker.putIfAbsent(adj.workerId, () => []).add(adj);
    }

    // Latest settlement per worker gives prior carry-forward balance
    final latestSettlementByWorker = <String, SettlementRecord>{};
    for (final s in allSettlements) {
      if (s.isDeleted) continue;
      final existing = latestSettlementByWorker[s.workerId];
      if (existing == null || s.createdAt.isAfter(existing.createdAt)) {
        latestSettlementByWorker[s.workerId] = s;
      }
    }

    // Sum payments made specifically for settlements whose period overlaps [fromDate, toDate]
    final paidInRangeByWorker = <String, int>{};
    for (final s in allSettlements) {
      if (s.isDeleted) continue;
      final overlaps =
          s.periodFrom.compareTo(toDate) <= 0 && s.periodTo.compareTo(fromDate) >= 0;
      if (overlaps) {
        paidInRangeByWorker[s.workerId] =
            (paidInRangeByWorker[s.workerId] ?? 0) + s.paidAmountPaise;
      }
    }

    final sortedWorkers = List<Worker>.from(workers)
      ..sort((a, b) => a.workerCode.compareTo(b.workerCode));

    final rows = <PayrollSummaryRow>[];

    for (final worker in sortedWorkers) {
      if (worker.isDeleted) continue;

      final workerAttMap = attendanceByWorker[worker.id] ?? const {};
      final dayBreakdown = <DayCellSummary>[];

      var daysPresent = 0;
      var daysAbsent = 0;
      var daysNoWork = 0;
      var daysNotRecorded = 0;
      var grossEarningsPaise = 0;
      var alreadySettledEarningsPaise = 0;
      final unsettledAttIds = <String>[];

      for (final date in dates) {
        final record = workerAttMap[date];
        final effectiveStatus = _wageCalculator.resolveEffectiveStatus(
          worker: worker,
          workDate: date,
          recordedStatus: record?.status,
        );

        final wage = (record != null && effectiveStatus == AttendanceStatus.present)
            ? record.earnedWagePaise
            : 0;
        final isSettled =
            record != null && settledAttendanceIds.contains(record.id);

        switch (effectiveStatus) {
          case AttendanceStatus.present:
            daysPresent++;
            if (isSettled) {
              alreadySettledEarningsPaise += wage;
            } else {
              grossEarningsPaise += wage;
              if (record != null) {
                unsettledAttIds.add(record.id);
              }
            }
          case AttendanceStatus.absent:
            daysAbsent++;
          case AttendanceStatus.noWork:
            daysNoWork++;
          case AttendanceStatus.notRecorded:
            daysNotRecorded++;
          case AttendanceStatus.notApplicable:
            break;
        }

        dayBreakdown.add(
          DayCellSummary(
            date: date,
            status: effectiveStatus,
            earnedWagePaise: wage,
            isAlreadySettled: isSettled,
          ),
        );
      }

      final workerAdjs = adjustmentsByWorker[worker.id] ?? const [];
      var allowancesPaise = 0;
      var bonusesPaise = 0;
      var deductionsPaise = 0;
      var advancesPaise = 0;

      for (final adj in workerAdjs) {
        switch (adj.type) {
          case AdjustmentType.allowance:
            allowancesPaise += adj.amountPaise;
          case AdjustmentType.bonus:
            bonusesPaise += adj.amountPaise;
          case AdjustmentType.deduction:
            deductionsPaise += adj.amountPaise;
          case AdjustmentType.advance:
            advancesPaise += adj.amountPaise;
        }
      }

      final priorCarryForwardPaise =
          latestSettlementByWorker[worker.id]?.balanceDuePaise ?? 0;

      final netPayablePaise = grossEarningsPaise +
          allowancesPaise +
          bonusesPaise -
          deductionsPaise -
          advancesPaise +
          priorCarryForwardPaise;

      final paidInRange = paidInRangeByWorker[worker.id] ?? 0;

      final hasActivityInPeriod = daysPresent > 0 ||
          daysAbsent > 0 ||
          daysNoWork > 0 ||
          grossEarningsPaise != 0 ||
          alreadySettledEarningsPaise != 0 ||
          allowancesPaise != 0 ||
          bonusesPaise != 0 ||
          deductionsPaise != 0 ||
          advancesPaise != 0 ||
          priorCarryForwardPaise != 0 ||
          paidInRange != 0;
      if (worker.status == WorkerStatus.inactive && !hasActivityInPeriod) {
        continue;
      }

      final SettlementStatus status;
      if (netPayablePaise <= 0 && alreadySettledEarningsPaise > 0 && paidInRange > 0) {
        status = SettlementStatus.paid;
      } else if (netPayablePaise == 0 && paidInRange == 0) {
        status = SettlementStatus.unpaid;
      } else if (paidInRange > 0 && netPayablePaise > 0) {
        status = SettlementStatus.partiallyPaid;
      } else {
        status = SettlementStatus.unpaid;
      }

      rows.add(
        PayrollSummaryRow(
          worker: worker,
          fromDate: fromDate,
          toDate: toDate,
          dayBreakdown: dayBreakdown,
          daysPresent: daysPresent,
          daysAbsent: daysAbsent,
          daysNoWork: daysNoWork,
          daysNotRecorded: daysNotRecorded,
          grossEarningsPaise: grossEarningsPaise,
          alreadySettledEarningsPaise: alreadySettledEarningsPaise,
          allowancesPaise: allowancesPaise,
          bonusesPaise: bonusesPaise,
          deductionsPaise: deductionsPaise,
          advancesPaise: advancesPaise,
          priorCarryForwardPaise: priorCarryForwardPaise,
          netPayablePaise: netPayablePaise,
          paidInRangePaise: paidInRange,
          balanceDuePaise: netPayablePaise,
          settlementStatus: status,
          unsettledAttendanceIds: unsettledAttIds,
          unsettledAdjustments: workerAdjs,
        ),
      );
    }

    return rows;
  }
}
