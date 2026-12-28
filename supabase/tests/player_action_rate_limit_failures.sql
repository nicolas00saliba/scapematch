-- Tentativa inválida de amizade e de indicação da casa também conta.
-- supabase/migrations/20261228143000_friend_failed_attempt_persist.sql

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
  v_msg text;
  n integer;
begin
  begin
    perform public.request_friend_by_username('naoexiste_zz');
    raise exception 'username inexistente passou';
  exception
    when sqlstate 'P0002' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'user not found' then
        raise exception 'username inexistente mudou a mensagem: %', v_msg;
      end if;
  end;

  begin
    perform public.request_friend_by_username('falha_dois');
    raise exception 'usuário bloqueado passou';
  exception
    when sqlstate 'P0002' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'user not found' then
        raise exception 'bloqueio mudou a mensagem: %', v_msg;
      end if;
  end;

  begin
    perform public.request_friend_by_invite('conviteinexistente');
    raise exception 'convite inexistente passou';
  exception
    when sqlstate 'P0002' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'invite not found' then
        raise exception 'convite inexistente mudou a mensagem: %', v_msg;
      end if;
  end;

  for n in 1..27 loop
    begin
      perform public.request_friend_by_username('naoexiste_zz');
    exception
      when sqlstate 'P0002' then
        null;
    end;
  end loop;

  begin
    perform public.request_friend_by_invite('outroinexistente');
    raise exception 'a 31ª tentativa inválida passou do limite';
  exception
    when sqlstate 'P0001' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'Você atingiu o limite de pedidos de amizade desta hora. Tente de novo mais tarde.' then
        raise exception 'limite depois de falha mudou a mensagem: %', v_msg;
      end if;
  end;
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
  v_msg text;
begin
  begin
    perform public.request_friend_by_username('naoexiste_zz');
    raise exception 'depois da janela o username inexistente passou';
  exception
    when sqlstate 'P0002' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'user not found' then
        raise exception 'depois da janela a mensagem mudou: %', v_msg;
      end if;
  end;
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
  if has_function_privilege('authenticated', 'private.persist_friend_attempt(uuid)', 'execute')
    or has_function_privilege('bot_readonly', 'private.persist_friend_attempt(uuid)', 'execute')
  then
    raise exception 'persist_friend_attempt ficou executável';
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
