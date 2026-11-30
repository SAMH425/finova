# FINOVA — Arquitectura técnica

> **Decisión 2026-11-30 — local primero.** La app guarda todo en SQLite (Drift) en el celular y no usa servidor.
> Las pantallas dependen de contratos (`FinanceRepository`, `ProfileRepository`); hoy los implementa
> `data/local/`. La fase de sincronización (pareja, varios dispositivos, IA) añadirá una implementación
> remota basada en el diseño Supabase de `supabase/` sin cambiar la UI. Las secciones de backend de
> este documento describen ese destino.

## 1. Vista general

```
┌────────────────────────── Flutter app (iOS / Android / Web-ready) ─────────────────────────┐
│ presentation (widgets, Riverpod controllers)                                               │
│      │                                                                                      │
│ domain (entidades puras, casos de uso, contratos de repositorio)  ← sin Flutter ni Supabase │
│      │                                                                                      │
│ data (repositorios, DTOs, fuentes remota Supabase / local caché)                           │
└──────┬───────────────────────────────────────────────────────────────────────────────────────┘
       │ HTTPS (JWT de Supabase Auth)
┌──────▼───────────────────────── Supabase ───────────────────────────────────────────────────┐
│ PostgREST + RLS  │  RPC SQL (lógica atómica)  │  Edge Functions (IA, OCR, push, exportes)   │
│ PostgreSQL       │  Storage (recibos, avatar) │  Auth                                       │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
       │
  Widgets nativos (WidgetKit / App Widgets) leen un snapshot JSON escrito por la app
  en App Group (iOS) / SharedPreferences del widget (Android). Nunca consultan la BD directamente.
```

## 2. Stack

| Capa | Elección | Motivo |
|---|---|---|
| UI | Flutter 3.x, Material 3 con tema propio | Una base para iOS/Android/Web |
| Estado | Riverpod 2 (`flutter_riverpod`) | Testable, sin contexto, override en pruebas |
| Navegación | GoRouter + `StatefulShellRoute` | 5 pestañas con pila propia, deep links, redirección por auth |
| Dinero | `decimal` | Sin errores de coma flotante |
| Formato | `intl` (es_CO) | COP sin decimales visibles por defecto |
| Gráficos | `fl_chart` (desde Fase 2) | Pedido por la spec |
| Modelos | Clases inmutables a mano; `freezed` cuando un modelo tenga >6 campos o uniones | Evitar codegen prematuro |
| Backend | Supabase (Postgres 15+, Auth, Storage, Edge Functions en Deno) | Pedido por la spec |
| Notificaciones | `flutter_local_notifications` + FCM (Fase 4) | |

## 3. Estructura de carpetas

```
finova/
├── app/                         # Proyecto Flutter
│   ├── lib/
│   │   ├── main.dart
│   │   ├── bootstrap.dart       # init Supabase, errores globales, ProviderScope
│   │   ├── app/
│   │   │   ├── finova_app.dart
│   │   │   └── router/          # rutas, shell, redirecciones
│   │   ├── core/
│   │   │   ├── config/          # AppConfig desde --dart-define
│   │   │   ├── error/           # Failure, Result, mapeo de excepciones
│   │   │   ├── money/           # Money, parseo y formato COP
│   │   │   └── supabase/        # providers del cliente
│   │   ├── design_system/
│   │   │   ├── tokens/          # colores, espaciado, radios, tipografía, duraciones
│   │   │   ├── theme/           # ThemeData claro/oscuro + ThemeExtension
│   │   │   └── components/      # botones, campos, tarjetas, estados vacíos, importes
│   │   └── features/
│   │       ├── auth/{data,domain,presentation}
│   │       ├── profile/{data,domain,presentation}
│   │       ├── settings/presentation
│   │       ├── home/ transactions/ accounts/ couple/ analytics/   # Fase 2+
│   │       └── shell/           # barra de navegación principal
│   ├── test/                    # espejo de lib/
│   └── android/ ios/ web/
├── supabase/
│   ├── migrations/              # SQL versionado (timestamp_nombre.sql)
│   ├── functions/               # Edge Functions (Fase 3+)
│   ├── tests/                   # pruebas SQL de RLS (dos usuarios)
│   └── seed.sql                 # solo desarrollo local; sin datos financieros falsos
├── native/                      # WidgetKit y App Widgets (Fase 7)
└── docs/
```

## 4. Reglas entre capas

- `domain` no importa `flutter`, `supabase_flutter` ni `data`.
- `presentation` solo habla con casos de uso / repositorios a través de providers.
- Un *feature* no importa internals de otro; se comunican por contratos en `domain` (p. ej. `AccountsReader`) expuestos como providers.
- Toda llamada remota devuelve `Result<T>` (`Ok` / `Err(Failure)`); los widgets nunca ven excepciones crudas.

## 5. Manejo de errores

