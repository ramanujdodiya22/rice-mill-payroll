import 'package:drift/drift.dart';
import 'daily_work_entries_table.dart';
import 'sync_metadata_mixin.dart';
import 'workers_table.dart';

/// Optional per-job crew override when specific workers participate in a work
/// entry (e.g., joined late, left early, or did separate jobs). When no rows
/// exist for a work entry, its total is split across all Present workers.
class DailyWorkEntryWorkers extends Table with SyncMetadataMixin {
  TextColumn get workEntryId => text().references(
        DailyWorkEntries,
        #id,
        onDelete: KeyAction.cascade,
      )();
  TextColumn get workerId =>
      text().references(Workers, #id, onDelete: KeyAction.restrict)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {workEntryId, workerId},
      ];
}
