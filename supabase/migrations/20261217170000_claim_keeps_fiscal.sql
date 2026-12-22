-- Pedido manual de casa pré-criada grava os dados fiscais em venue_claims.
-- Sem CEP, telefone, documento e renda, aprovar estoura venues_claimed_requires_fiscal.
-- Não aplicar no projeto remoto.

create or replace function private.save_manual_venue_claim(
  p_venue_id uuid,
  p_claimant uuid,
  p_note text,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_doc text := public.normalize_document(p_document);
  v_phone text := nullif(
    pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'),
    ''
  );
  v_cep text := nullif(
    pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'),
    ''
  );
  v_income numeric := case
    when p_income is not null and p_income > 0 then p_income
    else null
  end;
  v_number text := nullif(pg_catalog.btrim(coalesce(p_address_number, '')), '');
  v_note text := coalesce(
    nullif(pg_catalog.btrim(coalesce(p_note, '')), ''),
    'Sem contato oficial no perfil.'
  );
begin
  if v_doc is null or pg_catalog.char_length(v_doc) not in (11, 14) then
    v_doc := null;
  end if;
  if v_phone is null or v_phone !~ '^[0-9]{10,13}$' then
    v_phone := null;
  end if;
  if v_cep is null or v_cep !~ '^[0-9]{8}$' then
    v_cep := null;
  end if;
  if v_number is not null and pg_catalog.char_length(v_number) > 30 then
    v_number := pg_catalog.left(v_number, 30);
  end if;

  perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
  begin
    select claim.id
      into v_id
    from public.venue_claims claim
    where claim.venue_id = p_venue_id
      and claim.claimant_id = p_claimant
      and claim.status = 'pending'
    limit 1
    for update;

    if v_id is not null then
      update public.venue_claims claim
      set
        submitted_document = coalesce(v_doc, claim.submitted_document),
        submitted_phone = coalesce(v_phone, claim.submitted_phone),
        submitted_postal_code = coalesce(v_cep, claim.submitted_postal_code),
        submitted_income = coalesce(v_income, claim.submitted_income),
        submitted_address_number = coalesce(v_number, claim.submitted_address_number)
      where claim.id = v_id;
    else
      insert into public.venue_claims (
        venue_id, claimant_id, note,
        submitted_document, submitted_phone, submitted_postal_code,
        submitted_income, submitted_address_number
      ) values (
        p_venue_id, p_claimant, v_note,
        v_doc, v_phone, v_cep, v_income, v_number
      )
      returning id into v_id;
      perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'manual');
    end if;
  exception
    when unique_violation then
      perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
      update public.venue_claims claim
      set
        submitted_document = coalesce(v_doc, claim.submitted_document),
        submitted_phone = coalesce(v_phone, claim.submitted_phone),
        submitted_postal_code = coalesce(v_cep, claim.submitted_postal_code),
        submitted_income = coalesce(v_income, claim.submitted_income),
        submitted_address_number = coalesce(v_number, claim.submitted_address_number)
      where claim.venue_id = p_venue_id
        and claim.claimant_id = p_claimant
        and claim.status = 'pending'
      returning claim.id into v_id;
  end;
  perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
  return v_id;
exception
  when others then
    perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
    raise;
end;
$$;

revoke all on function private.save_manual_venue_claim(
  uuid, uuid, text, text, text, text, numeric, text
) from public, anon, authenticated, service_role;

-- A fila manual nasce sem os campos. Esta função grava o que o app já pediu.
create or replace function public.issue_adopt_code_fiscal(
  p_venue_id uuid,
  p_claimant uuid,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
  v_venue uuid;
begin
  v_result := private.issue_adopt_code(p_venue_id, p_claimant);
  if v_result ->> 'status' = 'manual' then
    v_venue := coalesce(
      nullif(v_result ->> 'venue_id', '')::uuid,
      p_venue_id
    );
    perform private.save_manual_venue_claim(
      v_venue,
      p_claimant,
      'Sem contato oficial no perfil.',
      p_document,
      p_phone,
      p_postal_code,
      p_income,
      p_address_number
    );
  end if;
  return v_result;
end;
$$;

revoke all on function public.issue_adopt_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) from public, anon, authenticated;
grant execute on function public.issue_adopt_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) to service_role;

comment on function public.issue_adopt_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) is
  'Emite o código da adoção e, se o pedido cair na fila, grava documento, telefone, CEP, renda e número.';

