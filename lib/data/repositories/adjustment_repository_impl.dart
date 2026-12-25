import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exceptions.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker_adjustment.dart' as domain;
import '../../domain/repositories/adjustment_repository.dart';
import '../../domain/repositories/audit_repository.dart';
import '../database/app_database.dart';

class AdjustmentRepositoryImpl implements AdjustmentRepository {
  final AppDatabase _db;
  final AuditRepository _audit;
  static const _uuid = Uuid();

  AdjustmentRepositoryImpl(this._db, this._audit);

  AdjustmentType _parseType(String raw) {
    switch (raw) {
      case 'advance':
        return AdjustmentType.advance;
      case 'deduction':
        return AdjustmentType.deduction;
      case 'bonus':
        return AdjustmentType.bonus;
      case 'allowance':
        return AdjustmentType.allowance;
      default:
        return AdjustmentType.advance;
    }
  }

  String _typeToStr(AdjustmentType type) => type.name;

  domain.WorkerAdjustment _map(WorkerAdjustment r) => domain.WorkerAdjustment(
        id: r.id,
        workerId: r.workerId,
        adjustmentDate: r.adjustmentDate,
        type: _parseType(r.type),
        amountPaise: r.amountPaise,
        remarks: r.remarks,
        isSettled: r.isSettled,
        settledInSettlementId: r.settledInSettlementId,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        version: r.version,
        isDeleted: r.isDeleted,
        syncStatus: SyncStatus.values.firstWhere(
          (e) => e.value == r.syncStatus,
          orElse: () => SyncStatus.pending,
        ),
      );

  @override
  Future<List<domain.WorkerAdjustment>> getForWorker(String workerId) async {
    final rows = await (_db.select(_db.workerAdjustments)
          ..where((t) => t.workerId.equals(workerId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.adjustmentDate)]))
        .get();
    return rows.map(_map).toList();
  }

  @override
  Future<List<domain.WorkerAdjustment>> getAllInRange(
    String fromDate,
    String toDate,
  ) async {
    final rows = await (_db.select(_db.workerAdjustments)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.adjustmentDate.isBiggerOrEqualValue(fromDate) &
                t.adjustmentDate.isSmallerOrEqualValue(toDate),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.adjustmentDate)]))
        .get();
    return rows.map(_map).toList();
  }

  @override
  Future<List<domain.WorkerAdjustment>> getUnsettledUpTo(String toDate) async {
    final rows = await (_db.select(_db.workerAdjustments)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.isSettled.equals(false) &
                t.adjustmentDate.isSmallerOrEqualValue(toDate),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.adjustmentDate)]))
        .get();
    return rows.map(_map).toList();
  }

  @override
  Future<void> createAdjustment({
    required String workerId,
    required String adjustmentDate,
    required AdjustmentType type,
    required int amountPaise,
    String? remarks,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException(
        'Adjustment amount must be greater than 0.',
      );
    }
    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.into(_db.workerAdjustments).insert(
            WorkerAdjustmentsCompanion.insert(
              id: id,
              workerId: workerId,
              adjustmentDate: adjustmentDate,
              type: _typeToStr(type),
              amountPaise: amountPaise,
              remarks: Value(remarks?.trim()),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await _audit.logAction(
        entityType: 'WorkerAdjustment',
        entityId: id,
        targetDate: adjustmentDate,
        actionType: 'CREATE_${type.name.toUpperCase()}',
        newValueJson: jsonEncode({
          'workerId': workerId,
          'type': type.label,
          'amountPaise': amountPaise,
          'remarks': remarks,
        }),
        reason: remarks?.trim().isNotEmpty == true
            ? remarks!.trim()
            : 'Recorded ${type.label}',
      );
    });
  }

  @override
  Future<void> deleteAdjustment({
    required String adjustmentId,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw const ValidationException(
        'A reason is required to delete an adjustment.',
      );
    }
    final existing = await (_db.select(_db.workerAdjustments)
          ..where((t) => t.id.equals(adjustmentId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) return;
    if (existing.isSettled) {
      throw const DoubleApplicationException(
        'Cannot delete an adjustment that has already been settled in payroll.',
      );
    }

    await _db.transaction(() async {
      await (_db.update(_db.workerAdjustments)
            ..where((t) => t.id.equals(adjustmentId)))
          .write(
        WorkerAdjustmentsCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'WorkerAdjustment',
        entityId: adjustmentId,
        targetDate: existing.adjustmentDate,
        actionType: 'DELETE_ADJUSTMENT',
        oldValueJson: jsonEncode({
          'type': existing.type,
          'amountPaise': existing.amountPaise,
        }),
        reason: reason.trim(),
      );
    });
  }
}
