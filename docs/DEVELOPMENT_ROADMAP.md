# FINOVA — Plan de implementación

Cada fase cierra solo con: UI funcional, lógica, BD + RLS, validaciones, estados de carga/error, pruebas y documentación.

| Fase | Entregables | Depende de | Estado |
|---|---|---|---|
| 0 | Análisis, arquitectura, ER, permisos, flujos, riesgos | — | ✅ |
| 1 | Flutter, design system, navegación, Supabase, auth, perfil, ajustes, esquema identidad + núcleo con RLS | 0 | ✅ código · ⏳ conexión real a Supabase |
| 1.1 | Almacenamiento seguro de sesión, onboarding (moneda/zona), CI (analyze, test, pruebas SQL) | 1 | Siguiente |
| 2 | Cuentas (CRUD, tarjetas), movimientos (registro rápido, edición, duplicar, soft delete, búsqueda, filtros), categorías personalizadas, transferencias, dashboard v1, historial, caché offline de lectura | 1.1 | |
| 3 | UI de invitaciones + deep link, espacio compartido, gastos compartidos (5 métodos), saldos, compensaciones, presupuestos conjuntos, consolidado autorizado | 2 | |
| 4 | Calendario, recordatorios, tareas, eventos, RRULE, notificaciones locales + FCM sin duplicados | 2 | |
| 5 | Presupuestos con alertas, deudas, amortización (francés/alemán, E.A.), metas y aportes, suscripciones | 2, 4 | |
| 6 | FINOVA Intelligence (herramientas deterministas), anomalías, escáner + OCR con revisión, importación CSV | 2, 5 | |
| 7 | WidgetKit + App Widgets, snapshot compartido, deep links | 2, 5 | |
| 8 | Inversiones, patrimonio, simuladores, reportes, exportes PDF/CSV/Excel | 2, 5 | |
| 9 | Pruebas E2E, rendimiento, auditoría de seguridad, accesibilidad, publicación | todo | |

## Orden dentro de cada módulo
1. Dependencias → 2. Modelo de datos + migración + pruebas SQL → 3. Dominio (Dart puro) + pruebas → 4. Repositorio → 5. UI + estados → 6. Pruebas de widgets → 7. Documentación + PROJECT_STATUS.
