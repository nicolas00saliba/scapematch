-- QR de check-in: token só do jogador, casa certa, idempotência,
-- estorno, sessão futura, foto e tempo.

\set ON_ERROR_STOP on

do $$
begin
  if has_table_privilege('anon', 'public.checkin_passes', 'select')
    or has_table_privilege('authenticated', 'public.checkin_passes', 'select')
    or has_table_privilege('authenticated', 'public.checkin_passes', 'insert')
    or has_table_privilege('anon', 'public.session_recaps', 'select')
    or has_table_privilege('authenticated', 'public.session_recaps', 'select')
    or has_table_privilege('authenticated', 'public.checkin_redeem_attempts', 'select')
    or has_function_privilege('anon', 'public.my_checkin_pass(uuid)', 'execute')
    or has_function_privilege('anon', 'public.redeem_checkin_code(text)', 'execute')
    or has_function_privilege('anon', 'public.record_session_recap(uuid,integer,boolean)', 'execute')
    or has_function_privilege('anon', 'public.attach_session_photo(uuid)', 'execute')
    or has_function_privilege('anon', 'public.clear_session_photo(uuid)', 'execute')
    or not has_function_privilege('authenticated', 'public.my_checkin_pass(uuid)', 'execute')
    or not has_function_privilege('authenticated', 'public.redeem_checkin_code(text)', 'execute')
    or not has_function_privilege('authenticated', 'public.record_session_recap(uuid,integer,boolean)', 'execute')
    or not has_function_privilege('authenticated', 'public.clear_session_photo(uuid)', 'execute')
    or has_function_privilege('authenticated', 'private.issue_checkin_pass(public.groups,uuid)', 'execute')
    or has_function_privilege('authenticated', 'private.apply_session_checkin(uuid,uuid,boolean)', 'execute')
  then
    raise exception 'privilegio do check-in saiu do combinado';
  end if;
  if exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where p.prosecdef
      and not ('search_path=""' = any (coalesce(p.proconfig, array[]::text[])))
      and (
        (n.nspname = 'public' and p.proname in (
          'my_checkin_pass', 'redeem_checkin_code', 'record_session_recap',
          'attach_session_photo', 'clear_session_photo', 'house_session_recap',
          'confirm_session_attendance'
        ))
        or (n.nspname = 'private' and p.proname in (
          'checkin_is_house', 'issue_checkin_pass', 'checkin_seat_paid',
          'session_photo_access', 'checkin_require_recap_group',
          'apply_session_checkin'
        ))
      )
  ) then
    raise exception 'funcao de check-in sem security definer ou search_path vazio';
  end if;
end $$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('c9010001-0000-4000-8000-000000000001', 'ck-jogador@example.com', '{"display_name":"Ana Checkin"}'),
  ('c9010001-0000-4000-8000-000000000002', 'ck-casa@example.com', '{"display_name":"Casa Checkin"}'),
  ('c9010001-0000-4000-8000-000000000003', 'ck-outra@example.com', '{"display_name":"Outra Casa"}'),
  ('c9010001-0000-4000-8000-000000000004', 'ck-equipe@example.com', '{"display_name":"Equipe"}'),
  ('c9010001-0000-4000-8000-000000000005', 'ck-pendente@example.com', '{"display_name":"Pendente"}'),
  ('c9010001-0000-4000-8000-000000000007', 'ck-colega@example.com', '{"display_name":"Bia Checkin"}');

insert into public.profiles (id, display_name) values
  ('c9010001-0000-4000-8000-000000000001', 'Ana Checkin'),
  ('c9010001-0000-4000-8000-000000000007', 'Bia Checkin')
on conflict (id) do update
set display_name = excluded.display_name;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values
  (
    'c9110001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000002',
    'curitiba', 'Casa do Check-in', 'Centro', 'Rua do QR', '18',
    '80010000', -25.43, -49.27, 5000, 'cnpj', '19110000001811', '41910001811',
    'approved'
  ),
  (
    'c9110001-0000-4000-8000-000000000002',
    'c9010001-0000-4000-8000-000000000003',
    'curitiba', 'Casa Vizinha', 'Batel', 'Rua Vizinha', '2',
    '80010000', -25.44, -49.28, 5000, 'cnpj', '19110000001812', '41910001812',
    'approved'
  );

