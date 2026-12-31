-- Tentativa inválida de amizade e de indicação da casa também conta.
-- O app atual pede o status, então a falha não desfaz a tentativa.
-- supabase/migrations/20261228144651_20261228162000_friend_request_status.sql

\set ON_ERROR_STOP on

delete from public.player_action_attempts
where actor_id in (
  'b3000000-0000-4000-8000-000000000001',
  'b3000000-0000-4000-8000-000000000002',
  'b3000000-0000-4000-8000-000000000003'
);

insert into auth.users (id, email, raw_user_meta_data)
values
  ('b3000000-0000-4000-8000-000000000001', 'falha-um@example.com',
    '{"display_name":"Falha Um"}'),
  ('b3000000-0000-4000-8000-000000000002', 'falha-dois@example.com',
    '{"display_name":"Falha Dois"}'),
  ('b3000000-0000-4000-8000-000000000003', 'falha-tres@example.com',
    '{"display_name":"Falha Tres"}')
on conflict (id) do nothing;

update public.profiles
set username = 'falha_um'
where id = 'b3000000-0000-4000-8000-000000000001';

update public.profiles
set username = 'falha_dois'
where id = 'b3000000-0000-4000-8000-000000000002';

delete from public.friendships
where requester_id = 'b3000000-0000-4000-8000-000000000001'
  and addressee_id = 'b3000000-0000-4000-8000-000000000002';

insert into public.friendships (requester_id, addressee_id, status, blocked_by)
values (
  'b3000000-0000-4000-8000-000000000001',
  'b3000000-0000-4000-8000-000000000002',
  'blocked',
  'b3000000-0000-4000-8000-000000000002'
);

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'b3a00000-0000-4000-8000-000000000001',
  'b3000000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Falha Limite', 'Centro', 'Rua Falha', '12', '80020012',
  -25.43, -49.27, 5000, 'cnpj', '28130000000353', '41988883003', 'pending'
)
on conflict (id) do nothing;

