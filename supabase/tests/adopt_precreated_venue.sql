-- Adoção da casa pré-criada. Não fala com o projeto remoto.
-- Dono da plataforma reivindica e não duplica. Dono existente vai ao Admin.
-- Owner nulo também reivindica, dentro de uma transação que desfaz a
-- folga do NOT NULL.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    '11111111-1111-4111-8111-111111111111',
    'adotante-casa@example.com',
    '{"display_name":"Adotante"}'
  ),
  (
    '22222222-2222-4222-8222-222222222222',
    'dono-existente@example.com',
    '{"display_name":"Dono Existente"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('11111111-1111-4111-8111-111111111111', 'Adotante'),
  ('22222222-2222-4222-8222-222222222222', 'Dono Existente')
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  latitude, longitude, status, is_partner, is_test
) values (
  '33333333-3333-4333-8333-333333333333',
  private.catalog_owner_id(),
  'curitiba',
  'Catalise Escape',
  'Centro',
  'Av. Sete de Setembro',
  '2131',
  -25.4284,
  -49.2733,
  'approved',
  true,
  false
);

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, is_partner, is_test, claimed_at
) values (
  '44444444-4444-4444-8444-444444444444',
  '22222222-2222-4222-8222-222222222222',
  'curitiba',
  'Casa Com Dono',
  'Batel',
  'Rua do Dono',
  '10',
  '80020000',
  -25.44,
  -49.29,
  9000,
  'cnpj',
  '19000000000272',
  '41988880002',
  'approved',
  true,
  false,
  now()
);

do $$
declare
  v_uid uuid := '11111111-1111-4111-8111-111111111111';
  v_other uuid := '22222222-2222-4222-8222-222222222222';
  v_free uuid := '33333333-3333-4333-8333-333333333333';
  v_owned uuid := '44444444-4444-4444-8444-444444444444';
  v_before integer;
  v_after integer;
  v_outcome text;
  v_pending boolean;
  v_id uuid;
  v_phone text;
  v_street text;
  v_number text;
  v_neighborhood text;
  v_owner uuid;
  v_status text;
  v_claimed timestamptz;
  v_doc text;
  v_claims integer;
