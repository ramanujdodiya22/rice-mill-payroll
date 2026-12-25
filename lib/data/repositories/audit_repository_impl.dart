import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/audit_log_entry.dart';
import '../../domain/repositories/audit_repository.dart';
import '../database/app_database.dart';

class AuditRepositoryImpl implements AuditRepository {
  final AppDatabase _db;
  static const _uuid = Uuid();

  AuditRepositoryImpl(this._db);

  @override
  Future<List<AuditLogEntry>> getRecentLogs({int limit = 200}) async {
    final rows = await (_db.select(_db.auditLogs)
          ..orderBy([(t) => OrderingTerm.desc(t.timestamp)])
          ..limit(limit))
        .get();
    return rows
        .map(
          (r) => AuditLogEntry(
            id: r.id,
            timestamp: r.timestamp,
            entityType: r.entityType,
            entityId: r.entityId,
            targetDate: r.targetDate,
            actionType: r.actionType,
            oldValueJson: r.oldValueJson,
            newValueJson: r.newValueJson,
            reason: r.reason,
          ),
        )
        .toList();
  }

  @override
  Future<void> logAction({
    required String entityType,
    required String entityId,
    String? targetDate,
    required String actionType,
    String? oldValueJson,
    String? newValueJson,
    required String reason,
  }) async {
    await _db.into(_db.auditLogs).insert(
          AuditLogsCompanion.insert(
            id: _uuid.v4(),
            timestamp: Value(DateTime.now()),
            entityType: entityType,
            entityId: entityId,
            targetDate: Value(targetDate),
            actionType: actionType,
            oldValueJson: Value(oldValueJson),
            newValueJson: Value(newValueJson),
            reason: reason,
          ),
        );
  }
}
