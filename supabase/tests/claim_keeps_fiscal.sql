-- Dados fiscais no pedido de casa pré-criada.
-- A fila manual grava submitted_*. Aprovar não estoura venues_claimed_requires_fiscal.
-- O código por e-mail também leva CEP, telefone, documento e renda para a casa.
-- Não fala com o projeto remoto.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'c1a10000-0000-4000-8000-000000000001',
    'fiscal-manual@example.com',
    '{"display_name":"Fiscal Manual"}'
  ),
  (
    'c1a10000-0000-4000-8000-000000000002',
    'fiscal-vazio@example.com',
    '{"display_name":"Fiscal Vazio"}'
  ),
  (
    'c1a10000-0000-4000-8000-000000000003',
    'fiscal-codigo@example.com',
    '{"display_name":"Fiscal Codigo"}'
  ),
  (
    'c1a10000-0000-4000-8000-000000000004',
    'fiscal-abort@example.com',
    '{"display_name":"Fiscal Abort"}'
  ),
  (
    'c1a10000-0000-4000-8000-000000000005',
    'fiscal-decline@example.com',
    '{"display_name":"Fiscal Decline"}'
  ),
  (
    'c1a10000-0000-4000-8000-000000000006',
    'fiscal-confirm@example.com',
    '{"display_name":"Fiscal Confirm"}'
  ),
  (
    'c1a10000-0000-4000-8000-000000000099',
    'fiscal-admin@example.com',
    '{"display_name":"Fiscal Admin"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('c1a10000-0000-4000-8000-000000000001', 'Fiscal Manual'),
  ('c1a10000-0000-4000-8000-000000000002', 'Fiscal Vazio'),
  ('c1a10000-0000-4000-8000-000000000003', 'Fiscal Codigo'),
  ('c1a10000-0000-4000-8000-000000000004', 'Fiscal Abort'),
  ('c1a10000-0000-4000-8000-000000000005', 'Fiscal Decline'),
  ('c1a10000-0000-4000-8000-000000000006', 'Fiscal Confirm'),
  ('c1a10000-0000-4000-8000-000000000099', 'Fiscal Admin')
on conflict (id) do nothing;

insert into public.admins (user_id)
values ('c1a10000-0000-4000-8000-000000000099')
on conflict (user_id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  latitude, longitude, status, is_partner, is_test
) values
  (
    'c1a10000-0000-4000-8000-000000000011',
    private.catalog_owner_id(),
    'curitiba',
    'Minos Sem Contato',
    'Centro',
    'Av. Sete de Setembro',
    'S/N',
    -25.4284,
    -49.2733,
    'approved',
    true,
    false
  ),
  (
    'c1a10000-0000-4000-8000-000000000012',
    private.catalog_owner_id(),
    'curitiba',
    'Minos Fila Vazia',
    'Centro',
    'Rua da Fila',
    'S/N',
    -25.429,
    -49.274,
    'approved',
    true,
    false
  ),
  (
    'c1a10000-0000-4000-8000-000000000015',
    private.catalog_owner_id(),
    'curitiba',
    'Minos Sem Email Decline',
    'Centro',
    'Rua do Decline',
    'S/N',
    -25.431,
    -49.276,
    'approved',
    true,
    false
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  latitude, longitude, status, is_partner, is_test, official_email
) values
  (
    'c1a10000-0000-4000-8000-000000000013',
    private.catalog_owner_id(),
    'curitiba',
    'Minos Com Email',
    'Centro',
    'Rua do Codigo',
    'S/N',
    -25.432,
    -49.277,
    'approved',
    true,
    false,
    'oficial@minos.example'
  ),
  (
    'c1a10000-0000-4000-8000-000000000014',
    private.catalog_owner_id(),
    'curitiba',
    'Minos Abort Email',
    'Centro',
    'Rua do Abort',
    'S/N',
    -25.433,
    -49.278,
    'approved',
    true,
    false,
    'abort@minos.example'
  ),
  (
    'c1a10000-0000-4000-8000-000000000016',
    private.catalog_owner_id(),
    'curitiba',
    'Minos Confirma Email',
    'Centro',
    'Rua da Confirmacao',
    'S/N',
    -25.434,
    -49.279,
    'approved',
    true,
    false,
    'confirma@minos.example'
  );

do $$
begin
  if has_function_privilege(
    'authenticated',
    'public.issue_adopt_code_fiscal(uuid, uuid, text, text, text, numeric, text)',
    'execute'
  ) then
    raise exception 'authenticated emite o código fiscal';
  end if;
  if not has_function_privilege(
    'service_role',
    'public.issue_adopt_code_fiscal(uuid, uuid, text, text, text, numeric, text)',
    'execute'
  ) then
    raise exception 'service_role não emite o código fiscal';
  end if;
  if not has_function_privilege(
    'authenticated',
    'public.decline_adopt_email_fiscal(uuid, text, text, text, numeric, text)',
    'execute'
  ) then
    raise exception 'authenticated não pede a fila com os dados fiscais';
  end if;
end $$;

-- Sem e-mail oficial: o pedido nasce com os submitted_*.
do $$
declare
  v_status text;
  v_doc text;
  v_phone text;
  v_cep text;
  v_income numeric;
  v_number text;
  v_note text;
  v_pending uuid;
begin
  v_status := public.issue_adopt_code_fiscal(
    'c1a10000-0000-4000-8000-000000000011',
    'c1a10000-0000-4000-8000-000000000001',
    '71.010.060/8001-71',
    '(41) 98888-1001',
    '80010-000',
    8000,
    '120'
  ) ->> 'status';
  if v_status is distinct from 'manual' then
    raise exception 'sem e-mail não foi para a fila: %', v_status;
  end if;
  select
    claim.submitted_document,
    claim.submitted_phone,
    claim.submitted_postal_code,
    claim.submitted_income,
    claim.submitted_address_number,
    claim.note,
    claim.pending_venue_id
  into v_doc, v_phone, v_cep, v_income, v_number, v_note, v_pending
  from public.venue_claims claim
  where claim.venue_id = 'c1a10000-0000-4000-8000-000000000011'
    and claim.claimant_id = 'c1a10000-0000-4000-8000-000000000001'
    and claim.status = 'pending';
  if v_doc is distinct from '71010060800171'
    or v_phone is distinct from '41988881001'
    or v_cep is distinct from '80010000'
    or v_income is distinct from 8000
    or v_number is distinct from '120'
    or v_note is distinct from 'Sem contato oficial no perfil.'
    or v_pending is not null
  then
    raise exception
      'fila manual perdeu os dados: % % % % % %',
      v_doc, v_phone, v_cep, v_income, v_number, v_note;
  end if;
end $$;

-- A fila já existia vazia. O OK seguinte completa os submitted_*.
do $$
declare
  v_status text;
  v_outcome text;
  v_doc text;
  v_phone text;
  v_cep text;
  v_income numeric;
  v_number text;
begin
  v_status := private.issue_adopt_code(
    'c1a10000-0000-4000-8000-000000000012',
    'c1a10000-0000-4000-8000-000000000002'
  ) ->> 'status';
  if v_status is distinct from 'manual' then
    raise exception 'fila vazia não abriu: %', v_status;
  end if;
  select claim.submitted_document
    into v_doc
  from public.venue_claims claim
  where claim.venue_id = 'c1a10000-0000-4000-8000-000000000012'
    and claim.status = 'pending';
  if v_doc is not null then
    raise exception 'o pedido vazio já tinha documento';
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'c1a10000-0000-4000-8000-000000000002',
    true
  );
  select result.outcome
    into v_outcome
  from public.adopt_precreated_venue(
    'c1a10000-0000-4000-8000-000000000012',
    'Minos Fila Vazia',
    'curitiba',
    'Centro',
    'Rua da Fila',
    '77',
    '80020-000',
    '(41) 98888-1002',
    '71.010.060/8001-72',
    9000,
    null
  ) as result;
  if v_outcome is distinct from 'admin' then
    raise exception 'pedido vazio não ficou no Admin: %', v_outcome;
  end if;
  select
    claim.submitted_document,
    claim.submitted_phone,
    claim.submitted_postal_code,
    claim.submitted_income,
    claim.submitted_address_number
  into v_doc, v_phone, v_cep, v_income, v_number
  from public.venue_claims claim
  where claim.venue_id = 'c1a10000-0000-4000-8000-000000000012'
    and claim.status = 'pending';
  if v_doc is distinct from '71010060800172'
    or v_phone is distinct from '41988881002'
    or v_cep is distinct from '80020000'
    or v_income is distinct from 9000
    or v_number is distinct from '77'
  then
    raise exception
      'o OK não completou a fila vazia: % % % % %',
      v_doc, v_phone, v_cep, v_income, v_number;
  end if;
