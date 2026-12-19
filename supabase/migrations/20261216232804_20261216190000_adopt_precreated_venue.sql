-- Adoção da casa pré-criada pela EscapeMatch.
--
-- Quem cria a conta e cai no cadastro da casa pode escolher uma ficha que
-- já existe, ou digitar uma nova e apertar OK quando o sistema reconhece
-- a mesma casa. O OK não abre outra linha.
--
-- Só transfere o dono quando a casa ainda não tem dono de verdade: owner
-- nulo ou a conta da plataforma (private.catalog_owner_id). Outro dono
-- continua no pedido ao Admin (venue_claims), sem trocar owner_id.
--
-- Casa já aprovada não volta para pendente: ela já estava no ar e sair
-- da vitrine quebraria a página pública. O vínculo fica em
-- admin_audit_log. Casa que ainda não estava aprovada continua pendente,
-- e a tela diz isso. PagBank não muda de coluna; a trava de dono único
-- segue valendo e, se a conta estiver compartilhada, a adoção cai no Admin.
--
-- Não aplicar no projeto remoto neste PR.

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

  -- Adoção da ficha pré-criada. Só a função adopt_precreated_venue liga
  -- este sinal, e só para passar o dono de nulo ou da plataforma para
  -- quem está logado. Status, PagBank e contato oficial não andam.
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

create or replace function private.precreated_venue_visible(p_venue public.venues)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_venue.status in ('approved', 'pending')
    and not p_venue.is_test
    and (
      p_venue.is_partner
      or p_venue.claimed_at is null
      or p_venue.owner_id is not distinct from private.catalog_owner_id()
    );
$$;

revoke all on function private.precreated_venue_visible(public.venues)
  from public, anon, authenticated, service_role;

create or replace function private.adopt_attempt_slot()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_attempts integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select count(*)
    into v_attempts
  from private.venue_duplicate_attempts attempt
  where attempt.user_id = v_uid
    and attempt.checked_at > pg_catalog.now() - interval '1 hour';
  if v_attempts >= 10 then
    raise exception 'too many attempts' using errcode = 'P0001';
  end if;
  insert into private.venue_duplicate_attempts (user_id) values (v_uid);
end;
$$;

revoke all on function private.adopt_attempt_slot()
  from public, anon, authenticated, service_role;

create or replace function private.find_precreated_venue(
  p_venue_id uuid,
  p_name text,
  p_city_id text,
  p_document text
)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_name text := public.normalize_venue_name(p_name);
  v_digits text := public.normalize_document(p_document);
  v_city text := nullif(pg_catalog.btrim(coalesce(p_city_id, '')), '');
begin
  if p_venue_id is not null then
    select venue.id
      into v_id
    from public.venues venue
    where venue.id = p_venue_id
      and venue.status not in ('rejected', 'merged');
    return v_id;
  end if;

  if v_digits is not null then
    select venue.id
      into v_id
    from public.venues venue
    where venue.document_digits = v_digits
      and venue.status not in ('rejected', 'merged')
      and not venue.is_test
    order by case when venue.status = 'approved' then 0 else 1 end, venue.created_at
    limit 1;
    if v_id is not null then
      return v_id;
    end if;
  end if;

  if v_city is null or char_length(v_name) < 3 then
    return null;
  end if;

  select venue.id
    into v_id
  from public.venues venue
  where venue.city_id = v_city
    and venue.status in ('approved', 'pending')
    and not venue.is_test
    and venue.name_normalized <> ''
    and (
      venue.name_normalized = v_name
      or (
        char_length(v_name) >= 4
        and (
          venue.name_normalized like v_name || ' %'
          or venue.name_normalized like '% ' || v_name
          or venue.name_normalized like '% ' || v_name || ' %'
          or v_name like venue.name_normalized || ' %'
          or v_name like '% ' || venue.name_normalized
          or v_name like '% ' || venue.name_normalized || ' %'
        )
      )
      or (
        char_length(v_name) >= 4
        and char_length(venue.name_normalized) >= 4
        and extensions.similarity(venue.name_normalized, v_name) >= 0.5
      )
    )
  order by
    case when venue.name_normalized = v_name then 0 else 1 end,
    extensions.similarity(venue.name_normalized, v_name) desc,
    venue.created_at
  limit 1;
  return v_id;
end;
$$;

revoke all on function private.find_precreated_venue(uuid, text, text, text)
  from public, anon, authenticated, service_role;

