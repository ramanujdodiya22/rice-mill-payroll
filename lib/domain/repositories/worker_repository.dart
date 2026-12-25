import '../entities/enums.dart';
import '../entities/worker.dart';

abstract class WorkerRepository {
  Future<List<Worker>> getAll({bool activeOnly = false});
  Future<Worker?> getById(String id);
  Future<void> create({
    required String workerCode,
    required String name,
    String? phone,
    required String joiningDate,
    String? leavingDate,
    WorkerStatus status = WorkerStatus.active,
  });
  Future<void> update({
    required String id,
    required String workerCode,
    required String name,
    String? phone,
    required String joiningDate,
    String? leavingDate,
    required WorkerStatus status,
  });
  Future<void> setStatus(String id, WorkerStatus status, {String? leavingDate});
}
