# FINOVA — Plan de implementación

Cada fase cierra solo con: UI funcional, lógica, BD + RLS, validaciones, estados de carga/error, pruebas y documentación.

| Fase | Entregables | Depende de | Estado |
|---|---|---|---|
| 0 | Análisis, arquitectura, ER, permisos, flujos, riesgos | — | ✅ |
| 1 | Flutter, design system, navegación, perfil, ajustes, esquema SQL de referencia con RLS | 0 | ✅ |
| 1.1 | **Cambio a local primero** (SQLite/Drift), configuración inicial sin cuenta, CI con APK | 1 | ✅ |
| 2 | Cuentas (CRUD, tarjetas), movimientos (registro rápido, edición, duplicar, borrado reversible, búsqueda, filtros), transferencias, dashboard v1, historial | 1.1 | ✅ (faltan etiquetas, adjuntos, CSV, categorías propias en UI) |
| 2.1 | Copia de seguridad (exportar/importar), bloqueo PIN/huella, categorías y etiquetas en UI | 2 | Siguiente |
| 3 | **Sincronización** (requiere servidor): cuentas en la nube, UI de invitaciones + deep link, espacio compartido, gastos compartidos (5 métodos), saldos, compensaciones, presupuestos conjuntos, consolidado autorizado | 2 | |
| 4 | Calendario, recordatorios, tareas, eventos, RRULE, notificaciones locales + FCM sin duplicados | 2 | |
| 5 | Presupuestos con alertas, deudas, amortización (francés/alemán, E.A.), metas y aportes, suscripciones | 2, 4 | |
| 6 | FINOVA Intelligence (herramientas deterministas), anomalías, escáner + OCR con revisión, importación CSV | 2, 5 | |
| 7 | WidgetKit + App Widgets, snapshot compartido, deep links | 2, 5 | |
| 8 | Inversiones, patrimonio, simuladores, reportes, exportes PDF/CSV/Excel | 2, 5 | |
| 9 | Pruebas E2E, rendimiento, auditoría de seguridad, accesibilidad, publicación | todo | |

## Orden dentro de cada módulo
1. Dependencias → 2. Modelo de datos + migración + pruebas SQL → 3. Dominio (Dart puro) + pruebas → 4. Repositorio → 5. UI + estados → 6. Pruebas de widgets → 7. Documentación + PROJECT_STATUS.
