import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:csv/csv.dart';
import 'package:decimal/decimal.dart';

import '../../../core/money/money.dart';

/// Fila leída de un extracto CSV, pendiente de revisión.
class ImportRow {
  const ImportRow({required this.date, required this.description, required this.amount, required this.line});
  final DateTime date;
  final String description;

  /// Con signo: negativo = salida de dinero.
  final Decimal amount;
  final int line;

  String hashFor(String accountId) => sha1
      .convert(
        utf8.encode('$accountId|${date.toIso8601String().substring(0, 10)}|$amount|${description.toLowerCase()}'),
      )
      .toString();
}

class CsvParseResult {
  const CsvParseResult(this.rows, this.errors);
  final List<ImportRow> rows;
  final List<String> errors;
}

/// Interpreta extractos bancarios en CSV. Detecta separador, encabezados en español/inglés,
/// columnas de débito/crédito separadas y formatos de fecha comunes en Colombia.
abstract final class CsvImporter {
  static final _dateKeys = ['fecha', 'date'];
  static final _descKeys = ['descrip', 'concepto', 'detalle', 'referencia', 'description', 'memo'];
  static final _amountKeys = ['valor', 'monto', 'importe', 'amount', 'cantidad'];
  static final _debitKeys = ['débito', 'debito', 'cargo', 'retiro', 'debit'];
  static final _creditKeys = ['crédito', 'credito', 'abono', 'deposito', 'depósito', 'credit'];

  static CsvParseResult parse(String text) {
    final clean = text.replaceFirst('﻿', '').trim();
    if (clean.isEmpty) return const CsvParseResult([], ['El archivo está vacío.']);
    final firstLine = clean.split(RegExp(r'\r?\n')).first;
    final delimiter = [';', '\t', ','].reduce((a, b) => firstLine.split(a).length >= firstLine.split(b).length ? a : b);
    final table = Csv(fieldDelimiter: delimiter, lineDelimiter: '\n', dynamicTyping: false)
        .decode(clean.replaceAll('\r\n', '\n'))
        .map((r) => r.map((c) => c.toString().trim()).toList())
        .where((r) => r.any((c) => c.isNotEmpty))
        .toList();
    if (table.length < 2) return const CsvParseResult([], ['No hay filas para importar.']);

    final header = table.first.map((h) => h.toLowerCase()).toList();
    int find(List<String> keys) => header.indexWhere((h) => keys.any(h.contains));
    final iDate = find(_dateKeys);
    final iDesc = find(_descKeys);
    final iAmount = find(_amountKeys);
    final iDebit = find(_debitKeys);
    final iCredit = find(_creditKeys);
    if (iDate < 0) return const CsvParseResult([], ['No se encontró la columna de fecha.']);
    if (iAmount < 0 && (iDebit < 0 || iCredit < 0)) {
      return const CsvParseResult([], ['No se encontró la columna de valor (o las de débito y crédito).']);
    }

    final rows = <ImportRow>[];
    final errors = <String>[];
    for (var i = 1; i < table.length; i++) {
      final r = table[i];
      String at(int idx) => idx >= 0 && idx < r.length ? r[idx] : '';
      final date = parseDate(at(iDate));
      Decimal? amount;
      if (iAmount >= 0 && at(iAmount).isNotEmpty) {
        amount = parseAmount(at(iAmount));
      } else {
        final debit = at(iDebit).isEmpty ? Decimal.zero : parseAmount(at(iDebit));
        final credit = at(iCredit).isEmpty ? Decimal.zero : parseAmount(at(iCredit));
        if (debit != null && credit != null) amount = credit - debit.abs();
      }
      if (date == null || amount == null || amount == Decimal.zero) {
        errors.add('Línea ${i + 1}: no se pudo leer la fecha o el valor.');
        continue;
      }
      rows.add(
        ImportRow(
          date: date,
          description: at(iDesc).isEmpty ? 'Movimiento importado' : at(iDesc),
          amount: amount,
          line: i + 1,
        ),
      );
    }
    return CsvParseResult(rows, errors);
  }

