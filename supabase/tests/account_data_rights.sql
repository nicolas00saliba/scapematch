-- Exportar os dados e excluir a conta (LGPD). Desfaz no fim.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('ac000000-0000-4000-8000-000000000001', 'titular@example.com', '{"display_name":"Titular"}'),
  ('ac000000-0000-4000-8000-000000000002', 'amiga@example.com', '{"display_name":"Amiga"}'),
  ('ac000000-0000-4000-8000-000000000003', 'dona-casa@example.com', '{"display_name":"Dona da Casa"}');

update public.profiles
set birth_date = '1990-05-10',
    cpf = '52998224725',
    phone = '41999990001',
    username = 'titular_ac',
    device_install_id = '11111111-1111-4111-8111-111111111111',
    pagbank_customer_id = 'CUST-AC-0001'
where id = 'ac000000-0000-4000-8000-000000000001';

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'ac100000-0000-4000-8000-000000000001',
  'ac000000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Dados', 'Centro', 'Rua Dados', '1', '80020010',
  -25.43, -49.27, 5000, 'cnpj', '71000000000101', '41988880001', 'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'ac200000-0000-4000-8000-000000000001',
  'ac100000-0000-4000-8000-000000000001',
  'Sala Dados', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability) values
  ('ac300000-0000-4000-8000-000000000001', 'ac200000-0000-4000-8000-000000000001', '2026-01-10 18:00:00+00', 'partner_grid'),
  ('ac300000-0000-4000-8000-000000000002', 'ac200000-0000-4000-8000-000000000001', '2037-01-10 18:00:00+00', 'partner_grid');

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values
  ('ac400000-0000-4000-8000-000000000001', 'curitiba', 'ac100000-0000-4000-8000-000000000001',
   'ac200000-0000-4000-8000-000000000001', 'ac300000-0000-4000-8000-000000000001',
   '2026-01-10 18:00:00+00', 4, 2, 9000, 'ac000000-0000-4000-8000-000000000002'),
  ('ac400000-0000-4000-8000-000000000002', 'curitiba', 'ac100000-0000-4000-8000-000000000001',
   'ac200000-0000-4000-8000-000000000001', 'ac300000-0000-4000-8000-000000000002',
   '2037-01-10 18:00:00+00', 4, 2, 9000, 'ac000000-0000-4000-8000-000000000002');

-- Sessão passada, paga: fica no registro depois da exclusão.
insert into public.group_members (group_id, user_id, display_name, payment_status)
values ('ac400000-0000-4000-8000-000000000001', 'ac000000-0000-4000-8000-000000000001', 'Titular', 'paid');

insert into public.payment_charges (
  id, group_id, user_id, venue_id, amount_cents, billing_type, status,
  idempotency_key, commission_bps
) values (
  'ac500000-0000-4000-8000-000000000001',
  'ac400000-0000-4000-8000-000000000001',
  'ac000000-0000-4000-8000-000000000001',
  'ac100000-0000-4000-8000-000000000001',
  9000, 'PIX', 'paid', 'idem-ac-1', 1000
);

insert into public.scape_point_entries (user_id, kind, points, amount_cents, program, idempotency_key)
values ('ac000000-0000-4000-8000-000000000001', 'release', 4000, 4000, 'welcome', 'idem-ac-pts');

insert into public.room_reviews (
  group_id, room_id, venue_id, city_id, author_id,
  story, puzzles, immersion, service, comfort, value, comment
) values (
  'ac400000-0000-4000-8000-000000000001', 'ac200000-0000-4000-8000-000000000001',
  'ac100000-0000-4000-8000-000000000001', 'curitiba',
  'ac000000-0000-4000-8000-000000000001', 5, 5, 5, 5, 5, 5,
  'Meu telefone é 41999990001'
);

insert into public.friendships (requester_id, addressee_id, status)
values ('ac000000-0000-4000-8000-000000000001', 'ac000000-0000-4000-8000-000000000002', 'accepted');

insert into public.app_notices (user_id, kind, title, body)
values ('ac000000-0000-4000-8000-000000000001', 'group_cancelled', 'Aviso', 'Texto');

-- Permissões das funções.
do $$
begin
  if has_function_privilege('anon', 'public.export_my_data()', 'execute')
    or has_function_privilege('anon', 'public.delete_my_account(text)', 'execute')
    or not has_function_privilege('authenticated', 'public.export_my_data()', 'execute')
    or not has_function_privilege('authenticated', 'public.delete_my_account(text)', 'execute')
    or has_function_privilege('authenticated', 'private.account_deletion_blockers(uuid)', 'execute')
  then
    raise exception 'permissão errada nas funções de direitos do titular';
  end if;
end
$$;

-- Anon não chama.
set local role anon;
do $$
begin
  begin
    perform public.export_my_data();
    raise exception 'anon exportou';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.delete_my_account('EXCLUIR');
    raise exception 'anon excluiu';
  exception when insufficient_privilege then null;
  end;
end
$$;
reset role;

-- Titular exporta: vê só o que é dele.
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
declare
  v jsonb;
