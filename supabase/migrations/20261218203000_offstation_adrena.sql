-- Leitura da agenda Offstation (Adrena). Não aplicado no remoto.
--
-- A casa continua na Offstation. Este passo só lê a grade pública
-- (sem credencial) e não devolve reserva paga para lá.
-- public_config guarda fantasyName (o slug da URL, como
-- puzzle-room-curitiba) e pkAdventure (o código da sala).
-- O intervalo mínimo é 15 minutos: o firewall deles corta IP que
-- chama demais. Horário ocupado é blocked ou GC_marked.
-- Atividade nova fica em calendar_unmapped_activities para uma
-- pessoa revisar. A sincronização não cria sala.

do $provider$
declare
  v_name text;
begin
  select con.conname into v_name
  from pg_constraint con
  where con.conrelid = 'public.calendar_connections'::regclass
    and con.contype = 'c'
    and pg_catalog.pg_get_constraintdef(con.oid) like '%elementar_firestore%'
    and pg_catalog.pg_get_constraintdef(con.oid) not like '%offstation_adrena%';
  if v_name is null then
    raise exception 'constraint do provedor da agenda não encontrada';
  end if;
  execute format(
    'alter table public.calendar_connections drop constraint %I',
    v_name
  );
end
$provider$;

alter table public.calendar_connections
  add constraint calendar_connections_provider_check
  check (
    provider in (
      'ical',
      'google_calendar',
      'elementar_firestore',
      'offstation_adrena'
    )
  );

alter table public.calendar_connections
  add constraint calendar_connections_offstation_pace
  check (
    provider is distinct from 'offstation_adrena'
    or sync_interval_minutes >= 15
  );

comment on column public.calendar_connections.public_config is
  'Sem segredo. elementar_firestore: projectId e roomKey. offstation_adrena: fantasyName (slug) e pkAdventure.';

create table public.calendar_unmapped_activities (
  id uuid primary key default gen_random_uuid(),
  venue_id uuid not null references public.venues (id) on delete cascade,
  provider text not null check (provider = 'offstation_adrena'),
  fantasy_name text not null check (
    fantasy_name ~ '^[a-z0-9]+(-[a-z0-9]+)*$'
    and pg_catalog.char_length(fantasy_name) between 3 and 80
  ),
  external_id text not null check (external_id ~ '^[1-9][0-9]{0,9}$'),
  title text not null check (
    pg_catalog.char_length(title) between 1 and 80
  ),
  first_seen_at timestamptz not null default pg_catalog.now(),
  last_seen_at timestamptz not null default pg_catalog.now(),
  unique (venue_id, provider, external_id)
);

comment on table public.calendar_unmapped_activities is
  'Atividade da Offstation ainda sem sala no EscapeMatch. Não publica sozinha.';

alter table public.calendar_unmapped_activities enable row level security;

revoke all on public.calendar_unmapped_activities
  from public, anon, authenticated;
grant select, insert, update, delete
  on public.calendar_unmapped_activities to service_role;

-- O default privilege dá SELECT ao bot_readonly em tabela nova.
-- A fila de atividade sem sala não é leitura de auditoria.
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on table public.calendar_unmapped_activities from bot_readonly;
  end if;
end $$;

-- Regra de 19/12: session_recaps também sai da leitura do bot_readonly.
-- A migration do check-in revogou public, anon, authenticated e service_role.
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
     and to_regclass('public.session_recaps') is not null then
    revoke all on table public.session_recaps from bot_readonly;
  end if;
end $$;

