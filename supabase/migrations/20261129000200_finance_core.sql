-- FINOVA · Migración 0002 · Núcleo financiero: cuentas, categorías, movimientos, etiquetas, adjuntos
-- Convención de signo: el saldo de una cuenta es activo (+) o pasivo (−).
-- Una tarjeta de crédito con deuda tiene saldo negativo; cupo disponible = credit_limit + saldo.

create type public.account_type as enum
  ('cash', 'bank', 'savings', 'checking', 'credit_card', 'digital_wallet', 'investment', 'other');
create type public.account_status as enum ('active', 'archived');
create type public.category_kind as enum ('income', 'expense');
create type public.transaction_type as enum
  ('income', 'expense', 'transfer', 'refund', 'adjustment', 'debt_payment');
create type public.transaction_status as enum ('pending', 'cleared', 'void');

-- ─────────────────────────── accounts ────────────────────────────
create table public.accounts (
  id                uuid primary key default gen_random_uuid(),
  space_id          uuid not null references public.financial_spaces(id) on delete cascade,
  owner_id          uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name              text not null check (char_length(name) between 1 and 60),
  institution       text check (char_length(institution) <= 80),
  type              public.account_type not null,
  currency          char(3) not null default 'COP' check (currency ~ '^[A-Z]{3}$'),
  opening_balance   numeric(19,4) not null default 0,
  opened_on         date,
  color             text check (color ~ '^#[0-9A-Fa-f]{6}$'),
  status            public.account_status not null default 'active',
  -- Tarjeta de crédito
  credit_limit      numeric(19,4) check (credit_limit is null or credit_limit >= 0),
  statement_day     smallint check (statement_day between 1 and 31),
  payment_due_day   smallint check (payment_due_day between 1 and 31),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (id, space_id),
  check (type = 'credit_card' or (credit_limit is null and statement_day is null and payment_due_day is null))
);
create index idx_accounts_space on public.accounts(space_id) where status = 'active';
create trigger trg_accounts_updated before update on public.accounts
  for each row execute function public.set_updated_at();

-- ────────────────────────── categories ───────────────────────────
-- space_id NULL = categoría del sistema (solo lectura para todos).
create table public.categories (
  id          uuid primary key default gen_random_uuid(),
  space_id    uuid references public.financial_spaces(id) on delete cascade,
  kind        public.category_kind not null,
  name        text not null check (char_length(name) between 1 and 40),
  icon        text not null default 'circle',
  color       text check (color ~ '^#[0-9A-Fa-f]{6}$'),
  parent_id   uuid references public.categories(id) on delete set null,
  system_key  text unique,                 -- identificador estable para las del sistema
  archived    boolean not null default false,
  created_at  timestamptz not null default now(),
  check ((space_id is null) = (system_key is not null))
);
create unique index uq_category_name_per_space
  on public.categories(coalesce(space_id, '00000000-0000-0000-0000-000000000000'::uuid), kind, lower(name));

insert into public.categories (kind, name, icon, system_key) values
  ('income',  'Salario',         'briefcase',   'income.salary'),
  ('income',  'Negocios',        'store',       'income.business'),
  ('income',  'Inversiones',     'trending_up', 'income.investments'),
  ('income',  'Regalos',         'gift',        'income.gifts'),
  ('income',  'Otros',           'more',        'income.other'),
  ('expense', 'Alimentación',    'restaurant',  'expense.food'),
  ('expense', 'Vivienda',        'home',        'expense.housing'),
  ('expense', 'Transporte',      'car',         'expense.transport'),
  ('expense', 'Salud',           'heart',       'expense.health'),
  ('expense', 'Educación',       'school',      'expense.education'),
  ('expense', 'Entretenimiento', 'movie',       'expense.entertainment'),
  ('expense', 'Compras',         'shopping',    'expense.shopping'),
  ('expense', 'Servicios',       'bolt',        'expense.utilities'),
  ('expense', 'Suscripciones',   'repeat',      'expense.subscriptions'),
  ('expense', 'Deudas',          'credit',      'expense.debts'),
  ('expense', 'Otros',           'more',        'expense.other');

