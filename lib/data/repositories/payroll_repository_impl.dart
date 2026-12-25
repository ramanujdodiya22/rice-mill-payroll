import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exceptions.dart';
import '../../domain/entities/daily_attendance.dart' as domain_att;
import '../../domain/entities/enums.dart';
import '../../domain/entities/payroll_models.dart';
import '../../domain/repositories/adjustment_repository.dart';
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/daily_operations_repository.dart';
import '../../domain/repositories/payroll_repository.dart';
import '../../domain/repositories/worker_repository.dart';
import '../../domain/services/payroll_calculator.dart';
import '../database/app_database.dart';

class PayrollRepositoryImpl implements PayrollRepository {
  final AppDatabase _db;
  final WorkerRepository _workerRepo;
  final DailyOperationsRepository _dailyRepo;
  final AdjustmentRepository _adjustmentRepo;
  final AuditRepository _audit;
  final PayrollCalculator _calculator;
  static const _uuid = Uuid();

  PayrollRepositoryImpl(
    this._db,
    this._workerRepo,
    this._dailyRepo,
    this._adjustmentRepo,
    this._audit, {
    PayrollCalculator calculator = const PayrollCalculator(),
  }) : _calculator = calculator;

  SettlementStatus _parseSettlementStatus(String raw) {
    switch (raw) {
      case 'paid':
        return SettlementStatus.paid;
      case 'partiallyPaid':
        return SettlementStatus.partiallyPaid;
      default:
        return SettlementStatus.unpaid;
    }
  }

  PaymentMethod _parsePaymentMethod(String raw) {
    switch (raw) {
      case 'upi':
        return PaymentMethod.upi;
      case 'bankTransfer':
        return PaymentMethod.bankTransfer;
      case 'cheque':
        return PaymentMethod.cheque;
      case 'other':
        return PaymentMethod.other;
      default:
        return PaymentMethod.cash;
    }
  }

