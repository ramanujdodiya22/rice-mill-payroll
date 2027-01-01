import 'package:rice_mill_payroll/domain/entities/enums.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/domain/entities/app_settings.dart';
import 'package:rice_mill_payroll/domain/entities/daily_attendance.dart';
import 'package:rice_mill_payroll/domain/entities/daily_record.dart';
import 'package:rice_mill_payroll/domain/entities/daily_work_entry.dart';
import 'package:rice_mill_payroll/domain/entities/payroll_models.dart';
import 'package:rice_mill_payroll/domain/entities/rate_card.dart';
import 'package:rice_mill_payroll/domain/entities/worker.dart';
import 'package:rice_mill_payroll/domain/repositories/daily_operations_repository.dart';
import 'package:rice_mill_payroll/domain/repositories/payroll_repository.dart';
import 'package:rice_mill_payroll/domain/repositories/rate_card_repository.dart';
import 'package:rice_mill_payroll/domain/repositories/worker_repository.dart';
import 'package:rice_mill_payroll/presentation/providers/app_providers.dart';
import 'package:rice_mill_payroll/presentation/screens/daily_register_screen.dart';
import 'package:rice_mill_payroll/presentation/screens/payroll_screen.dart';
import 'package:rice_mill_payroll/presentation/screens/settings_screen.dart';
import 'package:rice_mill_payroll/presentation/shell/app_shell.dart';

class _DailyRepo implements DailyOperationsRepository {
  bool failLoad = false;
  bool loadEmpty = false;
  int loadCount = 0;

  @override
  Future<DailyRecord?> getDailyRecord(String workDate) {
    loadCount++;
    if (failLoad) {
      return Future.error(StateError('Database unavailable'));
    }
    if (loadEmpty) return Future.value(null);
    return Completer<DailyRecord?>().future;
  }

  @override
  Future<List<DailyWorkEntry>> getWorkEntriesForDate(String workDate) async =>
      [];

  @override
  Future<List<DailyAttendance>> getAttendanceForDate(String workDate) async =>
      [];

  @override
  Future<Map<String, List<String>>> getCrewMapForDate(String workDate) async =>
      {};

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _RatesRepo implements RateCardRepository {
  @override
  Future<List<RateCard>> getAll({bool includeArchived = false, String? workDate}) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _WorkersRepo implements WorkerRepository {
  final List<Worker> workers;
  _WorkersRepo([this.workers = const []]);
  @override
  Future<List<Worker>> getAll({bool activeOnly = false}) async => workers;

  @override
  Future<Map<String, bool>> getWorkersWithHistoryMap() =>
      Completer<Map<String, bool>>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _PayrollRepo implements PayrollRepository {
  @override
  Future<List<PayrollSummaryRow>> generatePayrollPreview({
    required String fromDate,
    required String toDate,
  }) =>
      Completer<List<PayrollSummaryRow>>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

ProviderContainer _container(_DailyRepo daily, [List<Worker> workers = const []]) => ProviderContainer(
      overrides: [
        dailyOperationsRepositoryProvider.overrideWithValue(daily),
        rateCardRepositoryProvider.overrideWithValue(_RatesRepo()),
        workerRepositoryProvider.overrideWithValue(_WorkersRepo(workers)),
        payrollRepositoryProvider.overrideWithValue(_PayrollRepo()),
        appSettingsProvider.overrideWith((ref) async => const AppSettings(
              millName: 'Test Mill',
              currencySymbol: '₹',
              autoDailyBackupEnabled: false,
              hasSampleData: false,
            )),
      ],
    );

Future<void> _mount(WidgetTester tester, ProviderContainer container) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: AppShell()),
  ));
  await tester.pump();
}

Future<void> _nav(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(ListTile, label));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('Mark all dropdown updates attendance in both directions', (tester) async {
    final workers = [
      for (final id in ['A', 'B'])
        Worker(id: id, workerCode: id, name: 'Worker $id', joiningDate: '2020-01-01',
          status: WorkerStatus.active, createdAt: DateTime(2020), updatedAt: DateTime(2020),
          version: 1, isDeleted: false, syncStatus: SyncStatus.pending),
    ];
    await _mount(tester, _container(_DailyRepo()..loadEmpty = true, workers));
    await tester.pumpAndSettle();
    for (final absent in [true, false]) {
      final button = find.text('Mark all');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('All Present'), findsOneWidget);
      expect(find.text('All Absent'), findsOneWidget);
      await tester.tap(find.text(absent ? 'All Absent' : 'All Present'));
      await tester.pumpAndSettle();
      expect(find.textContaining(absent ? 'Absent: 2' : 'Present: 2'), findsWidgets);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('navbar remains responsive after leaving register and idle payroll',
      (tester) async {
    final container = _container(_DailyRepo());
    await _mount(tester, container);

    final guard = container.read(unsavedGuardProvider);
    expect(guard.hasUnsavedChanges, isNotNull);
    expect(find.byType(DailyRegisterScreen), findsOneWidget);

    await _nav(tester, 'Payroll');
    expect(find.byType(PayrollScreen), findsOneWidget);
    expect(guard.hasUnsavedChanges, isNull);
    expect(guard.confirmLeave, isNull);
    expect(tester.takeException(), isNull);

    // Simulate a stale callback and several minutes on the payroll screen.
    // Neither should prevent switching to another section.
    guard.hasUnsavedChanges = () => throw StateError('Stale register callback');
    guard.confirmLeave = () async => false;
    await tester.pump(const Duration(minutes: 5));

    await _nav(tester, 'Settings');
    expect(find.byType(SettingsScreen), findsOneWidget);
    await _nav(tester, 'Daily Register');
    expect(find.byType(DailyRegisterScreen), findsOneWidget);
    await _nav(tester, 'Payroll');
    expect(find.byType(PayrollScreen), findsOneWidget);
    expect(guard.hasUnsavedChanges, isNull);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed register load offers retry rather than endless spinner',
      (tester) async {
    final daily = _DailyRepo()..failLoad = true;
    final container = _container(daily);
    await _mount(tester, container);
    await tester.pump();

    expect(find.text('Could not load Daily Register.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    final previousLoadCount = daily.loadCount;
    daily.failLoad = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(daily.loadCount, greaterThan(previousLoadCount));
    expect(find.text('Could not load Daily Register.'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Register switches to compact navigation with large text and small window',
      (tester) async {
    final container = _container(_DailyRepo()..loadEmpty = true);
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: const AppShell(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compact-nav-0')), findsOneWidget);
    expect(find.text('Work Done (0)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp(r'^\d{2}/\d{2}/\d{4}$')), findsOneWidget);
    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^\d{2}/\d{2}/\d{4}$')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compact-nav-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