-- ───────────────────────── transactions ──────────────────────────
create table public.transactions (
  id                      uuid primary key default gen_random_uuid(),  -- el cliente puede generarlo (idempotencia offline)
  space_id                uuid not null references public.financial_spaces(id) on delete cascade,
  owner_id                uuid not null default auth.uid() references auth.users(id) on delete cascade,
  type                    public.transaction_type not null,
  account_id              uuid not null,
  destination_account_id  uuid,
  amount                  numeric(19,4) not null,
  destination_amount      numeric(19,4),        -- solo transferencias entre monedas distintas
  currency                char(3) not null check (currency ~ '^[A-Z]{3}$'),
  category_id             uuid references public.categories(id) on delete restrict,
  description             text not null default '' check (char_length(description) <= 200),
  occurred_at             timestamptz not null default now(),   -- fecha del movimiento
  created_at              timestamptz not null default now(),   -- fecha de registro
  updated_at              timestamptz not null default now(),
  status                  public.transaction_status not null default 'cleared',
  recurrence_rule         text check (char_length(recurrence_rule) <= 200),  -- RRULE RFC 5545
  recurrence_parent_id    uuid references public.transactions(id) on delete set null,
  deleted_at              timestamptz,
  unique (id, space_id),
  -- La cuenta debe pertenecer al MISMO espacio que el movimiento (FK compuesta).
  foreign key (account_id, space_id) references public.accounts(id, space_id) on delete restrict,
  foreign key (destination_account_id, space_id) references public.accounts(id, space_id) on delete restrict,
  -- Reglas por tipo
  check (case
           when type = 'adjustment' then amount <> 0
           else amount > 0
         end),
  check ((type = 'transfer') = (destination_account_id is not null)),
  check (destination_account_id is null or destination_account_id <> account_id),
  check (destination_amount is null or (type = 'transfer' and destination_amount > 0)),
  check (type not in ('transfer', 'adjustment') or category_id is null)
);
create index idx_tx_space_date on public.transactions(space_id, occurred_at desc) where deleted_at is null;
create index idx_tx_account on public.transactions(account_id) where deleted_at is null;
create index idx_tx_dest_account on public.transactions(destination_account_id) where destination_account_id is not null;
create index idx_tx_category on public.transactions(category_id);
create trigger trg_tx_updated before update on public.transactions
  for each row execute function public.set_updated_at();

-- Validaciones que requieren leer otras filas.
create or replace function public.validate_transaction()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_src_currency char(3);
  v_dst_currency char(3);
  v_cat_kind     public.category_kind;
  v_cat_space    uuid;
begin
  select currency into v_src_currency from public.accounts where id = new.account_id;
  if new.currency <> v_src_currency then
    raise exception 'La moneda del movimiento (%) no coincide con la de la cuenta (%)', new.currency, v_src_currency
      using errcode = '23514';
  end if;

  if new.type = 'transfer' then
    select currency into v_dst_currency from public.accounts where id = new.destination_account_id;
    if v_dst_currency <> v_src_currency and new.destination_amount is null then
      raise exception 'Transferencia entre monedas distintas requiere destination_amount' using errcode = '23514';
    end if;
    if v_dst_currency = v_src_currency and new.destination_amount is not null then
      raise exception 'destination_amount solo aplica a monedas distintas' using errcode = '23514';
    end if;
  end if;

  if new.category_id is not null then
    select kind, space_id into v_cat_kind, v_cat_space from public.categories where id = new.category_id;
    if v_cat_space is not null and v_cat_space <> new.space_id then
      raise exception 'La categoría pertenece a otro espacio' using errcode = '23514';
    end if;
    -- income → categoría de ingreso; expense, debt_payment y refund (devolución de un gasto) → de gasto.
    if (new.type = 'income' and v_cat_kind <> 'income')
       or (new.type in ('expense', 'debt_payment', 'refund') and v_cat_kind <> 'expense') then
      raise exception 'Tipo de categoría incompatible con el movimiento' using errcode = '23514';
    end if;
  end if;

  -- El propietario no se puede cambiar.
  if tg_op = 'UPDATE' and new.owner_id <> old.owner_id then
    raise exception 'No se puede cambiar el propietario de un movimiento' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger trg_tx_validate before insert or update on public.transactions
  for each row execute function public.validate_transaction();

-- ───────────────────────────── tags ──────────────────────────────
create table public.tags (
  id          uuid primary key default gen_random_uuid(),
  space_id    uuid not null references public.financial_spaces(id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 30),
  created_at  timestamptz not null default now(),
  unique (id, space_id)
);
create unique index uq_tag_name on public.tags(space_id, lower(name));

create table public.transaction_tags (
  transaction_id uuid not null,
  tag_id         uuid not null,
  space_id       uuid not null,
  primary key (transaction_id, tag_id),
  foreign key (transaction_id, space_id) references public.transactions(id, space_id) on delete cascade,
  foreign key (tag_id, space_id) references public.tags(id, space_id) on delete cascade
);

-- ────────────────────────── attachments ──────────────────────────
create table public.attachments (
  id              uuid primary key default gen_random_uuid(),
  space_id        uuid not null references public.financial_spaces(id) on delete cascade,
  owner_id        uuid not null default auth.uid() references auth.users(id) on delete cascade,
  transaction_id  uuid not null,
  storage_path    text not null unique,   -- <space_id>/<uuid>.<ext> en el bucket privado "attachments"
  mime_type       text not null check (mime_type in ('image/jpeg', 'image/png', 'image/heic', 'application/pdf')),
  size_bytes      integer not null check (size_bytes between 1 and 10485760),
  created_at      timestamptz not null default now(),
  foreign key (transaction_id, space_id) references public.transactions(id, space_id) on delete cascade,
  check (storage_path like space_id::text || '/%')
);

-- ─────────────────────── Vista de saldos ─────────────────────────
-- security_invoker: aplica la RLS del usuario que consulta.
create or replace view public.account_balances
with (security_invoker = true) as
select
  a.id as account_id,
  a.space_id,
  a.type,
  a.currency,
  a.opening_balance + coalesce(m.delta, 0) as balance,
  case when a.type = 'credit_card'
       then a.credit_limit + a.opening_balance + coalesce(m.delta, 0) end as available_credit
