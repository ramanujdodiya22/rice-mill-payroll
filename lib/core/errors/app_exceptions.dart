/// Base exception for domain and persistence errors.
class AppException implements Exception {
  final String message;
  final String? code;

  const AppException(this.message, {this.code});

  @override
  String toString() => code != null ? '[$code] $message' : message;
}

class ValidationException extends AppException {
  const ValidationException(super.message) : super(code: 'VALIDATION_ERROR');
}

class DailyRecordFinalizedException extends AppException {
  const DailyRecordFinalizedException(super.message)
      : super(code: 'RECORD_FINALIZED');
}

class DailyRecordSettledException extends AppException {
  const DailyRecordSettledException(super.message)
      : super(code: 'RECORD_SETTLED');
}

class DuplicateEntryException extends AppException {
  const DuplicateEntryException(super.message) : super(code: 'DUPLICATE_ENTRY');
}

class DoubleApplicationException extends AppException {
  const DoubleApplicationException(super.message)
      : super(code: 'DOUBLE_APPLICATION');
}

class BackupValidationException extends AppException {
  const BackupValidationException(super.message)
      : super(code: 'BACKUP_INVALID');
}
