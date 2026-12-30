-- Regras do Nícolas para a rede: janela só em reserva nova, teto de 48 h,
-- troca fiscal de unidade aprovada volta para análise, dígito de CNPJ/CPF.
--
-- A unidade guarda a própria janela depois que entra na casa. Mudar a regra
-- da rede não reescreve unidade que já tem regra. "Usar a janela da rede"
-- copia o valor atual da rede para aquela unidade, só nas reservas novas.
-- Não aplicar no projeto remoto neste PR.

create or replace function private.is_valid_cnpj(p_cnpj text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_digits text;
  v_sum integer;
  v_i integer;
  v_digit integer;
  v_weight integer;
begin
  if p_cnpj is null then
    return false;
  end if;
  v_digits := pg_catalog.regexp_replace(p_cnpj, '\D', '', 'g');
  if v_digits !~ '^\d{14}$' or v_digits ~ '^(\d)\1{13}$' then
    return false;
  end if;
  v_sum := 0;
  v_weight := 5;
  for v_i in 1..12 loop
    v_sum := v_sum + pg_catalog.substr(v_digits, v_i, 1)::pg_catalog.int4 * v_weight;
    v_weight := v_weight - 1;
    if v_weight < 2 then
      v_weight := 9;
    end if;
  end loop;
  v_digit := v_sum % 11;
  v_digit := case when v_digit < 2 then 0 else 11 - v_digit end;
  if v_digit <> pg_catalog.substr(v_digits, 13, 1)::pg_catalog.int4 then
    return false;
  end if;
  v_sum := 0;
  v_weight := 6;
  for v_i in 1..13 loop
    v_sum := v_sum + pg_catalog.substr(v_digits, v_i, 1)::pg_catalog.int4 * v_weight;
    v_weight := v_weight - 1;
    if v_weight < 2 then
      v_weight := 9;
    end if;
  end loop;
  v_digit := v_sum % 11;
  v_digit := case when v_digit < 2 then 0 else 11 - v_digit end;
  return v_digit = pg_catalog.substr(v_digits, 14, 1)::pg_catalog.int4;
end;
$$;

revoke all on function private.is_valid_cnpj(text)
  from public, anon, authenticated, service_role;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.is_valid_cnpj(text) from bot_readonly;
  end if;
end $$;

create or replace function private.document_check_digits_ok(p_kind text, p_document text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_kind = 'cpf' then public.is_valid_cpf(p_document)
    when p_kind = 'cnpj' then private.is_valid_cnpj(p_document)
    else false
  end;
$$;

revoke all on function private.document_check_digits_ok(text, text)
  from public, anon, authenticated, service_role;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.document_check_digits_ok(text, text)
      from bot_readonly;
  end if;
end $$;

-- Salas novas copiam a janela. Grupo que já existe não muda:
-- a reserva guarda o cancel_window_minutes com que nasceu.
create or replace function private.apply_venue_cancel_window(p_venue_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_minutes integer;
begin
  v_minutes := private.venue_effective_cancel_window(p_venue_id);
  if v_minutes is null then
    return;
  end if;
  if v_minutes > 2880 then
    raise exception 'janela invalida' using errcode = '22023';
  end if;
  update public.rooms room
  set cancel_window_minutes = v_minutes
  where room.venue_id = p_venue_id
    and room.cancel_window_minutes is distinct from v_minutes;
end;
$$;

revoke all on function private.apply_venue_cancel_window(uuid)
  from public, anon, authenticated, service_role;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.apply_venue_cancel_window(uuid)
      from bot_readonly;
  end if;
end $$;

comment on function private.apply_venue_cancel_window(uuid) is
  'Atualiza a janela das salas da unidade. Não reescreve grupos já criados, inclusive os com pagamento confirmado ou pendente.';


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
      new.network_key := private.owner_claimed_network_key(auth.uid());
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
    if current_setting('scapematch.unit_fiscal_review', true) = 'on'
      and old.status = 'approved'
      and new.status = 'pending'
    then
      new.status := 'pending';
      new.reviewed_by := null;
      new.reviewed_at := null;
    else
      new.status := old.status;
      new.reviewed_by := old.reviewed_by;
      new.reviewed_at := old.reviewed_at;
    end if;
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
    if current_setting('scapematch.unit_fiscal_edit', true) is distinct from 'on'
      and (
        old.status is distinct from 'pending'
        or old.pagbank_account_id is not null
      )
    then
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
  v_street text;
  v_number text;
  v_doc text;
  v_kind text;
  v_income numeric;
  v_company text;
  v_mode text;
  v_ids uuid[] := '{}';
  v_seen uuid[] := '{}';
  v_root uuid;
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
    v_street := nullif(pg_catalog.btrim(coalesce(v_house.street_address, '')), '');
    if v_street is null then
      v_street := nullif(pg_catalog.btrim(coalesce(v_item ->> 'street_address', '')), '');
    end if;
    v_number := nullif(pg_catalog.btrim(coalesce(v_house.address_number, '')), '');
    if v_number is null then
      v_number := nullif(pg_catalog.btrim(coalesce(v_item ->> 'address_number', '')), '');
    end if;
    if v_cep is null
      or v_cep !~ '^[0-9]{8}$'
      or v_phone is null
      or v_phone !~ '^[0-9]{10,13}$'
    then
      raise exception 'dados incompletos' using errcode = '22023';
    end if;

    v_mode := lower(pg_catalog.btrim(coalesce(v_item ->> 'document_mode', '')));
    if v_mode = '' then
      if v_house.document_number is not null then
        v_mode := 'own';
      else
        v_mode := 'headquarters';
      end if;
    end if;
    if v_mode not in ('own', 'headquarters') then
      raise exception 'documento invalido' using errcode = '22023';
    end if;

    if v_mode = 'headquarters' then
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
    else
      v_doc := coalesce(
        nullif(
          pg_catalog.regexp_replace(coalesce(v_item ->> 'document_number', ''), '\D', '', 'g'),
          ''
        ),
        v_house.document_number
      );
      v_kind := coalesce(
        nullif(pg_catalog.btrim(coalesce(v_item ->> 'document_kind', '')), ''),
        v_house.document_kind,
        case
          when v_doc is not null and char_length(v_doc) = 11 then 'cpf'
          when v_doc is not null and char_length(v_doc) = 14 then 'cnpj'
          else null
        end
      );
      begin
        v_income := coalesce(
          nullif(v_item ->> 'income_value', '')::numeric,
          v_house.income_value
        );
      exception
        when invalid_text_representation then
          raise exception 'dados incompletos' using errcode = '22023';
      end;
      v_company := coalesce(
        nullif(pg_catalog.btrim(coalesce(v_item ->> 'company_type', '')), ''),
        v_house.company_type,
        'LIMITED'
      );
    end if;

    if v_doc is null
      or v_kind is null
      or v_income is null
      or v_income <= 0
      or (v_kind = 'cpf' and v_doc !~ '^[0-9]{11}$')
      or (v_kind = 'cnpj' and v_doc !~ '^[0-9]{14}$')
      or v_kind not in ('cpf', 'cnpj')
    then
      raise exception 'dados incompletos' using errcode = '22023';
    end if;
    -- Documento próprio informado pelo dono confere o dígito.
    -- Cópia da matriz e ficha antiga do #409 seguem só com o tamanho,
    -- para o pedido já publicado continuar válido.
    if v_mode = 'own'
      and nullif(pg_catalog.btrim(coalesce(v_item ->> 'document_number', '')), '') is not null
      and not private.document_check_digits_ok(v_kind, v_doc)
    then
      raise exception 'documento invalido' using errcode = '22023';
    end if;
    if v_kind = 'cnpj' and v_company not in ('MEI', 'LIMITED', 'INDIVIDUAL', 'ASSOCIATION') then
      raise exception 'dados incompletos' using errcode = '22023';
    end if;
    if v_kind = 'cpf' then
      v_company := 'LIMITED';
    end if;

    update public.venues house
    set
      owner_id = v_source.owner_id,
      claimed_at = pg_catalog.now(),
      postal_code = v_cep,
      phone = v_phone,
      street_address = coalesce(v_street, house.street_address),
      address_number = coalesce(v_number, house.address_number),
      document_number = v_doc,
      document_kind = v_kind,
      income_value = v_income,
      company_type = v_company
    where house.id = v_house.id;

    perform private.inherit_network_house_rules(v_house.id);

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
        'document_mode', v_mode,
        'copied_document', v_mode = 'headquarters'
      )
    );
  end loop;

  perform pg_catalog.set_config('scapematch.adopt_network', 'off', true);
  perform pg_catalog.set_config('scapematch.adopt_network_owner', '', true);

  v_root := private.house_pagbank_root(v_source.owner_id, v_source.is_test, null);
  if v_root is not null then
    perform private.link_house_cities(v_root, v_uid);
  end if;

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


create or replace function public.my_unit_house_profile(p_venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v public.venues%rowtype;
  v_network_minutes integer;
  v_unit_minutes integer;
  v_headquarters text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select venue.*
    into v
  from public.venues venue
  where venue.id = p_venue_id;
  if not found or v.owner_id is distinct from v_uid then
    if not private.is_admin_aal2() then
      raise exception 'not owner' using errcode = '42501';
    end if;
  end if;
  if v.network_key is not null then
    select rule.cancel_window_minutes
      into v_network_minutes
    from private.network_cancel_window_rules rule
    where rule.network_key = v.network_key;
    select sibling.document_number
      into v_headquarters
    from public.venues sibling
    where sibling.owner_id = v.owner_id
      and sibling.network_key = v.network_key
      and sibling.claimed_at is not null
      and sibling.document_number is not null
    order by sibling.claimed_at, sibling.created_at
    limit 1;
  end if;
  select rule.cancel_window_minutes
    into v_unit_minutes
  from private.venue_cancel_window_rules rule
  where rule.venue_id = v.id;
  return pg_catalog.jsonb_build_object(
    'venue_id', v.id,
    'postal_code', v.postal_code,
    'phone', v.phone,
    'street_address', v.street_address,
    'address_number', v.address_number,
    'document_kind', v.document_kind,
    'document_number', v.document_number,
    'income_value', v.income_value,
    'company_type', v.company_type,
    'network_key', v.network_key,
    'headquarters_document', v_headquarters,
    'cancel_window_minutes', coalesce(
      v_unit_minutes,
      v_network_minutes,
      120
    ),
    'network_cancel_window_minutes', v_network_minutes,
    'cancel_window_override', v_unit_minutes is not null
      and v_network_minutes is not null
      and v_unit_minutes is distinct from v_network_minutes,
    'pagbank_token_venue_id', v.pagbank_token_venue_id,
    'status', v.status,
    'claimed', v.claimed_at is not null,
    'suspended', v.suspended_at is not null,
    'deactivated', v.deactivated_at is not null
  );
end;
$$;



revoke all on function private.venues_guard() from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.venues_guard() from bot_readonly;
  end if;
end $$;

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

revoke all on function public.my_unit_house_profile(uuid)
  from public, anon;
grant execute on function public.my_unit_house_profile(uuid)
  to authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.my_unit_house_profile(uuid) from bot_readonly;
  end if;
end $$;

create or replace function public.update_my_unit_fiscal(
  p_venue_id uuid,
  p_postal_code text,
  p_phone text,
  p_street_address text,
  p_address_number text,
  p_document_kind text,
  p_document_number text,
  p_income_value numeric,
  p_company_type text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v public.venues%rowtype;
  v_cep text;
  v_phone text;
  v_street text;
  v_number text;
  v_kind text;
  v_doc text;
  v_company text;
  v_review boolean := false;
  v_account text;
  v_token uuid;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select venue.*
    into v
  from public.venues venue
  where venue.id = p_venue_id
  for update;
  if not found then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  if v.owner_id is distinct from v_uid and not private.is_admin_aal2() then
    raise exception 'not owner' using errcode = '42501';
  end if;
  if v.suspended_at is not null or v.deactivated_at is not null then
    raise exception 'casa indisponivel' using errcode = '42501';
  end if;

  v_cep := nullif(pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'), '');
  v_phone := nullif(pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), '');
  v_street := nullif(pg_catalog.btrim(coalesce(p_street_address, '')), '');
  v_number := nullif(pg_catalog.btrim(coalesce(p_address_number, '')), '');
  v_kind := lower(pg_catalog.btrim(coalesce(p_document_kind, '')));
  v_doc := nullif(pg_catalog.regexp_replace(coalesce(p_document_number, ''), '\D', '', 'g'), '');
  v_company := coalesce(nullif(pg_catalog.btrim(coalesce(p_company_type, '')), ''), 'LIMITED');

  if v.claimed_at is not null then
    if v_cep is null or v_cep !~ '^[0-9]{8}$'
      or v_phone is null or v_phone !~ '^[0-9]{10,13}$'
      or v_doc is null or p_income_value is null or p_income_value <= 0
    then
      raise exception 'dados incompletos' using errcode = '22023';
    end if;
  end if;
  if v_kind not in ('cpf', 'cnpj')
    or not private.document_check_digits_ok(v_kind, v_doc)
  then
    raise exception 'documento invalido' using errcode = '22023';
  end if;
  if v_kind = 'cnpj' and v_company not in ('MEI', 'LIMITED', 'INDIVIDUAL', 'ASSOCIATION') then
    raise exception 'dados incompletos' using errcode = '22023';
  end if;
  if v_kind = 'cpf' then
    v_company := 'LIMITED';
  end if;
  if v_street is null or char_length(v_street) < 2 then
    raise exception 'dados incompletos' using errcode = '22023';
  end if;

  v_account := v.pagbank_account_id;
  v_token := v.pagbank_token_venue_id;
  v_review := v.status = 'approved'
    and v.claimed_at is not null
    and (
      v.document_number is distinct from v_doc
      or v.document_kind is distinct from v_kind
      or v.company_type is distinct from v_company
      or v.income_value is distinct from p_income_value
    );

  perform pg_catalog.set_config('scapematch.unit_fiscal_edit', 'on', true);
  if v_review then
    perform pg_catalog.set_config('scapematch.unit_fiscal_review', 'on', true);
  end if;
  update public.venues house
  set
    postal_code = coalesce(v_cep, house.postal_code),
    phone = coalesce(v_phone, house.phone),
    street_address = v_street,
    address_number = coalesce(v_number, house.address_number, 'S/N'),
    document_kind = v_kind,
    document_number = v_doc,
    income_value = coalesce(p_income_value, house.income_value),
    company_type = v_company,
    status = case when v_review then 'pending' else house.status end,
    reviewed_by = case when v_review then null else house.reviewed_by end,
    reviewed_at = case when v_review then null else house.reviewed_at end
  where house.id = v.id;
  perform pg_catalog.set_config('scapematch.unit_fiscal_edit', 'off', true);
  perform pg_catalog.set_config('scapematch.unit_fiscal_review', 'off', true);

  if (select pagbank_account_id from public.venues where id = v.id)
      is distinct from v_account
    or (select pagbank_token_venue_id from public.venues where id = v.id)
      is distinct from v_token
  then
    raise exception 'conta pagbank alterada' using errcode = 'P0001';
  end if;

  perform private.admin_audit(
    v_uid,
    'update_my_unit_fiscal',
    'venues',
    v.id::text,
    pg_catalog.jsonb_build_object(
      'document_kind', v.document_kind,
      'company_type', v.company_type,
      'status', v.status
    ),
    pg_catalog.jsonb_build_object(
      'document_kind', v_kind,
      'company_type', v_company,
      'status', case when v_review then 'pending' else v.status end,
      'returned_to_review', v_review
    )
  );

  return public.my_unit_house_profile(v.id)
    || pg_catalog.jsonb_build_object('returned_to_review', v_review);
exception
  when others then
    perform pg_catalog.set_config('scapematch.unit_fiscal_edit', 'off', true);
    perform pg_catalog.set_config('scapematch.unit_fiscal_review', 'off', true);
    raise;
end;
$$;

revoke all on function public.update_my_unit_fiscal(
  uuid, text, text, text, text, text, text, numeric, text
) from public, anon;
grant execute on function public.update_my_unit_fiscal(
  uuid, text, text, text, text, text, text, numeric, text
) to authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.update_my_unit_fiscal(
      uuid, text, text, text, text, text, text, numeric, text
    ) from bot_readonly;
  end if;
end $$;

create or replace function public.set_my_unit_cancel_window(
  p_venue_id uuid,
  p_minutes integer,
  p_use_network boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v public.venues%rowtype;
  v_network integer;
  v_minutes integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select venue.*
    into v
  from public.venues venue
  where venue.id = p_venue_id
  for update;
  if not found then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  if v.owner_id is distinct from v_uid and not private.is_admin_aal2() then
    raise exception 'not owner' using errcode = '42501';
  end if;
  if v.suspended_at is not null or v.deactivated_at is not null then
    raise exception 'casa indisponivel' using errcode = '42501';
  end if;
  if v.network_key is not null then
    select rule.cancel_window_minutes
      into v_network
    from private.network_cancel_window_rules rule
    where rule.network_key = v.network_key;
  end if;
  if coalesce(p_use_network, false) then
    if v_network is null then
      raise exception 'casa sem regra da rede' using errcode = '22023';
    end if;
    v_minutes := v_network;
  else
    v_minutes := p_minutes;
  end if;
  if v_minutes is null or v_minutes < 0 or v_minutes > 2880 then
    raise exception 'janela invalida' using errcode = '22023';
  end if;

  insert into private.venue_cancel_window_rules (venue_id, cancel_window_minutes)
  values (v.id, v_minutes)
  on conflict (venue_id) do update
  set cancel_window_minutes = excluded.cancel_window_minutes;

  perform private.apply_venue_cancel_window(v.id);

  perform private.admin_audit(
    v_uid,
    'set_my_unit_cancel_window',
    'venues',
    v.id::text,
    pg_catalog.jsonb_build_object('network_key', v.network_key),
    pg_catalog.jsonb_build_object(
      'cancel_window_minutes', v_minutes,
      'use_network', coalesce(p_use_network, false),
      'applies_to', 'new_reservations'
    )
  );

  return public.my_unit_house_profile(v.id);
end;
$$;

revoke all on function public.set_my_unit_cancel_window(uuid, integer, boolean)
  from public, anon;
grant execute on function public.set_my_unit_cancel_window(uuid, integer, boolean)
  to authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.set_my_unit_cancel_window(uuid, integer, boolean)
      from bot_readonly;
  end if;
end $$;

comment on function public.update_my_unit_fiscal(uuid, text, text, text, text, text, text, numeric, text) is
  'Dono atualiza dados da unidade. Troca de documento, tipo ou renda em unidade aprovada devolve a ficha para análise, sem desligar a conta PagBank.';
comment on function public.set_my_unit_cancel_window(uuid, integer, boolean) is
  'Dono ajusta a janela da unidade, de 0 a 2880 minutos. Vale só para reservas novas. Unidade suspensa ou desativada é recusada.';
