import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker.dart';
import '../providers/app_providers.dart';

class WorkersScreen extends ConsumerWidget {
  const WorkersScreen({super.key});

  Future<void> _showWorkerDialog(
    BuildContext context,
    WidgetRef ref, {
    Worker? existing,
  }) async {
    final codeCtrl = TextEditingController(text: existing?.workerCode ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    var joiningDate = existing?.joiningDate ?? AppDateUtils.todayIso();
    String? leavingDate = existing?.leavingDate;
    var status = existing?.status ?? WorkerStatus.active;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Worker' : 'Edit Worker'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: codeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Worker ID *',
                          hintText: 'W-37',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(labelText: 'Name *'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Phone (Optional)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<WorkerStatus>(
                        value: status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: WorkerStatus.values
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(
                          'Joining: ${AppDateUtils.formatDisplay(joiningDate)}',
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: AppDateUtils.parseIsoDate(joiningDate),
                            firstDate: DateTime(2010),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(
                              () => joiningDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.event_busy, size: 16),
                        label: Text(
                          leavingDate != null
                              ? 'Leaving: ${AppDateUtils.formatDisplay(leavingDate!)}'
                              : 'Set Leaving Date',
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: leavingDate != null
                                ? AppDateUtils.parseIsoDate(leavingDate!)
                                : DateTime.now(),
                            firstDate: DateTime(2010),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(
                              () => leavingDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),
                    ),
                    if (leavingDate != null)
                      IconButton(
                        tooltip: 'Clear Leaving Date',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => leavingDate = null),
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
                try {
                  if (existing == null) {
                    await ref.read(workerRepositoryProvider).create(
                          workerCode: codeCtrl.text,
                          name: nameCtrl.text,
                          phone: phoneCtrl.text,
                          joiningDate: joiningDate,
                          leavingDate: leavingDate,
                          status: status,
                        );
                  } else {
                    await ref.read(workerRepositoryProvider).update(
                          id: existing.id,
                          workerCode: codeCtrl.text,
                          name: nameCtrl.text,
                          phone: phoneCtrl.text,
                          joiningDate: joiningDate,
                          leavingDate: leavingDate,
                          status: status,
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

    return FutureBuilder<List<Worker>>(
      future: ref.read(workerRepositoryProvider).getAll(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final workers = snapshot.data!;

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Worker Roster & Membership',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${workers.length} workers • Historical attendance & payroll are always preserved.',
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.person_add),
                    label: const Text('Add Worker'),
                    onPressed: () => _showWorkerDialog(context, ref),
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
                          DataColumn(label: Text('Worker ID')),
                          DataColumn(label: Text('Name')),
                          DataColumn(label: Text('Phone')),
                          DataColumn(label: Text('Joining Date')),
                          DataColumn(label: Text('Leaving Date')),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('Edit')),
                        ],
                        rows: workers.map((w) {
                          return DataRow(
                            cells: [
                              DataCell(Text(w.workerCode)),
                              DataCell(Text(w.name)),
                              DataCell(
                                Text(
                                  w.phone?.isNotEmpty == true ? w.phone! : '-',
                                ),
                              ),
                              DataCell(
                                Text(AppDateUtils.formatDisplay(w.joiningDate)),
                              ),
                              DataCell(
                                Text(
                                  w.leavingDate != null
                                      ? AppDateUtils.formatDisplay(w.leavingDate!)
                                      : '-',
                                ),
                              ),
                              DataCell(
                                Chip(
                                  label: Text(
                                    w.status.label,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                              DataCell(
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _showWorkerDialog(
                                    context,
                                    ref,
                                    existing: w,
                                  ),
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
