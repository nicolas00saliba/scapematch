-- Admin em aal1 não lê pagamento nem reembolso dos membros.
-- Admin em aal2 lê. Membro e dono da casa continuam lendo em aal1.
-- supabase/migrations/20261231120000_group_members_admin_aal2.sql

\set ON_ERROR_STOP on

do $$
declare
  v_def text;
begin
  if to_regprocedure('private.group_members_are_readable(uuid)') is null then
    raise exception 'group_members_are_readable ausente';
  end if;
  if not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and p.proname = 'group_members_are_readable'
      and p.prosecdef
      and 'search_path=""' = any (p.proconfig)
  ) then
    raise exception 'group_members_are_readable sem security definer ou search_path';
  end if;
  v_def := pg_get_functiondef('private.group_members_are_readable(uuid)'::regprocedure);
  if v_def not like '%is_admin_aal2%' then
    raise exception 'group_members_are_readable ainda não exige aal2: %', v_def;
  end if;
  if v_def like '%is_admin()%' then
    raise exception 'group_members_are_readable ainda chama is_admin(): %', v_def;
  end if;
  if has_function_privilege(
    'public', 'private.group_members_are_readable(uuid)', 'execute'
  ) then
    raise exception 'PUBLIC ainda executa group_members_are_readable';
  end if;
  if not has_function_privilege(
    'authenticated', 'private.group_members_are_readable(uuid)', 'execute'
  ) or not has_function_privilege(
    'service_role', 'private.group_members_are_readable(uuid)', 'execute'
  ) then
    raise exception 'authenticated ou service_role perdeu execute';
  end if;
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
     and has_function_privilege(
       'bot_readonly', 'private.group_members_are_readable(uuid)', 'execute'
     )
  then
    raise exception 'bot_readonly executa group_members_are_readable';
  end if;
end $$;

insert into auth.users (id, email, raw_user_meta_data)
values
  ('aa1e1111-1111-4111-8111-111111111111', 'dono-membros-aal@example.com', '{"display_name":"Dono Aal Membros"}'),
  ('aa1e2222-2222-4222-8222-222222222222', 'criador-membros-aal@example.com', '{"display_name":"Criador Aal"}'),
  ('aa1e3333-3333-4333-8333-333333333333', 'membro-membros-aal@example.com', '{"display_name":"Membro Aal"}'),
  ('aa1e5555-5555-4555-8555-555555555555', 'admin-membros-aal@example.com', '{"display_name":"Admin Aal Membros"}');

insert into public.admins (user_id)
values ('aa1e5555-5555-4555-8555-555555555555');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'aa1ea111-1111-4111-8111-111111111111',
  'aa1e1111-1111-4111-8111-111111111111',
  'curitiba',
  'Casa Membros AAL',
  'Centro',
  'Rua do Fator',
  '31',
  '80010031',
  -25.43,
  -49.27,
  5000,
  'cnpj',
  '34028316000103',
  '41988880993',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'aa1eb111-1111-4111-8111-111111111111',
  'aa1ea111-1111-4111-8111-111111111111',
  'Sala Membros AAL',
  '',
  6,
  2,
  60,
  'medium',
  8000
);

insert into public.groups (
  id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
  price_cents, created_by
) values (
  'aa1ec111-1111-4111-8111-111111111111',
  'curitiba',
  'aa1ea111-1111-4111-8111-111111111111',
  'aa1eb111-1111-4111-8111-111111111111',
  '2026-12-01 18:00:00+00',
  6,
  2,
  8000,
  'aa1e2222-2222-4222-8222-222222222222'
);

insert into public.group_members (
  group_id, user_id, display_name, is_creator, attendance, payment_status,
  refund_status, refund_reason, profile_avatar_url, joined_at
) values
  (
    'aa1ec111-1111-4111-8111-111111111111',
    'aa1e2222-2222-4222-8222-222222222222',
    'Criador Aal',
    true,
    'joined',
    'paid',
    'none',
    'none',
    null,
    '2026-11-01 12:00:00+00'
  ),
  (
    'aa1ec111-1111-4111-8111-111111111111',
    'aa1e3333-3333-4333-8333-333333333333',
    'Membro Aal',
    false,
    'confirmed',
    'reserved',
    'pending',
    'group_did_not_close',
    null,
    '2026-11-01 12:05:00+00'
  );

begin;
select set_config('request.jwt.claim.sub', 'aa1e5555-5555-4555-8555-555555555555', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
declare
  v_count integer;
  v_paid integer;
  v_refund integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111';
  select count(*)
    into v_paid
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111'
    and payment_status in ('paid', 'reserved');
  select count(*)
    into v_refund
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111'
    and refund_status = 'pending';
  if v_count <> 0 or v_paid <> 0 or v_refund <> 0 then
    raise exception 'admin aal1 leu membros % pagos % reembolso %',
      v_count, v_paid, v_refund;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'aa1e5555-5555-4555-8555-555555555555', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;

do $$
declare
  v_count integer;
  v_paid integer;
  v_refund integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111';
  select count(*)
    into v_paid
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111'
    and payment_status in ('paid', 'reserved');
  select count(*)
    into v_refund
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111'
    and refund_status = 'pending'
    and refund_reason = 'group_did_not_close';
  if v_count <> 2 or v_paid <> 2 or v_refund <> 1 then
    raise exception 'admin aal2 leu membros % pagos % reembolso %',
      v_count, v_paid, v_refund;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'aa1e3333-3333-4333-8333-333333333333', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
declare
  v_count integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111';
  if v_count <> 2 then
    raise exception 'membro aal1 leu % membros', v_count;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'aa1e1111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
declare
  v_count integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'aa1ec111-1111-4111-8111-111111111111';
  if v_count <> 2 then
    raise exception 'dono da casa aal1 leu % membros', v_count;
  end if;
end $$;

rollback;
