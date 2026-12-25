import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/data/database/app_database.dart';
import 'package:rice_mill_payroll/presentation/providers/app_providers.dart';

void main() {
  test('reopening after a failed update reconnects repositories and preserves data',
      () async {
    final dir = await Directory.systemTemp.createTemp('update_db_recovery_');
    final file = File('${dir.path}/payroll.sqlite');
    final original = AppDatabase(NativeDatabase(file));
    final holder = DatabaseHolder(
      original,
      openDatabase: () async => AppDatabase(NativeDatabase(file)),
    );
    final container = ProviderContainer(overrides: [
      databaseHolderProvider.overrideWithValue(holder),
    ]);
    addTearDown(() async {
      container.dispose();
      await holder.db.close();
      await dir.delete(recursive: true);
    });

    final oldWorkers = container.read(workerRepositoryProvider);
    final oldPayroll = container.read(payrollRepositoryProvider);
    final oldBackup = container.read(backupRepositoryProvider);
    await oldWorkers.create(
      workerCode: 'W-01',
      name: 'Existing Worker',
      joiningDate: '2026-01-01',
    );

    // The update has closed the database, but installer launch has failed.
    await original.close();
    await holder.reopen();
    container.invalidate(activeDatabaseProvider);

    final newWorkers = container.read(workerRepositoryProvider);
    expect(newWorkers, isNot(same(oldWorkers)));
    expect(container.read(payrollRepositoryProvider), isNot(same(oldPayroll)));
    expect(container.read(backupRepositoryProvider), isNot(same(oldBackup)));
    expect((await newWorkers.getAll()).single.name, 'Existing Worker');

    // Confirm both readers and writers use the reopened database.
    await newWorkers.create(
      workerCode: 'W-02',
      name: 'New Worker',
      joiningDate: '2026-01-01',
    );
    expect(await newWorkers.getAll(), hasLength(2));
  });
}