begin
  v := public.export_my_data();
  if v #>> '{account,email}' <> 'titular@example.com'
    or v #>> '{account,cpf}' <> '52998224725'
    or v #>> '{account,id}' <> 'ac000000-0000-4000-8000-000000000001'
  then
    raise exception 'exportação sem a conta do titular: %', v -> 'account';
  end if;
  if jsonb_array_length(v -> 'sessions') <> 1
    or jsonb_array_length(v -> 'payments') <> 1
    or jsonb_array_length(v -> 'points') <> 1
    or jsonb_array_length(v -> 'reviews') <> 1
    or (v ->> 'friends')::int <> 1
  then
    raise exception 'exportação incompleta: %', v;
  end if;
  if v::text like '%amiga@example.com%' or v::text like '%dona-casa@example.com%' then
    raise exception 'exportação vazou e-mail de outra conta';
  end if;
  if v::text like '%credit_card_token%' or v::text like '%provider_ref%' then
    raise exception 'exportação vazou campo interno';
  end if;
end
$$;

-- Confirmação errada não apaga.
do $$
begin
  begin
    perform public.delete_my_account('excluir');
    raise exception 'apagou sem a confirmação certa';
  exception when sqlstate '22023' then null;
  end;
end
$$;

-- Sessão futura barra a exclusão.
reset role;
insert into public.group_members (group_id, user_id, display_name, payment_status)
values ('ac400000-0000-4000-8000-000000000002', 'ac000000-0000-4000-8000-000000000001', 'Titular', 'pending');
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_msg text;
begin
  begin
    perform public.delete_my_account('EXCLUIR');
    raise exception 'apagou com sessão futura';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'account_blocked: upcoming_session' then
      raise exception 'motivo inesperado: %', v_msg;
    end if;
  end;
end
$$;

-- Pagamento em aberto também barra.
reset role;
update public.group_members set attendance = 'cancelled'
where group_id = 'ac400000-0000-4000-8000-000000000002'
  and user_id = 'ac000000-0000-4000-8000-000000000001';
update public.payment_charges set status = 'pending'
where id = 'ac500000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v_msg text;
begin
  begin
    perform public.delete_my_account('EXCLUIR');
    raise exception 'apagou com pagamento aberto';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'account_blocked: open_payment' then
      raise exception 'motivo inesperado: %', v_msg;
    end if;
  end;
end
$$;

-- Dona de casa também é barrada.
reset role;
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000003', true);
set local role authenticated;
do $$
declare
  v_msg text;
begin
  begin
    perform public.delete_my_account('EXCLUIR');
    raise exception 'dona de casa apagou';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'account_blocked: owns_venue' then
      raise exception 'motivo inesperado: %', v_msg;
    end if;
  end;
end
$$;

-- Sem impeditivo, apaga: anonimiza e guarda o registro financeiro.
reset role;
update public.payment_charges set status = 'paid'
where id = 'ac500000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub', 'ac000000-0000-4000-8000-000000000001', true);
set local role authenticated;

do $$
declare
  v jsonb;
begin
  v := public.delete_my_account('EXCLUIR');
  if v ->> 'ok' <> 'true' then
    raise exception 'exclusão sem ok: %', v;
  end if;
  -- Repetir não quebra.
  v := public.delete_my_account('EXCLUIR');
  if v ->> 'ok' <> 'true' then
    raise exception 'segunda exclusão sem ok: %', v;
  end if;
end
$$;

reset role;

do $$
declare
  p public.profiles%rowtype;
begin
  select * into p from public.profiles where id = 'ac000000-0000-4000-8000-000000000001';
  if p.display_name <> 'Conta excluída'
    or p.birth_date is not null or p.cpf is not null or p.phone is not null
    or p.username is not null or p.device_install_id is not null
    or p.deleted_at is null or p.show_in_room_ranking
  then
    raise exception 'perfil não foi anonimizado: %', p;
  end if;
  if exists (select 1 from public.friendships where requester_id = p.id or addressee_id = p.id)
    or exists (select 1 from public.app_notices where user_id = p.id)
    or exists (select 1 from public.saved_cards where user_id = p.id)
  then
    raise exception 'sobrou dado só pessoal';
  end if;
  if exists (select 1 from public.group_members where user_id = p.id and display_name <> 'Conta excluída') then
    raise exception 'nome ficou no grupo';
  end if;
  if exists (select 1 from public.room_reviews where author_id = p.id and comment <> '') then
    raise exception 'comentário da avaliação ficou';
  end if;
  -- O registro financeiro fica.
  if not exists (select 1 from public.payment_charges where user_id = p.id and amount_cents = 9000)
    or not exists (select 1 from public.scape_point_entries where user_id = p.id)
    or not exists (select 1 from public.group_members where user_id = p.id)
  then
    raise exception 'o registro financeiro não podia sumir';
  end if;
  -- A outra conta não foi tocada.
  if (select display_name from public.profiles where id = 'ac000000-0000-4000-8000-000000000002') <> 'Amiga' then
    raise exception 'outra conta mudou';
  end if;
end
$$;

-- Conta excluída não entra em grupo.
do $$
begin
  begin
    insert into public.group_members (group_id, user_id, display_name, payment_status)
    values ('ac400000-0000-4000-8000-000000000002', 'ac000000-0000-4000-8000-000000000001', 'Volta', 'pending');
    raise exception 'conta excluída entrou em grupo';
  exception when sqlstate '42501' then null;
  end;
end
$$;

rollback;
