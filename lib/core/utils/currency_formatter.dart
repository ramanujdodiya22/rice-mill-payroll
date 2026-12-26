import 'package:intl/intl.dart';

/// Pure integer-paise currency formatting and parsing utilities.
///
/// All monetary values in the domain and database are stored as integer paise
/// (1 Rupee = 100 paise) to eliminate floating-point rounding errors.
class CurrencyFormatter {
  CurrencyFormatter._();

  static String workerPay(int paise, {String symbol = '₹'}) =>
      formatPaise((paise ~/ 100) * 100, symbol: symbol, showZeroDecimals: false);

  static bool matchesWork(String name, int paise, String query) {
    final text = query.toLowerCase().trim();
    final price = text.replaceAll('₹', '').replaceAll(',', '').trim();
    return name.toLowerCase().contains(text) ||
        (price.isNotEmpty && paiseToDecimalString(paise).contains(price));
  }

  static final NumberFormat _indianGrouping = NumberFormat('#,##,##0', 'en_IN');

  /// Formats integer [paise] into a localized string such as `₹1,250.50`.
  static String formatPaise(
    int paise, {
    String symbol = '₹',
    bool showZeroDecimals = true,
  }) {
    final isNegative = paise < 0;
    final absPaise = paise.abs();
    final rupees = absPaise ~/ 100;
    final remPaise = absPaise % 100;

    final rupeeStr = _indianGrouping.format(rupees);
    final sign = isNegative ? '-' : '';

    if (!showZeroDecimals && remPaise == 0) {
      return '$sign$symbol$rupeeStr';
    }
    final paiseStr = remPaise.toString().padLeft(2, '0');
    return '$sign$symbol$rupeeStr.$paiseStr';
  }

  /// Parses a user-entered rupee string (e.g. `"125.50"` or `"125"`) into
  /// integer paise without floating-point arithmetic.
  static int? tryParseRupeesToPaise(String input) {
    final trimmed = input.trim().replaceAll(',', '');
    if (trimmed.isEmpty) return null;

    final match = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
    if (match == null) return null;

    final isNegative = match.group(1) == '-';
    final rupees = int.tryParse(match.group(2) ?? '');
    if (rupees == null) return null;

    final decimalPart = (match.group(3) ?? '').padRight(2, '0');
    final paisePart = int.tryParse(decimalPart) ?? 0;

    final total = rupees * 100 + paisePart;
    return isNegative ? -total : total;
  }

  /// Converts integer paise to a plain decimal string (e.g. `125.50`) for CSV/forms.
  static String paiseToDecimalString(int paise) {
    final isNegative = paise < 0;
    final abs = paise.abs();
    final r = abs ~/ 100;
    final p = (abs % 100).toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}$r.$p';
  }
}
