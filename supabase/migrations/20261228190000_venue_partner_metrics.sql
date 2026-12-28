-- Métricas da parceria por casa: eventos de analytics sem PII, chaves
-- de API somente leitura (só o hash) e RPCs agregadas para o painel.
-- Não aplicar no projeto remoto neste PR.
-- Não mexe em 20261217180000_passport_enabled.sql.

-- Eventos de visualização e clique. Sem user_id, e-mail, IP ou nome.
create table public.venue_analytics_events (
  id uuid primary key default gen_random_uuid(),
  venue_id uuid not null references public.venues (id) on delete cascade,
  room_id uuid references public.rooms (id) on delete set null,
  news_id uuid references public.news_items (id) on delete set null,
  event_type text not null,
  occurred_at timestamptz not null default pg_catalog.now(),
  constraint venue_analytics_events_type_ok check (
    event_type in (
      'venue_view',
      'room_view',
      'event_click',
      'promo_click',
      'booking_click'
    )
  )
);

comment on table public.venue_analytics_events is
  'Funil da casa: visualização, clique em Novidades e clique de reserva. Sem dado pessoal do jogador.';

create index venue_analytics_events_venue_time
  on public.venue_analytics_events (venue_id, occurred_at desc);

create index venue_analytics_events_venue_type_time
  on public.venue_analytics_events (venue_id, event_type, occurred_at desc);

alter table public.venue_analytics_events enable row level security;

revoke all on table public.venue_analytics_events
  from public, anon, authenticated, service_role, bot_readonly;

-- Tentativas de gravar evento. Corta abuso. Sem PII: só a chave do ator.
create table public.venue_analytics_attempts (
  actor_key text not null,
  attempted_at timestamptz not null default pg_catalog.now()
);

comment on table public.venue_analytics_attempts is
  'Janela de limite para gravar evento de analytics. Não guarda perfil do jogador.';

create index venue_analytics_attempts_actor_time
  on public.venue_analytics_attempts (actor_key, attempted_at desc);

alter table public.venue_analytics_attempts enable row level security;

revoke all on table public.venue_analytics_attempts
  from public, anon, authenticated, service_role, bot_readonly;

-- Chaves somente leitura. A chave em texto puro nunca entra nesta tabela.
create table public.venue_api_keys (
  id uuid primary key default gen_random_uuid(),
  venue_id uuid not null references public.venues (id) on delete cascade,
  key_hash text not null,
  key_prefix text not null,
  label text not null default 'Claude',
  created_at timestamptz not null default pg_catalog.now(),
  revoked_at timestamptz,
  last_used_at timestamptz,
  constraint venue_api_keys_hash_len check (char_length(key_hash) = 64),
  constraint venue_api_keys_prefix_len check (
    char_length(key_prefix) between 8 and 16
  ),
  constraint venue_api_keys_label_len check (
    char_length(btrim(label)) between 1 and 40
  ),
  constraint venue_api_keys_hash_unique unique (key_hash)
);

comment on table public.venue_api_keys is
  'Chave somente leitura da casa. Guarda só o SHA-256, o prefixo curto e o rótulo.';

create index venue_api_keys_venue
  on public.venue_api_keys (venue_id, created_at desc);

alter table public.venue_api_keys enable row level security;

revoke all on table public.venue_api_keys
  from public, anon, authenticated, service_role, bot_readonly;

create table public.venue_api_key_hits (
  key_id uuid not null references public.venue_api_keys (id) on delete cascade,
  hit_at timestamptz not null default pg_catalog.now()
);

comment on table public.venue_api_key_hits is
  'Uso recente da chave de métricas, para o limite por minuto.';

create index venue_api_key_hits_key_time
  on public.venue_api_key_hits (key_id, hit_at desc);

alter table public.venue_api_key_hits enable row level security;

revoke all on table public.venue_api_key_hits
  from public, anon, authenticated, service_role, bot_readonly;

create or replace function private.venue_api_key_hash(p_raw text)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.encode(
    extensions.digest(pg_catalog.convert_to(p_raw, 'UTF8'), 'sha256'),
    'hex'
  );
$$;

revoke all on function private.venue_api_key_hash(text)
  from public, anon, authenticated, bot_readonly;

