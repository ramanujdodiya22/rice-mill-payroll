import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';

import 'test_helper.dart';

void main() {
  test('Updating Master Rate Card never alters historical work entries', () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(
      name: 'Unloading paddy (standard)',
      ratePaise: 450,
    );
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

    // Update rate from ₹4.50 (450 paise) to ₹6.00 (600 paise)
    await env.rateCardRepo.update(
      id: rate.id,
      name: rate.name,
      ratePaise: 600,
      effectiveDate: '2026-01-06',
      sortOrder: rate.sortOrder,
    );

    // Historical entry must still have 450 paise & 45000 paise total
    final entries = await env.dailyRepo.getWorkEntriesForDate('2026-01-05');
    expect(entries.single.ratePaiseSnapshot, 450);
    expect(entries.single.lineTotalPaise, 45000);

    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-04', rateCardId: rate.id, bagCount: 2,
    );
    expect((await env.dailyRepo.getWorkEntriesForDate('2026-01-04')).single.lineTotalPaise, 900);

    // New entry on 2026-01-06 uses the updated 600 paise rate
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-06',
      rateCardId: rate.id,
      bagCount: 100,
    );
    final newEntries = await env.dailyRepo.getWorkEntriesForDate('2026-01-06');
    expect(newEntries.single.ratePaiseSnapshot, 600);
    expect(newEntries.single.lineTotalPaise, 60000);
    await env.rateCardRepo.setArchived(rate.id, true);
    expect(await env.rateCardRepo.getAll(), isEmpty);
    expect((await env.dailyRepo.getWorkEntriesForDate('2026-01-05')).single.lineTotalPaise, 45000);
    await env.rateCardRepo.setArchived(rate.id, false);
    expect((await env.rateCardRepo.getAll(workDate: '2026-01-06')).single.ratePaise, 600);
  });
}
