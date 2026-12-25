import 'package:drift/drift.dart';

class AppSettingsTable extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get millName =>
      text().withDefault(const Constant('Sri Lakshmi Rice Mill'))();
  TextColumn get currencySymbol => text().withDefault(const Constant('₹'))();
  TextColumn get backupDirectoryPath => text().nullable()();
  BoolColumn get autoDailyBackupEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get lastAutoBackupDate => text().nullable()();
  BoolColumn get hasSampleData =>
      boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}
