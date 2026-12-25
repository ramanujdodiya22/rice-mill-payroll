import 'package:rice_mill_payroll/data/database/app_database.dart';
import 'package:rice_mill_payroll/data/repositories/adjustment_repository_impl.dart';
import 'package:rice_mill_payroll/data/repositories/audit_repository_impl.dart';
import 'package:rice_mill_payroll/data/repositories/daily_operations_repository_impl.dart';
import 'package:rice_mill_payroll/data/repositories/payroll_repository_impl.dart';
import 'package:rice_mill_payroll/data/repositories/rate_card_repository_impl.dart';
import 'package:rice_mill_payroll/data/repositories/worker_repository_impl.dart';

class TestEnv {
  final AppDatabase db;
  final AuditRepositoryImpl auditRepo;
  final RateCardRepositoryImpl rateCardRepo;
  final WorkerRepositoryImpl workerRepo;
  final DailyOperationsRepositoryImpl dailyRepo;
  final AdjustmentRepositoryImpl adjustmentRepo;
  final PayrollRepositoryImpl payrollRepo;

  TestEnv._({
    required this.db,
    required this.auditRepo,
    required this.rateCardRepo,
    required this.workerRepo,
    required this.dailyRepo,
    required this.adjustmentRepo,
    required this.payrollRepo,
  });

  factory TestEnv.create() {
    final db = AppDatabase.forTesting();
    final auditRepo = AuditRepositoryImpl(db);
    final rateCardRepo = RateCardRepositoryImpl(db, auditRepo);
    final workerRepo = WorkerRepositoryImpl(db, auditRepo);
    final dailyRepo = DailyOperationsRepositoryImpl(
      db,
      rateCardRepo,
      workerRepo,
      auditRepo,
    );
    final adjustmentRepo = AdjustmentRepositoryImpl(db, auditRepo);
    final payrollRepo = PayrollRepositoryImpl(
      db,
      workerRepo,
      dailyRepo,
      adjustmentRepo,
      auditRepo,
    );
    return TestEnv._(
      db: db,
      auditRepo: auditRepo,
      rateCardRepo: rateCardRepo,
      workerRepo: workerRepo,
      dailyRepo: dailyRepo,
      adjustmentRepo: adjustmentRepo,
      payrollRepo: payrollRepo,
    );
  }

  Future<void> dispose() => db.close();
}
