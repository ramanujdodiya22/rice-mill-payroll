import 'package:drift/drift.dart';
import 'payroll_settlements_table.dart';
import 'sync_metadata_mixin.dart';
import 'worker_adjustments_table.dart';

/// Prevents double-application of any advance, deduction, bonus, or allowance.
/// Each adjustment can be linked to at most ONE settlement.
class SettlementAdjustmentLinks extends Table with SyncMetadataMixin {
  TextColumn get settlementId => text().references(
        PayrollSettlements,
        #id,
        onDelete: KeyAction.restrict,
      )();
  TextColumn get adjustmentId => text().references(
        WorkerAdjustments,
        #id,
        onDelete: KeyAction.restrict,
      )();
  IntColumn get appliedAmountPaise => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {adjustmentId},
      ];
}
