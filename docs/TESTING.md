# FINOVA — Estrategia de pruebas

## Cómo ejecutar

```bash
# Base de datos (Postgres local temporal + stub de Supabase + todas las migraciones)
supabase/tests/run_local.sh

# App
cd app && flutter analyze && flutter test
```

## Cobertura actual (0.2.0, local)

### Dart — 38 pruebas
- `test/data/local_finance_repository_test.dart` (12, SQLite real en memoria): categorías del sistema, saldos con ingreso/gasto/transferencia/tarjeta, resumen del mes (transferencias excluidas, cupo no disponible, límites de mes), reembolsos, validaciones, transferencias entre monedas, borrado y restauración, edición, búsqueda con comodines escapados, reglas de cuentas y archivado, categorías sin duplicados, configuración inicial y borrado total.
- `test/app_flow_test.dart` (7): configuración inicial, crear cuenta + registrar gasto actualiza saldo y panel, importe vacío, registro sin cuentas, borrar datos con confirmación, redirección, saludo.
- `test/core/money_test.dart` (19).

## Cobertura del diseño de sincronización (referencia)

### SQL — `supabase/tests/10_rls_two_users.sql` (44 verificaciones, usuarios A, B, C y anónimo)
- Alta: perfil, ajustes y espacio personal automáticos.
- Privacidad: B no ve espacios, cuentas, movimientos, saldos, perfil ni ajustes de A (antes y después de vincularse).
- Escritura: B no escribe en el espacio de A, no se auto-agrega, no crea espacios, su UPDATE no afecta filas ajenas.
- Invitaciones: hash, no auto-aceptación, código inválido, aceptación, un solo uso, tercero bloqueado.
- Permisos: miembro no cambia permisos de escritura ni los de su pareja; sí su `share_summary`.
- Espacio compartido: ambos ven, solo el autor edita; cuenta personal no usable en movimiento compartido.
- Saldos: ingresos, gastos, transferencia entre cuentas, tarjeta con cupo disponible; **transferencias no cuentan como ingreso ni gasto**.
- Validaciones: moneda ≠ cuenta, importe negativo, categoría incompatible, transferencia a sí misma.
- Salida del espacio y auditoría.

### Dart — 41 pruebas
- `Money`: formato es-CO, redondeo, signos, parseo ambiguo rechazado, aritmética exacta.
- `AppConfig`: credenciales faltantes, HTTPS, rechazo de claves secretas.
- `mapToFailure`: auth, RLS, códigos FN, errores desconocidos no ocultos.
- Validadores y `resolveRedirect` (splash, público/privado, recuperación).
- Widgets: validación del login sin llamar al backend, error de credenciales, login → Inicio con 5 destinos, sesión restaurada, cerrar sesión con confirmación, tema optimista con reversión, recuperación de contraseña.

## Pendiente por fase (spec §23)

| # | Verificación | Fase |
|---|---|---|
| 4 | División de gastos (5 métodos, redondeo) | 3 |
| 7 | Amortización (francés/alemán, abonos, E.A.) contra tablas de referencia | 5 |
| 8 | Presupuestos y umbrales | 5 |
| 9–10 | Repetición de recordatorios, notificaciones duplicadas | 4 |
| 11 | Conversión de monedas | 8 |
| 12 | Restauración de sesión en dispositivo real | 1.1 |
| 13–14 | Offline y sincronización entre dispositivos | 2 |
| — | Integración contra Supabase real con dos usuarios de prueba | 1.1 (requiere proyecto) |
