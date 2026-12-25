import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker.dart';
import '../../domain/entities/worker_adjustment.dart';
import '../providers/app_providers.dart';
import '../widgets/reason_prompt_dialog.dart';

class AdvancesLedgerScreen extends ConsumerStatefulWidget {
  const AdvancesLedgerScreen({super.key});

  @override
  ConsumerState<AdvancesLedgerScreen> createState() =>
      _AdvancesLedgerScreenState();
}

class _AdvancesLedgerScreenState extends ConsumerState<AdvancesLedgerScreen> {
  String? _selectedWorkerId;
  AdjustmentType _type = AdjustmentType.advance;
  String _date = AppDateUtils.todayIso();
  final _amountController = TextEditingController();
  final _remarksController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _addAdjustment(List<Worker> workers) async {
    final workerId =
        _selectedWorkerId ?? (workers.isNotEmpty ? workers.first.id : null);
    if (workerId == null) return;

    final paise = CurrencyFormatter.tryParseRupeesToPaise(
      _amountController.text,
    );
    if (paise == null || paise <= 0) {
      _showSnack('Enter a valid positive amount.', isError: true);
      return;
    }

    try {
      await ref.read(adjustmentRepositoryProvider).createAdjustment(
            workerId: workerId,
            adjustmentDate: _date,
            type: _type,
            amountPaise: paise,
            remarks: _remarksController.text,
          );
      _amountController.clear();
      _remarksController.clear();
      triggerDataRefresh(ref);
      _showSnack('${_type.label} recorded.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _deleteAdjustment(WorkerAdjustment adj) async {
    final reason = await showReasonPromptDialog(
      context,
      title: 'Delete Adjustment',
      message: 'Provide a reason for deleting this ${adj.type.label}.',
      confirmLabel: 'Delete',
    );
    if (reason == null) return;
    try {
      await ref.read(adjustmentRepositoryProvider).deleteAdjustment(
            adjustmentId: adj.id,
            reason: reason,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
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
    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? '₹';

    return FutureBuilder(
      future: Future.wait([
        ref.read(workerRepositoryProvider).getAll(),
        ref.read(adjustmentRepositoryProvider).getAllInRange(
              '2020-01-01',
              '2035-12-31',
            ),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final workers = snapshot.data![0] as List<Worker>;
        final workerById = {for (final w in workers) w.id: w};
        final allAdjs = snapshot.data![1] as List<WorkerAdjustment>;

        final activeWorkerId = workers.any((w) => w.id == _selectedWorkerId)
            ? _selectedWorkerId
            : (workers.isNotEmpty ? workers.first.id : null);

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Advances, Deductions, Bonuses & Allowances',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          value: activeWorkerId,
                          decoration: const InputDecoration(labelText: 'Worker'),
                          items: workers
                              .map(
                                (w) => DropdownMenuItem(
                                  value: w.id,
                                  child: Text('${w.workerCode} — ${w.name}'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _selectedWorkerId = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<AdjustmentType>(
                          value: _type,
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
                            if (v != null) setState(() => _type = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Amount ($currency)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(AppDateUtils.formatDisplay(_date)),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: AppDateUtils.parseIsoDate(_date),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(
                              () => _date = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _remarksController,
                          decoration: const InputDecoration(
                            labelText: 'Remarks (Optional)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add'),
                        onPressed: () => _addAdjustment(workers),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: SizedBox(
                      width: double.infinity,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('Date')),
                          DataColumn(label: Text('Worker')),
                          DataColumn(label: Text('Type')),
                          DataColumn(label: Text('Amount'), numeric: true),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('Remarks')),
                          DataColumn(label: Text('Action')),
                        ],
                        rows: allAdjs.map((a) {
                          final w = workerById[a.workerId];
                          return DataRow(
                            cells: [
                              DataCell(
                                Text(AppDateUtils.formatDisplay(a.adjustmentDate)),
                              ),
                              DataCell(
                                Text(w != null ? '${w.workerCode} ${w.name}' : a.workerId),
                              ),
                              DataCell(Text(a.type.label)),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    a.amountPaise,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Chip(
                                  label: Text(
                                    a.isSettled ? 'Settled' : 'Pending',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                              DataCell(Text(a.remarks ?? '-')),
                              DataCell(
                                a.isSettled
                                    ? const Icon(Icons.lock, size: 18, color: Colors.grey)
                                    : IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.red,
                                        ),
                                        onPressed: () => _deleteAdjustment(a),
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