from public.accounts a
left join lateral (
  select sum(e.delta) as delta from (
    select case t.type
             when 'income'       then t.amount
             when 'refund'       then t.amount
             when 'adjustment'   then t.amount
             when 'expense'      then -t.amount
             when 'debt_payment' then -t.amount
             when 'transfer'     then -t.amount
           end as delta
    from public.transactions t
    where t.account_id = a.id and t.deleted_at is null and t.status = 'cleared'
    union all
    select coalesce(t.destination_amount, t.amount)
    from public.transactions t
    where t.destination_account_id = a.id and t.deleted_at is null and t.status = 'cleared'
  ) e
) m on true;

-- ─────────────────────────── RLS ─────────────────────────────────
alter table public.accounts          enable row level security;
alter table public.categories        enable row level security;
alter table public.transactions      enable row level security;
alter table public.tags              enable row level security;
alter table public.transaction_tags  enable row level security;
alter table public.attachments       enable row level security;

-- accounts
create policy accounts_select on public.accounts for select to authenticated
  using (public.is_space_member(space_id));
create policy accounts_insert on public.accounts for insert to authenticated
  with check (owner_id = auth.uid() and public.can_write_in_space(space_id));
create policy accounts_update on public.accounts for update to authenticated
  using (owner_id = auth.uid() and public.can_write_in_space(space_id))
  with check (owner_id = auth.uid() and public.can_write_in_space(space_id));

-- categories: sistema (space_id null) legible por todos; propias del espacio.
create policy categories_select on public.categories for select to authenticated
  using (space_id is null or public.is_space_member(space_id));
create policy categories_insert on public.categories for insert to authenticated
  with check (space_id is not null and public.can_write_in_space(space_id));
create policy categories_update on public.categories for update to authenticated
  using (space_id is not null and public.can_write_in_space(space_id))
  with check (space_id is not null and public.can_write_in_space(space_id));

-- transactions: leer en mis espacios; escribir solo filas propias con permiso. Borrado = soft delete.
create policy tx_select on public.transactions for select to authenticated
  using (public.is_space_member(space_id));
create policy tx_insert on public.transactions for insert to authenticated
  with check (owner_id = auth.uid() and public.can_write_in_space(space_id));
create policy tx_update on public.transactions for update to authenticated
  using (owner_id = auth.uid() and public.can_write_in_space(space_id))
  with check (owner_id = auth.uid() and public.can_write_in_space(space_id));

-- tags
create policy tags_select on public.tags for select to authenticated
  using (public.is_space_member(space_id));
create policy tags_write on public.tags for insert to authenticated
  with check (public.can_write_in_space(space_id));
create policy tags_delete on public.tags for delete to authenticated
  using (public.can_write_in_space(space_id));

create policy tx_tags_select on public.transaction_tags for select to authenticated
  using (public.is_space_member(space_id));
create policy tx_tags_insert on public.transaction_tags for insert to authenticated
  with check (public.can_write_in_space(space_id)
              and exists (select 1 from public.transactions t
                          where t.id = transaction_id and t.owner_id = auth.uid()));
create policy tx_tags_delete on public.transaction_tags for delete to authenticated
  using (exists (select 1 from public.transactions t
                 where t.id = transaction_id and t.owner_id = auth.uid()));

-- attachments
create policy att_select on public.attachments for select to authenticated
  using (public.is_space_member(space_id));
create policy att_insert on public.attachments for insert to authenticated
  with check (owner_id = auth.uid() and public.can_write_in_space(space_id));
create policy att_delete on public.attachments for delete to authenticated
  using (owner_id = auth.uid());

-- ───────────── Storage: bucket privado de adjuntos ───────────────
-- Solo se ejecuta en Supabase (donde existe el esquema storage).
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public) values ('attachments', 'attachments', false)
      on conflict (id) do nothing;
    insert into storage.buckets (id, name, public) values ('avatars', 'avatars', false)
      on conflict (id) do nothing;

    execute $p$
      create policy "attachments read by space members" on storage.objects for select to authenticated
      using (bucket_id = 'attachments' and public.is_space_member(((storage.foldername(name))[1])::uuid))
    $p$;
    execute $p$
      create policy "attachments write by space writers" on storage.objects for insert to authenticated
      with check (bucket_id = 'attachments' and public.can_write_in_space(((storage.foldername(name))[1])::uuid))
    $p$;
    execute $p$
      create policy "attachments delete by owner" on storage.objects for delete to authenticated
      using (bucket_id = 'attachments' and owner = auth.uid())
    $p$;
    execute $p$
      create policy "avatars own folder" on storage.objects for all to authenticated
      using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
      with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
    $p$;
    execute $p$
      create policy "avatars readable by partner" on storage.objects for select to authenticated
      using (bucket_id = 'avatars' and public.shares_space_with(((storage.foldername(name))[1])::uuid))
    $p$;
  end if;
end $$;