create or replace function public.issue_venue_claim_code_fiscal(
  p_venue_id uuid,
  p_claimant uuid,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
  v_venue uuid;
begin
  v_result := private.issue_venue_claim_code(p_venue_id, p_claimant);
  if v_result ->> 'status' = 'manual' then
    v_venue := coalesce(
      nullif(v_result ->> 'venue_id', '')::uuid,
      p_venue_id
    );
    perform private.save_manual_venue_claim(
      v_venue,
      p_claimant,
      'Sem contato oficial no perfil.',
      p_document,
      p_phone,
      p_postal_code,
      p_income,
      p_address_number
    );
  end if;
  return v_result;
end;
$$;

revoke all on function public.issue_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) from public, anon, authenticated;
grant execute on function public.issue_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) to service_role;

comment on function public.issue_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) is
  'Emite o código da reivindicação e grava os dados fiscais quando o pedido vai para a fila.';

create or replace function public.abort_venue_claim_code_fiscal(
  p_code_id uuid,
  p_claimant uuid,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
  v_venue uuid;
begin
  v_result := public.abort_venue_claim_code(p_code_id, p_claimant);
  if v_result ->> 'status' = 'manual' then
    v_venue := nullif(v_result ->> 'venue_id', '')::uuid;
    if v_venue is not null then
      perform private.save_manual_venue_claim(
        v_venue,
        p_claimant,
        'Sem contato oficial no perfil.',
        p_document,
        p_phone,
        p_postal_code,
        p_income,
        p_address_number
      );
    end if;
  end if;
  return v_result;
end;
$$;

revoke all on function public.abort_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) from public, anon, authenticated;
grant execute on function public.abort_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) to service_role;

comment on function public.abort_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, numeric, text
) is
  'Desiste do código que não saiu e grava os dados fiscais no pedido manual.';

-- O código certo transfere a casa e preenche o que a ficha não tinha.
-- Os quatro campos entram no mesmo update de claimed_at.
create or replace function private.confirm_venue_claim_with_fiscal(
  p_venue_id uuid,
  p_claimant uuid,
  p_code text,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row private.venue_claim_codes%rowtype;
  v_code text := pg_catalog.btrim(coalesce(p_code, ''));
  v_match boolean;
  v_doc text := public.normalize_document(p_document);
  v_phone text := nullif(
    pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'),
    ''
  );
  v_cep text := nullif(
    pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'),
    ''
  );
  v_income numeric := case
    when p_income is not null and p_income > 0 then p_income
    else null
  end;
  v_number text := nullif(pg_catalog.btrim(coalesce(p_address_number, '')), '');
  v_saved_doc text;
  v_saved_phone text;
  v_saved_cep text;
  v_saved_income numeric;
  v_saved_number text;
begin
  if p_claimant is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if v_doc is null or pg_catalog.char_length(v_doc) not in (11, 14) then
    v_doc := null;
  end if;
  if v_phone is null or v_phone !~ '^[0-9]{10,13}$' then
    v_phone := null;
  end if;
  if v_cep is null or v_cep !~ '^[0-9]{8}$' then
    v_cep := null;
  end if;
  if v_code !~ '^[0-9]{6}$' then
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return pg_catalog.jsonb_build_object('status', 'mismatch');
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
    return pg_catalog.jsonb_build_object('status', 'no_code');
  end if;
  if v_row.expires_at <= pg_catalog.now() then
    update private.venue_claim_codes
    set consumed_at = pg_catalog.now()
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return pg_catalog.jsonb_build_object('status', 'expired');
  end if;
  if v_row.attempts >= v_row.max_attempts then
    update private.venue_claim_codes
    set consumed_at = pg_catalog.now()
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return pg_catalog.jsonb_build_object('status', 'locked');
  end if;

  v_match := extensions.crypt(v_code, v_row.code_hash) = v_row.code_hash;
  if not v_match then
    update private.venue_claim_codes
    set
      attempts = attempts + 1,
      consumed_at = case
        when attempts + 1 >= max_attempts then pg_catalog.now()
        else consumed_at
      end
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return pg_catalog.jsonb_build_object('status', 'mismatch');
  end if;

  if not exists (
    select 1
    from public.venues venue
    where venue.id = p_venue_id
      and venue.status = 'approved'
      and venue.claimed_at is null
      and venue.owner_id is distinct from p_claimant
  ) then
    update private.venue_claim_codes
    set consumed_at = pg_catalog.now()
    where id = v_row.id;
    perform private.venue_claim_audit(p_venue_id, p_claimant, null, 'fail');
    return pg_catalog.jsonb_build_object('status', 'already_claimed');
  end if;

  select
    claim.submitted_document,
    claim.submitted_phone,
    claim.submitted_postal_code,
    claim.submitted_income,
    claim.submitted_address_number
  into v_saved_doc, v_saved_phone, v_saved_cep, v_saved_income, v_saved_number
  from public.venue_claims claim
  where claim.venue_id = p_venue_id
    and claim.claimant_id = p_claimant
    and claim.status = 'pending'
  order by claim.created_at desc
  limit 1;

  v_doc := coalesce(v_doc, v_saved_doc);
  v_phone := coalesce(v_phone, v_saved_phone);
  v_cep := coalesce(v_cep, v_saved_cep);
  v_income := coalesce(v_income, v_saved_income);
  v_number := coalesce(v_number, v_saved_number);

  update public.venues
  set
    owner_id = p_claimant,
    claimed_at = pg_catalog.now(),
    phone = coalesce(phone, v_phone),
    postal_code = coalesce(postal_code, v_cep),
    document_number = coalesce(document_number, v_doc),
    income_value = coalesce(income_value, v_income),
    address_number = case
      when pg_catalog.btrim(address_number) = ''
        then coalesce(v_number, address_number)
      else address_number
    end
  where id = p_venue_id;

  update private.venue_claim_codes
  set consumed_at = pg_catalog.now()
  where id = v_row.id;

  perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
  update public.venue_claims claim
  set
    status = 'rejected',
    reviewed_at = pg_catalog.now()
  where claim.venue_id = p_venue_id
    and claim.status = 'pending'
    and claim.claimant_id is distinct from p_claimant;
  perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);

  perform private.venue_claim_audit(p_venue_id, p_claimant, p_claimant, 'confirm');
  return pg_catalog.jsonb_build_object(
    'status', 'confirmed',
    'venue_id', p_venue_id
  );
