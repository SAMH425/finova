-- FINOVA · Migración 0001 · Identidad, espacios financieros, invitaciones, permisos
-- Reglas: UUID, timestamptz, RLS en todas las tablas expuestas, funciones SECURITY DEFINER con search_path fijo.

create extension if not exists pgcrypto;

-- ───────────────────────────── Tipos ─────────────────────────────
create type public.space_kind as enum ('personal', 'shared');
create type public.member_role as enum ('owner', 'member');
create type public.invitation_status as enum ('pending', 'accepted', 'revoked', 'expired');
create type public.theme_mode as enum ('system', 'light', 'dark');

-- ───────────────────── Utilidad: updated_at ──────────────────────
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- ─────────────────────────── profiles ────────────────────────────
create table public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  avatar_path  text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
create trigger trg_profiles_updated before update on public.profiles
  for each row execute function public.set_updated_at();

-- ───────────────────────── user_settings ─────────────────────────
create table public.user_settings (
  user_id           uuid primary key references auth.users(id) on delete cascade,
  default_currency  char(3) not null default 'COP' check (default_currency ~ '^[A-Z]{3}$'),
  locale            text not null default 'es-CO',
  timezone          text not null default 'America/Bogota',
  theme             public.theme_mode not null default 'system',
  dashboard_layout  jsonb not null default '[]'::jsonb,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create trigger trg_user_settings_updated before update on public.user_settings
  for each row execute function public.set_updated_at();

-- ─────────────────────── financial_spaces ────────────────────────
create table public.financial_spaces (
  id          uuid primary key default gen_random_uuid(),
  kind        public.space_kind not null,
  name        text not null check (char_length(name) between 1 and 60),
  created_by  uuid not null references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
-- Un único espacio personal por usuario.
create unique index uq_personal_space_per_user
  on public.financial_spaces(created_by) where kind = 'personal';
create trigger trg_spaces_updated before update on public.financial_spaces
  for each row execute function public.set_updated_at();

-- ───────────────────────── space_members ─────────────────────────
create table public.space_members (
  space_id   uuid not null references public.financial_spaces(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       public.member_role not null default 'member',
  joined_at  timestamptz not null default now(),
  primary key (space_id, user_id)
);
create index idx_space_members_user on public.space_members(user_id);

-- ────────────────────────── permissions ──────────────────────────
-- Permisos por miembro dentro de un espacio compartido.
-- share_summary: el usuario autoriza que el otro miembro vea AGREGADOS de su espacio personal.
create table public.permissions (
  space_id                 uuid not null,
  user_id                  uuid not null,
  can_write_transactions   boolean not null default true,
  can_manage_budgets       boolean not null default true,
  can_manage_goals         boolean not null default true,
  share_summary            boolean not null default false,
  share_income_for_splits  boolean not null default false,
  updated_at               timestamptz not null default now(),
  primary key (space_id, user_id),
  foreign key (space_id, user_id) references public.space_members(space_id, user_id) on delete cascade
);
create trigger trg_permissions_updated before update on public.permissions
  for each row execute function public.set_updated_at();

-- ────────────────────────── invitations ──────────────────────────
create table public.invitations (
  id           uuid primary key default gen_random_uuid(),
  space_id     uuid not null references public.financial_spaces(id) on delete cascade,
  invited_by   uuid not null references auth.users(id) on delete cascade,
  code_hash    text not null unique,           -- sha256 hex del código; el código en claro nunca se guarda
  status       public.invitation_status not null default 'pending',
  expires_at   timestamptz not null default now() + interval '7 days',
  accepted_by  uuid references auth.users(id) on delete set null,
  accepted_at  timestamptz,
  created_at   timestamptz not null default now(),
  check ((status = 'accepted') = (accepted_by is not null))
);
create index idx_invitations_space on public.invitations(space_id);

-- ───────────────────── Funciones de acceso (RLS) ─────────────────
create or replace function public.is_space_member(p_space uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.space_members
    where space_id = p_space and user_id = auth.uid()
  );
$$;

create or replace function public.is_space_owner(p_space uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.space_members
    where space_id = p_space and user_id = auth.uid() and role = 'owner'
  );
$$;

create or replace function public.space_kind_of(p_space uuid)
returns public.space_kind language sql stable security definer set search_path = public as $$
  select kind from public.financial_spaces where id = p_space;
$$;

-- ¿Puede el usuario actual escribir movimientos en el espacio?
-- Espacio personal: solo su creador. Espacio compartido: miembro con permiso.
create or replace function public.can_write_in_space(p_space uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case public.space_kind_of(p_space)
    when 'personal' then exists (
      select 1 from public.financial_spaces where id = p_space and created_by = auth.uid())
    when 'shared' then exists (
      select 1 from public.permissions
      where space_id = p_space and user_id = auth.uid() and can_write_transactions)
    else false
  end;
$$;

-- ¿Comparte el usuario actual algún espacio con p_user?
create or replace function public.shares_space_with(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from public.space_members a
    join public.space_members b on b.space_id = a.space_id
    join public.financial_spaces s on s.id = a.space_id and s.kind = 'shared'
    where a.user_id = auth.uid() and b.user_id = p_user
  );
$$;

-- ─────────────────────────── RLS ─────────────────────────────────
alter table public.profiles          enable row level security;
alter table public.user_settings     enable row level security;
alter table public.financial_spaces  enable row level security;
alter table public.space_members     enable row level security;
alter table public.permissions       enable row level security;
alter table public.invitations       enable row level security;

-- profiles: el propio; y el nombre/avatar de quien comparte espacio conmigo.
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.shares_space_with(id));
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- user_settings: solo el propio.
create policy settings_select on public.user_settings for select to authenticated
  using (user_id = auth.uid());
create policy settings_update on public.user_settings for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- financial_spaces: ver los espacios donde soy miembro. Crear/borrar solo por RPC. Renombrar: owner.
create policy spaces_select on public.financial_spaces for select to authenticated
  using (public.is_space_member(id));
create policy spaces_update on public.financial_spaces for update to authenticated
  using (public.is_space_owner(id)) with check (public.is_space_owner(id));

-- space_members: ver miembros de mis espacios. Altas/bajas solo por RPC.
create policy members_select on public.space_members for select to authenticated
  using (public.is_space_member(space_id));

-- permissions: ver los de mis espacios; cada uno edita solo los suyos (share_*).
create policy permissions_select on public.permissions for select to authenticated
  using (public.is_space_member(space_id));
create policy permissions_update_self on public.permissions for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- invitations: solo el creador las ve/revoca. La aceptación va por RPC.
create policy invitations_select on public.invitations for select to authenticated
  using (invited_by = auth.uid());
create policy invitations_update on public.invitations for update to authenticated
  using (invited_by = auth.uid() and status = 'pending')
  with check (invited_by = auth.uid() and status in ('pending', 'revoked'));

-- Los usuarios no pueden cambiar permisos que no son suyos de escritura (columnas sensibles):
-- un miembro solo puede alterar share_summary / share_income_for_splits.
create or replace function public.guard_permission_update()
returns trigger language plpgsql as $$
begin
  if auth.uid() is not null and not public.is_space_owner(new.space_id) then
    if new.can_write_transactions is distinct from old.can_write_transactions
       or new.can_manage_budgets is distinct from old.can_manage_budgets
       or new.can_manage_goals is distinct from old.can_manage_goals then
      raise exception 'Solo el propietario del espacio puede cambiar permisos de escritura'
        using errcode = '42501';
    end if;
  end if;
  return new;
end $$;
create trigger trg_permissions_guard before update on public.permissions
  for each row execute function public.guard_permission_update();

-- ─────────────────── Alta de usuario (trigger) ───────────────────
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_space uuid;
begin
  insert into public.profiles (id, display_name)
    values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  insert into public.user_settings (user_id) values (new.id);

  insert into public.financial_spaces (kind, name, created_by)
    values ('personal', 'Personal', new.id)
    returning id into v_space;
  insert into public.space_members (space_id, user_id, role) values (v_space, new.id, 'owner');
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ────────────────────── Invitaciones (RPC) ───────────────────────
-- Crea (o reutiliza) el espacio compartido del usuario y devuelve un código en claro UNA sola vez.
create or replace function public.create_invitation(p_space_name text default 'Pareja')
returns table (invitation_id uuid, space_id uuid, code text, expires_at timestamptz)
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_uid   uuid := auth.uid();
  v_space uuid;
  v_code  text;
  v_inv   uuid;
  v_exp   timestamptz;
begin
  if v_uid is null then
    raise exception 'No autenticado' using errcode = '28000';
  end if;

  -- v1: un espacio de pareja por usuario. Reutiliza el que posea si aún no tiene segundo miembro.
  select s.id into v_space
  from public.financial_spaces s
  join public.space_members m on m.space_id = s.id and m.user_id = v_uid
  where s.kind = 'shared'
  limit 1;

  if v_space is not null and (select count(*) from public.space_members where space_members.space_id = v_space) >= 2 then
    raise exception 'Ya tienes un espacio de pareja completo' using errcode = 'FN001';
  end if;

  if v_space is null then
    insert into public.financial_spaces (kind, name, created_by)
      values ('shared', coalesce(nullif(trim(p_space_name), ''), 'Pareja'), v_uid)
      returning id into v_space;
    insert into public.space_members (space_id, user_id, role) values (v_space, v_uid, 'owner');
    insert into public.permissions (space_id, user_id) values (v_space, v_uid);
  end if;

  -- Revoca invitaciones pendientes previas del mismo espacio.
  update public.invitations set status = 'revoked'
    where invitations.space_id = v_space and status = 'pending';

  -- Código legible: 8 caracteres sin ambiguos (sin 0/O/1/I).
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (get_byte(b, i) % 32) + 1, 1), '')
    into v_code
    from (select gen_random_bytes(8) as b) r, generate_series(0, 7) as i;

  insert into public.invitations (space_id, invited_by, code_hash)
    values (v_space, v_uid, encode(digest(v_code, 'sha256'), 'hex'))
    returning id, invitations.expires_at into v_inv, v_exp;

  insert into public.audit_logs (actor_id, space_id, action, entity, entity_id)
    values (v_uid, v_space, 'invitation.created', 'invitations', v_inv);

  return query select v_inv, v_space, v_code, v_exp;
end $$;

create or replace function public.accept_invitation(p_code text)
returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invitations%rowtype;
begin
  if v_uid is null then
    raise exception 'No autenticado' using errcode = '28000';
  end if;

  select * into v_inv from public.invitations
    where code_hash = encode(digest(upper(trim(p_code)), 'sha256'), 'hex')
    for update;

  if not found or v_inv.status <> 'pending' then
    raise exception 'Invitación no válida' using errcode = 'FN002';
  end if;
  if v_inv.expires_at < now() then
    update public.invitations set status = 'expired' where id = v_inv.id;
    raise exception 'Invitación caducada' using errcode = 'FN003';
  end if;
  if v_inv.invited_by = v_uid then
    raise exception 'No puedes aceptar tu propia invitación' using errcode = 'FN004';
  end if;
  if exists (select 1 from public.space_members where space_id = v_inv.space_id and user_id = v_uid) then
    raise exception 'Ya eres miembro de este espacio' using errcode = 'FN005';
  end if;
  if exists (
    select 1 from public.space_members m join public.financial_spaces s on s.id = m.space_id
    where m.user_id = v_uid and s.kind = 'shared') then
    raise exception 'Ya perteneces a un espacio de pareja' using errcode = 'FN006';
  end if;

  insert into public.space_members (space_id, user_id, role) values (v_inv.space_id, v_uid, 'member');
  insert into public.permissions (space_id, user_id) values (v_inv.space_id, v_uid);
  update public.invitations
    set status = 'accepted', accepted_by = v_uid, accepted_at = now()
    where id = v_inv.id;

  insert into public.audit_logs (actor_id, space_id, action, entity, entity_id)
    values (v_uid, v_inv.space_id, 'invitation.accepted', 'invitations', v_inv.id);

  return v_inv.space_id;
end $$;

-- Salir de un espacio compartido. Si queda vacío, se elimina (cascada).
create or replace function public.leave_space(p_space uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if public.space_kind_of(p_space) is distinct from 'shared' then
    raise exception 'Solo se puede salir de espacios compartidos' using errcode = 'FN007';
  end if;
  delete from public.space_members where space_id = p_space and user_id = v_uid;
  if not found then
    raise exception 'No eres miembro de este espacio' using errcode = '42501';
  end if;
  insert into public.audit_logs (actor_id, space_id, action, entity, entity_id)
    values (v_uid, p_space, 'space.left', 'financial_spaces', p_space);
  if not exists (select 1 from public.space_members where space_id = p_space) then
    delete from public.financial_spaces where id = p_space;
  else
    -- El que queda pasa a owner.
    update public.space_members set role = 'owner' where space_id = p_space;
  end if;
end $$;

revoke all on function public.create_invitation(text) from public, anon;
revoke all on function public.accept_invitation(text) from public, anon;
revoke all on function public.leave_space(uuid) from public, anon;
grant execute on function public.create_invitation(text) to authenticated;
grant execute on function public.accept_invitation(text) to authenticated;
grant execute on function public.leave_space(uuid) to authenticated;
