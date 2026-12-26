import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:intl/intl.dart';
import 'presentation/screens/keyboard_settings.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_instance_lock.dart';
import 'data/database/app_database.dart';
import 'data/database/seed/seed_data_service.dart';
import 'data/repositories/audit_repository_impl.dart';
import 'data/repositories/backup_repository_impl.dart';
import 'data/repositories/settings_repository_impl.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Block duplicate Windows launches before touching payroll data.
  if (Platform.isWindows) {
    final databaseFile = await AppDatabase.resolveDatabaseFile();
    if (!await AppInstanceLock.acquireForProcess(databaseFile)) {
      exit(0);
    }
  }

  final db = await AppDatabase.openProduction();
  final holder = DatabaseHolder(db);

  // Seed default Rate Cards, 36 Workers, and sample evaluation data if empty
  final seedService = SeedDataService(db);
  await seedService.seedIfDatabaseEmpty();

  // Trigger automatic daily local backup if enabled & due
  final auditRepo = AuditRepositoryImpl(db);
  final settingsRepo = SettingsRepositoryImpl(db, auditRepo, seedService);
  final backupRepo = BackupRepositoryImpl(
    getDb: () => holder.db,
    reopenDb: holder.reopen,
    settingsRepo: settingsRepo,
    audit: auditRepo,
  );
  await backupRepo.runAutoDailyBackupIfDue();

  final shortcuts = await loadKeys();
  runApp(
    ProviderScope(
      overrides: [
        keyProvider.overrideWith((ref) => shortcuts),
        databaseHolderProvider.overrideWithValue(holder),
      ],
      child: const RiceMillPayrollApp(),
    ),
  );
}

class RiceMillPayrollApp extends StatelessWidget {
  const RiceMillPayrollApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      localizationsDelegates: const [_DateDelegate()],
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      home: const AppShell(),
    );
  }
}

class _MillDates extends DefaultMaterialLocalizations {
  @override
  String get dateHelpText => 'DD/MM/YYYY';
  @override
  String formatCompactDate(DateTime date) => DateFormat('dd/MM/yyyy').format(date);
  @override
  DateTime? parseCompactDate(String? inputString) {
    try {
      return DateFormat('dd/MM/yyyy').parseStrict(inputString?.trim() ?? '');
    } on FormatException {
      return null;
    }
  }
}

class _DateDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _DateDelegate();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(_MillDates());
  @override
  bool shouldReload(_DateDelegate old) => false;
}
