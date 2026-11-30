import 'package:finova/app/finova_app.dart';
import 'package:finova/core/config/app_config.dart';
import 'package:finova/core/error/failure.dart';
import 'package:finova/core/supabase/supabase_providers.dart';
import 'package:finova/features/auth/domain/auth_repository.dart';
import 'package:finova/features/auth/presentation/auth_providers.dart';
import 'package:finova/features/profile/domain/profile.dart';
import 'package:finova/features/profile/presentation/profile_providers.dart';
import 'package:finova/features/shell/presentation/section_screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

const _config = AppConfig(
  supabaseUrl: 'https://test.supabase.co',
  supabasePublishableKey: 'sb_publishable_test',
  demoMode: false,
  authRedirectUrl: 'finova://auth-callback',
);

Future<(FakeAuthRepository, FakeProfileRepository)> pumpApp(WidgetTester tester, {AuthUser? user}) async {
  final auth = FakeAuthRepository(initialUser: user);
  final profiles = FakeProfileRepository();
  addTearDown(auth.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      appConfigProvider.overrideWithValue(_config),
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(profiles),
    ],
    child: const FinovaApp(),
  ));
  await tester.pumpAndSettle();
  return (auth, profiles);
}

void main() {
  setUpAll(() => initializeDateFormatting('es_CO'));

  testWidgets('sin sesión muestra inicio de sesión y valida campos', (tester) async {
    final (auth, _) = await pumpApp(tester);
    expect(find.text('Bienvenido'), findsOneWidget);

    await tester.tap(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe tu correo'), findsOneWidget);
    expect(find.text('Escribe tu contraseña'), findsOneWidget);
    expect(auth.calls, isEmpty, reason: 'no se llama al backend con datos inválidos');
  });

  testWidgets('credenciales incorrectas muestran el error y no entran', (tester) async {
    final (auth, _) = await pumpApp(tester);
    auth.nextFailure = const InvalidCredentialsFailure();
    await tester.enterText(find.byKey(const Key('signIn.email')), 'a@test.finova');
    await tester.enterText(find.byKey(const Key('signIn.password')), 'mala');
    await tester.tap(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    expect(find.text('Bienvenido'), findsOneWidget);
  });

  testWidgets('inicio de sesión correcto lleva al Inicio con 5 destinos', (tester) async {
    final (auth, _) = await pumpApp(tester);
    await tester.enterText(find.byKey(const Key('signIn.email')), 'a@test.finova');
    await tester.enterText(find.byKey(const Key('signIn.password')), 'segura12345');
    await tester.tap(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();

    expect(auth.calls, ['signIn:a@test.finova']);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.textContaining('Ana'), findsOneWidget);
  });

  testWidgets('sesión restaurada entra directo y cerrar sesión pide confirmación', (tester) async {
    final (auth, _) = await pumpApp(tester, user: FakeAuthRepository.userA);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión').first);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('signOut.confirm')));
    await tester.pumpAndSettle();

    expect(auth.calls, contains('signOut'));
    expect(find.text('Bienvenido'), findsOneWidget);
  });

  testWidgets('cambiar tema persiste y revierte si el servidor falla', (tester) async {
    final (_, profiles) = await pumpApp(tester, user: FakeAuthRepository.userA);
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(profiles.settings.theme, ThemePreference.dark);
    expect(Theme.of(tester.element(find.text('Ajustes').first)).brightness, Brightness.dark);

    profiles.failThemeUpdate = const NetworkFailure();
    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();
    expect(profiles.settings.theme, ThemePreference.dark);
    expect(find.text(const NetworkFailure().message), findsOneWidget);
  });

  testWidgets('enlace de recuperación fuerza nueva contraseña', (tester) async {
    final (auth, _) = await pumpApp(tester, user: FakeAuthRepository.userA);
    auth.emit(const AuthSnapshot(user: FakeAuthRepository.userA, passwordRecovery: true));
    await tester.pumpAndSettle();
    expect(find.text('Nueva contraseña'), findsWidgets);
  });

  test('saludo según la hora', () {
    expect(HomeScreen.greetingFor(DateTime(2026, 1, 1, 8)), 'Buenos días');
    expect(HomeScreen.greetingFor(DateTime(2026, 1, 1, 15)), 'Buenas tardes');
    expect(HomeScreen.greetingFor(DateTime(2026, 1, 1, 21)), 'Buenas noches');
  });
}