`Failure` sellada: `network`, `unauthorized`, `forbidden`, `validation(field, message)`, `notFound`, `conflict`, `unexpected`. Mapeo único en `core/error/failure_mapper.dart` desde `AuthException`, `PostgrestException`, `SocketException`. Errores no capturados → `FlutterError.onError` + `PlatformDispatcher.onError` → log (y Crashlytics/Sentry cuando el usuario provea credenciales). Nunca se ocultan con valores por defecto falsos.

## 6. Lógica que vive en la base de datos (RPC)

Operaciones que tocan varias filas y deben ser atómicas se implementan como funciones SQL llamadas por RPC:

| Función | Fase |
|---|---|
| `handle_new_user()` (trigger) | 1 |
| `create_invitation()`, `accept_invitation(code)`, `leave_space(space)` | 1 (BD) / 3 (UI) |
| `account_balances` (vista) | 1 |
| `create_shared_expense(...)`, `create_settlement(...)` | 3 |
| `budget_progress(space, period)` | 5 |
| `generate_amortization(debt)` | 5 |
| `consolidated_summary(space, from, to)` | 3 |

## 7. Fórmulas financieras (Colombia)

Implementadas en Dart puro (`domain`) y espejadas en SQL donde haga falta, con pruebas cruzadas.

- **E.A. → tasa periódica** con *n* periodos al año: `i_p = (1 + EA)^(1/n) − 1`. Mensual: `n = 12`.
- **Nominal anual capitalizable n veces (N.A.) → E.A.**: `EA = (1 + NA/n)^n − 1`. Nunca tratar NA como EA.
- **Nominal mes vencido (N.M.V.)**: `i_m = NMV / 12`.
- **Cuota fija (sistema francés)**: `C = P · i / (1 − (1 + i)^(−N))`; si `i = 0`, `C = P / N`.
- **Abono a capital constante (alemán)**: `A = P/N`; cuota_k = `A + saldo_k · i`.
- **Abono extraordinario**: recalcula con nuevo saldo; modo *reducir plazo* (mantiene C, despeja N = `−ln(1 − S·i/C)/ln(1+i)`, redondeo hacia arriba) o *reducir cuota* (mantiene N restante).
- Redondeo: cálculos en `Decimal` con 10 decimales; presentación a 0 decimales en COP; última cuota absorbe la diferencia de redondeo.

## 8. Widgets nativos (Fase 7)

App escribe `widget_snapshot.json` (patrimonio, disponible, próximos pagos, metas — ya agregados, sin datos de la pareja salvo autorización) en App Group `group.com.finova.app` / `SharedPreferences` nombrado. Swift (WidgetKit) y Kotlin (Glance o RemoteViews) solo leen y renderizan. Actualización: tras cada cambio relevante + `TimelineReloadPolicy` / `updatePeriodMillis` mínimo del SO. Toque → deep link `finova://<seccion>`.

## 9. IA (Fase 6)

Edge Function `ai-chat`: recibe la pregunta, aplica `user_ai_permissions`, el modelo elige *herramientas* deterministas (`sum_expenses`, `category_breakdown`, `net_worth_series`, `simulate_loan`, `goal_eta`) que ejecutan SQL con el JWT del usuario (RLS aplicada). La clave del proveedor de IA vive solo en secretos de Supabase. Respuestas citan las cifras devueltas por las herramientas; si no hay datos, lo dice.

## 10. Riesgos técnicos

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Fuga de datos entre parejas por RLS mal escrita | Crítico | RLS en todas las tablas + pruebas SQL con dos usuarios en CI; funciones `SECURITY DEFINER` con `search_path` fijo |
| Doble conteo (transferencias, compensaciones) | Alto | Tipos de movimiento separados; vistas de reporte excluyen `transfer` y `settlement`; pruebas |
| Coma flotante en dinero | Alto | `NUMERIC` + `Decimal`; lint que prohíbe `double` en `money/` |
| Offline + sincronización entre dispositivos | Alto | UUID en cliente, `updated_at` + versión, cola idempotente; diseño en Fase 2 |
| Límites de actualización de widgets | Medio | Snapshot precalculado; no prometer tiempo real |
| Notificaciones duplicadas | Medio | `notification_logs` con clave única (reminder, fecha_ocurrencia, canal) |
| OCR impreciso | Medio | Siempre pantalla de revisión; campos con confianza baja vacíos |
| Alucinación de la IA | Alto | Cálculo solo vía herramientas; respuesta incluye fuente |
| Credenciales externas faltantes | Medio | App detecta config ausente y lo muestra; nada se simula |

## 11. Dependencias externas que requieren al usuario

- Proyecto Supabase (URL + anon key; service role solo en servidor).
- Cuenta Apple Developer (App Groups, push, WidgetKit) y Google Play / Firebase (FCM).
- Proveedor de IA (clave en secretos de Supabase).
- Proveedor OCR (o Google ML Kit en dispositivo, sin credenciales).
