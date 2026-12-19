-- Capa própria da casa. Sem esta coluna o app usava a foto da primeira
-- sala, e a Minos aparecia com o pôster de outra sala.
--
-- cover_image_path fica nulo até a casa ter capa. Aceita asset local
-- (`assets/...`) ou o objeto da própria casa no bucket `venue-covers`
-- (`<id>/cover.jpg`). O CHECK impede apontar para o arquivo de outra casa.
-- Parceiro não-admin só grava nulo, mantém o valor atual ou usa o
-- caminho próprio no Storage. Asset local de outra casa não entra.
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

-- Parceiro não-admin não aponta a capa para asset local, nem o de outra casa.
create or replace function private.venues_partner_lock()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or private.is_admin_aal2() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.is_partner := false;
    new.logo_asset := '';
    new.logo_on_dark := false;
    if new.cover_image_path is not null
      and new.cover_image_path is distinct from (new.id::text || '/cover.jpg')
    then
      raise exception 'invalid cover_image_path' using errcode = '22023';
    end if;
    return new;
  end if;
  new.is_partner := old.is_partner;
  new.logo_asset := old.logo_asset;
  new.logo_on_dark := old.logo_on_dark;
  if new.cover_image_path is not null
    and new.cover_image_path is distinct from old.cover_image_path
    and new.cover_image_path is distinct from (new.id::text || '/cover.jpg')
  then
    raise exception 'invalid cover_image_path' using errcode = '22023';
  end if;
  return new;
end;
$$;

revoke all on function private.venues_partner_lock()
  from public, anon, authenticated;

-- Adoção preserva a capa da ficha original, como já faz com a logo.
create or replace function private.venues_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if auth.uid() is not null
      and not private.is_admin_aal2()
      and current_setting('scapematch.catalog_venue', true) is distinct from 'on'
    then
      new.owner_id := auth.uid();
      new.status := 'pending';
      new.reviewed_by := null;
      new.reviewed_at := null;
      new.referred_by := null;
      new.pagbank_account_id := null;
      new.suspended_at := null;
      new.deactivated_at := null;
      new.deactivated_by := null;
      new.deactivated_prev_suspended_at := null;
      new.pagbank_token_venue_id := null;
      new.featured_rank := null;
      new.official_email := null;
      new.official_phone := null;
      new.claimed_at := pg_catalog.now();
      if new.invite_id is not null then
        select i.badge into new.badge
        from public.partner_invites i
        where i.id = new.invite_id and i.active;
        if not found then
          raise exception 'unknown invite' using errcode = 'P0002';
        end if;
      else
        new.badge := null;
      end if;
    end if;
    if new.latitude is null or new.longitude is null then
      select c.latitude, c.longitude into new.latitude, new.longitude
      from public.cities c where c.id = new.city_id;
    end if;
    return new;
  end if;

  if current_setting('scapematch.adopt_venue', true) = 'on' then
    if auth.uid() is null then
      raise exception 'not authenticated' using errcode = '28000';
    end if;
    if old.owner_id is not null
      and old.owner_id is distinct from private.catalog_owner_id()
    then
      raise exception 'not owner' using errcode = '42501';
    end if;
    if new.owner_id is distinct from auth.uid() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    new.name := old.name;
    new.city_id := old.city_id;
    new.status := old.status;
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
    new.badge := old.badge;
    new.invite_id := old.invite_id;
    new.pagbank_account_id := old.pagbank_account_id;
    new.pagbank_token_venue_id := old.pagbank_token_venue_id;
    new.suspended_at := old.suspended_at;
    new.deactivated_at := old.deactivated_at;
    new.deactivated_by := old.deactivated_by;
    new.deactivated_prev_suspended_at := old.deactivated_prev_suspended_at;
    new.featured_rank := old.featured_rank;
    new.official_email := old.official_email;
    new.official_phone := old.official_phone;
    new.referred_by := old.referred_by;
    new.is_partner := old.is_partner;
    new.is_test := old.is_test;
    new.logo_asset := old.logo_asset;
    new.logo_on_dark := old.logo_on_dark;
    new.cover_image_path := old.cover_image_path;
    new.neighborhood := old.neighborhood;
    if old.claimed_at is not null then
      new.claimed_at := old.claimed_at;
    end if;
    if old.document_number is not null or old.status is distinct from 'pending' then
      new.company_type := old.company_type;
    end if;
    if pg_catalog.btrim(old.street_address) <> '' then
      new.street_address := old.street_address;
    end if;
    if pg_catalog.btrim(old.address_number) <> '' then
      new.address_number := old.address_number;
    end if;
    if old.postal_code is not null then
      new.postal_code := old.postal_code;
    end if;
    if old.phone is not null then
      new.phone := old.phone;
    end if;
    if old.document_number is not null then
      new.document_number := old.document_number;
      new.document_kind := old.document_kind;
    end if;
    if old.income_value is not null then
      new.income_value := old.income_value;
    end if;
    if new.suspended_at is null and new.deactivated_at is not null then
      new.deactivated_at := null;
      new.deactivated_by := null;
      new.deactivated_prev_suspended_at := null;
    end if;
    return new;
  end if;

  if auth.uid() is null then
    return new;
  end if;
  if not private.is_admin_aal2() then
    if old.owner_id is distinct from auth.uid() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    new.owner_id := old.owner_id;
    new.status := old.status;
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
    new.badge := old.badge;
    new.invite_id := old.invite_id;
    if current_setting('scapematch.pagbank_share', true) is distinct from 'on' then
      new.pagbank_account_id := old.pagbank_account_id;
      new.pagbank_token_venue_id := old.pagbank_token_venue_id;
    end if;
    if current_setting('scapematch.unit_deactivation', true) is distinct from 'on' then
      new.suspended_at := old.suspended_at;
      new.deactivated_at := old.deactivated_at;
      new.deactivated_by := old.deactivated_by;
      new.deactivated_prev_suspended_at := old.deactivated_prev_suspended_at;
    end if;
    new.featured_rank := old.featured_rank;
    new.official_email := old.official_email;
    new.official_phone := old.official_phone;
    new.claimed_at := old.claimed_at;
    if old.status is distinct from 'pending' or old.pagbank_account_id is not null then
      new.company_type := old.company_type;
    end if;
    if current_setting('scapematch.referral_link', true) is distinct from 'on' or old.referred_by is not null then
      new.referred_by := old.referred_by;
    end if;
  end if;
  if new.suspended_at is null and new.deactivated_at is not null then
    new.deactivated_at := null;
    new.deactivated_by := null;
    new.deactivated_prev_suspended_at := null;
  end if;
  return new;
end;
$$;

revoke all on function private.venues_guard() from public, anon, authenticated;
