-- Isolamento entre casas, chave inválida ou revogada, período vazio,
-- hash da chave e ausência de PII nas métricas.
-- supabase/migrations/20261228190000_venue_partner_metrics.sql

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'c1000000-0000-4000-8000-000000000001',
    'dono-metricas-a@example.com',
    '{"display_name":"Dono A","birth_date":"1990-01-01"}'::jsonb
  ),
  (
    'c1000000-0000-4000-8000-000000000002',
    'dono-metricas-b@example.com',
    '{"display_name":"Dono B","birth_date":"1991-01-01"}'::jsonb
  ),
  (
    'c1000000-0000-4000-8000-000000000003',
    'jogador-metricas@example.com',
    '{"display_name":"Jogador Metricas","birth_date":"1992-01-01"}'::jsonb
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values
  (
    'c1a00000-0000-4000-8000-000000000001',
    'c1000000-0000-4000-8000-000000000001',
    'curitiba', 'Casa Metricas A', 'Centro', 'Rua A', '10', '80020010',
    -25.43, -49.27, 5000, 'cnpj', '74000000000191', '41974000001', 'approved'
  ),
  (
    'c1a00000-0000-4000-8000-000000000002',
    'c1000000-0000-4000-8000-000000000002',
    'curitiba', 'Casa Metricas B', 'Centro', 'Rua B', '20', '80020020',
    -25.43, -49.27, 5000, 'cnpj', '74000000000272', '41974000002', 'approved'
  );

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values
  (
    'c1b00000-0000-4000-8000-000000000001',
    'c1a00000-0000-4000-8000-000000000001',
    'Sala A', 'Mistério', 6, 2, 60, 'medium', 12000
  ),
  (
    'c1b00000-0000-4000-8000-000000000002',
    'c1a00000-0000-4000-8000-000000000002',
    'Sala B', 'Mistério', 6, 2, 60, 'medium', 12000
  );

insert into public.news_items (
  id, venue_id, title, summary, category
) values (
  'c1c00000-0000-4000-8000-000000000001',
  'c1a00000-0000-4000-8000-000000000001',
  'Evento da casa A',
  'Noite especial na casa A.',
  'event'
);

do $$
declare
  v_ok boolean;
  v_metrics jsonb;
  v_created jsonb;
  v_list jsonb;
  v_hash text;
  v_raw text;
  v_other jsonb;
  v_empty jsonb;
  v_text text;
begin
  if has_table_privilege('anon', 'public.venue_api_keys', 'select')
     or has_table_privilege('authenticated', 'public.venue_api_keys', 'select')
     or has_table_privilege('bot_readonly', 'public.venue_api_keys', 'select')
     or has_table_privilege('anon', 'public.venue_analytics_events', 'select')
     or has_table_privilege('authenticated', 'public.venue_analytics_events', 'select')
     or has_table_privilege('bot_readonly', 'public.venue_analytics_events', 'select')
     or has_table_privilege('bot_readonly', 'public.venue_api_key_hits', 'select')
     or has_table_privilege('bot_readonly', 'public.venue_analytics_attempts', 'select')
  then
    raise exception 'tabela restrita ainda legível';
  end if;

  if has_function_privilege(
       'anon',
       'public.venue_partner_metrics(uuid, date, date)',
       'execute'
     )
     or has_function_privilege(
       'bot_readonly',
       'public.venue_partner_metrics(uuid, date, date)',
       'execute'
     )
     or has_function_privilege(
       'anon',
       'public.create_venue_api_key(uuid, text)',
       'execute'
     )
     or has_function_privilege(
       'bot_readonly',
       'public.venue_metrics_for_api_key(text, date, date)',
       'execute'
     )
     or has_function_privilege(
       'authenticated',
       'public.venue_metrics_for_api_key(text, date, date)',
       'execute'
     )
  then
    raise exception 'função de métricas executável por papel indevido';
  end if;

  if not has_function_privilege(
       'anon',
       'public.record_venue_analytics_event(uuid, text, uuid, uuid)',
       'execute'
     )
  then
    raise exception 'anon precisa gravar evento de analytics';
  end if;

  -- Evento da casa A, sem PII na linha.
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
  v_ok := public.record_venue_analytics_event(
    'c1a00000-0000-4000-8000-000000000001',
    'venue_view',
    null,
    null
  );
  if v_ok is not true then
    raise exception 'anon não gravou venue_view';
  end if;
  v_ok := public.record_venue_analytics_event(
    'c1a00000-0000-4000-8000-000000000001',
    'room_view',
    'c1b00000-0000-4000-8000-000000000001',
    null
  );
  if v_ok is not true then
    raise exception 'anon não gravou room_view';
  end if;
  v_ok := public.record_venue_analytics_event(
    'c1a00000-0000-4000-8000-000000000001',
    'event_click',
    null,
    'c1c00000-0000-4000-8000-000000000001'
  );
  if v_ok is not true then
    raise exception 'anon não gravou event_click';
  end if;
  v_ok := public.record_venue_analytics_event(
    'c1a00000-0000-4000-8000-000000000001',
    'booking_click',
    'c1b00000-0000-4000-8000-000000000001',
    null
  );
  if v_ok is not true then
    raise exception 'anon não gravou booking_click';
  end if;
  -- Sala da outra casa não entra.
  v_ok := public.record_venue_analytics_event(
    'c1a00000-0000-4000-8000-000000000001',
    'room_view',
    'c1b00000-0000-4000-8000-000000000002',
    null
  );
  if v_ok is not false then
    raise exception 'evento cruzou sala de outra casa';
  end if;
  reset role;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'venue_analytics_events'
      and column_name in ('user_id', 'email', 'display_name', 'phone', 'cpf')
  ) then
    raise exception 'evento de analytics ganhou coluna de PII';
  end if;

  -- Dono A lê só a casa A.
  perform set_config(
    'request.jwt.claim.sub',
    'c1000000-0000-4000-8000-000000000001',
    true
  );
  set local role authenticated;
  v_metrics := public.venue_partner_metrics(
    'c1a00000-0000-4000-8000-000000000001',
    (now() at time zone 'America/Sao_Paulo')::date,
    (now() at time zone 'America/Sao_Paulo')::date
  );
  if (v_metrics -> 'summary' ->> 'venue_views')::integer <> 1 then
    raise exception 'dono A não viu a visualização da casa';
  end if;
  begin
    perform public.venue_partner_metrics(
      'c1a00000-0000-4000-8000-000000000002',
      (now() at time zone 'America/Sao_Paulo')::date,
      (now() at time zone 'America/Sao_Paulo')::date
    );
    raise exception 'dono A leu métricas da casa B';
  exception
    when insufficient_privilege then
      null;
  end;

  v_created := public.create_venue_api_key(
    'c1a00000-0000-4000-8000-000000000001',
    'Claude'
  );
  v_raw := v_created ->> 'api_key';
  if v_raw is null or v_raw not like 'emk_%' then
    raise exception 'criação não devolveu a chave uma vez';
  end if;
  v_list := public.list_venue_api_keys(
    'c1a00000-0000-4000-8000-000000000001'
  );
  v_text := v_list::text;
  if v_text like '%' || v_raw || '%' then
    raise exception 'listagem devolveu a chave em texto puro';
  end if;
  if v_text like '%key_hash%' then
    raise exception 'listagem devolveu o hash';
  end if;
  reset role;

  if exists (
    select 1 from public.venue_api_keys
    where key_hash = v_raw or key_prefix = v_raw
  ) then
    raise exception 'tabela guardou a chave em texto puro';
  end if;

  v_hash := encode(extensions.digest(convert_to(v_raw, 'UTF8'), 'sha256'), 'hex');
  if not exists (
    select 1 from public.venue_api_keys
    where venue_id = 'c1a00000-0000-4000-8000-000000000001'
      and key_hash = v_hash
  ) then
    raise exception 'hash da chave não bate';
  end if;

  -- API: chave válida lê só a casa A.
  set local role service_role;
  v_metrics := public.venue_metrics_for_api_key(
    v_hash,
    (now() at time zone 'America/Sao_Paulo')::date,
    (now() at time zone 'America/Sao_Paulo')::date
  );
  if (v_metrics ->> 'venue_id') <> 'c1a00000-0000-4000-8000-000000000001' then
    raise exception 'chave leu outra casa';
  end if;
  v_text := v_metrics::text;
  if v_text like '%jogador-metricas%'
     or v_text like '%Jogador Metricas%'
     or v_text like '%dono-metricas%'
     or v_text like '%display_name%'
     or v_text like '%user_id%'
     or v_text like '%email%'
  then
    raise exception 'métricas vazaram PII: %', v_text;
  end if;

  begin
    perform public.venue_metrics_for_api_key(
      repeat('0', 64),
      (now() at time zone 'America/Sao_Paulo')::date,
      (now() at time zone 'America/Sao_Paulo')::date
    );
    raise exception 'chave inválida passou';
  exception
    when insufficient_privilege then
      null;
  end;

  v_empty := public.venue_metrics_for_api_key(
    v_hash,
    '2020-01-01'::date,
    '2020-01-02'::date
  );
  if (v_empty -> 'summary' ->> 'venue_views')::integer <> 0
     or (v_empty -> 'summary' ->> 'groups_created')::integer <> 0
     or jsonb_array_length(v_empty -> 'events') <> 0
  then
    raise exception 'período vazio não zerou as métricas';
  end if;
  reset role;

  -- Dono B não revoga chave da casa A. Dono A revoga e a chave morre.
  perform set_config(
    'request.jwt.claim.sub',
    'c1000000-0000-4000-8000-000000000002',
    true
  );
  set local role authenticated;
  begin
    perform public.revoke_venue_api_key(
      'c1a00000-0000-4000-8000-000000000001',
      (v_created ->> 'id')::uuid
    );
    raise exception 'dono B revogou chave da casa A';
  exception
    when insufficient_privilege then
      null;
  end;
  reset role;

  perform set_config(
    'request.jwt.claim.sub',
    'c1000000-0000-4000-8000-000000000001',
    true
  );
  set local role authenticated;
  if public.revoke_venue_api_key(
       'c1a00000-0000-4000-8000-000000000001',
       (v_created ->> 'id')::uuid
     ) is not true then
    raise exception 'dono A não revogou a própria chave';
  end if;
  reset role;

  set local role service_role;
  begin
    perform public.venue_metrics_for_api_key(
      v_hash,
      (now() at time zone 'America/Sao_Paulo')::date,
      (now() at time zone 'America/Sao_Paulo')::date
    );
    raise exception 'chave revogada ainda leu métricas';
  exception
    when insufficient_privilege then
      null;
  end;
  reset role;

  -- Dono B não vê evento da casa A.
  perform set_config(
    'request.jwt.claim.sub',
    'c1000000-0000-4000-8000-000000000002',
    true
  );
  set local role authenticated;
  v_other := public.venue_partner_metrics(
    'c1a00000-0000-4000-8000-000000000002',
    (now() at time zone 'America/Sao_Paulo')::date,
    (now() at time zone 'America/Sao_Paulo')::date
  );
  if (v_other -> 'summary' ->> 'venue_views')::integer <> 0 then
    raise exception 'casa B herdou visualização da casa A';
  end if;
  reset role;
end
$$;

rollback;
