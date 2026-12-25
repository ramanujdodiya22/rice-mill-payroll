import 'package:drift/drift.dart';
import 'daily_attendance_table.dart';
import 'payroll_settlements_table.dart';
import 'sync_metadata_mixin.dart';

/// Prevents duplicate wage payments across overlapping payroll date ranges.
/// Each daily attendance wage record can be linked to at most ONE settlement.
class SettlementWageLinks extends Table with SyncMetadataMixin {
  TextColumn get settlementId => text().references(
        PayrollSettlements,
        #id,
        onDelete: KeyAction.restrict,
      )();
  TextColumn get dailyAttendanceId => text().references(
        DailyAttendances,
        #id,
        onDelete: KeyAction.restrict,
      )();
  IntColumn get settledWagePaise => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {dailyAttendanceId},
      ];
}
