import '../entities/audit_log_entry.dart';

abstract class AuditRepository {
  Future<List<AuditLogEntry>> getRecentLogs({int limit = 200});
  Future<void> logAction({
    required String entityType,
    required String entityId,
    String? targetDate,
    required String actionType,
    String? oldValueJson,
    String? newValueJson,
    required String reason,
  });
}
