import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../design_system/design_system.dart';
import '../domain/finance_models.dart';
import 'finance_widgets.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  CategoryKind _kind = CategoryKind.expense;

  Future<void> _add() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_kind == CategoryKind.expense ? 'Nueva categoría de gasto' : 'Nueva categoría de ingreso'),
        content: TextField(
          key: const Key('category.name'),
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Nombre'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          TextButton(
            key: const Key('category.save'),
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    final r = await ref.read(financeRepositoryProvider).createCategory(_kind, name);
    if (r case Err(:final failure) when mounted) showFinovaMessage(context, failure.message);
  }

  Future<void> _archive(Category c) async {
    final ok = await confirmDestructive(
      context,
      title: 'Eliminar categoría',
      message: '"${c.name}" dejará de aparecer. Los movimientos que ya la usan la conservan.',
      confirmLabel: 'Eliminar',
    );
    if (!ok || !mounted) return;
    final r = await ref.read(financeRepositoryProvider).archiveCategory(c.id);
    if (r case Err(:final failure) when mounted) showFinovaMessage(context, failure.message);
  }

  @override
  Widget build(BuildContext context) {
    final cats = (ref.watch(categoriesProvider).value ?? const <Category>[]).where((c) => c.kind == _kind).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Categorías')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('category.add'),
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.all(FinovaSpacing.md),
            child: SegmentedButton<CategoryKind>(
              segments: const [
                ButtonSegment(value: CategoryKind.expense, label: Text('Gastos')),
                ButtonSegment(value: CategoryKind.income, label: Text('Ingresos')),
              ],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
          ),
          for (final c in cats)
            ListTile(
              leading: IconBadge(icon: categoryIcon(c.icon), size: 36),
              title: Text(c.name),
              subtitle: c.isSystem ? const Text('Predeterminada') : null,
              trailing: c.isSystem
                  ? null
                  : IconButton(
                      tooltip: 'Eliminar ${c.name}',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => _archive(c),
                    ),
            ),
        ],
      ),
    );
  }
}
