import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exceptions.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/rate_card.dart' as domain;
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/rate_card_repository.dart';
import '../database/app_database.dart';

class RateCardRepositoryImpl implements RateCardRepository {
  final AppDatabase _db;
  final AuditRepository _audit;
  static const _uuid = Uuid();

  RateCardRepositoryImpl(this._db, this._audit);

  domain.RateCard _map(RateCard row) => domain.RateCard(
        id: row.id,
        name: row.name,
        description: row.description,
        ratePaise: row.ratePaise,
        isArchived: row.isArchived,
        sortOrder: row.sortOrder,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        version: row.version,
        isDeleted: row.isDeleted,
        syncStatus: SyncStatus.values.firstWhere(
          (e) => e.value == row.syncStatus,
          orElse: () => SyncStatus.pending,
        ),
      );

  @override
  Future<List<domain.RateCard>> getAll({bool includeArchived = false}) async {
    final query = _db.select(_db.rateCards)
      ..where((t) => t.isDeleted.equals(false));
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    query.orderBy([
      (t) => OrderingTerm.asc(t.sortOrder),
      (t) => OrderingTerm.asc(t.name),
    ]);
    final rows = await query.get();
    return rows.map(_map).toList();
  }

  @override
  Future<domain.RateCard?> getById(String id) async {
    final row = await (_db.select(_db.rateCards)
          ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    return row != null ? _map(row) : null;
  }

  @override
  Future<void> create({
    required String name,
    String? description,
    required int ratePaise,
    int sortOrder = 0,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Work type name cannot be empty.');
    }
    if (ratePaise <= 0) {
      throw const ValidationException('Rate must be greater than 0 paise.');
    }

    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.into(_db.rateCards).insert(
            RateCardsCompanion.insert(
              id: id,
              name: trimmed,
              description: Value(description?.trim()),
              ratePaise: ratePaise,
              sortOrder: Value(sortOrder),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await _audit.logAction(
        entityType: 'RateCard',
        entityId: id,
        actionType: 'CREATE',
        newValueJson: jsonEncode({'name': trimmed, 'ratePaise': ratePaise}),
        reason: 'Created rate card "$trimmed"',
      );
    });
  }

  @override
  Future<void> update({
    required String id,
    required String name,
    String? description,
    required int ratePaise,
    required int sortOrder,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Work type name cannot be empty.');
    }
    if (ratePaise <= 0) {
      throw const ValidationException('Rate must be greater than 0 paise.');
    }

    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Rate card not found.');
    }

    await _db.transaction(() async {
      await (_db.update(_db.rateCards)..where((t) => t.id.equals(id))).write(
        RateCardsCompanion(
          name: Value(trimmed),
          description: Value(description?.trim()),
          ratePaise: Value(ratePaise),
          sortOrder: Value(sortOrder),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'RateCard',
        entityId: id,
        actionType: 'UPDATE',
        oldValueJson: jsonEncode({
          'name': existing.name,
          'ratePaise': existing.ratePaise,
        }),
        newValueJson: jsonEncode({'name': trimmed, 'ratePaise': ratePaise}),
        reason: 'Updated rate card "$trimmed" (historical entries preserved)',
      );
    });
  }

  @override
  Future<void> setArchived(String id, bool isArchived) async {
    final existing = await getById(id);
    if (existing == null) {
      throw const ValidationException('Rate card not found.');
    }
    await _db.transaction(() async {
      await (_db.update(_db.rateCards)..where((t) => t.id.equals(id))).write(
        RateCardsCompanion(
          isArchived: Value(isArchived),
          updatedAt: Value(DateTime.now()),
          version: Value(existing.version + 1),
          syncStatus: const Value('pending'),
        ),
      );
      await _audit.logAction(
        entityType: 'RateCard',
        entityId: id,
        actionType: isArchived ? 'ARCHIVE' : 'UNARCHIVE',
        reason:
            '${isArchived ? 'Archived' : 'Restored'} rate card "${existing.name}"',
      );
    });
  }
}
