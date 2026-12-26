import '../widgets/report_button.dart';
import '../widgets/adaptive_layout.dart';
import '../widgets/responsive_table.dart';
import 'add_rows.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'keyboard_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker.dart';
import '../providers/app_providers.dart';

enum _WorkerFilter { active, archived, all }

class WorkersScreen extends ConsumerStatefulWidget {
  const WorkersScreen({super.key});

  @override
  ConsumerState<WorkersScreen> createState() => _WorkersScreenState();
}

class _WorkersScreenState extends ConsumerState<WorkersScreen> {
  _WorkerFilter _filter = _WorkerFilter.active;

  Future<void> _showWorkerDialog(
    BuildContext context, {
    Worker? existing,
  }) async {
    final keys = ref.read(keyProvider);
    final enterNext = keys[Hotkey.next] == 'Enter';
    final codeCtrl = TextEditingController(text: existing?.workerCode ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    var joiningDate = existing?.joiningDate ?? AppDateUtils.todayIso();
    String? leavingDate = existing?.leavingDate;
    var status = existing?.status ?? WorkerStatus.active;
    String? error;
    var saving = false;
    final codeFocus = FocusNode();

    final route = DialogRoute<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> save(bool another) async {
            if (saving) return;
            setDialogState(() => saving = true);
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
            if (!mounted) return;
            triggerDataRefresh(ref);
            if (!ctx.mounted) return;
            if (!another) {
              Navigator.of(ctx).pop();
              return;
            }
            codeCtrl.clear();
            nameCtrl.clear();
            phoneCtrl.clear();
            setDialogState(() {
              status = WorkerStatus.active;
              leavingDate = null;
              joiningDate = AppDateUtils.todayIso();
              error = null;
              saving = false;
            });
            codeFocus.requestFocus();
          } on AppException catch (e) {
            if (ctx.mounted) setDialogState(() {
              error = e.message;
              saving = false;
            });
          } finally {
            if (ctx.mounted && saving) setDialogState(() => saving = false);
          }
        }
        return CallbackShortcuts(
          bindings: {
            if (existing == null && !enterNext)
              keyChoices[keys[Hotkey.next]]!: () => save(true),
            keyChoices[keys[Hotkey.save]]!: () => save(false),
          },
          child: AlertDialog(
          scrollable: true,
          title: Text(existing == null ? 'Add Worker' : 'Edit Worker'),
          content: AbsorbPointer(absorbing: saving, child: SizedBox(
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
                        autofocus: true,
                        focusNode: codeFocus,
                        textInputAction: TextInputAction.next,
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
                        onSubmitted: existing != null || enterNext ? (_) => save(existing == null) : null,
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
                        onSubmitted: existing != null || enterNext ? (_) => save(existing == null) : null,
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
                                child: Text(
                                  s == WorkerStatus.inactive
                                      ? 'Inactive'
                                      : s.label,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDialogState(() => status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
Wrap(spacing: 8, runSpacing: 8,
                  children: [

                      OutlinedButton.icon(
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
                            setDialogState(
                              () => joiningDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),



                      OutlinedButton.icon(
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
                            setDialogState(
                              () => leavingDate = AppDateUtils.toIsoDate(picked),
                            );
                          }
                        },
                      ),

                    if (leavingDate != null)
                      IconButton(
                        tooltip: 'Clear Leaving Date',
                        icon: const Icon(Icons.clear),
                        onPressed: () =>
                            setDialogState(() => leavingDate = null),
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
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            if (existing == null)
              OutlinedButton(
                onPressed: saving ? null : () => save(true),
                child: Text('Save & next (${keys[Hotkey.next]})'),
              ),
            FilledButton(
              onPressed: saving ? null : () => save(false),
              child: Text('Save (${keys[Hotkey.save]})'),
            ),
          ],
        ),
        );
        },
      ),
    );
    await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    codeFocus.dispose();
    codeCtrl.dispose();
    nameCtrl.dispose();
    phoneCtrl.dispose();
  }

  Future<void> _deleteWorker(Worker worker) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${worker.name}?'),
        content: Text(
          '${worker.workerCode} (${worker.name}) has no attendance, wage, or payment history and will be permanently deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref
          .read(workerRepositoryProvider)
          .deleteWorkerPermanently(worker.id);
      triggerDataRefresh(ref);
      _showSnack('Deleted ${worker.workerCode} (${worker.name}).');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _archiveWorker(Worker worker) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${worker.name}?'),
        content: Text(
          '${worker.workerCode} (${worker.name}) will be removed from new attendance lists. Past attendance, wages and payments will stay. Restore from Inactive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(workerRepositoryProvider).archiveWorker(worker.id);
      triggerDataRefresh(ref);
      _showSnack('Removed ${worker.workerCode} (${worker.name}).');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _restoreWorker(Worker worker) async {
    try {
      await ref.read(workerRepositoryProvider).restoreWorker(worker.id);
      triggerDataRefresh(ref);
      _showSnack('Restored ${worker.workerCode} (${worker.name}) to active roster.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _bulkDeleteUnused(
    List<Worker> workers,
    Map<String, bool> historyMap,
  ) async {
    final unused = workers.where((w) => historyMap[w.id] != true).toList();
    if (unused.isEmpty) {
      _showSnack('All workers have historical records (none are unused).');
      return;
    }

    final selectedIds = unused.map((w) => w.id).toSet();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Delete Unused Workers'),
          content: SizedBox(
            width: 480,
            height: 380,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Only workers with zero attendance, wage, adjustment, or payment history are listed. Selected workers will be permanently deleted.',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => setDialogState(
                        () => selectedIds.addAll(unused.map((w) => w.id)),
                      ),
                      child: const Text('Select All'),
                    ),
                    TextButton(
                      onPressed: () =>
                          setDialogState(() => selectedIds.clear()),
                      child: const Text('Clear Selection'),
                    ),
                    const Spacer(),
                    Text(
                      '${selectedIds.length} of ${unused.length} selected',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: ListView.builder(
                    itemCount: unused.length,
                    itemBuilder: (_, i) {
                      final w = unused[i];
                      final checked = selectedIds.contains(w.id);
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text('${w.workerCode} — ${w.name}'),
                        onChanged: (v) {
                          setDialogState(() {
                            if (v == true) {
                              selectedIds.add(w.id);
                            } else {
                              selectedIds.remove(w.id);
                            }
                          });
                        },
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
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: selectedIds.isEmpty
                  ? null
                  : () => Navigator.of(ctx).pop(true),
              child: Text('Delete ${selectedIds.length} Worker(s)'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    try {
      final deleted = await ref
          .read(workerRepositoryProvider)
          .bulkDeleteUnusedWorkers(selectedIds.toList());
      triggerDataRefresh(ref);
      _showSnack('Permanently deleted $deleted unused worker(s).');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _importFromExcel(List<Worker> existingWorkers) async {
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select Excel File (.xlsx) with Workers',
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (picked == null || picked.files.single.path == null) return;

    final result = await ref
        .read(excelImportServiceProvider)
        .parseFile(picked.files.single.path!);

    if (!mounted) return;
    if (result.workers.isEmpty) {
      _showSnack(
        'No worker columns detected. Include a header like "Worker Name" or "Name".',
        isError: true,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import ${result.workers.length} Worker(s) from Excel'),
        content: SizedBox(
          width: 480,
          height: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Detected workers (existing IDs/names will be skipped to preserve records):',
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: result.workers.length,
                  itemBuilder: (_, i) {
                    final w = result.workers[i];
                    return ListTile(
                      dense: true,
                      title: Text(w.name),
                      subtitle: Text(
                        'ID: ${w.workerCode ?? "Auto"} • Phone: ${w.phone ?? "-"}',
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
            child: const Text('Import Workers'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final repo = ref.read(workerRepositoryProvider);
    final existingCodes =
        existingWorkers.map((w) => w.workerCode.toLowerCase()).toSet();
    final existingNames =
        existingWorkers.map((w) => w.name.toLowerCase()).toSet();
    var nextIndex = existingWorkers.length + 1;
    var added = 0;

    for (final item in result.workers) {
      var code = item.workerCode;
      if (code == null || code.isEmpty) {
        do {
          code = 'W-${nextIndex.toString().padLeft(2, '0')}';
          nextIndex++;
        } while (existingCodes.contains(code.toLowerCase()));
      }
      if (existingCodes.contains(code.toLowerCase()) ||
          existingNames.contains(item.name.toLowerCase())) {
        continue;
      }
      await repo.create(
        workerCode: code,
        name: item.name,
        phone: item.phone,
        joiningDate: item.joiningDate,
      );
      existingCodes.add(code.toLowerCase());
      existingNames.add(item.name.toLowerCase());
      added++;
    }

    triggerDataRefresh(ref);
    _showSnack('Imported $added new worker(s) from Excel.');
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
    final keys = ref.watch(keyProvider);
    ref.watch(dataRefreshTickProvider);

    return FutureBuilder(
      future: Future.wait([
        ref.read(workerRepositoryProvider).getAll(),
        ref.read(workerRepositoryProvider).getWorkersWithHistoryMap(),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final allWorkers = snapshot.data![0] as List<Worker>;
        final historyMap = snapshot.data![1] as Map<String, bool>;

        final activeCount =
            allWorkers.where((w) => w.status == WorkerStatus.active).length;
        final archivedCount = allWorkers.length - activeCount;
        final unusedCount =
            allWorkers.where((w) => historyMap[w.id] != true).length;

        final filtered = allWorkers.where((w) {
          switch (_filter) {
            case _WorkerFilter.active:
              return w.status == WorkerStatus.active;
            case _WorkerFilter.archived:
              return w.status == WorkerStatus.inactive;
            case _WorkerFilter.all:
              return true;
          }
        }).toList();

        return CallbackShortcuts(
          bindings: {
            keyChoices[keys[Hotkey.add]]!: () => addRows(context, allWorkers.map((w) => w.workerCode).toList(), workers: true),
          },
          child: Focus(
            autofocus: true,
            child: AdaptivePageFrame(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Workers',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '$activeCount active • $archivedCount archived • $unusedCount unused (deletable)',
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      ReportButton(mill: ref.read(appSettingsProvider).valueOrNull?.millName ?? 'Rice Mill', title: 'Workers - ${_filter.name}',
                          sections: () => [(
                            title: '${filtered.length} workers',
                            headers: ['ID','Name','Phone','Joining date','Leaving date','Status'],
                            rows: [for (final w in filtered) <Object>[w.workerCode,w.name,w.phone ?? '-',
                              AppDateUtils.formatDisplay(w.joiningDate),
                              w.leavingDate == null ? '-' : AppDateUtils.formatDisplay(w.leavingDate!),
                              w.status == WorkerStatus.active ? 'Active' : 'Inactive']],
                          )]),
                        if (unusedCount > 0)
                        OutlinedButton.icon(
                          icon: const Icon(
                            Icons.delete_sweep_outlined,
                            color: Colors.red,
                          ),
                          label: Text('Delete Unused ($unusedCount)'),
                          onPressed: () =>
                              _bulkDeleteUnused(allWorkers, historyMap),
                        ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Import Excel'),
                        onPressed: () => _importFromExcel(allWorkers),
                      ),
                      FilledButton.icon(
                        icon: const Icon(Icons.person_add),
                        label: Text('Add Workers (${keys[Hotkey.add]})'),
                        onPressed: () => addRows(context, allWorkers.map((w) => w.workerCode).toList(), workers: true),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: [
                  for (final item in [
                    (_WorkerFilter.active, 'Active ($activeCount)'),
                    (_WorkerFilter.archived, 'Inactive ($archivedCount)'),
                    (_WorkerFilter.all, 'All (${allWorkers.length})'),
                  ])
                    ChoiceChip(
                      label: Text(item.$2),
                      selected: _filter == item.$1,
                      onSelected: (_) => setState(() => _filter = item.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Card(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text('No workers in this view.'),
                        )
                      : SingleChildScrollView(
                          child: ResponsiveTable(
                      child: DataTable(
                              columns: const [
                                DataColumn(label: Text('Actions')),
                                DataColumn(label: Text('Worker ID')),
                                DataColumn(label: Text('Name')),
                                DataColumn(label: Text('Phone')),
                                DataColumn(label: Text('Joining Date')),
                                DataColumn(label: Text('Leaving Date')),
                                DataColumn(label: Text('Status')),

                              ],
                              rows: filtered.map((w) {
                                final hasHistory = historyMap[w.id] ?? false;
                                final isArchived =
                                    w.status == WorkerStatus.inactive;
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Edit Worker',
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                            onPressed: () => _showWorkerDialog(
                                              context,
                                              existing: w,
                                            ),
                                          ),
                                          if (!hasHistory)
                                            IconButton(
                                              tooltip: 'Delete Unused Worker',
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                color: Colors.red,
                                              ),
                                              onPressed: () =>
                                                  _deleteWorker(w),
                                            )
                                          else if (!isArchived)
                                            IconButton(
                                              tooltip:
                                                  'Delete Worker',
                                              icon: const Icon(
                                                Icons.delete_outline, color: Colors.red,
                                              ),
                                              onPressed: () =>
                                                  _archiveWorker(w),
                                            )
                                          else
                                            IconButton(
                                              tooltip:
                                                  'Make Active',
                                              icon: const Icon(
                                                Icons.unarchive_outlined,
                                                color: Colors.green,
                                              ),
                                              onPressed: () =>
                                                  _restoreWorker(w),
                                            ),
                                        ],
                                      ),
                                    ),
                                    DataCell(Text(w.workerCode)),
                                    DataCell(Text(w.name)),
                                    DataCell(
                                      Text(
                                        w.phone?.isNotEmpty == true
                                            ? w.phone!
                                            : '-',
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        AppDateUtils.formatDisplay(
                                          w.joiningDate,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        w.leavingDate != null
                                            ? AppDateUtils.formatDisplay(
                                                w.leavingDate!,
                                              )
                                            : '-',
                                      ),
                                    ),
                                    DataCell(
                                      Chip(
                                        label: Text(
                                          isArchived ? 'Inactive' : 'Active',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        visualDensity: VisualDensity.compact,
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
        )),
          ),
        );
      },
    );
  }
}
