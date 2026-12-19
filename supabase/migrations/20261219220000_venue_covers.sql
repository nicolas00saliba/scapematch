-- Capa própria da casa. Sem esta coluna o app usava a foto da primeira
-- sala, e a Minos aparecia com o pôster de outra sala.
--
-- cover_image_path fica nulo até a casa ter capa. Aceita asset local
-- (`assets/...`) ou o objeto da própria casa no bucket `venue-covers`
-- (`<id>/cover.jpg`). O CHECK impede apontar para o arquivo de outra casa.
--
-- Aplicar no remoto antes (ou junto) da versão do app que lê a coluna.
-- O cliente ainda abre a casa se a coluna não existir: cai na capa
-- institucional, nunca na foto de sala.

alter table public.venues
  add column if not exists cover_image_path text;

alter table public.venues
  drop constraint if exists venues_cover_image_path_shape;

alter table public.venues
  add constraint venues_cover_image_path_shape check (
    cover_image_path is null
    or (
      cover_image_path ~ '^assets/[A-Za-z0-9._/-]+$'
      and cover_image_path not like '%..%'
      and char_length(cover_image_path) <= 200
    )
    or cover_image_path = id::text || '/cover.jpg'
  );

comment on column public.venues.cover_image_path is
  'Capa da casa: asset local assets/..., objeto venue-covers/<id>/cover.jpg, ou nulo. Nulo mostra a capa institucional, nunca foto de sala.';

grant select (cover_image_path) on table public.venues to anon, authenticated;

drop view if exists public.venues_vitrine;
create view public.venues_vitrine
with (security_invoker = true) as
select
  id,
  city_id,
  name,
  neighborhood,
  street_address,
  address_number,
  postal_code,
  latitude,
  longitude,
  category,
  badge,
  status,
  created_at,
  receives_payments,
  featured_rank,
  public.venue_finance_ready(id) as finance_ready,
  is_partner,
  logo_asset,
  logo_on_dark,
  cover_image_path
from public.venues;

revoke all on table public.venues_vitrine from public, anon, authenticated;
grant select on table public.venues_vitrine to anon, authenticated, service_role;

-- Backfill das 8 casas parceiras com as artes 16:9 aprovadas.
update public.venues
set cover_image_path = 'assets/images/venues/minos-cover.jpg'
where name = 'Minos Escape Room'
  and city_id = 'curitiba'
  and is_partner
  and cover_image_path is null;

update public.venues
set cover_image_path = 'assets/images/venues/ninja-cover.jpg'
where name = 'Ninja Escape Room'
  and city_id = 'curitiba'
  and is_partner
  and cover_image_path is null;

update public.venues
set cover_image_path = 'assets/images/venues/puzzle-cover.jpg'
where name = 'Puzzle Room Escape Game'
  and city_id = 'curitiba'
  and is_partner
  and cover_image_path is null;

update public.venues
set cover_image_path = 'assets/images/venues/synapse-cover.jpg'
where name = 'Synapse Escape Room'
  and city_id = 'arapoti-pr'
  and is_partner
  and cover_image_path is null;

update public.venues
set cover_image_path = 'assets/images/venues/elementar-cover.jpg'
where name = 'Elementar Escape Room'
  and city_id = 'santa-maria-rs'
  and is_partner
  and cover_image_path is null;

update public.venues
set cover_image_path = 'assets/images/venues/escapemaster-cover.jpg'
where name = 'Escape Master'
  and city_id in ('florianopolis-sc', 'santa-cruz-do-sul-rs')
  and is_partner
  and cover_image_path is null;

update public.venues
set cover_image_path = 'assets/images/venues/fabrica-cover.jpg'
where name = 'Fábrica Escape Room'
  and city_id = 'londrina-pr'
  and is_partner
  and cover_image_path is null;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'venue-covers',
  'venue-covers',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create or replace function private.venue_cover_object_allowed(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.venues v
    where v.id::text = split_part(object_name, '/', 1)
      and object_name = v.id::text || '/cover.jpg'
      and (
        (
          v.status = 'approved'
          and v.suspended_at is null
          and (not v.is_test or private.viewer_is_tester() or private.is_admin_aal2())
        )
        or v.owner_id = (select auth.uid())
        or private.is_admin_aal2()
      )
  );
$$;

revoke all on function private.venue_cover_object_allowed(text)
  from public, anon, authenticated;
grant execute on function private.venue_cover_object_allowed(text)
  to anon, authenticated, service_role;

drop policy if exists venue_covers_storage_read on storage.objects;
create policy venue_covers_storage_read on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'venue-covers'
    and private.venue_cover_object_allowed(name)
  );

drop policy if exists venue_covers_storage_insert on storage.objects;
create policy venue_covers_storage_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'venue-covers'
    and name = split_part(name, '/', 1) || '/cover.jpg'
    and exists (
      select 1 from public.venues v
      where v.id::text = split_part(name, '/', 1)
        and (
          v.owner_id = (select auth.uid())
          or private.is_admin_aal2()
        )
    )
  );

drop policy if exists venue_covers_storage_update on storage.objects;
create policy venue_covers_storage_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'venue-covers'
    and name = split_part(name, '/', 1) || '/cover.jpg'
    and exists (
      select 1 from public.venues v
      where v.id::text = split_part(name, '/', 1)
        and (
          v.owner_id = (select auth.uid())
          or private.is_admin_aal2()
        )
    )
  )
  with check (
    bucket_id = 'venue-covers'
    and name = split_part(name, '/', 1) || '/cover.jpg'
    and exists (
      select 1 from public.venues v
      where v.id::text = split_part(name, '/', 1)
        and (
          v.owner_id = (select auth.uid())
          or private.is_admin_aal2()
        )
    )
  );

drop policy if exists venue_covers_storage_delete on storage.objects;
create policy venue_covers_storage_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'venue-covers'
    and name = split_part(name, '/', 1) || '/cover.jpg'
    and exists (
      select 1 from public.venues v
      where v.id::text = split_part(name, '/', 1)
        and (
          v.owner_id = (select auth.uid())
          or private.is_admin_aal2()
        )
    )
  );
