import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/data/repositories/rate_history.dart';

import 'test_helper.dart';

void main() {
  test('History isolates work types and keeps same-day corrections after removal', () async {
    final env = TestEnv.create();
    addTearDown(env.dispose);
    final repo = env.rateCardRepo;
    await repo.create(name: 'Loading', ratePaise: 500);
    final id = (await repo.getAll()).single.id;
    await repo.create(name: 'Stacking', ratePaise: 800);
    for (final price in [550, 575, 575]) {
      await repo.update(id: id, name: 'Loading rice', ratePaise: price,
          sortOrder: 1, effectiveDate: '2026-12-25');
    }
    await repo.setArchived(id, true);
    final events = await rateHistory(env.db, id);
    expect(events.map((e) => e.price), [575, 550, 500]);
    expect(events.first.previous, 550);
    expect(events.first.effective, '2026-12-25');
    expect(events.last.previous, isNull);
  });
}