  SyncStatus _parseSyncStatus(String raw) => SyncStatus.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => SyncStatus.pending,
      );

  SettlementRecord _mapSettlement(PayrollSettlement s) => SettlementRecord(
        id: s.id,
        workerId: s.workerId,
        periodFrom: s.periodFrom,
        periodTo: s.periodTo,
        grossEarningsPaise: s.grossEarningsPaise,
        adjustmentsNetPaise: s.adjustmentsNetPaise,
        priorCarryForwardPaise: s.priorCarryForwardPaise,
        netPayablePaise: s.netPayablePaise,
        paidAmountPaise: s.paidAmountPaise,
        balanceDuePaise: s.balanceDuePaise,
        status: _parseSettlementStatus(s.status),
        paymentDate: s.paymentDate,
        paymentMethod: _parsePaymentMethod(s.paymentMethod),
        remarks: s.remarks,
        createdAt: s.createdAt,
        updatedAt: s.updatedAt,
        version: s.version,
        isDeleted: s.isDeleted,
        syncStatus: _parseSyncStatus(s.syncStatus),
      );

  Future<Set<String>> _getSettledAttendanceIds() async {
    final rows = await (_db.select(_db.settlementWageLinks)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    return rows.map((r) => r.dailyAttendanceId).toSet();
  }

  @override
  Future<List<PayrollSummaryRow>> generatePayrollPreview({
    required String fromDate,
    required String toDate,
  }) async {
    if (toDate.compareTo(fromDate) < 0) {
      throw const ValidationException(
        'To Date cannot be earlier than From Date.',
      );
    }

    final workers = await _workerRepo.getAll();
    final attendance = await _dailyRepo.getAttendanceInRange(fromDate, toDate);
    final settledIds = await _getSettledAttendanceIds();
    final unsettledAdjs = await _adjustmentRepo.getUnsettledUpTo(toDate);
    final settlements = await getAllSettlements();

    return _calculator.computePayroll(
      fromDate: fromDate,
      toDate: toDate,
      workers: workers,
      attendanceInRange: attendance,
      settledAttendanceIds: settledIds,
      unsettledAdjustments: unsettledAdjs,
      allSettlements: settlements,
    );
  }

  @override
  Future<WorkerStatement> getWorkerStatement({
    required String workerId,
    required String fromDate,
    required String toDate,
  }) async {
    final rows = await generatePayrollPreview(
      fromDate: fromDate,
      toDate: toDate,
    );
    final summary = rows.firstWhere(
      (r) => r.worker.id == workerId,
      orElse: () => throw const ValidationException('Worker not found.'),
    );

    final attRows = await (_db.select(_db.dailyAttendances)
          ..where(
            (t) =>
                t.workerId.equals(workerId) &
                t.isDeleted.equals(false) &
                t.workDate.isBiggerOrEqualValue(fromDate) &
                t.workDate.isSmallerOrEqualValue(toDate),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.workDate)]))
        .get();

    final mappedAtt = attRows.map(_mapAttendance).toList();

    final allAdjs = (await _adjustmentRepo.getForWorker(workerId))
        .where(
          (a) =>
              a.adjustmentDate.compareTo(fromDate) >= 0 &&
              a.adjustmentDate.compareTo(toDate) <= 0,
        )
        .toList();

    final history = await getAllSettlements(workerId: workerId);

    return WorkerStatement(
      summary: summary,
      attendanceRecords: mappedAtt,
      allAdjustmentsInRange: allAdjs,
      settlementHistory: history,
    );
  }

  @override
  Future<List<SettlementRecord>> getAllSettlements({String? workerId}) async {
    final query = _db.select(_db.payrollSettlements)
      ..where((t) => t.isDeleted.equals(false));
    if (workerId != null) {
      query.where((t) => t.workerId.equals(workerId));
    }
    query.orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    final rows = await query.get();
    return rows.map(_mapSettlement).toList();
  }

  Future<void> _ensureNoIncompleteDaysInPeriod(
    String periodFrom,
    String periodTo,
  ) async {
    final records = await _dailyRepo.getDailyRecordsInRange(periodFrom, periodTo);
    final unconfirmed = records
        .where(
          (r) =>
              r.status == DailyRecordStatus.draft &&
              (r.grandTotalPaise > 0 || r.presentCount > 0),
        )
        .toList();
    if (unconfirmed.isNotEmpty) {
      final dates = unconfirmed.map((r) => r.workDate).take(3).join(', ');
      throw ValidationException(
        'Cannot settle payroll: unconfirmed daily register record(s) found for $dates. Please click "Save Day" in Daily Register first.',
      );
    }
  }

  @override
  Future<SettlementRecord> recordSettlement({
    required String workerId,
    required String periodFrom,
    required String periodTo,
    required int paidAmountPaise,
    required String paymentDate,
    required PaymentMethod paymentMethod,
    String? remarks,
  }) async {
    if (paidAmountPaise < 0) {
      throw const ValidationException('Paid amount cannot be negative.');
    }

    return _db.transaction(() async {
      await _ensureNoIncompleteDaysInPeriod(periodFrom, periodTo);

      final previewRows = await generatePayrollPreview(
        fromDate: periodFrom,
        toDate: periodTo,
      );
      final row = previewRows.firstWhere(
        (r) => r.worker.id == workerId,
        orElse: () => throw const ValidationException('Worker not found.'),
      );

      final hasUnsettledWages = row.unsettledAttendanceIds.isNotEmpty;
      final hasUnsettledAdjs = row.unsettledAdjustments.isNotEmpty;
      final hasPriorBalance = row.priorCarryForwardPaise != 0;

      if (!hasUnsettledWages && !hasUnsettledAdjs && !hasPriorBalance) {
        throw const ValidationException(
          'No unsettled wages, adjustments, or pending balance to settle for this worker in the selected range.',
        );
      }

      final netPayable = row.netPayablePaise;
      final balanceDue = netPayable - paidAmountPaise;
      final SettlementStatus status;
      if (balanceDue <= 0) {
        status = SettlementStatus.paid;
      } else if (paidAmountPaise > 0) {
        status = SettlementStatus.partiallyPaid;
      } else {
        status = SettlementStatus.unpaid;
      }

      final adjustmentsNet = (row.allowancesPaise + row.bonusesPaise) -
          (row.deductionsPaise + row.advancesPaise);

      final settlementId = _uuid.v4();
      final now = DateTime.now();

      await _db.into(_db.payrollSettlements).insert(
            PayrollSettlementsCompanion.insert(
              id: settlementId,
              workerId: workerId,
              periodFrom: periodFrom,
              periodTo: periodTo,
              grossEarningsPaise: row.grossEarningsPaise,
              adjustmentsNetPaise: adjustmentsNet,
              priorCarryForwardPaise: Value(row.priorCarryForwardPaise),
              netPayablePaise: netPayable,
              paidAmountPaise: paidAmountPaise,
              balanceDuePaise: balanceDue,
              status: status.name,
              paymentDate: paymentDate,
              paymentMethod: paymentMethod.name,
              remarks: Value(remarks?.trim()),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      // Link unsettled attendance records (overlap protection) & mark daily_records settled
      final affectedDailyRecordIds = <String>{};
      for (final attId in row.unsettledAttendanceIds) {
        final att = await (_db.select(_db.dailyAttendances)
              ..where((t) => t.id.equals(attId)))
            .getSingle();
        affectedDailyRecordIds.add(att.dailyRecordId);

        await _db.into(_db.settlementWageLinks).insert(
              SettlementWageLinksCompanion.insert(
                id: _uuid.v4(),
                settlementId: settlementId,
                dailyAttendanceId: attId,
                settledWagePaise: att.earnedWagePaise,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }

      for (final drId in affectedDailyRecordIds) {
        final dr = await (_db.select(_db.dailyRecords)
              ..where((t) => t.id.equals(drId)))
            .getSingle();
        if (dr.status != 'settled') {
          await (_db.update(_db.dailyRecords)..where((t) => t.id.equals(drId)))
              .write(
            DailyRecordsCompanion(
              status: const Value('settled'),
              updatedAt: Value(now),
              version: Value(dr.version + 1),
              syncStatus: const Value('pending'),
            ),
          );
        }
      }

      // Link unsettled adjustments (double-application guard)
      for (final adj in row.unsettledAdjustments) {
        await _db.into(_db.settlementAdjustmentLinks).insert(
              SettlementAdjustmentLinksCompanion.insert(
                id: _uuid.v4(),
                settlementId: settlementId,
                adjustmentId: adj.id,
                appliedAmountPaise: adj.amountPaise,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );

        await (_db.update(_db.workerAdjustments)
              ..where((t) => t.id.equals(adj.id)))
            .write(
          WorkerAdjustmentsCompanion(
            isSettled: const Value(true),
            settledInSettlementId: Value(settlementId),
            updatedAt: Value(now),
            version: Value(adj.version + 1),
            syncStatus: const Value('pending'),
          ),
        );
      }

      await _audit.logAction(
        entityType: 'PayrollSettlement',
        entityId: settlementId,
        targetDate: paymentDate,
        actionType: 'RECORD_SETTLEMENT',
        newValueJson: jsonEncode({
          'worker': row.worker.name,
          'period': '$periodFrom..$periodTo',
          'netPayablePaise': netPayable,
          'paidAmountPaise': paidAmountPaise,
          'balanceDuePaise': balanceDue,
          'status': status.label,
          'method': paymentMethod.label,
        }),
        reason: remarks?.trim().isNotEmpty == true
            ? remarks!.trim()
            : 'Recorded ${status.label} settlement for ${row.worker.name}',
      );

      final inserted = await (_db.select(_db.payrollSettlements)
            ..where((t) => t.id.equals(settlementId)))
          .getSingle();
      return _mapSettlement(inserted);
    });
  }

  @override
  Future<List<SettlementRecord>> recordBulkSettlement({
    required List<String> workerIds,
    required String periodFrom,
    required String periodTo,
    required String paymentDate,
    required PaymentMethod paymentMethod,
    String? remarks,
  }) async {
    if (workerIds.isEmpty) {
      throw const ValidationException('Select at least one worker to pay.');
    }
    return _db.transaction(() async {
      await _ensureNoIncompleteDaysInPeriod(periodFrom, periodTo);
      final previewRows = await generatePayrollPreview(
        fromDate: periodFrom,
        toDate: periodTo,
      );
      final results = <SettlementRecord>[];
      for (final workerId in workerIds) {
        final row = previewRows.where((r) => r.worker.id == workerId).firstOrNull;
        if (row == null || row.netPayablePaise <= 0) continue;
        final settled = await recordSettlement(
          workerId: workerId,
          periodFrom: periodFrom,
          periodTo: periodTo,
          paidAmountPaise: row.netPayablePaise,
          paymentDate: paymentDate,
          paymentMethod: paymentMethod,
          remarks: remarks ?? 'Bulk payroll settlement',
        );
        results.add(settled);
      }
      if (results.isEmpty) {
        throw const ValidationException(
          'None of the selected workers have a positive payable balance.',
        );
      }
      return results;
    });
  }

  domain_att.DailyAttendance _mapAttendance(DailyAttendance a) {
    final AttendanceStatus status;
    switch (a.status) {
      case 'present':
        status = AttendanceStatus.present;
      case 'absent':
        status = AttendanceStatus.absent;
      case 'noWork':
        status = AttendanceStatus.noWork;
      case 'notApplicable':
        status = AttendanceStatus.notApplicable;
      default:
        status = AttendanceStatus.notRecorded;
    }
    return domain_att.DailyAttendance(
      id: a.id,
      dailyRecordId: a.dailyRecordId,
      workerId: a.workerId,
      workDate: a.workDate,
      status: status,
      earnedWagePaise: a.earnedWagePaise,
      isRemainderRecipient: a.isRemainderRecipient,
      createdAt: a.createdAt,
      updatedAt: a.updatedAt,
      version: a.version,
      isDeleted: a.isDeleted,
      syncStatus: _parseSyncStatus(a.syncStatus),
    );
  }
}
