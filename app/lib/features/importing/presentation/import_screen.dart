import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../../finance/domain/finance_models.dart';
import '../../finance/presentation/transaction_sheet.dart';
import '../domain/importers.dart';

/// Importación de extractos CSV con revisión previa (spec §6 y §14).
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  CsvParseResult? _result;
  String? _fileName;
  String? _accountId;
  final _selected = <int>{};
  bool _busy = false;

  Future<void> _pick() async {
    final f = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'CSV',
          extensions: ['csv', 'txt'],
          mimeTypes: ['text/csv', 'text/comma-separated-values', 'text/plain', 'application/vnd.ms-excel'],
          uniformTypeIdentifiers: ['public.comma-separated-values-text', 'public.plain-text'],
        ),
      ],
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    // Muchos bancos exportan en Latin-1: si no es UTF-8 válido, se lee como Latin-1.
    String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      text = latin1.decode(bytes);
    }
    final r = CsvImporter.parse(text);
    setState(() {
      _fileName = f.name;
      _result = r;
      _selected
        ..clear()
        ..addAll(List.generate(r.rows.length, (i) => i));
    });
  }

  Future<void> _import() async {
    final r = _result;
    if (r == null || _accountId == null) return;
    setState(() => _busy = true);
    final rows = [for (final i in _selected.toList()..sort()) r.rows[i]];
    final res = await ref.read(financeRepositoryProvider).importRows(_accountId!, rows);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (res) {
      case Ok(value: (final imported, final skipped)):
        showFinovaMessage(context, 'Importados $imported movimientos${skipped > 0 ? ' · $skipped ya existían' : ''}');
        Navigator.pop(context);
      case Err(:final failure):
        showFinovaMessage(context, failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    _accountId ??= accounts.firstOrNull?.id;
    final r = _result;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar extracto')),
      bottomNavigationBar: r == null || r.rows.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(FinovaSpacing.md),
                child: FinovaButton(
                  label: 'Importar ${_selected.length} movimientos',
                  loading: _busy,
                  onPressed: _selected.isEmpty || _accountId == null ? null : _import,
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(FinovaSpacing.md),
        children: [
          Text(
            'Descarga el extracto de tu banco en CSV y elígelo aquí. Revisa los movimientos antes de importarlos; '
            'los que ya importaste antes se omiten.',
            style: context.text.bodyMedium?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: FinovaSpacing.md),
          OutlinedButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(_fileName ?? 'Elegir archivo CSV'),
          ),
          if (accounts.isNotEmpty) ...[
            const SizedBox(height: FinovaSpacing.md),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _accountId,
              decoration: const InputDecoration(labelText: 'Cuenta'),
              items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
              onChanged: (v) => setState(() => _accountId = v),
            ),
          ] else
            Text('Primero crea una cuenta.', style: TextStyle(color: p.warning)),
          if (r != null) ...[
            const SizedBox(height: FinovaSpacing.md),
            for (final e in r.errors.take(5)) Text(e, style: context.text.bodySmall?.copyWith(color: p.warning)),
            if (r.errors.length > 5)
              Text('… y ${r.errors.length - 5} líneas más con errores.', style: context.text.bodySmall),
            for (var i = 0; i < r.rows.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _selected.contains(i),
                onChanged: (v) => setState(() => v == true ? _selected.add(i) : _selected.remove(i)),
                title: Text(r.rows[i].description, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(DateFormat('d MMM y', 'es_CO').format(r.rows[i].date), style: context.text.bodySmall),
                secondary: MoneyText(Money(r.rows[i].amount, ref.watch(baseCurrencyProvider)), colored: true),
              ),
          ],
        ],
      ),
    );
  }
}

/// Escáner disponible solo donde hay reconocimiento de texto en el dispositivo.
bool get scannerSupported => Platform.isAndroid || Platform.isIOS;

/// Toma una foto (o elige de la galería), lee el texto en el dispositivo y abre el registro
/// con los datos encontrados para revisarlos (nunca guarda sin revisión, spec §14).
Future<void> scanReceipt(BuildContext context, WidgetRef ref, {required bool camera}) async {
  final img = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    imageQuality: 85,
  );
  if (img == null || !context.mounted) return;
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  String text;
  try {
    text = (await recognizer.processImage(InputImage.fromFilePath(img.path))).text;
  } catch (_) {
    if (context.mounted) showFinovaMessage(context, 'No se pudo leer la imagen.');
    return;
  } finally {
    await recognizer.close();
  }
  if (!context.mounted) return;
  final data = ReceiptParser.parse(text);
  final cats = ref.read(categoriesProvider).value ?? const <Category>[];
  final catId = data.categoryKey == null ? null : _systemCategory(cats, data.categoryKey!);
  if (data.total == null) showFinovaMessage(context, 'No encontramos el total con seguridad: escríbelo tú.');
  await openTransactionSheet(
    context,
    prefill: TransactionPrefill(
      amount: data.total,
      description: [
        data.merchant,
        if (data.tax != null) 'IVA ${MoneyFormatter.format(Money(data.tax!, 'COP'))}',
      ].whereType<String>().join(' · '),
      date: data.date,
      categoryId: catId,
    ),
  );
}

String? _systemCategory(List<Category> cats, String key) {
  const names = {
    'expense.food': 'Alimentación',
    'expense.transport': 'Transporte',
    'expense.health': 'Salud',
    'expense.shopping': 'Compras',
    'expense.utilities': 'Servicios',
    'expense.entertainment': 'Entretenimiento',
  };
  return cats.where((c) => c.isSystem && c.kind == CategoryKind.expense && c.name == names[key]).firstOrNull?.id;
}

/// Datos iniciales sugeridos para un movimiento (escáner).
class TransactionPrefill {
  const TransactionPrefill({this.amount, this.description = '', this.date, this.categoryId});
  final Decimal? amount;
  final String description;
  final DateTime? date;
  final String? categoryId;
}
