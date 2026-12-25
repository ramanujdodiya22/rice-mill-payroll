import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/backup_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../database/app_database.dart';

class BackupRepositoryImpl implements BackupRepository {
  final AppDatabase Function() _getDb;
  final Future<void> Function() _reopenDb;
  final SettingsRepository _settingsRepo;
  final AuditRepository _audit;

  BackupRepositoryImpl({
    required AppDatabase Function() getDb,
    required Future<void> Function() reopenDb,
    required SettingsRepository settingsRepo,
    required AuditRepository audit,
  })  : _getDb = getDb,
        _reopenDb = reopenDb,
        _settingsRepo = settingsRepo,
        _audit = audit;

  Future<Directory> _resolveBackupDir({String? overridePath}) async {
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      final dir = Directory(overridePath.trim());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }

    final settings = await _settingsRepo.getSettings();
    if (settings.backupDirectoryPath != null &&
        settings.backupDirectoryPath!.trim().isNotEmpty) {
      final dir = Directory(settings.backupDirectoryPath!.trim());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }

    final appDocs = await getApplicationDocumentsDirectory();
    final defaultDir = Directory(p.join(appDocs.path, 'RiceMillPayrollBackups'));
    if (!await defaultDir.exists()) {
      await defaultDir.create(recursive: true);
    }
    return defaultDir;
  }

  @override
  Future<String> createBackup({String? targetDirectory}) async {
    final dir = await _resolveBackupDir(overridePath: targetDirectory);
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final targetPath = p.join(dir.path, 'rice_mill_backup_$stamp.sqlite');
    final escapedPath = targetPath.replaceAll("'", "''");

    final db = _getDb();
    await db.customStatement("VACUUM INTO '$escapedPath'");

    await _audit.logAction(
      entityType: 'Backup',
      entityId: stamp,
      actionType: 'CREATE_BACKUP',
      reason: 'Created database backup at $targetPath',
    );
    return targetPath;
  }

  @override
  Future<void> runAutoDailyBackupIfDue() async {
    final settings = await _settingsRepo.getSettings();
    if (!settings.autoDailyBackupEnabled) return;

    final today = AppDateUtils.todayIso();
    if (settings.lastAutoBackupDate == today) return;

    try {
      await createBackup();
      await _settingsRepo.updateSettings(lastAutoBackupDate: today);
    } catch (_) {
      // Do not block app startup if an external/USB backup drive is temporarily disconnected.
    }
  }

  @override
  Future<BackupValidationResult> validateBackupFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return const BackupValidationResult(
        isValid: false,
        errorMessage: 'Selected backup file does not exist.',
      );
    }

    raw_sqlite.Database? tempDb;
    try {
      tempDb = raw_sqlite.sqlite3.open(
        filePath,
        mode: raw_sqlite.OpenMode.readOnly,
      );

      final integrityRows = tempDb.select('PRAGMA integrity_check;');
      if (integrityRows.isEmpty ||
          integrityRows.first.values.first.toString().toLowerCase() != 'ok') {
        return const BackupValidationResult(
          isValid: false,
          errorMessage: 'SQLite integrity_check failed. File may be corrupted.',
        );
      }

      const requiredTables = [
        'rate_cards',
        'workers',
        'daily_records',
        'daily_work_entries',
        'daily_attendances',
        'worker_adjustments',
        'payroll_settlements',
        'app_settings_table',
      ];

      final tableRows = tempDb.select(
        "SELECT name FROM sqlite_master WHERE type='table';",
      );
      final existingTables =
          tableRows.map((r) => r['name'].toString()).toSet();

      for (final req in requiredTables) {
        if (!existingTables.contains(req)) {
          return BackupValidationResult(
            isValid: false,
            errorMessage:
                'Incompatible backup file: missing required table "$req".',
          );
        }
      }

      final versionRows = tempDb.select('PRAGMA user_version;');
      final schemaVer = versionRows.isNotEmpty
          ? int.tryParse(versionRows.first.values.first.toString()) ?? 1
          : 1;
      if (schemaVer > AppConstants.databaseSchemaVersion) {
        return BackupValidationResult(
          isValid: false,
          errorMessage:
              'Backup was created by a newer app version (schema v$schemaVer). Please update the app first.',
        );
      }

      final workerCount = tempDb
          .select('SELECT COUNT(*) AS cnt FROM workers WHERE is_deleted = 0;')
          .first['cnt'] as int;
      final dailyCount = tempDb
          .select('SELECT COUNT(*) AS cnt FROM daily_records WHERE is_deleted = 0;')
          .first['cnt'] as int;

      return BackupValidationResult(
        isValid: true,
        schemaVersion: schemaVer,
        workerCount: workerCount,
        dailyRecordCount: dailyCount,
      );
    } catch (e) {
      return BackupValidationResult(
        isValid: false,
        errorMessage: 'Invalid SQLite backup file: $e',
      );
    } finally {
      tempDb?.dispose();
    }
  }

  @override
  Future<String> restoreFromBackup(String backupFilePath) async {
    final validation = await validateBackupFile(backupFilePath);
    if (!validation.isValid) {
      throw BackupValidationException(
        validation.errorMessage ?? 'Invalid backup file.',
      );
    }

    // 1. Create a mandatory pre-restore safety backup
    final appSupport = await getApplicationSupportDirectory();
    final safetyDir = p.join(appSupport.path, 'pre_restore_safety_backups');
    final safetyPath = await createBackup(targetDirectory: safetyDir);

    // 2. Close active database, overwrite database file, and reopen
    final dbFile = await AppDatabase.resolveDatabaseFile();
    await _getDb().close();

    // Remove WAL/SHM sidecar files if present
    for (final ext in ['-wal', '-shm']) {
      final sidecar = File('${dbFile.path}$ext');
      if (await sidecar.exists()) {
        await sidecar.delete();
      }
    }

    await File(backupFilePath).copy(dbFile.path);
    await _reopenDb();

    await _audit.logAction(
      entityType: 'Backup',
      entityId: p.basename(backupFilePath),
      actionType: 'RESTORE_BACKUP',
      reason:
          'Restored database from $backupFilePath (safety backup saved at $safetyPath)',
    );

    return safetyPath;
  }
}
