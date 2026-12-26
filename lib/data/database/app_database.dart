import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/app_constants.dart';
import 'tables/app_settings_table.dart';
import 'tables/audit_logs_table.dart';
import 'tables/daily_attendance_table.dart';
import 'tables/daily_records_table.dart';
import 'tables/daily_work_entries_table.dart';
import 'tables/daily_work_entry_workers_table.dart';
import 'tables/payroll_settlements_table.dart';
import 'tables/rate_cards_table.dart';
import 'tables/settlement_adjustment_links_table.dart';
import 'tables/settlement_wage_links_table.dart';
import 'tables/worker_adjustments_table.dart';
import 'tables/workers_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    RateCards,
    RateChanges,
    Workers,
    DailyRecords,
    DailyWorkEntries,
    DailyWorkEntryWorkers,
    DailyAttendances,
    WorkerAdjustments,
    PayrollSettlements,
    SettlementWageLinks,
    SettlementAdjustmentLinks,
    AuditLogs,
    AppSettingsTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  factory AppDatabase.forTesting() {
    return AppDatabase(NativeDatabase.memory());
  }

  static Future<File> resolveDatabaseFile() async {
    final appSupportDir = await getApplicationSupportDirectory();
    if (!await appSupportDir.exists()) {
      await appSupportDir.create(recursive: true);
    }
    return File(p.join(appSupportDir.path, AppConstants.databaseFileName));
  }

  static Future<AppDatabase> openProduction() async {
    final dbFile = await resolveDatabaseFile();
    return AppDatabase(NativeDatabase.createInBackground(dbFile));
  }

  @override
  int get schemaVersion => AppConstants.databaseSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await into(appSettingsTable).insertOnConflictUpdate(
            const AppSettingsTableCompanion(
              id: Value(1),
              millName: Value('Sri Lakshmi Rice Mill'),
              currencySymbol: Value('₹'),
              autoDailyBackupEnabled: Value(true),
              hasSampleData: Value(true),
            ),
          );
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 3) await m.createTable(rateChanges);
          if (from < 2) {
            await m.createTable(dailyWorkEntryWorkers);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
