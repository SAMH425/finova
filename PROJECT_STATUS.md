# PROJECT_STATUS — FINOVA

Actualizado: 2026-11-29 · Versión 0.1.0

## Terminado y verificado
- **Fase 0**: documentación completa en `/docs`.
- **BD**: 3 migraciones + RLS. `supabase/tests/run_local.sh` → 44/44 OK en Postgres 16.
- **App**: `flutter analyze` sin problemas · `flutter test` 41/41 · `flutter build web --release` compila.
- Auth (registro, login, recuperación, cierre con confirmación), perfil, ajustes de tema, navegación de 5 destinos, design system.

## Incompleto
- **No conectado a Supabase real**: falta proyecto del usuario. La app muestra "Configuración incompleta" sin credenciales (no simula nada).
- Builds Android/iOS no verificados aquí (sin Android SDK / Xcode en el entorno). Solo web compilada.
- Sesión usa el almacenamiento por defecto de `supabase_flutter`; falta `flutter_secure_storage`.
- Pestañas Movimientos, Cuentas, Pareja y Análisis muestran "Módulo en desarrollo" (honesto, sin datos falsos).

## Pendiente
Ver `docs/DEVELOPMENT_ROADMAP.md` (Fases 1.1 a 9).

## Errores conocidos
- Ninguno abierto.

## Decisiones técnicas
- Todo dato financiero pertenece a un `financial_space`; privacidad = membresía.
- Saldos derivados de movimientos (vista), no editables.
- FK compuestas `(id, space_id)` impiden mezclar recursos de espacios distintos.
- Códigos de error propios `FN0xx` (no `P000x`).
- Flutter 3.50: Material vía `package:material_ui` (el import antiguo está deprecado).
- Sin `freezed` todavía: modelos pequeños escritos a mano.

## Próxima tarea
1. Crear proyecto Supabase → `supabase link` → `supabase db push` → llenar `app/env/dev.json` → probar con dos cuentas reales.
2. Fase 1.1: almacenamiento seguro de sesión, onboarding, CI.