end $$;

-- Código do e-mail oficial grava os quatro campos na casa.
do $$
declare
  v_issued jsonb;
  v_code text;
  v_outcome text;
  v_phone text;
  v_cep text;
  v_doc text;
  v_income numeric;
  v_owner uuid;
  v_claimed timestamptz;
begin
  v_issued := private.issue_adopt_code(
    'c1a10000-0000-4000-8000-000000000013',
    'c1a10000-0000-4000-8000-000000000003'
  );
  if v_issued ->> 'status' is distinct from 'otp' then
    raise exception 'e-mail oficial não emitiu código: %', v_issued ->> 'status';
  end if;
  v_code := v_issued ->> 'code';
  perform set_config(
    'request.jwt.claim.sub',
    'c1a10000-0000-4000-8000-000000000003',
    true
  );
  select result.outcome
    into v_outcome
  from public.adopt_precreated_venue(
    'c1a10000-0000-4000-8000-000000000013',
    'Minos Com Email',
    'curitiba',
    'Centro',
    'Rua do Codigo',
    '15',
    '80030-000',
    '(41) 98888-1003',
    '71.010.060/8001-73',
    7000,
    v_code
  ) as result;
  if v_outcome is distinct from 'adopted' then
    raise exception 'código oficial não adotou: %', v_outcome;
  end if;
  select
    venue.owner_id,
    venue.phone,
    venue.postal_code,
    venue.document_number,
    venue.income_value,
    venue.claimed_at
  into v_owner, v_phone, v_cep, v_doc, v_income, v_claimed
  from public.venues venue
  where venue.id = 'c1a10000-0000-4000-8000-000000000013';
  if v_owner is distinct from 'c1a10000-0000-4000-8000-000000000003'
    or v_phone is distinct from '41988881003'
    or v_cep is distinct from '80030000'
    or v_doc is distinct from '71010060800173'
    or v_income is distinct from 7000
    or v_claimed is null
  then
    raise exception
      'adoção por código perdeu o fiscal: % % % %',
      v_phone, v_cep, v_doc, v_income;
  end if;
