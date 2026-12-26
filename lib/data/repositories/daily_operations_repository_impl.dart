import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exceptions.dart';
import '../../domain/entities/daily_attendance.dart' as domain_att;
import '../../domain/entities/daily_record.dart' as domain_rec;
import '../../domain/entities/daily_work_entry.dart' as domain_work;
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker.dart' as domain_worker;
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/daily_operations_repository.dart';
import '../../domain/repositories/rate_card_repository.dart';
import '../../domain/repositories/worker_repository.dart';
import '../../domain/services/wage_calculator.dart';
import '../database/app_database.dart';

class DailyOperationsRepositoryImpl implements DailyOperationsRepository {
  final AppDatabase _db;
  final RateCardRepository _rateCardRepo;
  final WorkerRepository _workerRepo;
  final AuditRepository _audit;
  final WageCalculator _wageCalculator;
  static const _uuid = Uuid();

  DailyOperationsRepositoryImpl(
    this._db,
    this._rateCardRepo,
    this._workerRepo,
    this._audit, {
    WageCalculator wageCalculator = const WageCalculator(),
  }) : _wageCalculator = wageCalculator;

  DailyRecordStatus _parseRecordStatus(String raw) {
    switch (raw) {
      case 'finalized':
        return DailyRecordStatus.finalized;
      case 'settled':
        return DailyRecordStatus.settled;
      default:
        return DailyRecordStatus.draft;
    }
  }

  String _recordStatusToStr(DailyRecordStatus status) {
    switch (status) {
      case DailyRecordStatus.draft:
        return 'draft';
      case DailyRecordStatus.finalized:
        return 'finalized';
      case DailyRecordStatus.settled:
        return 'settled';
    }
  }

  AttendanceStatus _parseAttendanceStatus(String raw) {
    switch (raw) {
      case 'present':
        return AttendanceStatus.present;
      case 'absent':
        return AttendanceStatus.absent;
      case 'noWork':
        return AttendanceStatus.noWork;
      case 'notApplicable':
        return AttendanceStatus.notApplicable;
      default:
        return AttendanceStatus.notRecorded;
    }
  }

