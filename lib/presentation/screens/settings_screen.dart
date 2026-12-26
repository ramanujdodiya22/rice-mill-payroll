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
    return const DefaultTabController(
      length: 5,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(icon: Icon(Icons.groups_outlined), text: 'Workers'),
                Tab(icon: Icon(Icons.price_change_outlined), text: 'Work Rates'),
                Tab(icon: Icon(Icons.backup_outlined), text: 'Backup & General'),
                Tab(icon: Icon(Icons.history_edu_outlined), text: 'Change History'),
                Tab(icon: Icon(Icons.keyboard), text: "Shortcuts"),
              ],
            ),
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
