-- Depois da primeira reivindicação, o dono pode trazer as outras unidades
-- pré-cadastradas da mesma rede para o mesmo login.
--
-- Mesma rede: venues.network_key igual. O dono placeholder do catálogo é
-- compartilhado por todas as fichas pré-criadas, então owner_id sozinho
-- misturaria casas sem relação. O nome da unidade também não serve: a
-- 60 Minutos Escape Game tem quatro fichas com nomes diferentes, e
-- "60 Minutos Escape Rooms" de São Paulo é outra casa.
--
-- Não aplicar no projeto remoto neste PR.

alter table public.venues
  add column if not exists network_key text;

alter table public.venues
  drop constraint if exists venues_network_key_check;

alter table public.venues
  add constraint venues_network_key_check check (
    network_key is null
    or (
      char_length(network_key) between 2 and 80
      and network_key ~ '^[a-z0-9]+(-[a-z0-9]+)*$'
    )
  );

comment on column public.venues.network_key is
  'Chave da rede pré-cadastrada. Unidades com a mesma chave podem ser oferecidas juntas depois da primeira reivindicação. Nulo: casa sem rede.';

create index if not exists venues_network_unclaimed
  on public.venues (network_key)
  where network_key is not null and claimed_at is null;

revoke insert (network_key), update (network_key)
  on table public.venues from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke insert (network_key), update (network_key)
      on table public.venues from bot_readonly;
  end if;
end $$;

-- A 60 Minutos Escape Game: quatro unidades, duas cidades. Escape 60 e
-- "60 Minutos Escape Rooms" ficam de fora.
update public.venues
set network_key = '60-minutos-escape-game'
where network_key is null
  and (
    (name = '60 Minutos Píer 21' and city_id = 'brasilia-df')
    or (name = '60 Minutos ParkShopping' and city_id = 'brasilia-df')
    or (name = '60 Minutos Taguatinga' and city_id = 'brasilia-df')
    or (name = '60 Minutos Santa Úrsula' and city_id = 'ribeirao-preto-sp')
  );

create or replace function private.venues_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_network_owner uuid;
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
      new.network_key := null;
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
    new.network_key := old.network_key;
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

  -- Adoção das outras unidades da rede. O dono da ficha já reivindicada,
  -- ou o admin com aal2, passa a ficha ainda sem dono real para essa conta.
  -- Documento, renda e tipo de empresa vêm da unidade já reivindicada.
  if current_setting('scapematch.adopt_network', true) = 'on' then
    if auth.uid() is null then
      raise exception 'not authenticated' using errcode = '28000';
    end if;
    v_network_owner := nullif(
      current_setting('scapematch.adopt_network_owner', true),
      ''
    )::uuid;
    if v_network_owner is null then
      raise exception 'not owner' using errcode = '42501';
    end if;
    if auth.uid() is distinct from v_network_owner
      and not private.is_admin_aal2()
    then
      raise exception 'not owner' using errcode = '42501';
    end if;
    if old.claimed_at is not null then
      raise exception 'casa ja reivindicada' using errcode = '42501';
    end if;
    if old.owner_id is not null
      and old.owner_id is distinct from private.catalog_owner_id()
    then
      raise exception 'not owner' using errcode = '42501';
    end if;
    if new.owner_id is distinct from v_network_owner then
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
    new.network_key := old.network_key;
    new.street_address := old.street_address;
    new.address_number := old.address_number;
    if old.postal_code is not null then
      new.postal_code := old.postal_code;
    end if;
    if old.phone is not null then
      new.phone := old.phone;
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
    new.network_key := old.network_key;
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
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.venues_guard() from bot_readonly;
  end if;
end $$;

create or replace function private.venue_unclaimed_precreated(p_venue public.venues)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_venue.claimed_at is null
    and (
      p_venue.owner_id is null
      or p_venue.owner_id is not distinct from private.catalog_owner_id()
    )
    and p_venue.status not in ('rejected', 'merged')
    and p_venue.suspended_at is null
    and p_venue.deactivated_at is null
    and p_venue.is_test is not true;
$$;

revoke all on function private.venue_unclaimed_precreated(public.venues)
  from public, anon, authenticated, service_role;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.venue_unclaimed_precreated(public.venues)
      from bot_readonly;
  end if;
