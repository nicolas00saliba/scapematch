-- Rede como uma casa só: CNPJ por unidade, CNPJ único da matriz,
-- ficha pré-criada sem e-mail, unidade adicionada depois e herança
-- da janela de reembolso. Não fala com o projeto remoto.
-- supabase/migrations/20261230120000_network_unit_house.sql

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'e1111111-1111-4111-8111-111111111111',
    'kelvin-rede@example.com',
    '{"display_name":"Kelvin Rede"}'
  ),
  (
    'e2222222-2222-4222-8222-222222222222',
    'matriz-rede@example.com',
    '{"display_name":"Matriz Rede"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('e1111111-1111-4111-8111-111111111111', 'Kelvin Rede'),
  ('e2222222-2222-4222-8222-222222222222', 'Matriz Rede')
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, phone, latitude, longitude, status, is_partner, is_test,
  network_key, official_email
) values
  (
    'f1111111-1111-4111-8111-111111111101',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Casa ParkShopping', 'Guara', 'ParkShopping', '1',
    '71219901', '6133330101', -15.83, -47.95, 'approved', true, false,
    'rede-casa-cnpj-unidade', null
  ),
  (
    'f1111111-1111-4111-8111-111111111102',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Casa Pier 21', 'Asa Sul', 'Pier 21', '2',
    '70297000', '6133330102', -15.79, -47.88, 'approved', true, false,
    'rede-casa-cnpj-unidade', null
  ),
  (
    'f1111111-1111-4111-8111-111111111103',
    private.catalog_owner_id(),
    'brasilia-df', 'Rede Casa Taguatinga', 'Taguatinga', 'Taguatinga', '3',
    '72010000', '6133330103', -15.84, -48.04, 'approved', true, false,
    'rede-casa-cnpj-unidade', null
  ),
  (
    'f2222222-2222-4222-8222-222222222201',
    private.catalog_owner_id(),
    'curitiba', 'Rede Matriz Centro', 'Centro', 'Rua Matriz', '10',
    '80010010', '41988882001', -25.43, -49.27, 'approved', true, false,
    'rede-casa-cnpj-unico', null
  ),
  (
    'f2222222-2222-4222-8222-222222222202',
    private.catalog_owner_id(),
    'curitiba', 'Rede Matriz Batel', 'Batel', 'Rua Batel', '20',
    '80420000', '41988882002', -25.44, -49.28, 'approved', true, false,
    'rede-casa-cnpj-unico', null
  );

insert into private.network_cancel_window_rules (network_key, cancel_window_minutes)
values
  ('rede-casa-cnpj-unidade', 360),
  ('rede-casa-cnpj-unico', 360)
on conflict (network_key) do update
set cancel_window_minutes = excluded.cancel_window_minutes;

do $$
declare
  v_owner uuid := 'e1111111-1111-4111-8111-111111111111';
  v_matriz uuid := 'e2222222-2222-4222-8222-222222222222';
  v_park uuid := 'f1111111-1111-4111-8111-111111111101';
  v_pier uuid := 'f1111111-1111-4111-8111-111111111102';
  v_tagua uuid := 'f1111111-1111-4111-8111-111111111103';
  v_m1 uuid := 'f2222222-2222-4222-8222-222222222201';
  v_m2 uuid := 'f2222222-2222-4222-8222-222222222202';
  v_later uuid := 'f1111111-1111-4111-8111-111111111104';
  v_new uuid;
  v_room uuid;
  v_window integer;
  v_doc text;
  v_cep text;
  v_phone text;
  v_street text;
  v_key text;
  v_out jsonb;
  v_profile jsonb;
  v_failed boolean;
  v_email text;