insert into public.venue_staff (
  venue_id, user_id, role, status, accepted_at
) values
  (
    'c9110001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000004',
    'staff', 'accepted', pg_catalog.now()
  ),
  (
    'c9110001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000005',
    'staff', 'pending', null
  );

insert into public.rooms (
  id, venue_id, name, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values
  (
    'c9210001-0000-4000-8000-000000000001',
    'c9110001-0000-4000-8000-000000000001',
    'Sala do QR', 6, 2, 60, 'medium', 10000
  ),
  (
    'c9210001-0000-4000-8000-000000000002',
    'c9110001-0000-4000-8000-000000000002',
    'Sala Vizinha', 6, 2, 60, 'easy', 8000
  );

insert into public.groups (
  id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
  price_cents, created_by
) values
  (
    'c9310001-0000-4000-8000-000000000001', 'curitiba',
    'c9110001-0000-4000-8000-000000000001',
    'c9210001-0000-4000-8000-000000000001',
    pg_catalog.now() - interval '20 minutes', 4, 2, 10000,
    'c9010001-0000-4000-8000-000000000001'
  ),
  (
    'c9310001-0000-4000-8000-000000000002', 'curitiba',
    'c9110001-0000-4000-8000-000000000001',
    'c9210001-0000-4000-8000-000000000001',
    pg_catalog.now() - interval '2 days', 4, 2, 10000,
    'c9010001-0000-4000-8000-000000000001'
  ),
  (
    'c9310001-0000-4000-8000-000000000003', 'curitiba',
    'c9110001-0000-4000-8000-000000000001',
    'c9210001-0000-4000-8000-000000000001',
    pg_catalog.now() + interval '2 days', 4, 2, 10000,
    'c9010001-0000-4000-8000-000000000001'
  ),
  (
    'c9310001-0000-4000-8000-000000000004', 'curitiba',
    'c9110001-0000-4000-8000-000000000001',
    'c9210001-0000-4000-8000-000000000001',
    pg_catalog.now() - interval '3 days', 4, 2, 10000,
    'c9010001-0000-4000-8000-000000000001'
  ),
  (
    'c9310001-0000-4000-8000-000000000005', 'curitiba',
    'c9110001-0000-4000-8000-000000000002',
    'c9210001-0000-4000-8000-000000000002',
    pg_catalog.now() - interval '30 minutes', 4, 2, 8000,
    'c9010001-0000-4000-8000-000000000001'
  );

insert into public.group_members (
  group_id, user_id, display_name, payment_status, attendance
) values
  (
    'c9310001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000001',
    'Ana Checkin', 'paid', 'confirmed'
  ),
  (
    'c9310001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000007',
    'Bia Checkin', 'paid', 'confirmed'
  ),
  (
    'c9310001-0000-4000-8000-000000000002',
    'c9010001-0000-4000-8000-000000000001',
    'Ana Checkin', 'paid', 'confirmed'
  ),
  (
    'c9310001-0000-4000-8000-000000000003',
    'c9010001-0000-4000-8000-000000000001',
    'Ana Checkin', 'paid', 'confirmed'
  ),
  (
    'c9310001-0000-4000-8000-000000000004',
    'c9010001-0000-4000-8000-000000000001',
    'Ana Checkin', 'paid', 'confirmed'
  ),
  (
    'c9310001-0000-4000-8000-000000000005',
    'c9010001-0000-4000-8000-000000000001',
    'Ana Checkin', 'paid', 'confirmed'
  );

insert into public.payment_charges (
  id, group_id, user_id, venue_id, amount_cents, billing_type, status,
  commission_bps, idempotency_key, paid_at
) values
  (
    'c9410001-0000-4000-8000-000000000001',
    'c9310001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000001',
    'c9110001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 2500, 'ck-charge-ana', pg_catalog.now()
  ),
  (
    'c9410001-0000-4000-8000-000000000007',
    'c9310001-0000-4000-8000-000000000001',
    'c9010001-0000-4000-8000-000000000007',
    'c9110001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 2500, 'ck-charge-bia', pg_catalog.now()
  ),
  (
    'c9410001-0000-4000-8000-000000000002',
    'c9310001-0000-4000-8000-000000000002',
    'c9010001-0000-4000-8000-000000000001',
    'c9110001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 2500, 'ck-charge-futuro-antes', pg_catalog.now()
  ),
  (
    'c9410001-0000-4000-8000-000000000003',
    'c9310001-0000-4000-8000-000000000003',
    'c9010001-0000-4000-8000-000000000001',
    'c9110001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 2500, 'ck-charge-futuro', pg_catalog.now()
  ),
  (
    'c9410001-0000-4000-8000-000000000004',
    'c9310001-0000-4000-8000-000000000004',
    'c9010001-0000-4000-8000-000000000001',
    'c9110001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 2500, 'ck-charge-cancela', pg_catalog.now()
  ),
  (
    'c9410001-0000-4000-8000-000000000005',
    'c9310001-0000-4000-8000-000000000005',
    'c9010001-0000-4000-8000-000000000001',
    'c9110001-0000-4000-8000-000000000002',
    8000, 'PIX', 'paid', 2500, 'ck-charge-vizinha', pg_catalog.now()
  );

-- Grupo 2 fica não pago de propósito: a cobrança acima é do grupo errado.
update public.group_members
set payment_status = 'pending'
where group_id = 'c9310001-0000-4000-8000-000000000002';

update public.groups
set cancelled_at = pg_catalog.now(),
    cancel_reason = 'Casa cancelou'
where id = 'c9310001-0000-4000-8000-000000000004';

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000001', false);

do $$
declare
  v_pass jsonb;
  v_other jsonb;
begin
  v_pass := public.my_checkin_pass('c9310001-0000-4000-8000-000000000001');
  if v_pass ->> 'status' is distinct from 'ready'
    or v_pass ->> 'payload' is null
    or v_pass ->> 'short_code' is null
    or v_pass ->> 'checked_in' is distinct from 'false'
  then
    raise exception 'jogador sem QR: %', v_pass;
  end if;
  if v_pass ->> 'payload' !~ '^EM1\.[0-9a-f]{64}$' then
    raise exception 'payload do QR fora do formato: %', v_pass ->> 'payload';
  end if;
  v_other := public.my_checkin_pass('c9310001-0000-4000-8000-000000000005');
  if v_other ->> 'payload' is null then
    raise exception 'jogador da casa vizinha ficou sem o proprio QR';
  end if;
  if public.my_checkin_pass('c9310001-0000-4000-8000-000000000002') ->> 'status'
    is distinct from 'unpaid'
    or public.my_checkin_pass('c9310001-0000-4000-8000-000000000002') ? 'payload'
  then
    raise exception 'ingresso nao pago devolveu codigo';
  end if;
  if public.my_checkin_pass('c9310001-0000-4000-8000-000000000004') ->> 'status'
    is distinct from 'cancelled'
  then
    raise exception 'grupo cancelado ainda mostra o QR';
  end if;
  if public.my_checkin_pass('c9310001-0000-4000-8000-000000000003') ->> 'status'
    is distinct from 'ready'
  then
    raise exception 'o QR da sessao futura nao apareceu';
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000005', false);

do $$
declare
  v_pass jsonb;
begin
  v_pass := public.my_checkin_pass('c9310001-0000-4000-8000-000000000001');
  if v_pass ->> 'status' is distinct from 'not_member'
    or v_pass ? 'payload'
    or v_pass ? 'short_code'
  then
    raise exception 'estranho leu o token: %', v_pass;
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000003', false);

do $$
declare
  v_token text;
  v_result jsonb;
begin
  select token into v_token
  from public.checkin_passes
  where group_id = 'c9310001-0000-4000-8000-000000000001'
    and user_id = 'c9010001-0000-4000-8000-000000000001';
  v_result := public.redeem_checkin_code('EM1.' || v_token);
  if v_result ->> 'status' is distinct from 'wrong_house' then
    raise exception 'outra casa validou o QR: %', v_result;
  end if;
  if exists (
    select 1 from public.session_checkins
    where group_id = 'c9310001-0000-4000-8000-000000000001'
  ) then
    raise exception 'QR de outra casa gravou comparecimento';
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000002', false);

do $$
declare
  v_token text;
  v_short text;
  v_first jsonb;
  v_again jsonb;
  v_future jsonb;
  v_plays integer;
  v_flag boolean;
begin
  select passport_enabled into v_flag
  from public.referral_program_settings
  where id = 1;
  update public.referral_program_settings
  set passport_enabled = true
  where id = 1;
  select token, short_code into v_token, v_short
  from public.checkin_passes
  where group_id = 'c9310001-0000-4000-8000-000000000001'
    and user_id = 'c9010001-0000-4000-8000-000000000001';
  v_first := public.redeem_checkin_code('EM1.' || v_token);
  if v_first ->> 'status' is distinct from 'checked_in'
    or v_first ->> 'player_name' is distinct from 'Ana Checkin'
    or v_first ->> 'stamped' is distinct from 'true'
  then
    raise exception 'QR valido nao carimbou: %', v_first;
  end if;
  v_again := public.redeem_checkin_code(v_short);
  if v_again ->> 'status' is distinct from 'already' then
    raise exception 'segundo check-in nao foi idempotente: %', v_again;
  end if;
  select count(*) into v_plays
  from public.session_checkins
  where group_id = 'c9310001-0000-4000-8000-000000000001'
    and user_id = 'c9010001-0000-4000-8000-000000000001';
  if v_plays is distinct from 1 then
    raise exception 'comparecimento duplicou: %', v_plays;
  end if;
  if not exists (
    select 1 from public.passport_plays
    where payment_charge_id = 'c9410001-0000-4000-8000-000000000001'
      and reversed_at is null
  ) then
    raise exception 'passaporte nao carimbou o check-in pago';
  end if;

  select token, short_code into v_token, v_short
  from public.checkin_passes
  where group_id = 'c9310001-0000-4000-8000-000000000003'
    and user_id = 'c9010001-0000-4000-8000-000000000001';
  v_future := public.redeem_checkin_code(v_short);
  if v_future ->> 'status' is distinct from 'checked_in'
    or v_future ->> 'player_name' is distinct from 'Ana Checkin'
  then
    raise exception 'check-in antes da sessao nao entrou: %', v_future;
  end if;
  if (
    select count(*)
    from public.session_checkins
    where group_id = 'c9310001-0000-4000-8000-000000000003'
      and user_id = 'c9010001-0000-4000-8000-000000000001'
  ) is distinct from 1 then
    raise exception 'check-in antecipado nao gravou uma linha';
  end if;
  if exists (
    select 1 from public.passport_plays
    where payment_charge_id = 'c9410001-0000-4000-8000-000000000003'
      and reversed_at is null
  ) then
    raise exception 'carimbo entrou antes do horario da sessao';
  end if;
  v_future := public.redeem_checkin_code('EM1.' || v_token);
  if v_future ->> 'status' is distinct from 'already' then
    raise exception 'segundo QR antes da sessao nao foi idempotente: %', v_future;
  end if;
  begin
    perform public.confirm_session_attendance(
      'c9310001-0000-4000-8000-000000000003',
      'c9010001-0000-4000-8000-000000000001'
    );
    raise exception 'o botao manual confirmou antes da hora';
  exception
    when others then
      if sqlerrm <> 'session not started' then
        raise exception 'botao manual antes da hora: %', sqlerrm;
      end if;
  end;
  if public.redeem_checkin_code('ZZZZZZZZ') ->> 'status' is distinct from 'not_found' then
    raise exception 'codigo inexistente nao voltou not_found';
  end if;
  update public.referral_program_settings
  set passport_enabled = v_flag
  where id = 1;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000004', false);

do $$
declare
  v_short text;
  v_result jsonb;
begin
  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000007',
    true
  );
  perform public.my_checkin_pass('c9310001-0000-4000-8000-000000000001');
  select short_code into v_short
  from public.checkin_passes
  where user_id = 'c9010001-0000-4000-8000-000000000007';
  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000004',
    true
  );
  v_result := public.redeem_checkin_code(v_short);
  if v_result ->> 'status' is distinct from 'checked_in'
    or v_result ->> 'player_name' is distinct from 'Bia Checkin'
  then
    raise exception 'equipe aceita nao validou: %', v_result;
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000005', false);

