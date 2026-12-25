import '../entities/app_settings.dart';

abstract class SettingsRepository {
  Future<AppSettings> getSettings();
  Future<void> updateSettings({
    String? millName,
    String? currencySymbol,
    String? backupDirectoryPath,
    bool? autoDailyBackupEnabled,
    String? lastAutoBackupDate,
    bool? hasSampleData,
  });
  Future<void> clearSampleDataAndStartFresh();
  Future<void> ensureSeededIfEmpty();
}
