import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../entities/enums.dart';
import '../entities/payroll_models.dart';

class ExportService {
  const ExportService();

  Future<void> exportMasterRegisterToCsv({
    required String filePath,
    required List<PayrollSummaryRow> rows,
    required String fromDate,
    required String toDate,
  }) async {
    final csvRows = <List<dynamic>>[
      [
        'Worker ID',
        'Worker Name',
        'Period From',
        'Period To',
        'Present Days',
        'Absent Days',
        'No Work Days',
        'Not Recorded',
        'Unsettled Gross',
        'Already Settled',
        'Allowances',
        'Bonuses',
        'Deductions',
        'Advances',
        'Prior Carry-Forward',
        'Net Payable',
        'Paid in Range',
        'Balance Due',
        'Status',
      ],
      ...rows.map(
        (r) => [
          r.worker.workerCode,
          r.worker.name,
          AppDateUtils.formatRegister(fromDate),
          AppDateUtils.formatRegister(toDate),
          r.daysPresent,
          r.daysAbsent,
          r.daysNoWork,
          r.daysNotRecorded,
          CurrencyFormatter.paiseToDecimalString(r.grossEarningsPaise),
          CurrencyFormatter.paiseToDecimalString(r.alreadySettledEarningsPaise),
          CurrencyFormatter.paiseToDecimalString(r.allowancesPaise),
          CurrencyFormatter.paiseToDecimalString(r.bonusesPaise),
          CurrencyFormatter.paiseToDecimalString(r.deductionsPaise),
          CurrencyFormatter.paiseToDecimalString(r.advancesPaise),
          CurrencyFormatter.paiseToDecimalString(r.priorCarryForwardPaise),
          CurrencyFormatter.paiseToDecimalString(r.netPayablePaise),
          CurrencyFormatter.paiseToDecimalString(r.paidInRangePaise),
          CurrencyFormatter.paiseToDecimalString(r.balanceDuePaise),
          r.settlementStatus.label,
        ],
      ),
    ];

    final csvContent = const ListToCsvConverter().convert(csvRows);
    await File(filePath).writeAsString(csvContent);
  }

