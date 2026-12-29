-- Denúncia no servidor, leitura fechada e bloqueio na entrada do grupo.
-- Roda no Postgres local, depois das migrations. Não fala com o remoto.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  (
    'a1000000-0000-4000-8000-000000000001',
    'ana-denuncia@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Ana Denuncia',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '24 years')::date::text
    )
  ),
  (
    'a1000000-0000-4000-8000-000000000002',
    'bruno-denuncia@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Bruno Denuncia',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '26 years')::date::text
    )
  ),
  (
    'a1000000-0000-4000-8000-000000000003',
    'casa-denuncia@example.com',
    '{"display_name":"Casa Denuncia"}'
  ),
  (
    'a1000000-0000-4000-8000-000000000004',
    'admin-denuncia@example.com',
    '{"display_name":"Admin Denuncia"}'
  ),
  (
    'a1000000-0000-4000-8000-000000000005',
    'caio-denuncia@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Caio Denuncia',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '22 years')::date::text
    )
  );

insert into public.admins (user_id)
values ('a1000000-0000-4000-8000-000000000004');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'a1100000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Denuncia', 'Centro', 'Rua da Fila', '8',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '73000000000991', '4191000099',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'a1200000-0000-4000-8000-000000000001',
  'a1100000-0000-4000-8000-000000000001',
  'Sala Denuncia', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values
  (
    'a1300000-0000-4000-8000-000000000001',
    'a1200000-0000-4000-8000-000000000001',
    '2037-04-10 18:00:00+00',
    'partner_grid'
  ),
  (
    'a1300000-0000-4000-8000-000000000002',
    'a1200000-0000-4000-8000-000000000001',
    '2037-04-11 18:00:00+00',
    'partner_grid'
  );

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values
  (
    'a1400000-0000-4000-8000-000000000001', 'curitiba',
    'a1100000-0000-4000-8000-000000000001',
    'a1200000-0000-4000-8000-000000000001',
    'a1300000-0000-4000-8000-000000000001',
    '2037-04-10 18:00:00+00', 4, 2, 9000,
    'a1000000-0000-4000-8000-000000000001'
  ),
  (
    'a1400000-0000-4000-8000-000000000002', 'curitiba',
    'a1100000-0000-4000-8000-000000000001',
    'a1200000-0000-4000-8000-000000000001',
    'a1300000-0000-4000-8000-000000000002',
    '2037-04-11 18:00:00+00', 4, 2, 9000,
    'a1000000-0000-4000-8000-000000000001'
  );

insert into public.group_members (group_id, user_id, display_name, is_creator, payment_status)
values
  (
    'a1400000-0000-4000-8000-000000000001',
    'a1000000-0000-4000-8000-000000000001',
    'Ana Denuncia', true, 'pending'
  ),
  (
    'a1400000-0000-4000-8000-000000000001',
    'a1000000-0000-4000-8000-000000000002',
    'Bruno Denuncia', false, 'pending'
  ),
  (
    'a1400000-0000-4000-8000-000000000002',
    'a1000000-0000-4000-8000-000000000001',
    'Ana Denuncia', true, 'pending'
  );

-- Sem grant de tabela, autor e alvo não leem. bot_readonly também não.
do $$
begin
  if has_table_privilege('authenticated', 'public.user_reports', 'select')
     or has_table_privilege('anon', 'public.user_reports', 'select')
     or has_table_privilege('bot_readonly', 'public.user_reports', 'select')
     or has_table_privilege('authenticated', 'public.user_report_attempts', 'select')
     or has_table_privilege('bot_readonly', 'public.user_report_attempts', 'select')
  then
    raise exception 'user_reports ainda legível fora da função';
  end if;
end
$$;

-- A denuncia B.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
select public.report_user(
  'a1000000-0000-4000-8000-000000000002',
  'a1400000-0000-4000-8000-000000000001',
  'Assédio'
);
reset role;

-- B não lê a denúncia.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000002', true);
set local role authenticated;
do $$
declare
  v_count integer;
