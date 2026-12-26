import '../widgets/responsive_table.dart';
import '../widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/audit_log_entry.dart';
import '../providers/app_providers.dart';

class AuditLogScreen extends ConsumerWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataRefreshTickProvider);
    final fmt = DateFormat('dd MMM yyyy HH:mm:ss');

    return FutureBuilder<List<AuditLogEntry>>(
      future: ref.read(auditRepositoryProvider).getRecentLogs(limit: 250),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final logs = snapshot.data!;

        return AdaptivePageFrame(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Audit Trail & Governance History',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const Text(
                'Persistent log of finalizations, edits to finalized records, settlements, adjustments, and backups.',
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Card(
                  child: logs.isEmpty
                      ? const Center(child: Text('No audit events recorded yet.'))
                      : SingleChildScrollView(
                          child: ResponsiveTable(child: DataTable(
                              columns: const [
                                DataColumn(label: Text('Timestamp')),
                                DataColumn(label: Text('Action')),
                                DataColumn(label: Text('Entity')),
                                DataColumn(label: Text('Target Date')),
                                DataColumn(label: Text('Reason')),
                              ],
                              rows: logs.map((l) {
                                return DataRow(
                                  cells: [
                                    DataCell(Text(fmt.format(l.timestamp))),
                                    DataCell(Text(l.actionType)),
                                    DataCell(Text(l.entityType)),
                                    DataCell(Text(l.targetDate ?? '-')),
                                    DataCell(Text(l.reason)),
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
