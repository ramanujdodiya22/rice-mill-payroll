import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/database/seed/seed_data_service.dart';
import '../../data/repositories/adjustment_repository_impl.dart';
import '../../data/repositories/audit_repository_impl.dart';
import '../../data/repositories/backup_repository_impl.dart';
import '../../data/repositories/daily_operations_repository_impl.dart';
import '../../data/repositories/payroll_repository_impl.dart';
import '../../data/repositories/rate_card_repository_impl.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../../data/repositories/worker_repository_impl.dart';
import '../../data/sync/local_only_sync_service.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/export/export_service.dart';
import '../../domain/services/excel_import_service.dart';
import '../../domain/repositories/adjustment_repository.dart';
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/backup_repository.dart';
import '../../domain/repositories/daily_operations_repository.dart';
import '../../domain/repositories/payroll_repository.dart';
import '../../domain/repositories/rate_card_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/worker_repository.dart';
import '../../domain/services/sync_service.dart';
import '../../domain/services/update_checker_service.dart';
import '../../core/utils/date_utils.dart';

/// Coordinates unsaved-change confirmation when switching tabs or exiting the app.
class UnsavedGuardCoordinator {
  bool Function()? hasUnsavedChanges;
  Future<bool> Function()? confirmLeave;

  Future<bool> canLeaveCurrentScreen() async {
    if (hasUnsavedChanges?.call() != true) return true;
    if (confirmLeave == null) return true;
    return confirmLeave!();
  }
}

final unsavedGuardProvider = Provider<UnsavedGuardCoordinator>((ref) {
  return UnsavedGuardCoordinator();
});

/// Holds the active [AppDatabase] instance so backup/restore can swap it safely.
class DatabaseHolder {
  AppDatabase _db;
  final Future<AppDatabase> Function() _openDatabase;

  DatabaseHolder(this._db, {Future<AppDatabase> Function()? openDatabase})
      : _openDatabase = openDatabase ?? AppDatabase.openProduction;

  AppDatabase get db => _db;

  Future<void> reopen() async {
    _db = await _openDatabase();
  }
}

final databaseHolderProvider = Provider<DatabaseHolder>((ref) {
  throw UnimplementedError('Must be overridden in ProviderScope');
});

/// All DB-backed providers depend on this connection, not just the mutable
/// holder. Invalidate it after reopening to replace closed DB references.
final activeDatabaseProvider = Provider<AppDatabase>((ref) {
  return ref.watch(databaseHolderProvider).db;
});

final auditRepositoryProvider = Provider<AuditRepository>((ref) {
  return AuditRepositoryImpl(ref.watch(activeDatabaseProvider));
});

final rateCardRepositoryProvider = Provider<RateCardRepository>((ref) {
  return RateCardRepositoryImpl(
    ref.watch(activeDatabaseProvider),
    ref.watch(auditRepositoryProvider),
  );
});

final workerRepositoryProvider = Provider<WorkerRepository>((ref) {
  return WorkerRepositoryImpl(
    ref.watch(activeDatabaseProvider),
    ref.watch(auditRepositoryProvider),
  );
});

final dailyOperationsRepositoryProvider =
    Provider<DailyOperationsRepository>((ref) {
  return DailyOperationsRepositoryImpl(
    ref.watch(activeDatabaseProvider),
    ref.watch(rateCardRepositoryProvider),
    ref.watch(workerRepositoryProvider),
    ref.watch(auditRepositoryProvider),
  );
});

final adjustmentRepositoryProvider = Provider<AdjustmentRepository>((ref) {
  return AdjustmentRepositoryImpl(
    ref.watch(activeDatabaseProvider),
    ref.watch(auditRepositoryProvider),
  );
});

final payrollRepositoryProvider = Provider<PayrollRepository>((ref) {
  return PayrollRepositoryImpl(
    ref.watch(activeDatabaseProvider),
    ref.watch(workerRepositoryProvider),
    ref.watch(dailyOperationsRepositoryProvider),
    ref.watch(adjustmentRepositoryProvider),
    ref.watch(auditRepositoryProvider),
  );
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final db = ref.watch(activeDatabaseProvider);
  return SettingsRepositoryImpl(
    db,
    ref.watch(auditRepositoryProvider),
    SeedDataService(db),
  );
});

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  final holder = ref.watch(databaseHolderProvider);
  return BackupRepositoryImpl(
    getDb: () => holder.db,
    reopenDb: holder.reopen,
    settingsRepo: ref.watch(settingsRepositoryProvider),
    audit: ref.watch(auditRepositoryProvider),
  );
});

final syncServiceProvider = Provider<SyncService>((ref) {
  return LocalOnlySyncService(ref.watch(activeDatabaseProvider));
});

final exportServiceProvider = Provider<ExportService>((ref) {
  return const ExportService();
});

final excelImportServiceProvider = Provider<ExcelImportService>((ref) {
  return const ExcelImportService();
});

final updateCheckerServiceProvider = Provider<UpdateCheckerService>((ref) {
  return UpdateCheckerService();
});

// UI State Providers
final selectedNavIndexProvider = StateProvider<int>((ref) => 0);
final selectedWorkDateProvider =
    StateProvider<String>((ref) => AppDateUtils.todayIso());

/// Incrementing this counter triggers dependent screens to refresh cleanly.
final dataRefreshTickProvider = StateProvider<int>((ref) => 0);

void triggerDataRefresh(WidgetRef ref) {
  ref.read(dataRefreshTickProvider.notifier).state++;
}

final appSettingsProvider = FutureProvider<AppSettings>((ref) async {
  ref.watch(dataRefreshTickProvider);
  return ref.watch(settingsRepositoryProvider).getSettings();
});
