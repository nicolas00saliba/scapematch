-- Offstation: intervalo mínimo, grade idempotente e atividade sem sala.
-- Não cria sala nova. Não mexe em horário manual nem em sessão com grupo.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'a1100000-0000-4000-8000-000000000001',
    'dono-offstation@example.com',
    '{"display_name":"Dono Offstation"}'
  ),
  (
    'a1100000-0000-4000-8000-000000000002',
    'outra-offstation@example.com',
    '{"display_name":"Outra Casa"}'
  ),
  (
    'a1100000-0000-4000-8000-000000000003',
    'jogador-offstation@example.com',
    '{"display_name":"Jogador Offstation"}'
  ),
  (
    'a1100000-0000-4000-8000-000000000004',
    'admin-offstation@example.com',
    '{"display_name":"Admin Offstation"}'
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, pagbank_account_id
) values (
  'a1100000-0000-4000-8000-000000000011',
  'a1100000-0000-4000-8000-000000000001',
  'curitiba',
  'Puzzle Room Teste',
  'Centro',
  'Rua da Grade',
  '9',
  '80010090',
  -25.43,
  -49.27,
  5000,
  'cnpj',
  '19000000000877',
  '41900001877',
  'approved',
  'wal_offstation_a'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values
  (
    'a1100000-0000-4000-8000-000000000021',
    'a1100000-0000-4000-8000-000000000011',
    'Operação Rússia',
    '',
    6,
    2,
    60,
    'medium',
    9000
  ),
  (
    'a1100000-0000-4000-8000-000000000022',
    'a1100000-0000-4000-8000-000000000011',
    'Sala Hacker',
    '',
    6,
    2,
    60,
    'medium',
    9000
  );

do $$
begin
  insert into public.calendar_connections (
    id, venue_id, room_id, provider, public_config, sync_interval_minutes
  ) values (
    'a1100000-0000-4000-8000-000000000031',
    'a1100000-0000-4000-8000-000000000011',
    'a1100000-0000-4000-8000-000000000021',
    'offstation_adrena',
    '{"fantasyName":"puzzle-room-curitiba","pkAdventure":"9"}'::jsonb,
    10
  );
  raise exception 'aceitou intervalo de 10 minutos';
exception
  when check_violation then
    null;
end $$;

insert into public.calendar_connections (
  id, venue_id, room_id, provider, public_config,
  sync_interval_minutes, horizon_days
) values (
  'a1100000-0000-4000-8000-000000000031',
  'a1100000-0000-4000-8000-000000000011',
  'a1100000-0000-4000-8000-000000000021',
  'offstation_adrena',
  '{"fantasyName":"puzzle-room-curitiba","pkAdventure":"9"}'::jsonb,
  15,
  30
);

do $$
begin
  update public.calendar_connections
    set sync_interval_minutes = 10
  where id = 'a1100000-0000-4000-8000-000000000031';
  raise exception 'baixou o intervalo para 10';
exception
  when check_violation then
    null;
end $$;

begin;
select set_config(
  'request.jwt.claim.sub',
  'a1100000-0000-4000-8000-000000000001',
  true
);
set local role authenticated;

do $$
begin
  perform public.connect_room_calendar(
    'a1100000-0000-4000-8000-000000000022',
    'offstation_adrena',
    '',
    10,
    false,
    30,
    '{"fantasyName":"puzzle-room-curitiba","pkAdventure":"61"}'::jsonb
  );
  raise exception 'a função aceitou 10 minutos';
exception
  when others then
    if sqlerrm <> 'A Offstation pede no mínimo 15 minutos entre buscas.' then
      raise;
    end if;
end $$;

do $$
begin
  perform public.connect_room_calendar(
    'a1100000-0000-4000-8000-000000000022',
    'offstation_adrena',
    'segredo',
    15,
    false,
    30,
    '{"fantasyName":"puzzle-room-curitiba","pkAdventure":"61"}'::jsonb
  );
  raise exception 'aceitou senha';
exception
  when others then
    if sqlerrm <> 'A Offstation ainda não usa senha nesta ligação.' then
      raise;
    end if;
end $$;

do $$
declare
  v_id uuid;
begin
  v_id := public.connect_room_calendar(
    'a1100000-0000-4000-8000-000000000022',
    'offstation_adrena',
    '',
    15,
    false,
    30,
    '{"fantasyName":"puzzle-room-curitiba","pkAdventure":"61"}'::jsonb
  );
  if v_id is null then
    raise exception 'não ligou a segunda sala';
  end if;
end $$;

rollback;

do $$
declare
  v_open timestamptz := date_trunc('minute', pg_catalog.now() + interval '2 days');
  v_manual timestamptz := date_trunc('minute', pg_catalog.now() + interval '3 days');
  v_removed timestamptz := date_trunc('minute', pg_catalog.now() + interval '4 days');
  v_grouped timestamptz := date_trunc('minute', pg_catalog.now() + interval '5 days');
  v_toggle timestamptz := date_trunc('minute', pg_catalog.now() + interval '6 days');
  v_slots jsonb;
  v_count integer;
  v_availability text;
  v_cancelled timestamptz;
  v_session uuid;
  v_rooms integer;
begin
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    v_manual,
    'partner_grid'
  );
  insert into public.room_sessions (
    room_id, starts_at, availability, cancelled_at
  ) values (
    'a1100000-0000-4000-8000-000000000021',
    v_removed,
    'partner_grid',
    pg_catalog.now()
  );

  v_slots := jsonb_build_array(
    jsonb_build_object('starts_at', v_open, 'open', true),
    jsonb_build_object('starts_at', v_manual, 'open', true),
    jsonb_build_object('starts_at', v_removed, 'open', true),
    jsonb_build_object('starts_at', v_grouped, 'open', true),
    jsonb_build_object('starts_at', v_toggle, 'open', true)
  );
  perform public.sync_integrated_room_sessions(
    'a1100000-0000-4000-8000-000000000031',
    v_slots
  );
  perform public.sync_integrated_room_sessions(
    'a1100000-0000-4000-8000-000000000031',
    v_slots
  );

  select count(*) into v_count
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_open
    and cancelled_at is null;
  if v_count <> 1 then
    raise exception 'duplicou o horário livre: %', v_count;
  end if;
  select availability into v_availability
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_open
    and cancelled_at is null;
  if v_availability <> 'integrated' then
    raise exception 'origem do horário livre: %', v_availability;
  end if;

  select count(*), max(availability) into v_count, v_availability
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_manual
    and cancelled_at is null;
  if v_count <> 1 or v_availability <> 'partner_grid' then
    raise exception 'sobrescreveu o horário manual % %', v_count, v_availability;
  end if;

  select count(*) into v_count
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_removed
    and availability = 'integrated';
  if v_count <> 0 then
    raise exception 'recriou horário que a casa já tinha tirado';
  end if;

  select id into v_session
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_grouped
    and cancelled_at is null;
  insert into public.groups (
    id, city_id, venue_id, room_id, session_id, starts_at,
    total_spots, minimum_spots, price_cents, created_by
  ) values (
    'a1100000-0000-4000-8000-000000000041',
    'curitiba',
    'a1100000-0000-4000-8000-000000000011',
    'a1100000-0000-4000-8000-000000000021',
    v_session,
    v_grouped,
    4,
    2,
    9000,
    'a1100000-0000-4000-8000-000000000003'
  );

  perform public.replace_calendar_busy(
    'a1100000-0000-4000-8000-000000000031',
    jsonb_build_array(jsonb_build_object(
      'uid', 'offstation:9:toggle',
      'starts_at', v_toggle,
      'ends_at', v_toggle + interval '60 minutes'
    ))
  );
  perform public.sync_integrated_room_sessions(
    'a1100000-0000-4000-8000-000000000031',
    jsonb_build_array(
      jsonb_build_object('starts_at', v_open, 'open', true),
      jsonb_build_object('starts_at', v_manual, 'open', true),
      jsonb_build_object('starts_at', v_grouped, 'open', false),
      jsonb_build_object('starts_at', v_toggle, 'open', false)
    )
  );

  select cancelled_at into v_cancelled
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_toggle
    and availability = 'integrated';
  if v_cancelled is null then
    raise exception 'horário ocupado continuou aberto';
  end if;
  select cancelled_at into v_cancelled
  from public.room_sessions
  where id = v_session;
  if v_cancelled is not null then
    raise exception 'cancelou sessão que já tem grupo';
  end if;
  if (
    select cancelled_at from public.groups
    where id = 'a1100000-0000-4000-8000-000000000041'
  ) is not null then
    raise exception 'cancelou o grupo';
  end if;

  perform public.replace_calendar_busy(
    'a1100000-0000-4000-8000-000000000031',
    '[]'::jsonb
  );
  perform public.sync_integrated_room_sessions(
    'a1100000-0000-4000-8000-000000000031',
    jsonb_build_array(
      jsonb_build_object('starts_at', v_open, 'open', true),
      jsonb_build_object('starts_at', v_toggle, 'open', true)
    )
  );
  select count(*) into v_count
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_toggle
    and availability = 'integrated';
  if v_count <> 1 then
    raise exception 'voltou livre criando outra linha: %', v_count;
  end if;
  select cancelled_at into v_cancelled
  from public.room_sessions
  where room_id = 'a1100000-0000-4000-8000-000000000021'
    and starts_at = v_toggle
    and availability = 'integrated';
  if v_cancelled is not null then
    raise exception 'não reabriu o horário que voltou a ficar livre';
  end if;

  select count(*) into v_rooms from public.rooms
  where venue_id = 'a1100000-0000-4000-8000-000000000011';
  perform public.record_calendar_unmapped_activities(
    'a1100000-0000-4000-8000-000000000031',
    jsonb_build_array(
      jsonb_build_object('external_id', '9', 'title', 'Sala Operação Rússia'),
      jsonb_build_object('external_id', '388', 'title', 'Desafio Puzzle Room')
    )
  );
  if (
    select count(*) from public.rooms
    where venue_id = 'a1100000-0000-4000-8000-000000000011'
  ) <> v_rooms then
    raise exception 'publicou sala nova';
  end if;
  if exists (
    select 1 from public.calendar_unmapped_activities
    where venue_id = 'a1100000-0000-4000-8000-000000000011'
      and external_id = '9'
  ) then
    raise exception 'marcou como nova uma sala já ligada';
  end if;
  if not exists (
    select 1 from public.calendar_unmapped_activities
    where venue_id = 'a1100000-0000-4000-8000-000000000011'
      and external_id = '388'
      and title = 'Desafio Puzzle Room'
  ) then
    raise exception 'não registrou a atividade nova';
  end if;

  perform public.record_calendar_unmapped_activities(
    'a1100000-0000-4000-8000-000000000031',
    '[]'::jsonb
  );
  if exists (
    select 1 from public.calendar_unmapped_activities
    where external_id = '388'
      and venue_id = 'a1100000-0000-4000-8000-000000000011'
  ) then
    raise exception 'a atividade sumiu da Offstation e continuou pendente';
  end if;
