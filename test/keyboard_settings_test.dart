import 'package:flutter_test/flutter_test.dart';
import 'package:rice_mill_payroll/presentation/screens/keyboard_settings.dart';

void main() {
  test('defaults allow the same save key in independent screens', () {
    expect(validKeys(defaultKeys), isTrue);
    expect(defaultKeys[Hotkey.day], defaultKeys[Hotkey.save]);
  });

  test('rejects collisions, missing bindings and plain typing keys', () {
    expect(validKeys({...defaultKeys, Hotkey.day: 'F2'}), isFalse);
    expect(validKeys({...defaultKeys, Hotkey.save: 'Enter'}), isFalse);
    expect(validKeys({...defaultKeys, Hotkey.next: 'Ctrl+S'}), isFalse);
    expect(validKeys({...defaultKeys, Hotkey.worker: 'A'}), isFalse);
    expect(validKeys({...defaultKeys}..remove(Hotkey.add)), isFalse);
  });

  test('save and next can use a function key', () {
    expect(validKeys({...defaultKeys, Hotkey.next: 'F8'}), isTrue);
  });
}
