import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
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
          fromDate,
          toDate,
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

    sheet.appendRow([
      TextCellValue('$millName — Master Payroll Register'),
      TextCellValue('Period: $fromDate to $toDate'),
    ]);
    sheet.appendRow([]);

    sheet.appendRow([
      TextCellValue('Worker ID'),
      TextCellValue('Worker Name'),
      TextCellValue('Present'),
      TextCellValue('Absent'),
      TextCellValue('No Work'),
      TextCellValue('Unsettled Gross'),
      TextCellValue('Already Settled'),
      TextCellValue('Allowances'),
      TextCellValue('Bonuses'),
      TextCellValue('Deductions'),
      TextCellValue('Advances'),
      TextCellValue('Prior Balance'),
      TextCellValue('Net Payable'),
      TextCellValue('Paid'),
      TextCellValue('Balance Due'),
      TextCellValue('Status'),
    ]);

    for (final r in rows) {
      sheet.appendRow([
        TextCellValue(r.worker.workerCode),
        TextCellValue(r.worker.name),
        IntCellValue(r.daysPresent),
        IntCellValue(r.daysAbsent),
        IntCellValue(r.daysNoWork),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.grossEarningsPaise),
        ),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.alreadySettledEarningsPaise),
        ),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.allowancesPaise),
        ),
        TextCellValue(CurrencyFormatter.paiseToDecimalString(r.bonusesPaise)),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.deductionsPaise),
        ),
        TextCellValue(CurrencyFormatter.paiseToDecimalString(r.advancesPaise)),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.priorCarryForwardPaise),
        ),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.netPayablePaise),
        ),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.paidInRangePaise),
        ),
        TextCellValue(
          CurrencyFormatter.paiseToDecimalString(r.balanceDuePaise),
        ),
        TextCellValue(r.settlementStatus.label),
      ]);
    }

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
                    'Master Payroll Register (${AppDateUtils.formatDisplay(fromDate)} – ${AppDateUtils.formatDisplay(toDate)})',
                    style: const pw.TextStyle(fontSize: 11),
                  ),
                ],
              ),
              pw.Text(
                'Generated: ${AppDateUtils.formatDisplay(AppDateUtils.todayIso())}',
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
                          '${AppDateUtils.formatDisplay(fromDate)} to ${AppDateUtils.formatDisplay(toDate)}',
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
                        AppDateUtils.formatDisplay(d.date),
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
