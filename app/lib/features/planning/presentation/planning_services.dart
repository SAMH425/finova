import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../finance/domain/finance_models.dart';

/// Servicios en segundo plano mientras la app está abierta:
/// - reprograma los avisos cuando cambian los recordatorios;
/// - envía UNA notificación por umbral de presupuesto alcanzado y mes (sin duplicados).
class PlanningServices extends ConsumerStatefulWidget {
  const PlanningServices({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PlanningServices> createState() => _PlanningServicesState();
}

class _PlanningServicesState extends ConsumerState<PlanningServices> {
  bool _initialized = false;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    final profile = ref.read(profileProvider).value;
    if (profile == null || !profile.onboarded) return;
    _initialized = true;
    final svc = ref.read(notificationServiceProvider);
    await svc.init(profile.timezone);
    await svc.requestPermission();
    final reminders = ref.read(pendingRemindersProvider).value;
    if (reminders != null) await svc.reschedule(reminders);
  }

  Future<void> _budgetAlerts(List<Budget> budgets) async {
    await _ensureInit();
    final month = DateFormat('yyyy-MM').format(ref.read(clockProvider)());
    final repo = ref.read(planningRepositoryProvider);
    for (final b in budgets) {
      final reached = b.reachedThreshold;
      if (reached == null) continue;
      // Se registran también los umbrales menores: si de golpe se pasa al 90 % solo llega un aviso.
      var isNew = false;
      for (final t in budgetThresholds.where((t) => t <= reached)) {
        isNew = await repo.markNotified('budget:${b.id}:$month:$t') || isNew;
      }
      if (!isNew) continue;
      await ref
          .read(notificationServiceProvider)
          .showNow(
            ('${b.id}$month').hashCode & 0x7fffffff,
            reached >= 100 ? 'Presupuesto superado' : 'Presupuesto al $reached %',
            '${b.name}: ${b.percent} % usado este mes.',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (_, _) => _ensureInit());
    ref.listen(pendingRemindersProvider, (_, next) async {
      final list = next.value;
      if (list == null) return;
      await _ensureInit();
      await ref.read(notificationServiceProvider).reschedule(list);
    });
    ref.listen(budgetsProvider, (_, next) {
      final list = next.value;
      if (list != null) _budgetAlerts(list);
    });
    return widget.child;
  }
}
