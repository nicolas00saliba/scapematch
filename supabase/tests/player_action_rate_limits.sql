-- Limites de grupo, equipe, amizade e código de indicação.
-- Uso normal passa, a chamada seguinte falha com a frase em português,
-- e depois da janela de uma hora volta a funcionar.
-- Também cobre versão antiga, turma, filtro de entrada, convite e a
-- janela de 6 h da 60 Minutos.
-- supabase/migrations/20261228130300_player_action_rate_limits.sql

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data)
select
  ('b1000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid,
  'limite-' || n || '@example.com',
  pg_catalog.jsonb_build_object(
    'display_name', 'Limite ' || n,
    'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '30 years')::date::text
  )
from generate_series(1, 40) as n;

update public.profiles
set username = 'lim' || right(id::text, 2)
where id::text like 'b1000000-0000-4000-8000-%';

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, pagbank_account_id
) values (
  'b1a00000-0000-4000-8000-000000000001',
  'b1000000-0000-4000-8000-000000000002',
  'curitiba', 'Casa Limite', 'Centro', 'Rua Limite', '10', '80020010',
  -25.43, -49.27, 5000, 'cnpj', '28130000000191', '41988883001', 'approved',
  'wal_teste_limite'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'b1b00000-0000-4000-8000-000000000001',
  'b1a00000-0000-4000-8000-000000000001',
  'Sala Limite', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
select
  ('b1c00000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid,
  'b1b00000-0000-4000-8000-000000000001',
  timestamptz '2038-01-01 12:00:00+00' + (n || ' hours')::interval,
  'partner_grid'
from generate_series(1, 16) as n;

do $$
begin
  if has_table_privilege('anon', 'public.player_action_attempts', 'select')
    or has_table_privilege('authenticated', 'public.player_action_attempts', 'select')
    or has_table_privilege('service_role', 'public.player_action_attempts', 'select')
    or has_table_privilege('bot_readonly', 'public.player_action_attempts', 'select')
    or has_table_privilege('authenticated', 'public.player_action_attempts', 'insert')
  then
    raise exception 'a tabela de tentativas ficou aberta';
  end if;
  if has_function_privilege('anon', 'private.try_claim_player_action(text, integer)', 'execute')
    or has_function_privilege('authenticated', 'private.claim_player_action(text, integer, text)', 'execute')
    or has_function_privilege('bot_readonly', 'private.try_claim_player_action(text, integer)', 'execute')
  then
    raise exception 'a função de limite ficou executável fora do dono';
  end if;
end $$;

-- Grupo: uso normal, versão de 3 argumentos, filtro e turma contam uma vez.
select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_id uuid;
  v_count integer;
begin
  v_id := public.create_group(
    'b1c00000-0000-4000-8000-000000000001',
    4,
    ''
  );
  if v_id is null then
    raise exception 'uso normal de create_group falhou';
  end if;

  v_id := public.create_group(
    'b1c00000-0000-4000-8000-000000000002',
    4,
    '',
    2,
    '{"min_age": 18}'::jsonb
  );
  if (select entry_min_age from public.groups where id = v_id) is distinct from 18 then
    raise exception 'filtro de entrada não ficou no grupo';
  end if;
end $$;

reset role;

select count(*) as group_attempts
from public.player_action_attempts
where actor_id = 'b1000000-0000-4000-8000-000000000001'
  and action = 'create_group';

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.player_action_attempts
  where actor_id = 'b1000000-0000-4000-8000-000000000001'
    and action = 'create_group';
  if v_count <> 2 then
    raise exception 'create_group contou % vezes, esperado 2', v_count;
  end if;
end $$;

-- Completa 10 grupos e a 11ª chamada falha com a frase clara.
select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  n integer;
  v_msg text;
begin
  for n in 3..10 loop
    perform public.create_group(
      ('b1c00000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid,
      4,
      '',
      2
    );
  end loop;

  begin
    perform public.create_group(
      'b1c00000-0000-4000-8000-000000000011',
      4,
      '',
      2
    );
    raise exception 'o 11º grupo passou do limite';
  exception
    when sqlstate 'P0001' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'Você atingiu o limite de grupos desta hora. Tente de novo mais tarde.' then
        raise exception 'mensagem inesperada do limite de grupo: %', v_msg;
      end if;
  end;
end $$;

reset role;

update public.player_action_attempts
set attempted_at = pg_catalog.now() - interval '2 hours'
where actor_id = 'b1000000-0000-4000-8000-000000000001'
  and action = 'create_group';

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_id uuid;
begin
  v_id := public.create_group(
    'b1c00000-0000-4000-8000-000000000011',
    4,
    '',
    2
  );
  if v_id is null then
    raise exception 'depois da janela o grupo não voltou a nascer';
  end if;
end $$;

reset role;

-- Amizade: convite e username no mesmo pedido contam uma vez.
insert into public.friend_invites (code, owner_id)
values ('abcd1234ef56', 'b1000000-0000-4000-8000-000000000003');

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_id uuid;
  v_msg text;
  n integer;
begin
  v_id := public.request_friend_by_invite('abcd1234ef56');
  if v_id is null then
    raise exception 'pedido por convite falhou';
  end if;

  for n in 4..32 loop
    perform public.request_friend_by_username(
      'lim' || lpad(n::text, 2, '0')
    );
  end loop;

  begin
    perform public.request_friend_by_username('lim33');
    raise exception 'o 31º pedido de amizade passou do limite';
  exception
    when sqlstate 'P0001' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'Você atingiu o limite de pedidos de amizade desta hora. Tente de novo mais tarde.' then
        raise exception 'mensagem inesperada do limite de amizade: %', v_msg;
      end if;
  end;
end $$;

reset role;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.player_action_attempts
  where actor_id = 'b1000000-0000-4000-8000-000000000001'
    and action = 'friend_request';
  if v_count <> 30 then
    raise exception 'pedido de amizade contou %, esperado 30', v_count;
  end if;
end $$;

update public.player_action_attempts
set attempted_at = pg_catalog.now() - interval '2 hours'
where actor_id = 'b1000000-0000-4000-8000-000000000001'
  and action = 'friend_request';

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_id uuid;
begin
  v_id := public.request_friend_by_username('lim33');
  if v_id is null then
    raise exception 'depois da janela o pedido de amizade não voltou';
  end if;
end $$;

reset role;

-- Equipe: 10 passam, a 11ª falha, a janela libera.
insert into public.friendships (requester_id, addressee_id, status)
values (
  'b1000000-0000-4000-8000-000000000004',
  'b1000000-0000-4000-8000-000000000005',
  'accepted'
);

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000004', true);
set local role authenticated;

do $$
declare
  n integer;
  v_id uuid;
  v_msg text;
begin
  for n in 1..10 loop
    v_id := public.create_crew(
      'Turma ' || n,
      '',
      array['b1000000-0000-4000-8000-000000000005']::uuid[]
    );
    if v_id is null then
      raise exception 'uso normal de create_crew falhou';
    end if;
  end loop;

  begin
    perform public.create_crew(
      'Turma 11',
      '',
      array['b1000000-0000-4000-8000-000000000005']::uuid[]
    );
    raise exception 'a 11ª equipe passou do limite';
  exception
    when sqlstate 'P0001' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'Você atingiu o limite de equipes desta hora. Tente de novo mais tarde.' then
        raise exception 'mensagem inesperada do limite de equipe: %', v_msg;
      end if;
  end;
end $$;

reset role;

update public.player_action_attempts
set attempted_at = pg_catalog.now() - interval '2 hours'
where actor_id = 'b1000000-0000-4000-8000-000000000004'
  and action = 'create_crew';

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000004', true);
set local role authenticated;

do $$
declare
  v_id uuid;
begin
  v_id := public.create_crew(
    'Turma depois',
    '',
    array['b1000000-0000-4000-8000-000000000005']::uuid[]
  );
  if v_id is null then
    raise exception 'depois da janela a equipe não voltou a nascer';
  end if;
end $$;

reset role;

-- Indicação: tentativa inválida conta. A 11ª devolve rate_limited.
create temp table limite_codigo (code text);
grant select on limite_codigo to authenticated;
insert into limite_codigo (code)
select code
from public.referral_codes
where owner_user_id = 'b1000000-0000-4000-8000-000000000007';

do $$
begin
  if not exists (select 1 from limite_codigo where code is not null) then
    raise exception 'código de indicação do outro jogador ausente';
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000006', true);
set local role authenticated;

do $$
declare
  n integer;
  v_status text;
begin
  for n in 1..10 loop
    v_status := public.claim_referral_code('NAOEXISTE');
    if v_status <> 'invalid' then
      raise exception 'código inválido devolveu %', v_status;
    end if;
  end loop;

  v_status := public.claim_referral_code('NAOEXISTE');
  if v_status <> 'rate_limited' then
    raise exception 'a 11ª indicação devolveu %', v_status;
  end if;
end $$;

reset role;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.player_action_attempts
  where actor_id = 'b1000000-0000-4000-8000-000000000006'
    and action = 'referral_claim';
  if v_count <> 10 then
    raise exception 'indicação inválida contou %, esperado 10', v_count;
  end if;
end $$;

update public.player_action_attempts
set attempted_at = pg_catalog.now() - interval '2 hours'
where actor_id = 'b1000000-0000-4000-8000-000000000006'
  and action = 'referral_claim';

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000006', true);
set local role authenticated;

do $$
declare
  v_status text;
  v_code text;
begin
  select code into v_code from limite_codigo;
  v_status := public.claim_referral_code(v_code);
  if v_status <> 'ok' then
    raise exception 'depois da janela o código válido devolveu %', v_status;
  end if;
end $$;

reset role;

-- Turma com acompanhante: um grupo, uma tentativa.
insert into public.friendships (requester_id, addressee_id, status)
values (
  'b1000000-0000-4000-8000-000000000008',
  'b1000000-0000-4000-8000-000000000009',
  'accepted'
);

insert into public.crews (id, name, created_by)
values (
  'b1d00000-0000-4000-8000-000000000001',
  'Turma borda',
  'b1000000-0000-4000-8000-000000000008'
);

insert into public.crew_members (crew_id, user_id, status)
values
  ('b1d00000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000008', 'accepted'),
  ('b1d00000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000009', 'accepted');

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000008', true);
set local role authenticated;

do $$
declare
  v_id uuid;
begin
  v_id := public.create_group_with_party(
    'b1c00000-0000-4000-8000-000000000012',
    1,
    '',
    array['b1000000-0000-4000-8000-000000000009']::uuid[],
    2,
    '{"min_age": 18}'::jsonb
  );
  if v_id is null then
    raise exception 'create_group_with_party com filtro falhou';
  end if;
  if (select entry_min_age from public.groups where id = v_id) is distinct from 18 then
    raise exception 'filtro da turma não ficou no grupo';
  end if;
end $$;

reset role;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.player_action_attempts
  where actor_id = 'b1000000-0000-4000-8000-000000000008'
    and action = 'create_group';
  if v_count <> 1 then
    raise exception 'turma com filtro contou % vezes, esperado 1', v_count;
  end if;
end $$;

-- 60 Minutos: criar grupo continua copiando a janela de 6 h.
select set_config('request.jwt.claim.sub', '', true);
update public.venues
set pagbank_account_id = 'wal_teste_60'
where name = '60 Minutos Píer 21'
  and city_id = 'brasilia-df'
  and (pagbank_account_id is null or btrim(pagbank_account_id) = '');

insert into public.room_sessions (id, room_id, starts_at, availability)
select
  'b1c00000-0000-4000-8000-000000000099',
  room.id,
  '2038-06-01 18:00:00+00',
  'partner_grid'
from public.rooms room
join public.venues venue on venue.id = room.venue_id
where venue.name = '60 Minutos Píer 21'
  and venue.city_id = 'brasilia-df'
order by room.name
limit 1;

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000010', true);
set local role authenticated;

do $$
declare
  v_id uuid;
  v_window integer;
  v_capacity integer;
  v_min integer;
begin
  select room.capacity, room.minimum_players
    into v_capacity, v_min
  from public.room_sessions session
  join public.rooms room on room.id = session.room_id
  where session.id = 'b1c00000-0000-4000-8000-000000000099';

  v_id := public.create_group(
    'b1c00000-0000-4000-8000-000000000099',
    v_capacity,
    '',
    v_min
  );
  select cancel_window_minutes into v_window
  from public.groups
  where id = v_id;
  if v_window is distinct from 360 then
    raise exception 'grupo da 60 Minutos nasceu com janela %', v_window;
  end if;
end $$;

reset role;

rollback;
