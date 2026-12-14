create or replace function public.search_venue_catalog(p_query text)
returns table (
  id uuid,
  name text,
  city_name text,
  state_code text,
  city_id text,
  address text,
  website text,
  instagram text,
  is_partner boolean,
  venue_id uuid
)
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select public.normalize_venue_name(left(coalesce(p_query, ''), 80)) as norm,
      lower(extensions.unaccent(
        'extensions.unaccent'::regdictionary,
        left(coalesce(p_query, ''), 80)
      )) as raw
  )
  select
    catalog.id,
    catalog.name,
    catalog.city_name,
    catalog.state_code,
    catalog.city_id,
    catalog.address,
    catalog.website,
    catalog.instagram,
    catalog.is_partner,
    catalog.venue_id
  from public.venue_catalog catalog
  cross join q
  where char_length(q.raw) >= 2
    and (
      catalog.name_normalized like '%' || q.norm || '%'
      or catalog.city_normalized like '%' || q.raw || '%'
      or extensions.similarity(catalog.name_normalized, q.norm) >= 0.3
    )
  order by extensions.similarity(catalog.name_normalized, q.norm) desc,
    catalog.name
  limit 20;
$$;

revoke all on function public.search_venue_catalog(text) from public;
grant execute on function public.search_venue_catalog(text) to authenticated, service_role;

create or replace function public.suggest_catalog_matches(
  p_name text,
  p_city_id text
)
returns table (
  id uuid,
  name text,
  city_name text,
  state_code text,
  venue_id uuid,
  reason text
)
language sql
stable
security definer
set search_path = ''
as $$
  with city as (
    select cities.id, cities.state_code, cities.name
    from public.cities
    where cities.id = p_city_id
  )
  select
    catalog.id,
    catalog.name,
    catalog.city_name,
    catalog.state_code,
    catalog.venue_id,
    'nome parecido'::text
  from public.venue_catalog catalog
  join city on city.state_code = catalog.state_code
    and lower(extensions.unaccent('extensions.unaccent'::regdictionary, city.name))
      = lower(extensions.unaccent('extensions.unaccent'::regdictionary, catalog.city_name))
  where char_length(public.normalize_venue_name(p_name)) >= 3
    and (
      catalog.name_normalized = public.normalize_venue_name(p_name)
      or extensions.similarity(
        catalog.name_normalized,
        public.normalize_venue_name(p_name)
      ) >= 0.45
    );
$$;

revoke all on function public.suggest_catalog_matches(text, text) from public;
grant execute on function public.suggest_catalog_matches(text, text)
  to authenticated, service_role;
