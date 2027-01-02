-- Menores em group_members_public, list_my_friends e list_my_crews.
-- supabase/migrations/20270101133000_mask_minor_members.sql
-- Adulto, menor (16 anos, com responsável) e birth_date nula no mesmo grupo.
-- Chama como anon, estranho logado, membro, menor (o próprio), criador,
-- dono da casa, admin em aal1 e admin em aal2. Desfaz tudo no fim.

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_today date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    ('9e111111-1111-4111-8111-111111111111', 'dono-menor@example.com',
      jsonb_build_object('display_name', 'Dono Casa',
        'birth_date', (v_today - interval '40 years')::date::text)),
    ('9e222222-2222-4222-8222-222222222222', 'criador-menor@example.com',
      jsonb_build_object('display_name', 'Carla Souza',
        'birth_date', (v_today - interval '30 years')::date::text)),
    ('9e333333-3333-4333-8333-333333333333', 'adulto-menor@example.com',
      jsonb_build_object('display_name', 'Artur Pereira Lima',
        'birth_date', (v_today - interval '18 years')::date::text)),
    ('9e444444-4444-4444-8444-444444444444', 'menor-menor@example.com',
      jsonb_build_object('display_name', 'Bia Santos Rocha',
        'birth_date', (v_today - interval '16 years')::date::text,
        'guardian_name', 'Helena',
        'guardian_contact', '41999990000',
        'guardian_consent', true)),
    ('9e555555-5555-4555-8555-555555555555', 'nulo-menor@example.com',
      jsonb_build_object('display_name', 'Nina Costa',
        'birth_date', (v_today - interval '25 years')::date::text)),
    ('9e666666-6666-4666-8666-666666666666', 'estranho-menor@example.com',
      jsonb_build_object('display_name', 'Estranho Silva',
        'birth_date', (v_today - interval '35 years')::date::text)),
    ('9e777777-7777-4777-8777-777777777777', 'admin-menor@example.com',
      jsonb_build_object('display_name', 'Admin',
        'birth_date', (v_today - interval '45 years')::date::text));
end $$;

insert into public.admins (user_id)
values ('9e777777-7777-4777-8777-777777777777');

-- O guard só deixa o próprio dono trocar a foto; a fixture grava direto.
alter table public.profiles disable trigger user;
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/' || id::text || '/fedcba9876543210fedcba9876543210.jpg'
where id::text like '9e%';
alter table public.profiles enable trigger user;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  '9ea11111-1111-4111-8111-111111111111',
  '9e111111-1111-4111-8111-111111111111',
  'curitiba', 'Casa Menores', 'Centro', 'Rua das Flores', '31',
  '80010000', -25.43, -49.27, 5000, 'cnpj', '91827364000103',
  '41988887402', 'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  '9eb11111-1111-4111-8111-111111111111',
  '9ea11111-1111-4111-8111-111111111111',
  'Sala Menores', '', 6, 2, 60, 'medium', 8000
);

insert into public.groups (
  id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
  price_cents, created_by
) values (
  '9ec11111-1111-4111-8111-111111111111',
  'curitiba',
  '9ea11111-1111-4111-8111-111111111111',
  '9eb11111-1111-4111-8111-111111111111',
  '2026-12-01 18:00:00+00', 6, 2, 8000,
  '9e222222-2222-4222-8222-222222222222'
);

