-- Pedido público para uma casa do catálogo que ainda não é parceira.
-- Um por usuário. A contagem é pública. Quem pediu não sai da função.

create table public.catalog_play_requests (
  catalog_id uuid not null references public.venue_catalog (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default pg_catalog.now(),
  primary key (catalog_id, user_id)
);

comment on table public.catalog_play_requests is
  'Quem quer jogar numa casa que ainda não entrou. A leitura pública é só a contagem.';

alter table public.catalog_play_requests enable row level security;

revoke all on table public.catalog_play_requests
  from public, anon, authenticated, bot_readonly;

create index catalog_play_requests_catalog_idx
  on public.catalog_play_requests (catalog_id);

create or replace function public.list_unclaimed_catalog(p_city_id text)
returns table (
  id uuid,
  name text,
  city_name text,
  city_id text,
  address text,
  website text,
  instagram text,
  interest_count bigint,
  requested_by_me boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    catalog.id,
    catalog.name,
    catalog.city_name,
    catalog.city_id,
    catalog.address,
    catalog.website,
    catalog.instagram,
    (
      select count(*)
      from public.catalog_play_requests request
      where request.catalog_id = catalog.id
    ) as interest_count,
    exists (
      select 1
      from public.catalog_play_requests request
      where request.catalog_id = catalog.id
        and request.user_id = auth.uid()
    ) as requested_by_me
  from public.venue_catalog catalog
  where catalog.city_id = p_city_id
    and catalog.is_partner = false
    and not exists (
      select 1
      from public.venues venue
      where venue.id = catalog.venue_id
        and venue.is_partner
    )
  order by catalog.name;
$$;

revoke all on function public.list_unclaimed_catalog(text) from public;
grant execute on function public.list_unclaimed_catalog(text)
  to anon, authenticated, service_role;

create or replace function public.unclaimed_catalog_house(p_id uuid)
returns table (
  id uuid,
  name text,
  city_name text,
  city_id text,
  address text,
  website text,
  instagram text,
  interest_count bigint,
  requested_by_me boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    catalog.id,
    catalog.name,
    catalog.city_name,
    catalog.city_id,
    catalog.address,
    catalog.website,
    catalog.instagram,
    (
      select count(*)
      from public.catalog_play_requests request
      where request.catalog_id = catalog.id
    ),
    exists (
      select 1
      from public.catalog_play_requests request
      where request.catalog_id = catalog.id
        and request.user_id = auth.uid()
    )
  from public.venue_catalog catalog
  where catalog.id = p_id
    and catalog.is_partner = false
    and not exists (
      select 1
      from public.venues venue
      where venue.id = catalog.venue_id
        and venue.is_partner
    );
$$;

revoke all on function public.unclaimed_catalog_house(uuid) from public;
grant execute on function public.unclaimed_catalog_house(uuid)
  to anon, authenticated, service_role;

create or replace function public.request_catalog_play(p_catalog_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_count bigint;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1
    from public.venue_catalog catalog
    where catalog.id = p_catalog_id
      and catalog.is_partner = false
      and not exists (
        select 1
        from public.venues venue
        where venue.id = catalog.venue_id
          and venue.is_partner
      )
  ) then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  insert into public.catalog_play_requests (catalog_id, user_id)
  values (p_catalog_id, v_uid)
  on conflict do nothing;
  select count(*) into v_count
  from public.catalog_play_requests request
  where request.catalog_id = p_catalog_id;
  return pg_catalog.jsonb_build_object(
    'interest_count', v_count,
    'requested_by_me', true
  );
end;
$$;

revoke all on function public.request_catalog_play(uuid) from public;
grant execute on function public.request_catalog_play(uuid)
  to authenticated, service_role;

create or replace function public.admin_catalog_play_requests()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  return coalesce((
    select pg_catalog.jsonb_agg(row_to_json(s) order by s.interest_count desc, s.name)
    from (
      select
        catalog.id,
        catalog.name,
        catalog.city_name,
        count(request.user_id) as interest_count
      from public.catalog_play_requests request
      join public.venue_catalog catalog on catalog.id = request.catalog_id
      group by catalog.id, catalog.name, catalog.city_name
    ) s
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.admin_catalog_play_requests() from public;
grant execute on function public.admin_catalog_play_requests()
  to authenticated, service_role;
