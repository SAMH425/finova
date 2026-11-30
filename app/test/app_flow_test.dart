import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:finova/app/finova_app.dart';
import 'package:finova/app/providers.dart';
import 'package:finova/app/router/routes.dart';
import 'package:finova/data/local/database.dart';
import 'package:finova/data/local/local_profile_repository.dart';
import 'package:finova/features/finance/presentation/home_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

/// Pruebas de flujo completo contra una base SQLite real en memoria (sin fakes).
Future<FinovaDatabase> pumpApp(
  WidgetTester tester, {
  Size size = const Size(430, 1000),
  Future<void> Function(FinovaDatabase db)? seed,
}) async {
  final db = FinovaDatabase(NativeDatabase.memory());
  if (seed != null) await tester.runAsync(() => seed(db));
  // No se cierra la BD en memoria: en el reloj falso de las pruebas de widgets, close() espera
  // a temporizadores de Drift que nunca avanzan. Se libera al terminar el proceso de pruebas.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5)); // vacía temporizadores de Drift y SnackBars
  });
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 30, 9)),
      ],
      child: const FinovaApp(),
    ),
  );
  await settle(tester);
  return db;
}

/// Las consultas de Drift resuelven fuera del reloj falso: se deja correr el tiempo real un instante.
Future<void> settle(WidgetTester tester, {int rounds = 10}) async {
  // Bombeos acotados: un indicador de carga infinito no debe colgar la prueba.
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> onboard(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('onboarding.name')), 'Ana');
  await tester.tap(find.byKey(const Key('onboarding.submit')));
  await settle(tester);
}

