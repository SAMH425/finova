# PROJECT_STATUS — FINOVA

Actualizado: 2026-11-30 · Versión 0.3.x (el último número = compilación de CI)

## Decisión vigente: local primero
Todo se guarda en el dispositivo (SQLite con Drift). Sin servidor, cuenta ni contraseña.
La pareja entre dos dispositivos y la IA necesitan servidor: llegan en la fase de sincronización.
El repositorio es público para que la app pueda descargar sus actualizaciones; los datos financieros nunca salen del dispositivo.

## Terminado y verificado
- Configuración inicial, cuentas y tarjetas, movimientos (registro rápido, transferencias, edición, duplicado, borrado con deshacer, búsqueda, filtros).
- Inicio: patrimonio, disponible, ingresos/gastos del mes, top de categorías, presupuestos y alertas.
- **Presupuestos mensuales** general o por categoría; alertas al 50/75/90/100 % (en Inicio).
- **Categorías propias** (crear, eliminar las propias; las del sistema se protegen) y **etiquetas** (con sugerencias y búsqueda).
- **Copia de seguridad**: exportar/restaurar JSON (compartir en celular, guardar en PC); restauración atómica; el PIN nunca se exporta.
- **Bloqueo con PIN** (PBKDF2 + sal, pausa creciente tras fallos) y **huella/rostro**; se vuelve a bloquear tras 1 min en segundo plano.
- **Actualizaciones dentro de la app**: busca al abrir (configurable) y desde Ajustes; Android abre el instalador; Windows descarga, se cierra, reemplaza archivos y se reabre.
- Migración de base de datos v1 → v2 verificada con el verificador oficial de Drift (los datos de la 0.2 se conservan).
- Android, Windows y iPhone (IPA sin firmar) compilados por CI y publicados en Releases.
- **Fase 4**: calendario mensual, recordatorios (pagos, cuotas, tarjetas, suscripciones, cobros, eventos, tareas) con repetición diaria/semanal/mensual/anual (el día 31 se ajusta sin derivar), avisos el mismo día / 1 / 3 / 7 días antes, notificaciones locales que funcionan con la app cerrada y sin duplicados; al completar un pago se puede registrar el gasto.
- **Fase 5**: deudas y créditos (debo / me deben) con tasa E.A. o N.M.V., sistema francés o alemán, plan de pagos, pagos que separan interés y capital, abonos extraordinarios; **simulador** con comparación (reducir plazo o cuota); **metas de ahorro** con aportes, retiros, ritmo y ahorro mensual necesario; **suscripciones** con total mensual y anual; alertas de presupuesto como notificación.
- **Análisis**: ingresos vs gastos (6 meses), evolución del patrimonio (12 meses), gastos por categoría, tasa de ahorro y variación mensual.
- **Fase 8**: inversiones (acciones, ETF, fondos, cripto, CDT) con capital invertido, valoraciones reales o estimadas, rentabilidad y ganancia; **patrimonio neto completo** = cuentas + inversiones + lo que te deben − créditos (las tarjetas no se cuentan dos veces); **reportes** de hoy, semana, mes, mes anterior, año o rango, exportables a **PDF, Excel (.xlsx) y CSV**.
- **Fase 6 sin servidor**: **escáner de facturas** con OCR en el dispositivo (Android/iPhone) que sugiere comercio, fecha, total, IVA y categoría y siempre abre la revisión antes de guardar; **importación de extractos CSV** (separador, encabezados, débito/crédito, formatos es-CO e inglés) con revisión y sin duplicados.
- **Fase 7**: widget de Android (disponible, gastos del mes, próximo pago); si hay PIN no muestra importes.
- Migraciones v1/v2/v3 → v4 verificadas.
- Pruebas: 101 (`flutter test`), `flutter analyze` limpio.

## Incompleto
- iPhone: IPA sin firmar (AltStore/Sideloadly, se renueva cada 7 días con Apple ID gratis); no se actualiza solo (Apple no lo permite fuera de la App Store).
- Conversión de monedas y adjuntos de recibos.
- Asistente de IA y pareja entre dos dispositivos: necesitan servidor (fase de sincronización).
- Widgets de iPhone (WidgetKit) y de Windows: requieren Xcode/MSIX; no incluidos.
- Celular y PC no se sincronizan solos (usar exportar/restaurar).

## Errores conocidos
- Ninguno abierto.

## Decisiones técnicas
- Dinero en centavos (entero) en SQLite; `Decimal` en Dart.
- Firma Android estable con clave guardada en el secreto `FINOVA_KEYSTORE_BASE64` (nunca en el repo). Sin el secreto, la CI no publica.
- Versión 0.3.N, N = número de ejecución de CI; la app compara N con la última release.
- Permiso de Internet en Android solo para actualizaciones (api.github.com / github.com).

## Próxima tarea
Fase 9: pruebas en dispositivos reales, rendimiento, accesibilidad y pulido. Después, si se decide: sincronización con servidor (pareja, varios dispositivos, IA).