insert into public.group_members (
  group_id, user_id, display_name, is_creator, attendance, payment_status,
  refund_status, refund_reason, profile_avatar_url, joined_at
) values
  ('9ec11111-1111-4111-8111-111111111111', '9e222222-2222-4222-8222-222222222222',
    'Carla Souza', true, 'joined', 'paid', 'none', 'none',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg', '2026-11-01 12:00:00+00'),
  ('9ec11111-1111-4111-8111-111111111111', '9e333333-3333-4333-8333-333333333333',
    'Artur Pereira Lima', false, 'joined', 'paid', 'none', 'none',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg', '2026-11-01 12:01:00+00'),
  ('9ec11111-1111-4111-8111-111111111111', '9e444444-4444-4444-8444-444444444444',
    'Bia Santos Rocha', false, 'confirmed', 'paid', 'none', 'none',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e444444-4444-4444-8444-444444444444/fedcba9876543210fedcba9876543210.jpg', '2026-11-01 12:02:00+00'),
  ('9ec11111-1111-4111-8111-111111111111', '9e555555-5555-4555-8555-555555555555',
    'Nina Costa', false, 'joined', 'paid', 'none', 'none',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e555555-5555-4555-8555-555555555555/fedcba9876543210fedcba9876543210.jpg', '2026-11-01 12:03:00+00');

-- birth_date nula depois do cadastro (conta antiga, sem a data).
alter table public.profiles disable trigger user;
update public.profiles
set birth_date = null
where id = '9e555555-5555-4555-8555-555555555555';
alter table public.profiles enable trigger user;

do $$
begin
  if (select birth_date from public.profiles
      where id = '9e555555-5555-4555-8555-555555555555') is not null then
    raise exception 'fixture: birth_date do membro nulo não ficou nula';
  end if;
  if private.is_adult((select birth_date from public.profiles
      where id = '9e444444-4444-4444-8444-444444444444')) then
    raise exception 'fixture: menor saiu adulto';
  end if;
  if not private.is_adult((select birth_date from public.profiles
      where id = '9e333333-3333-4333-8333-333333333333')) then
    raise exception 'fixture: adulto de 18 anos saiu menor';
  end if;

  if private.masked_player_name('  Ana   maria  silva ') <> 'Ana S.'
    or private.masked_player_name('Ana') <> 'Ana'
    or private.masked_player_name('') <> 'Jogador'
    or private.masked_player_name(null) <> 'Jogador'
    or private.masked_player_name('ana@example.com') <> 'Jogador'
    or private.masked_player_name('Bia santos rocha') <> 'Bia R.'
  then
    raise exception 'masked_player_name fora do formato';
  end if;

  if has_function_privilege('anon', 'private.masked_player_name(text)', 'execute')
    or has_function_privilege('authenticated', 'private.masked_player_name(text)', 'execute')
  then
    raise exception 'masked_player_name exposta';
  end if;
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
    and (
      has_function_privilege('bot_readonly', 'public.group_members_public(uuid[])', 'execute')
      or has_function_privilege('bot_readonly', 'public.list_my_friends()', 'execute')
      or has_function_privilege('bot_readonly', 'public.list_my_crews()', 'execute')
    )
  then
    raise exception 'bot_readonly executa função de perfil';
  end if;
  if not has_function_privilege('anon', 'public.group_members_public(uuid[])', 'execute') then
    raise exception 'anon perdeu group_members_public';
  end if;
  if has_function_privilege('anon', 'public.list_my_friends()', 'execute')
    or has_function_privilege('anon', 'public.list_my_crews()', 'execute')
  then
    raise exception 'anon executa lista de amigos ou turmas';
  end if;
end $$;

create function pg_temp.roster()
returns text
language sql
as $$
  select string_agg(display_name || '|' || coalesce(avatar, '-'), ',')
  from public.group_members_public(
    array['9ec11111-1111-4111-8111-111111111111']::uuid[]
  );
$$;

create function pg_temp.expect_roster(p_who text, p_expected text)
returns void
language plpgsql
as $$
declare
  v_got text := pg_temp.roster();
begin
  if v_got is distinct from p_expected then
    raise exception '%: roster %, esperado %', p_who, v_got, p_expected;
  end if;
end;
$$;

-- Quem não tem vínculo: adulto inteiro, menor e nulo mascarados sem foto.
create function pg_temp.masked() returns text language sql as $$
  select 'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
    || 'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
    || 'Bia R.|-,'
    || 'Nina C.|-';
$$;
create function pg_temp.full_roster() returns text language sql as $$
  select 'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
    || 'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
    || 'Bia Santos Rocha|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e444444-4444-4444-8444-444444444444/fedcba9876543210fedcba9876543210.jpg,'
    || 'Nina Costa|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e555555-5555-4555-8555-555555555555/fedcba9876543210fedcba9876543210.jpg';
$$;

-- anon
set local role anon;
select pg_temp.expect_roster('anon', pg_temp.masked());
reset role;

-- estranho logado
select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
select pg_temp.expect_roster('estranho', pg_temp.masked());
reset role;

-- membro adulto do mesmo grupo
select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
select pg_temp.expect_roster('membro', pg_temp.full_roster());
reset role;

-- o próprio menor (também é membro)
select set_config('request.jwt.claim.sub', '9e444444-4444-4444-8444-444444444444', true);
set local role authenticated;
select pg_temp.expect_roster('próprio menor', pg_temp.full_roster());
reset role;

-- membro com birth_date nula vê o grupo inteiro
select set_config('request.jwt.claim.sub', '9e555555-5555-4555-8555-555555555555', true);
set local role authenticated;
select pg_temp.expect_roster('membro nulo', pg_temp.full_roster());
reset role;

-- criador do grupo
select set_config('request.jwt.claim.sub', '9e222222-2222-4222-8222-222222222222', true);
set local role authenticated;
select pg_temp.expect_roster('criador', pg_temp.full_roster());
reset role;

-- dono da casa (não é membro)
select set_config('request.jwt.claim.sub', '9e111111-1111-4111-8111-111111111111', true);
set local role authenticated;
select pg_temp.expect_roster('dono da casa', pg_temp.full_roster());
reset role;

-- admin em aal1 ainda não vê o menor
select set_config('request.jwt.claim.sub', '9e777777-7777-4777-8777-777777777777', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
select pg_temp.expect_roster('admin aal1', pg_temp.masked());
reset role;

-- admin em aal2
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;
select pg_temp.expect_roster('admin aal2', pg_temp.full_roster());
reset role;
select set_config('request.jwt.claim.aal', 'aal1', true);

-- Cancelado continua fora do roster.
update public.group_members
set attendance = 'cancelled'
where group_id = '9ec11111-1111-4111-8111-111111111111'
  and user_id = '9e555555-5555-4555-8555-555555555555';
set local role anon;
select pg_temp.expect_roster('anon sem cancelado',
  'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
  || 'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
  || 'Bia R.|-');
reset role;

-- list_my_friends: pedido pendente a um menor não mostra o menor inteiro.
insert into public.friendships (requester_id, addressee_id, status) values
  ('9e666666-6666-4666-8666-666666666666', '9e444444-4444-4444-8444-444444444444', 'pending'),
  ('9e666666-6666-4666-8666-666666666666', '9e555555-5555-4555-8555-555555555555', 'pending'),
  ('9e666666-6666-4666-8666-666666666666', '9e333333-3333-4333-8333-333333333333', 'pending');

create function pg_temp.friends() returns text language sql as $$
  select string_agg(display_name || '|' || coalesce(avatar_url, '-'), ',' order by display_name)
  from public.list_my_friends();
$$;

select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.friends() is distinct from
    'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
    || 'Bia R.|-,Nina C.|-'
  then
    raise exception 'amigos pendentes: %', pg_temp.friends();
  end if;
end $$;
reset role;

-- o menor vê o adulto que pediu
select set_config('request.jwt.claim.sub', '9e444444-4444-4444-8444-444444444444', true);
set local role authenticated;
do $$
begin
  if pg_temp.friends() is distinct from
    'Estranho Silva|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e666666-6666-4666-8666-666666666666/fedcba9876543210fedcba9876543210.jpg'
  then
    raise exception 'menor vendo pedido: %', pg_temp.friends();
  end if;
end $$;
reset role;

-- amizade aceita é vínculo
update public.friendships
set status = 'accepted'
where requester_id = '9e666666-6666-4666-8666-666666666666'
  and addressee_id = '9e444444-4444-4444-8444-444444444444';
select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.friends() is distinct from
    'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
    || 'Bia Santos Rocha|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e444444-4444-4444-8444-444444444444/fedcba9876543210fedcba9876543210.jpg,'
    || 'Nina C.|-'
  then
    raise exception 'amigos depois de aceitar: %', pg_temp.friends();
  end if;
end $$;
reset role;

-- list_my_crews: convite pendente vê o menor mascarado.
update public.friendships
set status = 'pending'
where requester_id = '9e666666-6666-4666-8666-666666666666'
  and addressee_id = '9e444444-4444-4444-8444-444444444444';

insert into public.crews (id, name, created_by)
values ('9ed11111-1111-4111-8111-111111111111', 'Turma Menores',
  '9e333333-3333-4333-8333-333333333333');
insert into public.crew_members (crew_id, user_id, status) values
  ('9ed11111-1111-4111-8111-111111111111', '9e333333-3333-4333-8333-333333333333', 'accepted'),
  ('9ed11111-1111-4111-8111-111111111111', '9e444444-4444-4444-8444-444444444444', 'accepted'),
  ('9ed11111-1111-4111-8111-111111111111', '9e555555-5555-4555-8555-555555555555', 'invited'),
  ('9ed11111-1111-4111-8111-111111111111', '9e666666-6666-4666-8666-666666666666', 'invited');

create function pg_temp.crew() returns text language sql as $$
  select string_agg(member_name || '|' || coalesce(member_avatar_url, '-'), ',' order by member_name)
  from public.list_my_crews();
$$;

-- convidado sem vínculo
select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.crew() is distinct from
    'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
    || 'Bia R.|-,'
    || 'Estranho Silva|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e666666-6666-4666-8666-666666666666/fedcba9876543210fedcba9876543210.jpg,'
    || 'Nina C.|-'
  then
    raise exception 'turma como convidado: %', pg_temp.crew();
  end if;
end $$;
reset role;

-- membro aceito vê o menor aceito; o nulo ainda só convidado fica mascarado
select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
do $$
begin
  if pg_temp.crew() is distinct from
    'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
    || 'Bia Santos Rocha|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e444444-4444-4444-8444-444444444444/fedcba9876543210fedcba9876543210.jpg,'
    || 'Estranho Silva|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e666666-6666-4666-8666-666666666666/fedcba9876543210fedcba9876543210.jpg,'
    || 'Nina C.|-'
  then
    raise exception 'turma como membro: %', pg_temp.crew();
  end if;
end $$;
reset role;

-- convidado que já é amigo aceito do menor vê o menor inteiro
update public.friendships
set status = 'accepted'
where requester_id = '9e666666-6666-4666-8666-666666666666'
  and addressee_id = '9e444444-4444-4444-8444-444444444444';
select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.crew() not like '%Bia Santos Rocha|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e444444-4444-4444-8444-444444444444/fedcba9876543210fedcba9876543210.jpg%' then
    raise exception 'turma como amigo do menor: %', pg_temp.crew();
  end if;
end $$;
reset role;

-- ===== Casos acrescentados na revisão do Securitron =====

-- masked_player_name: invisíveis, NFKC, pontuação e emoji.
do $$
begin
  if private.masked_player_name('Ana' || chr(160) || 'Silva') <> 'Ana S.'
    or private.masked_player_name('bia.santos.rocha') <> 'bia R.'
    or private.masked_player_name('bia_santos') <> 'bia S.'
    or private.masked_player_name('Ana😀Silva') <> 'Ana S.'
    or private.masked_player_name('Ana-Silva') <> 'Ana S.'
    or private.masked_player_name('Ana' || chr(8203) || ' ' || chr(8203) || 'Silva') <> 'Ana S.'
    or private.masked_player_name(chr(8203) || chr(65279)) <> 'Jogador'
    or private.masked_player_name('😀') <> 'Jogador'
    or private.masked_player_name('Ａｎａ　Ｓｉｌｖａ') <> 'Ana S.'
    or private.masked_player_name('José Müller') <> 'José M.'
  then
    raise exception 'masked_player_name sem normalizar: %, %, %, %, %',
      private.masked_player_name('Ana' || chr(160) || 'Silva'),
      private.masked_player_name('bia.santos.rocha'),
      private.masked_player_name('bia_santos'),
      private.masked_player_name('Ana😀Silva'),
      private.masked_player_name('Ａｎａ　Ｓｉｌｖａ');
  end if;
end $$;

-- bot_readonly sem execute nas funções novas.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    raise exception 'harness sem bot_readonly';
  end if;
  if has_function_privilege('bot_readonly', 'private.masked_player_name(text)', 'execute')
    or has_function_privilege('bot_readonly', 'private.is_active_group_member(uuid)', 'execute')
    or has_function_privilege('bot_readonly', 'private.group_members_are_readable(uuid)', 'execute')
  then
    raise exception 'bot_readonly executa função nova';
  end if;
  if not has_function_privilege('anon', 'private.is_active_group_member(uuid)', 'execute')
    or not has_function_privilege('authenticated', 'private.is_active_group_member(uuid)', 'execute')
  then
    raise exception 'is_active_group_member sem os grants de is_group_member';
  end if;
  if (select prosecdef from pg_proc where oid = 'private.is_active_group_member(uuid)'::regprocedure) is not true
    or not exists (
      select 1 from pg_proc
      where oid = 'private.is_active_group_member(uuid)'::regprocedure
        and proconfig @> array['search_path=""']
    )
  then
    raise exception 'is_active_group_member sem security definer ou search_path';
  end if;
end $$;

-- Convidado sem conta (user_id nulo): mascarado para quem não tem vínculo.
insert into public.group_members (
  group_id, user_id, display_name, is_creator, attendance, payment_status,
  refund_status, refund_reason, invited_by, joined_at
) values (
  '9ec11111-1111-4111-8111-111111111111', null, 'Primo Convidado Alves',
  false, 'joined', 'paid', 'none', 'none',
  '9e333333-3333-4333-8333-333333333333', '2026-11-01 12:04:00+00'
);

set local role anon;
select pg_temp.expect_roster('anon com convidado',
  'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
  || 'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
  || 'Bia R.|-,'
  || 'Primo A.|-');
reset role;

select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
select pg_temp.expect_roster('membro com convidado',
  'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
  || 'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
  || 'Bia Santos Rocha|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e444444-4444-4444-8444-444444444444/fedcba9876543210fedcba9876543210.jpg,'
  || 'Primo Convidado Alves|-');
reset role;

-- Cancelado como chamador: Nina (cancelada lá em cima) não é mais vínculo.
select set_config('request.jwt.claim.sub', '9e555555-5555-4555-8555-555555555555', true);
set local role authenticated;
select pg_temp.expect_roster('nina cancelada',
  'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
  || 'Artur Pereira Lima|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e333333-3333-4333-8333-333333333333/fedcba9876543210fedcba9876543210.jpg,'
  || 'Bia R.|-,'
  || 'Primo A.|-');
do $$
declare
  v_rows integer;
  v_own integer;
begin
  select count(*), count(*) filter (
    where user_id = '9e555555-5555-4555-8555-555555555555'
  )
    into v_rows, v_own
  from public.group_members
  where group_id = '9ec11111-1111-4111-8111-111111111111';
  if v_rows <> 1 or v_own <> 1 then
    raise exception 'cancelada leu % linhas (% próprias)', v_rows, v_own;
  end if;
end $$;
reset role;

-- Adulto que cancela perde o vínculo na hora.
update public.group_members
set attendance = 'cancelled'
where group_id = '9ec11111-1111-4111-8111-111111111111'
  and user_id = '9e333333-3333-4333-8333-333333333333';
select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
select pg_temp.expect_roster('artur cancelado',
  'Carla Souza|https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9e222222-2222-4222-8222-222222222222/fedcba9876543210fedcba9876543210.jpg,'
  || 'Bia R.|-,'
  || 'Primo A.|-');
do $$
begin
  if (select count(*) from public.group_members
      where group_id = '9ec11111-1111-4111-8111-111111111111') <> 1
  then
    raise exception 'artur cancelado leu linhas de outros membros';
  end if;
  if exists (select 1 from public.group_members
      where user_id = '9e444444-4444-4444-8444-444444444444') then
    raise exception 'artur cancelado leu a linha do menor';
  end if;
end $$;
reset role;

-- O menor que segue no grupo continua vendo todos.
select set_config('request.jwt.claim.sub', '9e444444-4444-4444-8444-444444444444', true);
set local role authenticated;
do $$
begin
  if (select count(*) from public.group_members
      where group_id = '9ec11111-1111-4111-8111-111111111111') <> 5
  then
    raise exception 'menor ativo perdeu leitura da tabela';
  end if;
end $$;
reset role;

-- username e user_id em amigos e turmas.
alter table public.profiles disable trigger user;
update public.profiles set username = case id
    when '9e333333-3333-4333-8333-333333333333' then 'artur_adulto'
    when '9e444444-4444-4444-8444-444444444444' then 'bia_menor'
    when '9e555555-5555-4555-8555-555555555555' then 'nina_nula'
    when '9e666666-6666-4666-8666-666666666666' then 'estranho_x'
  end
where id in (
  '9e333333-3333-4333-8333-333333333333', '9e444444-4444-4444-8444-444444444444',
  '9e555555-5555-4555-8555-555555555555', '9e666666-6666-4666-8666-666666666666'
);
alter table public.profiles enable trigger user;

-- Estado aqui: 9e6 -> 9e4 aceita, 9e6 -> 9e5 pendente, 9e6 -> 9e3 pendente.
create function pg_temp.friend_ids() returns text language sql as $$
  select string_agg(
    display_name || '|' || coalesce(user_id::text, '-') || '|' || coalesce(username, '-'),
    ',' order by display_name)
  from public.list_my_friends();
$$;
create function pg_temp.crew_ids() returns text language sql as $$
  select string_agg(
    member_name || '|' || coalesce(member_id::text, '-') || '|' || coalesce(member_username, '-'),
    ',' order by member_name)
  from public.list_my_crews();
$$;

select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.friend_ids() is distinct from
    'Artur Pereira Lima|9e333333-3333-4333-8333-333333333333|artur_adulto,'
    || 'Bia Santos Rocha|9e444444-4444-4444-8444-444444444444|bia_menor,'
    || 'Nina C.|-|-'
  then
    raise exception 'ids de amigos: %', pg_temp.friend_ids();
  end if;
  -- amigo aceito do menor, convidado na turma
  if pg_temp.crew_ids() is distinct from
    'Artur Pereira Lima|9e333333-3333-4333-8333-333333333333|artur_adulto,'
    || 'Bia Santos Rocha|9e444444-4444-4444-8444-444444444444|bia_menor,'
    || 'Estranho Silva|9e666666-6666-4666-8666-666666666666|estranho_x,'
    || 'Nina C.|-|-'
  then
    raise exception 'ids da turma como amigo: %', pg_temp.crew_ids();
  end if;
end $$;
reset role;

-- O menor vê quem pediu (adulto) com id e username.
select set_config('request.jwt.claim.sub', '9e555555-5555-4555-8555-555555555555', true);
set local role authenticated;
do $$
begin
  if pg_temp.friend_ids() is distinct from
    'Estranho Silva|9e666666-6666-4666-8666-666666666666|estranho_x'
  then
    raise exception 'nulo vendo pedido: %', pg_temp.friend_ids();
  end if;
end $$;
reset role;

-- Pedido ao menor volta a pendente: sem id nem username. Bloqueio feito
-- pela própria conta mantém o id (para desbloquear) mas não o username.
update public.friendships
set status = 'pending'
where requester_id = '9e666666-6666-4666-8666-666666666666'
  and addressee_id = '9e444444-4444-4444-8444-444444444444';
update public.friendships
set status = 'blocked', blocked_by = '9e666666-6666-4666-8666-666666666666'
where requester_id = '9e666666-6666-4666-8666-666666666666'
  and addressee_id = '9e555555-5555-4555-8555-555555555555';

select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.friend_ids() is distinct from
    'Artur Pereira Lima|9e333333-3333-4333-8333-333333333333|artur_adulto,'
    || 'Bia R.|-|-,'
    || 'Nina C.|9e555555-5555-4555-8555-555555555555|-'
  then
    raise exception 'ids depois de pendente/bloqueio: %', pg_temp.friend_ids();
  end if;
  if pg_temp.crew_ids() is distinct from
    'Artur Pereira Lima|9e333333-3333-4333-8333-333333333333|artur_adulto,'
    || 'Bia R.|-|-,'
    || 'Estranho Silva|9e666666-6666-4666-8666-666666666666|estranho_x,'
    || 'Nina C.|-|-'
  then
    raise exception 'ids da turma sem vínculo: %', pg_temp.crew_ids();
  end if;
end $$;
reset role;

-- Membro aceito da turma vê o menor aceito com id e username.
select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
do $$
begin
  if pg_temp.crew_ids() not like '%Bia Santos Rocha|9e444444-4444-4444-8444-444444444444|bia_menor%' then
    raise exception 'turma como membro aceito: %', pg_temp.crew_ids();
  end if;
end $$;
reset role;

-- ===== Casos acrescentados na segunda revisão =====

-- Máscara: controles e invisíveis viram espaço; não letra vira separador.
do $$
declare
  v_in text;
begin
  foreach v_in in array array[
    'Ana' || chr(10) || 'Silva',
    'Ana' || chr(9) || 'Silva',
    'Ana' || chr(13) || chr(10) || 'Silva',
    'Ana' || chr(847) || 'Silva',
    'Ana' || chr(4447) || 'Silva',
    'Ana' || chr(8207) || 'Silva',
    'Ana' || chr(65039) || 'Silva',
    'Ana' || chr(10240) || 'Silva',
    'Ana/Silva', 'Ana|Silva', 'Ana+Silva', 'Ana\Silva', 'Ana·Silva',
    'Ana•Silva', 'Ana’Silva', 'Ana~Silva', 'Ana,Silva', 'Ana:Silva',
    'Ana2Silva', 'Ana (Silva)', 'Ana★Silva'
  ] loop
    if private.masked_player_name(v_in) <> 'Ana S.' then
      raise exception 'máscara de %: %', pg_catalog.encode(pg_catalog.convert_to(v_in, 'UTF8'), 'hex'),
        private.masked_player_name(v_in);
    end if;
  end loop;
  if private.masked_player_name('Jose' || chr(769) || ' Silva') <> 'José S.'
    or private.masked_player_name('Ágata Ñúñez') <> 'Ágata Ñ.'
    or private.masked_player_name('Ana' || chr(10)) <> 'Ana'
    or private.masked_player_name(chr(10) || chr(9) || '/|') <> 'Jogador'
  then
    raise exception 'máscara perdeu letra acentuada ou o vazio';
  end if;
end $$;

-- Tabelas sociais sem SELECT direto: estranho, convidado e quem tem vínculo.
create function pg_temp.expect_no_social_read(p_who text)
returns void
language plpgsql
as $$
declare
  v_table text;
begin
  foreach v_table in array array['friendships', 'crew_members'] loop
    begin
      execute format('select count(*) from public.%I', v_table);
      raise exception '% leu public.% direto', p_who, v_table;
    exception
      when insufficient_privilege then
        null;
    end;
  end loop;
end;
$$;

-- Turma criada por um menor.
insert into public.crews (id, name, created_by)
values ('9ed22222-2222-4222-8222-222222222222', 'Turma da Bia',
  '9e444444-4444-4444-8444-444444444444');
insert into public.crew_members (crew_id, user_id, status) values
  ('9ed22222-2222-4222-8222-222222222222', '9e444444-4444-4444-8444-444444444444', 'accepted'),
  ('9ed22222-2222-4222-8222-222222222222', '9e333333-3333-4333-8333-333333333333', 'accepted'),
  ('9ed22222-2222-4222-8222-222222222222', '9e666666-6666-4666-8666-666666666666', 'invited');

create function pg_temp.crew_creator(p_crew uuid) returns text language sql as $$
  select coalesce(max(created_by::text), '-')
  from public.list_my_crews()
  where crew_id = p_crew;
$$;

-- estranho com pedido pendente ao menor e convidado na turma dele
select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
select pg_temp.expect_no_social_read('estranho convidado');
do $$
begin
  if exists (select 1 from public.crews) then
    raise exception 'convidado leu linha de crews direto';
  end if;
  if pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222') <> '-' then
    raise exception 'convidado viu created_by do menor: %',
      pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222');
  end if;
  if pg_temp.crew_creator('9ed11111-1111-4111-8111-111111111111')
    <> '9e333333-3333-4333-8333-333333333333'
  then
    raise exception 'convidado perdeu created_by do adulto';
  end if;
  if (select count(*) from public.list_my_crews()
      where crew_id = '9ed22222-2222-4222-8222-222222222222'
        and member_id = '9e444444-4444-4444-8444-444444444444') <> 0
  then
    raise exception 'convidado viu o member_id do menor criador';
  end if;
end $$;
reset role;

-- convidado nulo (9e5) na turma do adulto
select set_config('request.jwt.claim.sub', '9e555555-5555-4555-8555-555555555555', true);
set local role authenticated;
select pg_temp.expect_no_social_read('convidado nulo');
do $$
begin
  if exists (select 1 from public.crews) then
    raise exception 'convidado nulo leu linha de crews direto';
  end if;
end $$;
reset role;

-- membro aceito das duas turmas (vínculo) vê o criador menor pela função
select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
select pg_temp.expect_no_social_read('membro com vínculo');
do $$
begin
  -- 3ª revisão: a linha continua visível ao membro aceito, created_by não.
  if (select name from public.crews
      where id = '9ed22222-2222-4222-8222-222222222222')
    is distinct from 'Turma da Bia'
  then
    raise exception 'membro aceito não leu a própria turma em crews';
  end if;
  begin
    perform created_by from public.crews;
    raise exception 'membro aceito leu crews.created_by direto';
  exception
    when insufficient_privilege then
      null;
  end;
  if pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222')
    <> '9e444444-4444-4444-8444-444444444444'
  then
    raise exception 'membro aceito perdeu created_by do menor';
  end if;
end $$;
reset role;

-- o próprio menor
select set_config('request.jwt.claim.sub', '9e444444-4444-4444-8444-444444444444', true);
set local role authenticated;
select pg_temp.expect_no_social_read('menor');
do $$
begin
  if pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222')
    <> '9e444444-4444-4444-8444-444444444444'
  then
    raise exception 'menor perdeu o próprio created_by';
  end if;
end $$;
reset role;

-- amizade aceita também é vínculo para o created_by
update public.friendships
set status = 'accepted'
where requester_id = '9e666666-6666-4666-8666-666666666666'
  and addressee_id = '9e444444-4444-4444-8444-444444444444';
select set_config('request.jwt.claim.sub', '9e666666-6666-4666-8666-666666666666', true);
set local role authenticated;
do $$
begin
  if pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222')
    <> '9e444444-4444-4444-8444-444444444444'
  then
    raise exception 'amigo aceito perdeu created_by do menor';
  end if;
end $$;
reset role;

do $$
begin
  if has_table_privilege('authenticated', 'public.friendships', 'select')
    or has_table_privilege('authenticated', 'public.crew_members', 'select')
    or has_table_privilege('anon', 'public.friendships', 'select')
    or has_table_privilege('anon', 'public.crews', 'select')
    or has_table_privilege('bot_readonly', 'public.friendships', 'select')
    or has_table_privilege('bot_readonly', 'public.crew_members', 'select')
    or has_table_privilege('bot_readonly', 'public.crews', 'select')
  then
    raise exception 'tabela social ainda tem SELECT direto';
  end if;
  if has_function_privilege('bot_readonly', 'private.is_accepted_crew_member(uuid)', 'execute') then
    raise exception 'bot_readonly executa is_accepted_crew_member';
  end if;
end $$;


-- ===== Casos acrescentados na terceira revisão =====

-- Máscara: tudo que não é letra separa; marcas combinantes ficam na palavra.
do $$
declare
  v_cp int;
  v_in text;
begin
  foreach v_cp in array array[
    12539, 65381, 917760, 1418, 1536, 1537, 1538, 1539, 1540, 1541,
    1757, 1807, 2192, 2193, 2274
  ] loop
    v_in := 'Ana' || chr(v_cp) || 'Silva';
    if private.masked_player_name(v_in) <> 'Ana S.' then
      raise exception 'máscara de U+%: %', upper(to_hex(v_cp)),
        private.masked_player_name(v_in);
    end if;
  end loop;
  if private.masked_player_name('Jose' || chr(769) || ' Silva') <> 'José S.'
    or private.masked_player_name('Joaq' || chr(771) || 'uim Silva')
      <> 'Joaq' || chr(771) || 'uim S.'
    or private.masked_player_name('प्रिया शर्मा') <> 'प्रिया श.'
    or private.masked_player_name('Ana' || chr(12644) || 'Silva') <> 'Ana S.'
    or private.masked_player_name('Ana' || chr(65440) || 'Silva') <> 'Ana S.'
    or private.masked_player_name('Ana' || chr(4448) || 'Silva') <> 'Ana S.'
    or private.masked_player_name(chr(1536) || chr(12539) || chr(917760)) <> 'Jogador'
  then
    raise exception 'máscara separou marca combinante ou colou filler: %, %, %',
      private.masked_player_name('Jose' || chr(769) || ' Silva'),
      private.masked_player_name('Joaq' || chr(771) || 'uim Silva'),
      private.masked_player_name('प्रिया शर्मा');
  end if;
end $$;

-- crews.created_by sem leitura direta; criador menor exclui a conta.
do $$
begin
  if has_table_privilege('authenticated', 'public.crews', 'select')
    or has_column_privilege('authenticated', 'public.crews', 'created_by', 'select')
    or has_column_privilege('anon', 'public.crews', 'created_by', 'select')
    or has_column_privilege('bot_readonly', 'public.crews', 'created_by', 'select')
  then
    raise exception 'crews.created_by ainda tem SELECT direto';
  end if;
  if not has_column_privilege('authenticated', 'public.crews', 'name', 'select') then
    raise exception 'authenticated perdeu as colunas sem identificador de crews';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '9e444444-4444-4444-8444-444444444444', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;

do $$
begin
  if exists (select 1 from public.crew_members
      where user_id = '9e444444-4444-4444-8444-444444444444')
    or (select birth_date from public.profiles
        where id = '9e444444-4444-4444-8444-444444444444') is not null
    or not exists (select 1 from public.crews
        where id = '9ed22222-2222-4222-8222-222222222222'
          and created_by = '9e444444-4444-4444-8444-444444444444')
  then
    raise exception 'fixture: exclusão do menor não ficou como em produção';
  end if;
end $$;

-- membro novo, aceito depois da exclusão
insert into public.crew_members (crew_id, user_id, status) values
  ('9ed22222-2222-4222-8222-222222222222', '9e555555-5555-4555-8555-555555555555', 'accepted');

create function pg_temp.expect_no_creator(p_who text)
returns void
language plpgsql
as $$
begin
  begin
    perform created_by from public.crews;
    raise exception '% leu crews.created_by direto', p_who;
  exception
    when insufficient_privilege then
      null;
  end;
  begin
    perform count(*) from public.crews where created_by is not null;
    raise exception '% filtrou por crews.created_by', p_who;
  exception
    when insufficient_privilege then
      null;
  end;
  begin
    perform * from public.crews;
    raise exception '% leu crews com *', p_who;
  exception
    when insufficient_privilege then
      null;
  end;
  if (select count(*) from public.crews
      where id = '9ed22222-2222-4222-8222-222222222222') <> 1
  then
    raise exception '% não vê a linha da turma', p_who;
  end if;
  if pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222') <> '-' then
    raise exception '% viu o criador menor excluído: %', p_who,
      pg_temp.crew_creator('9ed22222-2222-4222-8222-222222222222');
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '9e333333-3333-4333-8333-333333333333', true);
set local role authenticated;
select pg_temp.expect_no_creator('membro antigo');
reset role;

select set_config('request.jwt.claim.sub', '9e555555-5555-4555-8555-555555555555', true);
set local role authenticated;
select pg_temp.expect_no_creator('membro novo');
reset role;


-- ===== Casos acrescentados na quarta revisão =====

-- Máscara: separa antes do NFKC (símbolo que vira letra não cola o
-- sobrenome) e não atribuído separa; acentos e marcas continuam na palavra.
do $$
declare
  v_cp int;
  v_in text;
begin
  foreach v_cp in array array[
    9398,   -- Ⓐ
    9424,   -- ⓐ
    8482,   -- ™
    8547,   -- Ⅳ
    8470,   -- №
    12032,  -- ⼀ radical Kangxi
    12033,  -- ⼁ radical Kangxi
    13184,  -- ㎀
    67008,  -- U+105C0, não atribuído no Unicode do Postgres
    918000  -- U+E01F0, não atribuído
  ] loop
    v_in := 'Ana' || chr(v_cp) || 'Silva';
    if private.masked_player_name(v_in) <> 'Ana S.' then
      raise exception 'máscara de U+%: %', upper(to_hex(v_cp)),
        private.masked_player_name(v_in);
    end if;
  end loop;
  if private.masked_player_name('Ａｎａ　Ｓｉｌｖａ') <> 'Ana S.'
    or private.masked_player_name('ﬁona Silva') <> 'fiona S.'
    or private.masked_player_name('Jose' || chr(769) || ' Silva') <> 'José S.'
    or private.masked_player_name('Joaq' || chr(771) || 'uim Silva')
      <> 'Joaq' || chr(771) || 'uim S.'
    or private.masked_player_name('प्रिया शर्मा') <> 'प्रिया श.'
    or private.masked_player_name('Ágata Ñúñez') <> 'Ágata Ñ.'
    or private.masked_player_name(chr(9398) || chr(67008)) <> 'Jogador'
  then
    raise exception 'máscara da quarta revisão: %, %, %',
      private.masked_player_name('Ａｎａ　Ｓｉｌｖａ'),
      private.masked_player_name('ﬁona Silva'),
      private.masked_player_name(chr(9398) || chr(67008));
  end if;
end $$;

rollback;
