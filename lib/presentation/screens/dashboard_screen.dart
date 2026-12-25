import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/daily_record.dart';
import '../../domain/entities/enums.dart';
import '../providers/app_providers.dart';
import '../widgets/stat_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataRefreshTickProvider);
    final settingsAsync = ref.watch(appSettingsProvider);
    final selectedDate = ref.watch(selectedWorkDateProvider);

    return FutureBuilder(
      future: Future.wait([
        ref.read(dailyOperationsRepositoryProvider).getDailyRecord(selectedDate),
        ref
            .read(dailyOperationsRepositoryProvider)
            .getDailyRecordsInRange(
              AppDateUtils.lastNDays(7).from,
              AppDateUtils.todayIso(),
            ),
        ref.read(workerRepositoryProvider).getAll(activeOnly: true),
        ref.read(adjustmentRepositoryProvider).getUnsettledUpTo(
              AppDateUtils.todayIso(),
            ),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final todayRecord = snapshot.data![0] as DailyRecord?;
        final recentRecords = snapshot.data![1] as List<DailyRecord>;
        final activeWorkers = snapshot.data![2] as List;
        final unsettledAdjs = snapshot.data![3] as List;

        final currency = settingsAsync.valueOrNull?.currencySymbol ?? '₹';

        return SingleChildScrollView(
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
                        'Operations Dashboard',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Selected Date: ${AppDateUtils.formatDisplay(selectedDate)}',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.add_task),
                        label: const Text('Go to Daily Entry'),
                        onPressed: () =>
                            ref.read(selectedNavIndexProvider.notifier).state = 1,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.how_to_reg),
                        label: const Text('Mark Attendance'),
                        onPressed: () =>
                            ref.read(selectedNavIndexProvider.notifier).state = 2,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      title: 'Selected Day Labour Total',
                      value: CurrencyFormatter.formatPaise(
                        todayRecord?.grandTotalPaise ?? 0,
                        symbol: currency,
                      ),
                      subtitle: '${todayRecord?.totalBags ?? 0} total bags',
                      icon: Icons.payments_outlined,
                      color: Colors.green.shade700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      title: 'Present Workers',
                      value: '${todayRecord?.presentCount ?? 0}',
                      subtitle: '${activeWorkers.length} active in roster',
                      icon: Icons.groups_outlined,
                      color: Colors.blue.shade700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      title: 'Day Status',
                      value: todayRecord?.status.label ?? 'Draft',
                      subtitle: todayRecord == null
                          ? 'No entries yet'
                          : 'Version ${todayRecord.version}',
                      icon: Icons.verified_outlined,
                      color: Colors.orange.shade700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      title: 'Pending Adjustments',
                      value: '${unsettledAdjs.length}',
                      subtitle: 'Unsettled advances/bonuses',
                      icon: Icons.account_balance_wallet_outlined,
                      color: Colors.purple.shade700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Recent 7 Days Activity',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (recentRecords.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No daily records in the last 7 days.'),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: DataTable(
                            columns: const [
                              DataColumn(label: Text('Date')),
                              DataColumn(label: Text('Status')),
                              DataColumn(label: Text('Bags'), numeric: true),
                              DataColumn(label: Text('Present'), numeric: true),
                              DataColumn(
                                label: Text('Daily Total'),
                                numeric: true,
                              ),
                              DataColumn(label: Text('Per-Worker Est.'), numeric: true),
                            ],
                            rows: recentRecords.map((r) {
                              final perWorker = r.presentCount > 0
                                  ? r.grandTotalPaise ~/ r.presentCount
                                  : 0;
                              return DataRow(
                                cells: [
                                  DataCell(
                                    Text(AppDateUtils.formatDisplay(r.workDate)),
                                  ),
                                  DataCell(_statusChip(r.status)),
                                  DataCell(Text('${r.totalBags}')),
                                  DataCell(Text('${r.presentCount}')),
                                  DataCell(
                                    Text(
                                      CurrencyFormatter.formatPaise(
                                        r.grandTotalPaise,
                                        symbol: currency,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      CurrencyFormatter.formatPaise(
                                        perWorker,
                                        symbol: currency,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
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

  Widget _statusChip(DailyRecordStatus status) {
    final Color color;
    switch (status) {
      case DailyRecordStatus.draft:
        color = Colors.grey;
      case DailyRecordStatus.finalized:
        color = Colors.blue;
      case DailyRecordStatus.settled:
        color = Colors.green;
    }
    return Chip(
      label: Text(status.label, style: const TextStyle(fontSize: 12)),
      backgroundColor: color.withValues(alpha: 0.14),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      visualDensity: VisualDensity.compact,
    );
  }
}
