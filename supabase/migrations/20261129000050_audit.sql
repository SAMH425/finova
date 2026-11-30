-- FINOVA · Migración 0000 · Auditoría
-- Se crea primero: las funciones de las demás migraciones escriben aquí.
-- Sin FK hacia espacios/usuarios: el registro debe sobrevivir a eliminaciones.

create table public.audit_logs (
  id          bigint generated always as identity primary key,
  actor_id    uuid,
  space_id    uuid,
  action      text not null check (char_length(action) <= 80),
  entity      text not null,
  entity_id   uuid,
  metadata    jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now()
);
create index idx_audit_actor on public.audit_logs(actor_id, created_at desc);

alter table public.audit_logs enable row level security;

-- Cada usuario puede leer solo sus propios eventos. Nadie escribe directamente (solo funciones SECURITY DEFINER).
create policy audit_select_own on public.audit_logs for select to authenticated
  using (actor_id = auth.uid());