end $$;

begin;
set local role anon;
do $$
begin
  perform 1 from public.calendar_unmapped_activities;
  raise exception 'anon leu a fila';
exception
  when insufficient_privilege then
    null;
end $$;
rollback;

insert into public.admins (user_id)
values ('a1100000-0000-4000-8000-000000000004');

select public.record_calendar_unmapped_activities(
  'a1100000-0000-4000-8000-000000000031',
  jsonb_build_array(
    jsonb_build_object('external_id', '1130', 'title', 'Fort Escape')
  )
);

begin;
select set_config(
  'request.jwt.claim.sub',
  'a1100000-0000-4000-8000-000000000004',
  true
);
set local role authenticated;
do $$
begin
  perform public.admin_list_calendar_unmapped();
  raise exception 'admin sem o segundo fator leu a fila';
exception
  when insufficient_privilege then
    if sqlerrm <> 'mfa obrigatorio' then
      raise;
    end if;
end $$;
rollback;

begin;
select set_config(
  'request.jwt.claim.sub',
  'a1100000-0000-4000-8000-000000000004',
  true
);
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;
do $$
begin
  if not exists (
    select 1 from public.admin_list_calendar_unmapped()
    where external_id = '1130'
      and venue_name = 'Puzzle Room Teste'
  ) then
    raise exception 'admin não viu a atividade pendente';
  end if;
