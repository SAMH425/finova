# Changelog

## [0.3.x] — 2026-11-30 — Fases 6 (local), 7 y 8

### Añadido
- Inversiones y patrimonio neto completo (activos − pasivos), con valores reales vs estimados.
- Reportes por periodo y exportación PDF, Excel y CSV.
- Escáner de facturas con OCR en el dispositivo y revisión obligatoria.
- Importación de extractos CSV sin duplicados.
- Widget de Android.
- Base de datos v4.

## [0.3.x] — 2026-11-30 — Fases 4 y 5 + Análisis

### Añadido
- Calendario, recordatorios con repetición y notificaciones locales sin duplicados.
- Deudas con tasa E.A./N.M.V., sistemas francés y alemán, abonos extraordinarios y simulador comparativo.
- Metas de ahorro con proyección; suscripciones con total mensual.
- Pestaña Análisis con gráficos (fl_chart).
- Alertas de presupuesto como notificación del sistema.
- Base de datos v3 (recordatorios, deudas, metas, registro de notificaciones) con migración verificada.

## [0.3.x] — 2026-11-30 — Actualizaciones automáticas, presupuestos, copias y bloqueo

### Añadido
- Actualizaciones dentro de la app (Android y Windows) desde GitHub Releases.
- Presupuestos mensuales (general o por categoría) con alertas 50/75/90/100 %.
- Categorías propias y etiquetas.
- Copia de seguridad: exportar y restaurar.
- Bloqueo con PIN y huella/rostro.
- Versión para iPhone (IPA sin firmar).
- Migración de base de datos v2 con prueba oficial de Drift.

### Cambiado
- Repositorio público (solo código; los datos siguen en el dispositivo).
- Android pide Internet únicamente para buscar actualizaciones.
- Firma Android estable (requisito para instalar actualizaciones encima).

## [0.2.0] — 2026-11-30 — Local primero + núcleo financiero

### Cambiado
- La app ya no necesita servidor: base de datos SQLite local (Drift), sin registro ni contraseña.
- Se quitó el permiso de Internet en Android.

### Añadido
- Configuración inicial (nombre, moneda, zona horaria).
- Cuentas y tarjetas de crédito (cupo, deuda, cupo disponible, corte, pago), archivado.
- Movimientos: registro rápido global, gasto/ingreso/transferencia, edición, duplicado, borrado con deshacer, búsqueda y filtros.
- Inicio con patrimonio neto, dinero disponible, ingresos/gastos del mes y top de categorías.
- Borrar todos los datos.
- CI en GitHub Actions: analyze, pruebas, pruebas SQL y APK descargable.
- 38 pruebas Dart (repositorio contra SQLite real y flujos completos de UI).

### Quitado
- Pantallas de registro, inicio de sesión y recuperación de contraseña (volverán con la sincronización).

## [0.1.0] — 2026-11-29 — Fase 0 + fundación Fase 1

### Añadido
- Documentación de producto, arquitectura, BD, seguridad, design system, contratos, roadmap y pruebas.
- Migraciones: auditoría, identidad (perfiles, ajustes, espacios, miembros, permisos, invitaciones con RPC) y núcleo financiero (cuentas, categorías del sistema, movimientos, etiquetas, adjuntos, vista de saldos, buckets de Storage).
- RLS en todas las tablas + 44 verificaciones SQL con tres usuarios.
- App Flutter 3.50 (iOS, Android, Web): design system con temas claro/oscuro, GoRouter con 5 pestañas y redirección por sesión, Riverpod, Supabase (PKCE), registro, inicio de sesión, recuperación de contraseña, perfil, ajustes (tema persistido), manejo centralizado de errores, `Money` con `Decimal`.
- Deep link `finova://` en Android e iOS.
- 41 pruebas Dart.
