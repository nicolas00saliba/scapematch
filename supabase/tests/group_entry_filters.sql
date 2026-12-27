-- Filtros de entrada do grupo. Desfaz no fim.
-- Cobre grupo antigo aberto, perfil sem gênero, convite por insert,
-- convidado, fila, casa sem e-mail do dono e bot_readonly.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('ef000000-0000-4000-8000-000000000001', 'dona-ef@example.com',
    pg_catalog.jsonb_build_object('display_name', 'Dona EF',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '32 years')::date::text)),
  ('ef000000-0000-4000-8000-000000000002', null,
    pg_catalog.jsonb_build_object('display_name', 'Sem email',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '29 years')::date::text)),
  ('ef000000-0000-4000-8000-000000000003', 'bia-ef@example.com',
    pg_catalog.jsonb_build_object('display_name', 'Bia EF',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '30 years')::date::text)),
  ('ef000000-0000-4000-8000-000000000004', 'sem-genero@example.com',
    pg_catalog.jsonb_build_object('display_name', 'Sem genero',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '28 years')::date::text));

update public.profiles
set gender = 'woman', escape_experience = 'experienced', play_language = 'pt', play_style = 'focused'
where id = 'ef000000-0000-4000-8000-000000000001';

update public.profiles
set gender = 'woman'
where id = 'ef000000-0000-4000-8000-000000000003';

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'ef100000-0000-4000-8000-000000000001',
  'ef000000-0000-4000-8000-000000000002',
  'curitiba', 'Casa Previa', 'Centro', 'Rua Previa', '1', '80020010',
  -25.43, -49.27, 5000, 'cnpj', '74000000000101', '41988880004', 'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'ef200000-0000-4000-8000-000000000001',
  'ef100000-0000-4000-8000-000000000001',
  'Sala Filtro', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values
  ('ef300000-0000-4000-8000-000000000001', 'ef200000-0000-4000-8000-000000000001',
    '2037-03-10 18:00:00+00', 'partner_grid'),
  ('ef300000-0000-4000-8000-000000000002', 'ef200000-0000-4000-8000-000000000001',
    '2037-03-11 18:00:00+00', 'partner_grid');

-- Grupo antigo, sem filtro.
insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values (
  'ef400000-0000-4000-8000-000000000001', 'curitiba',
  'ef100000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000001',
  '2037-03-10 18:00:00+00', 4, 2, 9000,
  'ef000000-0000-4000-8000-000000000001'
);

insert into public.group_members (group_id, user_id, display_name, is_creator, payment_status)
values (
  'ef400000-0000-4000-8000-000000000001',
  'ef000000-0000-4000-8000-000000000001', 'Dona EF', true, 'pending'
);

-- Grupo com filtro.
insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by,
  entry_min_age, entry_max_age, entry_genders
) values (
  'ef400000-0000-4000-8000-000000000002', 'curitiba',
  'ef100000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  '2037-03-11 18:00:00+00', 4, 2, 9000,
  'ef000000-0000-4000-8000-000000000001',
  25, 40, array['woman']
);

insert into public.group_members (group_id, user_id, display_name, is_creator, payment_status)
values (
  'ef400000-0000-4000-8000-000000000002',
  'ef000000-0000-4000-8000-000000000001', 'Dona EF', true, 'pending'
);

do $$
declare
  v_msg text;
  v_guest uuid;