begin
  if has_table_privilege('bot_readonly', 'private.network_cancel_window_rules', 'select') then
    raise exception 'bot_readonly lê a janela da rede';
  end if;
  if has_function_privilege(
    'anon',
    'public.update_my_unit_fiscal(uuid, text, text, text, text, text, text, numeric, text)',
    'execute'
  ) then
    raise exception 'anon edita o fiscal da unidade';
  end if;
  if has_function_privilege(
    'bot_readonly',
    'public.set_my_unit_cancel_window(uuid, integer, boolean)',
    'execute'
  ) then
    raise exception 'bot_readonly executa a janela da unidade';
  end if;

  select official_email into v_email from public.venues where id = v_park;
  if v_email is not null then
    raise exception 'ficha pré-criada ganhou e-mail';
  end if;

  -- Dono reivindica só a ParkShopping, como no caso real.
  update public.venues
  set
    owner_id = v_owner,
    claimed_at = pg_catalog.now(),
    document_kind = 'cnpj',
    document_number = '30120000000191',
    income_value = 12000,
    company_type = 'LIMITED',
    postal_code = '71219901',
    phone = '6133330101'
  where id = v_park;

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);

  -- Sem CNPJ próprio, a unidade não entra e a CHECK não estoura no meio.
  v_failed := false;
  begin
    perform public.adopt_network_units(
      v_park,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'venue_id', v_pier,
          'document_mode', 'own'
        )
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
    raise exception 'unidade sem CNPJ próprio foi adotada';
  end if;
  if (select claimed_at from public.venues where id = v_pier) is not null then
    raise exception 'falha de CNPJ reivindicou o Pier';
  end if;

  -- CNPJ próprio por unidade. CEP, telefone e endereço continuam os da ficha.
  v_out := public.adopt_network_units(
    v_park,
    pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'venue_id', v_pier,
        'document_mode', 'own',
        'document_kind', 'cnpj',
        'document_number', '30120000000291',
        'income_value', 8000,
        'company_type', 'LIMITED'
      ),
      pg_catalog.jsonb_build_object(
        'venue_id', v_tagua,
        'document_mode', 'own',
        'document_kind', 'cnpj',
        'document_number', '30120000000391',
        'income_value', 7000,
        'company_type', 'MEI'
      )
    )
  );
  if (v_out ->> 'count')::integer <> 2 then
    raise exception 'adoção com CNPJ por unidade não trouxe 2: %', v_out;
  end if;

  select document_number, postal_code, phone, street_address
    into v_doc, v_cep, v_phone, v_street
  from public.venues where id = v_pier;
  if v_doc is distinct from '30120000000291'
    or v_cep is distinct from '70297000'
    or v_phone is distinct from '6133330102'
    or v_street is distinct from 'Pier 21'
  then
    raise exception 'Pier não ficou com CNPJ, CEP, telefone e endereço próprios';
  end if;
  select document_number into v_doc from public.venues where id = v_tagua;
  if v_doc is distinct from '30120000000391' then
    raise exception 'Taguatinga não ficou com o CNPJ próprio';
  end if;
  if (select document_number from public.venues where id = v_park)
    is distinct from '30120000000191'
  then
    raise exception 'ParkShopping perdeu o CNPJ da reivindicação';
  end if;

  -- Edição posterior no Parceiro.
  v_profile := public.update_my_unit_fiscal(
    v_pier,
    '70297000',
    '6133330199',
    'Pier 21',
    '2',
    'cnpj',
    '30120000000291',
    8500,
    'LIMITED'
  );
  if (v_profile ->> 'phone') is distinct from '6133330199' then
    raise exception 'edição posterior não gravou o telefone';
  end if;

  -- Rede com CNPJ único da matriz.
  perform set_config('request.jwt.claim.sub', '', true);
  update public.venues
  set
    owner_id = v_matriz,
    claimed_at = pg_catalog.now(),
    document_kind = 'cnpj',
    document_number = '30120000000991',
    income_value = 15000,
    company_type = 'LIMITED'
  where id = v_m1;
  perform set_config('request.jwt.claim.sub', v_matriz::text, true);
  v_out := public.adopt_network_units(
    v_m1,
    pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'venue_id', v_m2,
        'document_mode', 'headquarters'
      )
    )
  );
  if (v_out ->> 'count')::integer <> 1 then
    raise exception 'adoção com CNPJ da matriz falhou: %', v_out;
  end if;
  select document_number, postal_code, phone, street_address
    into v_doc, v_cep, v_phone, v_street
  from public.venues where id = v_m2;
  if v_doc is distinct from '30120000000991' then
    raise exception 'unidade da matriz não herdou o CNPJ único';
  end if;
  if v_cep is distinct from '80420000'
    or v_phone is distinct from '41988882002'
    or v_street is distinct from 'Rua Batel'
  then
    raise exception 'CNPJ da matriz copiou CEP, telefone ou endereço';
  end if;

  -- Unidade pré-cadastrada que entra depois, ainda sem e-mail.
  perform pg_catalog.set_config('scapematch.catalog_venue', 'on', true);
  insert into public.venues (
    id, owner_id, city_id, name, neighborhood, street_address, address_number,
    postal_code, phone, latitude, longitude, status, is_partner, is_test,
    network_key, official_email
  ) values (
    v_later,
    private.catalog_owner_id(),
    'ribeirao-preto-sp', 'Rede Casa Santa Ursula', 'Higienopolis',
    'Santa Ursula', '4', '14010040', '1633330104', -21.18, -47.80,
    'approved', true, false, 'rede-casa-cnpj-unidade', null
  );
  perform pg_catalog.set_config('scapematch.catalog_venue', 'off', true);

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  if not exists (
    select 1
    from public.list_unclaimed_network_units(v_park) as listed
    where listed.venue_id = v_later
  ) then
    raise exception 'unidade pré-cadastrada posterior não foi oferecida';
  end if;
  v_out := public.adopt_network_units(
    v_park,
    pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'venue_id', v_later,
        'document_mode', 'own',
        'document_kind', 'cnpj',
        'document_number', '30120000000491',
        'income_value', 6000,
        'company_type', 'LIMITED'
      )
    )
  );
  if (v_out ->> 'count')::integer <> 1 then
    raise exception 'unidade posterior não entrou na casa';
  end if;
  if (
    select cancel_window_minutes
    from private.venue_cancel_window_rules
    where venue_id = v_later
  ) is distinct from 360 then
    raise exception 'unidade posterior não herdou a janela de 6 h';
  end if;

  -- Unidade nova que o dono cadastra depois entra na mesma rede.
  insert into public.venues (
    city_id, name, neighborhood, street_address, address_number,
    postal_code, phone, latitude, longitude, income_value,
    document_kind, document_number, company_type, category
  ) values (
    'brasilia-df', 'Rede Casa Unidade Nova', 'Asa Norte', 'Shopping Novo', '9',
    '70719900', '6133330109', -15.78, -47.89, 5000,
    'cnpj', '30120000000591', 'LIMITED', 'escape-room'
  )
  returning id, network_key into v_new, v_key;
  if v_key is distinct from 'rede-casa-cnpj-unidade' then
    raise exception 'unidade nova do dono ficou com network_key %', v_key;
  end if;
  if (select owner_id from public.venues where id = v_new) is distinct from v_owner then
    raise exception 'unidade nova não ficou com o dono';
  end if;

  insert into public.rooms (
    venue_id, name, theme, capacity, minimum_players, duration_minutes,
    difficulty, price_cents, cancel_window_minutes
  ) values (
    v_new, 'Sala da unidade nova', 'teste', 6, 2, 60, 'medium', 8490, 120
  )
  returning id, cancel_window_minutes into v_room, v_window;
  if v_window is distinct from 360 then
    raise exception 'sala da unidade nova nasceu com %', v_window;
  end if;

  -- Ajuste por unidade não muda a regra da rede.
  perform public.set_my_unit_cancel_window(v_tagua, 120, false);
  insert into public.rooms (
    venue_id, name, theme, capacity, minimum_players, duration_minutes,
    difficulty, price_cents, cancel_window_minutes
  ) values (
    v_tagua, 'Sala ajustada', 'teste', 6, 2, 60, 'medium', 8490, 360
  )
  returning cancel_window_minutes into v_window;
  if v_window is distinct from 120 then
    raise exception 'ajuste da unidade não valeu: %', v_window;
  end if;
  perform public.set_my_unit_cancel_window(v_tagua, 360, true);
  if (
    select cancel_window_minutes
    from private.venue_cancel_window_rules
    where venue_id = v_tagua
  ) is distinct from 360 then
    raise exception 'voltar à janela da rede falhou';
  end if;

  -- Cliente continua sem gravar a chave da rede.
  begin
    update public.venues
    set network_key = 'outra-chave'
    where id = v_park;
  exception
    when others then
      null;
  end;
  if (select network_key from public.venues where id = v_park)
    is distinct from 'rede-casa-cnpj-unidade'
  then
    raise exception 'cliente trocou a chave da rede';
  end if;
end $$;
