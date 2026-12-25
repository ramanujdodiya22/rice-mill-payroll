import 'package:drift/drift.dart';
import 'daily_records_table.dart';
import 'rate_cards_table.dart';
import 'sync_metadata_mixin.dart';

class DailyWorkEntries extends Table with SyncMetadataMixin {
  TextColumn get dailyRecordId =>
      text().references(DailyRecords, #id, onDelete: KeyAction.restrict)();
  TextColumn get workDate => text()(); // YYYY-MM-DD
  TextColumn get rateCardId =>
      text().references(RateCards, #id, onDelete: KeyAction.restrict)();
  TextColumn get workTypeNameSnapshot => text()();
  IntColumn get ratePaiseSnapshot => integer()();
  IntColumn get bagCount => integer()();
  IntColumn get lineTotalPaise => integer()();
  TextColumn get remarks => text().nullable()();
}
