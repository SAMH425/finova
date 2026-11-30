# FINOVA — Esquema de base de datos

Postgres (Supabase). Migraciones en `supabase/migrations/`. Reglas: UUID, `timestamptz`, dinero `NUMERIC(19,4)`, FKs y CHECKs, RLS en todas las tablas expuestas.

Estado: ✅ implementado y probado · 🟡 diseñado (fase indicada)

## 1. Modelo entidad-relación (núcleo)

```mermaid
erDiagram
  auth_users ||--|| profiles : tiene
  auth_users ||--|| user_settings : tiene
  auth_users ||--o{ space_members : pertenece
  financial_spaces ||--o{ space_members : agrupa
  space_members ||--o| permissions : define
  financial_spaces ||--o{ invitations : emite
  financial_spaces ||--o{ accounts : contiene
  financial_spaces ||--o{ transactions : contiene
  financial_spaces ||--o{ categories : personaliza
  financial_spaces ||--o{ tags : contiene
  accounts ||--o{ transactions : "origen"
  accounts ||--o{ transactions : "destino (transfer)"
  categories ||--o{ transactions : clasifica
  transactions ||--o{ transaction_tags : etiqueta
  tags ||--o{ transaction_tags : usa
  transactions ||--o{ attachments : adjunta
  financial_spaces ||--o{ shared_expenses : "Fase 3"
  shared_expenses ||--o{ transaction_splits : divide
  financial_spaces ||--o{ settlements : "Fase 3"
  settlements ||--o{ settlement_items : salda
```

## 2. Identidad ✅ (`20261129000100_identity.sql`)

| Tabla | Claves / reglas |
|---|---|
| `profiles` | PK = `auth.users.id`. Nombre ≤ 80. |
| `user_settings` | moneda ISO-4217 (COP), locale, zona horaria, tema, layout dashboard (jsonb). |
| `financial_spaces` | `kind` personal/shared. Índice único: **un solo espacio personal por usuario**. |
| `space_members` | PK (space, user), rol owner/member. Sin INSERT/DELETE por API: solo RPC. |
| `permissions` | Por miembro de espacio compartido: `can_write_transactions`, `can_manage_budgets`, `can_manage_goals`, `share_summary`, `share_income_for_splits`. |
| `invitations` | Solo `code_hash` (SHA-256), estado, caducidad 7 días, aceptante. |
| `audit_logs` ✅ | Eventos sensibles; sin FK para sobrevivir borrados; lectura solo propia. |

Funciones: `handle_new_user` (trigger), `create_invitation`, `accept_invitation`, `leave_space`, helpers `is_space_member`, `is_space_owner`, `can_write_in_space`, `shares_space_with`.

## 3. Núcleo financiero ✅ (`20261129000200_finance_core.sql`)

| Tabla | Claves / reglas |
|---|---|
| `accounts` | Tipo (cash, bank, savings, checking, credit_card, digital_wallet, investment, other), moneda, saldo inicial, color, estado. Campos de tarjeta (cupo, día de corte, día de pago) solo permitidos si `type = credit_card`. `UNIQUE(id, space_id)`. |
| `categories` | `space_id NULL` = categoría del sistema (16 iniciales de la spec). Personalizadas por espacio. Nombre único por espacio y tipo. |
| `transactions` | Tipos: income, expense, transfer, refund, adjustment, debt_payment. FK compuesta `(account_id, space_id)` → la cuenta **debe** ser del mismo espacio. Transferencia ⇔ cuenta destino. `destination_amount` solo entre monedas distintas. Importe > 0 (ajuste ≠ 0). Moneda = moneda de la cuenta (trigger). Categoría compatible con el tipo (trigger). Propietario inmutable. Soft delete (`deleted_at`). `recurrence_rule` RRULE. |
| `tags`, `transaction_tags` | FK compuestas garantizan que etiqueta y movimiento estén en el mismo espacio. |
| `attachments` | Ruta `<space_id>/<uuid>` en bucket privado; MIME y tamaño (≤ 10 MB) validados. |
| `account_balances` (vista) | `security_invoker`: aplica RLS del usuario. Saldo = inicial + Σ efectos de movimientos `cleared` no borrados. `available_credit` para tarjetas. |

Efecto de cada tipo sobre el saldo de la cuenta origen: income/refund/adjustment `+importe`; expense/debt_payment/transfer `−importe`. Cuenta destino de transfer: `+destination_amount ?? importe`.

**Dinero disponible** (dashboard, Fase 2) = Σ saldos positivos de cuentas cash/bank/savings/checking/digital_wallet. Excluye cupo de tarjetas e inversiones.
**Patrimonio neto** = Σ activos − Σ pasivos (tarjetas con saldo negativo, deudas de Fase 5, inversiones a valor registrado de Fase 8).

## 4. Fases siguientes 🟡

| Fase | Tablas | Notas de diseño |
|---|---|---|
| 3 | `shared_expenses`, `transaction_splits`, `settlements`, `settlement_items` | Gasto compartido referencia opcional al movimiento personal del pagador (sin exponerlo). Splits: método (equal, percent, amount, income_ratio), Σ partes = total (CHECK diferido en RPC). `settlements` no son gastos. Saldo entre miembros = vista. |
| 3 | `budgets`, `budget_categories` (compartidos) | Período (week, month, year, custom), límite NUMERIC, umbrales 50/75/90/100. |
| 4 | `reminders`, `reminder_recurrences`, `notification_preferences`, `notification_logs`, `tasks`, `events` | `notification_logs UNIQUE(reminder_id, occurrence_at, channel)` evita duplicados. |
| 5 | `debts`, `debt_payments`, `amortization_schedules`, `savings_goals`, `goal_contributions` | Tasa almacenada como E.A. + modalidad original. |
| 6 | `ai_conversations`, `ai_messages`, `ai_insights`, `user_ai_permissions`, `receipts`, `imported_transactions` | `imported_transactions` en estado *pendiente de revisión* hasta confirmación. |
| 8 | `investment_accounts`, `investment_assets`, `investment_transactions`, `asset_valuations`, `exchange_rates` | Valoración con `source` (manual/estimada). |

## 5. Índices

Por espacio + fecha descendente en movimientos (lista principal), por cuenta (saldos), por categoría (analítica), por usuario en membresías (helpers de RLS).