create or replace function private.calendar_secret_error(
  p_provider text,
  p_secret text,
  p_config jsonb
)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_secret text := pg_catalog.btrim(coalesce(p_secret, ''));
begin
  if p_provider in ('ical', 'google_calendar') then
    if pg_catalog.char_length(v_secret) < 12
      or pg_catalog.char_length(v_secret) > 2000
      or v_secret !~ '^https://[A-Za-z0-9.-]+/'
      or v_secret ~ '[@[:space:]]'
      or v_secret ~* '^https://(localhost|127\.|10\.|0\.|192\.168\.|169\.254\.|172\.(1[6-9]|2[0-9]|3[0-1])\.)'
    then
      return 'Cole um endereço https da agenda.';
    end if;
    if p_provider = 'google_calendar'
      and v_secret !~ '^https://calendar\.google\.com/'
    then
      return 'No Google Agenda, copie o endereço secreto em formato iCal.';
    end if;
    if p_config <> '{}'::jsonb then
      return 'Essa agenda não usa configuração extra.';
    end if;
    return null;
  end if;
  if p_provider = 'elementar_firestore' then
    if coalesce(p_config->>'projectId', '') !~ '^[a-z][a-z0-9-]{4,58}[a-z0-9]$'
      or coalesce(p_config->>'roomKey', '') !~ '^[a-z0-9][a-z0-9_-]{0,78}$'
      or (select count(*) from pg_catalog.jsonb_object_keys(p_config)) <> 2
    then
      return 'Informe o projeto do Firebase e a chave da sala.';
    end if;
    if v_secret <> '' and (
      pg_catalog.char_length(v_secret) < 20
      or pg_catalog.char_length(v_secret) > 200
      or v_secret ~ '\s'
    ) then
      return 'A chave do Firebase não parece válida.';
    end if;
    return null;
  end if;
  if p_provider = 'offstation_adrena' then
    if coalesce(p_config->>'fantasyName', '') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
      or pg_catalog.char_length(coalesce(p_config->>'fantasyName', '')) < 3
      or pg_catalog.char_length(coalesce(p_config->>'fantasyName', '')) > 80
      or coalesce(p_config->>'pkAdventure', '') !~ '^[1-9][0-9]{0,9}$'
      or (select count(*) from pg_catalog.jsonb_object_keys(p_config)) <> 2
    then
      return 'Informe o nome da casa na Offstation e o código da sala.';
    end if;
    if v_secret <> '' then
      return 'A Offstation ainda não usa senha nesta ligação.';
    end if;
    return null;
  end if;
  return 'Este tipo de agenda não é lido automaticamente.';
end;
$$;

