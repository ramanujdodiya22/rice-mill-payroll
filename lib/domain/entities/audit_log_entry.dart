class AuditLogEntry {
  final String id;
  final DateTime timestamp;
  final String entityType;
  final String entityId;
  final String? targetDate;
  final String actionType;
  final String? oldValueJson;
  final String? newValueJson;
  final String reason;

  const AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.entityType,
    required this.entityId,
    this.targetDate,
    required this.actionType,
    this.oldValueJson,
    this.newValueJson,
    required this.reason,
  });
}