  /// dd/MM/yyyy, dd-MM-yyyy, yyyy-MM-dd, yyyy/MM/dd, dd/MM/yy.
  static DateTime? parseDate(String s) {
    final t = s.trim().split(RegExp(r'[ T]')).first;
    var m = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(t);
    if (m != null) return _valid(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})$').firstMatch(t);
    if (m != null) {
      var y = int.parse(m[3]!);
      if (y < 100) y += 2000;
      return _valid(y, int.parse(m[2]!), int.parse(m[1]!));
    }
    return null;
  }

  static DateTime? _valid(int y, int mo, int d) {
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, mo, d);
    return dt.month == mo ? dt : null;
  }

  /// Acepta "-1.234,56", "1,234.56", "$ 300.000", "(5.000)" y "300000".
  static Decimal? parseAmount(String s) {
    var t = s.trim().replaceAll(RegExp(r'[\s$€]|COP|USD'), '');
    var negative = false;
    if (t.startsWith('(') && t.endsWith(')')) {
      negative = true;
      t = t.substring(1, t.length - 1);
    }
    if (t.startsWith('-') || t.startsWith('−')) {
      negative = true;
      t = t.substring(1);
    }
    if (t.endsWith('-')) {
      negative = true;
      t = t.substring(0, t.length - 1);
    }
    Decimal? v = MoneyFormatter.parse(t);
    // Formato inglés "1,234.56": coma de miles y punto decimal.
    if (v == null && RegExp(r'^\d{1,3}(,\d{3})*(\.\d+)?$').hasMatch(t)) v = Decimal.tryParse(t.replaceAll(',', ''));
    v ??= Decimal.tryParse(t);
    if (v == null) return null;
    return negative ? -v : v;
  }
}

/// Datos leídos de una factura. Los campos dudosos quedan en null para que el usuario los complete.
class ReceiptData {
  const ReceiptData({this.merchant, this.date, this.total, this.tax, this.categoryKey});
  final String? merchant;
  final DateTime? date;
  final Decimal? total;
  final Decimal? tax;
  final String? categoryKey;
}

abstract final class ReceiptParser {
  static const _categoryHints = <String, List<String>>{
    'expense.food': [
      'restaurante',
      'exito',
      'éxito',
      'd1',
      'ara',
      'olimpica',
      'olímpica',
      'carulla',
      'jumbo',
      'panaderia',
      'panadería',
      'mercado',
      'supermercado',
      'rappi',
      'corral',
      'crepes',
    ],
    'expense.transport': [
      'terpel',
      'texaco',
      'primax',
      'gasolina',
      'combustible',
      'peaje',
      'parqueadero',
      'uber',
      'didi',
      'cabify',
      'taxi',
    ],
    'expense.health': [
      'farmacia',
      'drogueria',
      'droguería',
      'cruz verde',
      'farmatodo',
      'clinica',
      'clínica',
      'laboratorio',
    ],
    'expense.shopping': ['falabella', 'homecenter', 'zara', 'tienda', 'almacen', 'almacén', 'ktronix', 'alkosto'],
    'expense.utilities': ['epm', 'codensa', 'enel', 'vanti', 'acueducto', 'claro', 'movistar', 'tigo', 'etb'],
    'expense.entertainment': ['cine', 'cinecolombia', 'cinemark', 'procinal', 'teatro'],
  };

  static ReceiptData parse(String text) {
    final lines = text.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) return const ReceiptData();
    final lower = text.toLowerCase();

    // Comercio: primera línea con letras que no sea un dato fiscal o de encabezado genérico.
    final merchant = lines.firstWhere(
      (l) =>
          RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{3,}').hasMatch(l) &&
          !RegExp(r'nit|factura|fecha|tel|dir|resoluci|régimen|regimen|www|http', caseSensitive: false).hasMatch(l),
      orElse: () => '',
    );

    DateTime? date;
    for (final m in RegExp(r'(\d{1,4}[-/.]\d{1,2}[-/.]\d{2,4})').allMatches(text)) {
      date = CsvImporter.parseDate(m.group(1)!);
      if (date != null) break;
    }

    Decimal? amountIn(String line) {
      Decimal? best;
      for (final m in RegExp(
        r'\$?\s?\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?|\$?\s?\d+(?:[.,]\d{1,2})?',
      ).allMatches(line)) {
        final v = CsvImporter.parseAmount(m.group(0)!);
        if (v != null && (best == null || v > best)) best = v;
      }
      return best;
    }

    Decimal? total;
    for (final l in lines) {
      final ll = l.toLowerCase();
      if (ll.contains('total') && !ll.contains('subtotal') && !ll.contains('items') && !ll.contains('artículos')) {
        final v = amountIn(l);
        if (v != null && (total == null || v > total)) total = v;
      }
    }
    Decimal? tax;
    for (final l in lines) {
      if (RegExp(r'\biva\b|impuesto|impoconsumo', caseSensitive: false).hasMatch(l)) {
        final v = amountIn(l);
        if (v != null && (total == null || v < total)) tax = v;
      }
    }

    String? category;
    for (final e in _categoryHints.entries) {
      if (e.value.any(lower.contains)) {
        category = e.key;
        break;
      }
    }

    return ReceiptData(
      merchant: merchant.isEmpty ? null : _titleCase(merchant),
      date: date,
      total: total != null && total > Decimal.zero ? total : null,
      tax: tax,
      categoryKey: category,
    );
  }

  static String _titleCase(String s) {
    final t = s.length > 40 ? s.substring(0, 40) : s;
    return t.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
  }
}