create or replace function public.connect_room_calendar(
  p_room_id uuid,
  p_provider text,
  p_secret text,
  p_sync_interval_minutes integer,
  p_import_all_day boolean,
  p_horizon_days integer,
  p_public_config jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
  v_id uuid;
  v_error text;
  v_interval integer;
  v_horizon integer;
  v_config jsonb := coalesce(p_public_config, '{}'::jsonb);
begin
  select room.venue_id into v_venue
  from public.rooms room
  where room.id = p_room_id;
  if v_venue is null then
    raise exception 'Sala não encontrada' using errcode = 'P0001';
  end if;
  if not private.venue_calendar_editor(v_venue) then
    raise exception 'Sem permissão' using errcode = 'P0001';
  end if;
  if p_sync_interval_minutes is null
    or p_sync_interval_minutes < 5
    or p_sync_interval_minutes > 1440
    or p_horizon_days is null
    or p_horizon_days < 7
    or p_horizon_days > 365
  then
    raise exception 'Escolha o intervalo e quantos dias olhar.'
      using errcode = 'P0001';
  end if;
  if p_provider = 'offstation_adrena' and p_sync_interval_minutes < 15 then
    raise exception 'A Offstation pede no mínimo 15 minutos entre buscas.'
      using errcode = 'P0001';
  end if;
  v_error := private.calendar_secret_error(p_provider, p_secret, v_config);
  if v_error is not null then
    raise exception '%', v_error using errcode = 'P0001';
  end if;
  v_interval := p_sync_interval_minutes;
  v_horizon := p_horizon_days;
  insert into public.calendar_connections (
    venue_id, room_id, provider, public_config,
    sync_interval_minutes, import_all_day, horizon_days,
    enabled, last_synced_at, last_error, updated_at
  )
  values (
    v_venue, p_room_id, p_provider, v_config,
    v_interval, coalesce(p_import_all_day, false), v_horizon,
    true, null, null, pg_catalog.now()
  )
  on conflict (room_id) do update
    set provider = excluded.provider,
        public_config = excluded.public_config,
        sync_interval_minutes = excluded.sync_interval_minutes,
        import_all_day = excluded.import_all_day,
        horizon_days = excluded.horizon_days,
        enabled = true,
        last_synced_at = null,
        last_error = null,
        updated_at = pg_catalog.now()
  returning id into v_id;
  insert into public.calendar_connection_secrets (connection_id, secret, updated_at)
  values (v_id, pg_catalog.btrim(coalesce(p_secret, '')), pg_catalog.now())
  on conflict (connection_id) do update
    set secret = excluded.secret,
        updated_at = pg_catalog.now();
  return v_id;
end;
$$;

drop function if exists public.list_room_calendars(uuid);

create function public.list_room_calendars(p_venue_id uuid)
returns table (
  id uuid,
  room_id uuid,
  provider text,
  enabled boolean,
  sync_interval_minutes integer,
  import_all_day boolean,
  horizon_days integer,
  last_synced_at timestamptz,
  last_error text,
  has_secret boolean,
  has_export boolean,
  busy_count integer,
  group_overlap_count integer,
  public_config jsonb
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.venue_calendar_editor(p_venue_id) then
    raise exception 'Sem permissão' using errcode = 'P0001';
  end if;
  return query
  select
    connection.id,
    connection.room_id,
    connection.provider,
    connection.enabled,
    connection.sync_interval_minutes,
    connection.import_all_day,
    connection.horizon_days,
    connection.last_synced_at,
    connection.last_error,
    coalesce(secret.secret, '') <> '',
    connection.export_token_hash is not null,
    (
      select count(*)::integer
      from public.calendar_busy_blocks block
      where block.connection_id = connection.id
        and block.ends_at > pg_catalog.now()
    ),
    (
      select count(*)::integer
      from public.groups grp
      join public.rooms room on room.id = grp.room_id
      where grp.room_id = connection.room_id
        and grp.cancelled_at is null
        and exists (
          select 1
          from public.calendar_busy_blocks block
          where block.room_id = grp.room_id
            and block.starts_at < grp.starts_at + make_interval(mins => room.duration_minutes)
            and block.ends_at > grp.starts_at
        )
    ),
    connection.public_config
  from public.calendar_connections connection
  left join public.calendar_connection_secrets secret
    on secret.connection_id = connection.id
  where connection.venue_id = p_venue_id
  order by connection.created_at;
end;
$$;

revoke all on function public.list_room_calendars(uuid) from public, anon;
grant execute on function public.list_room_calendars(uuid) to authenticated;

create or replace function public.sync_integrated_room_sessions(
  p_connection_id uuid,
  p_slots jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_room uuid;
  v_provider text;
  v_horizon integer;
  v_from timestamptz;
  v_until timestamptz;
  v_count integer;
  v_slot record;
  v_session public.room_sessions%rowtype;
  v_manual boolean;
  v_blocked boolean;
begin
  select connection.room_id, connection.provider, connection.horizon_days
    into v_room, v_provider, v_horizon
  from public.calendar_connections connection
  where connection.id = p_connection_id;
  if v_room is null then
    raise exception 'Conexão não encontrada' using errcode = 'P0001';
  end if;
  if v_provider is distinct from 'offstation_adrena' then
    raise exception 'Esta agenda não grava a grade da sala.'
      using errcode = 'P0001';
  end if;

  perform private.calendar_lock_room(v_room);
  v_from := pg_catalog.now() - interval '1 day';
  v_until := pg_catalog.now() + make_interval(days => v_horizon);

  select count(*) into v_count
  from (
    select raw.starts_at
    from (
      select (slot->>'starts_at')::timestamptz as starts_at
      from pg_catalog.jsonb_array_elements(coalesce(p_slots, '[]'::jsonb)) slot
      where coalesce(slot->>'starts_at', '') <> ''
    ) raw
    where raw.starts_at >= v_from
      and raw.starts_at <= v_until
    group by raw.starts_at
  ) distinct_slots;
  if v_count > 2000 then
    raise exception 'A grade passou do limite desta busca.'
      using errcode = 'P0001';
  end if;

  drop table if exists pg_temp.offstation_slots;
  create temporary table pg_temp.offstation_slots (
    starts_at timestamptz primary key,
    open boolean not null
  ) on commit drop;

  insert into pg_temp.offstation_slots (starts_at, open)
  select raw.starts_at, bool_and(raw.open)
  from (
    select
      (slot->>'starts_at')::timestamptz as starts_at,
      coalesce((slot->>'open')::boolean, false) as open
    from pg_catalog.jsonb_array_elements(coalesce(p_slots, '[]'::jsonb)) slot
    where coalesce(slot->>'starts_at', '') <> ''
  ) raw
  where raw.starts_at >= v_from
    and raw.starts_at <= v_until
  group by raw.starts_at;

  for v_slot in
    select slot.starts_at, slot.open
    from pg_temp.offstation_slots slot
    where slot.open
  loop
    select session.* into v_session
    from public.room_sessions session
    where session.room_id = v_room
      and session.starts_at = v_slot.starts_at
      and session.cancelled_at is null
    order by session.created_at
    limit 1;
    if found then
      continue;
    end if;

    select exists (
      select 1
      from public.room_sessions session
      where session.room_id = v_room
        and session.starts_at = v_slot.starts_at
        and session.availability <> 'integrated'
    ) into v_manual;
    if v_manual then
      continue;
    end if;

    select private.session_blocked_by_calendar(v_room, v_slot.starts_at)
      into v_blocked;
    if v_blocked then
      continue;
    end if;

    select session.* into v_session
    from public.room_sessions session
    where session.room_id = v_room
      and session.starts_at = v_slot.starts_at
      and session.availability = 'integrated'
      and session.cancelled_at is not null
    order by session.created_at desc
    limit 1;
    if found then
      update public.room_sessions
        set cancelled_at = null
      where id = v_session.id;
    else
      insert into public.room_sessions (room_id, starts_at, availability)
      values (v_room, v_slot.starts_at, 'integrated');
    end if;
  end loop;

  update public.room_sessions session
    set cancelled_at = pg_catalog.now()
  where session.room_id = v_room
    and session.availability = 'integrated'
    and session.cancelled_at is null
    and session.starts_at >= v_from
    and session.starts_at <= v_until
    and not exists (
      select 1
      from pg_temp.offstation_slots slot
      where slot.starts_at = session.starts_at
        and slot.open
    )
    and not exists (
      select 1
      from public.groups grp
      where grp.cancelled_at is null
        and (
          grp.session_id = session.id
          or (
            grp.room_id = session.room_id
            and grp.starts_at = session.starts_at
          )
        )
    );
end;
$$;

revoke all on function public.sync_integrated_room_sessions(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.sync_integrated_room_sessions(uuid, jsonb)
  to service_role;

comment on function public.sync_integrated_room_sessions(uuid, jsonb) is
  'Grade livre da Offstation vira sessão integrated. Não mexe em horário manual nem em sessão com grupo.';

create or replace function public.record_calendar_unmapped_activities(
  p_connection_id uuid,
  p_activities jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
  v_fantasy text;
  v_count integer;
begin
  select connection.venue_id, connection.public_config->>'fantasyName'
    into v_venue, v_fantasy
  from public.calendar_connections connection
  where connection.id = p_connection_id
    and connection.provider = 'offstation_adrena';
  if v_venue is null or v_fantasy is null then
    raise exception 'Conexão não encontrada' using errcode = 'P0001';
  end if;

  select count(*) into v_count
  from pg_catalog.jsonb_array_elements(coalesce(p_activities, '[]'::jsonb));
  if v_count > 200 then
    raise exception 'A lista de atividades passou do limite.'
      using errcode = 'P0001';
  end if;

  drop table if exists pg_temp.offstation_unmapped;
  create temporary table pg_temp.offstation_unmapped (
    external_id text primary key,
    title text not null
  ) on commit drop;

  insert into pg_temp.offstation_unmapped (external_id, title)
  select item.external_id, item.title
  from (
    select
      pg_catalog.btrim(coalesce(activity->>'external_id', '')) as external_id,
      pg_catalog.left(
        pg_catalog.btrim(
          pg_catalog.regexp_replace(
            coalesce(activity->>'title', ''),
            '[[:cntrl:]]',
            '',
            'g'
          )
        ),
        80
      ) as title
    from pg_catalog.jsonb_array_elements(coalesce(p_activities, '[]'::jsonb)) activity
  ) item
  where item.external_id ~ '^[1-9][0-9]{0,9}$'
    and pg_catalog.char_length(item.title) between 1 and 80
    and not exists (
      select 1
      from public.calendar_connections connection
      where connection.venue_id = v_venue
        and connection.provider = 'offstation_adrena'
        and connection.public_config->>'fantasyName' = v_fantasy
        and connection.public_config->>'pkAdventure' = item.external_id
    );

  delete from public.calendar_unmapped_activities pending
  where pending.venue_id = v_venue
    and pending.provider = 'offstation_adrena'
    and pending.fantasy_name = v_fantasy
    and not exists (
      select 1
      from pg_temp.offstation_unmapped incoming
      where incoming.external_id = pending.external_id
    );

  insert into public.calendar_unmapped_activities (
    venue_id, provider, fantasy_name, external_id, title
  )
  select v_venue, 'offstation_adrena', v_fantasy, incoming.external_id, incoming.title
  from pg_temp.offstation_unmapped incoming
  on conflict (venue_id, provider, external_id) do update
    set title = excluded.title,
        fantasy_name = excluded.fantasy_name,
        last_seen_at = pg_catalog.now();
end;
$$;

revoke all on function public.record_calendar_unmapped_activities(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.record_calendar_unmapped_activities(uuid, jsonb)
  to service_role;

comment on function public.record_calendar_unmapped_activities(uuid, jsonb) is
  'Registra atividade da Offstation sem sala. Não insere em rooms.';

create or replace function public.list_calendar_unmapped(p_venue_id uuid)
returns table (
  id uuid,
  fantasy_name text,
  external_id text,
  title text,
  first_seen_at timestamptz,
  last_seen_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.venue_calendar_editor(p_venue_id) then
    raise exception 'Sem permissão' using errcode = 'P0001';
  end if;
  return query
  select
    pending.id,
    pending.fantasy_name,
    pending.external_id,
    pending.title,
    pending.first_seen_at,
    pending.last_seen_at
  from public.calendar_unmapped_activities pending
  where pending.venue_id = p_venue_id
  order by pending.title;
end;
$$;

revoke all on function public.list_calendar_unmapped(uuid) from public, anon;
grant execute on function public.list_calendar_unmapped(uuid) to authenticated;

create or replace function public.admin_list_calendar_unmapped()
returns table (
  id uuid,
  venue_id uuid,
  venue_name text,
  fantasy_name text,
  external_id text,
  title text,
  first_seen_at timestamptz,
  last_seen_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  return query
  select
    pending.id,
    pending.venue_id,
    venue.name,
    pending.fantasy_name,
    pending.external_id,
    pending.title,
    pending.first_seen_at,
    pending.last_seen_at
  from public.calendar_unmapped_activities pending
  join public.venues venue on venue.id = pending.venue_id
  order by venue.name, pending.title;
end;
$$;

revoke all on function public.admin_list_calendar_unmapped() from public, anon;
grant execute on function public.admin_list_calendar_unmapped() to authenticated;