begin;
select set_config('request.jwt.claim.sub', 'b3000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_status text;
  n integer;
begin
  v_status := public.request_friend_by_username('naoexiste_zz', true);
  if v_status <> 'user_not_found' then
    raise exception 'username inexistente devolveu %', v_status;
  end if;

  v_status := public.request_friend_by_username('falha_dois', true);
  if v_status <> 'user_not_found' then
    raise exception 'usuário bloqueado devolveu %', v_status;
  end if;

  v_status := public.request_friend_by_invite('conviteinexistente', true);
  if v_status <> 'invite_not_found' then
    raise exception 'convite inexistente devolveu %', v_status;
  end if;

  for n in 1..27 loop
    v_status := public.request_friend_by_username('naoexiste_zz', true);
    if v_status <> 'user_not_found' then
      raise exception 'falha repetida devolveu %', v_status;
    end if;
  end loop;

  v_status := public.request_friend_by_invite('outroinexistente', true);
  if v_status <> 'rate_limited' then
    raise exception 'a 31ª tentativa inválida devolveu %', v_status;
  end if;
end $$;

reset role;
commit;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.player_action_attempts
  where actor_id = 'b3000000-0000-4000-8000-000000000001'
    and action = 'friend_request';
  if v_count <> 30 then
    raise exception 'falha de amizade contou %, esperado 30', v_count;
  end if;
  if exists (select 1 from pg_extension where extname = 'dblink') then
    raise exception 'dblink continua instalado';
  end if;
  if to_regprocedure('private.persist_friend_attempt(uuid)') is not null then
    raise exception 'persist_friend_attempt continua no banco';
  end if;
end $$;

update public.player_action_attempts
set attempted_at = pg_catalog.now() - interval '2 hours'
where actor_id = 'b3000000-0000-4000-8000-000000000001'
  and action = 'friend_request';

begin;
select set_config('request.jwt.claim.sub', 'b3000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_status text;
begin
  v_status := public.request_friend_by_username('naoexiste_zz', true);
  if v_status <> 'user_not_found' then
    raise exception 'depois da janela o username inexistente devolveu %', v_status;
  end if;
end $$;

reset role;
commit;

begin;
select set_config('request.jwt.claim.sub', 'b3000000-0000-4000-8000-000000000003', true);
set local role authenticated;

do $$
declare
  n integer;
  v_status text;
begin
  v_status := public.claim_venue_referral(
    'b3a00000-0000-4000-8000-000000000001',
    'NAOEXISTE'
  );
  if v_status <> 'invalid' then
    raise exception 'indicação inválida da casa devolveu %', v_status;
  end if;

  for n in 1..9 loop
    v_status := public.claim_venue_referral(
      'b3a00000-0000-4000-8000-000000000001',
      'NAOEXISTE'
    );
    if v_status <> 'invalid' then
      raise exception 'indicação inválida da casa devolveu %', v_status;
    end if;
  end loop;

  v_status := public.claim_venue_referral(
    'b3a00000-0000-4000-8000-000000000001',
    'NAOEXISTE'
  );
  if v_status <> 'rate_limited' then
    raise exception 'a 11ª indicação da casa devolveu %', v_status;
  end if;
end $$;

reset role;
commit;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.player_action_attempts
  where actor_id = 'b3000000-0000-4000-8000-000000000003'
    and action = 'venue_referral_claim';
  if v_count <> 10 then
    raise exception 'indicação inválida da casa contou %, esperado 10', v_count;
  end if;
  if has_table_privilege('bot_readonly', 'public.player_action_attempts', 'select') then
    raise exception 'bot_readonly lê as tentativas';
  end if;
  if has_function_privilege(
    'authenticated',
    'private.friend_request_status(text)',
    'execute'
  ) or has_function_privilege(
    'bot_readonly',
    'private.friend_request_status(text)',
    'execute'
  ) then
    raise exception 'friend_request_status ficou executável';
  end if;
  if not has_function_privilege(
    'authenticated',
    'public.request_friend_by_username(text)',
    'execute'
  ) or not has_function_privilege(
    'authenticated',
    'public.request_friend_by_invite(text)',
    'execute'
  ) then
    raise exception 'a função antiga de amizade deixou de ser executável';
  end if;
end $$;

-- Cliente antigo: a função de um argumento ainda cria um pedido válido.
insert into auth.users (id, email, raw_user_meta_data)
values
  ('b3000000-0000-4000-8000-000000000004', 'legado-um@example.com',
    '{"display_name":"Legado Um"}'),
  ('b3000000-0000-4000-8000-000000000005', 'legado-dois@example.com',
    '{"display_name":"Legado Dois"}')
on conflict (id) do nothing;

update public.profiles
set username = 'legado_um'
where id = 'b3000000-0000-4000-8000-000000000004';

update public.profiles
set username = 'legado_dois'
where id = 'b3000000-0000-4000-8000-000000000005';

begin;
select set_config('request.jwt.claim.sub', 'b3000000-0000-4000-8000-000000000004', true);
set local role authenticated;

do $$
declare
  v_id uuid;
begin
  v_id := public.request_friend_by_username('legado_dois');
  if v_id is null then
    raise exception 'a função antiga não criou o pedido válido';
  end if;
end $$;

reset role;
commit;

do $$
begin
  if not exists (
    select 1
    from public.friendships
    where requester_id = 'b3000000-0000-4000-8000-000000000004'
      and addressee_id = 'b3000000-0000-4000-8000-000000000005'
      and status = 'pending'
  ) then
    raise exception 'o pedido válido da função antiga não ficou pendente';
  end if;
end $$;

update public.player_action_attempts
set attempted_at = pg_catalog.now() - interval '2 hours'
where actor_id = 'b3000000-0000-4000-8000-000000000003'
  and action = 'venue_referral_claim';

begin;
select set_config('request.jwt.claim.sub', 'b3000000-0000-4000-8000-000000000003', true);
set local role authenticated;

do $$
declare
  v_status text;
begin
  v_status := public.claim_venue_referral(
    'b3a00000-0000-4000-8000-000000000001',
    'NAOEXISTE'
  );
  if v_status <> 'invalid' then
    raise exception 'depois da janela a indicação da casa devolveu %', v_status;
  end if;
end $$;

reset role;
commit;
