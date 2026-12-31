-- Leitura de group_members: anon não lê; logado de fora não lê;
-- membro, criador, dono da casa e admin em aal2 leem. A fonte pública não
-- devolve user_id nem pagamento. Admin em aal1 fica no teste
-- group_members_admin_aal2.sql.
-- supabase/migrations/20261230150000_group_members_rls.sql

\set ON_ERROR_STOP on

do $$
declare
  v_cols text;
  v_opts text[];
begin
  if has_table_privilege('anon', 'public.group_members', 'select') then
    raise exception 'anon ainda tem select em group_members';
  end if;
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
     and has_table_privilege('bot_readonly', 'public.group_members', 'select')
  then
    raise exception 'bot_readonly ainda lê group_members';
  end if;
  if not has_table_privilege('authenticated', 'public.group_members', 'select') then
    raise exception 'authenticated perdeu select em group_members';
  end if;

  if not exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and tablename = 'group_members'
      and policyname = 'group_members_select'
      and roles = array['authenticated']::name[]
  ) then
    raise exception 'group_members_select não ficou só em authenticated';
  end if;

  if to_regclass('public.group_members_public') is not null then
    raise exception 'a view group_members_public ainda existe';
  end if;
  if to_regprocedure('public.group_members_public(uuid[])') is null then
    raise exception 'função group_members_public ausente';
  end if;
  if not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'group_members_public'
      and p.prosecdef
      and 'search_path=""' = any (p.proconfig)
  ) then
    raise exception 'group_members_public sem security definer ou search_path';
  end if;
  v_cols := pg_get_function_result(
    'public.group_members_public(uuid[])'::regprocedure
  );
  if v_cols is distinct from
    'TABLE(group_id uuid, display_name text, avatar text, is_creator boolean, confirmed boolean)'
  then
    raise exception 'group_members_public devolveu campos inesperados: %', v_cols;
  end if;
  if not has_function_privilege(
    'anon', 'public.group_members_public(uuid[])', 'execute'
  ) or not has_function_privilege(
    'authenticated', 'public.group_members_public(uuid[])', 'execute'
  ) then
    raise exception 'anon ou authenticated não executa group_members_public';
  end if;
  if has_function_privilege(
    'public', 'public.group_members_public(uuid[])', 'execute'
  ) then
    raise exception 'PUBLIC ainda executa group_members_public';
  end if;
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
     and has_function_privilege(
       'bot_readonly', 'public.group_members_public(uuid[])', 'execute'
     )
  then
    raise exception 'bot_readonly executa group_members_public';
  end if;
  if v_cols like '%user_id%'
    or v_cols like '%payment%'
    or v_cols like '%refund%'
    or v_cols like '%invited_by%'
  then
    raise exception 'fonte pública expôs dado sensível: %', v_cols;
  end if;

  if has_table_privilege('anon', 'public.groups_with_counts', 'insert')
    or has_table_privilege('anon', 'public.groups_with_counts', 'update')
    or has_table_privilege('anon', 'public.groups_with_counts', 'delete')
    or has_table_privilege('anon', 'public.groups_with_counts', 'truncate')
    or has_table_privilege('authenticated', 'public.groups_with_counts', 'insert')
    or has_table_privilege('authenticated', 'public.groups_with_counts', 'update')
    or has_table_privilege('authenticated', 'public.groups_with_counts', 'delete')
    or has_table_privilege('authenticated', 'public.groups_with_counts', 'truncate')
  then
    raise exception 'groups_with_counts ainda aceita escrita de anon ou authenticated';
  end if;
  if has_table_privilege('anon', 'public.venues_vitrine', 'insert')
    or has_table_privilege('anon', 'public.venues_vitrine', 'update')
    or has_table_privilege('anon', 'public.venues_vitrine', 'delete')
    or has_table_privilege('anon', 'public.venues_vitrine', 'truncate')
    or has_table_privilege('authenticated', 'public.venues_vitrine', 'insert')
    or has_table_privilege('authenticated', 'public.venues_vitrine', 'update')
    or has_table_privilege('authenticated', 'public.venues_vitrine', 'delete')
    or has_table_privilege('authenticated', 'public.venues_vitrine', 'truncate')
  then
    raise exception 'venues_vitrine ainda aceita escrita de anon ou authenticated';
  end if;
  if has_table_privilege('anon', 'public.cities_with_active_venues', 'insert')
    or has_table_privilege('anon', 'public.cities_with_active_venues', 'update')
    or has_table_privilege('anon', 'public.cities_with_active_venues', 'delete')
    or has_table_privilege('anon', 'public.cities_with_active_venues', 'truncate')
    or has_table_privilege('authenticated', 'public.cities_with_active_venues', 'insert')
    or has_table_privilege('authenticated', 'public.cities_with_active_venues', 'update')
    or has_table_privilege('authenticated', 'public.cities_with_active_venues', 'delete')
    or has_table_privilege('authenticated', 'public.cities_with_active_venues', 'truncate')
  then
    raise exception 'cities_with_active_venues ainda aceita escrita de anon ou authenticated';
  end if;

  select c.reloptions
    into v_opts
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relname = 'venue_provider_keys';
  if v_opts is null or not ('security_invoker=true' = any (v_opts)) then
    raise exception 'venue_provider_keys sem security_invoker: %', v_opts;
  end if;
  if has_table_privilege('anon', 'public.venue_provider_keys', 'select')
    or has_table_privilege('authenticated', 'public.venue_provider_keys', 'select')
  then
    raise exception 'venue_provider_keys ganhou leitura nova';
  end if;
