import 'package:drift/drift.dart';
import 'sync_metadata_mixin.dart';

class Workers extends Table with SyncMetadataMixin {
  TextColumn get workerCode => text().unique()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get joiningDate => text()(); // YYYY-MM-DD
  TextColumn get leavingDate => text().nullable()(); // YYYY-MM-DD
  TextColumn get status =>
      text().withDefault(const Constant('active'))(); // active|inactive
}