Future<void> createAccount(WidgetTester tester, String name, String balance) async {
  await tester.tap(find.text('Cuentas').last);
  await settle(tester);
  await tester.tap(find.byTooltip('Agregar cuenta'));
  await settle(tester);
  await tester.enterText(find.byKey(const Key('account.name')), name);
  await tester.enterText(find.byKey(const Key('account.balance')), balance);
  await tester.tap(find.byKey(const Key('account.save')));
  await settle(tester);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('es_CO'));

  testWidgets('primera vez: configuración inicial sin cuenta ni contraseña', (tester) async {
    await pumpApp(tester);
    expect(find.text('Bienvenido a FINOVA'), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding.submit')));
    await settle(tester);
    expect(find.text('Escribe tu nombre'), findsOneWidget);

    await onboard(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Buenos días, Ana'), findsOneWidget);
    expect(find.text('Empieza con tu primera cuenta'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
  });

  testWidgets('crear cuenta y registrar un gasto actualiza saldos y el panel', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await createAccount(tester, 'Bancolombia', '1.000.000');
    expect(find.text('Bancolombia'), findsOneWidget);
    expect(find.text(r'$ 1.000.000'), findsOneWidget);

    await tester.tap(find.byKey(const Key('quickAdd')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('tx.amount')), '300.000');
    await tester.tap(find.text('Alimentación'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tx.save')));
    await settle(tester);

    expect(find.text(r'$ 700.000'), findsOneWidget, reason: 'saldo de la cuenta');
    await tester.tap(find.text('Inicio').last);
    await settle(tester);
    expect(find.text('Patrimonio neto'), findsOneWidget);
    expect(find.text(r'$ 700.000'), findsNWidgets(2), reason: 'patrimonio y dinero disponible');
    expect(find.text(r'−$ 300.000'), findsOneWidget, reason: 'último movimiento');
    expect(find.text('Dónde se va el dinero'), findsOneWidget);
  });

  testWidgets('importe vacío no se registra', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await createAccount(tester, 'Efectivo', '50.000');
    await tester.tap(find.byKey(const Key('quickAdd')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('tx.save')));
    await settle(tester);
    expect(find.text('Escribe un importe mayor que cero'), findsOneWidget);
  });

  testWidgets('sin cuentas, el registro rápido pide crear una', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await tester.tap(find.byKey(const Key('quickAdd')));
    await settle(tester);
    expect(find.text('Primero crea una cuenta'), findsOneWidget);
  });

  testWidgets('borrar todos los datos exige confirmación y vuelve al inicio', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await tester.tap(find.byTooltip('Ajustes'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Borrar todos los datos'), 200);
    await tester.tap(find.text('Borrar todos los datos'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm.destructive')));
    await settle(tester);
    expect(find.text('Bienvenido a FINOVA'), findsOneWidget);
  });

  testWidgets('en PC usa barra lateral y el registro rápido funciona igual', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));
    await onboard(tester);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byKey(const Key('quickAdd')));
    await settle(tester);
    expect(find.text('Primero crea una cuenta'), findsOneWidget);
  });

  testWidgets('crear un presupuesto y verlo en Inicio con su alerta', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await createAccount(tester, 'Banco', '1.000.000');
    await tester.tap(find.byKey(const Key('quickAdd')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('tx.amount')), '95.000');
    await tester.tap(find.text('Alimentación'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tx.save')));
    await settle(tester);

    await tester.tap(find.text('Inicio').last);
    await settle(tester);
    await tester.tap(find.text('Crear'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('budget.add')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('budget.limit')), '100.000');
    await tester.tap(find.byKey(const Key('budget.save')));
    await settle(tester);
    expect(find.text('95 %'), findsOneWidget);
    expect(find.text(r'Quedan $ 5.000'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.textContaining('Llevas el 95 % del presupuesto general'), findsOneWidget);
  });

  testWidgets('con PIN la app arranca bloqueada y solo abre con el PIN correcto', (tester) async {
    await pumpApp(
      tester,
      seed: (db) async {
        final p = LocalProfileRepository(db);
        await p.completeOnboarding(displayName: 'Ana', currency: 'COP', timezone: 'America/Bogota');
        await p.setPin('1234');
      },
    );
    expect(find.text('Ingresa tu PIN'), findsOneWidget);
    expect(find.byType(HomeScreen).hitTestable(), findsNothing);

    for (final d in ['9', '9', '9', '9']) {
      await tester.tap(find.text(d));
      await settle(tester, rounds: 150);
    }
    await tester.tap(find.byIcon(Icons.check_rounded));
    await settle(tester, rounds: 150);
    expect(find.text('PIN incorrecto'), findsOneWidget);

    for (final d in ['1', '2', '3', '4']) {
      await tester.tap(find.text(d));
      await settle(tester, rounds: 150);
    }
    expect(find.text('Ingresa tu PIN'), findsNothing);
    expect(find.text('Buenos días, Ana'), findsOneWidget);
  });

  testWidgets('crear un recordatorio desde el calendario lo muestra en Inicio', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await createAccount(tester, 'Banco', '100.000');
    await tester.tap(find.text('Inicio').last);
    await settle(tester);
    await tester.tap(find.text('Calendario').first);
    await settle(tester);
    await tester.tap(find.byKey(const Key('reminder.add')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('reminder.title')), 'Pagar internet');
    await tester.enterText(find.byKey(const Key('reminder.amount')), '90.000');
    await tester.tap(find.byKey(const Key('reminder.save')));
    await settle(tester);
    expect(find.text('Pagar internet'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('Pagar internet'), findsOneWidget, reason: 'aparece en próximos compromisos');
  });

  testWidgets('el simulador calcula y compara con abono', (tester) async {
    await pumpApp(tester);
    await onboard(tester);
    await createAccount(tester, 'Banco', '1');
    await tester.tap(find.text('Inicio').last);
    await settle(tester);
    final tools = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal);
    await tester.dragUntilVisible(find.text('Simulador'), tools, const Offset(-100, 0));
    await tester.pump();
    await tester.ensureVisible(find.text('Simulador'));
    await tester.pump();
    await tester.tap(find.text('Simulador'));
    await settle(tester);
    expect(find.textContaining('Cuota'), findsWidgets);
    expect(find.textContaining('E.A.'), findsWidgets);
    await tester.enterText(find.byType(TextField).at(3), '5.000.000');
    await settle(tester);
    expect(find.textContaining('Ahorras'), findsOneWidget);
  });

  test('redirección', () {
    expect(resolveRedirect(onboarded: null, location: Routes.home), Routes.splash);
    expect(resolveRedirect(onboarded: false, location: Routes.home), Routes.onboarding);
    expect(resolveRedirect(onboarded: true, location: Routes.onboarding), Routes.home);
    expect(resolveRedirect(onboarded: true, location: Routes.accounts), isNull);
  });

  test('saludo según la hora', () {
    expect(HomeScreen.greetingFor(DateTime(2026, 1, 1, 8)), 'Buenos días');
    expect(HomeScreen.greetingFor(DateTime(2026, 1, 1, 15)), 'Buenas tardes');
    expect(HomeScreen.greetingFor(DateTime(2026, 1, 1, 21)), 'Buenas noches');
  });
}
