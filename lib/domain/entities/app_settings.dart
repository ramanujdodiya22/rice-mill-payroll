class AppSettings {
  final String millName;
  final String currencySymbol;
  final String? backupDirectoryPath;
  final bool autoDailyBackupEnabled;
  final String? lastAutoBackupDate; // YYYY-MM-DD
  final bool hasSampleData;

  const AppSettings({
    required this.millName,
    required this.currencySymbol,
    this.backupDirectoryPath,
    required this.autoDailyBackupEnabled,
    this.lastAutoBackupDate,
    required this.hasSampleData,
  });
}
