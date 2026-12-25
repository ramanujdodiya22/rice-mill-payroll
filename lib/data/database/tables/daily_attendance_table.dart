import 'package:drift/drift.dart';
import 'daily_records_table.dart';
import 'sync_metadata_mixin.dart';
import 'workers_table.dart';

class DailyAttendances extends Table with SyncMetadataMixin {
  TextColumn get dailyRecordId =>
      text().references(DailyRecords, #id, onDelete: KeyAction.restrict)();
  TextColumn get workerId =>
      text().references(Workers, #id, onDelete: KeyAction.restrict)();
  TextColumn get workDate => text()(); // YYYY-MM-DD
  TextColumn get status =>
      text()(); // present|absent|noWork|notRecorded|notApplicable
  IntColumn get earnedWagePaise => integer().withDefault(const Constant(0))();
  BoolColumn get isRemainderRecipient =>
      boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {workDate, workerId},
      ];
}
