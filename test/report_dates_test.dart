import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/utils/date_utils.dart';
import 'package:rice_mill_payroll/presentation/widgets/report_button.dart';

void main() {
  test('Full dates and numeric values survive report export', () async {
    final date = AppDateUtils.formatDisplay('2026-01-05');
    expect(date, '05/01/2026');
    expect(AppDateUtils.displayDates('2026-12-12 to 2026-12-26'), '12/12/2026 to 26/12/2026');
    final sections = <Section>[
      (title: 'Work', headers: ['Date', 'Amount'], rows: [<Object>[date, 100.50]]),
      (title: 'Attendance', headers: ['ID', 'Name','Attendance'], rows: [<Object>['W1','Worker','Present']]),
    ];
    final bytes = reportExcel('Register', sections);
    final sheet = Excel.decodeBytes(Uint8List.fromList(bytes))['Report'];
    expect(sheet.rows[3][0]?.value.toString(), date);
    expect(sheet.rows[3][1]?.value, isA<DoubleCellValue>());
    expect(sheet.rows.last.last?.value.toString(), 'Present');
    expect((await reportPdf('Register', sections)).length, greaterThan(500));
  });
}
