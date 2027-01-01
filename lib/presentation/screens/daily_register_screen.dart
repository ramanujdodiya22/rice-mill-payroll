import '../widgets/copy_absentees.dart';
import '../widgets/report_button.dart';
import '../widgets/adaptive_layout.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'keyboard_settings.dart';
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
import '../../domain/services/wage_calculator.dart';
import '../providers/app_providers.dart';

class DailyRegisterScreen extends ConsumerStatefulWidget {
  const DailyRegisterScreen({super.key});

  @override
  ConsumerState<DailyRegisterScreen> createState() =>
      _DailyRegisterScreenState();
}

class _DailyRegisterScreenState extends ConsumerState<DailyRegisterScreen> {
  String? _selectedRateCardId;
  final _workFocus = FocusNode();
  final _workText = TextEditingController();
  final _bagsCtrl = TextEditingController();
  final _remarkCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _workerSearch = FocusNode();
  final _bagsFocus = FocusNode();
  bool _showRemarkInput = false;
  int _workerColumns = 0;
  bool _savingColumns = false;

  Future<File> _columnsFile() async => File('${(await getApplicationSupportDirectory()).path}/worker_columns.txt');

  Future<void> _loadColumns() async {
    try {
      final value = int.tryParse(await (await _columnsFile()).readAsString());
      if (mounted && !_savingColumns && value != null && value >= 0 && value <= 5) {
        setState(() => _workerColumns = value);
      }
    } catch (_) { /* Default to Auto. */ }
  }

  Future<void> _setColumns(int value) async {
    setState(() { _workerColumns = value; _savingColumns = true; });
    try {
      final file = await _columnsFile();
      await file.parent.create(recursive: true);
      await file.writeAsString('$value', flush: true);
    } catch (_) {
      _showSnack('Could not save grid preference.', isError: true);
    } finally {
      if (mounted) setState(() => _savingColumns = false);
    }
  }

  // Local attendance state keyed by workDate so switching dates resets cleanly.
  String? _loadedDate;
  final Map<String, AttendanceStatus> _attendanceSelection = {};
  final Map<String, AttendanceStatus> _savedAttendanceBaseline = {};
  final Set<String> _dirtyInlineEntryIds = {};
  final Map<String, Future<void> Function(String? overrideReason)>
      _inlineCommitters = {};

  bool _attendanceTouched = false;
  bool _hasUnconfirmedWorkOnFreshDay = false;
  bool _markAbsentMode = true;
  bool _isSaving = false;
  late final UnsavedGuardCoordinator _unsavedGuard;

  @override
  void initState() {
    super.initState();
    _loadColumns();
    _unsavedGuard = ref.read(unsavedGuardProvider);
    _unsavedGuard.hasUnsavedChanges = _hasUnsavedChanges;
    _unsavedGuard.confirmLeave = _confirmDiscardIfUnsaved;
  }

  @override
  void dispose() {
    // The widget ref is no longer safe to read during teardown. Detach
    // using the coordinator captured while the screen was mounted.
    if (_unsavedGuard.hasUnsavedChanges == _hasUnsavedChanges) {
      _unsavedGuard.hasUnsavedChanges = null;
      _unsavedGuard.confirmLeave = null;
    }
    _workFocus.dispose();
    _workText.dispose();
    _bagsCtrl.dispose();
    _remarkCtrl.dispose();
    _searchCtrl.dispose();
    _workerSearch.dispose();
    _bagsFocus.dispose();
    super.dispose();
  }

