import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rice_mill_payroll/domain/services/excel_import_service.dart';

void main() {
  test('ExcelImportService auto-detects workers and work rates from .xlsx',
      () async {
    final excel = Excel.createExcel();
    excel.delete('Sheet1');

    final workersSheet = excel['Workers'];
    workersSheet.appendRow([
      TextCellValue('Worker ID'),
      TextCellValue('Worker Name'),
      TextCellValue('Phone'),
    ]);
    workersSheet.appendRow([
      TextCellValue('W-101'),
      TextCellValue('Ramesh Kumar'),
      TextCellValue('9876543210'),
    ]);
    workersSheet.appendRow([
      TextCellValue(''),
      TextCellValue('Suresh Babu'),
      TextCellValue(''),
    ]);

    final ratesSheet = excel['Rates'];
    ratesSheet.appendRow([
      TextCellValue('Work Type'),
      TextCellValue('Rate / Bag'),
      TextCellValue('Description'),
    ]);
    ratesSheet.appendRow([
      TextCellValue('Unloading paddy (standard)'),
      TextCellValue('₹4.50'),
      TextCellValue('Standard truck unloading'),
    ]);
    ratesSheet.appendRow([
      TextCellValue('Loading rice'),
      TextCellValue('6'),
      TextCellValue(''),
    ]);

    final tempDir = await Directory.systemTemp.createTemp('rice_mill_import_');
    addTearDown(() => tempDir.delete(recursive: true));
    final xlsxPath = p.join(tempDir.path, 'import.xlsx');
    await File(xlsxPath).writeAsBytes(excel.encode()!);

    final result = await const ExcelImportService().parseFile(xlsxPath);

    expect(result.workers.length, 2);
    expect(result.workers[0].workerCode, 'W-101');
    expect(result.workers[0].name, 'Ramesh Kumar');
    expect(result.workers[0].phone, '9876543210');
    expect(result.workers[1].workerCode, isNull);
    expect(result.workers[1].name, 'Suresh Babu');

    expect(result.rates.length, 2);
    expect(result.rates[0].name, 'Unloading paddy (standard)');
    expect(result.rates[0].ratePaise, 450);
    expect(result.rates[1].name, 'Loading rice');
    expect(result.rates[1].ratePaise, 600);
  });
}
