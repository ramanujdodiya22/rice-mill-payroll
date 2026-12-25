import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';

import 'test_helper.dart';

void main() {
  test('Applies advances/bonuses/deductions and prevents double-application',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(name: 'Loading rice', ratePaise: 1000);
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    final rate = (await env.rateCardRepo.getAll()).first;
    final worker = (await env.workerRepo.getAll()).first;

    // Earnings: 100 * ₹10 = ₹1000 (100000 paise)
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rate.id,
      bagCount: 100,
    );
    await env.dailyRepo.setWorkerAttendance(
      workDate: '2026-01-05',
      workerId: worker.id,
      status: AttendanceStatus.present,
    );
    await env.dailyRepo.finalizeDay('2026-01-05');

    // Bonus ₹200, Allowance ₹100, Advance ₹350, Deduction ₹50
    // Net = 1000 + 200 + 100 - 350 - 50 = ₹900 (90000 paise)
    await env.adjustmentRepo.createAdjustment(
      workerId: worker.id,
      adjustmentDate: '2026-01-05',
      type: AdjustmentType.bonus,
      amountPaise: 20000,
    );
    await env.adjustmentRepo.createAdjustment(
      workerId: worker.id,
      adjustmentDate: '2026-01-05',
      type: AdjustmentType.allowance,
      amountPaise: 10000,
    );
    await env.adjustmentRepo.createAdjustment(
      workerId: worker.id,
      adjustmentDate: '2026-01-05',
      type: AdjustmentType.advance,
      amountPaise: 35000,
    );
    await env.adjustmentRepo.createAdjustment(
      workerId: worker.id,
      adjustmentDate: '2026-01-05',
      type: AdjustmentType.deduction,
      amountPaise: 5000,
    );

    final preview = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-01',
      toDate: '2026-01-10',
    );
    expect(preview.single.netPayablePaise, 90000);

    // Settle full ₹900
    await env.payrollRepo.recordSettlement(
      workerId: worker.id,
      periodFrom: '2026-01-01',
      periodTo: '2026-01-10',
      paidAmountPaise: 90000,
      paymentDate: '2026-01-10',
      paymentMethod: PaymentMethod.upi,
    );

    // Subsequent payroll preview must have 0 adjustments (never applied twice!)
    final nextPreview = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-01',
      toDate: '2026-01-15',
    );
    expect(nextPreview.single.advancesPaise, 0);
    expect(nextPreview.single.bonusesPaise, 0);
    expect(nextPreview.single.netPayablePaise, 0);
  });
}
