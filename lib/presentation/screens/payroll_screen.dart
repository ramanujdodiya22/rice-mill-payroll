import '../widgets/report_button.dart';
import '../widgets/adaptive_layout.dart';
import '../widgets/responsive_table.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/payroll_models.dart';
import '../../domain/entities/worker.dart';
import '../providers/app_providers.dart';
import '../widgets/settlement_dialog.dart';
import '../widgets/worker_statement_dialog.dart';

class PayrollScreen extends ConsumerStatefulWidget {
  const PayrollScreen({super.key});

  @override
  ConsumerState<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends ConsumerState<PayrollScreen> {
  late String _fromDate;
  late String _toDate;

  @override
  void initState() {
    super.initState();
    final preset = AppDateUtils.lastNDays(15);
    _fromDate = preset.from;
    _toDate = preset.to;
  }

  void _applyPreset(({String from, String to}) range) {
    setState(() {
      _fromDate = range.from;
      _toDate = range.to;
    });
  }

  Future<void> _openAddAdvanceDialog(
    List<Worker> workers,
    String currency,
  ) async {
    if (workers.isEmpty) return;
    var workerId = workers.first.id;
    var type = AdjustmentType.advance;
    var date = AppDateUtils.todayIso();
    final amountCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(scrollable: true,
          title: const Text('Add Advance / Adjustment'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: workerId,
                  decoration: const InputDecoration(labelText: 'Worker'),
                  items: workers
                      .map(
                        (w) => DropdownMenuItem(
                          value: w.id,
                          child: Text('${w.workerCode} — ${w.name}'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => workerId = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<AdjustmentType>(
                        value: type,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: AdjustmentType.values
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(t.label),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDialogState(() => type = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount ($currency) *',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(AppDateUtils.formatDisplay(date)),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: AppDateUtils.parseIsoDate(date),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setDialogState(
                            () => date = AppDateUtils.toIsoDate(picked),
                          );
                        }
                      },
                    ),
const SizedBox(height: 10),

                      TextField(
                        controller: remarksCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Remarks (Optional)',
                        ),
                      ),

                  ],
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: Colors.red)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final paise =
                    CurrencyFormatter.tryParseRupeesToPaise(amountCtrl.text);
                if (paise == null || paise <= 0) {
                  setDialogState(() => error = 'Enter a valid positive amount.');
                  return;
                }
                try {
                  await ref.read(adjustmentRepositoryProvider).createAdjustment(
                        workerId: workerId,
                        adjustmentDate: date,
                        type: type,
                        amountPaise: paise,
                        remarks: remarksCtrl.text,
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } on AppException catch (e) {
                  setDialogState(() => error = e.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      triggerDataRefresh(ref);
      _showSnack('Adjustment recorded.');
    }
  }

  Future<void> _recordSinglePayment(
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
      _showSnack('Payment recorded for ${row.worker.name}.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _openBulkPaymentDialog(
    List<PayrollSummaryRow> rows,
    String currency,
  ) async {
    final payableRows = rows.where((r) => r.netPayablePaise > 0).toList();
    if (payableRows.isEmpty) {
      _showSnack('No workers have a positive payable balance.', isError: true);
      return;
    }

    final selectedIds = payableRows.map((r) => r.worker.id).toSet();
    var paymentDate = AppDateUtils.todayIso();
    var method = PaymentMethod.cash;
    final remarksCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final totalSelectedPaise = payableRows
              .where((r) => selectedIds.contains(r.worker.id))
              .fold<int>(0, (s, r) => s + r.netPayablePaise);
          return AlertDialog(
            title: const Text('Record Payments'),
            content: SizedBox(
              width: 540,
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                        DropdownButtonFormField<PaymentMethod>(
                          value: method,
                          decoration: const InputDecoration(
                            labelText: 'Payment Method',
                          ),
                          items: PaymentMethod.values
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(m.label),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => method = v);
                          },
                        ),

const SizedBox(height: 10),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(AppDateUtils.formatDisplay(paymentDate)),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: AppDateUtils.parseIsoDate(paymentDate),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setDialogState(
                              () => paymentDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remarksCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Remarks (Optional)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Selected: ${selectedIds.length} workers  •  Total: ${CurrencyFormatter.formatPaise(totalSelectedPaise, symbol: currency)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      children: payableRows.map((r) {
                        final checked = selectedIds.contains(r.worker.id);
                        return CheckboxListTile(
                          dense: true,
                          value: checked,
                          title: Text('${r.worker.workerCode} — ${r.worker.name}'),
                          secondary: Text(
                            CurrencyFormatter.formatPaise(
                              r.netPayablePaise,
                              symbol: currency,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          onChanged: (v) {
                            setDialogState(() {
                              if (v == true) {
                                selectedIds.add(r.worker.id);
                              } else {
                                selectedIds.remove(r.worker.id);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: selectedIds.isEmpty
                    ? null
                    : () => Navigator.of(ctx).pop(true),
                child: const Text('Pay Selected'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true) return;

    try {
      final results =
          await ref.read(payrollRepositoryProvider).recordBulkSettlement(
                workerIds: selectedIds.toList(),
                periodFrom: _fromDate,
                periodTo: _toDate,
                paymentDate: paymentDate,
                paymentMethod: method,
                remarks: remarksCtrl.text.trim().isEmpty
                    ? null
                    : remarksCtrl.text.trim(),
              );
      triggerDataRefresh(ref);
      _showSnack('Recorded payments for ${results.length} worker(s).');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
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

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRefreshTickProvider);
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final millName = settings?.millName ?? 'Rice Mill';
    final currency = settings?.currencySymbol ?? '₹';

    return FutureBuilder(
      future: Future.wait([
        ref.read(payrollRepositoryProvider).generatePayrollPreview(
              fromDate: _fromDate,
              toDate: _toDate,
            ),
        ref.read(workerRepositoryProvider).getAll(),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data![0] as List<PayrollSummaryRow>;
        final workers = snapshot.data![1] as List<Worker>;

        final totalEarnings = rows.fold<int>(
          0,
          (s, r) => s + r.grossEarningsPaise + r.alreadySettledEarningsPaise,
        );
        final totalPayable = rows.fold<int>(
          0,
          (s, r) => s + r.netPayablePaise,
        );

        return AdaptivePageFrame(child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header + Actions
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Payroll & Payments',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add Advance'),
                        onPressed: () =>
                            _openAddAdvanceDialog(workers, currency),
                      ),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Pay Workers'),
                        onPressed: () => _openBulkPaymentDialog(rows, currency),
                      ),
                      ReportButton(mill: millName, title: 'Payroll ${AppDateUtils.formatDisplay(_fromDate)} to ${AppDateUtils.formatDisplay(_toDate)}',
                      sections: () => [
                        (title: 'Payroll totals ($currency)', headers: ['ID','Name','Present','Absent','Earned','Advances','Payable','Paid','Balance'],
                          rows: [for (final r in rows) <Object>[r.worker.workerCode,r.worker.name,r.daysPresent,r.daysAbsent,
                            (r.grossEarningsPaise+r.alreadySettledEarningsPaise)/100,r.advancesPaise/100,
                            r.netPayablePaise/100,r.paidInRangePaise/100,r.balanceDuePaise/100]]),
                        (title: 'Daily earnings', headers: ['ID','Name','Date','Attendance','Wage ($currency)'],
                          rows: [for (final r in rows) for (final d in r.dayBreakdown) <Object>[
                            r.worker.workerCode,r.worker.name,AppDateUtils.formatDisplay(d.date),d.status.label,d.earnedWagePaise/100]]),
                      ]),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.table_view),
                        label: const Text('Excel Register'),
                        onPressed: () async {
                          final path = await FilePicker.platform.saveFile(
                            dialogTitle: 'Save Consolidated Excel Register',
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
                          _showSnack('Excel register exported.');
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.print),
                        label: const Text('All Payslips'),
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
              const SizedBox(height: 10),

              // Date Range & Presets Bar
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Wrap(
                    spacing: 8,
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
                        label: const Text('Last 15 Days'),
                        onPressed: () =>
                            _applyPreset(AppDateUtils.lastNDays(15)),
                      ),
                      ActionChip(
                        label: const Text('Last 7 Days'),
                        onPressed: () =>
                            _applyPreset(AppDateUtils.lastNDays(7)),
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
                        'Total Pay: ${CurrencyFormatter.formatPaise(totalEarnings, symbol: currency)}   •   Still to Pay: ${CurrencyFormatter.formatPaise(totalPayable, symbol: currency)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Main Simple Payroll Table
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: ResponsiveTable(
                      child: DataTable(
                        showCheckboxColumn: false,
                        columns: const [
                          DataColumn(label: Text('Worker')),
                          DataColumn(label: Text('Present'), numeric: true),
                          DataColumn(label: Text('Absent'), numeric: true),
                          DataColumn(
                            label: Text('Total Pay'),
                            numeric: true,
                          ),
                          DataColumn(label: Text('Advances'), numeric: true),
                          DataColumn(
                            label: Text('Pay Due'),
                            numeric: true,
                          ),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('Pay')),
                        ],
                        rows: rows.map((r) {
                          final periodEarnings = r.grossEarningsPaise +
                              r.alreadySettledEarningsPaise;
                          return DataRow(
                            onSelectChanged: (_) =>
                                _openStatement(r, millName, currency),
                            cells: [
                              DataCell(
                                Text('${r.worker.workerCode} — ${r.worker.name}'),
                              ),
                              DataCell(Text('${r.daysPresent}')),
                              DataCell(Text('${r.daysAbsent}')),
                              DataCell(
                                Text(
                                  CurrencyFormatter.workerPay(
                                    periodEarnings,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.advancesPaise,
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
                                FilledButton.tonal(
                                  onPressed: () =>
                                      _recordSinglePayment(r, currency),
                                  child: const Text('Pay'),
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

              // Expandable Advanced Accounting Details
              Card(
                margin: const EdgeInsets.only(top: 8),
                child: ExpansionTile(
                  title: const Text(
                    'Advanced Accounting Details (Already Paid, Carry-Forward, Bonuses & Deductions)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  children: [
                    SizedBox(
                      height: 180,
                      width: double.infinity,
                      child: SingleChildScrollView(
                        child: ResponsiveTable(child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Worker')),
                            DataColumn(label: Text('Already Paid'), numeric: true),
                            DataColumn(label: Text('Old Balance'), numeric: true),
                            DataColumn(label: Text('Extra Pay'), numeric: true),
                            DataColumn(label: Text('Deductions'), numeric: true),
                            DataColumn(label: Text('Paid During These Dates'), numeric: true),
                          ],
                          rows: rows
                              .map(
                                (r) => DataRow(
                                  cells: [
                                    DataCell(Text(r.worker.name)),
                                    DataCell(
                                      Text(
                                        CurrencyFormatter.formatPaise(
                                          r.alreadySettledEarningsPaise,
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
                                          r.bonusesPaise + r.allowancesPaise,
                                          symbol: currency,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        CurrencyFormatter.formatPaise(
                                          r.deductionsPaise,
                                          symbol: currency,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        CurrencyFormatter.formatPaise(
                                          r.paidInRangePaise,
                                          symbol: currency,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                              .toList(),
                        )),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ));
      },
    );
  }
}
