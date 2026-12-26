import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/presentation/widgets/adaptive_layout.dart';

void main() {
  test('breakpoints respond to both window width and font size', () {
    expect(AdaptiveLayout.usesCompactNavigation(1366, 1), isFalse);
    expect(AdaptiveLayout.usesCompactNavigation(1366, 1.5), isTrue);
    expect(AdaptiveLayout.stacksRegister(1200, 1), isFalse);
    expect(AdaptiveLayout.stacksRegister(1200, 2), isTrue);
    expect(AdaptiveLayout.stacksRegister(800, 1), isTrue);
  });
  test('attendance never exceeds the number of columns that fit', () {
    expect(AdaptiveLayout.attendanceColumns(720, 1, 5), 4);
    expect(AdaptiveLayout.attendanceColumns(720, 2, 5), 2);
    expect(AdaptiveLayout.attendanceColumns(250, 2, 5), 1);
    expect(AdaptiveLayout.attendanceColumns(720, 1, 2), 2);
  });
}
