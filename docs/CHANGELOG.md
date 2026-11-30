# Changelog

## [0.1.0] — 2026-11-29 — Fase 0 + fundación Fase 1

### Añadido
- Documentación de producto, arquitectura, BD, seguridad, design system, contratos, roadmap y pruebas.
- Migraciones: auditoría, identidad (perfiles, ajustes, espacios, miembros, permisos, invitaciones con RPC) y núcleo financiero (cuentas, categorías del sistema, movimientos, etiquetas, adjuntos, vista de saldos, buckets de Storage).
- RLS en todas las tablas + 43 verificaciones SQL con tres usuarios.
- App Flutter 3.50 (iOS, Android, Web): design system con temas claro/oscuro, GoRouter con 5 pestañas y redirección por sesión, Riverpod, Supabase (PKCE), registro, inicio de sesión, recuperación de contraseña, perfil, ajustes (tema persistido), manejo centralizado de errores, `Money` con `Decimal`.
- Deep link `finova://` en Android e iOS.
- 41 pruebas Dart.
