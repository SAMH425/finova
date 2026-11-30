import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../features/finance/domain/finance_models.dart';
import '../money/money.dart';

/// Datos de un reporte para un periodo.
class ReportData {
  ReportData({
    required this.title,
    required this.from,
    required this.to,
    required this.currency,
    required this.transactions,
  });

  final String title;
  final DateTime from;
  final DateTime to;
  final String currency;
  final List<FinTransaction> transactions;

  late final List<FinTransaction> _inCurrency = transactions.where((t) => t.amount.currency == currency).toList();

  Money get income => _sum(_inCurrency.where((t) => t.type == TxType.income));
  Money get expenses =>
      _sum(_inCurrency.where((t) => t.type == TxType.expense || t.type == TxType.debtPayment)) -
      _sum(_inCurrency.where((t) => t.type == TxType.refund));
  Money get balance => income - expenses;

  /// Gastos netos por categoría, de mayor a menor.
  List<(String, Money)> get byCategory {
    final m = <String, int>{};
    for (final t in _inCurrency) {
      final sign = switch (t.type) {
        TxType.expense || TxType.debtPayment => 1,
        TxType.refund => -1,
        _ => 0,
      };
      if (sign == 0) continue;
      final k = t.categoryName ?? 'Sin categoría';
      m[k] = (m[k] ?? 0) + sign * t.amount.minor;
    }
    final out = [
      for (final e in m.entries)
        if (e.value > 0) (e.key, Money.fromMinor(e.value, currency)),
    ];
    out.sort((a, b) => b.$2.minor.compareTo(a.$2.minor));
    return out;
  }

  Money _sum(Iterable<FinTransaction> ts) => ts.fold(Money.zero(currency), (a, t) => a + t.amount);

  String get period =>
      '${DateFormat('d MMM y', 'es_CO').format(from)} – '
      '${DateFormat('d MMM y', 'es_CO').format(to.subtract(const Duration(seconds: 1)))}';
}

List<List<Object>> _rows(ReportData r) => [
  ['Fecha', 'Tipo', 'Cuenta', 'Cuenta destino', 'Categoría', 'Descripción', 'Etiquetas', 'Importe', 'Moneda'],
  for (final t in r.transactions)
    [
      DateFormat('yyyy-MM-dd').format(t.occurredAt),
      t.type.label,
      t.accountName,
      t.destinationAccountName ?? '',
      t.categoryName ?? '',
      t.description,
      t.tags.join(', '),
      // Importe con signo según su efecto; valor exacto con punto decimal.
      (t.type == TxType.transfer ? t.amount : t.signedAmount).amount.toString(),
      t.amount.currency,
    ],
];

/// CSV con separador ";" (lo abre bien Excel en configuración regional de Colombia) y BOM UTF-8.
Uint8List exportCsv(ReportData r) {
  String cell(Object v) {
    final s = v.toString();
    return s.contains(RegExp('[;"\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  final text = _rows(r).map((row) => row.map(cell).join(';')).join('\r\n');
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);
}

/// Excel (.xlsx) mínimo y válido: hoja "Movimientos" y hoja "Resumen". Sin dependencias extra.
Uint8List exportXlsx(ReportData r) {
  String esc(String s) =>
      const HtmlEscape(HtmlEscapeMode.element).convert(s).replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  String col(int i) {
    var n = i + 1, s = '';
    while (n > 0) {
      final m = (n - 1) % 26;
      s = String.fromCharCode(65 + m) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  String sheet(List<List<Object>> rows, {Set<int> numeric = const {}}) {
    final b = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>',
    );
    for (var r = 0; r < rows.length; r++) {
      b.write('<row r="${r + 1}">');
      for (var c = 0; c < rows[r].length; c++) {
        final ref = '${col(c)}${r + 1}';
        final v = rows[r][c].toString();
        if (r > 0 && numeric.contains(c) && num.tryParse(v) != null) {
          b.write('<c r="$ref"><v>$v</v></c>');
        } else {
          b.write('<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${esc(v)}</t></is></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData></worksheet>');
    return b.toString();
  }

  final summary = <List<Object>>[
    ['Concepto', 'Valor'],
    ['Periodo', r.period],
    ['Ingresos', r.income.amount.toString()],
    ['Gastos', r.expenses.amount.toString()],
    ['Balance', r.balance.amount.toString()],
    ['', ''],
    ['Categoría', 'Gasto'],
    for (final (name, m) in r.byCategory) [name, m.amount.toString()],
  ];

  final files = <String, String>{
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '<sheet name="Movimientos" sheetId="1" r:id="rId1"/><sheet name="Resumen" sheetId="2" r:id="rId2"/>'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
        '</Relationships>',
    'xl/worksheets/sheet1.xml': sheet(_rows(r), numeric: {7}),
    'xl/worksheets/sheet2.xml': sheet(summary, numeric: {1}),
  };
  final archive = Archive();
  for (final e in files.entries) {
    final bytes = utf8.encode(e.value);
    archive.addFile(ArchiveFile(e.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// Reporte PDF con resumen, categorías y movimientos.
Future<Uint8List> exportPdf(ReportData r) async {
  // Las fuentes estándar de PDF no tienen el signo menos tipográfico: se usa el guion normal.
  String m(Money x) => MoneyFormatter.format(x).replaceAll('−', '-');
  final doc = pw.Document(title: r.title, author: 'FINOVA');
  final accent = PdfColor.fromInt(0xFF7161E8);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (c) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'FINOVA',
            style: pw.TextStyle(color: accent, fontWeight: pw.FontWeight.bold, letterSpacing: 2),
          ),
          pw.Text(r.period, style: const pw.TextStyle(fontSize: 9)),
        ],
      ),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Página ${c.pageNumber} de ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8)),
      ),
      build: (c) => [
        pw.SizedBox(height: 12),
        pw.Text(r.title, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 12),
        pw.Row(
          children: [
            for (final (label, v) in [('Ingresos', r.income), ('Gastos', r.expenses), ('Balance', r.balance)])
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.only(right: 8),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
                      pw.Text(m(v), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (r.byCategory.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Text('Gastos por categoría', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Categoría', 'Gasto'],
            data: [
              for (final (n, v) in r.byCategory) [n, m(v)],
            ],
            cellAlignments: {1: pw.Alignment.centerRight},
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
          ),
        ],
        pw.SizedBox(height: 16),
        pw.Text('Movimientos (${r.transactions.length})', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['Fecha', 'Descripción', 'Categoría', 'Cuenta', 'Importe'],
          data: [
            for (final t in r.transactions)
              [
                DateFormat('dd/MM/yyyy').format(t.occurredAt),
                t.title,
                t.categoryName ?? t.type.label,
                t.accountName,
                m(t.type == TxType.transfer ? t.amount : t.signedAmount),
              ],
          ],
          cellAlignments: {4: pw.Alignment.centerRight},
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8),
          cellStyle: const pw.TextStyle(fontSize: 8),
        ),
      ],
    ),
  );
  return doc.save();
}