  String _attendanceStatusToStr(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return 'present';
      case AttendanceStatus.absent:
        return 'absent';
      case AttendanceStatus.noWork:
        return 'noWork';
      case AttendanceStatus.notApplicable:
        return 'notApplicable';
      case AttendanceStatus.notRecorded:
        return 'notRecorded';
    }
  }

  SyncStatus _parseSyncStatus(String raw) => SyncStatus.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => SyncStatus.pending,
      );

  domain_rec.DailyRecord _mapRecord(DailyRecord r) => domain_rec.DailyRecord(
        id: r.id,
        workDate: r.workDate,
        status: _parseRecordStatus(r.status),
        totalBags: r.totalBags,
        grandTotalPaise: r.grandTotalPaise,
        presentCount: r.presentCount,
        finalizedAt: r.finalizedAt,
        notes: r.notes,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        version: r.version,
        isDeleted: r.isDeleted,
        syncStatus: _parseSyncStatus(r.syncStatus),
      );

  domain_work.DailyWorkEntry _mapWorkEntry(DailyWorkEntry e) =>
      domain_work.DailyWorkEntry(
        id: e.id,
        dailyRecordId: e.dailyRecordId,
        workDate: e.workDate,
        rateCardId: e.rateCardId,
        workTypeNameSnapshot: e.workTypeNameSnapshot,
        ratePaiseSnapshot: e.ratePaiseSnapshot,
        bagCount: e.bagCount,
        lineTotalPaise: e.lineTotalPaise,
        remarks: e.remarks,
        createdAt: e.createdAt,
        updatedAt: e.updatedAt,
        version: e.version,
        isDeleted: e.isDeleted,
        syncStatus: _parseSyncStatus(e.syncStatus),
      );

  domain_att.DailyAttendance _mapAttendance(DailyAttendance a) =>
      domain_att.DailyAttendance(
        id: a.id,
        dailyRecordId: a.dailyRecordId,
        workerId: a.workerId,
        workDate: a.workDate,
        status: _parseAttendanceStatus(a.status),
        earnedWagePaise: a.earnedWagePaise,
        isRemainderRecipient: a.isRemainderRecipient,
        createdAt: a.createdAt,
        updatedAt: a.updatedAt,
        version: a.version,
        isDeleted: a.isDeleted,
        syncStatus: _parseSyncStatus(a.syncStatus),
      );

  @override
  Future<domain_rec.DailyRecord> getOrCreateDailyRecord(String workDate) async {
    final existing = await getDailyRecord(workDate);
    if (existing != null) return existing;

    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.into(_db.dailyRecords).insert(
          DailyRecordsCompanion.insert(
            id: id,
            workDate: workDate,
            status: const Value('draft'),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    final created = await getDailyRecord(workDate);
    return created!;
  }

  @override
  Future<domain_rec.DailyRecord?> getDailyRecord(String workDate) async {
    final row = await (_db.select(_db.dailyRecords)
          ..where((t) => t.workDate.equals(workDate) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    return row != null ? _mapRecord(row) : null;
  }

  @override
  Future<List<domain_rec.DailyRecord>> getDailyRecordsInRange(
    String fromDate,
    String toDate,
  ) async {
    final rows = await (_db.select(_db.dailyRecords)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.workDate.isBiggerOrEqualValue(fromDate) &
                t.workDate.isSmallerOrEqualValue(toDate),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.workDate)]))
        .get();
    return rows.map(_mapRecord).toList();
  }

  void _guardEditable(domain_rec.DailyRecord record, String? overrideReason) {
    if (record.status == DailyRecordStatus.settled) {
      throw const DailyRecordSettledException(
        'This date is Settled and permanently locked. Record a post-settlement adjustment instead.',
      );
    }
    if (record.status == DailyRecordStatus.finalized) {
      if (overrideReason == null || overrideReason.trim().isEmpty) {
        throw const DailyRecordFinalizedException(
          'This date is Finalized. Modifying it requires explicit confirmation and a reason.',
        );
      }
    }
  }

  /// Recomputes totals and redistributes wages across all Present workers
  /// inside the active transaction.
  Future<void> _recalculateAndDistributeDay(String workDate) async {
    final recordRow = await (_db.select(_db.dailyRecords)
          ..where((t) => t.workDate.equals(workDate) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (recordRow == null) return;

    final entries = await (_db.select(_db.dailyWorkEntries)
          ..where((t) => t.workDate.equals(workDate) & t.isDeleted.equals(false)))
        .get();

    var totalBags = 0;
    var grandTotalPaise = 0;
    for (final e in entries) {
      totalBags += e.bagCount;
      grandTotalPaise += e.lineTotalPaise;
    }

    final attRows = await (_db.select(_db.dailyAttendances)
          ..where((t) => t.workDate.equals(workDate) & t.isDeleted.equals(false)))
        .get();

    final allWorkers = await _workerRepo.getAll();
    final workerById = {for (final w in allWorkers) w.id: w};

    final presentWorkers = <domain_worker.Worker>[];
    for (final att in attRows) {
      if (att.status == 'present') {
        final w = workerById[att.workerId];
        if (w != null) presentWorkers.add(w);
      }
    }

    final entryIds = entries.map((e) => e.id).toList();
    final crewRows = entryIds.isEmpty
        ? <DailyWorkEntryWorker>[]
        : await (_db.select(_db.dailyWorkEntryWorkers)
              ..where(
                (t) =>
                    t.workEntryId.isIn(entryIds) & t.isDeleted.equals(false),
              ))
            .get();

    final crewByEntry = <String, Set<String>>{};
    for (final c in crewRows) {
      crewByEntry.putIfAbsent(c.workEntryId, () => {}).add(c.workerId);
    }

    final distribution = _wageCalculator.distributeEntriesWithCrews(
      entries: entries
          .map(
            (e) => (
              id: e.id,
              workTypeName: e.workTypeNameSnapshot,
              lineTotalPaise: e.lineTotalPaise,
            ),
          )
          .toList(),
      crewByEntry: crewByEntry,
      presentWorkers: presentWorkers,
    );

    final now = DateTime.now();
    for (final att in attRows) {
      final share = distribution[att.workerId];
      final newWage = share?.wagePaise ?? 0;
      final newRem = share?.isRemainderRecipient ?? false;
      if (att.earnedWagePaise != newWage || att.isRemainderRecipient != newRem) {
        await (_db.update(_db.dailyAttendances)..where((t) => t.id.equals(att.id)))
            .write(
          DailyAttendancesCompanion(
            earnedWagePaise: Value(newWage),
            isRemainderRecipient: Value(newRem),
            updatedAt: Value(now),
            version: Value(att.version + 1),
            syncStatus: const Value('pending'),
          ),
        );
      }
    }

    await (_db.update(_db.dailyRecords)
          ..where((t) => t.id.equals(recordRow.id)))
        .write(
      DailyRecordsCompanion(
        totalBags: Value(totalBags),
        grandTotalPaise: Value(grandTotalPaise),
        presentCount: Value(presentWorkers.length),
        updatedAt: Value(now),
        version: Value(recordRow.version + 1),
        syncStatus: const Value('pending'),
      ),
    );
  }

  @override
  Future<List<domain_work.DailyWorkEntry>> getWorkEntriesForDate(
    String workDate,
  ) async {
    final rows = await (_db.select(_db.dailyWorkEntries)
          ..where((t) => t.workDate.equals(workDate) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return rows.map(_mapWorkEntry).toList();
  }

  @override
  Future<void> addWorkEntry({
    required String workDate,
    required String rateCardId,
    required int bagCount,
    String? remarks,
    String? overrideReason,
  }) async {
    final rateCard = await _rateCardRepo.getById(rateCardId, workDate: workDate);
    if (rateCard == null || rateCard.isArchived) {
      throw const ValidationException('Selected work type not found.');
    }
    final lineTotal = _wageCalculator.calculateLineTotalPaise(
      bagCount: bagCount,
      ratePaise: rateCard.ratePaise,
    );

    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(workDate);
      _guardEditable(record, overrideReason);

      final id = _uuid.v4();
      final now = DateTime.now();
      await _db.into(_db.dailyWorkEntries).insert(
            DailyWorkEntriesCompanion.insert(
              id: id,
              dailyRecordId: record.id,
              workDate: workDate,
              rateCardId: rateCard.id,
              workTypeNameSnapshot: rateCard.name,
              ratePaiseSnapshot: rateCard.ratePaise,
              bagCount: bagCount,
              lineTotalPaise: lineTotal,
              remarks: Value(remarks?.trim()),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      await _recalculateAndDistributeDay(workDate);

      if (record.status == DailyRecordStatus.finalized) {
        await _audit.logAction(
          entityType: 'DailyWorkEntry',
          entityId: id,
          targetDate: workDate,
          actionType: 'EDIT_FINALIZED_ADD_WORK',
          newValueJson: jsonEncode({
            'workType': rateCard.name,
            'bagCount': bagCount,
            'ratePaise': rateCard.ratePaise,
          }),
          reason: overrideReason!.trim(),
        );
      }
    });
  }

  @override
  Future<void> updateWorkEntry({
    required String entryId,
    required String rateCardId,
    required int bagCount,
    int? ratePaiseOverride,
    String? remarks,
    String? overrideReason,
  }) async {
    final existing = await (_db.select(_db.dailyWorkEntries)
          ..where((t) => t.id.equals(entryId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) {
      throw const ValidationException('Work entry not found.');
    }

    final workTypeChanged = rateCardId != existing.rateCardId;
    late final String appliedRateCardId;
    late final String appliedWorkTypeName;
    late final int appliedRatePaise;

    if (workTypeChanged) {
      final rateCard = await _rateCardRepo.getById(rateCardId, workDate: existing.workDate);
      if (rateCard == null || rateCard.isArchived) {
        throw const ValidationException('Selected work type not found.');
      }
      appliedRateCardId = rateCard.id;
      appliedWorkTypeName = rateCard.name;
      appliedRatePaise = ratePaiseOverride ?? rateCard.ratePaise;
    } else {
      // Preserve historical rate snapshot when only bag count or remarks change.
      appliedRateCardId = existing.rateCardId;
      appliedWorkTypeName = existing.workTypeNameSnapshot;
      appliedRatePaise = ratePaiseOverride ?? existing.ratePaiseSnapshot;
    }

    final lineTotal = _wageCalculator.calculateLineTotalPaise(
      bagCount: bagCount,
      ratePaise: appliedRatePaise,
    );

    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(existing.workDate);
      _guardEditable(record, overrideReason);

      await (_db.update(_db.dailyWorkEntries)
            ..where((t) => t.id.equals(entryId)))
          .write(
        DailyWorkEntriesCompanion(
          rateCardId: Value(appliedRateCardId),
          workTypeNameSnapshot: Value(appliedWorkTypeName),
          ratePaiseSnapshot: Value(appliedRatePaise),
          bagCount: Value(bagCount),
          lineTotalPaise: Value(lineTotal),
          remarks: Value(remarks?.trim()),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );

      await _recalculateAndDistributeDay(existing.workDate);

      if (record.status == DailyRecordStatus.finalized) {
        await _audit.logAction(
          entityType: 'DailyWorkEntry',
          entityId: entryId,
          targetDate: existing.workDate,
          actionType: 'EDIT_FINALIZED_UPDATE_WORK',
          oldValueJson: jsonEncode({
            'workType': existing.workTypeNameSnapshot,
            'bagCount': existing.bagCount,
            'ratePaise': existing.ratePaiseSnapshot,
          }),
          newValueJson: jsonEncode({
            'workType': appliedWorkTypeName,
            'bagCount': bagCount,
            'ratePaise': appliedRatePaise,
          }),
          reason: overrideReason!.trim(),
        );
      }
    });
  }

  @override
  Future<void> deleteWorkEntry({
    required String entryId,
    String? overrideReason,
  }) async {
    final existing = await (_db.select(_db.dailyWorkEntries)
          ..where((t) => t.id.equals(entryId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) return;

    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(existing.workDate);
      _guardEditable(record, overrideReason);

      await (_db.update(_db.dailyWorkEntries)
            ..where((t) => t.id.equals(entryId)))
          .write(
        DailyWorkEntriesCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );

      await _recalculateAndDistributeDay(existing.workDate);

      if (record.status == DailyRecordStatus.finalized) {
        await _audit.logAction(
          entityType: 'DailyWorkEntry',
          entityId: entryId,
          targetDate: existing.workDate,
          actionType: 'EDIT_FINALIZED_DELETE_WORK',
          oldValueJson: jsonEncode({
            'workType': existing.workTypeNameSnapshot,
            'bagCount': existing.bagCount,
            'lineTotalPaise': existing.lineTotalPaise,
          }),
          reason: overrideReason!.trim(),
        );
      }
    });
  }

  @override
  Future<List<domain_att.DailyAttendance>> getAttendanceForDate(
    String workDate,
  ) async {
    final rows = await (_db.select(_db.dailyAttendances)
          ..where((t) => t.workDate.equals(workDate) & t.isDeleted.equals(false)))
        .get();
    return rows.map(_mapAttendance).toList();
  }

  @override
  Future<List<domain_att.DailyAttendance>> getAttendanceInRange(
    String fromDate,
    String toDate,
  ) async {
    final rows = await (_db.select(_db.dailyAttendances)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.workDate.isBiggerOrEqualValue(fromDate) &
                t.workDate.isSmallerOrEqualValue(toDate),
          ))
        .get();
    return rows.map(_mapAttendance).toList();
  }

  @override
  Future<void> setWorkerAttendance({
    required String workDate,
    required String workerId,
    required AttendanceStatus status,
    String? overrideReason,
  }) async {
    final worker = await _workerRepo.getById(workerId);
    if (worker == null) {
      throw const ValidationException('Worker not found.');
    }
    if (worker.isOutsideEmploymentWindow(workDate) &&
        status != AttendanceStatus.notApplicable) {
      throw ValidationException(
        '${worker.name} is outside joining/leaving date on $workDate and must be Not Applicable.',
      );
    }

    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(workDate);
      _guardEditable(record, overrideReason);

      final existing = await (_db.select(_db.dailyAttendances)
            ..where(
              (t) => t.workDate.equals(workDate) & t.workerId.equals(workerId),
            ))
          .getSingleOrNull();

      final statusStr = _attendanceStatusToStr(status);
      final now = DateTime.now();

      if (existing == null) {
        await _db.into(_db.dailyAttendances).insert(
              DailyAttendancesCompanion.insert(
                id: _uuid.v4(),
                dailyRecordId: record.id,
                workerId: workerId,
                workDate: workDate,
                status: statusStr,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      } else {
        await (_db.update(_db.dailyAttendances)
              ..where((t) => t.id.equals(existing.id)))
            .write(
          DailyAttendancesCompanion(
            status: Value(statusStr),
            isDeleted: const Value(false),
            updatedAt: Value(now),
            version: Value(existing.version + 1),
            syncStatus: const Value('pending'),
          ),
        );
      }

      await _recalculateAndDistributeDay(workDate);

      if (record.status == DailyRecordStatus.finalized) {
        await _audit.logAction(
          entityType: 'DailyAttendance',
          entityId: existing?.id ?? workerId,
          targetDate: workDate,
          actionType: 'EDIT_FINALIZED_ATTENDANCE',
          oldValueJson:
              existing != null ? jsonEncode({'status': existing.status}) : null,
          newValueJson: jsonEncode({'status': statusStr, 'worker': worker.name}),
          reason: overrideReason!.trim(),
        );
      }
    });
  }

  @override
  Future<void> markAllEligiblePresent({
    required String workDate,
    String? overrideReason,
  }) async {
    final workers = await _workerRepo.getAll();
    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(workDate);
      _guardEditable(record, overrideReason);

      final existingRows = await (_db.select(_db.dailyAttendances)
            ..where((t) => t.workDate.equals(workDate)))
          .get();
      final existingByWorker = {for (final r in existingRows) r.workerId: r};
      final now = DateTime.now();

      for (final worker in workers) {
        final targetStatus = worker.isEligibleOnDate(workDate)
            ? AttendanceStatus.present
            : (worker.isOutsideEmploymentWindow(workDate)
                ? AttendanceStatus.notApplicable
                : null);
        if (targetStatus == null) continue;

        final statusStr = _attendanceStatusToStr(targetStatus);
        final existing = existingByWorker[worker.id];
        if (existing == null) {
          await _db.into(_db.dailyAttendances).insert(
                DailyAttendancesCompanion.insert(
                  id: _uuid.v4(),
                  dailyRecordId: record.id,
                  workerId: worker.id,
                  workDate: workDate,
                  status: statusStr,
                  createdAt: Value(now),
                  updatedAt: Value(now),
                ),
              );
        } else {
          await (_db.update(_db.dailyAttendances)
                ..where((t) => t.id.equals(existing.id)))
              .write(
            DailyAttendancesCompanion(
              status: Value(statusStr),
              isDeleted: const Value(false),
              updatedAt: Value(now),
              version: Value(existing.version + 1),
              syncStatus: const Value('pending'),
            ),
          );
        }
      }

      await _recalculateAndDistributeDay(workDate);

      if (record.status == DailyRecordStatus.finalized) {
        await _audit.logAction(
          entityType: 'DailyAttendance',
          entityId: record.id,
          targetDate: workDate,
          actionType: 'EDIT_FINALIZED_MARK_ALL_PRESENT',
          reason: overrideReason!.trim(),
        );
      }
    });
  }

  @override
  Future<void> finalizeDay(String workDate, {String? notes}) async {
    final workers = await _workerRepo.getAll();
    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(workDate);
      if (record.status == DailyRecordStatus.settled) {
        throw const DailyRecordSettledException(
          'This date is already Settled.',
        );
      }

      await _recalculateAndDistributeDay(workDate);
      final refreshedRecord = (await getDailyRecord(workDate))!;
      final attRows = await getAttendanceForDate(workDate);
      final attByWorker = {for (final a in attRows) a.workerId: a};

      final workerStatuses = workers.map((w) {
        final effective = _wageCalculator.resolveEffectiveStatus(
          worker: w,
          workDate: workDate,
          recordedStatus: attByWorker[w.id]?.status,
        );
        return (worker: w, effectiveStatus: effective);
      }).toList();

      _wageCalculator.validateFinalization(
        workerStatuses: workerStatuses,
        dailyGrandTotalPaise: refreshedRecord.grandTotalPaise,
      );

      final now = DateTime.now();
      await (_db.update(_db.dailyRecords)
            ..where((t) => t.id.equals(refreshedRecord.id)))
          .write(
        DailyRecordsCompanion(
          status: Value(_recordStatusToStr(DailyRecordStatus.finalized)),
          finalizedAt: Value(now.toIso8601String()),
          notes: notes != null ? Value(notes.trim()) : const Value.absent(),
          updatedAt: Value(now),
          version: Value(refreshedRecord.version + 1),
          syncStatus: const Value('pending'),
        ),
      );

      await _audit.logAction(
        entityType: 'DailyRecord',
        entityId: refreshedRecord.id,
        targetDate: workDate,
        actionType: 'FINALIZE_DAY',
        newValueJson: jsonEncode({
          'totalBags': refreshedRecord.totalBags,
          'grandTotalPaise': refreshedRecord.grandTotalPaise,
          'presentCount': refreshedRecord.presentCount,
        }),
        reason: notes?.trim().isNotEmpty == true
            ? notes!.trim()
            : 'Finalized daily record for $workDate',
      );
    });
  }

  @override
  Future<void> reopenDayToDraft(String workDate, {required String reason}) async {
    if (reason.trim().isEmpty) {
      throw const ValidationException(
        'A reason is required to reopen a finalized record.',
      );
    }
    await _db.transaction(() async {
      final record = await getDailyRecord(workDate);
      if (record == null) {
        throw const ValidationException('Daily record not found.');
      }
      if (record.status == DailyRecordStatus.settled) {
        throw const DailyRecordSettledException(
          'Settled records cannot be reopened. Use an adjustment transaction instead.',
        );
      }
      await (_db.update(_db.dailyRecords)..where((t) => t.id.equals(record.id)))
          .write(
        DailyRecordsCompanion(
          status: const Value('draft'),
          updatedAt: Value(DateTime.now()),
          version: Value(record.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'DailyRecord',
        entityId: record.id,
        targetDate: workDate,
        actionType: 'REOPEN_TO_DRAFT',
        oldValueJson: jsonEncode({'status': record.status.label}),
        newValueJson: jsonEncode({'status': 'Draft'}),
        reason: reason.trim(),
      );
    });
  }

  @override
  Future<Map<String, List<String>>> getCrewMapForDate(String workDate) async {
    final entries = await getWorkEntriesForDate(workDate);
    if (entries.isEmpty) return const {};
    final entryIds = entries.map((e) => e.id).toList();
    final rows = await (_db.select(_db.dailyWorkEntryWorkers)
          ..where(
            (t) => t.workEntryId.isIn(entryIds) & t.isDeleted.equals(false),
          ))
        .get();
    final map = <String, List<String>>{};
    for (final r in rows) {
      map.putIfAbsent(r.workEntryId, () => []).add(r.workerId);
    }
    return map;
  }

  @override
  Future<void> setCrewForEntry({
    required String entryId,
    required List<String> workerIds,
    String? overrideReason,
  }) async {
    final entry = await (_db.select(_db.dailyWorkEntries)
          ..where((t) => t.id.equals(entryId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (entry == null) {
      throw const ValidationException('Work entry not found.');
    }

    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(entry.workDate);
      _guardEditable(record, overrideReason);

      await (_db.delete(_db.dailyWorkEntryWorkers)
            ..where((t) => t.workEntryId.equals(entryId)))
          .go();

      final now = DateTime.now();
      for (final wId in workerIds.toSet()) {
        await _db.into(_db.dailyWorkEntryWorkers).insert(
              DailyWorkEntryWorkersCompanion.insert(
                id: _uuid.v4(),
                workEntryId: entryId,
                workerId: wId,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }

      await _recalculateAndDistributeDay(entry.workDate);

      if (record.status == DailyRecordStatus.finalized) {
        await _audit.logAction(
          entityType: 'DailyWorkEntry',
          entityId: entryId,
          targetDate: entry.workDate,
          actionType: 'EDIT_FINALIZED_CREW',
          newValueJson: jsonEncode({'crewCount': workerIds.length}),
          reason: overrideReason!.trim(),
        );
      }
    });
  }

  @override
  Future<void> saveDay({
    required String workDate,
    required Map<String, AttendanceStatus> attendanceByWorker,
    String? notes,
    String? overrideReason,
  }) async {
    final workers = await _workerRepo.getAll();
    await _db.transaction(() async {
      final record = await getOrCreateDailyRecord(workDate);
      _guardEditable(record, overrideReason);

      final existingRows = await (_db.select(_db.dailyAttendances)
            ..where((t) => t.workDate.equals(workDate)))
          .get();
      final existingByWorker = {for (final r in existingRows) r.workerId: r};
      final now = DateTime.now();

      for (final worker in workers) {
        final existing = existingByWorker[worker.id];
        final AttendanceStatus target;
        if (worker.isOutsideEmploymentWindow(workDate)) {
          target = AttendanceStatus.notApplicable;
        } else if (attendanceByWorker.containsKey(worker.id)) {
          target = attendanceByWorker[worker.id]!;
        } else if (existing != null && !existing.isDeleted) {
          target = _parseAttendanceStatus(existing.status);
        } else {
          target = AttendanceStatus.notRecorded;
        }

        final statusStr = _attendanceStatusToStr(target);
        if (existing == null) {
          await _db.into(_db.dailyAttendances).insert(
                DailyAttendancesCompanion.insert(
                  id: _uuid.v4(),
                  dailyRecordId: record.id,
                  workerId: worker.id,
                  workDate: workDate,
                  status: statusStr,
                  createdAt: Value(now),
                  updatedAt: Value(now),
                ),
              );
        } else if (existing.status != statusStr || existing.isDeleted) {
          await (_db.update(_db.dailyAttendances)
                ..where((t) => t.id.equals(existing.id)))
              .write(
            DailyAttendancesCompanion(
              status: Value(statusStr),
              isDeleted: const Value(false),
              updatedAt: Value(now),
              version: Value(existing.version + 1),
              syncStatus: const Value('pending'),
            ),
          );
        }
      }

      await _recalculateAndDistributeDay(workDate);
      final refreshed = (await getDailyRecord(workDate))!;
      final attRows = await getAttendanceForDate(workDate);
      final attMap = {for (final a in attRows) a.workerId: a};

      final workerStatuses = workers.map((w) {
        final effective = _wageCalculator.resolveEffectiveStatus(
          worker: w,
          workDate: workDate,
          recordedStatus: attMap[w.id]?.status,
        );
        return (worker: w, effectiveStatus: effective);
      }).toList();

      _wageCalculator.validateFinalization(
        workerStatuses: workerStatuses,
        dailyGrandTotalPaise: refreshed.grandTotalPaise,
      );

      await (_db.update(_db.dailyRecords)
            ..where((t) => t.id.equals(refreshed.id)))
          .write(
        DailyRecordsCompanion(
          status: const Value('finalized'),
          finalizedAt: Value(now.toIso8601String()),
          notes: notes != null ? Value(notes.trim()) : const Value.absent(),
          updatedAt: Value(now),
          version: Value(refreshed.version + 1),
          syncStatus: const Value('pending'),
        ),
      );

      await _audit.logAction(
        entityType: 'DailyRecord',
        entityId: refreshed.id,
        targetDate: workDate,
        actionType: record.status == DailyRecordStatus.finalized
            ? 'UPDATE_CONFIRMED_DAY'
            : 'SAVE_DAY',
        newValueJson: jsonEncode({
          'totalBags': refreshed.totalBags,
          'grandTotalPaise': refreshed.grandTotalPaise,
          'presentCount': refreshed.presentCount,
        }),
        reason: overrideReason?.trim().isNotEmpty == true
            ? overrideReason!.trim()
            : (notes?.trim().isNotEmpty == true
                ? notes!.trim()
                : 'Saved Daily Register for $workDate'),
      );
    });
  }
}
