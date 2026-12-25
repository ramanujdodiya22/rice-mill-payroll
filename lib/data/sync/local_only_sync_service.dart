import '../../domain/services/sync_service.dart';
import '../database/app_database.dart';

/// Phase 1 offline-only implementation of [SyncService].
///
/// Tracks pending records locally without performing any network calls.
class LocalOnlySyncService implements SyncService {
  final AppDatabase _db;

  LocalOnlySyncService(this._db);

  @override
  bool get isSyncConfigured => false;

  @override
  Future<int> getPendingChangesCount() async {
    final counts = await Future.wait([
      (_db.select(_db.rateCards)
            ..where((t) => t.syncStatus.equals('pending')))
          .get(),
      (_db.select(_db.workers)..where((t) => t.syncStatus.equals('pending')))
          .get(),
      (_db.select(_db.dailyRecords)
            ..where((t) => t.syncStatus.equals('pending')))
          .get(),
      (_db.select(_db.dailyWorkEntries)
            ..where((t) => t.syncStatus.equals('pending')))
          .get(),
      (_db.select(_db.dailyAttendances)
            ..where((t) => t.syncStatus.equals('pending')))
          .get(),
      (_db.select(_db.workerAdjustments)
            ..where((t) => t.syncStatus.equals('pending')))
          .get(),
      (_db.select(_db.payrollSettlements)
            ..where((t) => t.syncStatus.equals('pending')))
          .get(),
    ]);
    return counts.fold<int>(0, (sum, list) => sum + list.length);
  }

  @override
  Future<SyncResult> pushPendingChanges() async {
    return const SyncResult(
      success: true,
      pushedCount: 0,
      pulledCount: 0,
      conflicts: [],
      message: 'Phase 1 runs 100% offline. Cloud sync is disabled.',
    );
  }

  @override
  Future<SyncResult> pullRemoteChanges({DateTime? since}) async {
    return const SyncResult(
      success: true,
      pushedCount: 0,
      pulledCount: 0,
      conflicts: [],
      message: 'Phase 1 runs 100% offline. Cloud sync is disabled.',
    );
  }

  @override
  Future<SyncResult> synchronize({ConflictResolver? resolver}) async {
    return const SyncResult(
      success: true,
      pushedCount: 0,
      pulledCount: 0,
      conflicts: [],
      message: 'Phase 1 runs 100% offline. Sync interface ready for Phase 2.',
    );
  }
}
