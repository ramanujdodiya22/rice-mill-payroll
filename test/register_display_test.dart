import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/core/utils/currency_formatter.dart';

void main() {
  test('worker pay hides paise while rates keep them', () {
    expect(CurrencyFormatter.workerPay(69484), '₹694');
    expect(CurrencyFormatter.workerPay(69499), '₹694');
    expect(CurrencyFormatter.formatPaise(450), '₹4.50');
  });
  test('search by name, rate or rupee amount', () {
    for (final q in ['LOAD','4.5','₹4.50','4.50']) {
      expect(CurrencyFormatter.matchesWork('Unloading', 450, q), isTrue);
    }
    expect(CurrencyFormatter.matchesWork('Unloading', 450, '6.00'), isFalse);
  });
}
