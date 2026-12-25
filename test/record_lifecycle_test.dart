import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/errors/app_exceptions.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';

import 'test_helper.dart';

void main() {
  test('Draft -> Finalized -> Settled transitions and edit guards', () async {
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

    // Finalize
    await env.dailyRepo.finalizeDay('2026-01-05');
    final finalizedRec = await env.dailyRepo.getDailyRecord('2026-01-05');
    expect(finalizedRec!.status, DailyRecordStatus.finalized);

    // Editing Finalized without reason is blocked
    await expectLater(
      env.dailyRepo.addWorkEntry(
        workDate: '2026-01-05',
        rateCardId: rate.id,
        bagCount: 10,
      ),
      throwsA(isA<DailyRecordFinalizedException>()),
    );

    // Editing Finalized WITH reason succeeds and writes audit log
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rate.id,
      bagCount: 10,
      overrideReason: 'Late night truck arrived',
    );

    // Settle the day
    await env.payrollRepo.recordSettlement(
      workerId: worker.id,
      periodFrom: '2026-01-05',
      periodTo: '2026-01-05',
      paidAmountPaise: 55000,
      paymentDate: '2026-01-05',
      paymentMethod: PaymentMethod.cash,
    );

    final settledRec = await env.dailyRepo.getDailyRecord('2026-01-05');
    expect(settledRec!.status, DailyRecordStatus.settled);

    // Direct edits to Settled day are permanently blocked even with a reason
    await expectLater(
      env.dailyRepo.addWorkEntry(
        workDate: '2026-01-05',
        rateCardId: rate.id,
        bagCount: 10,
        overrideReason: 'Trying to edit settled day',
      ),
      throwsA(isA<DailyRecordSettledException>()),
    );
  });
}
