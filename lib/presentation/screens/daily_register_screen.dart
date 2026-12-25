import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/daily_attendance.dart';
import '../../domain/entities/daily_record.dart';
import '../../domain/entities/daily_work_entry.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/rate_card.dart';
import '../../domain/entities/worker.dart';
import '../providers/app_providers.dart';

class DailyRegisterScreen extends ConsumerStatefulWidget {
  const DailyRegisterScreen({super.key});

  @override
  ConsumerState<DailyRegisterScreen> createState() =>
      _DailyRegisterScreenState();
}

class _DailyRegisterScreenState extends ConsumerState<DailyRegisterScreen> {
  String? _selectedRateCardId;
  final _bagsCtrl = TextEditingController();
  final _remarkCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _bagsFocus = FocusNode();
  bool _showRemarkInput = false;

  // Local checkbox state keyed by workDate so switching dates resets cleanly.
  String? _loadedDate;
  final Map<String, bool> _presentSelection = {};
  bool _markAbsentMode = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _bagsCtrl.dispose();
    _remarkCtrl.dispose();
    _searchCtrl.dispose();
    _bagsFocus.dispose();
    super.dispose();
  }

  void _syncAttendanceStateIfNeeded(
    String workDate,
    List<Worker> workers,
    List<DailyAttendance> attendance,
  ) {
    if (_loadedDate == workDate) return;
    _loadedDate = workDate;
    _presentSelection.clear();
    final attMap = {for (final a in attendance) a.workerId: a};
    final hasAnyRecorded = attendance.isNotEmpty;
    for (final w in workers) {
      if (w.isOutsideEmploymentWindow(workDate) ||
          w.status != WorkerStatus.active) {
        continue;
      }
      final rec = attMap[w.id];
      if (!hasAnyRecorded && _markAbsentMode) {
        // On a fresh day in "Mark Absent" mode, assume all eligible workers are
        // present until the operator checks the absent ones (DB stays Not Recorded until Save Day).
        _presentSelection[w.id] = true;
      } else {
        _presentSelection[w.id] = rec?.status == AttendanceStatus.present;
      }
    }
  }

  Future<void> _addWorkEntry(
    String workDate,
    DailyRecord? record,
    List<RateCard> rateCards,
  ) async {
    final rateId = _selectedRateCardId ??
        (rateCards.isNotEmpty ? rateCards.first.id : null);
    if (rateId == null) return;

    final bags = int.tryParse(_bagsCtrl.text.trim());
    if (bags == null || bags <= 0) {
      _showSnack('Enter a valid positive number of bags.', isError: true);
      return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).addWorkEntry(
            workDate: workDate,
            rateCardId: rateId,
            bagCount: bags,
            remarks: _showRemarkInput ? _remarkCtrl.text : null,
            overrideReason: record?.status == DailyRecordStatus.finalized
                ? 'Updated work entry in Daily Register'
                : null,
          );
      _bagsCtrl.clear();
      _remarkCtrl.clear();
      _bagsFocus.requestFocus();
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _updateWorkEntryInline(
    DailyRecord? record,
    DailyWorkEntry entry, {
    required String rateCardId,
    required int bagCount,
    String? remarks,
  }) async {
    if (bagCount <= 0) {
      _showSnack('Bags must be greater than 0.', isError: true);
      return;
    }
    try {
      await ref.read(dailyOperationsRepositoryProvider).updateWorkEntry(
            entryId: entry.id,
            rateCardId: rateCardId,
            bagCount: bagCount,
            remarks: remarks,
            overrideReason: record?.status == DailyRecordStatus.finalized
                ? 'Inline edit in Daily Register'
                : null,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _deleteWorkEntry(
    DailyRecord? record,
    DailyWorkEntry entry,
  ) async {
    try {
      await ref.read(dailyOperationsRepositoryProvider).deleteWorkEntry(
            entryId: entry.id,
            overrideReason: record?.status == DailyRecordStatus.finalized
                ? 'Removed work entry in Daily Register'
                : null,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _openCrewDialog(
    DailyRecord? record,
    DailyWorkEntry entry,
    List<Worker> eligibleWorkers,
    List<String> currentCrewIds,
  ) async {
    final selected = currentCrewIds.toSet();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Assign Workers — ${entry.workTypeNameSnapshot}'),
          content: SizedBox(
            width: 480,
            height: 380,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Leave all unchecked to split across all present workers (default). Check specific workers if only a smaller crew did this job.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: eligibleWorkers.map((w) {
                      final checked = selected.contains(w.id);
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text('${w.workerCode} — ${w.name}'),
                        onChanged: (v) {
                          setDialogState(() {
                            if (v == true) {
                              selected.add(w.id);
                            } else {
                              selected.remove(w.id);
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
            OutlinedButton(
              onPressed: () {
                selected.clear();
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Use All Present'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;

    try {
      await ref.read(dailyOperationsRepositoryProvider).setCrewForEntry(
            entryId: entry.id,
            workerIds: selected.toList(),
            overrideReason: record?.status == DailyRecordStatus.finalized
                ? 'Updated job crew in Daily Register'
                : null,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _saveDay(
    String workDate,
    List<Worker> eligibleWorkers,
  ) async {
    setState(() => _isSaving = true);
    try {
      final map = <String, AttendanceStatus>{};
      for (final w in eligibleWorkers) {
        map[w.id] = (_presentSelection[w.id] ?? false)
            ? AttendanceStatus.present
            : AttendanceStatus.absent;
      }
      await ref.read(dailyOperationsRepositoryProvider).saveDay(
            workDate: workDate,
            attendanceByWorker: map,
          );
      _loadedDate = null; // Force clean sync on refresh
      triggerDataRefresh(ref);
      _showSnack('Day saved and wages calculated.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _shiftDate(String currentIso, int deltaDays) {
    final dt = AppDateUtils.parseIsoDate(currentIso);
    final next = DateTime(dt.year, dt.month, dt.day + deltaDays);
    _loadedDate = null;
    ref.read(selectedWorkDateProvider.notifier).state =
        AppDateUtils.toIsoDate(next);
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
        ref.read(workerRepositoryProvider).getAll(),
        ref
            .read(dailyOperationsRepositoryProvider)
            .getAttendanceForDate(workDate),
        ref.read(dailyOperationsRepositoryProvider).getCrewMapForDate(workDate),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final record = snapshot.data![0] as DailyRecord?;
        final entries = snapshot.data![1] as List<DailyWorkEntry>;
        final rateCards = snapshot.data![2] as List<RateCard>;
        final allWorkers = snapshot.data![3] as List<Worker>;
        final attendance = snapshot.data![4] as List<DailyAttendance>;
        final crewMap = snapshot.data![5] as Map<String, List<String>>;

        final eligibleWorkers =
            allWorkers.where((w) => w.isEligibleOnDate(workDate)).toList();
        _syncAttendanceStateIfNeeded(workDate, allWorkers, attendance);

        final isSettled = record?.status == DailyRecordStatus.settled;
        final activeRateId = rateCards.any((r) => r.id == _selectedRateCardId)
            ? _selectedRateCardId
            : (rateCards.isNotEmpty ? rateCards.first.id : null);
        final selectedRate =
            rateCards.where((r) => r.id == activeRateId).firstOrNull;
        final typedBags = int.tryParse(_bagsCtrl.text.trim()) ?? 0;
        final previewLineTotal = (selectedRate != null && typedBags > 0)
            ? typedBags * selectedRate.ratePaise
            : 0;

        final presentCount = eligibleWorkers
            .where((w) => _presentSelection[w.id] ?? false)
            .length;
        final absentCount = eligibleWorkers.length - presentCount;

        final totalBags =
            entries.fold<int>(0, (sum, e) => sum + e.bagCount);
        final totalLabourPaise =
            entries.fold<int>(0, (sum, e) => sum + e.lineTotalPaise);
        final estPerWorkerPaise =
            presentCount > 0 ? totalLabourPaise ~/ presentCount : 0;

        final searchQuery = _searchCtrl.text.trim().toLowerCase();
        final filteredWorkers = searchQuery.isEmpty
            ? eligibleWorkers
            : eligibleWorkers
                .where(
                  (w) =>
                      w.name.toLowerCase().contains(searchQuery) ||
                      w.workerCode.toLowerCase().contains(searchQuery),
                )
                .toList();

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Date selector + Settled status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Daily Register',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        tooltip: 'Previous Day',
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => _shiftDate(workDate, -1),
                      ),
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
                            _loadedDate = null;
                            ref.read(selectedWorkDateProvider.notifier).state =
                                AppDateUtils.toIsoDate(picked);
                          }
                        },
                      ),
                      IconButton(
                        tooltip: 'Next Day',
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => _shiftDate(workDate, 1),
                      ),
                    ],
                  ),
                  if (isSettled)
                    Chip(
                      avatar: const Icon(Icons.lock, size: 16),
                      label: const Text('Settled (Locked)'),
                      backgroundColor: Colors.amber.shade100,
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Quick Work Entry Bar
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
                    'Wages for this date are already paid/settled. To make a correction, add an adjustment in Payroll.',
                  ),
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            value: activeRateId,
                            decoration: const InputDecoration(
                              labelText: 'Work Type',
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
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: _bagsCtrl,
                            focusNode: _bagsFocus,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Bags',
                            ),
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) =>
                                _addWorkEntry(workDate, record, rateCards),
                          ),
                        ),
                        if (_showRemarkInput) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _remarkCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Optional Remark / Truck No.',
                              ),
                              onSubmitted: (_) =>
                                  _addWorkEntry(workDate, record, rateCards),
                            ),
                          ),
                        ] else
                          TextButton.icon(
                            icon: const Icon(Icons.note_add_outlined, size: 16),
                            label: const Text('Remark'),
                            onPressed: () =>
                                setState(() => _showRemarkInput = true),
                          ),
                        const SizedBox(width: 12),
                        Text(
                          CurrencyFormatter.formatPaise(
                            previewLineTotal,
                            symbol: currency,
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Add'),
                          onPressed: () =>
                              _addWorkEntry(workDate, record, rateCards),
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 12),

              // Main Split Area: Left = Inline Editable Work Table, Right = Compact Attendance Grid
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left: Work Entries Table
                    Expanded(
                      flex: 6,
                      child: Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Text(
                                'Work Entries (${entries.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: entries.isEmpty
                                  ? const Center(
                                      child: Text(
                                        'No work entries yet. Select a work type and enter bags above.',
                                      ),
                                    )
                                  : ListView.separated(
                                      padding: const EdgeInsets.all(8),
                                      itemCount: entries.length,
                                      separatorBuilder: (_, __) =>
                                          const Divider(height: 1),
                                      itemBuilder: (context, idx) {
                                        final e = entries[idx];
                                        final crewIds = crewMap[e.id] ?? const [];
                                        return _InlineWorkRow(
                                          key: ValueKey('${e.id}_${e.version}'),
                                          entry: e,
                                          rateCards: rateCards,
                                          currency: currency,
                                          isSettled: isSettled,
                                          crewCount: crewIds.length,
                                          onUpdate: (rateId, bags, remarks) =>
                                              _updateWorkEntryInline(
                                            record,
                                            e,
                                            rateCardId: rateId,
                                            bagCount: bags,
                                            remarks: remarks,
                                          ),
                                          onEditCrew: () => _openCrewDialog(
                                            record,
                                            e,
                                            eligibleWorkers,
                                            crewIds,
                                          ),
                                          onDelete: () =>
                                              _deleteWorkEntry(record, e),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Right: Compact Searchable Attendance Grid
                    Expanded(
                      flex: 5,
                      child: Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _searchCtrl,
                                      decoration: const InputDecoration(
                                        hintText: 'Search worker...',
                                        prefixIcon: Icon(Icons.search, size: 18),
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (!isSettled)
                                    OutlinedButton(
                                      onPressed: () {
                                        setState(() {
                                          for (final w in eligibleWorkers) {
                                            _presentSelection[w.id] = true;
                                          }
                                        });
                                      },
                                      child: const Text('All Present'),
                                    ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total: ${eligibleWorkers.length}  •  Present: $presentCount  •  Absent: $absentCount',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                  if (!isSettled)
                                    SegmentedButton<bool>(
                                      showSelectedIcon: false,
                                      style: const ButtonStyle(
                                        visualDensity: VisualDensity.compact,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      segments: const [
                                        ButtonSegment(
                                          value: true,
                                          label: Text(
                                            'Mark Absent',
                                            style: TextStyle(fontSize: 11),
                                          ),
                                        ),
                                        ButtonSegment(
                                          value: false,
                                          label: Text(
                                            'Mark Present',
                                            style: TextStyle(fontSize: 11),
                                          ),
                                        ),
                                      ],
                                      selected: {_markAbsentMode},
                                      onSelectionChanged: (sel) {
                                        setState(() {
                                          _markAbsentMode = sel.first;
                                        });
                                      },
                                    ),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: GridView.builder(
                                padding: const EdgeInsets.all(10),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  childAspectRatio: 3.3,
                                  crossAxisSpacing: 6,
                                  mainAxisSpacing: 6,
                                ),
                                itemCount: filteredWorkers.length,
                                itemBuilder: (context, idx) {
                                  final w = filteredWorkers[idx];
                                  final isPresent =
                                      _presentSelection[w.id] ?? false;
                                  final isChecked =
                                      _markAbsentMode ? !isPresent : isPresent;

                                  final bgColor = isPresent
                                      ? Colors.green.shade50
                                      : Colors.red.shade50;
                                  final borderColor = isPresent
                                      ? Colors.green.shade300
                                      : Colors.red.shade300;

                                  return InkWell(
                                    onTap: isSettled
                                        ? null
                                        : () => setState(() {
                                              _presentSelection[w.id] =
                                                  !isPresent;
                                            }),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: bgColor,
                                        border: Border.all(color: borderColor),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        children: [
                                          Checkbox(
                                            value: isChecked,
                                            activeColor: _markAbsentMode
                                                ? Colors.red.shade700
                                                : Colors.green.shade700,
                                            visualDensity: VisualDensity.compact,
                                            onChanged: isSettled
                                                ? null
                                                : (v) => setState(() {
                                                      final checked =
                                                          v ?? false;
                                                      _presentSelection[w.id] =
                                                          _markAbsentMode
                                                              ? !checked
                                                              : checked;
                                                    }),
                                          ),
                                          Expanded(
                                            child: Text(
                                              '${w.workerCode} ${w.name}',
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: isChecked
                                                    ? FontWeight.w600
                                                    : FontWeight.normal,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Bottom Summary & Primary Save Day Button
              Card(
                color: Colors.green.shade50,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          _summaryMetric('Total Bags', '$totalBags'),
                          const SizedBox(width: 28),
                          _summaryMetric(
                            'Total Labour',
                            CurrencyFormatter.formatPaise(
                              totalLabourPaise,
                              symbol: currency,
                            ),
                          ),
                          const SizedBox(width: 28),
                          _summaryMetric(
                            'Est. / Present Worker',
                            CurrencyFormatter.formatPaise(
                              estPerWorkerPaise,
                              symbol: currency,
                            ),
                          ),
                        ],
                      ),
                      if (!isSettled)
                        FilledButton.icon(
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline),
                          label: const Text('Save Day'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => _saveDay(workDate, eligibleWorkers),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryMetric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.green.shade900,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _InlineWorkRow extends StatefulWidget {
  final DailyWorkEntry entry;
  final List<RateCard> rateCards;
  final String currency;
  final bool isSettled;
  final int crewCount;
  final Future<void> Function(String rateCardId, int bagCount, String? remarks)
      onUpdate;
  final VoidCallback onEditCrew;
  final VoidCallback onDelete;

  const _InlineWorkRow({
    super.key,
    required this.entry,
    required this.rateCards,
    required this.currency,
    required this.isSettled,
    required this.crewCount,
    required this.onUpdate,
    required this.onEditCrew,
    required this.onDelete,
  });

  @override
  State<_InlineWorkRow> createState() => _InlineWorkRowState();
}

class _InlineWorkRowState extends State<_InlineWorkRow> {
  late final TextEditingController _bagsCtrl;
  late String _rateId;

  @override
  void initState() {
    super.initState();
    _bagsCtrl = TextEditingController(text: '${widget.entry.bagCount}');
    _rateId = widget.entry.rateCardId;
  }

  @override
  void dispose() {
    _bagsCtrl.dispose();
    super.dispose();
  }

  void _commitBags() {
    final bags = int.tryParse(_bagsCtrl.text.trim());
    if (bags != null && bags > 0 && bags != widget.entry.bagCount) {
      widget.onUpdate(_rateId, bags, widget.entry.remarks);
    } else {
      _bagsCtrl.text = '${widget.entry.bagCount}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasRateInList = widget.rateCards.any((r) => r.id == _rateId);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: widget.isSettled || !hasRateInList
                ? Text(widget.entry.workTypeNameSnapshot)
                : DropdownButtonFormField<String>(
                    value: _rateId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.symmetric(horizontal: 6),
                    ),
                    items: widget.rateCards
                        .map(
                          (r) => DropdownMenuItem(
                            value: r.id,
                            child: Text(
                              r.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null && v != _rateId) {
                        setState(() => _rateId = v);
                        widget.onUpdate(
                          v,
                          widget.entry.bagCount,
                          widget.entry.remarks,
                        );
                      }
                    },
                  ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 82,
            child: widget.isSettled
                ? Text(
                    '${widget.entry.bagCount} bags',
                    textAlign: TextAlign.right,
                  )
                : Focus(
                    onFocusChange: (hasFocus) {
                      if (!hasFocus) _commitBags();
                    },
                    child: TextField(
                      controller: _bagsCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.right,
                      decoration: const InputDecoration(
                        suffixText: 'bags',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                      ),
                      onSubmitted: (_) => _commitBags(),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 72,
            child: Text(
              CurrencyFormatter.formatPaise(
                widget.entry.ratePaiseSnapshot,
                symbol: widget.currency,
              ),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 90,
            child: Text(
              CurrencyFormatter.formatPaise(
                widget.entry.lineTotalPaise,
                symbol: widget.currency,
              ),
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          const SizedBox(width: 6),
          if (!widget.isSettled) ...[
            TextButton(
              onPressed: widget.onEditCrew,
              child: Text(
                widget.crewCount > 0 ? 'Crew (${widget.crewCount})' : 'Crew',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            IconButton(
              tooltip: 'Remove Row',
              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
              onPressed: widget.onDelete,
            ),
          ],
        ],
      ),
    );
  }
}