do $$
declare
  v_short text;
  v_result jsonb;
begin
  select short_code into v_short
  from public.checkin_passes
  where user_id = 'c9010001-0000-4000-8000-000000000001'
    and group_id = 'c9310001-0000-4000-8000-000000000001';
  v_result := public.redeem_checkin_code(v_short);
  if v_result ->> 'status' is distinct from 'forbidden' then
    raise exception 'convite pendente validou: %', v_result;
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000002', false);

do $$
declare
  v_was boolean;
  v_saved jsonb;
  v_seen jsonb;
  v_photo jsonb;
  v_rank integer;
begin
  select enabled into v_was
  from public.room_time_settings
  where id = 1;
  update public.room_time_settings set enabled = false where id = 1;

  v_saved := public.record_session_recap(
    'c9310001-0000-4000-8000-000000000001',
    (45 * 60) + 22,
    true
  );
  if v_saved ->> 'status' is distinct from 'saved' then
    raise exception 'tempo nao gravou: %', v_saved;
  end if;
  if exists (
    select 1 from public.room_time_entries
    where group_id = 'c9310001-0000-4000-8000-000000000001'
  ) then
    raise exception 'ranking desligado ainda recebeu o tempo';
  end if;

  update public.room_time_settings set enabled = true where id = 1;
  v_saved := public.record_session_recap(
    'c9310001-0000-4000-8000-000000000001',
    (45 * 60) + 22,
    true
  );
  if v_saved ->> 'status' is distinct from 'saved' then
    raise exception 'tempo com ranking nao gravou: %', v_saved;
  end if;
  select count(*) into v_rank
  from public.room_time_entries
  where group_id = 'c9310001-0000-4000-8000-000000000001'
    and elapsed_seconds = (45 * 60) + 22
    and escaped
    and removed_at is null;
  if v_rank is distinct from 1 then
    raise exception 'ranking nao espelhou o resultado: %', v_rank;
  end if;
  update public.room_time_settings set enabled = v_was where id = 1;

  if public.record_session_recap(
    'c9310001-0000-4000-8000-000000000003',
    60,
    false
  ) ->> 'status' is distinct from 'session_not_started' then
    raise exception 'resultado antes da sessao entrou';
  end if;
  if public.record_session_recap(
    'c9310001-0000-4000-8000-000000000001',
    0,
    true
  ) ->> 'status' is distinct from 'invalid_time' then
    raise exception 'tempo zero entrou';
  end if;

  v_photo := public.attach_session_photo('c9310001-0000-4000-8000-000000000001');
  if v_photo ->> 'status' is distinct from 'saved'
    or v_photo ->> 'photo_path' is distinct from
      'c9110001-0000-4000-8000-000000000001/c9310001-0000-4000-8000-000000000001.jpg'
  then
    raise exception 'foto nao registrou: %', v_photo;
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000001',
    true
  );
  v_seen := public.my_checkin_pass('c9310001-0000-4000-8000-000000000001');
  if v_seen ->> 'checked_in' is distinct from 'true'
    or v_seen ->> 'elapsed_seconds' is distinct from '2722'
    or v_seen ->> 'escaped' is distinct from 'true'
    or v_seen ->> 'photo_path' is distinct from v_photo ->> 'photo_path'
  then
    raise exception 'jogador nao viu o resultado: %', v_seen;
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000002',
    true
  );
  if public.clear_session_photo('c9310001-0000-4000-8000-000000000001')
    ->> 'status' is distinct from 'saved'
  then
    raise exception 'a casa nao tirou a foto';
  end if;
  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000001',
    true
  );
  v_seen := public.my_checkin_pass('c9310001-0000-4000-8000-000000000001');
  if v_seen ? 'photo_path' and v_seen ->> 'photo_path' is not null then
    raise exception 'foto removida ainda aparece: %', v_seen;
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000003',
    true
  );
  begin
    perform public.record_session_recap(
      'c9310001-0000-4000-8000-000000000001',
      100,
      false
    );
    raise exception 'outra casa gravou resultado';
  exception
    when others then
      if sqlerrm <> 'not owner' then
        raise exception 'outra casa no resultado: %', sqlerrm;
      end if;
  end;
  begin
    perform public.house_session_recap(
      'c9310001-0000-4000-8000-000000000001'
    );
    raise exception 'outra casa leu o resultado';
  exception
    when others then
      if sqlerrm <> 'not owner' then
        raise exception 'outra casa leu resultado: %', sqlerrm;
      end if;
  end;
