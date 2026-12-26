/// Application-wide constants for the Rice Mill Payroll System.
class AppConstants {
  AppConstants._();

  static const String appName = 'Rice Mill Payroll & Wage Manager';
  static const String appVersion = '1.1.12';
  static const int databaseSchemaVersion = 2;
  static const String databaseFileName = 'rice_mill_payroll.sqlite';

  /// Public GitHub repository used for optional manual update checks.
  static const String githubOwner = 'ramanujdodiya22';
  static const String githubRepo = 'rice-mill-payroll';
  static const String githubReleasesApiUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const String githubReleasesPageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases';
}
