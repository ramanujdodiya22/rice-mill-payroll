import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../providers/app_providers.dart';
import '../screens/daily_register_screen.dart';
import '../screens/payroll_screen.dart';
import '../screens/settings_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  bool _navigationInProgress = false;

  static const _navItems = <({String label, IconData icon})>[
    (label: 'Daily Register', icon: Icons.edit_calendar_outlined),
    (label: 'Payroll', icon: Icons.payments_outlined),
    (label: 'Settings', icon: Icons.settings_outlined),
  ];

  static const _screens = <Widget>[
    DailyRegisterScreen(),
    PayrollScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Daily Register is the only screen that owns the unsaved-changes guard.
  // Never let an old register callback block navigation from Payroll/Settings.
  Future<bool> _canLeaveCurrentScreen(int currentIdx) async {
    if (currentIdx != 0) return true;
    return ref.read(unsavedGuardProvider).canLeaveCurrentScreen();
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    if (_navigationInProgress || !mounted) return AppExitResponse.cancel;
    final canLeave =
        await _canLeaveCurrentScreen(ref.read(selectedNavIndexProvider));
    return canLeave ? AppExitResponse.exit : AppExitResponse.cancel;
  }

  Future<void> _selectNav(int idx) async {
    if (!mounted || _navigationInProgress) return;
    final currentIdx = ref.read(selectedNavIndexProvider);
    if (idx == currentIdx) return;

    _navigationInProgress = true;
    try {
      final canLeave = await _canLeaveCurrentScreen(currentIdx);
      if (!canLeave || !mounted) return;
      ref.read(selectedNavIndexProvider.notifier).state = idx;
    } finally {
      _navigationInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedIdx = ref.watch(selectedNavIndexProvider);
    final safeIdx = (selectedIdx >= 0 && selectedIdx < _screens.length)
        ? selectedIdx
        : 0;
    final settings = ref.watch(appSettingsProvider).valueOrNull;

    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 210,
            child: Material(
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
                          '100% Offline • Local Register',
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
                        final isSelected = idx == safeIdx;
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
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
                                fontSize: 14,
                              ),
                            ),
                            onTap: () => _selectNav(idx),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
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
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(child: Text(
                          'Sample data is loaded for evaluation. Clear it in Settings before live mill use.',
                          style: TextStyle(fontSize: 12),
                        )),
                        TextButton(
                          onPressed: () => _selectNav(2),
                          child: const Text('Open Settings'),
                        ),
                      ],
                    ),
                  ),
                Expanded(child: _screens[safeIdx]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