end $$;

insert into auth.users (id, email, raw_user_meta_data)
values
  ('d1111111-1111-4111-8111-111111111111', 'dono-membros@example.com', '{"display_name":"Dono Casa"}'),
  ('d2222222-2222-4222-8222-222222222222', 'criador-membros@example.com', '{"display_name":"Criador"}'),
  ('d3333333-3333-4333-8333-333333333333', 'membro-membros@example.com', '{"display_name":"Membro"}'),
  ('d4444444-4444-4444-8444-444444444444', 'fora-membros@example.com', '{"display_name":"De Fora"}'),
  ('d5555555-5555-4555-8555-555555555555', 'admin-membros@example.com', '{"display_name":"Admin"}');

insert into public.admins (user_id)
values ('d5555555-5555-4555-8555-555555555555');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'da111111-1111-4111-8111-111111111111',
  'd1111111-1111-4111-8111-111111111111',
  'curitiba',
  'Casa Membros RLS',
  'Centro',
  'Rua das Flores',
  '30',
  '80010000',
  -25.43,
  -49.27,
  5000,
    'cnpj',
    '27890134000181',
    '41988880991',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'db111111-1111-4111-8111-111111111111',
  'da111111-1111-4111-8111-111111111111',
  'Sala Membros',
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
  'dc111111-1111-4111-8111-111111111111',
  'curitiba',
  'da111111-1111-4111-8111-111111111111',
  'db111111-1111-4111-8111-111111111111',
  '2026-12-01 18:00:00+00',
  6,
  2,
  8000,
  'd2222222-2222-4222-8222-222222222222'
);

insert into public.group_members (
  group_id, user_id, display_name, is_creator, attendance, payment_status,
  refund_status, refund_reason, profile_avatar_url, joined_at
) values
  (
    'dc111111-1111-4111-8111-111111111111',
    'd2222222-2222-4222-8222-222222222222',
    'Criador',
    true,
    'joined',
    'paid',
    'none',
    'none',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/d2222222-2222-4222-8222-222222222222/avatar.jpg',
    '2026-11-01 12:00:00+00'
  ),
  (
    'dc111111-1111-4111-8111-111111111111',
    'd3333333-3333-4333-8333-333333333333',
    'Membro',
    false,
    'confirmed',
    'reserved',
    'none',
    'none',
    null,
    '2026-11-01 12:05:00+00'
  );

