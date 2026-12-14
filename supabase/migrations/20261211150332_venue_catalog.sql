alter table public.venues
  add column if not exists is_partner boolean not null default false;

alter table public.venues
  add column if not exists logo_asset text not null default '';

alter table public.venues
  add column if not exists logo_on_dark boolean not null default false;

comment on column public.venues.is_partner is
  'A Home do jogador só lista parceira aprovada. O catálogo nacional fica de fora.';

comment on column public.venues.logo_asset is
  'Caminho de asset da logo no app. Vazio desenha a foto ou as iniciais.';

alter table public.venues
  alter column postal_code drop not null,
  alter column document_kind drop not null,
  alter column document_number drop not null,
  alter column document_digits drop not null,
  alter column phone drop not null,
  alter column income_value drop not null;

do $$
declare
  v_name text;
  v_def text;
begin
  for v_name, v_def in
    select con.conname, pg_catalog.pg_get_constraintdef(con.oid)
    from pg_catalog.pg_constraint con
    where con.conrelid = 'public.venues'::regclass
      and con.contype = 'c'
  loop
    if v_def ~ 'postal_code'
      or v_def ~ 'document_number'
      or v_def ~ 'document_digits'
      or v_def ~ 'document_kind'
      or v_def ~ 'income_value'
      or v_def ~ '(^|[^a-z_])phone([^a-z_]|$)'
    then
      execute format('alter table public.venues drop constraint %I', v_name);
    end if;
  end loop;
end $$;

alter table public.venues
  add constraint venues_postal_code_check check (
    postal_code is null or postal_code ~ '^[0-9]{8}$'
  ),
  add constraint venues_phone_check check (
    phone is null or phone ~ '^[0-9]{10,13}$'
  ),
  add constraint venues_document_kind_check check (
    document_kind is null or document_kind in ('cpf', 'cnpj')
  ),
  add constraint venues_document_number_check check (
    document_number is null
    or (document_kind = 'cpf' and document_number ~ '^[0-9]{11}$')
    or (document_kind = 'cnpj' and document_number ~ '^[0-9]{14}$')
  ),
  add constraint venues_document_digits_shape check (
    document_digits is null
    or document_digits ~ '^[0-9]{11}$'
    or document_digits ~ '^[0-9]{14}$'
  ),
  add constraint venues_income_value_check check (
    income_value is null or income_value > 0
  ),
  add constraint venues_claimed_requires_fiscal check (
    claimed_at is null
    or (
      postal_code is not null
      and phone is not null
      and document_number is not null
      and income_value is not null
    )
  );

create or replace function private.venues_unclaimed_optional()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.postal_code := nullif(new.postal_code, '');
  new.phone := nullif(
    pg_catalog.regexp_replace(coalesce(new.phone, ''), '\D', '', 'g'),
    ''
  );
  if new.document_number is null then
    new.document_digits := null;
    new.document_kind := null;
  end if;
  return new;
end;
$$;

revoke all on function private.venues_unclaimed_optional()
  from public, anon, authenticated;

drop trigger if exists venues_unclaimed_optional on public.venues;
create trigger venues_unclaimed_optional
  before insert or update on public.venues
  for each row execute function private.venues_unclaimed_optional();

alter table public.rooms
  drop constraint if exists rooms_price_cents_check;

do $$
declare
  v_name text;
  v_def text;
begin
  for v_name, v_def in
    select con.conname, pg_catalog.pg_get_constraintdef(con.oid)
    from pg_catalog.pg_constraint con
    where con.conrelid = 'public.rooms'::regclass
      and con.contype = 'c'
      and pg_catalog.pg_get_constraintdef(con.oid) like '%price_cents%'
  loop
    execute format('alter table public.rooms drop constraint %I', v_name);
  end loop;
end $$;

alter table public.rooms
  alter column price_cents drop not null;

alter table public.rooms
  add constraint rooms_price_cents_check check (
    price_cents is null or price_cents between 100 and 500000
  );

comment on column public.rooms.price_cents is
  'Nulo quando a casa não publica preço. O app não mostra o valor de exemplo.';

alter table public.venue_claims
  add column if not exists submitted_document text,
  add column if not exists submitted_phone text,
  add column if not exists submitted_postal_code text,
  add column if not exists submitted_income numeric,
  add column if not exists submitted_address_number text;

alter table public.venue_claims
  drop constraint if exists venue_claims_submitted_document_check,
  drop constraint if exists venue_claims_submitted_phone_check,
  drop constraint if exists venue_claims_submitted_postal_check;

alter table public.venue_claims
  add constraint venue_claims_submitted_document_check check (
    submitted_document is null
    or submitted_document ~ '^[0-9]{11}$'
    or submitted_document ~ '^[0-9]{14}$'
  ),
  add constraint venue_claims_submitted_phone_check check (
    submitted_phone is null or submitted_phone ~ '^[0-9]{10,13}$'
  ),
  add constraint venue_claims_submitted_postal_check check (
    submitted_postal_code is null or submitted_postal_code ~ '^[0-9]{8}$'
  );

create unique index if not exists venue_claims_one_approved
  on public.venue_claims (venue_id)
  where status = 'approved';

create table if not exists public.venue_catalog (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  city_name text not null check (char_length(city_name) between 2 and 80),
  state_code text not null check (state_code ~ '^[A-Z]{2}$'),
  city_id text references public.cities (id),
  address text not null default '',
  website text not null default '',
  instagram text not null default '',
  source text not null check (char_length(source) between 2 and 80),
  source_url text not null check (char_length(source_url) between 8 and 400),
  name_normalized text not null,
  city_normalized text not null,
  website_key text not null default '',
  instagram_key text not null default '',
  is_partner boolean not null default false,
  venue_id uuid unique references public.venues (id) on delete set null,
  created_at timestamptz not null default pg_catalog.now()
);

comment on table public.venue_catalog is
  'Fichas públicas. O jogador não vê. A parceira aponta para venues.';

create unique index if not exists venue_catalog_name_city_uidx
  on public.venue_catalog (name_normalized, state_code, city_normalized);

create index if not exists venue_catalog_name_trgm
  on public.venue_catalog using gin (name_normalized extensions.gin_trgm_ops);

revoke all on table public.venue_catalog from public, anon, authenticated;
grant select on table public.venue_catalog to service_role;

grant select (is_partner, logo_asset, logo_on_dark)
  on table public.venues to anon, authenticated;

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
  logo_on_dark
from public.venues;

revoke all on table public.venues_vitrine from public, anon, authenticated;
grant select on table public.venues_vitrine to anon, authenticated, service_role;
