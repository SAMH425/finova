# PROJECT_STATUS — FINOVA

Actualizado: 2026-11-30 · Versión 0.2.0

## Decisión vigente: local primero
Todo se guarda en el celular (SQLite con Drift). No hay servidor, cuenta ni contraseña. Se entrega como APK.
La pareja entre dos celulares y la IA necesitan servidor: llegan en una fase de sincronización posterior.
El diseño de Supabase (`supabase/`, 44 pruebas de privacidad) se conserva como base de esa fase.

## Terminado y verificado
- Configuración inicial (nombre, moneda, zona horaria), sin registro.
- Cuentas: crear, editar, archivar; efectivo, banco, ahorros, billetera, inversión y **tarjetas de crédito** (cupo, deuda, cupo disponible, días de corte y pago).
- Movimientos: registro rápido desde cualquier pestaña (+), gasto / ingreso / transferencia, editar, duplicar, eliminar con confirmación y deshacer, búsqueda y filtros, agrupados por día.
- Inicio: patrimonio neto, dinero disponible (sin cupo de tarjetas), ingresos y gastos del mes, top de categorías, últimos movimientos.
- Ajustes: nombre, tema claro/oscuro/sistema, borrar todos los datos.
- Reglas iguales a las del diseño SQL: transferencias no cuentan como ingreso/gasto, moneda de la cuenta, categoría compatible, transferencias entre monedas exigen importe de destino.
- Versión para PC (Windows) con barra lateral y contenido centrado en pantallas anchas.
- Pruebas: 39/39 (`flutter test`), `flutter analyze` limpio. CI en GitHub Actions publica APK y ZIP de Windows en la release `latest`.

## Incompleto
- Conversión de monedas: cuentas en otra moneda se muestran pero no suman al patrimonio (se avisa en pantalla).
- Etiquetas, adjuntos, categorías personalizadas en la UI (la lógica de categorías ya existe), importación CSV.
- Bloqueo de la app con PIN/huella.
- Copia de seguridad: si se desinstala la app se pierden los datos (pendiente exportar/importar).
- Celular y PC no comparten datos entre sí (cada uno tiene su propia base); llega con la sincronización.
- Pestañas Pareja y Análisis: "Módulo en desarrollo".

## Errores conocidos
- Ninguno abierto.

## Decisiones técnicas
- Dinero como entero en centavos en SQLite; `Decimal` en Dart; nunca `double`.
- Saldos derivados de movimientos, no editables. Borrado lógico (se puede deshacer).
- `FinanceRepository` es un contrato: la sincronización futura lo implementará sin tocar pantallas.
- Sin permiso de Internet en Android: los datos no pueden salir del celular.
- Material vía `package:material_ui` (Flutter 3.50).

## Próxima tarea
Lote 3: copia de seguridad (exportar/importar archivo), bloqueo con PIN/huella, categorías personalizadas y etiquetas en la UI, presupuestos mensuales con alertas 50/75/90/100 %.