end $$;
rollback;

-- Pausar, trocar o provedor ou desligar não deixa horário integrated
-- futuro vendável. Manual e sessão com grupo ficam. Passado fica.

do $$
declare
  v_free uuid;
  v_manual uuid;
  v_held uuid;
  v_past uuid;
  v_held_at timestamptz := date_trunc('minute', pg_catalog.now() + interval '12 days');
begin
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    date_trunc('minute', pg_catalog.now() + interval '10 days'),
    'integrated'
  )
  returning id into v_free;
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    date_trunc('minute', pg_catalog.now() + interval '11 days'),
    'partner_grid'
  )
  returning id into v_manual;
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    v_held_at,
    'integrated'
  )
  returning id into v_held;
  insert into public.groups (
    id, city_id, venue_id, room_id, session_id, starts_at,
    total_spots, minimum_spots, price_cents, created_by
  ) values (
    'a1100000-0000-4000-8000-000000000042',
    'curitiba',
    'a1100000-0000-4000-8000-000000000011',
    'a1100000-0000-4000-8000-000000000021',
    v_held,
    v_held_at,
    4,
    2,
    9000,
    'a1100000-0000-4000-8000-000000000003'
  );
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    date_trunc('minute', pg_catalog.now() - interval '2 days'),
    'integrated'
  )
  returning id into v_past;

  update public.calendar_connections
    set last_synced_at = pg_catalog.now(),
        last_error = null
  where id = 'a1100000-0000-4000-8000-000000000031';
  if (
    select cancelled_at from public.room_sessions where id = v_free
  ) is not null then
    raise exception 'a busca cancelou o horário integrated';
  end if;

  update public.calendar_connections
    set enabled = false
  where id = 'a1100000-0000-4000-8000-000000000031';

  if (select cancelled_at from public.room_sessions where id = v_free) is null then
    raise exception 'pausar deixou o horário integrated vendável';
  end if;
  if (select cancelled_at from public.room_sessions where id = v_manual) is not null then
    raise exception 'pausar cancelou o horário manual';
  end if;
  if (select cancelled_at from public.room_sessions where id = v_held) is not null then
    raise exception 'pausar cancelou a sessão com grupo';
  end if;
  if (
    select cancelled_at from public.groups
    where id = 'a1100000-0000-4000-8000-000000000042'
  ) is not null then
    raise exception 'pausar cancelou o grupo';
  end if;
  if (select cancelled_at from public.room_sessions where id = v_past) is not null then
    raise exception 'pausar cancelou horário que já passou';
  end if;

  update public.calendar_connections
    set enabled = true
  where id = 'a1100000-0000-4000-8000-000000000031';
  perform set_config('offstation.manual_session', v_manual::text, false);
