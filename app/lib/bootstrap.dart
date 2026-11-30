import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/finova_app.dart';
import 'core/config/app_config.dart';
import 'core/supabase/supabase_providers.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    _reportError(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    _reportError(error, stack);
    return true;
  };

  Intl.defaultLocale = 'es_CO';
  await initializeDateFormatting('es_CO');

  final config = AppConfig.fromEnvironment();
  if (!config.isValid) {
    runApp(ConfigMissingApp(problems: config.problems));
    return;
  }

  // supabase_flutter guarda la sesión en almacenamiento local y la refresca automáticamente.
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
  );

  runApp(ProviderScope(
    overrides: [appConfigProvider.overrideWithValue(config)],
    child: const FinovaApp(),
  ));
}

void _reportError(Object error, StackTrace? stack) {
  // Punto único para conectar Crashlytics/Sentry cuando existan credenciales (no se simula).
  if (kDebugMode) debugPrint('FINOVA error: $error\n$stack');
}
