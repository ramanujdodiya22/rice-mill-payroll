import 'package:drift/drift.dart';
import 'sync_metadata_mixin.dart';

class RateCards extends Table with SyncMetadataMixin {
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  IntColumn get ratePaise => integer()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}
