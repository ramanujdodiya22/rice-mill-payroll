import 'enums.dart';

class RateCard {
  final String id;
  final String name;
  final String? description;
  final int ratePaise;
  final bool isArchived;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;

  const RateCard({
    required this.id,
    required this.name,
    this.description,
    required this.ratePaise,
    required this.isArchived,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isDeleted,
    required this.syncStatus,
  });
}
