import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'app/finova_app.dart';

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

  runApp(const ProviderScope(child: FinovaApp()));
}

void _reportError(Object error, StackTrace? stack) {
  // Punto único para un servicio de reportes de errores cuando se configure (no se simula).
  if (kDebugMode) debugPrint('FINOVA error: $error\n$stack');
}
