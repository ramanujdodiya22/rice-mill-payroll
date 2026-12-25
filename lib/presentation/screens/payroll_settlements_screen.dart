import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/payroll_models.dart';
import '../providers/app_providers.dart';
import '../widgets/settlement_dialog.dart';
import '../widgets/worker_statement_dialog.dart';

class PayrollSettlementsScreen extends ConsumerStatefulWidget {
  const PayrollSettlementsScreen({super.key});

  @override
  ConsumerState<PayrollSettlementsScreen> createState() =>
      _PayrollSettlementsScreenState();
}

class _PayrollSettlementsScreenState
    extends ConsumerState<PayrollSettlementsScreen> {
  late String _fromDate;
  late String _toDate;

  @override
  void initState() {
    super.initState();
    final preset = AppDateUtils.lastNDays(7);
    _fromDate = preset.from;
    _toDate = preset.to;
  }

  void _applyPreset(({String from, String to}) range) {
    setState(() {
      _fromDate = range.from;
      _toDate = range.to;
    });
  }

  Future<void> _recordSettlement(
    PayrollSummaryRow row,
    String currency,
  ) async {
    final input = await showSettlementDialog(
      context,
      row: row,
      currencySymbol: currency,
    );
    if (input == null) return;

    try {
      await ref.read(payrollRepositoryProvider).recordSettlement(
            workerId: row.worker.id,
            periodFrom: _fromDate,
            periodTo: _toDate,
            paidAmountPaise: input.paidAmountPaise,
            paymentDate: input.paymentDate,
            paymentMethod: input.paymentMethod,
            remarks: input.remarks,
          );
      triggerDataRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Settlement recorded for ${row.worker.name}.'),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _openStatement(
    PayrollSummaryRow row,
    String millName,
    String currency,
  ) async {
    final statement = await ref.read(payrollRepositoryProvider).getWorkerStatement(
          workerId: row.worker.id,
          fromDate: _fromDate,
          toDate: _toDate,
        );
    if (!mounted) return;
    await showWorkerStatementDialog(
      context,
      statement: statement,
      millName: millName,
      currencySymbol: currency,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRefreshTickProvider);
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final millName = settings?.millName ?? 'Rice Mill';
    final currency = settings?.currencySymbol ?? '₹';

    return FutureBuilder<List<PayrollSummaryRow>>(
      future: ref.read(payrollRepositoryProvider).generatePayrollPreview(
            fromDate: _fromDate,
            toDate: _toDate,
          ),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data!;
        final totalNet = rows.fold<int>(0, (s, r) => s + r.netPayablePaise);
        final totalGross =
            rows.fold<int>(0, (s, r) => s + r.grossEarningsPaise);

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Flexible Payroll & Settlements',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.table_view),
                        label: const Text('Export Excel'),
                        onPressed: () async {
                          final path = await FilePicker.platform.saveFile(
                            dialogTitle: 'Save Master Payroll Register (.xlsx)',
                            fileName: 'Payroll_${_fromDate}_to_$_toDate.xlsx',
                          );
                          if (path == null) return;
                          await ref
                              .read(exportServiceProvider)
                              .exportMasterRegisterToExcel(
                                filePath: path,
                                millName: millName,
                                rows: rows,
                                fromDate: _fromDate,
                                toDate: _toDate,
                              );
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('Export CSV'),
                        onPressed: () async {
                          final path = await FilePicker.platform.saveFile(
                            dialogTitle: 'Save Master Payroll Register (.csv)',
                            fileName: 'Payroll_${_fromDate}_to_$_toDate.csv',
                          );
                          if (path == null) return;
                          await ref
                              .read(exportServiceProvider)
                              .exportMasterRegisterToCsv(
                                filePath: path,
                                rows: rows,
                                fromDate: _fromDate,
                                toDate: _toDate,
                              );
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('Master PDF'),
                        onPressed: () async {
                          final bytes = await ref
                              .read(exportServiceProvider)
                              .buildMasterRegisterPdf(
                                millName: millName,
                                currencySymbol: currency,
                                rows: rows,
                                fromDate: _fromDate,
                                toDate: _toDate,
                              );
                          await Printing.layoutPdf(onLayout: (_) async => bytes);
                        },
                      ),
                      FilledButton.icon(
                        icon: const Icon(Icons.print),
                        label: const Text('Bulk Payslips PDF'),
                        onPressed: () async {
                          final bytes = await ref
                              .read(exportServiceProvider)
                              .buildPayslipsPdf(
                                millName: millName,
                                currencySymbol: currency,
                                rows: rows,
                                fromDate: _fromDate,
                                toDate: _toDate,
                              );
                          await Printing.layoutPdf(onLayout: (_) async => bytes);
                        },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.date_range, size: 16),
                        label: Text(
                          'From: ${AppDateUtils.formatDisplay(_fromDate)}',
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: AppDateUtils.parseIsoDate(_fromDate),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(
                              () => _fromDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.date_range, size: 16),
                        label: Text(
                          'To: ${AppDateUtils.formatDisplay(_toDate)}',
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: AppDateUtils.parseIsoDate(_toDate),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(
                              () => _toDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),
                      ActionChip(
                        label: const Text('Last 7 Days'),
                        onPressed: () =>
                            _applyPreset(AppDateUtils.lastNDays(7)),
                      ),
                      ActionChip(
                        label: const Text('Last 15 Days'),
                        onPressed: () =>
                            _applyPreset(AppDateUtils.lastNDays(15)),
                      ),
                      ActionChip(
                        label: const Text('1st–15th'),
                        onPressed: () =>
                            _applyPreset(AppDateUtils.firstHalfOfMonth()),
                      ),
                      ActionChip(
                        label: const Text('16th–End'),
                        onPressed: () =>
                            _applyPreset(AppDateUtils.secondHalfOfMonth()),
                      ),
                      ActionChip(
                        label: const Text('This Month'),
                        onPressed: () => _applyPreset(AppDateUtils.thisMonth()),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Unsettled Gross: ${CurrencyFormatter.formatPaise(totalGross, symbol: currency)}  |  Net Payable: ${CurrencyFormatter.formatPaise(totalNet, symbol: currency)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('ID')),
                          DataColumn(label: Text('Worker')),
                          DataColumn(label: Text('P / A / NW')),
                          DataColumn(label: Text('Gross'), numeric: true),
                          DataColumn(label: Text('Add (+)'), numeric: true),
                          DataColumn(label: Text('Ded/Adv (-)'), numeric: true),
                          DataColumn(label: Text('Prior Bal'), numeric: true),
                          DataColumn(label: Text('Net Payable'), numeric: true),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('Actions')),
                        ],
                        rows: rows.map((r) {
                          return DataRow(
                            cells: [
                              DataCell(Text(r.worker.workerCode)),
                              DataCell(Text(r.worker.name)),
                              DataCell(
                                Text(
                                  '${r.daysPresent} / ${r.daysAbsent} / ${r.daysNoWork}',
                                ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.grossEarningsPaise,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.allowancesPaise + r.bonusesPaise,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.deductionsPaise + r.advancesPaise,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.priorCarryForwardPaise,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.netPayablePaise,
                                    symbol: currency,
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              DataCell(Text(r.settlementStatus.label)),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton(
                                      onPressed: () => _openStatement(
                                        r,
                                        millName,
                                        currency,
                                      ),
                                      child: const Text('Statement'),
                                    ),
                                    FilledButton.tonal(
                                      onPressed: () =>
                                          _recordSettlement(r, currency),
                                      child: const Text('Settle'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
