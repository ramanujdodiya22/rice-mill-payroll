import 'package:drift/drift.dart';
import 'sync_metadata_mixin.dart';

class DailyRecords extends Table with SyncMetadataMixin {
  TextColumn get workDate => text().unique()(); // YYYY-MM-DD
  TextColumn get status =>
      text().withDefault(const Constant('draft'))(); // draft|finalized|settled
  IntColumn get totalBags => integer().withDefault(const Constant(0))();
  IntColumn get grandTotalPaise => integer().withDefault(const Constant(0))();
  IntColumn get presentCount => integer().withDefault(const Constant(0))();
  TextColumn get finalizedAt => text().nullable()();
  TextColumn get notes => text().nullable()();
}
