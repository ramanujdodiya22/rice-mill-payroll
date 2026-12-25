import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exceptions.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/daily_attendance.dart';
import '../../domain/entities/daily_record.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/worker.dart';
import '../../domain/services/wage_calculator.dart';
import '../providers/app_providers.dart';
import '../widgets/reason_prompt_dialog.dart';

class AttendanceScreen extends ConsumerWidget {
  const AttendanceScreen({super.key});

  Future<void> _setStatus(
    BuildContext context,
    WidgetRef ref, {
    required DailyRecord? record,
    required String workDate,
    required String workerId,
    required AttendanceStatus status,
  }) async {
    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await showReasonPromptDialog(
        context,
        title: 'Edit Finalized Attendance',
        message:
            'This date is Finalized. Changing attendance requires a mandatory audit reason.',
      );
      if (reason == null) return;
    }

    try {
      await ref.read(dailyOperationsRepositoryProvider).setWorkerAttendance(
            workDate: workDate,
            workerId: workerId,
            status: status,
            overrideReason: reason,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _markAllPresent(
    BuildContext context,
    WidgetRef ref,
    DailyRecord? record,
    String workDate,
  ) async {
    String? reason;
    if (record?.status == DailyRecordStatus.finalized) {
      reason = await showReasonPromptDialog(
        context,
        title: 'Mark All Present on Finalized Day',
        message: 'Provide a reason for bulk updating this Finalized date.',
      );
      if (reason == null) return;
    }
    try {
      await ref.read(dailyOperationsRepositoryProvider).markAllEligiblePresent(
            workDate: workDate,
            overrideReason: reason,
          );
      triggerDataRefresh(ref);
    } on AppException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _finalizeDay(
    BuildContext context,
    WidgetRef ref,
    String workDate,
  ) async {
    try {
      await ref.read(dailyOperationsRepositoryProvider).finalizeDay(workDate);
      triggerDataRefresh(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Daily record finalized successfully.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on AppException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataRefreshTickProvider);
    final workDate = ref.watch(selectedWorkDateProvider);
    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? '₹';
    const wageCalc = WageCalculator();

    return FutureBuilder(
      future: Future.wait([
        ref.read(dailyOperationsRepositoryProvider).getDailyRecord(workDate),
        ref.read(workerRepositoryProvider).getAll(),
        ref
            .read(dailyOperationsRepositoryProvider)
            .getAttendanceForDate(workDate),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final record = snapshot.data![0] as DailyRecord?;
        final workers = snapshot.data![1] as List<Worker>;
        final attendance = snapshot.data![2] as List<DailyAttendance>;
        final attByWorker = {for (final a in attendance) a.workerId: a};

        final isSettled = record?.status == DailyRecordStatus.settled;
        final isFinalized = record?.status == DailyRecordStatus.finalized;

        final distributedSum = attendance.fold<int>(
          0,
          (sum, a) => sum + a.earnedWagePaise,
        );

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
                        'Attendance & Wage Distribution',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 14),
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
                      const SizedBox(width: 10),
                      Chip(label: Text(record?.status.label ?? 'Draft')),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      if (!isSettled)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.done_all),
                          label: const Text('Mark All Present'),
                          onPressed: () =>
                              _markAllPresent(context, ref, record, workDate),
                        ),
                      if (!isSettled && !isFinalized)
                        FilledButton.icon(
                          icon: const Icon(Icons.lock_outline),
                          label: const Text('Finalize Day'),
                          onPressed: () => _finalizeDay(context, ref, workDate),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                color: Colors.green.shade50,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Daily Grand Total: ${CurrencyFormatter.formatPaise(record?.grandTotalPaise ?? 0, symbol: currency)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Present: ${record?.presentCount ?? 0}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Sum Distributed: ${CurrencyFormatter.formatPaise(distributedSum, symbol: currency)} (Exact Paise Match)',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.green.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: SizedBox(
                      width: double.infinity,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('ID')),
                          DataColumn(label: Text('Worker Name')),
                          DataColumn(label: Text('Attendance Status')),
                          DataColumn(label: Text('Earned Wage'), numeric: true),
                        ],
                        rows: workers.map((w) {
                          final rec = attByWorker[w.id];
                          final effective = wageCalc.resolveEffectiveStatus(
                            worker: w,
                            workDate: workDate,
                            recordedStatus: rec?.status,
                          );
                          final isOutside = w.isOutsideEmploymentWindow(workDate);

                          return DataRow(
                            cells: [
                              DataCell(Text(w.workerCode)),
                              DataCell(Text(w.name)),
                              DataCell(
                                isSettled || isOutside
                                    ? Text(effective.label)
                                    : SegmentedButton<AttendanceStatus>(
                                        showSelectedIcon: false,
                                        selected: {effective},
                                        segments: const [
                                          ButtonSegment(
                                            value: AttendanceStatus.present,
                                            label: Text('Present'),
                                          ),
                                          ButtonSegment(
                                            value: AttendanceStatus.absent,
                                            label: Text('Absent'),
                                          ),
                                          ButtonSegment(
                                            value: AttendanceStatus.noWork,
                                            label: Text('No Work'),
                                          ),
                                          ButtonSegment(
                                            value: AttendanceStatus.notRecorded,
                                            label: Text('Not Rec.'),
                                          ),
                                        ],
                                        onSelectionChanged: (sel) {
                                          _setStatus(
                                            context,
                                            ref,
                                            record: record,
                                            workDate: workDate,
                                            workerId: w.id,
                                            status: sel.first,
                                          );
                                        },
                                      ),
                              ),
                              DataCell(
                                Text(
                                  CurrencyFormatter.formatPaise(
                                    rec?.earnedWagePaise ?? 0,
                                    symbol: currency,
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
