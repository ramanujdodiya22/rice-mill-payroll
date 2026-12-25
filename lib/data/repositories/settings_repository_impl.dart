import 'package:drift/drift.dart';

import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../database/app_database.dart';
import '../database/seed/seed_data_service.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  final AppDatabase _db;
  final AuditRepository _audit;
  final SeedDataService _seedService;

  SettingsRepositoryImpl(this._db, this._audit, this._seedService);

  @override
  Future<AppSettings> getSettings() async {
    var row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.id.equals(1)))
        .getSingleOrNull();
    if (row == null) {
      await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
            const AppSettingsTableCompanion(id: Value(1)),
          );
      row = await (_db.select(_db.appSettingsTable)
            ..where((t) => t.id.equals(1)))
          .getSingle();
    }
    return AppSettings(
      millName: row.millName,
      currencySymbol: row.currencySymbol,
      backupDirectoryPath: row.backupDirectoryPath,
      autoDailyBackupEnabled: row.autoDailyBackupEnabled,
      lastAutoBackupDate: row.lastAutoBackupDate,
      hasSampleData: row.hasSampleData,
    );
  }

  @override
  Future<void> updateSettings({
    String? millName,
    String? currencySymbol,
    String? backupDirectoryPath,
    bool? autoDailyBackupEnabled,
    String? lastAutoBackupDate,
    bool? hasSampleData,
  }) async {
    await (_db.update(_db.appSettingsTable)..where((t) => t.id.equals(1)))
        .write(
      AppSettingsTableCompanion(
        millName: millName != null ? Value(millName) : const Value.absent(),
        currencySymbol:
            currencySymbol != null ? Value(currencySymbol) : const Value.absent(),
        backupDirectoryPath: backupDirectoryPath != null
            ? Value(backupDirectoryPath)
            : const Value.absent(),
        autoDailyBackupEnabled: autoDailyBackupEnabled != null
            ? Value(autoDailyBackupEnabled)
            : const Value.absent(),
        lastAutoBackupDate: lastAutoBackupDate != null
            ? Value(lastAutoBackupDate)
            : const Value.absent(),
        hasSampleData:
            hasSampleData != null ? Value(hasSampleData) : const Value.absent(),
      ),
    );
  }

  @override
  Future<void> clearSampleDataAndStartFresh() async {
    await _seedService.clearAllOperationalDataAndKeepDefaults();
    await _audit.logAction(
      entityType: 'System',
      entityId: 'sample_data',
      actionType: 'CLEAR_SAMPLE_DATA',
      reason: 'Cleared sample data to start fresh for production use',
    );
  }

  @override
  Future<void> ensureSeededIfEmpty() async {
    await _seedService.seedIfDatabaseEmpty();
  }
}
