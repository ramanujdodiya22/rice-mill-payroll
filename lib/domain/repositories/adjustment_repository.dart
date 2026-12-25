import '../entities/enums.dart';
import '../entities/worker_adjustment.dart';

abstract class AdjustmentRepository {
  Future<List<WorkerAdjustment>> getForWorker(String workerId);
  Future<List<WorkerAdjustment>> getAllInRange(String fromDate, String toDate);
  Future<List<WorkerAdjustment>> getUnsettledUpTo(String toDate);
  Future<void> createAdjustment({
    required String workerId,
    required String adjustmentDate,
    required AdjustmentType type,
    required int amountPaise,
    String? remarks,
  });
  Future<void> deleteAdjustment({
    required String adjustmentId,
    required String reason,
  });
}
