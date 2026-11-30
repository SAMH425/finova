# FINOVA — Seguridad y diseño de permisos

## 1. Principios

1. **La base de datos es la barrera**, no el frontend. Toda tabla expuesta tiene RLS; probado con dos usuarios reales (`supabase/tests/10_rls_two_users.sql`).
2. **Mínimo privilegio**: altas de espacios y membresías solo por RPC `SECURITY DEFINER` con `search_path` fijo.
3. **Secretos solo en el backend.** La app solo lleva la *publishable key*; `AppConfig` rechaza claves `sb_secret_` / `service_role`.
4. **No se almacenan credenciales bancarias** ni de terceros. Conexión bancaria futura solo vía proveedor autorizado con consentimiento.

## 2. Matriz de permisos

| Recurso | Dueño (espacio personal) | Pareja (mismo espacio compartido) | Otros |
|---|---|---|---|
| Perfil (nombre, avatar) | leer/editar | leer | — |
| Ajustes | leer/editar | — | — |
| Espacio personal y todo su contenido | total | **nada** | — |
| Espacio compartido: ver | miembro | miembro | — |
| Espacio compartido: crear movimiento/cuenta | si `can_write_transactions` | si `can_write_transactions` | — |
| Editar movimiento compartido | solo su autor | solo su autor | — |
| Permisos de escritura de un miembro | owner | — | — |
| `share_summary`, `share_income_for_splits` | cada uno los suyos | cada uno los suyos | — |
| Resumen consolidado (Fase 3) | — | agregados, solo si el dueño activó `share_summary` | — |
| Invitaciones | creador ve/revoca | acepta con código vía RPC | — |
| Adjuntos (Storage) | miembros del espacio de la ruta | idem | — |
| Auditoría | sus propios eventos | — | — |
| IA (Fase 6) | datos propios según `user_ai_permissions` | agregados autorizados | — |

## 3. Invitaciones

- Código de 8 caracteres de un alfabeto sin ambiguos (32⁸ ≈ 1,1·10¹²), generado con `gen_random_bytes`.
- Solo se guarda `sha256(código)`. El código en claro se devuelve una única vez.
- Caducidad 7 días; crear una nueva revoca la anterior; un uso.
- Edge Function con *rate limit* para `accept_invitation` en Fase 3 (por usuario e IP).

## 4. Sesiones

- `supabase_flutter` con flujo **PKCE**; tokens en almacenamiento seguro de la plataforma (Keychain / EncryptedSharedPreferences vía `flutter_secure_storage` como `LocalStorage` personalizado — **pendiente Fase 1.1**, hoy usa el almacenamiento por defecto del SDK).
- Restauración de sesión al abrir; si falla, se trata como sesión cerrada.
- Recuperación de contraseña por enlace `finova://auth-callback`; mismo mensaje exista o no la cuenta.
- Gestión de sesiones activas y cierre global: Fase 9 (Auth Admin vía Edge Function).

## 5. Pendientes de configuración en Supabase (panel)

- Política de contraseñas ≥ 10 caracteres con letras y números (coincide con `AuthValidators`).
- Confirmación de correo activada.
- URL de redirección permitida: `finova://auth-callback`.
- CAPTCHA (hCaptcha/Turnstile) en registro antes del lanzamiento.
- Backups PITR (plan Pro) y exportación/eliminación de datos (Edge Function, Fase 9).

## 6. Riesgos y controles

| Riesgo | Control |
|---|---|
| Función `SECURITY DEFINER` explotable | `search_path` fijo, `revoke` a `anon`/`public`, validación de `auth.uid()` |
| Movimiento en espacio ajeno | FK compuesta cuenta↔espacio + `can_write_in_space` |
| Cambiar autor de un movimiento | Trigger bloquea cambio de `owner_id` |
| Auto-escalar permisos | Trigger `guard_permission_update` |
| Fuga por vistas | Vistas con `security_invoker = true` |
| Fuga por IA | La IA consulta con el JWT del usuario; nunca con service role |
