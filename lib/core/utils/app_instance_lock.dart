import 'dart:io';

/// Keeps exactly one Windows app process connected to a given payroll database.
///
/// The lock is on a separate file so backup and restore can replace the SQLite
/// database safely. The OS releases the lock when the app exits or crashes.
class AppInstanceLock {
  static AppInstanceLock? _processLock;

  final RandomAccessFile _handle;
  bool _released = false;

  AppInstanceLock._(this._handle);

  /// Holds the instance lock for the lifetime of the application process.
  /// Call before opening or seeding the database.
  static Future<bool> acquireForProcess(File databaseFile) async {
    _processLock ??= await tryAcquire(databaseFile);
    return _processLock != null;
  }

  /// Returns null when another Windows process/handle already has the lock.
  /// Other I/O failures are propagated rather than allowing unsafe startup.
  static Future<AppInstanceLock?> tryAcquire(File databaseFile) async {
    final lockFile = File('${databaseFile.path}.instance.lock');
    RandomAccessFile? handle;
    try {
      handle = await lockFile.open(mode: FileMode.append);
      // Non-blocking exclusive byte-range lock, including on an empty file.
      await handle.lock(FileLock.exclusive, 0, 1);
      return AppInstanceLock._(handle);
    } on FileSystemException catch (error) {
      await handle?.close();
      final errorCode = error.osError?.errorCode;
      // Windows ERROR_SHARING_VIOLATION / ERROR_LOCK_VIOLATION.
      if (Platform.isWindows && (errorCode == 32 || errorCode == 33)) {
        return null;
      }
      rethrow;
    }
  }

  /// Used for explicit cleanup in tests. Never delete the lock file, since
  /// another process may already be opening it.
  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _handle.close();
  }
}
