import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../../core/money/money.dart';
import '../../../design_system/design_system.dart';
import '../domain/planning_models.dart';

const goalIcons = <String, IconData>{
  'flag': Icons.flag_outlined,
  'car': Icons.directions_car_outlined,
  'home': Icons.home_outlined,
  'travel': Icons.flight_takeoff_rounded,
  'shield': Icons.shield_outlined,
  'school': Icons.school_outlined,
  'gift': Icons.card_giftcard_outlined,
};

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Metas de ahorro')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('goal.add'),
        onPressed: () => _goalForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Meta'),
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const FinovaErrorView(message: 'No pudimos cargar tus metas.'),
        data: (list) => list.isEmpty
            ? const FinovaEmptyState(
                icon: Icons.flag_outlined,
                title: 'Sin metas',
                message: 'Carro, vivienda, viaje, fondo de emergencia… Crea una meta y registra tus aportes.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(FinovaSpacing.md, 0, FinovaSpacing.md, 96),
                children: [
                  for (final g in list) ...[GoalCard(goal: g), const SizedBox(height: FinovaSpacing.sm)],
                ],
              ),
      ),
    );
  }
}

class GoalCard extends ConsumerWidget {
  const GoalCard({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final g = goal;
    final now = ref.watch(clockProvider)();
    final eta = g.monthsToGoal;
    final need = g.requiredMonthly(now);
    return FinovaCard(
      onTap: () => _contribute(context, ref, g),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(goalIcons[g.icon] ?? Icons.flag_outlined, color: p.accent),
              const SizedBox(width: FinovaSpacing.sm),
              Expanded(child: Text(g.name, style: context.text.titleMedium)),
              Text(
                '${(g.progress * 100).round()} %',
                style: context.text.titleMedium?.copyWith(color: g.completed ? p.positive : null),
              ),
              PopupMenuButton<String>(
                tooltip: 'Más opciones',
                onSelected: (v) async {
                  if (v == 'edit') return _goalForm(context, ref, existing: g);
                  if (v == 'archive') {
                    final ok = await confirmDestructive(
                      context,
                      title: 'Archivar meta',
                      message: '"${g.name}" dejará de aparecer.',
                      confirmLabel: 'Archivar',
                    );
                    if (ok) await ref.read(planningRepositoryProvider).archiveGoal(g.id);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'archive', child: Text('Archivar')),
                ],
              ),
            ],
          ),
          const SizedBox(height: FinovaSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(FinovaRadius.pill),
            child: LinearProgressIndicator(
              value: g.progress,
              minHeight: 8,
              backgroundColor: p.border,
              color: g.completed ? p.positive : p.accent,
            ),
          ),
          const SizedBox(height: FinovaSpacing.xs),
          Text(
            '${MoneyFormatter.format(g.saved)} de ${MoneyFormatter.format(g.target)}',
            style: context.text.bodySmall,
          ),
          Text(
            g.completed
                ? '¡Meta cumplida!'
                : [
                    if (eta != null) 'A tu ritmo (${MoneyFormatter.format(g.monthlyPace)}/mes) la logras en $eta meses',
                    if (eta == null) 'Registra aportes para estimar cuándo la logras',
                    if (need != null)
                      'Para el ${DateFormat('d MMM y', 'es_CO').format(g.targetDate!)} necesitas ${MoneyFormatter.format(need)}/mes',
                  ].join('. '),
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

Future<void> _contribute(BuildContext context, WidgetRef ref, Goal g) async {
  final c = TextEditingController();
  var withdraw = false;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text(g.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Aportar')),
                ButtonSegment(value: true, label: Text('Retirar')),
              ],
              selected: {withdraw},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => withdraw = s.first),
            ),
            const SizedBox(height: FinovaSpacing.sm),
            TextField(
              key: const Key('goal.amount'),
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Importe', errorText: error),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
            key: const Key('goal.amountSave'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final v = MoneyFormatter.parse(c.text);
              if (v == null || v <= Decimal.zero) return setState(() => error = 'Importe no válido');
              final r = await ref
                  .read(planningRepositoryProvider)
                  .contribute(g.id, Money(withdraw ? -v : v, g.target.currency));
              if (!d.mounted) return;
              switch (r) {
                case Ok():
                  Navigator.pop(d);
                case Err(:final failure):
                  setState(() => error = failure.message);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  c.dispose();
}

Future<void> _goalForm(BuildContext context, WidgetRef ref, {Goal? existing}) async {
  final name = TextEditingController(text: existing?.name);
  final target = TextEditingController(
    text: existing == null ? '' : MoneyFormatter.format(existing.target).replaceAll(RegExp(r'^[^\d]+'), ''),
  );
  var icon = existing?.icon ?? 'flag';
  DateTime? date = existing?.targetDate;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text(existing == null ? 'Nueva meta' : 'Editar meta'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('goal.name'),
                controller: name,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              TextField(
                key: const Key('goal.target'),
                controller: target,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Importe objetivo'),
              ),
              const SizedBox(height: FinovaSpacing.sm),
              Wrap(
                spacing: FinovaSpacing.xs,
                children: [
                  for (final e in goalIcons.entries)
                    ChoiceChip(
                      label: Icon(e.value, size: 18),
                      selected: icon == e.key,
                      onSelected: (_) => setState(() => icon = e.key),
                    ),
                ],
              ),
              const SizedBox(height: FinovaSpacing.sm),
              OutlinedButton.icon(
                icon: const Icon(Icons.event_outlined),
                label: Text(date == null ? 'Fecha objetivo (opcional)' : DateFormat('d MMM y', 'es_CO').format(date!)),
                onPressed: () async {
                  final now = DateTime.now();
                  final p = await showDatePicker(
                    context: d,
                    initialDate: date ?? DateTime(now.year + 1, now.month, now.day),
                    firstDate: now,
                    lastDate: DateTime(now.year + 50),
                  );
                  if (p != null) setState(() => date = p);
                },
              ),
              if (error != null) Text(error!, style: TextStyle(color: context.palette.negative)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
            key: const Key('goal.save'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final v = MoneyFormatter.parse(target.text);
              if (v == null || v <= Decimal.zero) return setState(() => error = 'Importe no válido');
              final r = await ref
                  .read(planningRepositoryProvider)
                  .saveGoal(
                    name: name.text,
                    target: Money(v, ref.read(baseCurrencyProvider)),
                    targetDate: date,
                    icon: icon,
                    id: existing?.id,
                  );
              if (!d.mounted) return;
              switch (r) {
                case Ok():
                  Navigator.pop(d);
                case Err(:final failure):
                  setState(() => error = failure.message);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  name.dispose();
  target.dispose();
}
