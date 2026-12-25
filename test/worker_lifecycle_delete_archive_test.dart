import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/errors/app_exceptions.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';

import 'test_helper.dart';

void main() {
  test('Deletes unused workers permanently, archives/restores historical workers',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(name: 'Loading rice', ratePaise: 500);
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Historical Worker',
      joiningDate: '2026-01-01',
    );

    final rate = (await env.rateCardRepo.getAll()).first;
    final historical = (await env.workerRepo.getAll()).first;

    // Record work & attendance for W-01 on Jan 5
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rate.id,
      bagCount: 100,
    );
    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {
        historical.id: AttendanceStatus.present,
      },
    );

    // Add two unused placeholder workers after Jan 5 (zero attendance/wage/payment history)
    await env.workerRepo.create(
      workerCode: 'W-02',
      name: 'Unused Worker',
      joiningDate: '2026-01-06',
    );
    await env.workerRepo.create(
      workerCode: 'W-03',
      name: 'Placeholder 3',
      joiningDate: '2026-01-06',
    );
    final workers = await env.workerRepo.getAll();
    final unused = workers[1];
    final placeholder = workers[2];

    // History map accurately identifies historical vs unused workers
    final historyMap = await env.workerRepo.getWorkersWithHistoryMap();
    expect(historyMap[historical.id], isTrue);
    expect(historyMap[unused.id], isFalse);
    expect(historyMap[placeholder.id], isFalse);

    // Permanent delete blocked for worker with history
    await expectLater(
      env.workerRepo.deleteWorkerPermanently(historical.id),
      throwsA(isA<ValidationException>()),
    );

    // Permanent delete succeeds for unused worker
    await env.workerRepo.deleteWorkerPermanently(unused.id);
    expect(await env.workerRepo.getById(unused.id), isNull);

    // Bulk delete unused placeholder (skipping historical worker safely)
    final deletedCount = await env.workerRepo.bulkDeleteUnusedWorkers([
      historical.id,
      placeholder.id,
    ]);
    expect(deletedCount, 1);
    expect(await env.workerRepo.getById(placeholder.id), isNull);

    // Archive historical worker
    await env.workerRepo.archiveWorker(historical.id);
    final archived = (await env.workerRepo.getById(historical.id))!;
    expect(archived.status, WorkerStatus.inactive);
    // Excluded from new daily attendance
    expect(archived.isEligibleOnDate('2026-01-10'), isFalse);

    // Still appears in historical payroll report (Jan 1 - Jan 6)
    final historicalPayroll = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-01',
      toDate: '2026-01-06',
    );
    expect(historicalPayroll.length, 1);
    expect(historicalPayroll.single.worker.id, historical.id);
    expect(historicalPayroll.single.grossEarningsPaise, 50000);

    // Excluded from future payroll period with zero activity (Jan 10 - Jan 20)
    final futurePayroll = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-10',
      toDate: '2026-01-20',
    );
    expect(futurePayroll, isEmpty);

    // Restore archived worker -> eligible again for new daily attendance
    await env.workerRepo.restoreWorker(historical.id);
    final restored = (await env.workerRepo.getById(historical.id))!;
    expect(restored.status, WorkerStatus.active);
    expect(restored.isEligibleOnDate('2026-01-10'), isTrue);
  });
}
