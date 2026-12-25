import 'package:drift/drift.dart';

/// Common synchronization, versioning, and soft-delete metadata for all
/// syncable tables (Phase 2 Android + Windows sync readiness).
mixin SyncMetadataMixin on Table {
  TextColumn get id => text()(); // UUID v4
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  TextColumn get syncStatus =>
      text().withDefault(const Constant('pending'))(); // pending|synced|conflict

  @override
  Set<Column> get primaryKey => {id};
}
