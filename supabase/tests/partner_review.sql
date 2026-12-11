-- Aprovar um cadastro pendente marca a casa como parceira.
-- O dono não consegue ligar is_partner nem trocar a logo.
-- A casa do catálogo só entra na vitrine quando o Admin aprova a reivindicação.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values (
  'ee111111-1111-4111-8111-111111111111',
  'admin-parceira@example.com',
  '{"display_name":"Admin Parceira"}'
), (
  'ee222222-2222-4222-8222-222222222222',
  'dono-parceira@example.com',
  '{"display_name":"Dono Parceira"}'
), (
  'ee444444-4444-4444-8444-444444444444',
  'reivindica-catalogo@example.com',
  '{"display_name":"Reivindica Catalogo"}'
)
on conflict (id) do nothing;

insert into public.admins (user_id)
values ('ee111111-1111-4111-8111-111111111111')
on conflict (user_id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, is_partner
) values (
  'ee311111-1111-4111-8111-111111111111',
  'ee222222-2222-4222-8222-222222222222',
  'curitiba', 'Casa Nova Parceira', 'Centro', 'Rua Nova', '10',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '29292929000192', '4191999001',
  'pending', false
);

do $$
begin
  if (select is_partner from public.venues where id = 'ee311111-1111-4111-8111-111111111111') then
    raise exception 'casa nova nao pode nascer parceira';
  end if;
end $$;

begin;
select set_config('request.jwt.claim.sub', 'ee222222-2222-4222-8222-222222222222', true);
select set_config('request.jwt.claim.aal', 'aal1', true);

update public.venues
set is_partner = true, logo_asset = 'assets/hack.png', logo_on_dark = true
where id = 'ee311111-1111-4111-8111-111111111111';

do $$
declare
  v_partner boolean;
  v_logo text;
begin
  select is_partner, logo_asset
    into v_partner, v_logo
  from public.venues
  where id = 'ee311111-1111-4111-8111-111111111111';
  if v_partner or v_logo <> '' then
    raise exception 'dono alterou parceira ou logo: % %', v_partner, v_logo;
  end if;
end $$;
commit;

begin;
select set_config('request.jwt.claim.sub', 'ee111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal2', true);

do $$
declare
  v_review jsonb;
  v_partner boolean;
  v_status text;
  v_audit integer;
begin
  v_review := public.admin_review_venue(
    'ee311111-1111-4111-8111-111111111111', 'approved'
  );
  if v_review ->> 'status' <> 'approved' or (v_review ->> 'is_partner')::boolean is not true then
    raise exception 'aprovacao nao marcou parceira: %', v_review;
  end if;
  select status, is_partner
    into v_status, v_partner
  from public.venues
  where id = 'ee311111-1111-4111-8111-111111111111';
  if v_status <> 'approved' or not v_partner then
    raise exception 'casa aprovada ficou de fora da home: % %', v_status, v_partner;
  end if;
  select count(*) into v_audit
  from public.admin_audit_log
  where action = 'review_venue'
    and target_id = 'ee311111-1111-4111-8111-111111111111'
    and (after_state ->> 'is_partner')::boolean is true;
  if v_audit < 1 then
    raise exception 'auditoria da aprovacao nao registrou is_partner';
  end if;
end $$;
commit;

do $$
begin
  begin
    insert into public.groups (price_cents)
    values (null);
    raise exception 'grupo sem preco foi aceito';
  exception
    when others then
      if sqlerrm not like '%price unavailable%' then
        raise;
      end if;
  end;
end $$;

insert into public.venue_catalog (
  id, name, city_name, state_code, city_id, address,
  source, source_url, name_normalized, city_normalized
) values (
  'ee511111-1111-4111-8111-111111111111',
  'Casa Catalogo Nova',
  'Curitiba',
  'PR',
  'curitiba',
  'Rua Publica',
  'teste',
  'https://example.com/casa-catalogo',
  public.normalize_venue_name('Casa Catalogo Nova'),
  'curitiba'
);

begin;
select set_config('request.jwt.claim.sub', 'ee444444-4444-4444-8444-444444444444', true);
select set_config('request.jwt.claim.aal', 'aal1', true);

select public.submit_catalog_claim(
  'ee511111-1111-4111-8111-111111111111',
  '90909090000190',
  '4198888777',
  '80010010',
  5000,
  '12'
) as claim_id \gset

do $$
declare
  v_partner boolean;
  v_status text;
  v_claimed timestamptz;
  v_owner uuid;
begin
  select venue.is_partner, venue.status, venue.claimed_at, venue.owner_id
    into v_partner, v_status, v_claimed, v_owner
  from public.venue_catalog catalog
  join public.venues venue on venue.id = catalog.venue_id
  where catalog.id = 'ee511111-1111-4111-8111-111111111111';
  if v_partner or v_status <> 'pending' or v_claimed is not null then
    raise exception 'catalogo apareceu antes da aprovacao: % % %', v_partner, v_status, v_claimed;
  end if;
  if v_owner is distinct from private.catalog_owner_id() then
    raise exception 'catalogo saiu do dono tecnico: %', v_owner;
  end if;
end $$;
commit;

begin;
select set_config('request.jwt.claim.sub', 'ee111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal2', true);

select public.admin_review_venue_claim(:'claim_id'::uuid, 'approved');

do $$
declare
  v_partner boolean;
  v_status text;
  v_suspended timestamptz;
  v_test boolean;
  v_catalog boolean;
begin
  select venue.is_partner, venue.status, venue.suspended_at, venue.is_test, catalog.is_partner
    into v_partner, v_status, v_suspended, v_test, v_catalog
  from public.venue_catalog catalog
  join public.venues venue on venue.id = catalog.venue_id
  where catalog.id = 'ee511111-1111-4111-8111-111111111111';
  if not v_partner or v_status <> 'approved' or v_suspended is not null or v_test then
    raise exception 'casa aprovada nao entra na vitrine: % % % %',
      v_partner, v_status, v_suspended, v_test;
  end if;
  if not v_catalog then
    raise exception 'catalogo nao marcou a parceira aprovada';
  end if;
end $$;
commit;