begin
  if has_function_privilege(
    'anon',
    'public.adopt_precreated_venue(uuid, text, text, text, text, text, text, text, text, numeric)',
    'execute'
  ) then
    raise exception 'anon executa a adoção';
  end if;
  if not has_function_privilege(
    'authenticated',
    'public.adopt_precreated_venue(uuid, text, text, text, text, text, text, text, text, numeric)',
    'execute'
  ) then
    raise exception 'authenticated não executa a adoção';
  end if;

  perform set_config('request.jwt.claim.sub', v_uid::text, true);
  select count(*) into v_before from public.venues;

  select result.outcome, result.venue_id, result.pending_admin
    into v_outcome, v_id, v_pending
  from public.adopt_precreated_venue(
    null,
    'Catalise',
    'curitiba',
    'Batel',
    'Rua Que Nao Entra',
    '999',
    '80010-000',
    '(41) 98888-0001',
    '51.230.487/0001-66',
    8000
  ) as result;

  if v_outcome is distinct from 'adopted' or v_id is distinct from v_free then
    raise exception 'nome parecido não adotou a ficha da plataforma: % %', v_outcome, v_id;
  end if;
  if v_pending then
    raise exception 'casa já aprovada voltou para a análise';
  end if;

  select venue.owner_id, venue.phone, venue.street_address, venue.address_number,
         venue.neighborhood, venue.status, venue.claimed_at, venue.document_number
    into v_owner, v_phone, v_street, v_number, v_neighborhood, v_status, v_claimed, v_doc
  from public.venues venue
  where venue.id = v_free;

  if v_owner is distinct from v_uid then
    raise exception 'a conta não virou dona';
  end if;
  if v_phone is distinct from '41988880001' then
    raise exception 'telefone novo não completou o campo vazio: %', v_phone;
  end if;
  if v_doc is distinct from '51230487000166' then
    raise exception 'documento novo não completou o campo vazio: %', v_doc;
  end if;
  if v_street is distinct from 'Av. Sete de Setembro' then
    raise exception 'rua preenchida foi apagada: %', v_street;
  end if;
  if v_number is distinct from '2131' then
    raise exception 'número preenchido foi apagado: %', v_number;
  end if;
  if v_neighborhood is distinct from 'Centro' then
    raise exception 'bairro preenchido foi apagado: %', v_neighborhood;
  end if;
  if v_status is distinct from 'approved' or v_claimed is null then
    raise exception 'status ou claimed_at mudou fora do combinado';
  end if;

  select count(*) into v_after from public.venues;
  if v_before is distinct from v_after then
    raise exception 'a adoção criou duplicata: % -> %', v_before, v_after;
  end if;

  if not exists (
    select 1
    from public.admin_audit_log log
    where log.actor_id = v_uid
      and log.action = 'adopt_precreated_venue'
      and log.target_id = v_free::text
  ) then
    raise exception 'adoção sem admin_audit_log';
  end if;

  select result.outcome
    into v_outcome
  from public.adopt_precreated_venue(
    v_free,
    'Catalise Escape',
    'curitiba',
    'Centro',
    'Av. Sete de Setembro',
    '2131',
    '80010000',
    '41988880001',
    '51230487000166',
    8000
  ) as result;
  if v_outcome is distinct from 'already_yours' then
    raise exception 'segunda adoção não reconheceu o dono: %', v_outcome;
  end if;
  select count(*) into v_after from public.venues;
  if v_before is distinct from v_after then
    raise exception 'segunda adoção criou duplicata';
  end if;

  select count(*) into v_before from public.venues;
  select result.outcome, result.pending_admin
    into v_outcome, v_pending
  from public.adopt_precreated_venue(
    v_owned,
    'Casa Com Dono',
    'curitiba',
    'Batel',
    'Rua Nova',
    '50',
    '80030000',
    '41988880003',
    '19000000000353',
    7000
  ) as result;
  if v_outcome is distinct from 'admin' or not v_pending then
    raise exception 'casa com dono não foi ao Admin: %', v_outcome;
  end if;

  select venue.owner_id into v_owner from public.venues venue where venue.id = v_owned;
  if v_owner is distinct from v_other then
    raise exception 'dono existente foi trocado';
  end if;
  select count(*) into v_claims
  from public.venue_claims claim
  where claim.venue_id = v_owned
    and claim.claimant_id = v_uid
    and claim.status = 'pending';
  if v_claims <> 1 then
    raise exception 'pedido ao Admin não ficou pendente: %', v_claims;
  end if;
  if not exists (
    select 1
    from public.admin_audit_log log
    where log.actor_id = v_uid
      and log.action = 'venue_claim_to_admin'
      and log.target_id = v_owned::text
  ) then
    raise exception 'pedido ao Admin sem admin_audit_log';
  end if;
  select count(*) into v_after from public.venues;
  if v_before is distinct from v_after then
    raise exception 'pedido ao Admin criou duplicata';
  end if;
end $$;

begin;
alter table public.venues alter column owner_id drop not null;
insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  latitude, longitude, status, is_partner, is_test
) values (
  '55555555-5555-4555-8555-555555555555',
  null,
  'curitiba',
  'Casa Oca',
  'Centro',
  'Rua Oca',
  '1',
  -25.43,
  -49.27,
  'pending',
  false,
  false
);
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);
do $$
declare
  v_outcome text;
  v_pending boolean;
  v_owner uuid;
  v_count integer;
begin
  select count(*) into v_count from public.venues;
  select result.outcome, result.pending_admin
    into v_outcome, v_pending
  from public.adopt_precreated_venue(
    '55555555-5555-4555-8555-555555555555',
    'Casa Oca',
    'curitiba',
    'Centro',
    'Rua Oca',
    '1',
    '80040000',
    '41988880004',
    '19000000000434',
    6000
  ) as result;
  if v_outcome is distinct from 'adopted' then
    raise exception 'dono nulo não reivindicou: %', v_outcome;
  end if;
  if not v_pending then
    raise exception 'casa pendente foi aprovada sozinha';
  end if;
  select venue.owner_id
    into v_owner
  from public.venues venue
  where venue.id = '55555555-5555-4555-8555-555555555555';
  if v_owner is distinct from '11111111-1111-4111-8111-111111111111' then
    raise exception 'dono nulo não passou para a conta';
  end if;
  if (select count(*) from public.venues) <> v_count then
    raise exception 'dono nulo criou duplicata';
  end if;
end $$;
rollback;

select set_config('request.jwt.claim.sub', '', true);
