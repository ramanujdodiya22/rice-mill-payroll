import '../../core/errors/app_exceptions.dart';
import '../entities/enums.dart';
import '../entities/worker.dart';

class WageDistributionShare {
  final String workerId;
  final int wagePaise;
  final bool isRemainderRecipient;

  const WageDistributionShare({
    required this.workerId,
    required this.wagePaise,
    required this.isRemainderRecipient,
  });
}

/// Pure integer-paise wage calculation and deterministic remainder reconciliation.
class WageCalculator {
  const WageCalculator();

  /// Computes `bagCount * ratePaise` and rejects non-positive inputs.
  int calculateLineTotalPaise({
    required int bagCount,
    required int ratePaise,
  }) {
    if (bagCount <= 0) {
      throw const ValidationException('Number of bags must be greater than 0.');
    }
    if (ratePaise <= 0) {
      throw const ValidationException('Rate must be greater than 0 paise.');
    }
    return bagCount * ratePaise;
  }

  /// Resolves a worker's effective attendance state for [workDate].
  ///
  /// Missing records ALWAYS default to [AttendanceStatus.notRecorded] and are
  /// NEVER interpreted as [AttendanceStatus.absent].
  AttendanceStatus resolveEffectiveStatus({
    required Worker worker,
    required String workDate,
    AttendanceStatus? recordedStatus,
  }) {
    if (worker.isOutsideEmploymentWindow(workDate)) {
      return AttendanceStatus.notApplicable;
    }
    if (recordedStatus != null) {
      return recordedStatus;
    }
    return AttendanceStatus.notRecorded;
  }

  /// Distributes [dailyGrandTotalPaise] equally among [presentWorkers] using
  /// integer division and deterministic remainder allocation.
  ///
  /// Workers are sorted deterministically by `workerCode` ascending (then `id`).
  /// The first `remainder` workers receive `baseShare + 1` paise, guaranteeing
  /// that `sum(wagePaise) == dailyGrandTotalPaise` with zero paise lost/gained.
  Map<String, WageDistributionShare> distributeDailyWages({
    required int dailyGrandTotalPaise,
    required List<Worker> presentWorkers,
  }) {
    if (dailyGrandTotalPaise < 0) {
      throw const ValidationException('Daily grand total cannot be negative.');
    }
    if (presentWorkers.isEmpty) {
      return const {};
    }

    final sorted = List<Worker>.from(presentWorkers)
      ..sort((a, b) {
        final codeCmp = a.workerCode.compareTo(b.workerCode);
        return codeCmp != 0 ? codeCmp : a.id.compareTo(b.id);
      });

    final count = sorted.length;
    final baseShare = dailyGrandTotalPaise ~/ count;
    final remainder = dailyGrandTotalPaise % count;

    final result = <String, WageDistributionShare>{};
    for (var i = 0; i < count; i++) {
      final getsExtra = i < remainder;
      result[sorted[i].id] = WageDistributionShare(
        workerId: sorted[i].id,
        wagePaise: baseShare + (getsExtra ? 1 : 0),
        isRemainderRecipient: getsExtra,
      );
    }
    return result;
  }

  /// Distributes work entry totals across [presentWorkers], honoring any
  /// explicit per-entry crew assignments in [crewByEntry].
  ///
  /// Throws [ValidationException] if an entry has an explicit crew assignment
  /// and none of those assigned workers are in [presentWorkers].
  Map<String, WageDistributionShare> distributeEntriesWithCrews({
    required List<({String id, String workTypeName, int lineTotalPaise})>
        entries,
    required Map<String, Set<String>> crewByEntry,
    required List<Worker> presentWorkers,
  }) {
    if (entries.isEmpty || presentWorkers.isEmpty) {
      return const {};
    }

    final hasAnyCrew = crewByEntry.values.any((s) => s.isNotEmpty);
    if (!hasAnyCrew) {
      final grandTotal = entries.fold<int>(0, (s, e) => s + e.lineTotalPaise);
      return distributeDailyWages(
        dailyGrandTotalPaise: grandTotal,
        presentWorkers: presentWorkers,
      );
    }

    final wageMap = <String, int>{};
    final remMap = <String, bool>{};

    for (final entry in entries) {
      final assignedIds = crewByEntry[entry.id];
      final List<Worker> targetWorkers;
      if (assignedIds == null || assignedIds.isEmpty) {
        targetWorkers = presentWorkers;
      } else {
        targetWorkers =
            presentWorkers.where((w) => assignedIds.contains(w.id)).toList();
        if (targetWorkers.isEmpty) {
          throw ValidationException(
            'Work entry "${entry.workTypeName}" has an assigned crew, but none of those workers are marked Present. Update the crew or mark at least one crew member Present.',
          );
        }
      }

      final dist = distributeDailyWages(
        dailyGrandTotalPaise: entry.lineTotalPaise,
        presentWorkers: targetWorkers,
      );
      for (final share in dist.entries) {
        wageMap[share.key] = (wageMap[share.key] ?? 0) + share.value.wagePaise;
        if (share.value.isRemainderRecipient) {
          remMap[share.key] = true;
        }
      }
    }

    return {
      for (final wId in wageMap.keys)
        wId: WageDistributionShare(
          workerId: wId,
          wagePaise: wageMap[wId]!,
          isRemainderRecipient: remMap[wId] ?? false,
        ),
    };
  }

  /// Validates that a day is ready to be finalized.
  void validateFinalization({
    required List<({Worker worker, AttendanceStatus effectiveStatus})>
        workerStatuses,
    required int dailyGrandTotalPaise,
  }) {
    var presentCount = 0;
    final notRecordedNames = <String>[];

    for (final item in workerStatuses) {
      if (item.worker.status == WorkerStatus.active &&
          !item.worker.isDeleted &&
          item.effectiveStatus == AttendanceStatus.notRecorded) {
        notRecordedNames.add(item.worker.name);
      }
      if (item.effectiveStatus == AttendanceStatus.present) {
        presentCount++;
      }
    }

    if (notRecordedNames.isNotEmpty) {
      final preview = notRecordedNames.take(5).join(', ');
      final suffix =
          notRecordedNames.length > 5 ? ' (+${notRecordedNames.length - 5} more)' : '';
      throw ValidationException(
        'Cannot finalize: ${notRecordedNames.length} eligible worker(s) still have "Not Recorded" attendance ($preview$suffix).',
      );
    }

    if (dailyGrandTotalPaise > 0 && presentCount == 0) {
      throw const ValidationException(
        'Cannot finalize: Work entries exist for this date, but 0 workers are marked Present.',
      );
    }
  }
}
