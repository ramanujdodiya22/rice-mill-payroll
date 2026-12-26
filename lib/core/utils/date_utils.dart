import 'package:intl/intl.dart';

/// Calendar-date utilities using normalized `YYYY-MM-DD` strings to avoid
/// timezone-shift bugs across offline/desktop environments.
class AppDateUtils {
  AppDateUtils._();

  static final DateFormat _isoFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _displayFormat = DateFormat('dd/MM/yyyy');
  static final DateFormat _shortDisplayFormat = DateFormat('dd/MM/yyyy');

  static final DateFormat _registerFormat = DateFormat('dd/MM/yyyy');

  static String formatRegister(String isoDate) =>
      _registerFormat.format(parseIsoDate(isoDate));

  static String displayDates(String text) => text.replaceAllMapped(
      RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b'), (m) => '${m[3]}/${m[2]}/${m[1]}');

  static String todayIso() => toIsoDate(DateTime.now());

  static String toIsoDate(DateTime dt) =>
      _isoFormat.format(DateTime(dt.year, dt.month, dt.day));

  static DateTime parseIsoDate(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) {
      throw FormatException('Invalid ISO date: $isoDate');
    }
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static String formatDisplay(String isoDate) =>
      _displayFormat.format(parseIsoDate(isoDate));

  static String formatShort(String isoDate) =>
      _shortDisplayFormat.format(parseIsoDate(isoDate));

  /// Enumerates all ISO dates in [fromIso, toIso] inclusive.
  static List<String> enumerateDates(String fromIso, String toIso) {
    final start = parseIsoDate(fromIso);
    final end = parseIsoDate(toIso);
    if (end.isBefore(start)) return const [];
    final dates = <String>[];
    var current = start;
    while (!current.isAfter(end)) {
      dates.add(toIsoDate(current));
      current = DateTime(current.year, current.month, current.day + 1);
    }
    return dates;
  }

  /// Quick-select preset ranges relative to [anchor].
  static ({String from, String to}) lastNDays(int days, {DateTime? anchor}) {
    final end = anchor ?? DateTime.now();
    final start = DateTime(end.year, end.month, end.day - (days - 1));
    return (from: toIsoDate(start), to: toIsoDate(end));
  }

  static ({String from, String to}) firstHalfOfMonth({DateTime? anchor}) {
    final now = anchor ?? DateTime.now();
    return (
      from: toIsoDate(DateTime(now.year, now.month, 1)),
      to: toIsoDate(DateTime(now.year, now.month, 15)),
    );
  }

  static ({String from, String to}) secondHalfOfMonth({DateTime? anchor}) {
    final now = anchor ?? DateTime.now();
    final lastDay = DateTime(now.year, now.month + 1, 0);
    return (
      from: toIsoDate(DateTime(now.year, now.month, 16)),
      to: toIsoDate(lastDay),
    );
  }

  static ({String from, String to}) thisMonth({DateTime? anchor}) {
    final now = anchor ?? DateTime.now();
    final lastDay = DateTime(now.year, now.month + 1, 0);
    return (
      from: toIsoDate(DateTime(now.year, now.month, 1)),
      to: toIsoDate(lastDay),
    );
  }
}