  Future<void> exportMasterRegisterToExcel({
    required String filePath,
    required String millName,
    required List<PayrollSummaryRow> rows,
    required String fromDate,
    required String toDate,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['Master Payroll Register'];
    excel.delete('Sheet1');

    final dates = AppDateUtils.enumerateDates(fromDate, toDate);
    final columnCount = dates.length + 6; // ID, name, dates, and 4 summaries.

    // Keep the title and period readable without widening the worker ID column.
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: columnCount - 1, rowIndex: 0),
      customValue: TextCellValue(
        '$millName — Master Payroll Register | Period: ${AppDateUtils.formatRegister(fromDate)} to ${AppDateUtils.formatRegister(toDate)}',
      ),
    );
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0))
        .cellStyle = CellStyle(
      bold: true,
      fontSize: 14,
      verticalAlign: VerticalAlign.Center,
    );
    sheet.setRowHeight(0, 24);

    final headerRow = sheet.maxRows;
    sheet.appendRow([
      TextCellValue('Worker ID'),
      TextCellValue('Worker Name'),
      ...dates.map((d) => TextCellValue(AppDateUtils.formatRegister(d))),
      TextCellValue('Total Earnings'),
      TextCellValue('Advances'),
      TextCellValue('Payable Amount'),
      TextCellValue('Payment Status'),
    ]);

    for (final r in rows) {
      final dayMap = {for (final d in r.dayBreakdown) d.date: d};
      final totalEarnings =
          r.grossEarningsPaise + r.alreadySettledEarningsPaise;

      sheet.appendRow([
        TextCellValue(r.worker.workerCode),
        TextCellValue(r.worker.name),
        ...dates.map((d) {
          final cell = dayMap[d];
          if (cell == null) return TextCellValue('-');
          switch (cell.status) {
            case AttendanceStatus.present:
              return DoubleCellValue(cell.earnedWagePaise / 100.0);
            case AttendanceStatus.absent:
              return TextCellValue('Absent');
            case AttendanceStatus.noWork:
              return TextCellValue('No Work');
            case AttendanceStatus.notRecorded:
              return TextCellValue('-');
            case AttendanceStatus.notApplicable:
              return TextCellValue('N/A');
          }
        }),
        DoubleCellValue(totalEarnings / 100.0),
        DoubleCellValue(r.advancesPaise / 100.0),
        DoubleCellValue(r.netPayablePaise / 100.0),
        TextCellValue(r.settlementStatus.label),
      ]);
    }

    // Real cell borders remain visible when the register is printed.
    final border = Border(
      borderStyle: BorderStyle.Thin,
      borderColorHex: ExcelColor.black,
    );
    final textStyle = CellStyle(
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
      verticalAlign: VerticalAlign.Center,
      horizontalAlign: HorizontalAlign.Center,
    );
    final headerStyle = textStyle.copyWith(
      boldVal: true,
      backgroundColorHexVal: ExcelColor.fromHexString('FFE5F1E8'),
    );
    final nameStyle = textStyle.copyWith(
      horizontalAlignVal: HorizontalAlign.Left,
    );
    final moneyStyle = textStyle.copyWith(
      horizontalAlignVal: HorizontalAlign.Right,
      numberFormat: NumFormat.standard_4,
    );
    final payableStyle = moneyStyle.copyWith(boldVal: true);

    for (var row = headerRow; row < sheet.maxRows; row++) {
      for (var col = 0; col < columnCount; col++) {
        final cell = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
        );
        if (row == headerRow) {
          cell.cellStyle = headerStyle;
        } else if (col == 1) {
          cell.cellStyle = nameStyle;
        } else if (col == columnCount - 2) {
          cell.cellStyle = payableStyle;
        } else if (cell.value is DoubleCellValue) {
          cell.cellStyle = moneyStyle;
        } else {
          cell.cellStyle = textStyle;
        }
      }
    }

    sheet.setRowHeight(headerRow, 20);
    sheet.setColumnWidth(0, 12);
    sheet.setColumnWidth(1, 26);
    for (var col = 2; col < 2 + dates.length; col++) {
      sheet.setColumnWidth(col, 16);
    }
    sheet.setColumnWidth(columnCount - 4, 17);
    sheet.setColumnWidth(columnCount - 3, 14);
    sheet.setColumnWidth(columnCount - 2, 18);
    sheet.setColumnWidth(columnCount - 1, 18);

    final bytes = excel.encode();
    if (bytes != null) {
      await File(filePath).writeAsBytes(bytes);
    }
  }

  Future<Uint8List> buildMasterRegisterPdf({
    required String millName,
    required String currencySymbol,
    required List<PayrollSummaryRow> rows,
    required String fromDate,
    required String toDate,
  }) async {
    final doc = pw.Document();
    final totalNet = rows.fold<int>(0, (s, r) => s + r.netPayablePaise);
    final totalGross = rows.fold<int>(0, (s, r) => s + r.grossEarningsPaise);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    millName,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Master Payroll Register (${AppDateUtils.formatRegister(fromDate)} – ${AppDateUtils.formatRegister(toDate)})',
                    style: const pw.TextStyle(fontSize: 11),
                  ),
                ],
              ),
              pw.Text(
                'Generated: ${AppDateUtils.formatRegister(AppDateUtils.todayIso())}',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey300),
            headers: const [
              'ID',
              'Worker',
              'P / A / NW',
              'Gross',
              'Add (+)',
              'Ded/Adv (-)',
              'Prior Bal',
              'Net Payable',
              'Paid',
              'Status',
            ],
            data: rows
                .map(
                  (r) => [
                    r.worker.workerCode,
                    r.worker.name,
                    '${r.daysPresent} / ${r.daysAbsent} / ${r.daysNoWork}',
                    CurrencyFormatter.formatPaise(
                      r.grossEarningsPaise,
                      symbol: currencySymbol,
                    ),
                    CurrencyFormatter.formatPaise(
                      r.allowancesPaise + r.bonusesPaise,
                      symbol: currencySymbol,
                    ),
                    CurrencyFormatter.formatPaise(
                      r.deductionsPaise + r.advancesPaise,
                      symbol: currencySymbol,
                    ),
                    CurrencyFormatter.formatPaise(
                      r.priorCarryForwardPaise,
                      symbol: currencySymbol,
                    ),
                    CurrencyFormatter.formatPaise(
                      r.netPayablePaise,
                      symbol: currencySymbol,
                    ),
                    CurrencyFormatter.formatPaise(
                      r.paidInRangePaise,
                      symbol: currencySymbol,
                    ),
                    r.settlementStatus.label,
                  ],
                )
                .toList(),
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Total Unsettled Gross: ${CurrencyFormatter.formatPaise(totalGross, symbol: currencySymbol)}   |   Total Net Payable: ${CurrencyFormatter.formatPaise(totalNet, symbol: currencySymbol)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  Future<Uint8List> buildPayslipsPdf({
    required String millName,
    required String currencySymbol,
    required List<PayrollSummaryRow> rows,
    required String fromDate,
    required String toDate,
  }) async {
    final doc = pw.Document();

    for (final r in rows) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey600),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          millName,
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text('Worker Wage Statement & Payslip'),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          '${r.worker.workerCode} — ${r.worker.name}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          '${AppDateUtils.formatRegister(fromDate)} to ${AppDateUtils.formatRegister(toDate)}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),
              pw.Text(
                'Attendance & Daily Wage Breakdown',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 9,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headers: const ['Date', 'Status', 'Daily Wage', 'Settlement'],
                data: r.dayBreakdown
                    .map(
                      (d) => [
                        AppDateUtils.formatRegister(d.date),
                        d.status.label,
                        CurrencyFormatter.formatPaise(
                          d.earnedWagePaise,
                          symbol: currencySymbol,
                        ),
                        d.isAlreadySettled ? 'Settled' : 'Unsettled',
                      ],
                    )
                    .toList(),
              ),
              pw.SizedBox(height: 16),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                child: pw.Column(
                  children: [
                    _pdfSummaryLine(
                      'Unsettled Gross Earnings (${r.daysPresent} Present days)',
                      CurrencyFormatter.formatPaise(
                        r.grossEarningsPaise,
                        symbol: currencySymbol,
                      ),
                    ),
                    _pdfSummaryLine(
                      'Allowances & Bonuses (+)',
                      CurrencyFormatter.formatPaise(
                        r.allowancesPaise + r.bonusesPaise,
                        symbol: currencySymbol,
                      ),
                    ),
                    _pdfSummaryLine(
                      'Deductions & Advances (-)',
                      CurrencyFormatter.formatPaise(
                        r.deductionsPaise + r.advancesPaise,
                        symbol: currencySymbol,
                      ),
                    ),
                    _pdfSummaryLine(
                      'Prior Carry-Forward Balance',
                      CurrencyFormatter.formatPaise(
                        r.priorCarryForwardPaise,
                        symbol: currencySymbol,
                      ),
                    ),
                    pw.Divider(),
                    _pdfSummaryLine(
                      'Net Payable Balance',
                      CurrencyFormatter.formatPaise(
                        r.netPayablePaise,
                        symbol: currencySymbol,
                      ),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return doc.save();
  }

  pw.Widget _pdfSummaryLine(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontSize: bold ? 12 : 10,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [pw.Text(label, style: style), pw.Text(value, style: style)],
      ),
    );
  }
}
