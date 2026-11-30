# FINOVA — Contratos de API

La app usa PostgREST (tablas con RLS) y RPC. Todas las llamadas llevan el JWT del usuario.

## 1. RPC implementadas

### `create_invitation(p_space_name text = 'Pareja')`
Devuelve `{invitation_id, space_id, code, expires_at}`. Crea el espacio compartido si no existe y revoca invitaciones pendientes previas. `code` solo se entrega aquí.
Errores: `28000` no autenticado · `FN001` espacio de pareja ya completo.

### `accept_invitation(p_code text) → uuid (space_id)`
Normaliza mayúsculas/espacios.
Errores: `FN002` inválida/usada · `FN003` caducada · `FN004` propia · `FN005` ya miembro · `FN006` ya tiene pareja.

### `leave_space(p_space uuid)`
Errores: `FN007` no es compartido · `42501` no es miembro. Si el espacio queda vacío se elimina.

## 2. Códigos de error

| Código | Significado | `Failure` en Dart |
|---|---|---|
| `42501` | Permiso denegado / RLS | `ForbiddenFailure` |
| `23514`, `23503` | Validación (CHECK / FK) | `ValidationFailure` |
| `23505` | Duplicado | `ConflictFailure` |
| `28000`, `PGRST301` | Sin sesión | `UnauthorizedFailure` |
| `PGRST116` | No encontrado (`.single()`) | `NotFoundFailure` |
| `FN0xx` | Regla de negocio FINOVA (mensaje en español) | `ValidationFailure` |

> No usar `P0001`–`P0004` para errores propios: `P0004` es `assert_failure` y no lo captura `WHEN OTHERS`.

## 3. Lectura de tablas (Fase 1)

| Recurso | Consulta |
|---|---|
| Perfil | `profiles?id=eq.{uid}&select=id,display_name,avatar_path` |
| Ajustes | `user_settings?user_id=eq.{uid}` · `PATCH theme` |
| Espacios | `financial_spaces?select=*,space_members(user_id,role)` |
| Saldos | `account_balances?space_id=eq.{id}` |

Importes: PostgREST serializa `NUMERIC` como número JSON; la app los convierte con `Money.fromDb(value.toString())` y los envía como **string** (`Money.toDb()`) para no perder precisión.

## 4. Deep links

| URL | Destino |
|---|---|
| `finova://auth-callback` | Confirmación de correo / recuperación de contraseña (PKCE) |
| `finova://invite/{code}` | Aceptar invitación (Fase 3) |
| `finova://home`, `finova://accounts`, … | Widgets nativos (Fase 7) |

## 5. Edge Functions previstas

| Función | Fase | Contrato |
|---|---|---|
| `ai-chat` | 6 | `POST {conversation_id?, message}` → `{reply, tool_calls[], sources[]}` |
| `receipt-ocr` | 6 | `POST {attachment_id}` → `{merchant?, date?, total?, tax?, items[], confidence}` |
| `export-report` | 8 | `POST {space_id, from, to, format: pdf|csv|xlsx}` → URL firmada (15 min) |
| `send-push` | 4 | interna (cron) |
| `account-export` / `account-delete` | 9 | datos personales |