create or replace function public.list_partner_houses(p_query text)
returns table (
  id uuid,
  name text,
  city_name text,
  state_code text,
  city_id text,
  address text,
  owned_by_other boolean,
  status text
)
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select
      public.normalize_venue_name(left(coalesce(p_query, ''), 80)) as norm,
      lower(extensions.unaccent(
        'extensions.unaccent'::regdictionary,
        left(coalesce(p_query, ''), 80)
      )) as raw
  )
  select
    venue.id,
    venue.name,
    city.name,
    city.state_code,
    venue.city_id,
    pg_catalog.btrim(concat_ws(
      ', ',
      nullif(pg_catalog.btrim(venue.street_address), ''),
      nullif(pg_catalog.btrim(venue.address_number), ''),
      nullif(pg_catalog.btrim(venue.neighborhood), '')
    )),
    (
      venue.owner_id is not null
      and venue.owner_id is distinct from private.catalog_owner_id()
      and venue.owner_id is distinct from (select auth.uid())
    ),
    venue.status
  from public.venues venue
  join public.cities city on city.id = venue.city_id
  cross join q
  where auth.uid() is not null
    and private.precreated_venue_visible(venue)
    and (
      char_length(q.raw) < 2
      or venue.name_normalized like '%' || q.norm || '%'
      or lower(extensions.unaccent(
        'extensions.unaccent'::regdictionary,
        city.name
      )) like '%' || q.raw || '%'
      or (
        char_length(q.norm) >= 2
        and extensions.similarity(venue.name_normalized, q.norm) >= 0.3
      )
    )
  order by
    venue.is_partner desc,
    case
      when char_length(q.norm) >= 2
        then extensions.similarity(venue.name_normalized, q.norm)
      else 0
    end desc,
    venue.name
  limit 40;
$$;

revoke all on function public.list_partner_houses(text) from public, anon;
grant execute on function public.list_partner_houses(text)
  to authenticated, service_role;

comment on function public.list_partner_houses(text) is
  'Lista pública das casas já cadastradas para o dono escolher a sua. Sem documento, telefone ou dono.';

