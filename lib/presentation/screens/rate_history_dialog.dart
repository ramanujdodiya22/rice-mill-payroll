import '../widgets/report_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/rate_history.dart';
import '../../domain/entities/rate_card.dart';
import '../providers/app_providers.dart';

void showRateHistory(BuildContext context, WidgetRef ref, RateCard card, String currency) {
  final future = rateHistory(ref.read(activeDatabaseProvider), card.id);
  String money(int n) => CurrencyFormatter.formatPaise(n, symbol: currency);
  const green = Color(0xff34683c);
  const pale = Color(0xffedf6ec);
  const muted = TextStyle(fontSize: 13, color: Color(0xff626e65));
  final day = DateFormat('dd/MM/yyyy');
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      backgroundColor: Colors.white,
      title: Row(children: [
        const CircleAvatar(backgroundColor: pale, child: Icon(Icons.history, color: green)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Rate History', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text(card.name, style: muted),
        ])),
        CloseButton(onPressed: () => Navigator.pop(ctx)),
      ]),
      content: SizedBox(
        width: 550,
        child: FutureBuilder<List<RateEvent>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Text('Could not load rate history.');
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final events = snapshot.data!;
            final today = AppDateUtils.toIsoDate(DateTime.now());
            String? since;
            for (final event in events) {
              final date = event.effective;
              if (date != null && date.compareTo(today) <= 0 &&
                  (since == null || date.compareTo(since) > 0)) {
                since = date;
              }
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: pale, borderRadius: BorderRadius.circular(12)),
                child: Wrap(alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 8,
                  children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Current rate', style: muted),
                      Text('${money(card.ratePaise)} / bag',
                        style: const TextStyle(color: green, fontSize: 22, fontWeight: FontWeight.bold)),
                    ]),
                    if (since != null) Text('Effective from\n${day.format(DateTime.parse(since))}'),
                  ]),
              ),
              const SizedBox(height: 20),
              Text('Rate changes (${events.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (events.isEmpty) const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No rate changes recorded for this work type.', style: muted),
              ),
              ...events.asMap().entries.map((item) {
                final event = item.value;
                final old = event.previous;
                final delta = event.price - (old ?? event.price);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 4, right: 12),
                      child: Icon(Icons.circle, size: 11, color: item.key == 0 ? green : Colors.black26)),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(DateFormat('dd/MM/yyyy  ·  h:mm a').format(event.logged), style: muted),
                      const SizedBox(height: 6),
                      Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (old != null) Text('${money(old)}  →', style: const TextStyle(fontSize: 17, color: Colors.black54)),
                        Text(money(event.price), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        if (old != null) Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: delta > 0 ? pale : const Color(0xfffff3e6),
                            borderRadius: BorderRadius.circular(6)),
                          child: Text('${delta > 0 ? '+' : '−'}${money(delta.abs())}',
                            style: TextStyle(color: delta > 0 ? green : Colors.brown)),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text(old == null ? 'Initial rate' : event.effective == null
                        ? 'Effective date not recorded'
                        : 'Effective from ${day.format(DateTime.parse(event.effective!))}', style: muted),
                    ])),
                  ]),
                );
              }),
              ReportButton(mill: ref.read(appSettingsProvider).valueOrNull?.millName ?? 'Rice Mill', title: 'Rate History',
                sections: () => [(
                  title: '${card.name} | Current rate ${money(card.ratePaise)}',
                  headers: ['Logged','Effective from','Old ($currency)','New ($currency)'],
                  rows: [for (final event in events) <Object>[
                    DateFormat('dd/MM/yyyy HH:mm:ss').format(event.logged),
                    event.effective == null ? '-' : AppDateUtils.formatDisplay(event.effective!),
                    event.previous == null ? 'Initial' : event.previous! / 100, event.price/100]],
                )]),
              const Divider(),
              const Text('Saved work keeps its original rate.', style: muted),
            ]);
          },
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ),
  );
}
