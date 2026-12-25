import 'package:drift/drift.dart';

class AuditLogs extends Table {
  TextColumn get id => text()();
  DateTimeColumn get timestamp =>
      dateTime().withDefault(currentDateAndTime)();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get targetDate => text().nullable()();
  TextColumn get actionType => text()();
  TextColumn get oldValueJson => text().nullable()();
  TextColumn get newValueJson => text().nullable()();
  TextColumn get reason => text()();

  @override
  Set<Column> get primaryKey => {id};
}
