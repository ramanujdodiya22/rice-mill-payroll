import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/presentation/widgets/copy_absentees.dart';

void main() {
  testWidgets('Copy from previous year, filter roster, and apply only on confirmation', (tester) async {
    Set<String>? result;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CopyAbsentees(
        target: '2026-01-01', eligible: {'a','b','c'},
        load: (date) async => date == '2025-12-31' ? {'a','left'}
            : date == '2025-12-21' ? {'b','c'} : <String>{},
        apply: (_, ids) => result = ids,
      )),
    ));
    await tester.tap(find.text('Copy absentees'));
    await tester.pumpAndSettle();
    expect(find.text('31/12/2025'), findsOneWidget);
    expect(find.text('1 absent · 2 present'), findsOneWidget);
    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();
    expect(find.text('Apply attendance'), findsNothing);
    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('2 absent · 1 present'), findsOneWidget);
    await tester.tap(find.text('Apply attendance'));
    await tester.pumpAndSettle();
    expect(result, {'b','c'});
    expect(find.text('Apply attendance'), findsNothing);
  });
}