end $$;

-- O envio do código falhou: o abort grava os dados na fila.
do $$
declare
  v_issued jsonb;
  v_status text;
  v_doc text;
  v_phone text;
  v_cep text;
  v_income numeric;
  v_number text;
begin
  v_issued := private.issue_adopt_code(
    'c1a10000-0000-4000-8000-000000000014',
    'c1a10000-0000-4000-8000-000000000004'
  );
  if v_issued ->> 'status' is distinct from 'otp' then
    raise exception 'abort não tinha código: %', v_issued ->> 'status';
  end if;
  v_status := public.abort_venue_claim_code_fiscal(
    (v_issued ->> 'code_id')::uuid,
    'c1a10000-0000-4000-8000-000000000004',
    '71010060800174',
    '41988881004',
    '80040000',
    6000,
    '44'
  ) ->> 'status';
  if v_status is distinct from 'manual' then
    raise exception 'abort não foi para a fila: %', v_status;
  end if;
  select
    claim.submitted_document,
    claim.submitted_phone,
    claim.submitted_postal_code,
    claim.submitted_income,
    claim.submitted_address_number
  into v_doc, v_phone, v_cep, v_income, v_number
  from public.venue_claims claim
  where claim.venue_id = 'c1a10000-0000-4000-8000-000000000014'
    and claim.status = 'pending';
  if v_doc is distinct from '71010060800174'
    or v_phone is distinct from '41988881004'
    or v_cep is distinct from '80040000'
    or v_income is distinct from 6000
    or v_number is distinct from '44'
  then
    raise exception
      'abort perdeu os dados: % % % % %',
      v_doc, v_phone, v_cep, v_income, v_number;
  end if;
end $$;

-- Quem não tem o e-mail também manda os dados.
do $$
declare
  v_outcome text;
  v_doc text;
  v_phone text;
  v_cep text;
  v_income numeric;
  v_number text;