end $$;

create or replace function private.network_claim_source(p_venue_id uuid)
returns public.venues
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_house public.venues%rowtype;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if private.viewer_is_tester() then
    raise exception 'conta de teste' using errcode = 'P0001';
  end if;
  select venue.*
    into v_house
  from public.venues venue
  where venue.id = p_venue_id;
  if not found or v_house.is_test or v_house.status in ('rejected', 'merged') then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  if v_house.status is distinct from 'approved'
    or v_house.suspended_at is not null
    or v_house.deactivated_at is not null
  then
    raise exception 'casa indisponivel' using errcode = '42501';
  end if;
  if v_house.claimed_at is null then
    raise exception 'casa nao reivindicada' using errcode = '42501';
  end if;
  if v_house.owner_id is distinct from v_uid
    and not private.is_admin_aal2()
  then
    raise exception 'not owner' using errcode = '42501';
  end if;
  if v_house.owner_id is null
    or v_house.owner_id is not distinct from private.catalog_owner_id()
  then
    raise exception 'casa nao reivindicada' using errcode = '42501';
  end if;
  return v_house;
end;
$$;

revoke all on function private.network_claim_source(uuid)
  from public, anon, authenticated, service_role;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.network_claim_source(uuid) from bot_readonly;
  end if;
end $$;

