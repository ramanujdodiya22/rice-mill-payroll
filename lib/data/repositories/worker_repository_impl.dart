import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exceptions.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker.dart' as domain;
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/worker_repository.dart';
import '../database/app_database.dart';

class WorkerRepositoryImpl implements WorkerRepository {
  final AppDatabase _db;
  final AuditRepository _audit;
  static const _uuid = Uuid();

  WorkerRepositoryImpl(this._db, this._audit);

  domain.Worker _map(Worker row) => domain.Worker(
        id: row.id,
        workerCode: row.workerCode,
        name: row.name,
        phone: row.phone,
        joiningDate: row.joiningDate,
        leavingDate: row.leavingDate,
        status: row.status == 'inactive'
            ? WorkerStatus.inactive
            : WorkerStatus.active,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        version: row.version,
        isDeleted: row.isDeleted,
        syncStatus: SyncStatus.values.firstWhere(
          (e) => e.value == row.syncStatus,
          orElse: () => SyncStatus.pending,
        ),
      );

  @override
  Future<List<domain.Worker>> getAll({bool activeOnly = false}) async {
    final query = _db.select(_db.workers)
      ..where((t) => t.isDeleted.equals(false));
    if (activeOnly) {
      query.where((t) => t.status.equals('active'));
    }
    query.orderBy([(t) => OrderingTerm.asc(t.workerCode)]);
    final rows = await query.get();
    return rows.map(_map).toList();
  }

