import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Se sobrescribe en `bootstrap.dart` con la configuración real.
final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

/// Cliente de Supabase. Solo existe si la configuración es válida y `Supabase.initialize` terminó.
/// Las pruebas sobrescriben los repositorios, nunca este provider.
final supabaseClientProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);