create or replace function private.try_claim_venue_analytics(p_venue_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_key text;
  v_limit integer;
  v_recent integer;
begin
  if p_venue_id is null then
    return false;
  end if;

  if v_uid is null then
    v_key := 'anon:' || p_venue_id::text;
    v_limit := 80;
  else
    v_key := 'user:' || v_uid::text;
    v_limit := 40;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('venue_analytics_rate'),
    pg_catalog.hashtext(v_key)
  );

  delete from public.venue_analytics_attempts
  where actor_key = v_key
    and attempted_at <= pg_catalog.now() - interval '1 hour';

  select count(*)::integer into v_recent
  from public.venue_analytics_attempts
  where actor_key = v_key
    and attempted_at > pg_catalog.now() - interval '1 hour';

  if v_recent >= v_limit then
    return false;
  end if;

  insert into public.venue_analytics_attempts (actor_key)
  values (v_key);

  return true;
end;
$$;

revoke all on function private.try_claim_venue_analytics(uuid)
  from public, anon, authenticated, bot_readonly;

create or replace function private.venue_metrics_window(
  p_from date,
  p_to date,
  out start_at timestamptz,
  out end_at timestamptz
)
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'periodo invalido' using errcode = '22023';
  end if;
  if p_to - p_from > 366 then
    raise exception 'periodo longo demais' using errcode = '22023';
  end if;
  start_at := (p_from::timestamp at time zone 'America/Sao_Paulo');
  end_at := ((p_to + 1)::timestamp at time zone 'America/Sao_Paulo');
end;
$$;

revoke all on function private.venue_metrics_window(date, date)
  from public, anon, authenticated, bot_readonly;

