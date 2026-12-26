import '../widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';

import 'keyboard_settings.dart';
import 'audit_log_screen.dart';
import 'backup_settings_screen.dart';
import 'rate_card_screen.dart';
import 'workers_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: const SettingsTabs(),
          ),
          Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                WorkersScreen(),
                RateCardScreen(),
                BackupSettingsScreen(),
                AuditLogScreen(),
                KeyboardSettings(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsTabs extends StatelessWidget {
  const SettingsTabs({super.key});

  @override
  Widget build(BuildContext context) {
    final scale = AdaptiveLayout.fontScale(context);
    return LayoutBuilder(builder: (context, bounds) {
      final scroll = bounds.maxWidth < 5 * (160 * scale + 32);
            return TabBar(
              isScrollable: scroll,
              tabAlignment: scroll ? TabAlignment.start : TabAlignment.fill,
              tabs: [
                Tab(height: 72 * scale, icon: Icon(Icons.groups_outlined), text: 'Workers'),
                Tab(height: 72 * scale, icon: Icon(Icons.price_change_outlined), text: 'Work Rates'),
                Tab(height: 72 * scale, icon: Icon(Icons.backup_outlined), text: 'Backup & General'),
                Tab(height: 72 * scale, icon: Icon(Icons.history_edu_outlined), text: 'Change History'),
                Tab(height: 72 * scale, icon: Icon(Icons.keyboard), text: "Shortcuts"),
              ],
            );
    });
  }
}
