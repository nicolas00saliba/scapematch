-- Regressão: fonte suspensa, desativada ou pending não adota a rede.
-- Ficha pré-criada suspensa ou desativada não é oferecida nem adotada.
-- Não fala com o projeto remoto.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'c1111111-1111-4111-8111-111111111111',
    'dono-rede-guarda@example.com',
    '{"display_name":"Dono Guarda"}'
  )
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, phone, latitude, longitude, status, is_partner, is_test,
  network_key, document_kind, document_number, income_value, company_type,
  claimed_at
) values
  (
    'd1111111-1111-4111-8111-111111111101',
    'c1111111-1111-4111-8111-111111111111',
    'curitiba', 'Guarda Fonte Suspensa', 'Centro', 'Rua A', '1',
    '80010001', '41988881001', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-fonte', 'cnpj', '29190000001191', 8000, 'LIMITED',
    pg_catalog.now()
  ),
  (
    'd1111111-1111-4111-8111-111111111102',
    'c1111111-1111-4111-8111-111111111111',
    'curitiba', 'Guarda Fonte Desativada', 'Centro', 'Rua B', '2',
    '80010002', '41988881002', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-fonte', 'cnpj', '29190000001191', 8000, 'LIMITED',
    pg_catalog.now()
  ),
  (
    'd1111111-1111-4111-8111-111111111103',
    'c1111111-1111-4111-8111-111111111111',
    'curitiba', 'Guarda Fonte Pending', 'Centro', 'Rua C', '3',
    '80010003', '41988881003', -25.43, -49.27, 'pending', true, false,
    'rede-guarda-fonte', 'cnpj', '29190000001191', 8000, 'LIMITED',
    pg_catalog.now()
  ),
  (
    'd1111111-1111-4111-8111-111111111104',
    'c1111111-1111-4111-8111-111111111111',
    'curitiba', 'Guarda Fonte Ok', 'Centro', 'Rua D', '4',
    '80010004', '41988881004', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-extra', 'cnpj', '29190000001272', 8000, 'LIMITED',
    pg_catalog.now()
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, phone, latitude, longitude, status, is_partner, is_test,
  network_key
) values
  (
    'd1111111-1111-4111-8111-111111111201',
    private.catalog_owner_id(),
    'curitiba', 'Guarda Extra Livre', 'Centro', 'Rua E', '5',
    '80010005', '41988881005', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-fonte'
  ),
  (
    'd1111111-1111-4111-8111-111111111202',
    private.catalog_owner_id(),
    'curitiba', 'Guarda Extra Suspensa', 'Centro', 'Rua F', '6',
    '80010006', '41988881006', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-extra'
  ),
  (
    'd1111111-1111-4111-8111-111111111203',
    private.catalog_owner_id(),
    'curitiba', 'Guarda Extra Desativada', 'Centro', 'Rua G', '7',
    '80010007', '41988881007', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-extra'
  ),
  (
    'd1111111-1111-4111-8111-111111111204',
    private.catalog_owner_id(),
    'curitiba', 'Guarda Extra Livre 2', 'Centro', 'Rua H', '8',
    '80010008', '41988881008', -25.43, -49.27, 'approved', true, false,
    'rede-guarda-extra'
  );

update public.venues
set suspended_at = pg_catalog.now()
where id in (
  'd1111111-1111-4111-8111-111111111101',
  'd1111111-1111-4111-8111-111111111202'
);

update public.venues
set deactivated_at = pg_catalog.now()
where id in (
  'd1111111-1111-4111-8111-111111111102',
  'd1111111-1111-4111-8111-111111111203'
);

do $$
declare
  v_owner uuid := 'c1111111-1111-4111-8111-111111111111';
  v_suspended uuid := 'd1111111-1111-4111-8111-111111111101';
  v_deactivated uuid := 'd1111111-1111-4111-8111-111111111102';
  v_pending uuid := 'd1111111-1111-4111-8111-111111111103';
  v_ok uuid := 'd1111111-1111-4111-8111-111111111104';
  v_extra_livre uuid := 'd1111111-1111-4111-8111-111111111201';
  v_extra_suspensa uuid := 'd1111111-1111-4111-8111-111111111202';
  v_extra_desativada uuid := 'd1111111-1111-4111-8111-111111111203';
  v_extra_ok uuid := 'd1111111-1111-4111-8111-111111111204';
  v_failed boolean;
  v_list uuid[];
  v_owner_now uuid;
  v_claimed timestamptz;
begin
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);

  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_suspended,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_extra_livre)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'fonte suspensa adotou a rede';
  end if;

  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_deactivated,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_extra_livre)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'fonte desativada adotou a rede';
  end if;

  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_pending,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_extra_livre)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'fonte pending adotou a rede';
  end if;

  select owner_id, claimed_at into v_owner_now, v_claimed
  from public.venues where id = v_extra_livre;
  if v_owner_now is distinct from private.catalog_owner_id()
    or v_claimed is not null
  then
    raise exception 'fonte indisponivel alterou a extra livre';
  end if;

  select coalesce(array_agg(listed.venue_id order by listed.venue_name), '{}')
    into v_list
  from public.list_unclaimed_network_units(v_ok) as listed;
  if v_extra_suspensa = any (v_list) then
    raise exception 'extra suspensa apareceu na lista';
  end if;
  if v_extra_desativada = any (v_list) then
    raise exception 'extra desativada apareceu na lista';
  end if;
  if v_list is distinct from array[v_extra_ok] then
    raise exception 'lista das extras veio %', v_list;
  end if;

  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_ok,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_extra_suspensa)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'adotou extra suspensa';
  end if;

  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_ok,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_extra_desativada)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'adotou extra desativada';
  end if;

  select owner_id, claimed_at into v_owner_now, v_claimed
  from public.venues where id = v_extra_suspensa;
  if v_claimed is not null then
    raise exception 'extra suspensa foi reivindicada';
  end if;
  select owner_id, claimed_at into v_owner_now, v_claimed
  from public.venues where id = v_extra_desativada;
  if v_claimed is not null then
    raise exception 'extra desativada foi reivindicada';
  end if;
end $$;