begin;
set local role anon;

do $$
declare
  v_public integer;
  v_filled integer;
begin
  begin
    perform 1 from public.group_members;
    raise exception 'anon leu group_members';
  exception
    when insufficient_privilege then
      null;
  end;

  select count(*)
    into v_public
  from public.group_members_public(
    array['dc111111-1111-4111-8111-111111111111']::uuid[]
  );
  select filled_spots
    into v_filled
  from public.groups_with_counts
  where id = 'dc111111-1111-4111-8111-111111111111';
  if v_public <> 2 or v_filled <> 2 then
    raise exception 'anon: roster % preenchidas %', v_public, v_filled;
  end if;
  if (
    select display_name || ':' || is_creator::text || ':' || confirmed::text
    from public.group_members_public(
      array['dc111111-1111-4111-8111-111111111111']::uuid[]
    )
    order by 1
    limit 1
  ) is distinct from 'Criador:true:false' then
    raise exception 'roster público não começa pelo criador';
  end if;
  if not exists (
    select 1
    from public.group_members_public(
      array['dc111111-1111-4111-8111-111111111111']::uuid[]
    )
    where display_name = 'Membro'
      and is_creator = false
      and confirmed = true
  ) then
    raise exception 'roster público perdeu a presença confirmada';
  end if;
  if (
    select string_agg(display_name, ',' order by joined_ord)
    from (
      select display_name, row_number() over () as joined_ord
      from public.group_members_public(
        array['dc111111-1111-4111-8111-111111111111']::uuid[]
      )
    ) roster
  ) is distinct from 'Criador,Membro' then
    raise exception 'roster público fora da ordem joined_at, id';
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'd4444444-4444-4444-8444-444444444444', true);
set local role authenticated;

do $$
declare
  v_private integer;
  v_public integer;
begin
  select count(*)
    into v_private
  from public.group_members
  where group_id = 'dc111111-1111-4111-8111-111111111111';
  select count(*)
    into v_public
  from public.group_members_public(
    array['dc111111-1111-4111-8111-111111111111']::uuid[]
  );
  if v_private <> 0 or v_public <> 2 then
    raise exception 'de fora: tabela % roster %', v_private, v_public;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'd3333333-3333-4333-8333-333333333333', true);
set local role authenticated;

do $$
declare
  v_count integer;
  v_paid integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'dc111111-1111-4111-8111-111111111111';
  select count(*)
    into v_paid
  from public.group_members
  where group_id = 'dc111111-1111-4111-8111-111111111111'
    and payment_status in ('paid', 'reserved')
    and user_id is not null;
  if v_count <> 2 or v_paid <> 2 then
    raise exception 'membro: linhas % pagas %', v_count, v_paid;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'd2222222-2222-4222-8222-222222222222', true);
set local role authenticated;

do $$
declare
  v_count integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'dc111111-1111-4111-8111-111111111111';
  if v_count <> 2 then
    raise exception 'criador leu % membros', v_count;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'd1111111-1111-4111-8111-111111111111', true);
set local role authenticated;

do $$
declare
  v_count integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'dc111111-1111-4111-8111-111111111111';
  if v_count <> 2 then
    raise exception 'dono da casa leu % membros', v_count;
  end if;
end $$;

rollback;

begin;
select set_config('request.jwt.claim.sub', 'd5555555-5555-4555-8555-555555555555', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;

do $$
declare
  v_count integer;
begin
  select count(*)
    into v_count
  from public.group_members
  where group_id = 'dc111111-1111-4111-8111-111111111111';
  if v_count <> 2 then
    raise exception 'admin leu % membros', v_count;
  end if;
end $$;

rollback;
