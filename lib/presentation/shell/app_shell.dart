import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../providers/app_providers.dart';
import '../screens/advances_ledger_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/audit_log_screen.dart';
import '../screens/backup_settings_screen.dart';
import '../screens/daily_entry_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/payroll_settlements_screen.dart';
import '../screens/rate_card_screen.dart';
import '../screens/workers_screen.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const _navItems = <({String label, IconData icon})>[
    (label: 'Dashboard', icon: Icons.dashboard_outlined),
    (label: 'Daily Entry', icon: Icons.add_box_outlined),
    (label: 'Attendance', icon: Icons.how_to_reg_outlined),
    (label: 'Advances & Ledger', icon: Icons.account_balance_wallet_outlined),
    (label: 'Payroll & Settlements', icon: Icons.payments_outlined),
    (label: 'Rate Card', icon: Icons.price_change_outlined),
    (label: 'Workers', icon: Icons.groups_outlined),
    (label: 'Audit Log', icon: Icons.history_edu_outlined),
    (label: 'Backup & Settings', icon: Icons.settings_outlined),
  ];

  static const _screens = <Widget>[
    DashboardScreen(),
    DailyEntryScreen(),
    AttendanceScreen(),
    AdvancesLedgerScreen(),
    PayrollSettlementsScreen(),
    RateCardScreen(),
    WorkersScreen(),
    AuditLogScreen(),
    BackupSettingsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedIdx = ref.watch(selectedNavIndexProvider);
    final settings = ref.watch(appSettingsProvider).valueOrNull;

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 240,
            color: AppTheme.sidebarBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settings?.millName ?? 'Rice Mill Payroll',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '100% Offline • SQLite',
                        style: TextStyle(
                          color: Colors.green.shade200,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12),
                Expanded(
                  child: ListView.builder(
                    itemCount: _navItems.length,
                    itemBuilder: (context, idx) {
                      final item = _navItems[idx];
                      final isSelected = idx == selectedIdx;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        child: ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          selected: isSelected,
                          selectedTileColor: AppTheme.primaryGreen,
                          leading: Icon(
                            item.icon,
                            color: isSelected ? Colors.white : Colors.white70,
                            size: 20,
                          ),
                          title: Text(
                            item.label,
                            style: TextStyle(
                              color: isSelected ? Colors.white : Colors.white70,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              fontSize: 13,
                            ),
                          ),
                          onTap: () => ref
                              .read(selectedNavIndexProvider.notifier)
                              .state = idx,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                if (settings?.hasSampleData == true)
                  Container(
                    width: double.infinity,
                    color: Colors.amber.shade100,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sample data is currently loaded for evaluation. Clear it before recording live mill payroll.',
                          style: TextStyle(fontSize: 13),
                        ),
                        TextButton(
                          onPressed: () => ref
                              .read(selectedNavIndexProvider.notifier)
                              .state = 8,
                          child: const Text('Go to Clear Sample Data'),
                        ),
                      ],
                    ),
                  ),
                Expanded(child: _screens[selectedIdx]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
