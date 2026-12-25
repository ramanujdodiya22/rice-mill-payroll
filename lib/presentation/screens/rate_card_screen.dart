import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/entities/rate_card.dart';
import '../providers/app_providers.dart';

class RateCardScreen extends ConsumerWidget {
  const RateCardScreen({super.key});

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

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Work Type' : 'Edit Work Type'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Work Type Name *'),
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
                          labelText: 'Per-Bag Rate ($currency) *',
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
                  setState(() => error = 'Enter a valid positive rate.');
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Master Rate Card',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Updating a rate never alters historical work entries (rate snapshots are preserved).',
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Add Work Type'),
                    onPressed: () =>
                        _showRateDialog(context, ref, currency: currency),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: SizedBox(
                      width: double.infinity,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('Work Type')),
                          DataColumn(label: Text('Description')),
                          DataColumn(label: Text('Rate / Bag'), numeric: true),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('Actions')),
                        ],
                        rows: cards.map((r) {
                          return DataRow(
                            cells: [
                              DataCell(Text(r.name)),
                              DataCell(Text(r.description ?? '-')),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    r.ratePaise,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(r.isArchived ? 'Archived' : 'Active'),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _showRateDialog(
                                        context,
                                        ref,
                                        existing: r,
                                        currency: currency,
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        r.isArchived
                                            ? Icons.unarchive_outlined
                                            : Icons.archive_outlined,
                                      ),
                                      onPressed: () async {
                                        await ref
                                            .read(rateCardRepositoryProvider)
                                            .setArchived(r.id, !r.isArchived);
                                        triggerDataRefresh(ref);
                                      },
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
