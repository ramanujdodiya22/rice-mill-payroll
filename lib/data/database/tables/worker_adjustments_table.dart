import 'package:drift/drift.dart';
import 'sync_metadata_mixin.dart';
import 'workers_table.dart';

class WorkerAdjustments extends Table with SyncMetadataMixin {
  TextColumn get workerId =>
      text().references(Workers, #id, onDelete: KeyAction.restrict)();
  TextColumn get adjustmentDate => text()(); // YYYY-MM-DD
  TextColumn get type => text()(); // advance|deduction|bonus|allowance
  IntColumn get amountPaise => integer()();
  TextColumn get remarks => text().nullable()();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  TextColumn get settledInSettlementId => text().nullable()();
}
