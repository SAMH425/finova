# FINOVA — Análisis del producto (Fase 0)

> Especificación completa original: `PRODUCT_SPEC_ORIGINAL.txt`. Este documento es el análisis técnico-funcional derivado.

## 1. Qué es FINOVA

Centro de control financiero personal y de pareja. Tres contextos que nunca se mezclan:

| Contexto | Qué contiene | Quién lo ve |
|---|---|---|
| **Personal** | Cuentas, movimientos, deudas, metas, presupuestos privados | Solo el propietario |
| **Pareja (espacio compartido)** | Gastos compartidos, presupuestos conjuntos, metas comunes, saldos entre ambos | Miembros del espacio según permisos |
| **Consolidado autorizado** | Agregados (totales, no filas) de lo personal que cada usuario decide exponer | El otro miembro, solo si el dueño lo autoriza |

Principio: **complejidad interna, experiencia simple**.

## 2. Decisiones de producto clave

1. **Todo dato financiero pertenece a un `financial_space`.** Cada usuario recibe al registrarse un espacio `personal` del que es el único miembro posible. La pareja crea un espacio `shared`. Esto unifica permisos: "¿puedo ver esta fila?" = "¿soy miembro de su espacio y tengo el permiso?".
2. **Propietario + contexto en cada movimiento** (`owner_id`, `space_id`), como exige la spec.
3. **Lo personal nunca entra al espacio compartido por filas.** El consolidado se sirve por una función que devuelve sumas, y solo si el dueño activó `share_summary` en `permissions`.
4. **Saldos derivados, no editados a mano.** Saldo de cuenta = saldo inicial + movimientos confirmados. Correcciones mediante movimientos tipo `adjustment`. Evita descuadres y deja auditoría.
5. **Transferencias**: una sola fila con cuenta origen y destino. Nunca suman a ingresos ni gastos.
6. **Tarjeta de crédito = pasivo.** El saldo usado es deuda; el cupo disponible es `credit_limit − usado`. El cupo **nunca** suma a "dinero disponible".
7. **Compensaciones de pareja (`settlements`) no son gastos.** Saldan deuda interna; así el gasto no se cuenta dos veces.
8. **La IA no calcula.** Llama a funciones deterministas (SQL/Edge Functions) y solo redacta. Nunca ejecuta operaciones.
9. **Dinero con `NUMERIC(19,4)` en BD y `Decimal` en Dart.** Nunca `double`.

## 3. Alcance por fase (resumen)

Ver `DEVELOPMENT_ROADMAP.md`. Fase 0 = este análisis. Fase 1 = fundación (Flutter, design system, navegación, Supabase, auth, perfil, esquema base con RLS).

## 4. Ambigüedades detectadas y decisión tomada

| Tema | Decisión |
|---|---|
| ¿Un usuario puede tener varias parejas/espacios? | El modelo soporta N espacios compartidos; la UI v1 limita a **uno** activo de tipo pareja. |
| "División proporcional a ingresos" | Usa ingresos del mes anterior registrados por cada uno, solo si ambos autorizan exponer ese agregado; si no, el método no se ofrece. |
| Monedas | COP por defecto; cada cuenta tiene su moneda. Consolidados convierten con tabla de tasas registradas (`exchange_rates`, Fase 8) y marcan el valor como estimado. |
| Modo sin conexión | Fase 2+: cola local de escrituras con id UUID generado en cliente (idempotente). Fase 1 solo lectura en caché. |
| Datos demo | Solo en `--dart-define=FINOVA_DEMO=true`, nunca en la BD de producción. |
| Tasas E.A. | Siempre se almacena la tasa como E.A. + modalidad declarada; conversiones documentadas en `ARCHITECTURE.md §7`. |

## 5. Flujos principales

### 5.1 Registro
1. Email + contraseña (o magic link) en Supabase Auth.
2. Trigger `handle_new_user` crea `profiles`, `user_settings`, espacio `personal` y membresía `owner`, y categorías por defecto.
3. Onboarding corto: nombre, moneda (COP), zona horaria (America/Bogota por defecto).

### 5.2 Vinculación de pareja
1. A llama `create_invitation()` → se crea espacio `shared` (si no existe) y una invitación con código de 8 caracteres (se guarda solo su hash SHA-256), caducidad 7 días.
2. A comparte código o enlace `finova://invite/<code>`.
3. B abre el enlace autenticado y llama `accept_invitation(code)`.
4. La función valida hash, caducidad, estado y que B no sea ya miembro; inserta `space_members` con rol `member` y permisos por defecto; marca la invitación `accepted`. Todo en una transacción.
5. Ambos ven el espacio compartido. Ningún dato personal se mueve.

### 5.3 Gasto compartido (Fase 3)
A paga $300.000 de alimentación desde su cuenta personal, marcado "compartido":
- Se crea el movimiento en el espacio **personal** de A (sale dinero de su cuenta).
- Se crea `shared_expenses` en el espacio **compartido** con `total = 300.000`, `paid_by = A`, y `transaction_splits` A: 180.000, B: 120.000.
- Saldo entre ambos: B debe 120.000 a A. Si B paga con una `settlement`, el saldo va a 0 y ningún gasto adicional se registra.

### 5.4 Registro rápido
FAB global → hoja inferior: importe (teclado numérico), tipo, cuenta (última usada), categoría (sugerida). 3 toques en el caso común.

## 6. Criterio de "terminado"

Un módulo está terminado solo con: UI funcional, lógica, BD, validaciones, RLS, estados de carga/error, pruebas y documentación (spec §24).
