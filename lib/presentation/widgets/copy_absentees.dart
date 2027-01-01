import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/date_utils.dart';

class CopyAbsentees extends StatelessWidget {
  final String target;
  final Set<String> eligible;
  final Future<Set<String>> Function(String) load;
  final void Function(Set<String>, Set<String>) apply;
  const CopyAbsentees({super.key, required this.target, required this.eligible,
    required this.load, required this.apply});

  @override
  Widget build(BuildContext context) {
    final day = AppDateUtils.parseIsoDate(target);
    final yesterday = DateTime(day.year, day.month, day.day - 1);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = yesterday.isAfter(today) ? today : yesterday;
    if (last.isBefore(DateTime(2020))) return const SizedBox.shrink();
    return MenuAnchor(
      style: const MenuStyle(alignment: AlignmentDirectional.bottomStart),
      menuChildren: [
        _Picker(last: last, source: this),
      ],
      builder: (context, controller, _) => OutlinedButton.icon(
        icon: const Icon(Icons.content_copy, size: 16),
        label: const Text('Copy absentees'),
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

class _Picker extends StatefulWidget {
  final DateTime last;
  final CopyAbsentees source;
  const _Picker({required this.last, required this.source});
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late DateTime selected = widget.last;
  late DateTime month = DateTime(selected.year, selected.month);
  late Future<Set<String>> lookup = widget.source.load(AppDateUtils.toIsoDate(selected));

  void choose(DateTime day) {
    setState(() {
      selected = day;
      month = DateTime(day.year, day.month);
      lookup = widget.source.load(AppDateUtils.toIsoDate(day));
    });
  }

  void shift(int delta) => choose(DateTime(month.year, month.month + delta));

  @override
  Widget build(BuildContext context) {
    final first = month.weekday - 1;
    final count = DateTime(month.year, month.month + 1, 0).day;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final last = widget.last;
    final src = widget.source;
    final date = AppDateUtils.toIsoDate(selected);
    final isToday = src.target == AppDateUtils.todayIso();
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: (284 * scale).clamp(284.0, 398.0).toDouble(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
            onPressed: () => choose(last),
            child: Text(isToday ? 'Yesterday' : 'Previous available date'),
          ),
          Row(children: [
            IconButton(tooltip: 'Previous month', icon: const Icon(Icons.chevron_left),
              onPressed: month.isAfter(DateTime(2020)) ? () => shift(-1) : null),
            Expanded(child: Text(DateFormat('MMM yyyy').format(month),
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
            IconButton(tooltip: 'Next month', icon: const Icon(Icons.chevron_right),
              onPressed: month.isBefore(DateTime(last.year, last.month)) ? () => shift(1) : null),
          ]),
          Row(children: [for (final label in 'MTWTFSS'.split(''))
            Expanded(child: Center(child: Text(label, style: const TextStyle(fontSize: 12))))]),
          for (var start = 1 - first; start <= count; start += 7)
            Row(children: [for (var n = start; n < start + 7; n++)
              Expanded(child: n < 1 || n > count ? const SizedBox.shrink() :
                _day(DateTime(month.year, month.month, n), color))]),
          const Divider(),
          Text(AppDateUtils.formatDisplay(date)),
          FutureBuilder<Set<String>>(
            future: lookup,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) return const Text('Could not read attendance.');
              final ids = snapshot.data!.intersection(src.eligible);
              if (ids.isEmpty) return const Padding(
                padding: EdgeInsets.all(8),
                child: Text('No matching absentees. Nothing changed.', textAlign: TextAlign.center),
              );
              return Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${ids.length} absent · ${src.eligible.length - ids.length} present',
                  textAlign: TextAlign.center),
                FilledButton(
                  onPressed: () {
                    MenuController.maybeOf(context)?.close();
                    src.apply(src.eligible, ids);
                  },
                  child: const Text('Apply attendance'),
                ),
              ]);
            },
          ),
        ]),
      ),
    );
  }

  Widget _day(DateTime day, Color color) {
    final active = selected == day;
    return TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero, minimumSize: const Size(30, 31),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: active ? Colors.white : Colors.black87,
        backgroundColor: active ? color : null,
      ),
      onPressed: day.isAfter(widget.last) ? null : () => choose(day),
      child: Text('${day.day}'),
    );
  }
}
