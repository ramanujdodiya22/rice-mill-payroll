import '../entities/enums.dart';
import '../entities/payroll_models.dart';

abstract class PayrollRepository {
  Future<List<PayrollSummaryRow>> generatePayrollPreview({
    required String fromDate,
    required String toDate,
  });

  Future<WorkerStatement> getWorkerStatement({
    required String workerId,
    required String fromDate,
    required String toDate,
  });

  Future<List<SettlementRecord>> getAllSettlements({String? workerId});

  Future<SettlementRecord> recordSettlement({
    required String workerId,
    required String periodFrom,
    required String periodTo,
    required int paidAmountPaise,
    required String paymentDate,
    required PaymentMethod paymentMethod,
    String? remarks,
  });

  Future<List<SettlementRecord>> recordBulkSettlement({
    required List<String> workerIds,
    required String periodFrom,
    required String periodTo,
    required String paymentDate,
    required PaymentMethod paymentMethod,
    String? remarks,
  });
}
