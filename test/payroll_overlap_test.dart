import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';

import 'test_helper.dart';

void main() {
  test('Overlapping payroll date ranges never double-pay settled days', () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(name: 'Loading rice', ratePaise: 500);
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    final rate = (await env.rateCardRepo.getAll()).first;
    final worker = (await env.workerRepo.getAll()).first;

    // Day 1 (Jan 2): ₹500 (100 bags * ₹5)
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

    // Day 2 (Jan 4): ₹500
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-04',
      rateCardId: rate.id,
      bagCount: 100,
    );
    await env.dailyRepo.setWorkerAttendance(
      workDate: '2026-01-04',
      workerId: worker.id,
      status: AttendanceStatus.present,
    );
    await env.dailyRepo.finalizeDay('2026-01-04');

    // Settle Jan 1 - Jan 3 (covers Jan 2 = ₹500)
    await env.payrollRepo.recordSettlement(
      workerId: worker.id,
      periodFrom: '2026-01-01',
      periodTo: '2026-01-03',
      paidAmountPaise: 50000,
      paymentDate: '2026-01-03',
      paymentMethod: PaymentMethod.cash,
    );

    // Generate overlapping payroll Jan 1 - Jan 5
    final overlapPreview = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-01',
      toDate: '2026-01-05',
    );
    final row = overlapPreview.single;

    // Only Jan 4 (₹500) is unsettled; Jan 2 (₹500) is marked alreadySettled!
    expect(row.grossEarningsPaise, 50000);
    expect(row.alreadySettledEarningsPaise, 50000);
    expect(row.netPayablePaise, 50000);
  });
}
