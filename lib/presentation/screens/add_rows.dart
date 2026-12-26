import '../widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../core/errors/app_exceptions.dart';
import '../providers/app_providers.dart';
import 'keyboard_settings.dart';

Future<void> addRows(BuildContext context, List<String> used, {required bool workers}) async {
  await showDialog<void>(
    context: context, barrierDismissible: false,
    builder: (_) => _Sheet(used, workers),
  );
}

class _Sheet extends ConsumerStatefulWidget {
  final List<String> used;
  final bool workers;
  const _Sheet(this.used, this.workers);
  @override
  ConsumerState<_Sheet> createState() => _SheetState();
}

class _Line {
  final fields = List.generate(3, (_) => TextEditingController());
  final nodes = List.generate(3, (_) => FocusNode());
  String get code => fields[0].text.trim();
  String get name => fields[1].text.trim();
  String get extra => fields[2].text.trim();
  void dispose() {
    for (final c in fields) { c.dispose(); }
    for (final n in nodes) { n.dispose(); }
  }
}

class _SheetState extends ConsumerState<_Sheet> {
  final rows = <_Line>[];
  final removed = <_Line>[];
  int next = 1;
  bool busy = false;
  String? error;
  int? bad;
  String date = AppDateUtils.todayIso();
  bool get workers => widget.workers;

  @override
  void initState() {
    super.initState();
    for (final id in widget.used) {
      final match = RegExp(r'^W-(\d+)$', caseSensitive: false).firstMatch(id);
      final number = int.tryParse(match?.group(1) ?? '') ?? 0;
      if (number >= next) next = number + 1;
    }
    append(5);
  }

  void append(int count) {
    for (var i = 0; i < count; i++) {
      final r = _Line();
      if (workers) {
        do {
          r.fields[0].text = 'W-${(next++).toString().padLeft(2, "0")}';
        } while (rows.any((x) => x.code.toUpperCase() == r.code));
      }
      rows.add(r);
    }
  }

  @override
  void dispose() {
    for (final r in [...rows, ...removed]) { r.dispose(); }
    super.dispose();
  }

