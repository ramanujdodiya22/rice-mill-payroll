import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';

import 'test_helper.dart';

void main() {
  test('Partial payment carries forward unpaid balance into next cycle',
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

    // Day 1: ₹1000
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-02',
      rateCardId: rate.id,
      bagCount: 100,
    );
    await env.dailyRepo.setWorkerAttendance(
      workDate: '2026-01-02',
      workerId: worker.id,
      status: AttendanceStatus.present,
    );
    await env.dailyRepo.finalizeDay('2026-01-02');

    // Pay ₹600 partially (₹400 remains due)
    final s1 = await env.payrollRepo.recordSettlement(
      workerId: worker.id,
      periodFrom: '2026-01-01',
      periodTo: '2026-01-05',
      paidAmountPaise: 60000,
      paymentDate: '2026-01-05',
      paymentMethod: PaymentMethod.cash,
    );
    expect(s1.status, SettlementStatus.partiallyPaid);
    expect(s1.balanceDuePaise, 40000);

    // Day 2 (Jan 7): ₹500
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-07',
      rateCardId: rate.id,
      bagCount: 50,
    );
    await env.dailyRepo.setWorkerAttendance(
      workDate: '2026-01-07',
      workerId: worker.id,
      status: AttendanceStatus.present,
    );

    // Next cycle Jan 6 - Jan 10: ₹500 new + ₹400 carry-forward = ₹900 net payable
    final nextPreview = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-06',
      toDate: '2026-01-10',
    );
    expect(nextPreview.single.grossEarningsPaise, 50000);
    expect(nextPreview.single.priorCarryForwardPaise, 40000);
    expect(nextPreview.single.netPayablePaise, 90000);
  });
}
