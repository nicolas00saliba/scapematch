-- O OK não transfere a casa. O código sai só para o e-mail oficial,
-- pelo mesmo hash e pelos mesmos limites da reivindicação. A adoção
-- exige um código válido, desta casa e desta conta, ainda não usado.
-- Sem e-mail oficial, o pedido vai ao Admin e o dono não muda.
-- Não aplicar no projeto remoto.

create or replace function private.issue_adopt_code(
  p_venue_id uuid,
  p_claimant uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_house public.venues%rowtype;
  v_platform uuid := private.catalog_owner_id();
  v_recent integer;
  v_last timestamptz;
  v_code text;
  v_hash text;
  v_id uuid;
  v_email text;
begin
  if p_claimant is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select venue.*
    into v_house
  from public.venues venue
  where venue.id = p_venue_id
  for update;

  if not found
    or v_house.is_test
    or v_house.status in ('rejected', 'merged')
  then
    return pg_catalog.jsonb_build_object('status', 'not_found');
  end if;
  if v_house.owner_id = p_claimant then
    return pg_catalog.jsonb_build_object('status', 'already_owner');
  end if;
  if v_house.owner_id is not null
    and v_house.owner_id is distinct from v_platform
  then
    return pg_catalog.jsonb_build_object('status', 'other');
  end if;

  v_email := nullif(
    pg_catalog.lower(pg_catalog.btrim(coalesce(v_house.official_email, ''))),
    ''
  );
  if v_email is null then
    perform private.open_manual_venue_claim(p_venue_id, p_claimant);
    perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
    return pg_catalog.jsonb_build_object(
      'status', 'manual',
      'venue_id', p_venue_id,
      'venue_name', v_house.name
    );
  end if;

  select count(*)
    into v_recent
  from private.venue_claim_codes code
  where code.venue_id = p_venue_id
    and code.created_at > pg_catalog.now() - interval '1 hour';
  if v_recent >= 5 then
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'rate');
    return pg_catalog.jsonb_build_object('status', 'rate');
  end if;

  select count(*)
    into v_recent
  from private.venue_claim_codes code
  where code.claimant_id = p_claimant
    and code.created_at > pg_catalog.now() - interval '15 minutes';
  if v_recent >= 3 then
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'rate');
    return pg_catalog.jsonb_build_object('status', 'rate');
  end if;

  select max(code.created_at)
    into v_last
  from private.venue_claim_codes code
  where code.venue_id = p_venue_id
    and code.claimant_id = p_claimant;
  if v_last is not null and v_last > pg_catalog.now() - interval '60 seconds' then
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'rate');
    return pg_catalog.jsonb_build_object('status', 'rate');
  end if;

  update private.venue_claim_codes code
  set consumed_at = pg_catalog.now()
  where code.venue_id = p_venue_id
    and code.claimant_id = p_claimant
    and code.consumed_at is null;

  select pg_catalog.string_agg(
    pg_catalog.substr('0123456789', 1 + (pg_catalog.get_byte(buf, g) % 10), 1),
    ''
    order by g
  )
    into v_code
  from extensions.gen_random_bytes(6) as buf
  cross join pg_catalog.generate_series(0, 5) as g;

  v_hash := extensions.crypt(v_code, extensions.gen_salt('bf', 8));
  insert into private.venue_claim_codes (
    venue_id, claimant_id, code_hash, expires_at
  ) values (
    p_venue_id,
    p_claimant,
    v_hash,
    pg_catalog.now() + interval '10 minutes'
  )
  returning id into v_id;

  perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'send');
  return pg_catalog.jsonb_build_object(
    'status', 'otp',
    'code_id', v_id,
    'code', v_code,
    'email', v_email,
    'venue_id', p_venue_id,
    'venue_name', v_house.name
  );
end;
$$;

revoke all on function private.issue_adopt_code(uuid, uuid)
  from public, anon, authenticated, service_role;

