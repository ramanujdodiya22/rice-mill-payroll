import 'report_button.dart';
import 'responsive_table.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/payroll_models.dart';
import '../../domain/export/export_service.dart';

Future<void> showWorkerStatementDialog(
  BuildContext context, {
  required WorkerStatement statement,
  required String millName,
  required String currencySymbol,
}) async {
  final s = statement.summary;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text('${s.worker.workerCode} — ${s.worker.name}')),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 780,
        height: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Period: ${AppDateUtils.formatDisplay(s.fromDate)} to ${AppDateUtils.formatDisplay(s.toDate)}',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 12),
              const Text(
                'Day-by-Day Attendance & Earnings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              ResponsiveTable(child: DataTable(
                columns: const [
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Earned Wage'), numeric: true),
                  DataColumn(label: Text('Settlement')),
                ],
                rows: s.dayBreakdown
                    .map(
                      (d) => DataRow(
                        cells: [
                          DataCell(Text(AppDateUtils.formatDisplay(d.date))),
                          DataCell(Text(d.status.label)),
                          DataCell(
                            Text(
                              CurrencyFormatter.formatPaise(
                                d.earnedWagePaise,
                                symbol: currencySymbol,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(d.isAlreadySettled ? 'Settled' : 'Unsettled'),
                          ),
                        ],
                      ),
                    )
                    .toList(),
              )),
              const SizedBox(height: 16),
              const Text(
                'Adjustments & Advances in Period',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              if (statement.allAdjustmentsInRange.isEmpty)
                const Text('No adjustments in this date range.')
              else
                ResponsiveTable(child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Date')),
                    DataColumn(label: Text('Type')),
                    DataColumn(label: Text('Amount'), numeric: true),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Remarks')),
                  ],
                  rows: statement.allAdjustmentsInRange
                      .map(
                        (a) => DataRow(
                          cells: [
                            DataCell(
                              Text(AppDateUtils.formatDisplay(a.adjustmentDate)),
                            ),
                            DataCell(Text(a.type.label)),
                            DataCell(
                              Text(
                                CurrencyFormatter.formatPaise(
                                  a.amountPaise,
                                  symbol: currencySymbol,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(a.isSettled ? 'Applied' : 'Pending'),
                            ),
                            DataCell(Text(a.remarks ?? '-')),
                          ],
                        ),
                      )
                      .toList(),
                )),
              const SizedBox(height: 16),
              const Text(
                'Recent Settlement History',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              if (statement.settlementHistory.isEmpty)
                const Text('No settlements recorded yet.')
              else
                ResponsiveTable(child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Paid Date')),
                    DataColumn(label: Text('Period')),
                    DataColumn(label: Text('Paid'), numeric: true),
                    DataColumn(label: Text('Balance'), numeric: true),
                    DataColumn(label: Text('Method')),
                  ],
                  rows: statement.settlementHistory
                      .take(10)
                      .map(
                        (h) => DataRow(
                          cells: [
                            DataCell(
                              Text(AppDateUtils.formatDisplay(h.paymentDate)),
                            ),
                            DataCell(Text('${AppDateUtils.formatDisplay(h.periodFrom)} → ${AppDateUtils.formatDisplay(h.periodTo)}')),
                            DataCell(
                              Text(
                                CurrencyFormatter.formatPaise(
                                  h.paidAmountPaise,
                                  symbol: currencySymbol,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                CurrencyFormatter.formatPaise(
                                  h.balanceDuePaise,
                                  symbol: currencySymbol,
                                ),
                              ),
                            ),
                            DataCell(Text(h.paymentMethod.label)),
                          ],
                        ),
                      )
                      .toList(),
                )),
            ],
          ),
        ),
      ),
      actions: [
        ReportButton(mill: millName, title: 'Statement ${s.worker.workerCode}',
          sections: () => [
            (title: '${s.worker.name} | ${AppDateUtils.formatDisplay(s.fromDate)} to ${AppDateUtils.formatDisplay(s.toDate)}',
              headers: ['Date','Attendance','Wage ($currencySymbol)','Settled'],
              rows: [for (final d in s.dayBreakdown) <Object>[AppDateUtils.formatDisplay(d.date),d.status.label,d.earnedWagePaise/100,d.isAlreadySettled ? 'Yes' : 'No']]),
            (title: 'Totals', headers: ['Earned','Advances','Payable','Paid','Balance'],
              rows: [<Object>[(s.grossEarningsPaise+s.alreadySettledEarningsPaise)/100,s.advancesPaise/100,s.netPayablePaise/100,s.paidInRangePaise/100,s.balanceDuePaise/100]]),
            (title: 'Adjustments', headers: ['Date','Type','Amount','Remarks'],
              rows: [for (final a in statement.allAdjustmentsInRange) <Object>[AppDateUtils.formatDisplay(a.adjustmentDate),a.type.label,a.amountPaise/100,a.remarks ?? '-']]),
            (title: 'Payment history', headers: ['Payment date','From','To','Paid','Balance','Method'],
              rows: [for (final h in statement.settlementHistory) <Object>[
                AppDateUtils.formatDisplay(h.paymentDate),AppDateUtils.formatDisplay(h.periodFrom),
                AppDateUtils.formatDisplay(h.periodTo),h.paidAmountPaise/100,h.balanceDuePaise/100,h.paymentMethod.label]]),
          ]),
        OutlinedButton.icon(
          icon: const Icon(Icons.print),
          label: const Text('Print / Save Payslip PDF'),
          onPressed: () async {
            final bytes = await const ExportService().buildPayslipsPdf(
              millName: millName,
              currencySymbol: currencySymbol,
              rows: [s],
              fromDate: s.fromDate,
              toDate: s.toDate,
            );
            await Printing.layoutPdf(onLayout: (_) async => bytes);
          },
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
