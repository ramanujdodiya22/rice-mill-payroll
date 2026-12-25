import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/errors/app_exceptions.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';
import 'package:rice_mill_payroll/domain/entities/worker.dart';
import 'package:rice_mill_payroll/domain/services/wage_calculator.dart';

void main() {
  const calc = WageCalculator();
  final now = DateTime(2026, 1, 1);

  final worker = Worker(
    id: 'w1',
    workerCode: 'W-01',
    name: 'Worker 1',
    joiningDate: '2026-01-10',
    leavingDate: '2026-01-20',
    status: WorkerStatus.active,
    createdAt: now,
    updatedAt: now,
    version: 1,
    isDeleted: false,
    syncStatus: SyncStatus.pending,
  );

  group('All 5 Attendance States & Missing Record Handling', () {
    test('missing record defaults to Not Recorded and NEVER Absent', () {
      final status = calc.resolveEffectiveStatus(
        worker: worker,
        workDate: '2026-01-15',
        recordedStatus: null,
      );
      expect(status, AttendanceStatus.notRecorded);
      expect(status, isNot(AttendanceStatus.absent));
    });

    test('before joining date or after leaving date resolves to Not Applicable', () {
      expect(
        calc.resolveEffectiveStatus(
          worker: worker,
          workDate: '2026-01-09',
          recordedStatus: null,
        ),
        AttendanceStatus.notApplicable,
      );
      expect(
        calc.resolveEffectiveStatus(
          worker: worker,
          workDate: '2026-01-21',
          recordedStatus: null,
        ),
        AttendanceStatus.notApplicable,
      );
    });

    test('blocks finalization when eligible worker is Not Recorded', () {
      expect(
        () => calc.validateFinalization(
          workerStatuses: [
            (worker: worker, effectiveStatus: AttendanceStatus.notRecorded),
          ],
          dailyGrandTotalPaise: 5000,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('blocks finalization when work exists but 0 workers are Present', () {
      expect(
        () => calc.validateFinalization(
          workerStatuses: [
            (worker: worker, effectiveStatus: AttendanceStatus.absent),
          ],
          dailyGrandTotalPaise: 5000,
        ),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
