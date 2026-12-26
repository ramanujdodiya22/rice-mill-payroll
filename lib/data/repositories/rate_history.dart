import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';

class RateEvent {
  final DateTime logged;
  final int? previous;
  final int price;
  final String? effective;
  const RateEvent(this.logged, this.previous, this.price, this.effective);
}

// Read every edit, including multiple corrections with the same effective date.
Future<List<RateEvent>> rateHistory(AppDatabase db, String id) async {
  final rows = await db.customSelect(
    "SELECT * FROM audit_logs WHERE entity_type = 'RateCard' AND entity_id = ? "
    "AND action_type IN ('CREATE','UPDATE') ORDER BY timestamp DESC, rowid DESC",
    variables: [Variable.withString(id)],
  ).get();
  final events = <RateEvent>[];
  for (final row in rows) {
    final log = db.auditLogs.map(row.data);
    final after = jsonDecode(log.newValueJson ?? '{}');
    final before = jsonDecode(log.oldValueJson ?? '{}');
    final price = after['ratePaise'];
    final previous = before['ratePaise'];
    if (price is! int || previous == price) continue;
    if (log.actionType == 'UPDATE' && previous is! int) continue;
    events.add(RateEvent(log.timestamp.toLocal(), previous as int?, price,
        after['effectiveDate'] as String?));
  }
  return events;
}
