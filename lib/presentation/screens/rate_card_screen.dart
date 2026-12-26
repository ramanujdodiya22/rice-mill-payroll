import '../widgets/report_button.dart';
import 'rate_history_dialog.dart';
import '../../core/utils/date_utils.dart';
import '../widgets/adaptive_layout.dart';
import '../widgets/responsive_table.dart';
import 'add_rows.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/entities/rate_card.dart';
import '../providers/app_providers.dart';

class RateCardScreen extends ConsumerStatefulWidget {
  const RateCardScreen({super.key});

  @override
  ConsumerState<RateCardScreen> createState() => _RateCardScreenState();
}

class _RateCardScreenState extends ConsumerState<RateCardScreen> {
  bool _deleted = false;

  Future<void> _showRateDialog(
    BuildContext context,
    WidgetRef ref, {
    RateCard? existing,
    required String currency,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final rateCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.paiseToDecimalString(existing.ratePaise)
          : '',
    );
    final orderCtrl = TextEditingController(
      text: '${existing?.sortOrder ?? 0}',
    );
    String? error;
    var start = DateTime.now();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          scrollable: true,
          title: Text(existing == null ? 'Add Work Type' : 'Edit Work Type'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Work Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Rate per Bag ($currency) *',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: orderCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Order'),
                      ),
                    ),
                  ],
                ),
                if (existing != null)
                  TextButton.icon(
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('New rate from ${AppDateUtils.formatDisplay(AppDateUtils.toIsoDate(start))}'),
                    onPressed: () async {
                      final day = await showDatePicker(
                        context: ctx, initialDate: start,
                        firstDate: DateTime(1900), lastDate: DateTime.now(),
                      );
                      if (day != null && ctx.mounted) setState(() => start = day);
                    },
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
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final paise =
                    CurrencyFormatter.tryParseRupeesToPaise(rateCtrl.text);
                if (paise == null || paise <= 0) {
                  setState(() => error = 'Enter a rate above zero.');
                  return;
                }
                final order = int.tryParse(orderCtrl.text.trim()) ?? 0;
                try {
                  if (existing == null) {
                    await ref.read(rateCardRepositoryProvider).create(
                          name: nameCtrl.text,
                          description: descCtrl.text,
                          ratePaise: paise,
                          sortOrder: order,
                        );
                  } else {
                    await ref.read(rateCardRepositoryProvider).update(
                          id: existing.id,
                          effectiveDate: paise == existing.ratePaise ? null : AppDateUtils.toIsoDate(start),
                          name: nameCtrl.text,
                          description: descCtrl.text,
                          ratePaise: paise,
                          sortOrder: order,
                        );
                  }
                  triggerDataRefresh(ref);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } on AppException catch (e) {
                  setState(() => error = e.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importFromExcel(
    BuildContext context,
    WidgetRef ref,
    List<RateCard> existingCards,
    String currency,
  ) async {
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select Excel File (.xlsx) with Work Rates',
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (picked == null || picked.files.single.path == null) return;

    final result = await ref
        .read(excelImportServiceProvider)
        .parseFile(picked.files.single.path!);

    if (!context.mounted) return;
    if (result.rates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No work rate columns detected. Include headers like "Work Type" and "Rate".',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import ${result.rates.length} Work Rate(s) from Excel'),
        content: SizedBox(
          width: 480,
          height: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Detected work types & rates (matching deleted types will be restored and rate changes apply from today):',
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: result.rates.length,
                  itemBuilder: (_, i) {
                    final r = result.rates[i];
                    return ListTile(
                      dense: true,
                      title: Text(r.name),
                      trailing: Text(
                        '${CurrencyFormatter.formatPaise(r.ratePaise, symbol: currency)}/bag',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    );
                  },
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
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Import Rates'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final repo = ref.read(rateCardRepositoryProvider);
    final byName = {for (final c in existingCards) c.name.toLowerCase(): c};
    var count = 0;

    for (final item in result.rates) {
      final existing = byName[item.name.toLowerCase()];
      if (existing != null) {
        await repo.update(
          id: existing.id,
          name: item.name,
          description: item.description ?? existing.description,
          ratePaise: item.ratePaise,
          sortOrder: existing.sortOrder,
        );
        if (existing.isArchived) await repo.setArchived(existing.id, false);
      } else {
        await repo.create(
          name: item.name,
          description: item.description,
          ratePaise: item.ratePaise,
          sortOrder: existingCards.length + count + 1,
        );
      }
      count++;
    }

    triggerDataRefresh(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Imported/updated $count work rate(s) from Excel.'),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRefreshTickProvider);
    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? '₹';

    return FutureBuilder<List<RateCard>>(
      future: ref.read(rateCardRepositoryProvider).getAll(includeArchived: true),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final cards = snapshot.data!;

        return AdaptivePageFrame(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Work Rates',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Select a work type to see its rate history.',
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      ReportButton(mill: ref.read(appSettingsProvider).valueOrNull?.millName ?? 'Rice Mill', title: 'Work Rates',
                        sections: () => [(
                          title: _deleted ? 'Deleted work types' : 'Active work types',
                          headers: ['Work Type','Description','Rate / bag ($currency)'],
                          rows: [for (final r in cards.where((r) => r.isArchived == _deleted))
                            <Object>[r.name,r.description ?? '-',r.ratePaise / 100]],
                        )]),
                      FilterChip(
                        label: const Text('Deleted'),
                        selected: _deleted,
                        onSelected: (value) => setState(() => _deleted = value),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Import Excel'),
                        onPressed: () =>
                            _importFromExcel(context, ref, cards, currency),
                      ),
                      FilledButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add Work Types'),
                        onPressed: () =>
                            addRows(context, cards.map((c) => c.name).toList(), workers: false),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: ResponsiveTable(
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('Actions')),
                          DataColumn(label: Text('Work Type')),
                          DataColumn(label: Text('Description')),
                          DataColumn(label: Text('Rate / Bag'), numeric: true),
                          DataColumn(label: Text('Status')),

                        ],
                        rows: cards.where((r) => r.isArchived == _deleted).map((r) {
                          void history() => showRateHistory(context, ref, r, currency);
                          return DataRow(
                            cells: [
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Rate History',
                                      icon: const Icon(Icons.history),
                                      onPressed: history,
                                    ),
                                    IconButton(
                                      tooltip: 'Edit Work Type',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _showRateDialog(
                                        context,
                                        ref,
                                        existing: r,
                                        currency: currency,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: r.isArchived ? 'Restore' : 'Delete Work Type',
                                      icon: Icon(
                                        r.isArchived
                                            ? Icons.unarchive_outlined
                                            : Icons.delete_outline,
                                        color: r.isArchived ? Colors.green : Colors.red,
                                      ),
                                      onPressed: () async {
                                        if (!r.isArchived) {
                                          final ok = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: Text('Delete ${r.name}?'),
                                              content: const Text('Remove from new work entries? Saved work and wages stay unchanged. You can restore it from Deleted.'),
                                              actions: [
                                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                                              ],
                                            ),
                                          );
                                          if (ok != true || !context.mounted) return;
                                        }
                                        await ref
                                            .read(rateCardRepositoryProvider)
                                            .setArchived(r.id, !r.isArchived);
                                        triggerDataRefresh(ref);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              DataCell(Text(r.name, style: const TextStyle(color: Color(0xff34683c), fontWeight: FontWeight.w600)), onTap: history),
                              DataCell(Text(r.description ?? '-'), onTap: history),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.ratePaise,
                                    symbol: currency,
                                  ),
                                ),
                                onTap: history,
                              ),
                              DataCell(
                                Text(r.isArchived ? 'Inactive' : 'Active'), onTap: history,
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
        ));
      },
    );
  }
}