create or replace function public.list_unclaimed_network_units(p_venue_id uuid)
returns table (
  venue_id uuid,
  venue_name text,
  city_id text,
  city_name text,
  state_code text,
  neighborhood text,
  postal_code text,
  phone text,
  needs_postal_code boolean,
  needs_phone boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_house public.venues%rowtype;
begin
  v_house := private.network_claim_source(p_venue_id);
  if v_house.network_key is null then
    return;
  end if;
  return query
  select
    other.id,
    other.name,
    other.city_id,
    coalesce(city.name, ''),
    coalesce(city.state_code, ''),
    other.neighborhood,
    other.postal_code,
    other.phone,
    other.postal_code is null,
    other.phone is null
  from public.venues other
  left join public.cities city on city.id = other.city_id
  where other.network_key = v_house.network_key
    and other.id <> v_house.id
    and private.venue_unclaimed_precreated(other)
  order by city.name, other.name;
end;
$$;

revoke all on function public.list_unclaimed_network_units(uuid)
  from public, anon;
grant execute on function public.list_unclaimed_network_units(uuid)
  to authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.list_unclaimed_network_units(uuid)
      from bot_readonly;
  end if;
end $$;

comment on function public.list_unclaimed_network_units(uuid) is
  'Unidades pré-cadastradas da mesma rede ainda sem dono real. Só o dono da unidade já reivindicada, ou o admin com aal2.';

create or replace function public.adopt_network_units(
  p_source_venue_id uuid,
  p_units jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_source public.venues%rowtype;
  v_item jsonb;
  v_id uuid;
  v_house public.venues%rowtype;
  v_cep text;
  v_phone text;
  v_doc text;
  v_kind text;
  v_income numeric;
  v_company text;
  v_ids uuid[] := '{}';
  v_seen uuid[] := '{}';
begin
  v_source := private.network_claim_source(p_source_venue_id);
  select venue.*
    into v_source
  from public.venues venue
  where venue.id = v_source.id
  for update;
  if v_source.network_key is null then
    raise exception 'casa sem rede' using errcode = '22023';
  end if;
  if v_source.document_number is null
    or v_source.income_value is null
    or v_source.postal_code is null
    or v_source.phone is null
  then
    raise exception 'dados incompletos' using errcode = '22023';
  end if;
  if p_units is null or pg_catalog.jsonb_typeof(p_units) <> 'array' then
    raise exception 'unidades invalidas' using errcode = '22023';
  end if;
  if pg_catalog.jsonb_array_length(p_units) = 0 then
    return pg_catalog.jsonb_build_object('adopted', '[]'::jsonb, 'count', 0);
  end if;
  if pg_catalog.jsonb_array_length(p_units) > 40 then
    raise exception 'unidades invalidas' using errcode = '22023';
  end if;

  v_doc := v_source.document_number;
  v_kind := coalesce(
    v_source.document_kind,
    case
      when char_length(v_doc) = 11 then 'cpf'
      when char_length(v_doc) = 14 then 'cnpj'
      else null
    end
  );
  v_income := v_source.income_value;
  v_company := coalesce(v_source.company_type, 'LIMITED');

  perform pg_catalog.set_config('scapematch.adopt_network', 'on', true);
  perform pg_catalog.set_config(
    'scapematch.adopt_network_owner',
    v_source.owner_id::text,
    true
  );

  for v_item in
    select value from pg_catalog.jsonb_array_elements(p_units)
  loop
    if pg_catalog.jsonb_typeof(v_item) <> 'object' then
      raise exception 'unidades invalidas' using errcode = '22023';
    end if;
    begin
      v_id := (v_item ->> 'venue_id')::uuid;
    exception
      when invalid_text_representation then
        raise exception 'casa nao encontrada' using errcode = 'P0002';
    end;
    if v_id is null or v_id = v_source.id then
      raise exception 'casa nao encontrada' using errcode = 'P0002';
    end if;
    if v_id = any (v_seen) then
      raise exception 'unidades invalidas' using errcode = '22023';
    end if;
    v_seen := v_seen || v_id;

    select venue.*
      into v_house
    from public.venues venue
    where venue.id = v_id
    for update;
    if not found then
      raise exception 'casa nao encontrada' using errcode = 'P0002';
    end if;
    if v_house.network_key is distinct from v_source.network_key
      or not private.venue_unclaimed_precreated(v_house)
    then
      raise exception 'casa nao encontrada' using errcode = 'P0002';
    end if;

    v_cep := coalesce(
      v_house.postal_code,
      nullif(
        pg_catalog.regexp_replace(coalesce(v_item ->> 'postal_code', ''), '\D', '', 'g'),
        ''
      )
    );
    v_phone := coalesce(
      v_house.phone,
      nullif(
        pg_catalog.regexp_replace(coalesce(v_item ->> 'phone', ''), '\D', '', 'g'),
        ''
      )
    );
    if v_cep is null
      or v_cep !~ '^[0-9]{8}$'
      or v_phone is null
      or v_phone !~ '^[0-9]{10,13}$'
    then
      raise exception 'dados incompletos' using errcode = '22023';
    end if;

    update public.venues house
    set
      owner_id = v_source.owner_id,
      claimed_at = pg_catalog.now(),
      postal_code = v_cep,
      phone = v_phone,
      document_number = v_doc,
      document_kind = v_kind,
      income_value = v_income,
      company_type = v_company
    where house.id = v_house.id;

    v_ids := v_ids || v_house.id;

    perform private.admin_audit(
      v_uid,
      'adopt_network_units',
      'venues',
      v_house.id::text,
      pg_catalog.jsonb_build_object(
        'owner_id', v_house.owner_id,
        'claimed', false,
        'network_key', v_house.network_key
      ),
      pg_catalog.jsonb_build_object(
        'owner_id', v_source.owner_id,
        'source_venue_id', v_source.id,
        'copied_document', true
      )
    );
  end loop;

  perform pg_catalog.set_config('scapematch.adopt_network', 'off', true);
  perform pg_catalog.set_config('scapematch.adopt_network_owner', '', true);

  return pg_catalog.jsonb_build_object(
    'adopted', pg_catalog.to_jsonb(v_ids),
    'count', coalesce(pg_catalog.array_length(v_ids, 1), 0)
  );
exception
  when others then
    perform pg_catalog.set_config('scapematch.adopt_network', 'off', true);
    perform pg_catalog.set_config('scapematch.adopt_network_owner', '', true);
    raise;
end;
$$;

revoke all on function public.adopt_network_units(uuid, jsonb)
  from public, anon;
grant execute on function public.adopt_network_units(uuid, jsonb)
  to authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.adopt_network_units(uuid, jsonb)
      from bot_readonly;
  end if;
end $$;

comment on function public.adopt_network_units(uuid, jsonb) is
  'Traz unidades pré-cadastradas da mesma rede para o dono da unidade já reivindicada. Copia documento, renda e tipo de empresa. Mantém CEP e telefone da unidade quando já existem.';
