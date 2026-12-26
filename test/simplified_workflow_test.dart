import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rice_mill_payroll/core/errors/app_exceptions.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';
import 'package:rice_mill_payroll/domain/export/export_service.dart';

import 'test_helper.dart';

double _numericExcelValue(CellValue? v) {
  if (v is DoubleCellValue) return v.value;
  if (v is IntCellValue) return v.value.toDouble();
  fail('Expected numeric cell value, got $v');
}

void main() {
  test('Prevents payroll settlement when unconfirmed Draft day exists',
      () async {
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

    // Day is still Draft (not saved via Save Day / finalizeDay) -> must block!
    await expectLater(
      env.payrollRepo.recordSettlement(
        workerId: worker.id,
        periodFrom: '2026-01-01',
        periodTo: '2026-01-10',
        paidAmountPaise: 50000,
        paymentDate: '2026-01-10',
        paymentMethod: PaymentMethod.cash,
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('saveDay, per-job crew override, bulk pay, and Excel matrix export',
      () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);

    await env.rateCardRepo.create(
      name: 'Unloading paddy',
      ratePaise: 500,
      sortOrder: 1,
    );
    await env.rateCardRepo.create(
      name: 'Loading rice',
      ratePaise: 1000,
      sortOrder: 2,
    );
    await env.workerRepo.create(
      workerCode: 'W-01',
      name: 'Worker 1',
      joiningDate: '2026-01-01',
    );
    await env.workerRepo.create(
      workerCode: 'W-02',
      name: 'Worker 2',
      joiningDate: '2026-01-01',
    );

    final rates = await env.rateCardRepo.getAll();
    final workers = await env.workerRepo.getAll();
    final w1 = workers[0];
    final w2 = workers[1];

    // Entry 1: 100 * ₹5 = ₹500 (50000 paise) -> split between both present workers
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rates[0].id,
      bagCount: 100,
    );
    // Entry 2: 50 * ₹10 = ₹500 (50000 paise) -> assigned ONLY to Worker 1
    await env.dailyRepo.addWorkEntry(
      workDate: '2026-01-05',
      rateCardId: rates[1].id,
      bagCount: 50,
    );
    final entries = await env.dailyRepo.getWorkEntriesForDate('2026-01-05');
    final loadingEntry =
        entries.firstWhere((e) => e.workTypeNameSnapshot == 'Loading rice');
    await env.dailyRepo.setCrewForEntry(
      entryId: loadingEntry.id,
      workerIds: [w1.id],
    );

    await env.dailyRepo.saveDay(
      workDate: '2026-01-05',
      attendanceByWorker: {
        w1.id: AttendanceStatus.present,
        w2.id: AttendanceStatus.present,
      },
    );

    // W-01 should earn ₹250 + ₹500 = ₹750 (75000 paise); W-02 earns ₹250 (25000 paise)
    final preview = await env.payrollRepo.generatePayrollPreview(
      fromDate: '2026-01-05',
      toDate: '2026-01-06',
    );
    expect(preview[0].netPayablePaise, 75000);
    expect(preview[1].netPayablePaise, 25000);

    // Export consolidated Excel matrix (Workers as rows, Dates as columns)
    final tempDir = await Directory.systemTemp.createTemp('rice_mill_excel_');
    addTearDown(() => tempDir.delete(recursive: true));
    final xlsxPath = p.join(tempDir.path, 'register.xlsx');

    await const ExportService().exportMasterRegisterToExcel(
      filePath: xlsxPath,
      millName: 'Test Mill',
      rows: preview,
      fromDate: '2026-01-05',
      toDate: '2026-01-06',
    );

    final bytes = await File(xlsxPath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final sheet = excel['Master Payroll Register'];
    // Header row is index 1 (empty row is omitted by excel package): Worker ID, Worker Name, 05/01/2026, 06/01/2026, ...
    expect(sheet.rows[1][2]?.value.toString(), '05/01/2026');
    expect(sheet.rows[1][3]?.value.toString(), '06/01/2026');
    expect(_numericExcelValue(sheet.rows[2][2]?.value), 750.0);
    expect(_numericExcelValue(sheet.rows[3][2]?.value), 250.0);

    // Bulk pay both workers
    final settlements = await env.payrollRepo.recordBulkSettlement(
      workerIds: [w1.id, w2.id],
      periodFrom: '2026-01-05',
      periodTo: '2026-01-06',
      paymentDate: '2026-01-06',
      paymentMethod: PaymentMethod.cash,
    );
    expect(settlements.length, 2);
  });
}
