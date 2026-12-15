-- Agenda da casa. Não aplicado no remoto.
--
-- A casa continua no sistema que já usa. O EscapeMatch guarda os
-- intervalos ocupados e esconde da vitrine o horário que cruza um deles.
-- Reserva já feita não é cancelada. O feed iCal de saída não leva nome
-- de jogador. URL secreta e chave de API ficam numa tabela sem policy
-- para anon/authenticated; a Edge Function lê com a service role.
--
-- Fora do git, no Vault:
--   calendar_sync_url = https://<ref>.supabase.co/functions/v1/calendar-sync
--   calendar_sync_secret = o mesmo valor da env CALENDAR_SYNC_SECRET
-- O cron olha a cada 5 minutos. Cada sala espera o próprio intervalo
-- (padrão 15, entre 5 e 1440). O horizonte padrão é 90 dias. Dia inteiro
-- começa desligado. Dá para mudar na tabela calendar_sync_settings e
-- por sala, sem nova migration, menos o relógio do cron.

create table public.calendar_sync_settings (
  id integer primary key check (id = 1),
  default_interval_minutes integer not null default 15
    check (default_interval_minutes between 5 and 1440),
  default_horizon_days integer not null default 90
    check (default_horizon_days between 7 and 365),
  import_all_day boolean not null default false
);

insert into public.calendar_sync_settings (id)
values (1)
on conflict (id) do nothing;

comment on table public.calendar_sync_settings is
  'Padrões da sincronização. O cron em si continua de 5 em 5 minutos.';

create table public.calendar_connections (
  id uuid primary key default gen_random_uuid(),
  venue_id uuid not null references public.venues (id) on delete cascade,
  room_id uuid not null unique references public.rooms (id) on delete cascade,
  provider text not null check (
    provider in ('ical', 'google_calendar', 'elementar_firestore')
  ),
  public_config jsonb not null default '{}'::jsonb,
  sync_interval_minutes integer not null default 15
    check (sync_interval_minutes between 5 and 1440),
  import_all_day boolean not null default false,
  horizon_days integer not null default 90
    check (horizon_days between 7 and 365),
  enabled boolean not null default true,
  export_token_hash text unique,
  last_synced_at timestamptz,
  last_error text,
  created_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz not null default pg_catalog.now(),
  check (last_error is null or pg_catalog.char_length(last_error) <= 240)
);

comment on table public.calendar_connections is
  'Uma agenda externa por sala. O segredo não fica nesta tabela.';

create table public.calendar_connection_secrets (
  connection_id uuid primary key
    references public.calendar_connections (id) on delete cascade,
  secret text not null default '',
  updated_at timestamptz not null default pg_catalog.now(),
  check (pg_catalog.char_length(secret) <= 2000)
);

comment on table public.calendar_connection_secrets is
  'URL iCal secreta ou chave do Firebase. Sem policy de leitura para a casa: ela troca, não relê.';