create or replace function private.venue_metrics_payload(
  p_venue_id uuid,
  p_from date,
  p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_start timestamptz;
  v_end timestamptz;
  v_views integer := 0;
  v_room_views integer := 0;
  v_event_clicks integer := 0;
  v_promo_clicks integer := 0;
  v_booking_clicks integer := 0;
  v_groups integer := 0;
  v_confirmed integer := 0;
  v_checkins integer := 0;
  v_gross integer := 0;
  v_commission integer := 0;
  v_net integer := 0;
  v_published integer := 0;
begin
  select w.start_at, w.end_at
    into v_start, v_end
  from private.venue_metrics_window(p_from, p_to) as w;

  select
    count(*) filter (where event_type = 'venue_view'),
    count(*) filter (where event_type = 'room_view'),
    count(*) filter (where event_type = 'event_click'),
    count(*) filter (where event_type = 'promo_click'),
    count(*) filter (where event_type = 'booking_click')
  into v_views, v_room_views, v_event_clicks, v_promo_clicks, v_booking_clicks
  from public.venue_analytics_events
  where venue_id = p_venue_id
    and occurred_at >= v_start
    and occurred_at < v_end;

  select count(*)::integer into v_groups
  from public.groups
  where venue_id = p_venue_id
    and created_at >= v_start
    and created_at < v_end;

  select count(*)::integer into v_confirmed
  from public.group_members m
  join public.groups g on g.id = m.group_id
  where g.venue_id = p_venue_id
    and m.attendance = 'confirmed'
    and m.joined_at >= v_start
    and m.joined_at < v_end;

  select count(*)::integer into v_checkins
  from public.session_checkins
  where venue_id = p_venue_id
    and marked_at >= v_start
    and marked_at < v_end;

  select
    coalesce(sum(case
      when kind = 'house_net' and direction = 'credit' then amount_cents
      when kind = 'house_refund' and direction = 'debit' then -amount_cents
      else 0
    end), 0)::integer,
    coalesce(sum(case
      when kind = 'commission' and direction = 'credit' then amount_cents
      when kind = 'commission_refund' and direction = 'debit' then -amount_cents
      else 0
    end), 0)::integer
  into v_net, v_commission
  from public.ledger_entries
  where venue_id = p_venue_id
    and created_at >= v_start
    and created_at < v_end;

  v_gross := v_net + v_commission;

  select count(*)::integer into v_published
  from public.news_items
  where venue_id = p_venue_id
    and published_at >= v_start
    and published_at < v_end;

  return pg_catalog.jsonb_build_object(
    'venue_id', p_venue_id,
    'from', p_from,
    'to', p_to,
    'summary', pg_catalog.jsonb_build_object(
      'venue_views', v_views,
      'room_views', v_room_views,
      'event_clicks', v_event_clicks,
      'promo_clicks', v_promo_clicks,
      'news_clicks', v_event_clicks + v_promo_clicks,
      'booking_clicks', v_booking_clicks,
      'groups_created', v_groups,
      'confirmed_players', v_confirmed,
      'checkins', v_checkins,
      'published_contents', v_published,
      'gross_cents', v_gross,
      'commission_cents', v_commission,
      'net_cents', v_net,
      'conversion_view_to_booking', case
        when v_views = 0 then 0
        else pg_catalog.round((v_booking_clicks::numeric / v_views::numeric), 4)
      end,
      'conversion_booking_to_group', case
        when v_booking_clicks = 0 then 0
        else pg_catalog.round((v_groups::numeric / v_booking_clicks::numeric), 4)
      end,
      'conversion_group_to_checkin', case
        when v_groups = 0 then 0
        else pg_catalog.round((v_checkins::numeric / v_groups::numeric), 4)
      end
    ),
    'funnel', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('step', 'venue_views', 'count', v_views),
      pg_catalog.jsonb_build_object('step', 'room_views', 'count', v_room_views),
      pg_catalog.jsonb_build_object(
        'step', 'news_clicks',
        'count', v_event_clicks + v_promo_clicks
      ),
      pg_catalog.jsonb_build_object('step', 'booking_clicks', 'count', v_booking_clicks),
      pg_catalog.jsonb_build_object('step', 'groups_created', 'count', v_groups),
      pg_catalog.jsonb_build_object('step', 'confirmed_players', 'count', v_confirmed),
      pg_catalog.jsonb_build_object('step', 'checkins', 'count', v_checkins)
    ),
    'daily', coalesce((
      select pg_catalog.jsonb_agg(day_row order by day_row ->> 'day')
      from (
        select pg_catalog.jsonb_build_object(
          'day', d.day,
          'venue_views', coalesce(ev.venue_views, 0),
          'room_views', coalesce(ev.room_views, 0),
          'news_clicks', coalesce(ev.news_clicks, 0),
          'booking_clicks', coalesce(ev.booking_clicks, 0),
          'groups_created', coalesce(gr.groups_created, 0),
          'checkins', coalesce(ck.checkins, 0)
        ) as day_row
        from pg_catalog.generate_series(p_from, p_to, interval '1 day') as g(day_ts)
        cross join lateral (
          select (g.day_ts::date) as day
        ) d
        left join lateral (
          select
            count(*) filter (where e.event_type = 'venue_view') as venue_views,
            count(*) filter (where e.event_type = 'room_view') as room_views,
            count(*) filter (
              where e.event_type in ('event_click', 'promo_click')
            ) as news_clicks,
            count(*) filter (where e.event_type = 'booking_click') as booking_clicks
          from public.venue_analytics_events e
          where e.venue_id = p_venue_id
            and (e.occurred_at at time zone 'America/Sao_Paulo')::date = d.day
        ) ev on true
        left join lateral (
          select count(*)::integer as groups_created
          from public.groups gg
          where gg.venue_id = p_venue_id
            and (gg.created_at at time zone 'America/Sao_Paulo')::date = d.day
        ) gr on true
        left join lateral (
          select count(*)::integer as checkins
          from public.session_checkins sc
          where sc.venue_id = p_venue_id
            and (sc.marked_at at time zone 'America/Sao_Paulo')::date = d.day
        ) ck on true
      ) days
    ), '[]'::jsonb),
    'rooms', coalesce((
      select pg_catalog.jsonb_agg(room_row order by room_row ->> 'name')
      from (
        select pg_catalog.jsonb_build_object(
          'room_id', r.id,
          'name', r.name,
          'room_views', coalesce(rv.views, 0),
          'booking_clicks', coalesce(bc.clicks, 0),
          'groups_created', coalesce(gc.groups_created, 0),
          'checkins', coalesce(ck.checkins, 0),
          'conversion', case
            when coalesce(rv.views, 0) = 0 then 0
            else pg_catalog.round(
              (coalesce(gc.groups_created, 0)::numeric / rv.views::numeric),
              4
            )
          end
        ) as room_row
        from public.rooms r
        left join lateral (
          select count(*)::integer as views
          from public.venue_analytics_events e
          where e.venue_id = p_venue_id
            and e.room_id = r.id
            and e.event_type = 'room_view'
            and e.occurred_at >= v_start
            and e.occurred_at < v_end
        ) rv on true
        left join lateral (
          select count(*)::integer as clicks
          from public.venue_analytics_events e
          where e.venue_id = p_venue_id
            and e.room_id = r.id
            and e.event_type = 'booking_click'
            and e.occurred_at >= v_start
            and e.occurred_at < v_end
        ) bc on true
        left join lateral (
          select count(*)::integer as groups_created
          from public.groups g
          where g.venue_id = p_venue_id
            and g.room_id = r.id
            and g.created_at >= v_start
            and g.created_at < v_end
        ) gc on true
        left join lateral (
          select count(*)::integer as checkins
          from public.session_checkins sc
          where sc.venue_id = p_venue_id
            and sc.room_id = r.id
            and sc.marked_at >= v_start
            and sc.marked_at < v_end
        ) ck on true
        where r.venue_id = p_venue_id
      ) rooms
    ), '[]'::jsonb),
    'events', coalesce((
      select pg_catalog.jsonb_agg(event_row order by event_row ->> 'published_at' desc)
      from (
        select pg_catalog.jsonb_build_object(
          'news_id', n.id,
          'title', n.title,
          'category', n.category,
          'published_at', n.published_at,
          'clicks', coalesce(cl.clicks, 0),
          'conversion', case
            when v_views = 0 then 0
            else pg_catalog.round(
              (coalesce(cl.clicks, 0)::numeric / v_views::numeric),
              4
            )
          end
        ) as event_row
        from public.news_items n
        left join lateral (
          select count(*)::integer as clicks
          from public.venue_analytics_events e
          where e.venue_id = p_venue_id
            and e.news_id = n.id
            and e.event_type in ('event_click', 'promo_click')
            and e.occurred_at >= v_start
            and e.occurred_at < v_end
        ) cl on true
        where n.venue_id = p_venue_id
          and n.published_at >= v_start
          and n.published_at < v_end
      ) events
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function private.venue_metrics_payload(uuid, date, date)
  from public, anon, authenticated, bot_readonly;

create or replace function public.record_venue_analytics_event(
  p_venue_id uuid,
  p_event_type text,
  p_room_id uuid default null,
  p_news_id uuid default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_venue_id is null or p_event_type is null then
    return false;
  end if;
  if p_event_type not in (
    'venue_view', 'room_view', 'event_click', 'promo_click', 'booking_click'
  ) then
    return false;
  end if;
  if not exists (
    select 1 from public.venues v where v.id = p_venue_id
  ) then
    return false;
  end if;
  if p_room_id is not null and not exists (
    select 1 from public.rooms r
    where r.id = p_room_id and r.venue_id = p_venue_id
  ) then
    return false;
  end if;
  if p_news_id is not null and not exists (
    select 1 from public.news_items n
    where n.id = p_news_id and n.venue_id = p_venue_id
  ) then
    return false;
  end if;
  if not private.try_claim_venue_analytics(p_venue_id) then
    return false;
  end if;

  insert into public.venue_analytics_events (
    venue_id, room_id, news_id, event_type
  ) values (
    p_venue_id, p_room_id, p_news_id, p_event_type
  );
  return true;
end;
$$;

revoke all on function public.record_venue_analytics_event(uuid, text, uuid, uuid)
  from public, bot_readonly;
grant execute on function public.record_venue_analytics_event(uuid, text, uuid, uuid)
  to anon, authenticated, service_role;

create or replace function public.venue_partner_metrics(
  p_venue_id uuid,
  p_from date,
  p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'nao autenticado' using errcode = '42501';
  end if;
  if not private.owns_venue(p_venue_id) and not private.is_admin_aal2() then
    raise exception 'casa de outro dono' using errcode = '42501';
  end if;
  return private.venue_metrics_payload(p_venue_id, p_from, p_to);
end;
$$;

revoke all on function public.venue_partner_metrics(uuid, date, date)
  from public, anon, bot_readonly;
grant execute on function public.venue_partner_metrics(uuid, date, date)
  to authenticated, service_role;

create or replace function public.create_venue_api_key(
  p_venue_id uuid,
  p_label text default 'Claude'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_raw text;
  v_id uuid;
  v_prefix text;
  v_label text := pg_catalog.btrim(coalesce(p_label, 'Claude'));
  v_active integer;
begin
  if auth.uid() is null then
    raise exception 'nao autenticado' using errcode = '42501';
  end if;
  if not private.owns_venue(p_venue_id) then
    raise exception 'casa de outro dono' using errcode = '42501';
  end if;
  if v_label = '' then
    v_label := 'Claude';
  end if;
  if char_length(v_label) > 40 then
    raise exception 'rotulo longo' using errcode = '22023';
  end if;

  select count(*)::integer into v_active
  from public.venue_api_keys
  where venue_id = p_venue_id
    and revoked_at is null;
  if v_active >= 10 then
    raise exception 'limite de chaves' using errcode = '54000';
  end if;

  v_raw := 'emk_' || pg_catalog.encode(extensions.gen_random_bytes(24), 'hex');
  v_prefix := pg_catalog.substr(v_raw, 1, 12);

  insert into public.venue_api_keys (venue_id, key_hash, key_prefix, label)
  values (
    p_venue_id,
    private.venue_api_key_hash(v_raw),
    v_prefix,
    v_label
  )
  returning id into v_id;

  return pg_catalog.jsonb_build_object(
    'id', v_id,
    'api_key', v_raw,
    'key_prefix', v_prefix,
    'label', v_label
  );
end;
$$;

revoke all on function public.create_venue_api_key(uuid, text)
  from public, anon, bot_readonly;
grant execute on function public.create_venue_api_key(uuid, text)
  to authenticated, service_role;

create or replace function public.list_venue_api_keys(p_venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'nao autenticado' using errcode = '42501';
  end if;
  if not private.owns_venue(p_venue_id) then
    raise exception 'casa de outro dono' using errcode = '42501';
  end if;

  return coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', k.id,
      'key_prefix', k.key_prefix,
      'label', k.label,
      'created_at', k.created_at,
      'revoked_at', k.revoked_at,
      'last_used_at', k.last_used_at
    ) order by k.created_at desc)
    from public.venue_api_keys k
    where k.venue_id = p_venue_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.list_venue_api_keys(uuid)
  from public, anon, bot_readonly;
grant execute on function public.list_venue_api_keys(uuid)
  to authenticated, service_role;

create or replace function public.revoke_venue_api_key(
  p_venue_id uuid,
  p_key_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'nao autenticado' using errcode = '42501';
  end if;
  if not private.owns_venue(p_venue_id) then
    raise exception 'casa de outro dono' using errcode = '42501';
  end if;

  update public.venue_api_keys
  set revoked_at = pg_catalog.now()
  where id = p_key_id
    and venue_id = p_venue_id
    and revoked_at is null;

  return found;
end;
$$;

revoke all on function public.revoke_venue_api_key(uuid, uuid)
  from public, anon, bot_readonly;
grant execute on function public.revoke_venue_api_key(uuid, uuid)
  to authenticated, service_role;

create or replace function public.venue_metrics_for_api_key(
  p_key_hash text,
  p_from date,
  p_to date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_key public.venue_api_keys%rowtype;
  v_hits integer;
begin
  if p_key_hash is null or char_length(p_key_hash) <> 64 then
    raise exception 'chave invalida' using errcode = '42501';
  end if;

  select * into v_key
  from public.venue_api_keys
  where key_hash = p_key_hash;

  if not found or v_key.revoked_at is not null then
    raise exception 'chave invalida' using errcode = '42501';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('venue_api_key_rate'),
    pg_catalog.hashtext(v_key.id::text)
  );

  delete from public.venue_api_key_hits
  where key_id = v_key.id
    and hit_at <= pg_catalog.now() - interval '1 hour';

  select count(*)::integer into v_hits
  from public.venue_api_key_hits
  where key_id = v_key.id
    and hit_at > pg_catalog.now() - interval '1 minute';

  if v_hits >= 60 then
    raise exception 'limite da chave' using errcode = '54000';
  end if;

  insert into public.venue_api_key_hits (key_id) values (v_key.id);

  update public.venue_api_keys
  set last_used_at = pg_catalog.now()
  where id = v_key.id;

  return private.venue_metrics_payload(v_key.venue_id, p_from, p_to);
end;
$$;

revoke all on function public.venue_metrics_for_api_key(text, date, date)
  from public, anon, authenticated, bot_readonly;
grant execute on function public.venue_metrics_for_api_key(text, date, date)
  to service_role;