begin
  perform set_config(
    'request.jwt.claim.sub',
    'c1a10000-0000-4000-8000-000000000005',
    true
  );
  select result.outcome
    into v_outcome
  from public.decline_adopt_email_fiscal(
    'c1a10000-0000-4000-8000-000000000015',
    '71010060800175',
    '41988881005',
    '80050000',
    5000,
    '55'
  ) as result;
  if v_outcome is distinct from 'admin' then
    raise exception 'decline não foi ao Admin: %', v_outcome;
  end if;
  select
    claim.submitted_document,
    claim.submitted_phone,
    claim.submitted_postal_code,
    claim.submitted_income,
    claim.submitted_address_number
  into v_doc, v_phone, v_cep, v_income, v_number
  from public.venue_claims claim
  where claim.venue_id = 'c1a10000-0000-4000-8000-000000000015'
    and claim.status = 'pending';
  if v_doc is distinct from '71010060800175'
    or v_phone is distinct from '41988881005'
    or v_cep is distinct from '80050000'
    or v_income is distinct from 5000
    or v_number is distinct from '55'
  then
    raise exception
      'decline perdeu os dados: % % % % %',
      v_doc, v_phone, v_cep, v_income, v_number;
  end if;
end $$;

-- Código da reivindicação antiga também preenche a casa no mesmo update.
do $$
declare
  v_issued jsonb;
  v_status text;
  v_phone text;
  v_cep text;
  v_doc text;
  v_income numeric;
  v_owner uuid;
begin
  v_issued := private.issue_venue_claim_code(
    'c1a10000-0000-4000-8000-000000000016',
    'c1a10000-0000-4000-8000-000000000006'
  );
  if v_issued ->> 'status' is distinct from 'otp' then
    raise exception 'reivindicação com e-mail não emitiu código: %', v_issued ->> 'status';
  end if;
  v_status := public.confirm_venue_claim_code_fiscal(
    'c1a10000-0000-4000-8000-000000000016',
    'c1a10000-0000-4000-8000-000000000006',
    v_issued ->> 'code',
    '71010060800176',
    '41988881006',
    '80060000',
    4000,
    '66'
  ) ->> 'status';
  if v_status is distinct from 'confirmed' then
    raise exception 'confirmação fiscal falhou: %', v_status;
  end if;
  select
    venue.owner_id,
    venue.phone,
    venue.postal_code,
    venue.document_number,
    venue.income_value
  into v_owner, v_phone, v_cep, v_doc, v_income
  from public.venues venue
  where venue.id = 'c1a10000-0000-4000-8000-000000000016';
  if v_owner is distinct from 'c1a10000-0000-4000-8000-000000000006'
    or v_phone is distinct from '41988881006'
    or v_cep is distinct from '80060000'
    or v_doc is distinct from '71010060800176'
    or v_income is distinct from 4000
  then
    raise exception
      'confirmação por código perdeu o fiscal: % % % %',
      v_phone, v_cep, v_doc, v_income;
  end if;
end $$;

-- Aprovar os três pedidos manuais não viola venues_claimed_requires_fiscal.
begin;
select set_config(
  'request.jwt.claim.sub',
  'c1a10000-0000-4000-8000-000000000099',
  true
);
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;
select public.admin_review_venue_claim(claim.id, 'approved')
from public.venue_claims claim
where claim.venue_id in (
  'c1a10000-0000-4000-8000-000000000011',
  'c1a10000-0000-4000-8000-000000000012',
  'c1a10000-0000-4000-8000-000000000014',
  'c1a10000-0000-4000-8000-000000000015'
)
  and claim.status = 'pending';
commit;

do $$
declare
  v_bad integer;
begin
  select count(*)
    into v_bad
  from public.venues venue
  where venue.id in (
    'c1a10000-0000-4000-8000-000000000011',
    'c1a10000-0000-4000-8000-000000000012',
    'c1a10000-0000-4000-8000-000000000014',
    'c1a10000-0000-4000-8000-000000000015'
  )
    and (
      venue.claimed_at is null
      or venue.postal_code is null
      or venue.phone is null
      or venue.document_number is null
      or venue.income_value is null
      or venue.owner_id = private.catalog_owner_id()
    );
  if v_bad <> 0 then
    raise exception 'aprovar não completou o fiscal de % casas', v_bad;
  end if;
end $$;
