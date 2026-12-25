/// Abstract Phase 2 synchronization & conflict-resolution contract.
///
/// Phase 1 runs 100% offline using [LocalOnlySyncService]. Phase 2 (Android +
/// Windows cloud/LAN sync) will implement this interface without modifying
/// domain or UI layers.

enum ConflictResolutionStrategy {
  serverWins,
  clientWins,
  highestVersionWins,
  manualReview,
}

class SyncConflict {
  final String tableName;
  final String recordId;
  final int localVersion;
  final int remoteVersion;
  final Map<String, dynamic> localPayload;
  final Map<String, dynamic> remotePayload;

  const SyncConflict({
    required this.tableName,
    required this.recordId,
    required this.localVersion,
    required this.remoteVersion,
    required this.localPayload,
    required this.remotePayload,
  });
}

class SyncResult {
  final bool success;
  final int pushedCount;
  final int pulledCount;
  final List<SyncConflict> conflicts;
  final String message;

  const SyncResult({
    required this.success,
    required this.pushedCount,
    required this.pulledCount,
    required this.conflicts,
    required this.message,
  });
}

abstract class ConflictResolver {
  Future<Map<String, dynamic>> resolveConflict(
    SyncConflict conflict, {
    ConflictResolutionStrategy strategy =
        ConflictResolutionStrategy.highestVersionWins,
  });
}

abstract class SyncService {
  bool get isSyncConfigured;
  Future<int> getPendingChangesCount();
  Future<SyncResult> pushPendingChanges();
  Future<SyncResult> pullRemoteChanges({DateTime? since});
  Future<SyncResult> synchronize({ConflictResolver? resolver});
}
