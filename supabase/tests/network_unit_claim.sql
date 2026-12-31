-- Rede pré-cadastrada: reivindica 1 unidade e adota as outras 3.
-- Outra rede, unidade já reivindicada, quem não é dono, CEP/telefone
-- faltando e casa sem rede. Não fala com o projeto remoto.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'a1111111-1111-4111-8111-111111111111',
    'dono-rede@example.com',
    '{"display_name":"Dono Rede"}'
  ),
  (
    'a2222222-2222-4222-8222-222222222222',
    'outro-rede@example.com',
    '{"display_name":"Outro Rede"}'
  ),
  (
    'a3333333-3333-4333-8333-333333333333',
    'admin-rede@example.com',
    '{"display_name":"Admin Rede"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('a1111111-1111-4111-8111-111111111111', 'Dono Rede'),
  ('a2222222-2222-4222-8222-222222222222', 'Outro Rede'),
  ('a3333333-3333-4333-8333-333333333333', 'Admin Rede')
on conflict (id) do nothing;

insert into public.admins (user_id)
values ('a3333333-3333-4333-8333-333333333333')
on conflict (user_id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, phone, latitude, longitude, status, is_partner, is_test,
  network_key
) values
  (
    'b1111111-1111-4111-8111-111111111101',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Teste Unidade 1', 'Asa Sul', 'Shopping 1', '1',
    '70000001', '61988880001', -15.79, -47.88, 'approved', true, false,
    'rede-teste-quatro'
  ),
  (
    'b1111111-1111-4111-8111-111111111102',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Teste Unidade 2', 'Guara', 'Shopping 2', '2',
    '70000002', '61988880002', -15.83, -47.95, 'approved', true, false,
    'rede-teste-quatro'
  ),
  (
    'b1111111-1111-4111-8111-111111111103',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Teste Unidade 3', 'Taguatinga', 'Shopping 3', '3',
    null, null, -15.84, -48.04, 'approved', true, false,
    'rede-teste-quatro'
  ),
  (
    'b1111111-1111-4111-8111-111111111104',
    private.catalog_owner_id(),
    'ribeirao-preto-sp', 'Rede Teste Unidade 4', 'Higienopolis', 'Shopping 4', '4',
    '14000004', null, -21.18, -47.80, 'approved', true, false,
    'rede-teste-quatro'
  ),
  (
    'b1111111-1111-4111-8111-111111111201',
    private.catalog_owner_id(),
    'curitiba', 'Outra Rede Unidade', 'Centro', 'Rua Outra', '10',
    '80010010', '41988880010', -25.43, -49.27, 'approved', true, false,
    'rede-teste-outra'
  ),
  (
    'b1111111-1111-4111-8111-111111111301',
    'a2222222-2222-4222-8222-222222222222',
    'brasilia-df', 'Rede Teste Ja Reivindicada', 'Asa Norte', 'Shopping 5', '5',
    '70000005', '61988880005', -15.78, -47.89, 'approved', true, false,
    'rede-teste-quatro'
  ),
  (
    'b1111111-1111-4111-8111-111111111401',
    private.catalog_owner_id(),
    'curitiba', 'Casa Sem Rede', 'Centro', 'Rua Sem Rede', '20',
    '80010020', '41988880020', -25.43, -49.27, 'approved', true, false,
    null
  ),
  (
    'b1111111-1111-4111-8111-111111111105',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Teste Unidade 5', 'Asa Sul', 'Shopping 5b', '6',
    '70000006', '61988880006', -15.80, -47.89, 'approved', true, false,
    'rede-teste-quatro'
  );

update public.venues
set
  document_kind = 'cnpj',
  document_number = '29190000000991',
  income_value = 7000,
  claimed_at = pg_catalog.now(),
  company_type = 'MEI'
where id = 'b1111111-1111-4111-8111-111111111301';

do $$
declare
  v_owner uuid := 'a1111111-1111-4111-8111-111111111111';
  v_other uuid := 'a2222222-2222-4222-8222-222222222222';
  v_admin uuid := 'a3333333-3333-4333-8333-333333333333';
  v_u1 uuid := 'b1111111-1111-4111-8111-111111111101';
  v_u2 uuid := 'b1111111-1111-4111-8111-111111111102';
  v_u3 uuid := 'b1111111-1111-4111-8111-111111111103';
  v_u4 uuid := 'b1111111-1111-4111-8111-111111111104';
  v_other_net uuid := 'b1111111-1111-4111-8111-111111111201';
  v_taken uuid := 'b1111111-1111-4111-8111-111111111301';
  v_solo uuid := 'b1111111-1111-4111-8111-111111111401';
  v_count integer;
  v_ids uuid[];
  v_owner_now uuid;
  v_claimed timestamptz;
  v_doc text;
  v_income numeric;
  v_company text;
  v_cep text;
  v_phone text;
  v_kind text;
  v_list uuid[];
  v_needs_cep boolean;
  v_needs_phone boolean;
  v_out jsonb;
  v_sig_list text := 'public.list_unclaimed_network_units(uuid)';
  v_sig_adopt text := 'public.adopt_network_units(uuid, jsonb)';
  v_failed boolean;
begin
  if has_function_privilege('anon', v_sig_list, 'execute')
    or has_function_privilege('anon', v_sig_adopt, 'execute')
  then
    raise exception 'anon executa a adoção da rede';
  end if;
  if not has_function_privilege('authenticated', v_sig_list, 'execute')
    or not has_function_privilege('authenticated', v_sig_adopt, 'execute')
  then
    raise exception 'authenticated não executa a adoção da rede';
  end if;

  -- Primeira unidade reivindicada pelo dono, com dados fiscais.
  update public.venues
  set
    owner_id = v_owner,
    claimed_at = pg_catalog.now(),
    document_kind = 'cnpj',
    document_number = '29190000000891',
    income_value = 9100,
    company_type = 'LIMITED',
    postal_code = '70000001',
    phone = '61988880001'
  where id = v_u1;

  update public.venues
  set
    owner_id = v_owner,
    claimed_at = pg_catalog.now(),
    document_kind = 'cnpj',
    document_number = '29190000000791',
    income_value = 5000,
    postal_code = '80010020',
    phone = '41988880020'
  where id = v_solo;

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);

  select coalesce(array_agg(listed.venue_id order by listed.venue_name), '{}')
    into v_list
  from public.list_unclaimed_network_units(v_u1) as listed;

  if v_list is distinct from array[v_u2, v_u3, v_u4, 'b1111111-1111-4111-8111-111111111105'::uuid] then
    raise exception 'lista da rede veio %', v_list;
  end if;
  if v_other_net = any (v_list) then
    raise exception 'unidade de outra rede apareceu';
  end if;
  if v_taken = any (v_list) then
    raise exception 'unidade já reivindicada apareceu';
  end if;

  select listed.needs_postal_code, listed.needs_phone
    into v_needs_cep, v_needs_phone
  from public.list_unclaimed_network_units(v_u1) as listed
  where listed.venue_id = v_u3;
  if v_needs_cep is not true or v_needs_phone is not true then
    raise exception 'unidade 3 deveria pedir CEP e telefone';
  end if;

  select listed.needs_postal_code, listed.needs_phone
    into v_needs_cep, v_needs_phone
  from public.list_unclaimed_network_units(v_u1) as listed
  where listed.venue_id = v_u4;
  if v_needs_cep is true or v_needs_phone is not true then
    raise exception 'unidade 4 deveria pedir só o telefone';
  end if;

  select count(*) into v_count
  from public.list_unclaimed_network_units(v_solo);
  if v_count <> 0 then
    raise exception 'casa sem rede ofereceu % unidades', v_count;
  end if;

  -- Sem CEP/telefone da unidade 3, a adoção recusa e nada muda.
  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_u1,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_u3)
      )
    );
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%dados incompletos%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'unidade sem CEP/telefone foi adotada';
  end if;
  select owner_id, claimed_at into v_owner_now, v_claimed
  from public.venues where id = v_u3;
  if v_owner_now is distinct from private.catalog_owner_id()
    or v_claimed is not null
  then
    raise exception 'falha de CEP alterou a unidade 3';
  end if;

  -- Unidade já reivindicada por outra conta não entra.
  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_u1,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_taken)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'adotou unidade já reivindicada';
  end if;
  select owner_id into v_owner_now from public.venues where id = v_taken;
  if v_owner_now is distinct from v_other then
    raise exception 'unidade de outro dono mudou';
  end if;

  -- Unidade de outra rede não entra.
  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_u1,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'venue_id', v_other_net,
          'postal_code', '80010010',
          'phone', '41988880010'
        )
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'adotou unidade de outra rede';
  end if;

  -- Quem não é dono da unidade reivindicada é recusado.
  perform set_config('request.jwt.claim.sub', v_other::text, true);
  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_u1,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('venue_id', v_u2)
      )
    );
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'outro usuário adotou a rede';
  end if;
  v_failed := false;
  begin
    perform count(*) from public.list_unclaimed_network_units(v_u1);
  exception
    when others then
      v_failed := true;
  end;
  if not v_failed then
    raise exception 'outro usuário listou a rede';
  end if;

  -- Dono adota as 3. Unidade 2 mantém CEP/telefone. 3 e 4 recebem os que faltam.
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  v_out := public.adopt_network_units(
    v_u1,
    pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('venue_id', v_u2),
      pg_catalog.jsonb_build_object(
        'venue_id', v_u3,
        'postal_code', '70000003',
        'phone', '61988880003'
      ),
      pg_catalog.jsonb_build_object(
        'venue_id', v_u4,
        'phone', '16988880004'
      )
    )
  );
  if (v_out ->> 'count')::integer <> 3 then
    raise exception 'adoção da rede não trouxe 3: %', v_out;
  end if;

  foreach v_u2 in array array[
    'b1111111-1111-4111-8111-111111111102'::uuid,
    'b1111111-1111-4111-8111-111111111103'::uuid,
    'b1111111-1111-4111-8111-111111111104'::uuid
  ]
  loop
    select owner_id, claimed_at, document_number, document_kind,
           income_value, company_type, postal_code, phone
      into v_owner_now, v_claimed, v_doc, v_kind, v_income, v_company, v_cep, v_phone
    from public.venues
    where id = v_u2;
    if v_owner_now is distinct from v_owner or v_claimed is null then
      raise exception 'unidade % não ficou com o dono', v_u2;
    end if;
    if v_doc is distinct from '29190000000891'
      or v_kind is distinct from 'cnpj'
      or v_income is distinct from 9100
      or v_company is distinct from 'LIMITED'
    then
      raise exception 'unidade % não copiou o fiscal da primeira', v_u2;
    end if;
  end loop;

  select postal_code, phone into v_cep, v_phone
  from public.venues where id = 'b1111111-1111-4111-8111-111111111102';
  if v_cep is distinct from '70000002' or v_phone is distinct from '61988880002' then
    raise exception 'unidade 2 perdeu CEP ou telefone próprios';
  end if;
  select postal_code, phone into v_cep, v_phone
  from public.venues where id = 'b1111111-1111-4111-8111-111111111103';
  if v_cep is distinct from '70000003' or v_phone is distinct from '61988880003' then
    raise exception 'unidade 3 não gravou CEP/telefone pedidos';
  end if;
  select postal_code, phone into v_cep, v_phone
  from public.venues where id = 'b1111111-1111-4111-8111-111111111104';
  if v_cep is distinct from '14000004' or v_phone is distinct from '16988880004' then
    raise exception 'unidade 4 não manteve CEP nem gravou telefone';
  end if;

  select count(*) into v_count
  from public.venues
  where owner_id = v_owner
    and network_key = 'rede-teste-quatro';
  if v_count <> 4 then
    raise exception 'login da rede ficou com % unidades', v_count;
  end if;

  -- Admin com aal2 também usa o mesmo RPC na unidade que ficou de fora.
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  perform set_config('request.jwt.claim.aal', 'aal2', true);
  v_out := public.adopt_network_units(
    v_u1,
    pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'venue_id',
        'b1111111-1111-4111-8111-111111111105'
      )
    )
  );
  if (v_out ->> 'count')::integer <> 1 then
    raise exception 'admin não juntou a unidade da rede';
  end if;
  select owner_id into v_owner_now
  from public.venues
  where id = 'b1111111-1111-4111-8111-111111111105';
  if v_owner_now is distinct from v_owner then
    raise exception 'admin não passou a unidade ao dono da rede';
  end if;
end $$;
