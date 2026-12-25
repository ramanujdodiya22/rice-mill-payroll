class BackupValidationResult {
  final bool isValid;
  final String? errorMessage;
  final int? schemaVersion;
  final int? workerCount;
  final int? dailyRecordCount;

  const BackupValidationResult({
    required this.isValid,
    this.errorMessage,
    this.schemaVersion,
    this.workerCount,
    this.dailyRecordCount,
  });
}

abstract class BackupRepository {
  Future<String> createBackup({String? targetDirectory});
  Future<void> runAutoDailyBackupIfDue();
  Future<BackupValidationResult> validateBackupFile(String filePath);
  Future<String> restoreFromBackup(String backupFilePath);
}
