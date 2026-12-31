-- 60 Minutos: 6 h antes, no limite e depois. Outra casa segue 2 h.
-- Casa pré-criada sem e-mail. Escape 60 e 60 Minutos Escape Rooms
-- de São Paulo não entram na regra.
-- supabase/migrations/20261228123000_sixty_minutes_cancel_6h.sql

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_pier uuid;
  v_park uuid;
  v_tagua uuid;
  v_ursula uuid;
  v_room uuid;
  v_other_venue uuid := 'c6a20000-0000-4000-8000-000000000001';
  v_other_room uuid := 'c6a30000-0000-4000-8000-000000000001';
  v_org uuid := 'c6a10000-0000-4000-8000-000000000001';
  v_player uuid := 'c6a10000-0000-4000-8000-000000000002';
  v_house uuid := 'c6a10000-0000-4000-8000-000000000003';
  v_claimant uuid := 'c6a10000-0000-4000-8000-000000000004';
  v_group uuid;
  v_member uuid;
  v_charge uuid;
  v_preview integer;
  v_status text;
  v_out record;
  v_window integer;
begin
  select id into v_pier from public.venues
  where name = '60 Minutos Píer 21' and city_id = 'brasilia-df';
  select id into v_park from public.venues
  where name = '60 Minutos ParkShopping' and city_id = 'brasilia-df';
  select id into v_tagua from public.venues
  where name = '60 Minutos Taguatinga' and city_id = 'brasilia-df';
  select id into v_ursula from public.venues
  where name = '60 Minutos Santa Úrsula' and city_id = 'ribeirao-preto-sp';
  if v_pier is null or v_park is null or v_tagua is null or v_ursula is null then
    raise exception 'unidades da 60 Minutos ausentes';
  end if;

  if exists (
    select 1 from public.venues
    where id in (v_pier, v_park, v_tagua, v_ursula)
      and (official_email is not null or claimed_at is not null)
  ) then
    raise exception 'pré-cadastro da 60 Minutos ganhou e-mail ou reivindicação';
  end if;

  if exists (
    select 1
    from public.rooms
    where venue_id in (v_pier, v_park, v_tagua, v_ursula)
      and cancel_window_minutes is distinct from 360
  ) then
    raise exception 'sala da 60 Minutos sem janela de 360 minutos';
  end if;

  if exists (
    select 1
    from public.venue_catalog
    where name in ('Escape 60', '60 Minutos Escape Rooms')
      and venue_id in (
        select venue_id from private.venue_cancel_window_rules
      )
  ) then
    raise exception 'Escape 60 ou 60 Minutos Escape Rooms entrou na regra';
  end if;

  if exists (
    select 1 from public.venues
    where name in ('Escape 60', '60 Minutos Escape Rooms')
      and id in (select venue_id from private.venue_cancel_window_rules)
  ) then
    raise exception 'casa homônima recebeu a janela de 6 h';
  end if;

  if has_table_privilege('bot_readonly', 'private.venue_cancel_window_rules', 'select') then
    raise exception 'bot_readonly lê a regra de janela';
  end if;

  -- Sala nova da unidade nasce com 6 h. Edição não devolve as 2 h.
  insert into public.rooms (
    venue_id, name, theme, capacity, minimum_players, duration_minutes,
    difficulty, price_cents, cancel_window_minutes
  ) values (
    v_pier, 'Sala nova da janela', 'teste', 6, 2, 60, 'medium', 8490, 120
  )
  returning id, cancel_window_minutes into v_room, v_window;
  if v_window is distinct from 360 then
    raise exception 'sala nova da 60 Minutos nasceu com %', v_window;
  end if;

  update public.rooms
  set name = 'Sala nova da janela editada', cancel_window_minutes = 120
  where id = v_room;
  if (select cancel_window_minutes from public.rooms where id = v_room) <> 360 then
    raise exception 'edição da sala restaurou as 2 h';
  end if;

  -- Reivindicação sem e-mail continua no Admin e não mexe na janela.
  insert into auth.users (id, email, raw_user_meta_data)
  values
    (v_org, 'janela-org@example.com', '{"display_name":"Org Janela"}'),
    (v_player, 'janela-jog@example.com', '{"display_name":"Jog Janela"}'),
    (v_house, 'janela-casa@example.com', '{"display_name":"Casa Janela"}'),
    (v_claimant, 'janela-dona@example.com', '{"display_name":"Dona Janela"}');

  update public.profiles
  set birth_date = date '1990-01-15',
      display_name = coalesce(nullif(display_name, ''), 'Janela')
  where id in (v_org, v_player, v_house, v_claimant);

  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.sub', v_claimant::text, true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);
  select * into v_out
  from public.adopt_precreated_venue(
    v_ursula,
    '60 Minutos Santa Úrsula',
    'ribeirao-preto-sp',
    'Higienópolis',
    'Shopping Santa Úrsula, 2º Piso',
    '',
    '14000000',
    '16999990000',
    '39053344705',
    1000,
    null
  );
  if v_out.outcome is distinct from 'admin' then
    raise exception 'casa sem e-mail deveria ir ao admin: %', v_out.outcome;
  end if;
  if exists (
    select 1 from public.rooms
    where venue_id = v_ursula and cancel_window_minutes is distinct from 360
  ) then
    raise exception 'reivindicação sem e-mail restaurou as 2 h';
  end if;

  -- Outra casa, padrão 2 h.
  insert into public.venues (
    id, owner_id, city_id, name, neighborhood, street_address, address_number,
    postal_code, latitude, longitude, income_value, document_kind,
    document_number, phone, status
  ) values (
    v_other_venue, v_house, 'curitiba', 'Casa Duas Horas', 'Centro',
    'Rua da Janela', '2', '80010002', -25.43, -49.27, 5000, 'cnpj',
    '19000000000992', '4130000992', 'approved'
  );
  insert into public.rooms (
    id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
    difficulty, price_cents
  ) values (
    v_other_room, v_other_venue, 'Sala Duas Horas', '', 6, 2, 60, 'medium', 10000
  );
  if (select cancel_window_minutes from public.rooms where id = v_other_room) <> 120 then
    raise exception 'outra casa perdeu o padrão de 120';
  end if;

  -- Sem conta de recebimento a 60 Minutos ainda não abre grupo.
  -- O insert direto, com jwt limpo, confere a janela copiada da sala.
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  )
  select
    'c6a40000-0000-4000-8000-000000000099',
    'brasilia-df', v_pier, v_room,
    pg_catalog.now() + interval '2 days',
    4, 2, 8490, room.cancel_window_minutes, v_org, pg_catalog.now()
  from public.rooms room
  where room.id = v_room;
  if (
    select cancel_window_minutes from public.groups
    where id = 'c6a40000-0000-4000-8000-000000000099'
  ) <> 360 then
    raise exception 'grupo novo da 60 Minutos não copiou 360';
  end if;

  -- 60 Minutos, mais de 6 h: reembolsa.
  v_group := 'c6a40000-0000-4000-8000-000000000001';
  v_member := 'c6a41000-0000-4000-8000-000000000001';
  v_charge := 'c6a50000-0000-4000-8000-000000000001';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'brasilia-df', v_pier, v_room,
    pg_catalog.clock_timestamp() + interval '7 hours',
    4, 2, 8490, 360, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values
    ('c6a41000-0000-4000-8000-000000000011', v_group, v_org, 'Org', true, 'paid'),
    (v_member, v_group, v_player, 'Jog', false, 'paid');
  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, charged_amount_cents,
    buyer_interest_cents, billing_type, status, provider, provider_ref,
    idempotency_key, wallet_id, commission_bps, paid_at, attempt_id
  ) values (
    v_charge, v_group, v_player, v_pier, 8490, 8490, 0, 'PIX', 'paid',
    'pagbank', 'CHAR_60_IN', 'idem-60-in', 'wal', 1000, now(),
    'c6a51000-0000-4000-8000-000000000001'
  );
  perform set_config('request.jwt.claim.sub', v_player::text, true);
  v_preview := public.preview_member_refund(v_group);
  if v_preview is null then
    raise exception '60 Minutos antes de 6 h não previu reembolso';
  end if;
  perform public.leave_group(v_group);
  select refund_status into v_status from public.group_members where id = v_member;
  if v_status is distinct from 'refund_pending' then
    raise exception '60 Minutos antes de 6 h não enfileirou: %', v_status;
  end if;

  -- No limite: 6 h e 2 s, para o relógio não cruzar o instante.
  v_group := 'c6a40000-0000-4000-8000-000000000002';
  v_member := 'c6a41000-0000-4000-8000-000000000002';
  v_charge := 'c6a50000-0000-4000-8000-000000000002';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'brasilia-df', v_park, (
      select id from public.rooms where venue_id = v_park order by name limit 1
    ),
    pg_catalog.clock_timestamp() + interval '6 hours' + interval '2 seconds',
    4, 2, 8490, 360, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values
    ('c6a41000-0000-4000-8000-000000000012', v_group, v_org, 'Org', true, 'paid'),
    (v_member, v_group, v_player, 'Jog', false, 'paid');
  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, charged_amount_cents,
    buyer_interest_cents, billing_type, status, provider, provider_ref,
    idempotency_key, wallet_id, commission_bps, paid_at, attempt_id
  ) values (
    v_charge, v_group, v_player, v_park, 8490, 8490, 0, 'PIX', 'paid',
    'pagbank', 'CHAR_60_LIM', 'idem-60-lim', 'wal', 1000, now(),
    'c6a51000-0000-4000-8000-000000000002'
  );
  perform set_config('request.jwt.claim.sub', v_player::text, true);
  if public.preview_member_refund(v_group) is null then
    raise exception '60 Minutos no limite de 6 h não previu reembolso';
  end if;
  perform public.leave_group(v_group);
  select refund_status into v_status from public.group_members where id = v_member;
  if v_status is distinct from 'refund_pending' then
    raise exception '60 Minutos no limite de 6 h não enfileirou: %', v_status;
  end if;

  -- Depois de 6 h: sem reembolso. Organizador também não exclui.
  v_group := 'c6a40000-0000-4000-8000-000000000003';
  v_member := 'c6a41000-0000-4000-8000-000000000003';
  v_charge := 'c6a50000-0000-4000-8000-000000000003';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'brasilia-df', v_tagua, (
      select id from public.rooms where venue_id = v_tagua order by name limit 1
    ),
    pg_catalog.clock_timestamp() + interval '5 hours',
    4, 2, 8490, 360, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values
    ('c6a41000-0000-4000-8000-000000000013', v_group, v_org, 'Org', true, 'paid'),
    (v_member, v_group, v_player, 'Jog', false, 'paid');
  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, charged_amount_cents,
    buyer_interest_cents, billing_type, status, provider, provider_ref,
    idempotency_key, wallet_id, commission_bps, paid_at, attempt_id
  ) values (
    v_charge, v_group, v_player, v_tagua, 8490, 8490, 0, 'PIX', 'paid',
    'pagbank', 'CHAR_60_LATE', 'idem-60-late', 'wal', 1000, now(),
    'c6a51000-0000-4000-8000-000000000003'
  );
  perform set_config('request.jwt.claim.sub', v_player::text, true);
  if public.preview_member_refund(v_group) is not null then
    raise exception '60 Minutos depois de 6 h ainda previu reembolso';
  end if;
  perform public.leave_group(v_group);
  select refund_status into v_status from public.group_members where id = v_member;
  if v_status is distinct from 'denied' then
    raise exception '60 Minutos depois de 6 h estornou: %', v_status;
  end if;
  perform set_config('request.jwt.claim.sub', v_org::text, true);
  begin
    perform public.delete_group(v_group);
    raise exception 'organizador excluiu a 60 Minutos com menos de 6 h';
  exception
    when sqlstate 'P0001' then
      if sqlerrm not like '%too close to delete%' then
        raise;
      end if;
  end;

  -- Organizador da 60 Minutos ainda exclui no limite.
  v_group := 'c6a40000-0000-4000-8000-000000000004';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'ribeirao-preto-sp', v_ursula, (
      select id from public.rooms where venue_id = v_ursula order by name limit 1
    ),
    pg_catalog.clock_timestamp() + interval '6 hours' + interval '2 seconds',
    4, 2, 8490, 360, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values (
    'c6a41000-0000-4000-8000-000000000014', v_group, v_org, 'Org', true, 'pending'
  );
  perform set_config('request.jwt.claim.sub', v_org::text, true);
  perform public.delete_group(v_group);
  if (select cancelled_at from public.groups where id = v_group) is null then
    raise exception 'organizador não excluiu a 60 Minutos no limite de 6 h';
  end if;

  -- Outra casa: 3 h ainda reembolsa; 90 min não.
  v_group := 'c6a40000-0000-4000-8000-000000000005';
  v_member := 'c6a41000-0000-4000-8000-000000000005';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'curitiba', v_other_venue, v_other_room,
    pg_catalog.clock_timestamp() + interval '3 hours',
    4, 2, 10000, 120, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values
    ('c6a41000-0000-4000-8000-000000000015', v_group, v_org, 'Org', true, 'paid'),
    (v_member, v_group, v_player, 'Jog', false, 'paid');
  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, charged_amount_cents,
    buyer_interest_cents, billing_type, status, provider, provider_ref,
    idempotency_key, wallet_id, commission_bps, paid_at, attempt_id
  ) values (
    'c6a50000-0000-4000-8000-000000000005', v_group, v_player, v_other_venue,
    10000, 10000, 0, 'PIX', 'paid', 'pagbank', 'CHAR_2H_IN', 'idem-2h-in',
    'wal', 1000, now(), 'c6a51000-0000-4000-8000-000000000005'
  );
  perform set_config('request.jwt.claim.sub', v_player::text, true);
  perform public.leave_group(v_group);
  select refund_status into v_status from public.group_members where id = v_member;
  if v_status is distinct from 'refund_pending' then
    raise exception 'outra casa com 3 h não reembolsou: %', v_status;
  end if;

  v_group := 'c6a40000-0000-4000-8000-000000000006';
  v_member := 'c6a41000-0000-4000-8000-000000000006';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'curitiba', v_other_venue, v_other_room,
    pg_catalog.clock_timestamp() + interval '90 minutes',
    4, 2, 10000, 120, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values
    ('c6a41000-0000-4000-8000-000000000016', v_group, v_org, 'Org', true, 'paid'),
    (v_member, v_group, v_player, 'Jog', false, 'paid');
  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, charged_amount_cents,
    buyer_interest_cents, billing_type, status, provider, provider_ref,
    idempotency_key, wallet_id, commission_bps, paid_at, attempt_id
  ) values (
    'c6a50000-0000-4000-8000-000000000006', v_group, v_player, v_other_venue,
    10000, 10000, 0, 'PIX', 'paid', 'pagbank', 'CHAR_2H_LATE', 'idem-2h-late',
    'wal', 1000, now(), 'c6a51000-0000-4000-8000-000000000006'
  );
  perform set_config('request.jwt.claim.sub', v_player::text, true);
  perform public.leave_group(v_group);
  select refund_status into v_status from public.group_members where id = v_member;
  if v_status is distinct from 'denied' then
    raise exception 'outra casa com 90 min reembolsou: %', v_status;
  end if;

  -- Casa continua cancelando com 3 h de antecedência, regra antiga de 2 h.
  v_group := 'c6a40000-0000-4000-8000-000000000007';
  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values (
    v_group, 'brasilia-df', v_pier, v_room,
    pg_catalog.clock_timestamp() + interval '3 hours',
    4, 2, 8490, 360, v_org, pg_catalog.now()
  );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values (
    'c6a41000-0000-4000-8000-000000000017', v_group, v_org, 'Org', true, 'pending'
  );
  perform set_config('request.jwt.claim.sub', private.catalog_owner_id()::text, true);
  -- A casa pré-criada ainda é do dono técnico. house_cancel_group exige o dono.
  perform public.house_cancel_group(v_group, 'teste janela');
  if (select cancelled_at from public.groups where id = v_group) is null then
    raise exception 'casa não cancelou a 60 Minutos com 3 h de antecedência';
  end if;
end $$;

rollback;
