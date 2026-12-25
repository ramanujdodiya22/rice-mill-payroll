import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/daily_record.dart';
import '../../domain/entities/daily_work_entry.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/rate_card.dart';
import '../providers/app_providers.dart';
import '../widgets/reason_prompt_dialog.dart';

class DailyEntryScreen extends ConsumerStatefulWidget {
  const DailyEntryScreen({super.key});

  @override
  ConsumerState<DailyEntryScreen> createState() => _DailyEntryScreenState();
}

class _DailyEntryScreenState extends ConsumerState<DailyEntryScreen> {
  String? _selectedRateCardId;
  final _bagsController = TextEditingController();
  final _remarksController = TextEditingController();
  final _bagsFocus = FocusNode();

  @override
  void dispose() {
    _bagsController.dispose();
    _remarksController.dispose();
    _bagsFocus.dispose();
    super.dispose();
  }

  Future<void> _addEntry(
    DailyRecord? record,
    List<RateCard> rateCards,
    String workDate,
  ) async {
    final rateId = _selectedRateCardId ??
        (rateCards.isNotEmpty ? rateCards.first.id : null);
    if (rateId == null) return;

    final bags = int.tryParse(_bagsController.text.trim());
    if (bags == null || bags <= 0) {
      _showSnack('Enter a valid positive number of bags.', isError: true);
      return;
    }

    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await showReasonPromptDialog(
        context,
        title: 'Edit Finalized Day',
        message:
            'This date is Finalized. Adding a work entry requires a mandatory audit reason.',
      );
      if (reason == null) return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).addWorkEntry(
            workDate: workDate,
            rateCardId: rateId,
            bagCount: bags,
            remarks: _remarksController.text,
            overrideReason: reason,
          );
      _bagsController.clear();
      _remarksController.clear();
      _bagsFocus.requestFocus();
      triggerDataRefresh(ref);
      _showSnack('Work entry added & daily wages updated.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _deleteEntry(DailyRecord? record, DailyWorkEntry entry) async {
    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await showReasonPromptDialog(
        context,
        title: 'Delete From Finalized Day',
        message:
            'Deleting "${entry.workTypeNameSnapshot}" (${entry.bagCount} bags) requires a mandatory reason.',
        confirmLabel: 'Delete Entry',
      );
      if (reason == null) return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).deleteWorkEntry(
            entryId: entry.id,
            overrideReason: reason,
          );
      triggerDataRefresh(ref);
      _showSnack('Work entry removed.');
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
    final workDate = ref.watch(selectedWorkDateProvider);
    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? '₹';

    return FutureBuilder(
      future: Future.wait([
        ref.read(dailyOperationsRepositoryProvider).getDailyRecord(workDate),
        ref
            .read(dailyOperationsRepositoryProvider)
            .getWorkEntriesForDate(workDate),
        ref.read(rateCardRepositoryProvider).getAll(),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final record = snapshot.data![0] as DailyRecord?;
        final entries = snapshot.data![1] as List<DailyWorkEntry>;
        final rateCards = snapshot.data![2] as List<RateCard>;
        final isSettled = record?.status == DailyRecordStatus.settled;

        final activeRateId =
            rateCards.any((r) => r.id == _selectedRateCardId)
                ? _selectedRateCardId
                : (rateCards.isNotEmpty ? rateCards.first.id : null);
        final selectedRate = rateCards
            .where((r) => r.id == activeRateId)
            .firstOrNull;

        final typedBags = int.tryParse(_bagsController.text.trim()) ?? 0;
        final liveLineTotal = (selectedRate != null && typedBags > 0)
            ? typedBags * selectedRate.ratePaise
            : 0;

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Daily Work Entry',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 16),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(AppDateUtils.formatDisplay(workDate)),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: AppDateUtils.parseIsoDate(workDate),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            ref.read(selectedWorkDateProvider.notifier).state =
                                AppDateUtils.toIsoDate(picked);
                          }
                        },
                      ),
                      const SizedBox(width: 12),
                      Chip(
                        label: Text(record?.status.label ?? 'Draft'),
                        backgroundColor: isSettled
                            ? Colors.green.shade100
                            : (record?.status == DailyRecordStatus.finalized
                                ? Colors.blue.shade100
                                : Colors.grey.shade200),
                      ),
                    ],
                  ),
                  Text(
                    'Daily Grand Total: ${CurrencyFormatter.formatPaise(record?.grandTotalPaise ?? 0, symbol: currency)}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (isSettled)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    border: Border.all(color: Colors.amber.shade300),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'This date is Settled and permanently locked. Post-settlement corrections must be recorded in Advances & Ledger.',
                  ),
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            value: activeRateId,
                            decoration: const InputDecoration(
                              labelText: 'Work Type (Master Rate Card)',
                            ),
                            items: rateCards
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r.id,
                                    child: Text(
                                      '${r.name} (${CurrencyFormatter.formatPaise(r.ratePaise, symbol: currency)}/bag)',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedRateCardId = v),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 130,
                          child: TextField(
                            controller: _bagsController,
                            focusNode: _bagsFocus,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Bags *',
                            ),
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) =>
                                _addEntry(record, rateCards, workDate),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _remarksController,
                            decoration: const InputDecoration(
                              labelText: 'Truck / Remark (Optional)',
                            ),
                            onSubmitted: (_) =>
                                _addEntry(record, rateCards, workDate),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Line Total',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.formatPaise(
                                liveLineTotal,
                                symbol: currency,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        FilledButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Add Row'),
                          onPressed: () =>
                              _addEntry(record, rateCards, workDate),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Expanded(
                child: Card(
                  child: entries.isEmpty
                      ? const Center(
                          child: Text(
                            'No work entries recorded for this date yet.',
                          ),
                        )
                      : SingleChildScrollView(
                          child: SizedBox(
                            width: double.infinity,
                            child: DataTable(
                              columns: const [
                                DataColumn(label: Text('#')),
                                DataColumn(label: Text('Work Type (Snapshot)')),
                                DataColumn(
                                  label: Text('Rate / Bag'),
                                  numeric: true,
                                ),
                                DataColumn(label: Text('Bags'), numeric: true),
                                DataColumn(
                                  label: Text('Line Total'),
                                  numeric: true,
                                ),
                                DataColumn(label: Text('Remarks')),
                                DataColumn(label: Text('Actions')),
                              ],
                              rows: [
                                for (var i = 0; i < entries.length; i++)
                                  DataRow(
                                    cells: [
                                      DataCell(Text('${i + 1}')),
                                      DataCell(
                                        Text(entries[i].workTypeNameSnapshot),
                                      ),
                                      DataCell(
                                        Text(
                                          CurrencyFormatter.formatPaise(
                                            entries[i].ratePaiseSnapshot,
                                            symbol: currency,
                                          ),
                                        ),
                                      ),
                                      DataCell(Text('${entries[i].bagCount}')),
                                      DataCell(
                                        Text(
                                          CurrencyFormatter.formatPaise(
                                            entries[i].lineTotalPaise,
                                            symbol: currency,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(entries[i].remarks ?? '-'),
                                      ),
                                      DataCell(
                                        isSettled
                                            ? const Icon(
                                                Icons.lock,
                                                size: 18,
                                                color: Colors.grey,
                                              )
                                            : IconButton(
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: Colors.red,
                                                ),
                                                onPressed: () => _deleteEntry(
                                                  record,
                                                  entries[i],
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                              ],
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
