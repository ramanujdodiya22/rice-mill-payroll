import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/date_utils.dart';

typedef Section = ({String title, List<String> headers, List<List<Object>> rows});

String reportText(Object item) => item is double ? item.toStringAsFixed(2) : item.toString();

Future<Uint8List> reportPdf(String title, List<Section> sections) async {
  final doc = pw.Document();
  String clean(String s) => s.replaceAll('₹', 'Rs. ').replaceAll('→', 'to');
  doc.addPage(pw.MultiPage(
    maxPages: 1000,
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(28),
    header: (_) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10),
        child: pw.Text(clean(title), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold))),
    footer: (c) => pw.Text('Page ${c.pageNumber} / ${c.pagesCount}'),
    build: (_) => [
      for (final section in sections) ...[
        pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 8),
            child: pw.Text(clean(section.title))),
        if (section.rows.isEmpty) pw.Text('No records')
        else pw.TableHelper.fromTextArray(
          headers: section.headers.map(clean).toList(),
          data: [for (final row in section.rows) [for (final value in row) clean(reportText(value))]],
          headerDecoration: const pw.BoxDecoration(color: PdfColors.green50),
          headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 9),
          columnWidths: {
            for (var i = 0; i < section.headers.length; i++)
              i: RegExp('Name|Work Type|Description|Reason|Remarks|Crew').hasMatch(section.headers[i])
                  ? const pw.FlexColumnWidth(2)
                  : const pw.FlexColumnWidth(),
          },
        ),
      ],
    ],
  ));
  return doc.save();
}

List<int> reportExcel(String title, List<Section> sections) {
  final book = xl.Excel.createExcel();
  book.rename('Sheet1', 'Report');
  final sheet = book['Report'];
  final widths = <int, double>{};
  void heading(String text, int cols) {
    final row = sheet.maxRows;
    sheet.merge(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        xl.CellIndex.indexByColumnRow(columnIndex: cols - 1, rowIndex: row),
        customValue: xl.TextCellValue(text));
    sheet.setRowHeight(row, 40);
    sheet.rows[row].first!.cellStyle = xl.CellStyle(bold: true, textWrapping: xl.TextWrapping.WrapText);
  }
  heading(title, sections.first.headers.length);
  for (final s in sections) {
    heading(s.title, s.headers.length);
    final top = sheet.maxRows;
    for (final row in [s.headers, ...s.rows]) {
      sheet.appendRow([for (final v in row)
        if (v is int) xl.IntCellValue(v)
        else if (v is double) xl.DoubleCellValue(v)
        else xl.TextCellValue(v.toString())]);
      for (var i = 0; i < row.length; i++) {
        final width = (reportText(row[i]).length + 5).clamp(18, 85).toDouble();
        if (width > (widths[i] ?? 0)) widths[i] = width;
      }
    }
    for (final cell in sheet.rows[top]) {
      cell?.cellStyle = xl.CellStyle(bold: true, backgroundColorHexVal: xl.ExcelColor.fromHexString('FFE5F1E8'));
    }
  }
  widths.forEach((i, width) => sheet.setColumnWidth(i, width));
  return book.encode()!;
}

class ReportButton extends StatelessWidget {
  final String mill, title;
  final List<Section> Function() sections;
  final String? warning;
  final String label;
  const ReportButton({super.key, required this.mill, required this.title,
    required this.sections, this.warning, this.label = 'Print / Export'});

  Future<void> _run(BuildContext context, String mode) async {
    final messenger = ScaffoldMessenger.of(context);
    void notify(String message) {
      if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(message)));
    }
    if (warning != null) {
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        content: Text(warning!), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))]));
      return;
    }
    try {
      final data = sections();
      final heading = '$mill | $title | Printed ${AppDateUtils.formatDisplay(AppDateUtils.todayIso())}';
      if (mode == 'print') {
        final bytes = await reportPdf(heading, data);
        await Printing.layoutPdf(onLayout: (_) async => bytes);
        return;
      }
      final name = title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
      final path = await FilePicker.platform.saveFile(fileName: '$name.$mode',
          type: FileType.custom, allowedExtensions: [mode]);
      if (path == null) return;
      final bytes = mode == 'xlsx' ? reportExcel(heading, data) : await reportPdf(heading, data);
      await File(path.toLowerCase().endsWith('.$mode') ? path : '$path.$mode').writeAsBytes(bytes);
      notify('Report saved.');
    } catch (e) {
      notify('Could not prepare report. $e');
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: label,
    onSelected: (mode) => _run(context, mode),
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'print', child: Text('Print')),
      PopupMenuItem(value: 'pdf', child: Text('Save PDF')),
      PopupMenuItem(value: 'xlsx', child: Text('Save Excel')),
    ],
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6,
        children: [const Icon(Icons.print_outlined), Text(label), const Icon(Icons.arrow_drop_down)])),
  );
}