  bool _hasUnsavedChanges() {
    if (!mounted) return false;
    if (_bagsCtrl.text.trim().isNotEmpty) return true;
    if (_dirtyInlineEntryIds.isNotEmpty) return true;
    if (_savedAttendanceBaseline.isEmpty) {
      return _attendanceTouched || _hasUnconfirmedWorkOnFreshDay;
    }
    if (_attendanceSelection.length != _savedAttendanceBaseline.length) {
      return true;
    }
    for (final entry in _attendanceSelection.entries) {
      if (_savedAttendanceBaseline[entry.key] != entry.value) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _confirmDiscardIfUnsaved() async {
    if (!_hasUnsavedChanges()) return true;
    if (!mounted) return true;

    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved Changes'),
        content: const Text(
          'Leave without saving your changes?',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Go Back'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Leave Without Saving'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<String?> _confirmModifyIfConfirmedDay(
    DailyRecord? record,
    String actionDescription,
  ) async {
    if (record?.status != DailyRecordStatus.finalized) return null;

    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Save changes?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${AppDateUtils.formatDisplay(record!.workDate)} is already saved. Save your changes?',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Optional note',
                  hintText: 'e.g., Corrected bag count or late worker',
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
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );

    if (confirmed != true) return null;
    final note = noteCtrl.text.trim();
    return note.isNotEmpty ? note : actionDescription;
  }

  void _syncAttendanceStateIfNeeded(
    String workDate,
    List<Worker> allWorkers,
    List<DailyAttendance> attendance,
    List<DailyWorkEntry> entries,
  ) {
    final attMap = {for (final a in attendance) a.workerId: a};
    _hasUnconfirmedWorkOnFreshDay =
        attendance.isEmpty && entries.isNotEmpty;

    if (_loadedDate == workDate) return;
    _loadedDate = workDate;
    _attendanceTouched = false;
    _dirtyInlineEntryIds.clear();
    _attendanceSelection.clear();
    _savedAttendanceBaseline.clear();

    final hasAnyRecorded = attendance.isNotEmpty;
    for (final w in allWorkers) {
      final rec = attMap[w.id];
      final isEligible = w.isEligibleOnDate(workDate);
      if (!isEligible && (rec == null || rec.status == AttendanceStatus.notRecorded || rec.status == AttendanceStatus.notApplicable)) continue;

      if (hasAnyRecorded) {
        final status = rec?.status ??
            (w.isOutsideEmploymentWindow(workDate)
                ? AttendanceStatus.notApplicable
                : AttendanceStatus.notRecorded);
        _savedAttendanceBaseline[w.id] = status;
        _attendanceSelection[w.id] = status;
      } else {
        // Fresh unrecorded day: DB remains Not Recorded until Save Day,
        // while UI defaults to Present in Mark Absent mode for speed.
        _attendanceSelection[w.id] = _markAbsentMode
            ? AttendanceStatus.present
            : AttendanceStatus.absent;
      }
    }
  }

  Future<void> _addWorkEntry(
    String workDate,
    DailyRecord? record,
    List<RateCard> rateCards,
  ) async {
    final rateId = _selectedRateCardId;
    if (rateId == null || !rateCards.any((r) => r.id == rateId)) {
      _showSnack('Choose a work name first.', isError: true);
      _workFocus.requestFocus();
      return;
    }

    final bags = int.tryParse(_bagsCtrl.text.trim());
    if (bags == null || bags <= 0) {
      _showSnack('Enter at least 1 bag.', isError: true);
      return;
    }

    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await _confirmModifyIfConfirmedDay(
        record,
        'Adding a work entry',
      );
      if (reason == null) return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).addWorkEntry(
            workDate: workDate,
            rateCardId: rateId,
            bagCount: bags,
            remarks: _showRemarkInput ? _remarkCtrl.text : null,
            overrideReason: reason,
          );
      if (!mounted) return;
      _selectedRateCardId = null;
      _workText.clear();
      _bagsCtrl.clear();
      _remarkCtrl.clear();
      _workFocus.requestFocus();
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<bool> _updateWorkEntryInline(
    DailyRecord? record,
    DailyWorkEntry entry, {
    required String rateCardId,
    required int bagCount,
    String? remarks,
    String? preConfirmedReason,
  }) async {
    if (bagCount <= 0) {
      _showSnack('Bags must be greater than 0.', isError: true);
      return false;
    }

    var reason = preConfirmedReason;
    if (reason == null && record?.status == DailyRecordStatus.finalized) {
      reason = await _confirmModifyIfConfirmedDay(
        record,
        'Updating "${entry.workTypeNameSnapshot}"',
      );
      if (reason == null) return false;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).updateWorkEntry(
            entryId: entry.id,
            rateCardId: rateCardId,
            bagCount: bagCount,
            remarks: remarks,
            overrideReason: reason,
          );
      _dirtyInlineEntryIds.remove(entry.id);
      triggerDataRefresh(ref);
      return true;
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
      return false;
    }
  }

  Future<void> _deleteWorkEntry(
    DailyRecord? record,
    DailyWorkEntry entry,
  ) async {
    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await _confirmModifyIfConfirmedDay(
        record,
        'Removing "${entry.workTypeNameSnapshot}" (${entry.bagCount} bags)',
      );
      if (reason == null) return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).deleteWorkEntry(
            entryId: entry.id,
            overrideReason: reason,
          );
      _dirtyInlineEntryIds.remove(entry.id);
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _openCrewDialog(
    DailyRecord? record,
    DailyWorkEntry entry,
    List<Worker> gridWorkers,
    List<String> currentCrewIds,
  ) async {
    final selected = currentCrewIds.toSet();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Choose Workers — ${entry.workTypeNameSnapshot}'),
          content: SizedBox(
            width: 480,
            height: 380,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose who did this work. Leave all boxes empty to share pay among everyone present.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: gridWorkers.map((w) {
                      final checked = selected.contains(w.id);
                      final status = _attendanceSelection[w.id];
                      final suffix = status == AttendanceStatus.present
                          ? ''
                          : ' (${status?.label ?? "Not Present"})';
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text('${w.workerCode} — ${w.name}$suffix'),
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

    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await _confirmModifyIfConfirmedDay(
        record,
        'Updating crew assignment for "${entry.workTypeNameSnapshot}"',
      );
      if (reason == null) return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).setCrewForEntry(
            entryId: entry.id,
            workerIds: selected.toList(),
            overrideReason: reason,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _saveDay(
    String workDate,
    DailyRecord? record,
  ) async {
    if (_bagsCtrl.text.trim().isNotEmpty) {
      _showSnack(
        'Add the bags or clear the box before saving.',
        isError: true,
      );
      return;
    }

    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await _confirmModifyIfConfirmedDay(
        record,
        'Saving changes to attendance or work entries',
      );
      if (reason == null) return;
    }

    setState(() => _isSaving = true);
    try {
      // Flush any uncommitted inline bag edits before saving the day.
      for (final entryId in _dirtyInlineEntryIds.toList()) {
        final committer = _inlineCommitters[entryId];
        if (committer != null) {
          await committer(reason);
        }
      }

      await ref.read(dailyOperationsRepositoryProvider).saveDay(
            workDate: workDate,
            attendanceByWorker: Map<String, AttendanceStatus>.from(
              _attendanceSelection,
            ),
            overrideReason: reason,
          );
      _loadedDate = null;
      _attendanceTouched = false;
      _dirtyInlineEntryIds.clear();
      triggerDataRefresh(ref);
      _showSnack('Day saved.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _shiftDate(String currentIso, int deltaDays) async {
    if (!await _confirmDiscardIfUnsaved()) return;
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
    final keys = ref.watch(keyProvider);
    ref.watch(dataRefreshTickProvider);
    final workDate = ref.watch(selectedWorkDateProvider);
    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? '₹';

    return FutureBuilder(
      key: ValueKey(workDate),
      future: Future.wait([
        ref.read(dailyOperationsRepositoryProvider).getDailyRecord(workDate),
        ref
            .read(dailyOperationsRepositoryProvider)
            .getWorkEntriesForDate(workDate),
        ref.read(rateCardRepositoryProvider).getAll(workDate: workDate),
        ref.read(workerRepositoryProvider).getAll(),
        ref
            .read(dailyOperationsRepositoryProvider)
            .getAttendanceForDate(workDate),
        ref.read(dailyOperationsRepositoryProvider).getCrewMapForDate(workDate),
      ]),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load Daily Register.'),
                const SizedBox(height: 8),
                Text(
                  snapshot.error.toString(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => setState(() {}),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final record = snapshot.data![0] as DailyRecord?;
        final entries = snapshot.data![1] as List<DailyWorkEntry>;
        final rateCards = snapshot.data![2] as List<RateCard>;
        final allWorkers = snapshot.data![3] as List<Worker>;
        final attendance = snapshot.data![4] as List<DailyAttendance>;
        final crewMap = snapshot.data![5] as Map<String, List<String>>;

        _syncAttendanceStateIfNeeded(workDate, allWorkers, attendance, entries);

        final gridWorkers = allWorkers
            .where((w) => _attendanceSelection.containsKey(w.id))
            .toList();

        final isSettled = record?.status == DailyRecordStatus.settled;
        final selectedRate = rateCards.where((r) => r.id == _selectedRateCardId).firstOrNull;
        final typedBags = int.tryParse(_bagsCtrl.text.trim()) ?? 0;
        final previewLineTotal = (selectedRate != null && typedBags > 0)
            ? typedBags * selectedRate.ratePaise
            : 0;

        final presentWorkersList = gridWorkers
            .where((w) => _attendanceSelection[w.id] == AttendanceStatus.present)
            .toList();
        final presentCount = presentWorkersList.length;
        final absentCount = gridWorkers
            .where((w) => _attendanceSelection[w.id] == AttendanceStatus.absent)
            .length;
        final otherCount = gridWorkers.length - presentCount - absentCount;

        final totalBags =
            entries.fold<int>(0, (sum, e) => sum + e.bagCount);
        final totalLabourPaise =
            entries.fold<int>(0, (sum, e) => sum + e.lineTotalPaise);

        // Accurate live individual wage preview (respecting work-specific crews!)
        final crewByEntry = {
          for (final e in crewMap.entries) e.key: e.value.toSet(),
        };
        final hasAnyCrew = crewByEntry.values.any((s) => s.isNotEmpty);
        Map<String, int> previewWagesByWorker = const {};
        String? crewValidationWarning;

        if (entries.isNotEmpty && presentWorkersList.isNotEmpty) {
          try {
            final dist = const WageCalculator().distributeEntriesWithCrews(
              entries: entries
                  .map(
                    (e) => (
                      id: e.id,
                      workTypeName: e.workTypeNameSnapshot,
                      lineTotalPaise: e.lineTotalPaise,
                    ),
                  )
                  .toList(),
              crewByEntry: crewByEntry,
              presentWorkers: presentWorkersList,
            );
            previewWagesByWorker = {
              for (final d in dist.entries) d.key: d.value.wagePaise,
            };
          } on ValidationException catch (e) {
            crewValidationWarning = e.message;
          }
        }

        final String perWorkerSummaryLabel;
        final String perWorkerSummaryValue;
        if (crewValidationWarning != null) {
          perWorkerSummaryLabel = 'Check Workers';
          perWorkerSummaryValue = 'Choose workers';
        } else if (hasAnyCrew && previewWagesByWorker.isNotEmpty) {
          final wages = presentWorkersList
              .map((w) => previewWagesByWorker[w.id] ?? 0)
              .toList()
            ..sort();
          perWorkerSummaryLabel = 'Pay per Worker';
          perWorkerSummaryValue = wages.first == wages.last
              ? CurrencyFormatter.workerPay(wages.first, symbol: currency)
              : '${CurrencyFormatter.workerPay(wages.first, symbol: currency)} – ${CurrencyFormatter.workerPay(wages.last, symbol: currency)}';
        } else {
          final estPerWorkerPaise =
              presentCount > 0 ? totalLabourPaise ~/ presentCount : 0;
          perWorkerSummaryLabel = 'Pay per Worker';
          perWorkerSummaryValue = CurrencyFormatter.workerPay(
            estPerWorkerPaise,
            symbol: currency,
          );
        }

        final searchQuery = _searchCtrl.text.trim().toLowerCase();
        final filteredWorkers = searchQuery.isEmpty
            ? gridWorkers
            : gridWorkers
                .where(
                  (w) =>
                      w.name.toLowerCase().contains(searchQuery) ||
                      w.workerCode.toLowerCase().contains(searchQuery),
                )
                .toList();

        void searchWork() {
          _workFocus.requestFocus();
          _workText.selection = TextSelection(baseOffset: 0, extentOffset: _workText.text.length);
        }

        return CallbackShortcuts(
          bindings: {
            if (!isSettled) keyChoices[keys[Hotkey.work]]!: searchWork,
            keyChoices[keys[Hotkey.worker]]!: () {
              _workerSearch.requestFocus();
              _searchCtrl.selection = TextSelection(baseOffset: 0, extentOffset: _searchCtrl.text.length);
            },
            if (!isSettled && !_isSaving)
              keyChoices[keys[Hotkey.day]]!: () => _saveDay(workDate, record),
          },
          child: Focus(
            autofocus: true,
            child: LayoutBuilder(builder: (_, bounds) {
              final textScale = AdaptiveLayout.fontScale(context);
              final width = bounds.maxWidth.clamp(320.0, double.infinity).toDouble();
              final stacked = AdaptiveLayout.stacksRegister(width, textScale);
              final height = bounds.maxHeight.clamp((stacked ? 1080.0 : 680.0) * textScale, double.infinity).toDouble();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  child: SizedBox(
                  width: width,
                  height: height,
                  child: Padding(
          padding: EdgeInsets.all(width < 900 ? 10 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Date selector + Settled status
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                            final nextIso = AppDateUtils.toIsoDate(picked);
                            if (nextIso == workDate) return;
                            if (!await _confirmDiscardIfUnsaved()) return;
                            _loadedDate = null;
                            ref.read(selectedWorkDateProvider.notifier).state =
                                nextIso;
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
                  ReportButton(mill: ref.read(appSettingsProvider).valueOrNull?.millName ?? 'Rice Mill',
                      title: 'Daily Register ${AppDateUtils.formatDisplay(workDate)}',
                      warning: _hasUnsavedChanges() ? 'Save this day before printing or exporting.'
                        : crewValidationWarning ?? (record == null || attendance.isEmpty
                            ? 'No saved attendance for this date.' : null),
                      sections: () => [
                        (title: 'Work done | $totalBags bags | ${CurrencyFormatter.formatPaise(totalLabourPaise, symbol: currency)}',
                         headers: ['No.','Work Type','Bags','Rate ($currency)','Amount ($currency)','Crew','Remarks'],
                         rows: [for (final (i, e) in entries.indexed) <Object>[
                           i+1,e.workTypeNameSnapshot,e.bagCount,e.ratePaiseSnapshot/100,e.lineTotalPaise/100,
                           (crewMap[e.id] ?? []).isEmpty ? 'All present' :
                             allWorkers.where((w) => crewMap[e.id]!.contains(w.id)).map((w) => w.workerCode).join(', '),
                           e.remarks ?? '-']]),
                        for (final status in AttendanceStatus.values)
                          if (gridWorkers.any((w) => _attendanceSelection[w.id] == status))
                            (title: '${status.label} (${gridWorkers.where((w) => _attendanceSelection[w.id] == status).length})',
                             headers: ['ID','Name','Attendance','Wage ($currency)'],
                             rows: [for (final w in gridWorkers.where((w) => _attendanceSelection[w.id] == status))
                               <Object>[w.workerCode,w.name,status.label,
                                 (attendance.where((a) => a.workerId == w.id).firstOrNull?.earnedWagePaise ?? 0) / 100]]),
                      ]),
                    if (isSettled)
                      Chip(
                      avatar: const Icon(Icons.lock, size: 16),
                      label: const Text('Paid'),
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
                    'This day is paid. Make changes in Payroll.',
                  ),
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: LayoutBuilder(builder: (context, entryBounds) {
                      final narrow = entryBounds.maxWidth < 700 * textScale;
                      final workWidth = narrow ? entryBounds.maxWidth :
                          _showRemarkInput ? entryBounds.maxWidth * .34 :
                          (entryBounds.maxWidth - 510 * textScale).clamp(entryBounds.maxWidth * .45, entryBounds.maxWidth).toDouble();
                      return Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: workWidth,
                          child: RawAutocomplete<RateCard>(
                            focusNode: _workFocus,
                            textEditingController: _workText,
                            displayStringForOption: (r) => '${r.name}  •  ${CurrencyFormatter.formatPaise(r.ratePaise, symbol: currency)}/bag',
                            optionsBuilder: (value) => rateCards.where((r) =>
                                CurrencyFormatter.matchesWork(r.name, r.ratePaise, value.text)),
                            onSelected: (r) {
                              setState(() => _selectedRateCardId = r.id);
                              _bagsFocus.requestFocus();
                            },
                            fieldViewBuilder: (_, controller, node, submit) => TextField(
                              controller: controller, focusNode: node,
                              style: const TextStyle(fontSize: 17),
                              onChanged: (_) => setState(() => _selectedRateCardId = null),
                              onEditingComplete: submit,
                              onTap: () => controller.selection = TextSelection(
                                baseOffset: 0, extentOffset: controller.text.length),
                              decoration: InputDecoration(
                                labelText: 'Work name or rate (${keys[Hotkey.work]})',
                                hintText: 'Try loading or 4.50',
                                contentPadding: const EdgeInsets.all(18),
                                suffixIcon: IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    controller.clear();
                                    setState(() => _selectedRateCardId = null);
                                    node.requestFocus();
                                  }),
                              ),
                            ),
                            optionsViewBuilder: (context, select, options) {
                              final items = options.toList();
                              final active = AutocompleteHighlightedOption.of(context);
                              return Align(alignment: Alignment.topLeft, child: Material(
                                elevation: 6, borderRadius: BorderRadius.circular(10),
                                child: SizedBox(width: workWidth, child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxHeight: 280),
                                  child: SingleChildScrollView(child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (var i=0; i<items.length; i++)
                                        Builder(builder: (ctx) {
                                          if (active == i) {
                                            WidgetsBinding.instance.addPostFrameCallback((_) {
                                              if (ctx.mounted) Scrollable.ensureVisible(ctx, alignment: .5);
                                            });
                                          }
                                          return ListTile(
                                            selected: active == i,
                                            selectedTileColor: Colors.green.shade50,
                                            title: Text(items[i].name),
                                            subtitle: Text(CurrencyFormatter.formatPaise(items[i].ratePaise, symbol: currency)),
                                            onTap: () => select(items[i]),
                                          );
                                        }),
                                    ],
                                  )),
                                )),
                              ));
                            },
                          ),
                        ),
                        SizedBox(
                          width: (136 * textScale).clamp(0.0, entryBounds.maxWidth).toDouble(),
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
                          SizedBox(
                            width: narrow ? entryBounds.maxWidth : entryBounds.maxWidth * .25,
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
                        FilledButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Add'),
                          onPressed: () =>
                              _addWorkEntry(workDate, record, rateCards),
                        ),
                      ],
                      );
                    }),
                  ),
                ),

              if (crewValidationWarning != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    border: Border.all(color: Colors.red.shade300),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    crewValidationWarning,
                    style: TextStyle(
                      color: Colors.red.shade900,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                ),

              const SizedBox(height: 12),

              // Main Split Area: Left = Inline Editable Work Table, Right = Compact Attendance Grid
              Expanded(
                child: Flex(
                  direction: stacked ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left: Work Entries Table
                    Expanded(
                      flex: !stacked && width >= 1450 * textScale ? 8 : 6,
                      child: Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Text(
                                'Work Done (${entries.length})',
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
                                        final crewIds =
                                            crewMap[e.id] ?? const [];
                                        return InlineWorkRow(
                                          rowNumber: idx + 1,
                                          key: ValueKey('${e.id}_${e.version}'),
                                          entry: e,
                                          rateCards: rateCards,
                                          currency: currency,
                                          isSettled: isSettled,
                                          crewCount: crewIds.length,
                                          onDirtyChanged: (dirty) {
                                            if (dirty) {
                                              _dirtyInlineEntryIds.add(e.id);
                                            } else {
                                              _dirtyInlineEntryIds.remove(e.id);
                                            }
                                          },
                                          registerCommitter: (cb) =>
                                              _inlineCommitters[e.id] = cb,
                                          onUpdate: (
                                            rateId,
                                            bags,
                                            remarks,
                                            preReason,
                                          ) =>
                                              _updateWorkEntryInline(
                                            record,
                                            e,
                                            rateCardId: rateId,
                                            bagCount: bags,
                                            remarks: remarks,
                                            preConfirmedReason: preReason,
                                          ),
                                          onEditCrew: () => _openCrewDialog(
                                            record,
                                            e,
                                            gridWorkers,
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
                    SizedBox(width: stacked ? 0 : 12, height: stacked ? 12 : 0),

                    // Right: Compact Searchable Attendance Grid
                    Expanded(
                      flex: 5,
                      child: Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                              child: LayoutBuilder(builder: (context, searchBounds) {
                                final narrow = searchBounds.maxWidth < 320 * textScale;
                                return Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  SizedBox(
                                    width: narrow ? searchBounds.maxWidth : searchBounds.maxWidth * .55,
                                    child: TextField(
                                      controller: _searchCtrl,
                                      focusNode: _workerSearch,
                                      decoration: InputDecoration(
                                        hintText: 'Worker (${keys[Hotkey.worker]})',
                                        prefixIcon: Icon(Icons.search, size: 18),
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  if (!isSettled && !_isSaving)
                                    PopupMenuButton<AttendanceStatus>(
                                      tooltip: 'Mark all workers',
                                      position: PopupMenuPosition.under,
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: AttendanceStatus.present,
                                          child: Text('All Present'),
                                        ),
                                        PopupMenuItem(
                                          value: AttendanceStatus.absent,
                                          child: Text('All Absent'),
                                        ),
                                      ],
                                      onSelected: (status) {
                                        if (_isSaving || _loadedDate != workDate) return;
                                        setState(() {
                                          _attendanceTouched = true;
                                          _searchCtrl.clear();
                                          for (final w in gridWorkers) {
                                            final current = _attendanceSelection[w.id];
                                            if (w.isEligibleOnDate(workDate) &&
                                                current != AttendanceStatus.notApplicable &&
                                                current != AttendanceStatus.noWork) {
                                              _attendanceSelection[w.id] = status;
                                            }
                                          }
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(22),
                                          border: Border.all(color: Theme.of(context).colorScheme.outline),
                                        ),
                                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                                          Text('Mark all'),
                                          Icon(Icons.arrow_drop_down, size: 20),
                                        ]),
                                      ),
                                    ),
                                  if (!isSettled && !_isSaving)
                                    CopyAbsentees(
                                      key: ValueKey('copy-$workDate'),
                                      target: workDate,
                                      eligible: {
                                        for (final w in gridWorkers)
                                          if (w.isEligibleOnDate(workDate) &&
                                              _attendanceSelection[w.id] != AttendanceStatus.noWork &&
                                              _attendanceSelection[w.id] != AttendanceStatus.notApplicable)
                                            w.id,
                                      },
                                      load: (day) async {
                                        final rows = await ref.read(dailyOperationsRepositoryProvider)
                                            .getAttendanceForDate(day);
                                        return {for (final a in rows) if (a.status == AttendanceStatus.absent) a.workerId};
                                      },
                                      apply: (eligible, absent) {
                                        if (_isSaving || _loadedDate != workDate ||
                                            ref.read(selectedWorkDateProvider) != workDate) return;
                                        setState(() {
                                          _attendanceTouched = true;
                                          _markAbsentMode = true;
                                          _searchCtrl.clear();
                                          for (final id in eligible) {
                                            _attendanceSelection[id] = absent.contains(id)
                                                ? AttendanceStatus.absent : AttendanceStatus.present;
                                          }
                                        });
                                        _showSnack('${absent.length} marked absent. Review and save the day.');
                                      },
                                    ),
                                ],
                                );
                              }),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Total: ${gridWorkers.length}  •  Present: $presentCount  •  Absent: $absentCount${otherCount > 0 ? "  •  Other: $otherCount" : ""}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(spacing: 12, runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                  DropdownButton<int>(
                                    value: _workerColumns,
                                    isDense: true,
                                    items: [for (var n = 0; n <= 5; n++) DropdownMenuItem(value: n, child: Text(n == 0 ? 'Rows: Auto' : '$n per row'))],
                                    onChanged: _savingColumns ? null : (value) { if (value != null) _setColumns(value); },
                                  ),
                                  if (!isSettled)
                                    for (final mode in [true, false])
                                      ChoiceChip(
                                        label: Text(mode ? 'Mark Absent' : 'Mark Present'),
                                        selected: _markAbsentMode == mode,
                                        onSelected: (_) => setState(() => _markAbsentMode = mode),
                                      ),
                                  ]),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: LayoutBuilder(builder: (context, gridBounds) {
                                final columns = AdaptiveLayout.attendanceColumns(gridBounds.maxWidth, textScale, _workerColumns);
                                return GridView.builder(
                                padding: const EdgeInsets.all(10),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns, mainAxisExtent: 86 * textScale,
                                  crossAxisSpacing: 6, mainAxisSpacing: 6),
                                itemCount: filteredWorkers.length,
                                itemBuilder: (context, idx) {
                                  final w = filteredWorkers[idx];
                                  final status = _attendanceSelection[w.id] ??
                                      AttendanceStatus.notRecorded;
                                  final isPresent =
                                      status == AttendanceStatus.present;
                                  final isSpecial =
                                      status == AttendanceStatus.noWork ||
                                          status ==
                                              AttendanceStatus.notApplicable ||
                                          status ==
                                              AttendanceStatus.notRecorded;
                                  final isLockedTile = isSettled ||
                                      status == AttendanceStatus.notApplicable;

                                  final isChecked = _markAbsentMode
                                      ? status == AttendanceStatus.absent
                                      : isPresent;

                                  final Color bgColor;
                                  final Color borderColor;
                                  if (isPresent) {
                                    bgColor = Colors.green.shade50;
                                    borderColor = Colors.green.shade300;
                                  } else if (status == AttendanceStatus.absent) {
                                    bgColor = Colors.red.shade50;
                                    borderColor = Colors.red.shade300;
                                  } else {
                                    bgColor = Colors.grey.shade100;
                                    borderColor = Colors.grey.shade300;
                                  }

                                  final previewWage =
                                      previewWagesByWorker[w.id] ?? 0;

                                  void toggleWorker() {
                                    setState(() {
                                      _attendanceTouched = true;
                                      _attendanceSelection[w.id] = isPresent
                                          ? AttendanceStatus.absent
                                          : AttendanceStatus.present;
                                    });
                                  }

                                  final compact = gridBounds.maxWidth / columns < 180 * textScale;
                                  return Tooltip(message: '${w.workerCode} ${w.name}', child: InkWell(
                                    onTap: isLockedTile ? null : toggleWorker,
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: bgColor,
                                        border: Border.all(color: borderColor),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        children: [
                                          if (!compact) Checkbox(
                                            value: isSpecial ? false : isChecked,
                                            tristate: isSpecial,
                                            activeColor: _markAbsentMode
                                                ? Colors.red.shade700
                                                : Colors.green.shade700,
                                            visualDensity: VisualDensity.compact,
                                            onChanged: isLockedTile
                                                ? null
                                                : (_) => toggleWorker(),
                                          ),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${w.workerCode} ${w.name}',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: isPresent
                                                        ? FontWeight.w600
                                                        : FontWeight.normal,
                                                  ),
                                                ),
                                                if (isPresent &&
                                                    totalLabourPaise > 0)
                                                  Text(
                                                    CurrencyFormatter
                                                        .workerPay(previewWage,
                                                      symbol: currency,
                                                    ),
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color:
                                                          Colors.green.shade800,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  )
                                                else if (isSpecial)
                                                  Text(
                                                    status.label,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color:
                                                          Colors.grey.shade700,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ));
                                },
                              );
                              }),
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
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: 28,
                        runSpacing: 8,
                        children: [
                          _summaryMetric('Total Bags', '$totalBags'),
                          _summaryMetric(
                            'Total Labour',
                            CurrencyFormatter.formatPaise(
                              totalLabourPaise,
                              symbol: currency,
                            ),
                          ),
                          _summaryMetric(
                            perWorkerSummaryLabel,
                            perWorkerSummaryValue,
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
                          label: Text('Save Day (${keys[Hotkey.day]})'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => _saveDay(workDate, record),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
                  ),
                ),
                ),
              );
            }),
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

class InlineWorkRow extends StatefulWidget {
  final int rowNumber;
  final DailyWorkEntry entry;
  final List<RateCard> rateCards;
  final String currency;
  final bool isSettled;
  final int crewCount;
  final void Function(bool isDirty) onDirtyChanged;
  final void Function(Future<void> Function(String? overrideReason))
      registerCommitter;
  final Future<bool> Function(
    String rateCardId,
    int bagCount,
    String? remarks,
    String? preConfirmedReason,
  ) onUpdate;
  final VoidCallback onEditCrew;
  final VoidCallback onDelete;

  const InlineWorkRow({
    this.rowNumber = 1,
    super.key,
    required this.entry,
    required this.rateCards,
    required this.currency,
    required this.isSettled,
    required this.crewCount,
    required this.onDirtyChanged,
    required this.registerCommitter,
    required this.onUpdate,
    required this.onEditCrew,
    required this.onDelete,
  });

  @override
  State<InlineWorkRow> createState() => InlineWorkRowState();
}

class InlineWorkRowState extends State<InlineWorkRow> {
  late final TextEditingController _bagsCtrl;
  late String _rateId;

  @override
  void initState() {
    super.initState();
    _bagsCtrl = TextEditingController(text: '${widget.entry.bagCount}');
    _rateId = widget.entry.rateCardId;
    widget.registerCommitter(_commitWithReason);
  }

  @override
  void dispose() {
    _bagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _commitWithReason(String? preReason) async {
    final bags = int.tryParse(_bagsCtrl.text.trim());
    if (bags != null && bags > 0 && bags != widget.entry.bagCount) {
      final ok = await widget.onUpdate(
        _rateId,
        bags,
        widget.entry.remarks,
        preReason,
      );
      if (!ok && mounted) {
        setState(() {
          _bagsCtrl.text = '${widget.entry.bagCount}';
          widget.onDirtyChanged(false);
        });
      }
    } else {
      _bagsCtrl.text = '${widget.entry.bagCount}';
      widget.onDirtyChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasRateInList = widget.rateCards.any((r) => r.id == _rateId);
    final scale = AdaptiveLayout.fontScale(context);
    final work = widget.isSettled || !hasRateInList
          ? Text(widget.entry.workTypeNameSnapshot)
          : DropdownButtonFormField<String>(
              value: _rateId,
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 4),
              ),
              items: widget.rateCards.map((r) => DropdownMenuItem(
                value: r.id,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(r.name, softWrap: true),
                ),
              )).toList(),
              onChanged: (v) async {
                if (v != null && v != _rateId) {
                  final prev = _rateId;
                  setState(() => _rateId = v);
                  final ok = await widget.onUpdate(
                    v, widget.entry.bagCount, widget.entry.remarks, null,
                  );
                  if (!ok && mounted) setState(() => _rateId = prev);
                }
              },
            );
    final bags = widget.isSettled
        ? _workMetric('Bags', '${widget.entry.bagCount}')
        : Focus(
            onFocusChange: (hasFocus) {
              if (!hasFocus) _commitWithReason(null);
            },
            child: TextField(
              controller: _bagsCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: const InputDecoration(
                labelText: 'Bags',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              onChanged: (txt) {
                final parsed = int.tryParse(txt.trim());
                widget.onDirtyChanged(parsed != widget.entry.bagCount);
              },
              onSubmitted: (_) => _commitWithReason(null),
            ),
          );
    final rate = _workMetric('Rate / bag',
      CurrencyFormatter.formatPaise(widget.entry.ratePaiseSnapshot, symbol: widget.currency));
    final amount = _workMetric('Amount',
      CurrencyFormatter.formatPaise(widget.entry.lineTotalPaise, symbol: widget.currency),
      bold: true);
    final number = Semantics(
      label: 'Work entry ${widget.rowNumber}',
      excludeSemantics: true,
      child: Text('#${widget.rowNumber}',
        style: TextStyle(color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700)),
    );
    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!widget.isSettled) ...[
          TextButton(
            onPressed: widget.onEditCrew,
            child: Text(widget.crewCount > 0 ? 'Crew (${widget.crewCount})' : 'Crew'),
          ),
          IconButton(
            tooltip: 'Remove entry ${widget.rowNumber}',
            onPressed: widget.onDelete,
            icon: const Icon(Icons.delete_outline, size: 19, color: Colors.red),
          ),
        ],
      ],
    );
    final title = Row(
      children: [
        SizedBox(width: 42 * scale, child: number),
        Expanded(child: work),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: LayoutBuilder(builder: (context, bounds) {
        final width = bounds.maxWidth;
        final narrow = width < 410 * scale;
        final inlineActions = width >= 560 * scale;
        final values = Row(
          children: [
            SizedBox(width: 118 * scale, child: bags),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: rate),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: amount),
            if (inlineActions && !widget.isSettled)
              SizedBox(width: 164 * scale, child: actions),
          ],
        );
        final remarks = widget.entry.remarks?.trim();
        if (width >= 800 * scale) {
          return Row(
            children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (remarks != null && remarks.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(left: 42 * scale),
                      child: Text(remarks),
                    ),
                ],
              )),
              const SizedBox(width: 12),
              SizedBox(width: (widget.isSettled ? 396.0 : 560.0) * scale, child: values),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            if (widget.entry.remarks?.trim().isNotEmpty == true)
              Padding(
                padding: EdgeInsets.only(left: 42 * scale, bottom: 6),
                child: Text(widget.entry.remarks!.trim()),
              ),
            const SizedBox(height: 6),
            if (narrow) ...[
              bags,
              const SizedBox(height: 8),
              Row(children: [
                Expanded(flex: 2, child: rate),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: amount),
              ]),
            ] else values,
            if (!inlineActions && !widget.isSettled) actions,
          ],
        );
      }),
    );
  }

  Widget _workMetric(String label, String value, {bool bold = false}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      ],
    );
  }
}
