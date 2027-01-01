import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:rice_mill_payroll/core/theme/app_theme.dart';
import 'package:rice_mill_payroll/core/utils/date_utils.dart';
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
  Future<List<DailyAttendance>> getAttendanceForDate(String workDate) async => workDate == AppDateUtils.todayIso() ? [] :
 [for(final id in ['W-02','W-04','W-09','W-13','W-17','W-20']) DailyAttendance(id:id,dailyRecordId:'d',workerId:id,workDate:workDate,status:AttendanceStatus.absent,earnedWagePaise:0,isRemainderRecipient:false,createdAt:DateTime.now(),updatedAt:DateTime.now(),version:1,isDeleted:false,syncStatus:SyncStatus.pending)];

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


void main(){
 testWidgets('Capture Windows attendance controls',(tester) async {
  tester.view.physicalSize=const Size(1440,900);
  tester.view.devicePixelRatio=1;
  await tester.runAsync(() async {
    for(final pair in {'Segoe UI':'C:/Windows/Fonts/segoeui.ttf','MaterialIcons':Platform.environment['FLUTTER_ROOT']!+'/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'}.entries){
      final loader=FontLoader(pair.key);
      loader.addFont(File(pair.value).readAsBytes().then((v)=>ByteData.sublistView(v)));
      await loader.load();
    }
  });
  final workers=[for(int i=1;i<=36;i++) Worker(id:'W-${i.toString().padLeft(2,"0")}',workerCode:'W-${i.toString().padLeft(2,"0")}', name:'Worker $i',joiningDate:'2020-01-01',status:WorkerStatus.active,createdAt:DateTime(2020),updatedAt:DateTime(2020),version:1,isDeleted:false,syncStatus:SyncStatus.pending)];
  final container=_container(_DailyRepo()..loadEmpty=true,workers);
  final key=GlobalKey();
  final theme=AppTheme.lightTheme();
  await tester.pumpWidget(RepaintBoundary(key:key,child:UncontrolledProviderScope(container:container,child:MaterialApp(debugShowCheckedModeBanner:false,theme:theme.copyWith(textTheme:theme.textTheme.apply(fontFamily:'Segoe UI'),primaryTextTheme:theme.primaryTextTheme.apply(fontFamily:'Segoe UI')),home:const AppShell()))));
  await tester.pumpAndSettle();
  Future<void> capture(String name) async {
    await tester.runAsync(() async {
      final boundary=key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img=await boundary.toImage();
      final bytes=await img.toByteData(format:ui.ImageByteFormat.png);
      await File('shots/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    });
  }
  Future<void> tap(String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }
  await tap('Mark all');
  await capture('mark-all');
  await tap('All Absent');
  await tester.pumpAndSettle();
  await tap('Copy absentees');
  await capture('copy-absentees');
  await tap('Apply attendance');
  await tester.pump(const Duration(seconds:6));
  await tester.pumpAndSettle();
  await capture('attendance');
 });
}
