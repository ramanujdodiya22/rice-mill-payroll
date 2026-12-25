import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/utils/app_instance_lock.dart';

void main() {
  test('Windows rejects a second handle until the first lock is released',
      () async {
    final dir = await Directory.systemTemp.createTemp('payroll_instance_');
    addTearDown(() => dir.delete(recursive: true));
    final database = File('${dir.path}/payroll.sqlite');

    final first = await AppInstanceLock.tryAcquire(database);
    expect(first, isNotNull);
    addTearDown(() => first!.release());

    // Windows locks are handle-specific, even when both handles belong to
    // the same process. A second running app therefore cannot get this lock.
    final second = await AppInstanceLock.tryAcquire(database);
    if (second != null) {
      await second.release();
    }
    expect(second, isNull);
    await first!.release();

    // The harmless lock file may still exist after shutdown, but it cannot
    // keep the next launch locked.
    expect(File('${database.path}.instance.lock').existsSync(), isTrue);
    final reopened = await AppInstanceLock.tryAcquire(database);
    expect(reopened, isNotNull);
    await reopened!.release();
    expect(database.existsSync(), isFalse);
  }, skip: !Platform.isWindows);
}
