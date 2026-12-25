import 'dart:io';

import 'package:excel/excel.dart';

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';

class DetectedWorkerImport {
  final String? workerCode;
  final String name;
  final String? phone;
  final String joiningDate;

  const DetectedWorkerImport({
    this.workerCode,
    required this.name,
    this.phone,
    required this.joiningDate,
  });
}

class DetectedRateImport {
  final String name;
  final int ratePaise;
  final String? description;

  const DetectedRateImport({
    required this.name,
    required this.ratePaise,
    this.description,
  });
}

class ExcelImportResult {
  final List<DetectedWorkerImport> workers;
  final List<DetectedRateImport> rates;

  const ExcelImportResult({
    required this.workers,
    required this.rates,
  });
}

/// Auto-detects Worker names/IDs/phones and Work Types/Rates from any uploaded
/// `.xlsx` Excel workbook using flexible header matching.
class ExcelImportService {
  const ExcelImportService();

  Future<ExcelImportResult> parseFile(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    final workers = <DetectedWorkerImport>[];
    final rates = <DetectedRateImport>[];
    final today = AppDateUtils.todayIso();

    for (final sheetName in excel.tables.keys) {
      final sheet = excel.tables[sheetName];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final headerInfo = _findHeaderRow(sheet.rows);
      if (headerInfo == null) continue;

      final (headerIdx, headers) = headerInfo;

      // Detect Work Rate columns
      final workCol = _findColumn(headers, [
        'work type',
        'work name',
        'work',
        'job',
        'category',
        'task',
        'item',
      ]);
      final rateCol = _findColumn(headers, [
        'rate / bag',
        'rate/bag',
        'per bag',
        'rate',
        'price',
        'amount',
      ]);

      if (workCol != null && rateCol != null) {
        final descCol = _findColumn(headers, ['description', 'desc', 'notes']);
        for (var r = headerIdx + 1; r < sheet.rows.length; r++) {
          final row = sheet.rows[r];
          final name = _cellText(row, workCol);
          final rateRaw = _cellText(row, rateCol);
          if (name.isEmpty || rateRaw.isEmpty) continue;

          final cleanedRate = rateRaw.replaceAll('₹', '').replaceAll('Rs.', '').replaceAll('Rs', '').trim();
          final paise = CurrencyFormatter.tryParseRupeesToPaise(cleanedRate);
          if (paise == null || paise <= 0) continue;

          final desc = descCol != null ? _cellText(row, descCol) : '';
          rates.add(
            DetectedRateImport(
              name: name,
              ratePaise: paise,
              description: desc.isEmpty ? null : desc,
            ),
          );
        }
        continue;
      }

      // Detect Worker columns
      final workerNameCol = _findColumn(headers, [
        'worker name',
        'labour name',
        'employee name',
        'worker',
        'name',
      ]);
      if (workerNameCol != null) {
        final codeCol = _findColumn(headers, [
          'worker id',
          'worker code',
          'emp id',
          'code',
          'id',
        ]);
        final phoneCol = _findColumn(headers, [
          'phone',
          'mobile',
          'contact',
          'phone no',
          'mobile no',
        ]);
        final joinCol = _findColumn(headers, [
          'joining date',
          'join date',
          'joined',
        ]);

        for (var r = headerIdx + 1; r < sheet.rows.length; r++) {
          final row = sheet.rows[r];
          final name = _cellText(row, workerNameCol);
          if (name.isEmpty) continue;

          final code = codeCol != null ? _cellText(row, codeCol) : '';
          final phone = phoneCol != null ? _cellText(row, phoneCol) : '';
          final joinRaw = joinCol != null ? _cellText(row, joinCol) : '';
          final joinDate = _tryNormalizeIsoDate(joinRaw) ?? today;

          workers.add(
            DetectedWorkerImport(
              workerCode: code.isEmpty ? null : code,
              name: name,
              phone: phone.isEmpty ? null : phone,
              joiningDate: joinDate,
            ),
          );
        }
      }
    }

    return ExcelImportResult(workers: workers, rates: rates);
  }

  (int, List<String>)? _findHeaderRow(List<List<Data?>> rows) {
    final limit = rows.length < 10 ? rows.length : 10;
    for (var i = 0; i < limit; i++) {
      final texts = rows[i]
          .map((c) => c?.value?.toString().trim().toLowerCase() ?? '')
          .toList();
      final nonEmpty = texts.where((t) => t.isNotEmpty).length;
      if (nonEmpty == 0) continue;

      final hasKnownHeader = texts.any(
        (t) =>
            t.contains('worker') ||
            t == 'name' ||
            t.contains('work') ||
            t.contains('rate'),
      );
      if (hasKnownHeader) {
        return (i, texts);
      }
    }
    return null;
  }

  int? _findColumn(List<String> headers, List<String> candidates) {
    for (final candidate in candidates) {
      for (var i = 0; i < headers.length; i++) {
        if (headers[i] == candidate) return i;
      }
    }
    for (final candidate in candidates) {
      for (var i = 0; i < headers.length; i++) {
        if (headers[i].contains(candidate)) return i;
      }
    }
    return null;
  }

  String _cellText(List<Data?> row, int col) {
    if (col < 0 || col >= row.length) return '';
    return row[col]?.value?.toString().trim() ?? '';
  }

  String? _tryNormalizeIsoDate(String raw) {
    if (raw.isEmpty) return null;
    final match = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(raw);
    return match?.group(1);
  }
}