end;
$$;

revoke all on function private.confirm_venue_claim_with_fiscal(
  uuid, uuid, text, text, text, text, numeric, text
) from public, anon, authenticated, service_role;

create or replace function private.confirm_venue_claim_code(
  p_venue_id uuid,
  p_claimant uuid,
  p_code text
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select private.confirm_venue_claim_with_fiscal(
    p_venue_id, p_claimant, p_code, null, null, null, null, null
  );
$$;

create or replace function public.confirm_venue_claim_code_fiscal(
  p_venue_id uuid,
  p_claimant uuid,
  p_code text,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select private.confirm_venue_claim_with_fiscal(
    p_venue_id,
    p_claimant,
    p_code,
    p_document,
    p_phone,
    p_postal_code,
    p_income,
    p_address_number
  );
$$;

revoke all on function public.confirm_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, text, numeric, text
) from public, anon, authenticated;
grant execute on function public.confirm_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, text, numeric, text
) to service_role;

comment on function public.confirm_venue_claim_code_fiscal(
  uuid, uuid, text, text, text, text, numeric, text
) is
  'Confirma o código e preenche CEP, telefone, documento e renda que a ficha não tinha.';

create or replace function public.decline_adopt_email_fiscal(
  p_venue_id uuid,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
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
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  return query
  select *
  from public.decline_adopt_email(p_venue_id) as declined;
  perform private.save_manual_venue_claim(
    p_venue_id,
    v_uid,
    'sem acesso ao e-mail oficial',
    p_document,
    p_phone,
    p_postal_code,
    p_income,
    p_address_number
  );
end;
$$;

revoke all on function public.decline_adopt_email_fiscal(
  uuid, text, text, text, numeric, text
) from public, anon;
grant execute on function public.decline_adopt_email_fiscal(
  uuid, text, text, text, numeric, text
) to authenticated, service_role;

comment on function public.decline_adopt_email_fiscal(
  uuid, text, text, text, numeric, text
) is
  'Quem não tem o e-mail oficial pede ao Admin e o pedido leva os dados fiscais.';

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
    perform private.save_manual_venue_claim(
      v_house.id,
      v_uid,
      case
        when v_email is null then 'sem e-mail oficial'
        else 'dono existente'
      end,
      p_document,
      p_phone,
      p_postal_code,
      p_income,
      p_address_number
    );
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

comment on function public.adopt_precreated_venue(
  uuid, text, text, text, text, text, text, text, text, numeric, text
) is
  'Junta a ficha com código do e-mail oficial. Sem e-mail, ou com dono, o pedido ao Admin leva os dados fiscais mesmo se a fila já tinha uma linha vazia.';