create or replace function public.issue_adopt_code(
  p_venue_id uuid,
  p_claimant uuid
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select private.issue_adopt_code(p_venue_id, p_claimant);
$$;

revoke all on function public.issue_adopt_code(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.issue_adopt_code(uuid, uuid) to service_role;

comment on function public.issue_adopt_code(uuid, uuid) is
  'Emite o código da adoção para a função de e-mail. O cliente autenticado não executa e não recebe o código.';

-- Confere o código desta casa e desta conta. Só devolve ok depois de
-- consumir. Código de outra casa ou de outra conta não encontra linha.
create or replace function private.take_adopt_code(
  p_venue_id uuid,
  p_claimant uuid,
  p_code text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row private.venue_claim_codes%rowtype;
  v_code text := pg_catalog.btrim(coalesce(p_code, ''));
begin
  if v_code !~ '^[0-9]{6}$' then
    return 'code_required';
  end if;

  select code.*
    into v_row
  from private.venue_claim_codes code
  where code.venue_id = p_venue_id
    and code.claimant_id = p_claimant
    and code.consumed_at is null
  order by code.created_at desc
  limit 1
  for update;

  if not found then
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return 'code_mismatch';
  end if;
  if v_row.expires_at <= pg_catalog.now() then
    update private.venue_claim_codes
    set consumed_at = pg_catalog.now()
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return 'code_expired';
  end if;
  if v_row.attempts >= v_row.max_attempts then
    update private.venue_claim_codes
    set consumed_at = pg_catalog.now()
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return 'code_locked';
  end if;
  if extensions.crypt(v_code, v_row.code_hash) is distinct from v_row.code_hash then
    update private.venue_claim_codes
    set
      attempts = attempts + 1,
      consumed_at = case
        when attempts + 1 >= max_attempts then pg_catalog.now()
        else consumed_at
      end
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return 'code_mismatch';
  end if;

  update private.venue_claim_codes
  set consumed_at = pg_catalog.now()
  where id = v_row.id;
  return 'ok';
end;
$$;

revoke all on function private.take_adopt_code(uuid, uuid, text)
  from public, anon, authenticated, service_role;

drop function if exists public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric
);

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
  p_income numeric,
  p_code text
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
  v_email text;
  v_gate text;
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
  v_email := nullif(
    pg_catalog.lower(pg_catalog.btrim(coalesce(v_house.official_email, ''))),
    ''
  );

  if v_house.owner_id = v_uid then
    v_outcome := 'already_yours';
  elsif v_house.owner_id is not null and v_house.owner_id is distinct from v_platform then
    v_outcome := 'admin';
  elsif v_email is null then
    v_outcome := 'admin';
  else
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

    v_gate := private.take_adopt_code(v_house.id, v_uid, p_code);
    if v_gate is distinct from 'ok' then
      v_outcome := v_gate;
    else
      v_outcome := 'adopted';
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
    end if;
  end if;

  if v_outcome = 'admin' then
    begin
      perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
      insert into public.venue_claims (
        venue_id, claimant_id, note, submitted_document, submitted_phone,
        submitted_postal_code, submitted_income, submitted_address_number
      ) values (
        v_house.id,
        v_uid,
        case
          when v_email is null then 'sem e-mail oficial'
          else 'dono existente'
        end,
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

  select venue.status, venue.owner_id
    into v_house.status, v_house.owner_id
  from public.venues venue
  where venue.id = v_house.id;

  if v_outcome = 'adopted' and v_house.owner_id is distinct from v_uid then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  select count(*) into v_count from public.venues venue where venue.id = v_house.id;
  if v_count <> 1 then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;

  v_pending := case
    when v_outcome = 'admin' then true
    when v_outcome = 'adopted' then v_house.status is distinct from 'approved'
    else false
  end;

  perform private.admin_audit(
    v_uid,
    case
      when v_outcome = 'admin' then 'venue_claim_to_admin'
      when v_outcome = 'adopted' then 'adopt_precreated_venue'
      else 'adopt_code_refused'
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
  uuid, text, text, text, text, text, text, text, text, numeric, text
) from public, anon;
grant execute on function public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric, text
) to authenticated, service_role;

comment on function public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric, text
) is
  'Só junta a ficha e troca o dono com um código válido do e-mail oficial, desta casa e desta conta. Sem código, recusa. Sem e-mail oficial, vai ao Admin.';

create or replace function public.decline_adopt_email(p_venue_id uuid)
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
  v_house public.venues%rowtype;
  v_place text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select venue.*
    into v_house
  from public.venues venue
  where venue.id = p_venue_id
    and venue.status not in ('rejected', 'merged')
    and not venue.is_test
  for update;
  if not found then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  begin
    perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
    insert into public.venue_claims (venue_id, claimant_id, note)
    values (v_house.id, v_uid, 'sem acesso ao e-mail oficial');
    perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
  exception
    when unique_violation then
      perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
  end;
  perform private.admin_audit(
    v_uid,
    'venue_claim_to_admin',
    'venues',
    v_house.id::text,
    pg_catalog.jsonb_build_object('owner_id', v_house.owner_id),
    pg_catalog.jsonb_build_object('outcome', 'admin', 'reason', 'sem acesso ao e-mail')
  );
  select city.name || '/' || city.state_code
    into v_place
  from public.cities city
  where city.id = v_house.city_id;
  return query
  select
    'admin'::text,
    v_house.id,
    v_house.name,
    coalesce(v_place, ''),
    v_house.status,
    true;
end;
$$;

revoke all on function public.decline_adopt_email(uuid) from public, anon;
grant execute on function public.decline_adopt_email(uuid)
  to authenticated, service_role;

comment on function public.decline_adopt_email(uuid) is
  'Quem não tem o e-mail oficial pede ao Admin. Não troca o dono e não junta a ficha.';
