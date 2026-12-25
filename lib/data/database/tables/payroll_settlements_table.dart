import 'package:drift/drift.dart';
import 'sync_metadata_mixin.dart';
import 'workers_table.dart';

class PayrollSettlements extends Table with SyncMetadataMixin {
  TextColumn get workerId =>
      text().references(Workers, #id, onDelete: KeyAction.restrict)();
  TextColumn get periodFrom => text()(); // YYYY-MM-DD
  TextColumn get periodTo => text()(); // YYYY-MM-DD
  IntColumn get grossEarningsPaise => integer()();
  IntColumn get adjustmentsNetPaise => integer()();
  IntColumn get priorCarryForwardPaise =>
      integer().withDefault(const Constant(0))();
  IntColumn get netPayablePaise => integer()();
  IntColumn get paidAmountPaise => integer()();
  IntColumn get balanceDuePaise => integer()();
  TextColumn get status => text()(); // unpaid|partiallyPaid|paid
  TextColumn get paymentDate => text()(); // YYYY-MM-DD
  TextColumn get paymentMethod => text()(); // cash|upi|bankTransfer|cheque|other
  TextColumn get remarks => text().nullable()();
}
