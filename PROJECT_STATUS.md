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
- Pruebas: 61 (`flutter test`), `flutter analyze` limpio.

## Incompleto
- iPhone: IPA sin firmar (AltStore/Sideloadly, se renueva cada 7 días con Apple ID gratis); no se actualiza solo (Apple no lo permite fuera de la App Store).
- Conversión de monedas, adjuntos, importación CSV.
- Notificaciones del sistema para presupuestos y recordatorios (Fase 4).
- Celular y PC no se sincronizan solos (usar exportar/restaurar).

## Errores conocidos
- Ninguno abierto.

## Decisiones técnicas
- Dinero en centavos (entero) en SQLite; `Decimal` en Dart.
- Firma Android estable con clave guardada en el secreto `FINOVA_KEYSTORE_BASE64` (nunca en el repo). Sin el secreto, la CI no publica.
- Versión 0.3.N, N = número de ejecución de CI; la app compara N con la última release.
- Permiso de Internet en Android solo para actualizaciones (api.github.com / github.com).

## Próxima tarea
Fase 4: recordatorios y calendario con notificaciones (pagos de tarjeta, servicios, suscripciones) y alertas de presupuesto como notificación.
