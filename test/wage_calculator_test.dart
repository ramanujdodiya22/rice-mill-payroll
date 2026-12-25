import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/errors/app_exceptions.dart';
import 'package:rice_mill_payroll/domain/entities/enums.dart';
import 'package:rice_mill_payroll/domain/entities/worker.dart';
import 'package:rice_mill_payroll/domain/services/wage_calculator.dart';

Worker _makeWorker(int idx) {
  final now = DateTime(2026, 1, 1);
  return Worker(
    id: 'id-$idx',
    workerCode: 'W-${idx.toString().padLeft(2, '0')}',
    name: 'Worker $idx',
    joiningDate: '2026-01-01',
    status: WorkerStatus.active,
    createdAt: now,
    updatedAt: now,
    version: 1,
    isDeleted: false,
    syncStatus: SyncStatus.pending,
  );
}

void main() {
  const calc = WageCalculator();

  group('WageCalculator & Exact Paise Reconciliation', () {
    test('distributes remainder paise deterministically with zero paise lost', () {
      // 10000 paise (₹100.00) / 26 workers = 384 paise each, remainder 16 paise
      final workers = List.generate(26, (i) => _makeWorker(i + 1));
      final result = calc.distributeDailyWages(
        dailyGrandTotalPaise: 10000,
        presentWorkers: workers,
      );

      expect(result.length, 26);
      final totalDistributed = result.values.fold<int>(
        0,
        (sum, s) => sum + s.wagePaise,
      );
      expect(totalDistributed, 10000);

      // First 16 workers get 385 paise, remaining 10 get 384 paise
      for (var i = 0; i < 26; i++) {
        final share = result[workers[i].id]!;
        if (i < 16) {
          expect(share.wagePaise, 385);
          expect(share.isRemainderRecipient, isTrue);
        } else {
          expect(share.wagePaise, 384);
          expect(share.isRemainderRecipient, isFalse);
        }
      }
    });

    test('rejects zero or negative bag counts and rates', () {
      expect(
        () => calc.calculateLineTotalPaise(bagCount: 0, ratePaise: 500),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => calc.calculateLineTotalPaise(bagCount: -10, ratePaise: 500),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => calc.calculateLineTotalPaise(bagCount: 10, ratePaise: 0),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