  void focus(int i, int col) {
    if (i == rows.length) setState(() => append(1));
    final node = rows[i].nodes[col];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || node.context == null) return;
      node.requestFocus();
      Scrollable.ensureVisible(node.context!, alignment: .45);
    });
  }

  Future<void> paste(int i, int col) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted || busy || text == null || text.isEmpty || i >= rows.length) return;
    final lines = text.replaceAll('\r\n','\n').replaceAll('\r','\n').trimRight().split('\n');
    final parts = lines.map((line) => line.split('\t')).toList();
    if (workers && parts.first.length == 3) col = 0;
    if (parts.any((line) => col + line.length > 3)) {
      setState(() => error = 'Too many columns. Paste from the first box.');
      return;
    }
    if (parts.length == 1 && parts.first.length == 1) {
      final c = rows[i].fields[col];
      final sel = c.selection;
      final start = sel.isValid ? sel.start : c.text.length;
      c.text = c.text.replaceRange(start, sel.isValid ? sel.end : start, text.trim());
      c.selection = TextSelection.collapsed(offset: start + text.trim().length);
      return;
    }
    setState(() {
      if (i + parts.length > rows.length) append(i + parts.length - rows.length);
      for (var y = 0; y < parts.length; y++) {
        for (var x = 0; x < parts[y].length; x++) {
          rows[i+y].fields[col+x].text = parts[y][x].trim();
        }
      }
      error = null;
      bad = null;
    });
  }

  void problem(int i, int col, String message) {
    setState(() { bad = i; error = 'Row ${i+1} — $message'; });
    focus(i, col);
  }

  Future<void> save() async {
    if (busy) return;
    final used = widget.used.map((v) => v.trim().toLowerCase()).toSet();
    final data = <({int index, String code, String name, String phone, int price})>[];
    for (var i=0; i<rows.length; i++) {
      final r = rows[i];
      if (r.name.isEmpty && r.extra.isEmpty) continue;
      if (r.name.isEmpty) { problem(i,1,'Enter a name.'); return; }
      if (workers && r.code.isEmpty) { problem(i,0,'Enter an ID.'); return; }
      if (!used.add((workers ? r.code : r.name).toLowerCase())) {
        problem(i, workers ? 0 : 1, workers ? 'ID already used.' : 'Work name already used.');
        return;
      }
      final rate = r.extra.replaceFirst('₹','').trim();
      final price = CurrencyFormatter.tryParseRupeesToPaise(rate) ?? 0;
      if (!workers && (price <= 0 || !RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(rate))) {
        problem(i,2,'Enter a rate like 4.50.'); return;
      }
      data.add((index:i, code:r.code, name:r.name, phone:r.extra, price:price));
    }
    if (data.isEmpty) { problem(0,1,'Enter a name.'); return; }
    setState(() { busy = true; error = null; bad = null; });
    var current = 0;
    final workerRepo = ref.read(workerRepositoryProvider);
    final rates = ref.read(rateCardRepositoryProvider);
    try {
      await ref.read(activeDatabaseProvider).transaction(() async {
        for (final item in data) {
          current = item.index;
          if (workers) {
            await workerRepo.create(workerCode:item.code, name:item.name,
                phone:item.phone, joiningDate:date);
          } else {
            await rates.create(name:item.name, ratePaise:item.price,
                sortOrder:widget.used.length + item.index + 1);
          }
        }
      });
      if (!mounted) return;
      triggerDataRefresh(ref);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      problem(current, workers ? 0 : 1, e is AppException ? e.message : 'Could not save. Check this row and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final keys = ref.watch(keyProvider);
    final shortcut = workers ? keys[Hotkey.save]! : 'Ctrl+S';
    final nextKey = keys[Hotkey.next]!;
    return PopScope(canPop: !busy, child: CallbackShortcuts(
      bindings: {keyChoices[shortcut]!: save},
      child: AlertDialog(
        title: Text(workers ? 'Add Workers' : 'Add Work Types'),
        content: SizedBox(width: 700, height: 420, child: Column(children: [
          if (workers) TextButton(onPressed: busy ? null : () async {
            final picked = await showDatePicker(context: context,
              initialDate: AppDateUtils.parseIsoDate(date), firstDate: DateTime(2010), lastDate: DateTime(2035));
            if (mounted && picked != null) setState(() => date = AppDateUtils.toIsoDate(picked));
          }, child: Text('Start date for all: ${AppDateUtils.formatDisplay(date)}')),
          Text(workers ? 'Type names or paste from Excel (Ctrl+V). Enter moves down.' :
              'Type work names and rates or paste both columns from Excel (Ctrl+V).'),
          const SizedBox(height: 10),
          Expanded(child: SingleChildScrollView(child: Column(children: [
            for (var i=0; i<rows.length; i++)
              LayoutBuilder(key: ObjectKey(rows[i]), builder: (context, bounds) {
                final scale = AdaptiveLayout.fontScale(context);
                final compact = bounds.maxWidth < 580 * scale;
                return Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(width:32 * scale, child: Text('${i+1}')),
                for (var col=workers ? 0 : 1; col<3; col++)
                  SizedBox(width: compact ? bounds.maxWidth : (bounds.maxWidth - 100 * scale) / (workers ? 3 : 2), child: Padding(
                    padding: const EdgeInsets.symmetric(vertical:7,horizontal:4),
                    child: CallbackShortcuts(bindings: {
                      const SingleActivator(LogicalKeyboardKey.keyV, control:true): () => paste(i,col),
                      if (workers && nextKey != 'Enter') keyChoices[nextKey]!: () => focus(i+1,col),
                    }, child: TextField(
                      enabled: !busy, controller: rows[i].fields[col], focusNode: rows[i].nodes[col],
                      autofocus: i == 0 && col == 1,
                      onEditingComplete: () => focus(i+1,col),
                      decoration: InputDecoration(
                        labelText: col == 0 ? 'Worker ID' : col == 1 ? (workers ? 'Name' : 'Work name') :
                            (workers ? 'Phone (optional)' : 'Rate per bag'),
                        filled:true, fillColor: bad == i ? Colors.red.shade50 : Colors.white,
                      ),
                    )),
                  )),
                ExcludeFocus(child: IconButton(icon: const Icon(Icons.remove_circle_outline),
                  tooltip:'Remove row', onPressed: busy ? null : () => setState(() {
                    removed.add(rows.removeAt(i));
                    if (rows.isEmpty) append(1);
                    bad = null; error = null;
                  }))),
              ]);
              }),
          ]))),
          if (error != null) Text(error!,style: const TextStyle(color:Colors.red)),
        ])),
        actions: [
          for (final n in [1,10]) TextButton(onPressed: busy ? null : () {
            final i = rows.length;
            setState(() => append(n));
            focus(i,1);
          },child: Text(n == 1 ? '+ Add Row' : '+ 10 Rows')),
          TextButton(onPressed: busy ? null : () => Navigator.pop(context),child: const Text('Cancel')),
          FilledButton(onPressed: busy ? null : save,child: Text(busy ? 'Saving...' : 'Save All ($shortcut)')),
        ],
      ),
    ));
  }
}