end $$;

update public.group_members
set refund_status = 'refunded',
    refund_reason = 'organizer_cancelled_event'
where group_id = 'c9310001-0000-4000-8000-000000000001'
  and user_id = 'c9010001-0000-4000-8000-000000000001';

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000002', false);

do $$
declare
  v_short text;
  v_result jsonb;
begin
  if not exists (
    select 1 from public.session_checkins
    where group_id = 'c9310001-0000-4000-8000-000000000001'
      and user_id = 'c9010001-0000-4000-8000-000000000001'
  ) then
    raise exception 'estorno apagou o comparecimento';
  end if;
  if exists (
    select 1 from public.passport_plays
    where payment_charge_id = 'c9410001-0000-4000-8000-000000000001'
      and reversed_at is null
  ) then
    raise exception 'estorno nao tirou o carimbo';
  end if;
  select short_code into v_short
  from public.checkin_passes
  where group_id = 'c9310001-0000-4000-8000-000000000001'
    and user_id = 'c9010001-0000-4000-8000-000000000001';
  v_result := public.redeem_checkin_code(v_short);
  if v_result ->> 'status' is distinct from 'refunded' then
    raise exception 'ingresso estornado ainda fez check-in: %', v_result;
  end if;
end $$;

do $$
declare
  v_i integer;
  v_result jsonb;