begin
  begin
    select count(*) into v_count from public.user_reports;
    if v_count <> 0 then
      raise exception 'alvo leu a denúncia';
    end if;
  exception
    when insufficient_privilege then
      null;
  end;
end
$$;
reset role;

-- A também não lê a própria denúncia pela tabela.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
set local role authenticated;
do $$
declare
  v_count integer;
begin
  begin
    select count(*) into v_count from public.user_reports;
    if v_count <> 0 then
      raise exception 'autor leu a denúncia';
    end if;
  exception
    when insufficient_privilege then
      null;
  end;
end
$$;

-- Segunda denúncia igual é recusada.
do $$
declare
  v_msg text;
begin
  begin
    perform public.report_user(
      'a1000000-0000-4000-8000-000000000002',
      'a1400000-0000-4000-8000-000000000001',
      'Assédio de novo'
    );
    raise exception 'duplicata passou';
  exception
    when unique_violation then
      null;
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'duplicate report' then
        raise exception 'duplicata com motivo inesperado: %', v_msg;
      end if;
  end;
end
$$;

-- Motivo vazio e motivo longo demais são recusados.
do $$
declare
  v_msg text;
begin
  begin
    perform public.report_user(
      'a1000000-0000-4000-8000-000000000002',
      'a1400000-0000-4000-8000-000000000001',
      '   '
    );
    raise exception 'motivo vazio passou';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'invalid reason' then
        raise exception 'motivo vazio: %', v_msg;
      end if;
  end;

  begin
    perform public.report_user(
      'a1000000-0000-4000-8000-000000000002',
      'a1400000-0000-4000-8000-000000000001',
      repeat('x', 281)
    );
    raise exception 'motivo longo passou';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'invalid reason' then
        raise exception 'motivo longo: %', v_msg;
      end if;
  end;
end
$$;
reset role;

-- Sem sessão, a denúncia cai.
select set_config('request.jwt.claim.sub', '', true);
set local role authenticated;
do $$
declare
  v_msg text;
begin
  begin
    perform public.report_user(
      'a1000000-0000-4000-8000-000000000002',
      'a1400000-0000-4000-8000-000000000001',
      'Spam'
    );
    raise exception 'anônimo denunciou';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'not authenticated' then
        raise exception 'anônimo: %', v_msg;
      end if;
  end;
end
$$;
reset role;

-- Admin sem aal2 não lê a fila. Com aal2, lê.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
do $$
declare
  v_msg text;
begin
  begin
    perform public.admin_list_user_reports();
    raise exception 'admin aal1 leu a fila';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'mfa obrigatorio' then
        raise exception 'admin aal1: %', v_msg;
      end if;
  end;
end
$$;
reset role;

select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;
do $$
declare
  v_count integer;
begin
  select count(*) into v_count from public.admin_list_user_reports();
  if v_count <> 1 then
    raise exception 'fila aal2 tinha % linhas', v_count;
  end if;
end
$$;
reset role;

-- Jogador comum não lê a fila.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;
do $$
declare
  v_msg text;
begin
  begin
    perform public.admin_list_user_reports();
    raise exception 'jogador leu a fila';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'not admin' then
        raise exception 'jogador na fila: %', v_msg;
      end if;
  end;
end
$$;

-- A bloqueia B pela mesma função da tela de amigos.
select set_config('request.jwt.claim.aal', 'aal1', true);
select public.block_user('a1000000-0000-4000-8000-000000000002');
reset role;

-- B não entra no outro grupo de A.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000002', true);
set local role authenticated;
do $$
declare
  v_msg text;
begin
  begin
    perform public.join_group('a1400000-0000-4000-8000-000000000002');
    raise exception 'bloqueado entrou no grupo';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'blocked' then
        raise exception 'entrada bloqueada: %', v_msg;
      end if;
  end;
end
$$;
reset role;

-- Caio, sem bloqueio, entra no grupo de A.
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000005', true);
set local role authenticated;
select public.join_group('a1400000-0000-4000-8000-000000000002');
reset role;

rollback;
