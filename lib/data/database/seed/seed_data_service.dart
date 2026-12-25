import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/utils/date_utils.dart';
import '../app_database.dart';

/// Seeds realistic initial data (5 Rate Cards, 36 Workers, and 6 days of sample
/// work, attendance, advances, and partial settlements) and supports one-click
/// clearing for production startup.
class SeedDataService {
  final AppDatabase _db;
  static const _uuid = Uuid();

  SeedDataService(this._db);

  Future<void> seedIfDatabaseEmpty() async {
    final existingWorkers = await _db.select(_db.workers).get();
    final existingRates = await _db.select(_db.rateCards).get();
    if (existingWorkers.isNotEmpty || existingRates.isNotEmpty) {
      return;
    }

    await _db.transaction(() async {
      final now = DateTime.now();
      final joiningIso = AppDateUtils.toIsoDate(
        DateTime(now.year, now.month, now.day - 45),
      );

      // 1. Master Rate Card (5 default editable categories)
      final rateDefinitions = [
        (
          name: 'Unloading paddy (standard)',
          desc: 'Standard truck/tractor paddy unloading',
          paise: 450, // ₹4.50 / bag
          order: 1,
        ),
        (
          name: 'Unloading paddy directly into the paddy cleaner',
          desc: 'Direct hopper feeding into cleaner unit',
          paise: 550, // ₹5.50 / bag
          order: 2,
        ),
        (
          name: 'Stacking/unloading above 5 bags height',
          desc: 'Medium-height godown stacking (>5 bags)',
          paise: 600, // ₹6.00 / bag
          order: 3,
        ),
        (
          name: 'Stacking/unloading above 15 bags height',
          desc: 'High-stack godown work (>15 bags)',
          paise: 850, // ₹8.50 / bag
          order: 4,
        ),
        (
          name: 'Loading rice',
          desc: 'Finished rice bag loading into dispatch trucks',
          paise: 500, // ₹5.00 / bag
          order: 5,
        ),
      ];

      final rateIds = <String>[];
      for (final r in rateDefinitions) {
        final id = _uuid.v4();
        rateIds.add(id);
        await _db.into(_db.rateCards).insert(
              RateCardsCompanion.insert(
                id: id,
                name: r.name,
                description: Value(r.desc),
                ratePaise: r.paise,
                sortOrder: Value(r.order),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }

      // 2. 36 Editable Workers (W-01 to W-36)
      final workerIds = <String>[];
      for (var i = 1; i <= 36; i++) {
        final id = _uuid.v4();
        workerIds.add(id);
        final code = 'W-${i.toString().padLeft(2, '0')}';
        await _db.into(_db.workers).insert(
              WorkersCompanion.insert(
                id: id,
                workerCode: code,
                name: 'Worker $i',
                joiningDate: joiningIso,
                status: const Value('active'),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }

      // 3. 6 Days of realistic sample operations (days -6 to -1)
      // Days -6, -5, -4: Settled
      // Days -3, -2: Finalized
      // Day -1: Draft (with some work + attendance)
      final settlementId = _uuid.v4();
      final settledAttIdsForWorker1 = <(String attId, int wage, String drId)>[];

      for (var offset = 6; offset >= 1; offset--) {
        final dateIso = AppDateUtils.toIsoDate(
          DateTime(now.year, now.month, now.day - offset),
        );
        final drId = _uuid.v4();
        final status = offset >= 4
            ? 'settled'
            : (offset >= 2 ? 'finalized' : 'draft');

        // Work entries for the day
        final workSpecs = <(int rateIdx, int bags, String remark)>[
          (0, 320 + offset * 15, 'Truck AP-09-${1010 + offset}'),
          (4, 180 + offset * 10, 'Dispatch Lot #${20 + offset}'),
          if (offset % 2 == 0) (2, 110, 'Godown Bay 2'),
        ];

        var totalBags = 0;
        var grandTotalPaise = 0;
        for (final spec in workSpecs) {
          final rateDef = rateDefinitions[spec.$1];
          final lineTotal = spec.$2 * rateDef.paise;
          totalBags += spec.$2;
          grandTotalPaise += lineTotal;
          await _db.into(_db.dailyWorkEntries).insert(
                DailyWorkEntriesCompanion.insert(
                  id: _uuid.v4(),
                  dailyRecordId: drId,
                  workDate: dateIso,
                  rateCardId: rateIds[spec.$1],
                  workTypeNameSnapshot: rateDef.name,
                  ratePaiseSnapshot: rateDef.paise,
                  bagCount: spec.$2,
                  lineTotalPaise: lineTotal,
                  remarks: Value(spec.$3),
                  createdAt: Value(now),
                  updatedAt: Value(now),
                ),
              );
        }

        // Attendance: 26 Present, 10 Absent (or No Work on offset==3 for last 2)
        const presentCount = 26;
        final baseShare = grandTotalPaise ~/ presentCount;
        final remainder = grandTotalPaise % presentCount;

        await _db.into(_db.dailyRecords).insert(
              DailyRecordsCompanion.insert(
                id: drId,
                workDate: dateIso,
                status: Value(status),
                totalBags: Value(totalBags),
                grandTotalPaise: Value(grandTotalPaise),
                presentCount: const Value(presentCount),
                finalizedAt: Value(
                  status != 'draft' ? now.toIso8601String() : null,
                ),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );

        for (var wIdx = 0; wIdx < workerIds.length; wIdx++) {
          final isPresent = wIdx < presentCount;
          final attStatus = isPresent
              ? 'present'
              : (offset == 3 && wIdx >= 34 ? 'noWork' : 'absent');
          final getsRem = isPresent && wIdx < remainder;
          final wage = isPresent ? baseShare + (getsRem ? 1 : 0) : 0;
          final attId = _uuid.v4();

          await _db.into(_db.dailyAttendances).insert(
                DailyAttendancesCompanion.insert(
                  id: attId,
                  dailyRecordId: drId,
                  workerId: workerIds[wIdx],
                  workDate: dateIso,
                  status: attStatus,
                  earnedWagePaise: Value(wage),
                  isRemainderRecipient: Value(getsRem),
                  createdAt: Value(now),
                  updatedAt: Value(now),
                ),
              );

          if (status == 'settled' && wIdx == 0 && isPresent) {
            settledAttIdsForWorker1.add((attId, wage, drId));
          }
        }
      }

      // Sample advance & bonus
      final advDate = AppDateUtils.toIsoDate(
        DateTime(now.year, now.month, now.day - 5),
      );
      await _db.into(_db.workerAdjustments).insert(
            WorkerAdjustmentsCompanion.insert(
              id: _uuid.v4(),
              workerId: workerIds[1],
              adjustmentDate: advDate,
              type: 'advance',
              amountPaise: 50000, // ₹500.00
              remarks: const Value('Mid-week cash advance'),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await _db.into(_db.workerAdjustments).insert(
            WorkerAdjustmentsCompanion.insert(
              id: _uuid.v4(),
              workerId: workerIds[2],
              adjustmentDate: advDate,
              type: 'bonus',
              amountPaise: 15000, // ₹150.00
              remarks: const Value('Night shift unloading incentive'),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      // Sample partial settlement for Worker 1 covering days -6..-4
      if (settledAttIdsForWorker1.isNotEmpty) {
        final gross = settledAttIdsForWorker1.fold<int>(0, (s, e) => s + e.$2);
        final paid = (gross ~/ 2);
        final balance = gross - paid;
        final fromIso = AppDateUtils.toIsoDate(
          DateTime(now.year, now.month, now.day - 6),
        );
        final toIso = AppDateUtils.toIsoDate(
          DateTime(now.year, now.month, now.day - 4),
        );

        await _db.into(_db.payrollSettlements).insert(
              PayrollSettlementsCompanion.insert(
                id: settlementId,
                workerId: workerIds[0],
                periodFrom: fromIso,
                periodTo: toIso,
                grossEarningsPaise: gross,
                adjustmentsNetPaise: 0,
                priorCarryForwardPaise: const Value(0),
                netPayablePaise: gross,
                paidAmountPaise: paid,
                balanceDuePaise: balance,
                status: 'partiallyPaid',
                paymentDate: toIso,
                paymentMethod: 'cash',
                remarks: const Value('Sample partial payment'),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );

        for (final item in settledAttIdsForWorker1) {
          await _db.into(_db.settlementWageLinks).insert(
                SettlementWageLinksCompanion.insert(
                  id: _uuid.v4(),
                  settlementId: settlementId,
                  dailyAttendanceId: item.$1,
                  settledWagePaise: item.$2,
                  createdAt: Value(now),
                  updatedAt: Value(now),
                ),
              );
        }
      }

      await (_db.update(_db.appSettingsTable)..where((t) => t.id.equals(1)))
          .write(const AppSettingsTableCompanion(hasSampleData: Value(true)));
    });
  }

  /// Removes all transactional sample data while keeping the Master Rate Card
  /// and Worker Roster intact so the mill can start production immediately.
  Future<void> clearAllOperationalDataAndKeepDefaults() async {
    await _db.transaction(() async {
      await _db.delete(_db.settlementAdjustmentLinks).go();
      await _db.delete(_db.settlementWageLinks).go();
      await _db.delete(_db.payrollSettlements).go();
      await _db.delete(_db.workerAdjustments).go();
      await _db.delete(_db.dailyAttendances).go();
      await _db.delete(_db.dailyWorkEntries).go();
      await _db.delete(_db.dailyRecords).go();
      await _db.delete(_db.auditLogs).go();

      await (_db.update(_db.appSettingsTable)..where((t) => t.id.equals(1)))
          .write(const AppSettingsTableCompanion(hasSampleData: Value(false)));
    });
  }
}
