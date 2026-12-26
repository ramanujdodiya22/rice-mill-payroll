import 'dart:io';

import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rice_mill_payroll/core/errors/app_exceptions.dart';
import 'package:rice_mill_payroll/data/database/app_database.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';
import 'package:rice_mill_payroll/domain/export/export_service.dart';
import 'package:rice_mill_payroll/domain/services/wage_calculator.dart';
import 'package:rice_mill_payroll/presentation/providers/app_providers.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import 'test_helper.dart';

double _numericExcelValue(CellValue? v) {
  if (v is DoubleCellValue) return v.value;
  if (v is IntCellValue) return v.value.toDouble();
  fail('Expected numeric cell value, got $v');
}

void main() {
  test('1. Editing bag count preserves historical rate snapshot', () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(
      name: 'Unloading paddy',
      ratePaise: 450,
      sortOrder: 1,
    );
    await env.rateCardRepo.create(
      name: 'Loading rice',
      ratePaise: 700,
      sortOrder: 2,
    );
    final rates = await env.rateCardRepo.getAll();
    final unloading = rates[0];
    final loading = rates[1];

    // Add entry at ₹4.50 (450 paise)
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: unloading.id,
      bagCount: 100,
    );
    var entries = await env.dailyRepo.getWorkEntriesForDate('2026-01-05');
    expect(entries.single.ratePaiseSnapshot, 450);

    // Update Master Rate Card to ₹6.00 (600 paise)
    await env.rateCardRepo.update(
      id: unloading.id,
      name: unloading.name,
      ratePaise: 600,
      sortOrder: unloading.sortOrder,
    );

    // Edit ONLY bag count (same work type) -> must keep 450 paise snapshot!
    await env.dailyRepo.updateWorkEntry(
      entryId: entries.single.id,
      rateCardId: unloading.id,
      bagCount: 120,
    );
    entries = await env.dailyRepo.getWorkEntriesForDate('2026-01-05');
    expect(entries.single.ratePaiseSnapshot, 450);
    expect(entries.single.lineTotalPaise, 54000);

    // Explicitly changing work type to Loading rice applies the new rate (700)
    await env.dailyRepo.updateWorkEntry(
      entryId: entries.single.id,
      rateCardId: loading.id,
      bagCount: 120,
    );
    entries = await env.dailyRepo.getWorkEntriesForDate('2026-01-05');
    expect(entries.single.ratePaiseSnapshot, 700);
    expect(entries.single.lineTotalPaise, 84000);
  });

  test('2. Assigned crew with 0 present workers throws ValidationException',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(name: 'Loading rice', ratePaise: 500);
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    await env.workerRepo.create(
      workerCode: 'W-02',
      name: 'Worker 2',
      joiningDate: '2026-01-01',
    );
    final rate = (await env.rateCardRepo.getAll()).first;
    final workers = await env.workerRepo.getAll();

    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rate.id,
      bagCount: 100,
    );
    final entry = (await env.dailyRepo.getWorkEntriesForDate('2026-01-05')).first;
    await env.dailyRepo.setCrewForEntry(
      entryId: entry.id,
      workerIds: [workers[0].id],
    );

    // Mark W-01 Absent and W-02 Present -> must NOT silently give wages to W-02!
    await expectLater(
      env.dailyRepo.saveDay(
        workDate: '2026-01-05',
        attendanceByWorker: {
          workers[0].id: AttendanceStatus.absent,
          workers[1].id: AttendanceStatus.present,
        },
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('4. Modifying an already confirmed day via saveDay requires confirmation',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(name: 'Loading rice', ratePaise: 500);
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    final rate = (await env.rateCardRepo.getAll()).first;
    final worker = (await env.workerRepo.getAll()).first;

    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rate.id,
      bagCount: 100,
    );
    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {worker.id: AttendanceStatus.present},
    );

    // Re-saving an already confirmed day without overrideReason is blocked
    await expectLater(
      env.dailyRepo.saveDay(
        workDate: '2026-01-05',
        attendanceByWorker: {worker.id: AttendanceStatus.present},
      ),
      throwsA(isA<DailyRecordFinalizedException>()),
    );

    // Re-saving WITH confirmation reason succeeds
    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {worker.id: AttendanceStatus.present},
      overrideReason: 'Operator confirmed update',
    );
  });

  test('5. Preserves No Work, Not Recorded, and Not Applicable states on re-save',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(name: 'Loading rice', ratePaise: 500);
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    await env.workerRepo.create(
      workerCode: 'W-02',
      name: 'Worker 2',
      joiningDate: '2026-01-01',
    );
    await env.workerRepo.create(
      workerCode: 'W-03',
      name: 'Worker 3',
      joiningDate: '2026-01-10', // Not Applicable on Jan 5
    );
    final rate = (await env.rateCardRepo.getAll()).first;
    final workers = await env.workerRepo.getAll();

    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rate.id,
      bagCount: 100,
    );
    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {
        workers[0].id: AttendanceStatus.present,
        workers[1].id: AttendanceStatus.noWork,
      },
    );

    // Reopen and re-save omitting W-02 and W-03 from map -> must preserve No Work & Not Applicable!
    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {
        workers[0].id: AttendanceStatus.present,
      },
      overrideReason: 'Confirmed update',
    );

    final att = await env.dailyRepo.getAttendanceForDate('2026-01-05');
    final byId = {for (final a in att) a.workerId: a};
    expect(byId[workers[0].id]!.status, AttendanceStatus.present);
    expect(byId[workers[1].id]!.status, AttendanceStatus.noWork);
    expect(byId[workers[1].id]!.earnedWagePaise, 0);
    expect(byId[workers[2].id]!.status, AttendanceStatus.notApplicable);
    expect(byId[workers[2].id]!.earnedWagePaise, 0);
  });

  test('6 & 7. Numeric Excel cells and accurate crew-split wage preview',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(
      name: 'Unloading',
      ratePaise: 500,
      sortOrder: 1,
    );
    await env.rateCardRepo.create(
      name: 'Special',
      ratePaise: 1000,
      sortOrder: 2,
    );
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    await env.workerRepo.create(
      workerCode: 'W-02',
      name: 'Worker 2',
      joiningDate: '2026-01-01',
    );
    final rates = await env.rateCardRepo.getAll();
    final workers = await env.workerRepo.getAll();

    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rates[0].id,
      bagCount: 100, // ₹500 split 2 ways = ₹250 each
    );
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rates[1].id,
      bagCount: 50, // ₹500 only W-01
    );
    final entries = await env.dailyRepo.getWorkEntriesForDate('2026-01-05');
    final special =
        entries.firstWhere((e) => e.workTypeNameSnapshot == 'Special');
    await env.dailyRepo.setCrewForEntry(
      entryId: special.id,
      workerIds: [workers[0].id],
    );

    // Pure preview matches exact DB calculation
    final previewMap = const WageCalculator().distributeEntriesWithCrews(
      entries: entries
          .map(
            (e) => (
              id: e.id,
              workTypeName: e.workTypeNameSnapshot,
              lineTotalPaise: e.lineTotalPaise,
            ),
          )
          .toList(),
      crewByEntry: {
        special.id: {workers[0].id},
      },
      presentWorkers: workers,
    );
    expect(previewMap[workers[0].id]!.wagePaise, 75000);
    expect(previewMap[workers[1].id]!.wagePaise, 25000);

    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {
        workers[0].id: AttendanceStatus.present,
        workers[1].id: AttendanceStatus.present,
      },
    );

    final payroll = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-05',
      toDate: '2026-01-05',
    );
    final tempDir = await Directory.systemTemp.createTemp('rice_mill_num_');
    addTearDown(() => tempDir.delete(recursive: true));
    final path = p.join(tempDir.path, 'num.xlsx');

    await const ExportService().exportMasterRegisterToExcel(
      filePath: path,
      millName: 'Test Mill',
      rows: payroll,
      fromDate: '2026-01-05',
      toDate: '2026-01-05',
    );

    final excel = Excel.decodeBytes(await File(path).readAsBytes());
    final sheet = excel['Master Payroll Register'];
    expect(sheet.rows[0][0]?.value.toString(), contains('05/01/2026 to 05/01/2026'));
    // Worker/date grid, followed by only the required accounting summaries.
    expect(
      sheet.rows[1].map((cell) => cell?.value.toString()).toList(),
      [
        'Worker ID',
        'Worker Name',
        '05/01/2026',
        'Total Earnings',
        'Advances',
        'Payable Amount',
        'Payment Status',
      ],
    );
    expect(_numericExcelValue(sheet.rows[2][2]?.value), 750.0);
    expect(_numericExcelValue(sheet.rows[2][3]?.value), 750.0);
    expect(_numericExcelValue(sheet.rows[2][5]?.value), 750.0);
    expect(_numericExcelValue(sheet.rows[3][2]?.value), 250.0);

    // Verify persisted borders, not just the in-memory style before export.
    for (final row in sheet.rows.skip(1)) {
      for (final cell in row) {
        final style = cell?.cellStyle;
        expect(style, isNotNull);
        expect(style!.leftBorder.borderStyle, BorderStyle.Thin);
        expect(style.rightBorder.borderStyle, BorderStyle.Thin);
        expect(style.topBorder.borderStyle, BorderStyle.Thin);
        expect(style.bottomBorder.borderStyle, BorderStyle.Thin);
      }
    }
    expect(sheet.rows[1][0]?.cellStyle?.isBold, isTrue);
    expect(sheet.rows[2][2]?.cellStyle?.numberFormat.formatCode, '#,##0.00');
  });

  test('3. UnsavedGuardCoordinator blocks leave when dirty and allows when clean',
      () async {
    final guard = UnsavedGuardCoordinator();
    var isDirty = true;
    var prompted = false;
    guard.hasUnsavedChanges = () => isDirty;
    guard.confirmLeave = () async {
      prompted = true;
      return false;
    };

    expect(await guard.canLeaveCurrentScreen(), isFalse);
    expect(prompted, isTrue);

    isDirty = false;
    prompted = false;
    expect(await guard.canLeaveCurrentScreen(), isTrue);
    expect(prompted, isFalse);
  });

  test('9. Database migration from v1 to v2 preserves all historical records',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('rice_mill_v1_');
    addTearDown(() => tempDir.delete(recursive: true));
    final dbPath = p.join(tempDir.path, 'legacy_v1.sqlite');

    // Create a genuine v1 SQLite database on disk (schemaVersion = 1, NO daily_work_entry_workers)
    final raw = raw_sqlite.sqlite3.open(dbPath);
    raw.execute('''
      PRAGMA user_version = 1;
      CREATE TABLE rate_cards (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        name TEXT NOT NULL,
        description TEXT,
        rate_paise INTEGER NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE workers (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        worker_code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        phone TEXT,
        joining_date TEXT NOT NULL,
        leaving_date TEXT,
        status TEXT NOT NULL DEFAULT 'active'
      );
      CREATE TABLE daily_records (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        work_date TEXT NOT NULL UNIQUE,
        status TEXT NOT NULL DEFAULT 'draft',
        total_bags INTEGER NOT NULL DEFAULT 0,
        grand_total_paise INTEGER NOT NULL DEFAULT 0,
        present_count INTEGER NOT NULL DEFAULT 0,
        finalized_at TEXT,
        notes TEXT
      );
      CREATE TABLE daily_work_entries (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        daily_record_id TEXT NOT NULL REFERENCES daily_records(id),
        work_date TEXT NOT NULL,
        rate_card_id TEXT NOT NULL REFERENCES rate_cards(id),
        work_type_name_snapshot TEXT NOT NULL,
        rate_paise_snapshot INTEGER NOT NULL,
        bag_count INTEGER NOT NULL,
        line_total_paise INTEGER NOT NULL,
        remarks TEXT
      );
      CREATE TABLE daily_attendances (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        daily_record_id TEXT NOT NULL REFERENCES daily_records(id),
        worker_id TEXT NOT NULL REFERENCES workers(id),
        work_date TEXT NOT NULL,
        status TEXT NOT NULL,
        earned_wage_paise INTEGER NOT NULL DEFAULT 0,
        is_remainder_recipient INTEGER NOT NULL DEFAULT 0,
        UNIQUE(work_date, worker_id)
      );
      CREATE TABLE worker_adjustments (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        worker_id TEXT NOT NULL REFERENCES workers(id),
        adjustment_date TEXT NOT NULL,
        type TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        remarks TEXT,
        is_settled INTEGER NOT NULL DEFAULT 0,
        settled_in_settlement_id TEXT
      );
      CREATE TABLE payroll_settlements (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        worker_id TEXT NOT NULL REFERENCES workers(id),
        period_from TEXT NOT NULL,
        period_to TEXT NOT NULL,
        gross_earnings_paise INTEGER NOT NULL,
        adjustments_net_paise INTEGER NOT NULL,
        prior_carry_forward_paise INTEGER NOT NULL DEFAULT 0,
        net_payable_paise INTEGER NOT NULL,
        paid_amount_paise INTEGER NOT NULL,
        balance_due_paise INTEGER NOT NULL,
        status TEXT NOT NULL,
        payment_date TEXT NOT NULL,
        payment_method TEXT NOT NULL,
        remarks TEXT
      );
      CREATE TABLE settlement_wage_links (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        settlement_id TEXT NOT NULL REFERENCES payroll_settlements(id),
        daily_attendance_id TEXT NOT NULL UNIQUE REFERENCES daily_attendances(id),
        settled_wage_paise INTEGER NOT NULL
      );
      CREATE TABLE settlement_adjustment_links (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        version INTEGER NOT NULL DEFAULT 1,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        settlement_id TEXT NOT NULL REFERENCES payroll_settlements(id),
        adjustment_id TEXT NOT NULL UNIQUE REFERENCES worker_adjustments(id),
        applied_amount_paise INTEGER NOT NULL
      );
      CREATE TABLE audit_logs (
        id TEXT PRIMARY KEY NOT NULL,
        timestamp INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        target_date TEXT,
        action_type TEXT NOT NULL,
        old_value_json TEXT,
        new_value_json TEXT,
        reason TEXT NOT NULL
      );
      CREATE TABLE app_settings_table (
        id INTEGER PRIMARY KEY NOT NULL DEFAULT 1,
        mill_name TEXT NOT NULL DEFAULT 'Legacy Rice Mill',
        currency_symbol TEXT NOT NULL DEFAULT '₹',
        backup_directory_path TEXT,
        auto_daily_backup_enabled INTEGER NOT NULL DEFAULT 1,
        last_auto_backup_date TEXT,
        has_sample_data INTEGER NOT NULL DEFAULT 0
      );

      INSERT INTO app_settings_table (id, mill_name, has_sample_data)
        VALUES (1, 'Legacy Rice Mill', 0);
      INSERT INTO rate_cards (id, name, rate_paise)
        VALUES ('rc-1', 'Unloading paddy', 450);
      INSERT INTO workers (id, worker_code, name, joining_date)
        VALUES ('w-1', 'W-01', 'Legacy Worker', '2026-01-01');
      INSERT INTO daily_records (id, work_date, status, total_bags, grand_total_paise, present_count)
        VALUES ('dr-1', '2026-01-05', 'settled', 100, 45000, 1);
      INSERT INTO daily_work_entries (id, daily_record_id, work_date, rate_card_id, work_type_name_snapshot, rate_paise_snapshot, bag_count, line_total_paise)
        VALUES ('dwe-1', 'dr-1', '2026-01-05', 'rc-1', 'Unloading paddy', 450, 100, 45000);
      INSERT INTO daily_attendances (id, daily_record_id, worker_id, work_date, status, earned_wage_paise)
        VALUES ('da-1', 'dr-1', 'w-1', '2026-01-05', 'present', 45000);
      INSERT INTO payroll_settlements (id, worker_id, period_from, period_to, gross_earnings_paise, adjustments_net_paise, prior_carry_forward_paise, net_payable_paise, paid_amount_paise, balance_due_paise, status, payment_date, payment_method)
        VALUES ('ps-1', 'w-1', '2026-01-01', '2026-01-05', 45000, 0, 0, 45000, 45000, 0, 'paid', '2026-01-05', 'cash');
      INSERT INTO settlement_wage_links (id, settlement_id, daily_attendance_id, settled_wage_paise)
        VALUES ('swl-1', 'ps-1', 'da-1', 45000);
    ''');
    raw.dispose();

    // Open with AppDatabase (schemaVersion = 2) -> triggers v1->v2 migration
    final upgradedDb = AppDatabase(NativeDatabase(File(dbPath)));
    addTearDown(upgradedDb.close);

    final settings = await upgradedDb.select(upgradedDb.appSettingsTable).getSingle();
    expect(settings.millName, 'Legacy Rice Mill');

    final workers = await upgradedDb.select(upgradedDb.workers).get();
    expect(workers.single.name, 'Legacy Worker');

    final entries = await upgradedDb.select(upgradedDb.dailyWorkEntries).get();
    expect(entries.single.lineTotalPaise, 45000);

    final settlements = await upgradedDb.select(upgradedDb.payrollSettlements).get();
    expect(settlements.single.paidAmountPaise, 45000);

    // Verify new v2 table exists and is queryable
    final crewRows =
        await upgradedDb.select(upgradedDb.dailyWorkEntryWorkers).get();
    expect(crewRows, isEmpty);

    // Verify user_version upgraded to 3
    final ver = await upgradedDb.customSelect('PRAGMA user_version;').getSingle();
    expect(ver.data.values.first, 3);
  });
}
