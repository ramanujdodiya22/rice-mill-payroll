import 'package:rice_mill_payroll/presentation/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/domain/entities/daily_work_entry.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';
import 'package:rice_mill_payroll/domain/entities/rate_card.dart';
import 'package:rice_mill_payroll/presentation/screens/daily_register_screen.dart';
import 'package:rice_mill_payroll/presentation/widgets/responsive_table.dart';

void main() {
  const name = 'Unloading paddy directly into the paddy cleaner above fifteen bags height';
  final now = DateTime(2026, 1, 1);
  final rate = RateCard(
    id: 'r', name: name, ratePaise: 550, isArchived: false,
    sortOrder: 1, createdAt: now, updatedAt: now, version: 1,
    isDeleted: false, syncStatus: SyncStatus.pending,
  );
  final entry = DailyWorkEntry(
    id: 'e', dailyRecordId: 'd', workDate: '2026-01-01',
    rateCardId: 'r', workTypeNameSnapshot: name, ratePaiseSnapshot: 550,
    bagCount: 123456, lineTotalPaise: 67900800,
    createdAt: now, updatedAt: now, version: 1,
    isDeleted: false, syncStatus: SyncStatus.pending,
  );

  for (final factor in [1.0, 1.5, 2.0]) {
    testWidgets('Work row fits a narrow panel at text scale $factor', (tester) async {
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(factor)),
          child: child!,
        ),
        home: Scaffold(body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 350, child: SingleChildScrollView(
            child: InlineWorkRow(
              rowNumber: 4, entry: entry, rateCards: [rate], currency: '₹',
              isSettled: false, crewCount: 26,
              onDirtyChanged: (_) {}, registerCommitter: (_) {},
              onUpdate: (_, __, ___, ____) async => true,
              onEditCrew: () {}, onDelete: () {},
            ),
          )),
        )),
      ));
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(find.byType(TextField));
      expect(input.controller!.text, '123456');
      expect(input.decoration!.suffixText, isNull);
      expect(find.text(name), findsWidgets);
      expect(find.text('#4'), findsOneWidget);
      expect(find.byTooltip('Remove entry 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Settings tabs fill desktop and scroll on narrow windows', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: DefaultTabController(length: 5, child: SettingsTabs()),
    )));
    await tester.pumpAndSettle();
    expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isFalse);
    expect(tester.getCenter(find.text('Shortcuts')).dx, greaterThan(1500));
    tester.view.physicalSize = const Size(700, 600);
    await tester.pumpAndSettle();
    expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wide work row keeps entry number and values side by side', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
      width: 975,
      child: InlineWorkRow(
        rowNumber: 4, entry: entry, rateCards: [rate], currency: '₹',
        isSettled: false, crewCount: 26,
        onDirtyChanged: (_) {}, registerCommitter: (_) {},
        onUpdate: (_, __, ___, ____) async => true,
        onEditCrew: () {}, onDelete: () {},
      ),
    ))));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('#4')).dy,
      closeTo(tester.getCenter(find.byType(TextField)).dy, 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wide table can scroll horizontally', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
      width: 320,
      child: ResponsiveTable(child: DataTable(
        columns: List.generate(8, (i) => DataColumn(label: Text('Long heading $i'))),
        rows: [DataRow(cells: List.generate(8, (i) => DataCell(Text('Long value $i'))))],
      )),
    ))));
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