begin
  perform set_config(
    'request.jwt.claim.sub',
    'c9010001-0000-4000-8000-000000000005',
    true
  );
  for v_i in 1..30 loop
    perform public.redeem_checkin_code('AAAAAAAA');
  end loop;
  v_result := public.redeem_checkin_code('BBBBBBBB');
  if v_result ->> 'status' is distinct from 'rate_limited' then
    raise exception 'forca bruta do codigo curto nao parou: %', v_result;
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000002', false);
set role authenticated;

do $$
begin
  insert into storage.objects (bucket_id, name)
  values (
    'session-photos',
    'c9110001-0000-4000-8000-000000000001/c9310001-0000-4000-8000-000000000001.jpg'
  );
  begin
    insert into storage.objects (bucket_id, name)
    values (
      'session-photos',
      'c9110001-0000-4000-8000-000000000001/c9310001-0000-4000-8000-000000000005.jpg'
    );
    raise exception 'a casa gravou foto no grupo de outra casa';
  exception
    when insufficient_privilege or check_violation then
      null;
    when others then
      if sqlerrm !~ 'row-level security|policy|new row violates' then
        raise exception 'insert indevido da foto: %', sqlerrm;
      end if;
  end;
end $$;

set role postgres;
select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000007', false);
set role authenticated;

do $$
declare
  v_seen integer;
begin
  select count(*) into v_seen
  from storage.objects
  where bucket_id = 'session-photos'
    and name = 'c9110001-0000-4000-8000-000000000001/c9310001-0000-4000-8000-000000000001.jpg';
  if v_seen is distinct from 1 then
    raise exception 'jogador nao leu a foto da propria sessao: %', v_seen;
  end if;
end $$;

set role postgres;
select set_config('request.jwt.claim.sub', 'c9010001-0000-4000-8000-000000000005', false);
set role authenticated;

do $$
declare
  v_seen integer;
begin
  select count(*) into v_seen
  from storage.objects
  where bucket_id = 'session-photos';
  if v_seen is distinct from 0 then
    raise exception 'estranho listou a foto da sessao: %', v_seen;
  end if;
end $$;

reset role;