begin
  -- Grupo existente, sem filtro: quem não informou gênero entra.
  insert into public.group_members (group_id, user_id, display_name, payment_status)
  values (
    'ef400000-0000-4000-8000-000000000001',
    'ef000000-0000-4000-8000-000000000004', 'Sem genero', 'pending'
  );

  -- Casa cujo dono não tem e-mail: o grupo aberto continua aceitando.
  if not exists (
    select 1 from public.group_members
    where group_id = 'ef400000-0000-4000-8000-000000000001'
      and user_id = 'ef000000-0000-4000-8000-000000000004'
  ) then
    raise exception 'grupo aberto da casa sem e-mail recusou entrada';
  end if;

  begin
    insert into public.group_members (group_id, user_id, display_name, payment_status)
    values (
      'ef400000-0000-4000-8000-000000000002',
      'ef000000-0000-4000-8000-000000000004', 'Sem genero', 'pending'
    );
    raise exception 'perfil sem genero entrou no grupo filtrado';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'entry_gender_required' then
      raise exception 'motivo inesperado sem genero: %', v_msg;
    end if;
  end;

  -- Ainda não há cadeira, então create-charge não teria a quem cobrar.
  if exists (
    select 1 from public.group_members
    where group_id = 'ef400000-0000-4000-8000-000000000002'
      and user_id = 'ef000000-0000-4000-8000-000000000004'
  ) then
    raise exception 'cadeira recusada ficou gravada';
  end if;

  insert into public.group_members (group_id, user_id, display_name, payment_status)
  values (
    'ef400000-0000-4000-8000-000000000002',
    'ef000000-0000-4000-8000-000000000003', 'Bia EF', 'pending'
  );

  begin
    insert into public.waitlist (group_id, user_id, display_name)
    values (
      'ef400000-0000-4000-8000-000000000002',
      'ef000000-0000-4000-8000-000000000004', 'Sem genero'
    );
    raise exception 'fila aceitou quem o filtro barra';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'entry_gender_required' then
      raise exception 'motivo inesperado na fila: %', v_msg;
    end if;
  end;

  begin
    insert into public.group_members (
      group_id, user_id, display_name, payment_status, invited_by
    ) values (
      'ef400000-0000-4000-8000-000000000002',
      null, 'Convidada', 'pending',
      'ef000000-0000-4000-8000-000000000001'
    );
    raise exception 'convidado entrou sem o filtro';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'entry_guest_required' then
      raise exception 'motivo inesperado do convidado direto: %', v_msg;
    end if;
  end;

  perform pg_catalog.set_config('request.jwt.claim.sub', 'ef000000-0000-4000-8000-000000000001', true);
  begin
    perform public.add_group_guest(
      'ef400000-0000-4000-8000-000000000002', 'Convidada', null
    );
    raise exception 'add_group_guest aceitou convidado sem idade';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'entry_age_required' then
      raise exception 'motivo inesperado do convidado: %', v_msg;
    end if;
  end;

  v_guest := public.add_group_guest(
    'ef400000-0000-4000-8000-000000000002',
    'Convidada',
    null,
    31,
    'woman',
    null,
    null,
    null
  );
  if v_guest is null then
    raise exception 'convidada que combina não sentou';
  end if;

  -- Cobrança só existe depois da cadeira. A recusa não deixou pagamento.
  if exists (
    select 1 from public.payment_charges
    where group_id = 'ef400000-0000-4000-8000-000000000002'
      and user_id = 'ef000000-0000-4000-8000-000000000004'
  ) then
    raise exception 'houve cobrança para quem não entrou';
  end if;
end $$;

do $$
begin
  if has_column_privilege('bot_readonly', 'public.profiles', 'gender', 'select')
     or has_column_privilege('bot_readonly', 'public.profiles', 'escape_experience', 'select')
     or has_column_privilege('bot_readonly', 'public.profiles', 'play_language', 'select')
     or has_column_privilege('bot_readonly', 'public.profiles', 'play_style', 'select') then
    raise exception 'bot_readonly lê preferência opcional do perfil';
  end if;
  if not has_column_privilege('bot_readonly', 'public.profiles', 'display_name', 'select') then
    raise exception 'bot_readonly perdeu display_name';
  end if;
  if has_table_privilege('anon', 'public.profiles', 'select') then
    raise exception 'anon ganhou select de tabela em profiles';
  end if;
end $$;

rollback;