  @override
  Future<domain.Worker?> getById(String id) async {
    final row = await (_db.select(_db.workers)
          ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    return row != null ? _map(row) : null;
  }

  @override
  Future<void> create({
    required String workerCode,
    required String name,
    String? phone,
    required String joiningDate,
    String? leavingDate,
    WorkerStatus status = WorkerStatus.active,
  }) async {
    final code = workerCode.trim();
    final trimmedName = name.trim();
    if (code.isEmpty || trimmedName.isEmpty) {
      throw const ValidationException('Worker ID and Name are required.');
    }
    if (leavingDate != null && leavingDate.compareTo(joiningDate) < 0) {
      throw const ValidationException(
        'Leaving date cannot be earlier than joining date.',
      );
    }

    final existingCode = await (_db.select(_db.workers)
          ..where((t) => t.workerCode.equals(code) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existingCode != null) {
      throw DuplicateEntryException('Worker ID "$code" already exists.');
    }

    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.into(_db.workers).insert(
            WorkersCompanion.insert(
              id: id,
              workerCode: code,
              name: trimmedName,
              phone: Value(phone?.trim()),
              joiningDate: joiningDate,
              leavingDate: Value(leavingDate),
              status: Value(status == WorkerStatus.inactive ? 'inactive' : 'active'),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await _audit.logAction(
        entityType: 'Worker',
        entityId: id,
        actionType: 'CREATE',
        newValueJson: jsonEncode({
          'workerCode': code,
          'name': trimmedName,
          'joiningDate': joiningDate,
        }),
        reason: 'Added worker $code ($trimmedName)',
      );
    });
  }

  @override
  Future<void> update({
    required String id,
    required String workerCode,
    required String name,
    String? phone,
    required String joiningDate,
    String? leavingDate,
    required WorkerStatus status,
  }) async {
    final code = workerCode.trim();
    final trimmedName = name.trim();
    if (code.isEmpty || trimmedName.isEmpty) {
      throw const ValidationException('Worker ID and Name are required.');
    }
    if (leavingDate != null && leavingDate.compareTo(joiningDate) < 0) {
      throw const ValidationException(
        'Leaving date cannot be earlier than joining date.',
      );
    }

    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Worker not found.');
    }

    await _db.transaction(() async {
      await (_db.update(_db.workers)..where((t) => t.id.equals(id))).write(
        WorkersCompanion(
          workerCode: Value(code),
          name: Value(trimmedName),
          phone: Value(phone?.trim()),
          joiningDate: Value(joiningDate),
          leavingDate: Value(leavingDate),
          status: Value(status == WorkerStatus.inactive ? 'inactive' : 'active'),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'Worker',
        entityId: id,
        actionType: 'UPDATE',
        oldValueJson: jsonEncode({
          'workerCode': existing.workerCode,
          'name': existing.name,
          'status': existing.status.label,
          'leavingDate': existing.leavingDate,
        }),
        newValueJson: jsonEncode({
          'workerCode': code,
          'name': trimmedName,
          'status': status.label,
          'leavingDate': leavingDate,
        }),
        reason: 'Updated worker $code ($trimmedName)',
      );
    });
  }

  Future<Set<String>> _getWorkerIdsWithHistory() async {
    final ids = <String>{};
    final att = await _db.select(_db.dailyAttendances).get();
    for (final r in att) {
      ids.add(r.workerId);
    }
    final crew = await _db.select(_db.dailyWorkEntryWorkers).get();
    for (final r in crew) {
      ids.add(r.workerId);
    }
    final adj = await _db.select(_db.workerAdjustments).get();
    for (final r in adj) {
      ids.add(r.workerId);
    }
    final setl = await _db.select(_db.payrollSettlements).get();
    for (final r in setl) {
      ids.add(r.workerId);
    }
    return ids;
  }

  @override
  Future<Map<String, bool>> getWorkersWithHistoryMap() async {
    final workers = await getAll();
    final withHistory = await _getWorkerIdsWithHistory();
    return {for (final w in workers) w.id: withHistory.contains(w.id)};
  }

  @override
  Future<void> deleteWorkerPermanently(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Worker not found.');
    }
    final withHistory = await _getWorkerIdsWithHistory();
    if (withHistory.contains(id)) {
      throw ValidationException(
        'Cannot permanently delete "${existing.name}" because they have historical attendance, wage, or payment records. Archive them instead.',
      );
    }
    await _db.transaction(() async {
      await (_db.delete(_db.workers)..where((t) => t.id.equals(id))).go();
      await _audit.logAction(
        entityType: 'Worker',
        entityId: id,
        actionType: 'DELETE_WORKER_PERMANENT',
        oldValueJson: jsonEncode({
          'workerCode': existing.workerCode,
          'name': existing.name,
        }),
        reason:
            'Permanently deleted unused worker ${existing.workerCode} (${existing.name})',
      );
    });
  }

  @override
  Future<int> bulkDeleteUnusedWorkers(List<String> workerIds) async {
    if (workerIds.isEmpty) return 0;
    return _db.transaction(() async {
      final withHistory = await _getWorkerIdsWithHistory();
      final deletableIds =
          workerIds.where((id) => !withHistory.contains(id)).toList();
      if (deletableIds.isEmpty) {
        throw const ValidationException(
          'None of the selected workers can be permanently deleted because they have historical records.',
        );
      }

      await (_db.delete(_db.workers)
            ..where((t) => t.id.isIn(deletableIds)))
          .go();

      await _audit.logAction(
        entityType: 'Worker',
        entityId: 'bulk_${deletableIds.length}',
        actionType: 'BULK_DELETE_UNUSED_WORKERS',
        newValueJson: jsonEncode({'deletedCount': deletableIds.length}),
        reason: 'Bulk deleted ${deletableIds.length} unused worker(s)',
      );
      return deletableIds.length;
    });
  }

  @override
  Future<void> archiveWorker(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Worker not found.');
    }
    await _db.transaction(() async {
      await (_db.update(_db.workers)..where((t) => t.id.equals(id))).write(
        WorkersCompanion(
          status: const Value('inactive'),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'Worker',
        entityId: id,
        actionType: 'ARCHIVE_WORKER',
        oldValueJson: jsonEncode({'status': existing.status.label}),
        newValueJson: jsonEncode({'status': 'Archived'}),
        reason: 'Archived worker ${existing.workerCode} (${existing.name})',
      );
    });
  }

  @override
  Future<void> restoreWorker(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Worker not found.');
    }
    await _db.transaction(() async {
      await (_db.update(_db.workers)..where((t) => t.id.equals(id))).write(
        WorkersCompanion(
          status: const Value('active'),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'Worker',
        entityId: id,
        actionType: 'RESTORE_WORKER',
        oldValueJson: jsonEncode({'status': existing.status.label}),
        newValueJson: jsonEncode({'status': 'Active'}),
        reason: 'Restored archived worker ${existing.workerCode} (${existing.name})',
      );
    });
  }

  @override
  Future<void> setStatus(
    String id,
    WorkerStatus status, {
    String? leavingDate,
  }) async {
    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Worker not found.');
    }
    await update(
      id: id,
      workerCode: existing.workerCode,
      name: existing.name,
      phone: existing.phone,
      joiningDate: existing.joiningDate,
      leavingDate: leavingDate ?? existing.leavingDate,
      status: status,
    );
  }
}