create table public.calendar_busy_blocks (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null
    references public.calendar_connections (id) on delete cascade,
  room_id uuid not null references public.rooms (id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  external_uid text not null,
  check (ends_at > starts_at),
  check (pg_catalog.char_length(external_uid) between 1 and 400),
  unique (connection_id, external_uid)
);

comment on table public.calendar_busy_blocks is
  'Intervalos ocupados na agenda da casa. Sem título: o texto do evento pode ter nome de cliente. Fim exclusivo.';

create index calendar_busy_by_room
  on public.calendar_busy_blocks (room_id, starts_at);

alter table public.calendar_sync_settings enable row level security;
alter table public.calendar_connections enable row level security;
alter table public.calendar_connection_secrets enable row level security;
alter table public.calendar_busy_blocks enable row level security;

revoke all on public.calendar_sync_settings from public, anon, authenticated;
revoke all on public.calendar_connections from public, anon, authenticated;
revoke all on public.calendar_connection_secrets from public, anon, authenticated;
revoke all on public.calendar_busy_blocks from public, anon, authenticated;
grant select, insert, update, delete on public.calendar_connections to service_role;
grant select, insert, update, delete on public.calendar_connection_secrets to service_role;
grant select, insert, update, delete on public.calendar_busy_blocks to service_role;
grant select on public.calendar_sync_settings to service_role;

create or replace function private.venue_calendar_editor(p_venue_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_admin_aal2()
    or private.owns_venue(p_venue_id)
    or exists (
      select 1
      from public.venue_staff staff
      where staff.venue_id = p_venue_id
        and staff.user_id = (select auth.uid())
        and staff.status = 'accepted'
    );
$$;

comment on function private.venue_calendar_editor(uuid) is
  'Dono, equipe aceita ou admin aal2. Ligar a agenda não é saque.';

revoke all on function private.venue_calendar_editor(uuid) from public;
grant execute on function private.venue_calendar_editor(uuid)
  to authenticated, service_role;

create or replace function private.calendar_lock_room(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_room_id::text, 0)
  );
end;
$$;

revoke all on function private.calendar_lock_room(uuid)
  from public, anon, authenticated, service_role;

create or replace function private.session_blocked_by_calendar(
  p_room_id uuid,
  p_starts_at timestamptz
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.rooms room
    join public.calendar_busy_blocks block on block.room_id = room.id
    where room.id = p_room_id
      and block.starts_at < p_starts_at + make_interval(mins => room.duration_minutes)
      and block.ends_at > p_starts_at
  );
$$;

comment on function private.session_blocked_by_calendar(uuid, timestamptz) is
  'Cruza [início, início + duração da sala) com a agenda da casa. Encostar no fim não ocupa.';

revoke all on function private.session_blocked_by_calendar(uuid, timestamptz)
  from public;
grant execute on function private.session_blocked_by_calendar(uuid, timestamptz)
  to anon, authenticated, service_role;

create or replace function private.calendar_reject_session()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.calendar_lock_room(new.room_id);
  if private.session_blocked_by_calendar(new.room_id, new.starts_at) then
    raise exception 'Esse horário está ocupado na agenda da casa'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function private.calendar_reject_session()
  from public, anon, authenticated, service_role;

drop trigger if exists calendar_reject_busy_session on public.room_sessions;
create trigger calendar_reject_busy_session
  before insert or update of starts_at, room_id on public.room_sessions
  for each row execute function private.calendar_reject_session();

create or replace function private.calendar_reject_group()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.calendar_lock_room(new.room_id);
  if private.session_blocked_by_calendar(new.room_id, new.starts_at) then
    raise exception 'Esse horário está ocupado na agenda da casa'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function private.calendar_reject_group()
  from public, anon, authenticated, service_role;

drop trigger if exists calendar_reject_busy_group on public.groups;
create trigger calendar_reject_busy_group
  before insert on public.groups
  for each row execute function private.calendar_reject_group();

drop policy if exists room_sessions_select on public.room_sessions;
create policy room_sessions_select on public.room_sessions
  for select to anon, authenticated
  using (
    exists (
      select 1
      from public.rooms r
      where r.id = room_sessions.room_id
        and private.venue_is_visible(r.venue_id)
        and (
          room_sessions.cancelled_at is null
          or private.owns_venue(r.venue_id)
          or private.is_admin_aal2()
        )
        and (
          private.owns_venue(r.venue_id)
          or private.is_admin_aal2()
          or not private.session_blocked_by_calendar(
            room_sessions.room_id,
            room_sessions.starts_at
          )
        )
    )
  );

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
  return 'Este tipo de agenda não é lido automaticamente.';
end;
$$;

revoke all on function private.calendar_secret_error(text, text, jsonb)
  from public, anon, authenticated, service_role;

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

revoke all on function public.connect_room_calendar(uuid, text, text, integer, boolean, integer, jsonb)
  from public, anon;
grant execute on function public.connect_room_calendar(uuid, text, text, integer, boolean, integer, jsonb)
  to authenticated;

create or replace function public.rotate_calendar_export_token(p_connection_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
  v_token text;
  v_hash text;
begin
  select venue_id into v_venue
  from public.calendar_connections
  where id = p_connection_id;
  if v_venue is null or not private.venue_calendar_editor(v_venue) then
    raise exception 'Sem permissão' using errcode = 'P0001';
  end if;
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  v_hash := encode(extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), 'hex');
  update public.calendar_connections
    set export_token_hash = v_hash,
        updated_at = pg_catalog.now()
  where id = p_connection_id;
  return v_token;
end;
$$;

revoke all on function public.rotate_calendar_export_token(uuid) from public, anon;
grant execute on function public.rotate_calendar_export_token(uuid) to authenticated;

create or replace function public.disconnect_room_calendar(p_connection_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
begin
  select venue_id into v_venue
  from public.calendar_connections
  where id = p_connection_id;
  if v_venue is null or not private.venue_calendar_editor(v_venue) then
    raise exception 'Sem permissão' using errcode = 'P0001';
  end if;
  delete from public.calendar_connections where id = p_connection_id;
end;
$$;

revoke all on function public.disconnect_room_calendar(uuid) from public, anon;
grant execute on function public.disconnect_room_calendar(uuid) to authenticated;

create or replace function public.list_room_calendars(p_venue_id uuid)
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
  group_overlap_count integer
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
    )
  from public.calendar_connections connection
  left join public.calendar_connection_secrets secret
    on secret.connection_id = connection.id
  where connection.venue_id = p_venue_id
  order by connection.created_at;
end;
$$;

revoke all on function public.list_room_calendars(uuid) from public, anon;
grant execute on function public.list_room_calendars(uuid) to authenticated;

create or replace function public.calendar_busy_preview(p_room_id uuid)
returns table (starts_at timestamptz, ends_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
begin
  select room.venue_id into v_venue
  from public.rooms room
  where room.id = p_room_id;
  if v_venue is null or not private.venue_calendar_editor(v_venue) then
    raise exception 'Sem permissão' using errcode = 'P0001';
  end if;
  return query
  select block.starts_at, block.ends_at
  from public.calendar_busy_blocks block
  where block.room_id = p_room_id
    and block.ends_at > pg_catalog.now()
  order by block.starts_at
  limit 8;
end;
$$;

revoke all on function public.calendar_busy_preview(uuid) from public, anon;
grant execute on function public.calendar_busy_preview(uuid) to authenticated;

create or replace function public.calendar_connection_for_editor(p_connection_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_row public.calendar_connections%rowtype;
begin
  select * into v_row
  from public.calendar_connections
  where id = p_connection_id;
  if v_row.id is null or not private.venue_calendar_editor(v_row.venue_id) then
    return null;
  end if;
  return pg_catalog.jsonb_build_object(
    'id', v_row.id,
    'room_id', v_row.room_id,
    'provider', v_row.provider,
    'public_config', v_row.public_config,
    'import_all_day', v_row.import_all_day,
    'horizon_days', v_row.horizon_days
  );
end;
$$;

revoke all on function public.calendar_connection_for_editor(uuid) from public, anon;
grant execute on function public.calendar_connection_for_editor(uuid) to authenticated;

create or replace function public.replace_calendar_busy(
  p_connection_id uuid,
  p_blocks jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_room uuid;
begin
  select room_id into v_room
  from public.calendar_connections
  where id = p_connection_id;
  if v_room is null then
    raise exception 'Conexão não encontrada' using errcode = 'P0001';
  end if;
  perform private.calendar_lock_room(v_room);
  delete from public.calendar_busy_blocks where connection_id = p_connection_id;
  insert into public.calendar_busy_blocks (
    connection_id, room_id, starts_at, ends_at, external_uid
  )
  select
    p_connection_id,
    v_room,
    item.starts_at,
    item.ends_at,
    item.uid
  from (
    select distinct on (left(block->>'uid', 400))
      left(block->>'uid', 400) as uid,
      (block->>'starts_at')::timestamptz as starts_at,
      (block->>'ends_at')::timestamptz as ends_at
    from pg_catalog.jsonb_array_elements(coalesce(p_blocks, '[]'::jsonb)) block
    where coalesce(block->>'uid', '') <> ''
      and (block->>'ends_at')::timestamptz > (block->>'starts_at')::timestamptz
    order by left(block->>'uid', 400)
    limit 2000
  ) item;
  update public.calendar_connections
    set last_synced_at = pg_catalog.now(),
        last_error = null,
        updated_at = pg_catalog.now()
  where id = p_connection_id;
end;
$$;

revoke all on function public.replace_calendar_busy(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.replace_calendar_busy(uuid, jsonb) to service_role;

create or replace function public.mark_calendar_sync_error(
  p_connection_id uuid,
  p_error text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.calendar_connections
    set last_synced_at = pg_catalog.now(),
        last_error = left(
          pg_catalog.regexp_replace(coalesce(p_error, ''), '[[:cntrl:]]', '', 'g'),
          240
        ),
        updated_at = pg_catalog.now()
  where id = p_connection_id;
end;
$$;

revoke all on function public.mark_calendar_sync_error(uuid, text)
  from public, anon, authenticated;
grant execute on function public.mark_calendar_sync_error(uuid, text) to service_role;

create or replace function public.cron_vault_secret(p_name text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  if p_name is distinct from 'venue_withdrawals_secret'
    and p_name is distinct from 'ledger_reconcile_secret'
    and p_name is distinct from 'pagbank_signup_probe_secret'
    and p_name is distinct from 'calendar_sync_secret'
  then
    return null;
  end if;
  select pg_catalog.btrim(s.decrypted_secret) into v_secret
  from vault.decrypted_secrets s
  where s.name = p_name
  limit 1;
  if v_secret is null or v_secret = '' then
    return null;
  end if;
  return v_secret;
end;
$$;

revoke all on function public.cron_vault_secret(text)
  from public, anon, authenticated;
grant execute on function public.cron_vault_secret(text) to service_role;

create or replace function private.invoke_calendar_sync()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
  v_ok boolean;
begin
  select pg_catalog.btrim(s.decrypted_secret) into v_url
  from vault.decrypted_secrets s
  where s.name = 'calendar_sync_url'
  limit 1;
  select pg_catalog.btrim(s.decrypted_secret) into v_secret
  from vault.decrypted_secrets s
  where s.name = 'calendar_sync_secret'
  limit 1;
  if v_url is null or v_url = '' or v_secret is null or v_secret = '' then
    return;
  end if;
  v_ok := v_url ~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/calendar-sync$'
    or v_url ~ '^http://(127\.0\.0\.1|localhost|kong)(:[0-9]+)?/functions/v1/calendar-sync$';
  if not v_ok then
    return;
  end if;
  perform net.http_post(
    url := v_url,
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object(
      'Content-Type', 'application/json',
      'x-calendar-sync-secret', v_secret
    ),
    timeout_milliseconds := 90000
  );
end;
$$;

revoke all on function private.invoke_calendar_sync()
  from public, anon, authenticated, service_role;

do $cron$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron')
     and exists (select 1 from pg_available_extensions where name = 'pg_net')
  then
    create extension if not exists pg_cron;
    create extension if not exists pg_net;
    if exists (select 1 from cron.job where jobname = 'calendar-sync') then
      perform cron.unschedule('calendar-sync');
    end if;
    perform cron.schedule(
      'calendar-sync',
      '*/5 * * * *',
      'select private.invoke_calendar_sync()'
    );
  else
    raise notice 'pg_cron ou pg_net ausente; calendar-sync não foi agendado';
  end if;
end
$cron$;