create or replace function public.match_precreated_venue(
  p_name text,
  p_city_id text,
  p_document text
)
returns table (
  venue_id uuid,
  venue_name text,
  place text,
  relation text,
  venue_status text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_house public.venues%rowtype;
  v_place text;
  v_relation text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if private.viewer_is_tester() then
    return;
  end if;
  v_id := private.find_precreated_venue(null, p_name, p_city_id, p_document);
  if v_id is null then
    return;
  end if;
  select venue.* into v_house from public.venues venue where venue.id = v_id;
  if v_house.is_test or v_house.status in ('rejected', 'merged') then
    return;
  end if;
  select city.name || '/' || city.state_code
    into v_place
  from public.cities city
  where city.id = v_house.city_id;
  if v_house.owner_id = v_uid then
    v_relation := 'yours';
  elsif v_house.owner_id is null
    or v_house.owner_id is not distinct from private.catalog_owner_id()
  then
    v_relation := 'free';
  else
    v_relation := 'other';
  end if;
  return query
  select v_house.id, v_house.name, coalesce(v_place, ''), v_relation, v_house.status;
end;
$$;

revoke all on function public.match_precreated_venue(text, text, text) from public, anon;
grant execute on function public.match_precreated_venue(text, text, text)
  to authenticated, service_role;

comment on function public.match_precreated_venue(text, text, text) is
  'Avisa a casa já existente pelo documento ou pelo nome na mesma cidade. Não devolve contato nem documento.';

create or replace function public.adopt_precreated_venue(
  p_venue_id uuid,
  p_name text,
  p_city_id text,
  p_neighborhood text,
  p_street text,
  p_address_number text,
  p_postal_code text,
  p_phone text,
  p_document text,
  p_income numeric
)
returns table (
  outcome text,
  venue_id uuid,
  venue_name text,
  place text,
  venue_status text,
  pending_admin boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_house public.venues%rowtype;
  v_platform uuid := private.catalog_owner_id();
  v_outcome text;
  v_place text;
  v_pending boolean;
  v_digits text := public.normalize_document(p_document);
  v_phone text := nullif(pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), '');
  v_cep text := nullif(pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'), '');
  v_doc text;
  v_income numeric;
  v_ready boolean;
  v_before_owner uuid;
  v_before_claimed boolean;
  v_before_phone boolean;
  v_before_document boolean;
  v_before_street boolean;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if private.viewer_is_tester() then
    raise exception 'conta de teste' using errcode = 'P0001';
  end if;
  perform private.adopt_attempt_slot();

  v_id := private.find_precreated_venue(p_venue_id, p_name, p_city_id, p_document);
  if v_id is null then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;

  select venue.*
    into v_house
  from public.venues venue
  where venue.id = v_id
  for update;
  if v_house.is_test or v_house.status in ('rejected', 'merged') then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;

  v_before_owner := v_house.owner_id;
  v_before_claimed := v_house.claimed_at is not null;
  v_before_phone := v_house.phone is not null;
  v_before_document := v_house.document_number is not null;
  v_before_street := pg_catalog.btrim(v_house.street_address) <> '';

  if v_house.owner_id = v_uid then
    v_outcome := 'already_yours';
  elsif v_house.owner_id is not null and v_house.owner_id is distinct from v_platform then
    v_outcome := 'admin';
  else
    v_outcome := 'adopted';
    v_doc := v_house.document_number;
    if v_doc is null and v_digits is not null then
      if exists (
        select 1
        from public.venues other
        where other.document_digits = v_digits
          and other.id <> v_house.id
          and other.status not in ('rejected', 'merged')
      ) then
        v_doc := null;
      else
        v_doc := v_digits;
      end if;
    end if;
    v_phone := coalesce(v_house.phone, v_phone);
    v_cep := coalesce(v_house.postal_code, v_cep);
    v_income := coalesce(v_house.income_value, p_income);
    v_ready := v_cep is not null
      and v_cep ~ '^[0-9]{8}$'
      and v_phone is not null
      and v_phone ~ '^[0-9]{10,13}$'
      and v_doc is not null
      and (char_length(v_doc) = 11 or char_length(v_doc) = 14)
      and v_income is not null
      and v_income > 0;
    if not v_ready then
      raise exception 'dados incompletos' using errcode = '22023';
    end if;

    begin
      perform pg_catalog.set_config('scapematch.adopt_venue', 'on', true);
      update public.venues house
      set
        owner_id = v_uid,
        claimed_at = coalesce(house.claimed_at, pg_catalog.now()),
        phone = v_phone,
        postal_code = v_cep,
        document_number = v_doc,
        income_value = v_income,
        street_address = case
          when pg_catalog.btrim(house.street_address) = ''
            then coalesce(nullif(pg_catalog.btrim(p_street), ''), house.street_address)
          else house.street_address
        end,
        address_number = case
          when pg_catalog.btrim(house.address_number) = ''
            then coalesce(nullif(pg_catalog.btrim(p_address_number), ''), 'S/N')
          else house.address_number
        end
      where house.id = v_house.id;
      perform pg_catalog.set_config('scapematch.adopt_venue', 'off', true);
    exception
      when sqlstate 'PB409' then
        perform pg_catalog.set_config('scapematch.adopt_venue', 'off', true);
        v_outcome := 'admin';
    end;

    if v_outcome = 'adopted' then
      select count(*) into v_count from public.venues venue where venue.id = v_house.id;
      if v_count <> 1 then
        raise exception 'casa nao encontrada' using errcode = 'P0002';
      end if;
    end if;
  end if;

  if v_outcome = 'admin' then
    begin
      perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
      insert into public.venue_claims (
        venue_id,
        claimant_id,
        note,
        submitted_document,
        submitted_phone,
        submitted_postal_code,
        submitted_income,
        submitted_address_number
      ) values (
        v_house.id,
        v_uid,
        'dono existente',
        v_digits,
        nullif(pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), ''),
        nullif(pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'), ''),
        case when p_income is not null and p_income > 0 then p_income else null end,
        nullif(pg_catalog.btrim(p_address_number), '')
      );
      perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
    exception
      when unique_violation then
        perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
    end;
  end if;

  select city.name || '/' || city.state_code
    into v_place
  from public.cities city
  where city.id = v_house.city_id;

  select venue.status
    into v_house.status
  from public.venues venue
  where venue.id = v_house.id;

  v_pending := case
    when v_outcome = 'admin' then true
    else v_house.status is distinct from 'approved'
  end;

  perform private.admin_audit(
    v_uid,
    case
      when v_outcome = 'admin' then 'venue_claim_to_admin'
      else 'adopt_precreated_venue'
    end,
    'venues',
    v_house.id::text,
    pg_catalog.jsonb_build_object(
      'owner_id', v_before_owner,
      'status', v_house.status,
      'claimed', v_before_claimed,
      'had_phone', v_before_phone,
      'had_document', v_before_document,
      'had_street', v_before_street
    ),
    pg_catalog.jsonb_build_object(
      'outcome', v_outcome,
      'owner_id', case when v_outcome = 'adopted' then v_uid else v_before_owner end,
      'pending_admin', v_pending
    )
  );

  return query
  select
    v_outcome,
    v_house.id,
    v_house.name,
    coalesce(v_place, ''),
    v_house.status,
    v_pending;
end;
$$;

revoke all on function public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric
) from public, anon;
grant execute on function public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric
) to authenticated, service_role;

comment on function public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric
) is
  'Junta os dados novos à casa pré-criada sem dono e grava a auditoria. Casa com outro dono vai ao Admin. Não cria duplicata.';