end $$;

do $$
declare
  v_free uuid;
begin
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    date_trunc('minute', pg_catalog.now() + interval '13 days'),
    'integrated'
  )
  returning id into v_free;
  perform set_config('offstation.free_after_pause', v_free::text, false);
end $$;

begin;
select set_config(
  'request.jwt.claim.sub',
  'a1100000-0000-4000-8000-000000000001',
  true
);
set local role authenticated;
select public.connect_room_calendar(
  'a1100000-0000-4000-8000-000000000021',
  'ical',
  'https://casa.example/agenda.ics',
  15,
  false,
  30,
  '{}'::jsonb
);
commit;

do $$
declare
  v_free uuid := current_setting('offstation.free_after_pause')::uuid;
  v_manual uuid;
begin
  if (select cancelled_at from public.room_sessions where id = v_free) is null then
    raise exception 'trocar o provedor deixou o horário integrated vendável';
  end if;
  v_manual := current_setting('offstation.manual_session')::uuid;
  if (
    select cancelled_at from public.room_sessions where id = v_manual
  ) is not null then
    raise exception 'trocar o provedor mexeu no horário manual';
  end if;
  if (
    select cancelled_at from public.room_sessions
    where id = (
      select session_id from public.groups
      where id = 'a1100000-0000-4000-8000-000000000042'
    )
  ) is not null then
    raise exception 'trocar o provedor cancelou a sessão com grupo';
  end if;
end $$;

update public.calendar_connections
  set provider = 'offstation_adrena',
      public_config = '{"fantasyName":"puzzle-room-curitiba","pkAdventure":"9"}'::jsonb,
      enabled = true,
      sync_interval_minutes = 15
where room_id = 'a1100000-0000-4000-8000-000000000021';

do $$
declare
  v_free uuid;
begin
  insert into public.room_sessions (room_id, starts_at, availability)
  values (
    'a1100000-0000-4000-8000-000000000021',
    date_trunc('minute', pg_catalog.now() + interval '14 days'),
    'integrated'
  )
  returning id into v_free;
  perform set_config('offstation.free_before_disconnect', v_free::text, false);
end $$;

begin;
select set_config(
  'request.jwt.claim.sub',
  'a1100000-0000-4000-8000-000000000001',
  true
);
set local role authenticated;
select public.disconnect_room_calendar(
  'a1100000-0000-4000-8000-000000000031'
);
commit;

do $$
declare
  v_free uuid := current_setting('offstation.free_before_disconnect')::uuid;
begin
  if exists (
    select 1 from public.calendar_connections
    where room_id = 'a1100000-0000-4000-8000-000000000021'
  ) then
    raise exception 'a agenda continuou ligada';
  end if;
  if (select cancelled_at from public.room_sessions where id = v_free) is null then
    raise exception 'desligar deixou o horário integrated vendável';
  end if;
  if (
    select cancelled_at from public.room_sessions
    where id = current_setting('offstation.manual_session')::uuid
  ) is not null then
    raise exception 'desligar cancelou o horário manual';
  end if;
  if (
    select cancelled_at from public.groups
    where id = 'a1100000-0000-4000-8000-000000000042'
  ) is not null then
    raise exception 'desligar cancelou o grupo';
  end if;
end $$;
