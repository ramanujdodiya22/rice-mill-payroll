import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

enum Hotkey {
  work('Search work types', 'F2', 'Daily Register'),
  worker('Search workers', 'Ctrl+F', 'Daily Register'),
  day('Save day', 'Ctrl+S', 'Daily Register'),
  add('Add worker', 'Ctrl+N', 'Workers'),
  save('Save and close', 'Ctrl+S', 'Worker form'),
  next('Save and add another', 'Enter', 'Worker form');

  const Hotkey(this.label, this.initial, this.area);
  final String label;
  final String initial;
  final String area;
}

typedef KeyMap = Map<Hotkey, String>;
final defaultKeys = {for (final k in Hotkey.values) k: k.initial};
final keyProvider = StateProvider<KeyMap>((ref) => defaultKeys);

final keyChoices = <String, SingleActivator>{
  for (final key in [
    LogicalKeyboardKey.f1, LogicalKeyboardKey.f2, LogicalKeyboardKey.f3,
    LogicalKeyboardKey.f4, LogicalKeyboardKey.f5, LogicalKeyboardKey.f6,
    LogicalKeyboardKey.f7, LogicalKeyboardKey.f8, LogicalKeyboardKey.f9,
    LogicalKeyboardKey.f10, LogicalKeyboardKey.f11, LogicalKeyboardKey.f12,
  ])
    key.keyLabel: SingleActivator(key, includeRepeats: false),
  for (final key in [
    LogicalKeyboardKey.keyB, LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyE,
    LogicalKeyboardKey.keyF, LogicalKeyboardKey.keyG, LogicalKeyboardKey.keyH,
    LogicalKeyboardKey.keyI, LogicalKeyboardKey.keyJ, LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyL, LogicalKeyboardKey.keyM, LogicalKeyboardKey.keyN,
    LogicalKeyboardKey.keyO, LogicalKeyboardKey.keyP, LogicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyR, LogicalKeyboardKey.keyS, LogicalKeyboardKey.keyT,
    LogicalKeyboardKey.keyU, LogicalKeyboardKey.keyW, LogicalKeyboardKey.enter,
  ])
    for (final shift in [false, true])
      'Ctrl+${shift ? "Shift+" : ""}${key.keyLabel}':
          SingleActivator(key, control: true, shift: shift, includeRepeats: false),
};

bool validKeys(KeyMap keys) {
  final used = <String>{};
  for (final action in Hotkey.values) {
    final value = keys[action];
    if (!keyChoices.containsKey(value) &&
        !(action == Hotkey.next && value == 'Enter')) return false;
    if (!used.add('${action.area}/$value')) return false;
  }
  return true;
}

Future<File> _file() async =>
    File('${(await getApplicationSupportDirectory()).path}/shortcuts.json');

Future<KeyMap> loadKeys() async {
  try {
    final data = jsonDecode(await (await _file()).readAsString()) as Map;
    final keys = {
      for (final k in Hotkey.values) k: (data[k.name] as String?) ?? k.initial,
    };
    if (validKeys(keys)) return keys;
  } catch (_) {
    // A missing or damaged preferences file must never block payroll startup.
  }
  return defaultKeys;
}

class KeyboardSettings extends ConsumerStatefulWidget {
  const KeyboardSettings({super.key});
  @override
  ConsumerState<KeyboardSettings> createState() => _KeyboardSettingsState();
}

class _KeyboardSettingsState extends ConsumerState<KeyboardSettings> {
  late KeyMap draft = Map.of(ref.read(keyProvider));
  bool busy = false;

  Future<void> save() async {
    if (busy || !validKeys(draft)) return;
    setState(() => busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final values = KeyMap.of(draft);
    try {
      final file = await _file();
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode({
        for (final k in Hotkey.values) k.name: values[k],
      }), flush: true);
      await temp.rename(file.path);
      container.read(keyProvider.notifier).state = values;
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shortcuts saved on this PC.')),
      );
    } on FileSystemException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save shortcuts. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = validKeys(draft);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        for (final area in Hotkey.values.map((k) => k.area).toSet()) ...[
          Text(area, style: Theme.of(context).textTheme.titleMedium),
          for (final action in Hotkey.values.where((k) => k.area == area))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(action.label),
              trailing: DropdownButton<String>(
                value: draft[action],
                menuMaxHeight: 300,
                items: [
                  if (action == Hotkey.next)
                    const DropdownMenuItem(value: 'Enter', child: Text('Enter')),
                  for (final label in keyChoices.keys)
                    DropdownMenuItem(value: label, child: Text(label)),
                ],
                onChanged: busy ? null : (v) {
                  if (v != null) setState(() => draft[action] = v);
                },
              ),
            ),
          const Divider(),
        ],
        if (!valid) const Text('Choose different shortcuts within each section.',
            style: TextStyle(color: Colors.red)),
        Wrap(spacing: 12, children: [
          FilledButton(onPressed: valid && !busy ? save : null,
              child: const Text('Save shortcuts')),
          TextButton(onPressed: busy ? null : () => setState(() {
            draft = Map.of(defaultKeys);
          }), child: const Text('Restore defaults')),
        ]),
      ],
    );
  }
}
