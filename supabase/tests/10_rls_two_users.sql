-- Pruebas de privacidad, permisos y saldos con dos usuarios reales (A y B) y un tercero (C).
-- Ejecutar con: supabase/tests/run_local.sh
\set ON_ERROR_STOP on
\set QUIET on

create or replace function pg_temp.login(p uuid) returns void language plpgsql as $$
begin
  perform set_config('role', 'authenticated', false);
  perform set_config('request.jwt.claim.sub', p::text, false);
end $$;

create or replace function pg_temp.logout() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', '', false);
  reset role;
end $$;

create or replace function pg_temp.expect_error(p_sql text, p_label text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    raise notice 'OK  % (bloqueado: %)', p_label, sqlerrm;
    return;
  end;
  raise exception 'FALLO % — la operación debía fallar y no falló', p_label;
end $$;

create or replace function pg_temp.ok(p_cond boolean, p_label text) returns void language plpgsql as $$
begin
  if p_cond is not true then
    raise exception 'FALLO %', p_label;
  end if;
  raise notice 'OK  %', p_label;
end $$;

-- ── Alta de usuarios (como lo haría Supabase Auth) ──
insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'a@test.finova', '{"display_name":"Ana"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'b@test.finova', '{"display_name":"Beto"}'),
  ('cccccccc-0000-0000-0000-000000000003', 'c@test.finova', '{"display_name":"Caro"}');

select pg_temp.ok((select count(*) = 3 from public.profiles), '1. trigger crea perfiles');
select pg_temp.ok((select count(*) = 3 from public.financial_spaces where kind = 'personal'), '1. trigger crea espacio personal por usuario');

-- ── A: cuentas y movimientos privados ──
select pg_temp.login('aaaaaaaa-0000-0000-0000-000000000001');
create temp table ctx as select
  (select id from public.financial_spaces where kind = 'personal') as a_space;
grant all on ctx to authenticated;

insert into public.accounts (id, space_id, name, type, opening_balance)
  select 'a0000000-0000-0000-0000-0000000000a1', a_space, 'Bancolombia', 'bank', 1000000 from ctx;
insert into public.accounts (id, space_id, name, type, opening_balance)
  select 'a0000000-0000-0000-0000-0000000000a2', a_space, 'Ahorros', 'savings', 0 from ctx;
insert into public.accounts (id, space_id, name, type, opening_balance, credit_limit, statement_day, payment_due_day)
  select 'a0000000-0000-0000-0000-0000000000a3', a_space, 'Visa', 'credit_card', 0, 5000000, 15, 30 from ctx;

insert into public.transactions (space_id, type, account_id, amount, currency, category_id, description)
  select a_space, 'income', 'a0000000-0000-0000-0000-0000000000a1', 4000000, 'COP',
         (select id from public.categories where system_key = 'income.salary'), 'Salario' from ctx;
insert into public.transactions (space_id, type, account_id, amount, currency, category_id, description)
  select a_space, 'expense', 'a0000000-0000-0000-0000-0000000000a1', 300000, 'COP',
         (select id from public.categories where system_key = 'expense.food'), 'Mercado' from ctx;
insert into public.transactions (space_id, type, account_id, destination_account_id, amount, currency, description)
  select a_space, 'transfer', 'a0000000-0000-0000-0000-0000000000a1', 'a0000000-0000-0000-0000-0000000000a2', 500000, 'COP', 'A ahorros' from ctx;
insert into public.transactions (space_id, type, account_id, amount, currency, category_id, description)
  select a_space, 'expense', 'a0000000-0000-0000-0000-0000000000a3', 1200000, 'COP',
         (select id from public.categories where system_key = 'expense.shopping'), 'Compra con tarjeta' from ctx;

select pg_temp.ok((select balance = 4200000 from public.account_balances where account_id = 'a0000000-0000-0000-0000-0000000000a1'),
  '6. saldo banco = 1.000.000 + 4.000.000 − 300.000 − 500.000');
select pg_temp.ok((select balance = 500000 from public.account_balances where account_id = 'a0000000-0000-0000-0000-0000000000a2'),
  '6. saldo ahorros recibe la transferencia');
select pg_temp.ok((select balance = -1200000 and available_credit = 3800000 from public.account_balances where account_id = 'a0000000-0000-0000-0000-0000000000a3'),
  '6. tarjeta: deuda −1.200.000, cupo disponible 3.800.000');
select pg_temp.ok((select coalesce(sum(amount),0) = 4000000 from public.transactions where type = 'income'),
  '5. transferencia no se cuenta como ingreso');
select pg_temp.ok((select coalesce(sum(amount),0) = 1500000 from public.transactions where type = 'expense'),
  '5. transferencia no se cuenta como gasto');

select pg_temp.expect_error($$insert into public.transactions (space_id, type, account_id, amount, currency)
  select a_space, 'income', 'a0000000-0000-0000-0000-0000000000a1', 10, 'USD' from ctx$$, 'moneda distinta a la cuenta');
select pg_temp.expect_error($$insert into public.transactions (space_id, type, account_id, amount, currency)
  select a_space, 'expense', 'a0000000-0000-0000-0000-0000000000a1', -5, 'COP' from ctx$$, 'importe negativo en gasto');
select pg_temp.expect_error($$insert into public.transactions (space_id, type, account_id, amount, currency, category_id)
  select a_space, 'income', 'a0000000-0000-0000-0000-0000000000a1', 5, 'COP',
  (select id from public.categories where system_key = 'expense.food') from ctx$$, 'ingreso con categoría de gasto');
select pg_temp.expect_error($$insert into public.transactions (space_id, type, account_id, destination_account_id, amount, currency)
  select a_space, 'transfer', 'a0000000-0000-0000-0000-0000000000a1', 'a0000000-0000-0000-0000-0000000000a1', 5, 'COP' from ctx$$, 'transferencia a la misma cuenta');
select pg_temp.logout();

-- ── B: no ve nada de A ──
select pg_temp.login('bbbbbbbb-0000-0000-0000-000000000002');
select pg_temp.ok((select count(*) = 1 from public.financial_spaces), '2. B solo ve su espacio personal');
select pg_temp.ok((select count(*) = 0 from public.transactions), '2. B no ve movimientos de A');
select pg_temp.ok((select count(*) = 0 from public.accounts), '2. B no ve cuentas de A');
select pg_temp.ok((select count(*) = 0 from public.account_balances), '2. B no ve saldos de A (vista con security_invoker)');
select pg_temp.ok((select count(*) = 1 from public.profiles), '2. B solo ve su perfil antes de vincularse');
select pg_temp.ok((select count(*) = 0 from public.user_settings where user_id <> auth.uid()), '2. B no ve ajustes ajenos');

select pg_temp.expect_error($$insert into public.transactions (space_id, owner_id, type, account_id, amount, currency)
  values ((select a_space from ctx), 'bbbbbbbb-0000-0000-0000-000000000002', 'expense', 'a0000000-0000-0000-0000-0000000000a1', 1, 'COP')$$,
  '3. B no puede escribir en el espacio personal de A');
select pg_temp.expect_error($$insert into public.space_members (space_id, user_id) values ((select a_space from ctx), auth.uid())$$,
  '3. B no puede auto-agregarse al espacio de A');
select pg_temp.expect_error($$insert into public.financial_spaces (kind, name, created_by) values ('shared', 'X', auth.uid())$$,
  '3. espacios solo se crean por RPC');
update public.transactions set amount = 1 where true;
select pg_temp.logout();
select pg_temp.ok((select count(*) = 0 from public.transactions where amount = 1), '3. UPDATE de B no afecta filas de A');

-- ── Vinculación de pareja ──
select pg_temp.login('aaaaaaaa-0000-0000-0000-000000000001');
create temp table inv as select * from public.create_invitation('Ana & Beto');
grant all on inv to authenticated;
select pg_temp.ok((select code_hash <> (select code from inv) from public.invitations limit 1), 'el código no se guarda en claro');
select pg_temp.expect_error($$select public.accept_invitation((select code from inv))$$, 'A no acepta su propia invitación');
select pg_temp.logout();

select pg_temp.login('bbbbbbbb-0000-0000-0000-000000000002');
select pg_temp.ok((select count(*) = 0 from public.invitations), 'B no lista invitaciones ajenas');
select pg_temp.expect_error($$select public.accept_invitation('ZZZZZZZZ')$$, 'código inválido rechazado');
select public.accept_invitation(lower((select code from inv)));
select pg_temp.ok((select count(*) = 2 from public.financial_spaces), '4. B ve personal + compartido');
select pg_temp.ok((select count(*) = 2 from public.space_members where space_id = (select space_id from inv)), '4. espacio compartido con 2 miembros');
select pg_temp.ok((select count(*) = 2 from public.profiles), '4. B ve el perfil de su pareja');
select pg_temp.ok((select count(*) = 0 from public.transactions), '4. tras vincular, B sigue sin ver movimientos personales de A');
select pg_temp.ok((select count(*) = 0 from public.accounts), '4. tras vincular, B sigue sin ver cuentas personales de A');

-- B crea cuenta conjunta y un gasto en el espacio compartido
insert into public.accounts (id, space_id, name, type)
  values ('b0000000-0000-0000-0000-0000000000b1', (select space_id from inv), 'Cuenta conjunta', 'bank');
insert into public.transactions (id, space_id, type, account_id, amount, currency, description)
  values ('b0000000-0000-0000-0000-0000000000f1', (select space_id from inv), 'expense', 'b0000000-0000-0000-0000-0000000000b1', 120000, 'COP', 'Cena');

-- Permisos: B (member) no puede quitarse/ampliarse permisos de escritura, sí compartir resumen
select pg_temp.expect_error($$update public.permissions set can_manage_budgets = false where user_id = auth.uid()$$,
  'miembro no cambia permisos de escritura');
update public.permissions set share_summary = true where user_id = auth.uid();
select pg_temp.ok((select share_summary from public.permissions where user_id = auth.uid()), 'miembro activa share_summary');
update public.permissions set share_summary = true where user_id <> auth.uid();
select pg_temp.logout();
select pg_temp.ok((select not share_summary from public.permissions where user_id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  'miembro no edita permisos de su pareja');

select pg_temp.login('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.ok((select count(*) = 1 from public.transactions where space_id = (select space_id from inv)), '7. A ve el gasto compartido de B');
update public.transactions set amount = 1 where id = 'b0000000-0000-0000-0000-0000000000f1';
select pg_temp.ok((select amount = 120000 from public.transactions where id = 'b0000000-0000-0000-0000-0000000000f1'),
  '7. A no puede editar el movimiento de B');
select pg_temp.expect_error($$insert into public.transactions (space_id, type, account_id, destination_account_id, amount, currency)
  values ((select space_id from inv), 'transfer', 'a0000000-0000-0000-0000-0000000000a1', 'b0000000-0000-0000-0000-0000000000b1', 10, 'COP')$$,
  'cuenta personal no puede usarse en un movimiento del espacio compartido');
select pg_temp.logout();

-- ── C: no puede entrar a un espacio completo ni ver nada ──
select pg_temp.login('cccccccc-0000-0000-0000-000000000003');
select pg_temp.expect_error($$select public.accept_invitation((select code from inv))$$, 'invitación ya usada rechazada');
select pg_temp.ok((select count(*) = 1 from public.profiles), 'C solo ve su propio perfil');
select pg_temp.ok((select count(*) = 0 from public.transactions), 'C no ve movimientos de nadie');
select pg_temp.logout();

-- ── Anónimo ──
set role anon;
select pg_temp.ok((select count(*) = 0 from public.profiles), 'anon no ve perfiles');
select pg_temp.ok((select count(*) = 0 from public.transactions), 'anon no ve movimientos');
reset role;

-- ── Salir del espacio ──
select pg_temp.login('bbbbbbbb-0000-0000-0000-000000000002');
select public.leave_space((select space_id from inv));
select pg_temp.ok((select count(*) = 1 from public.financial_spaces), 'B sale del espacio compartido');
select pg_temp.ok((select count(*) = 1 from public.profiles), 'B deja de ver el perfil de A');
select pg_temp.logout();

select pg_temp.ok((select count(*) >= 3 from public.audit_logs), 'eventos sensibles auditados');
\echo 'TODAS LAS PRUEBAS SQL PASARON'
