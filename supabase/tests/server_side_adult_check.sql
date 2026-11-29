-- Maioridade no servidor. Desfaz no fim.

\set ON_ERROR_STOP on

begin;

-- Cadastro direto na API com nascimento de menor é recusado,
-- inclusive faltando um dia para os 18 anos.
do $$
begin
  begin
    insert into auth.users (id, email, raw_user_meta_data)
    values (
      'ad000000-0000-4000-8000-000000000001', 'menor-cadastro@example.com',
      pg_catalog.jsonb_build_object(
        'display_name', 'Menor',
        'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '17 years')::date::text
      )
    );
    raise exception 'cadastro de menor passou';
  exception when sqlstate '22023' then null;
  end;
  begin
    insert into auth.users (id, email, raw_user_meta_data)
    values (
      'ad000000-0000-4000-8000-000000000001', 'quase@example.com',
      pg_catalog.jsonb_build_object(
        'display_name', 'Quase',
        'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '18 years' + interval '1 day')::date::text
      )
    );
    raise exception 'cadastro de quase-18 passou';
  exception when sqlstate '22023' then null;
  end;
end
$$;

-- Quem faz 18 hoje, quem não informa e a dona da casa entram normalmente.
insert into auth.users (id, email, raw_user_meta_data) values
  ('ad000000-0000-4000-8000-000000000002', 'adulto@example.com',
   pg_catalog.jsonb_build_object('display_name', 'Adulto',
     'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '18 years')::date::text)),
  ('ad000000-0000-4000-8000-000000000003', 'sem-data@example.com',
   '{"display_name":"Sem data"}'),
  ('ad000000-0000-4000-8000-000000000004', 'dona@example.com',
   '{"display_name":"Dona"}'),
  ('ad000000-0000-4000-8000-000000000005', 'menor-api@example.com',
   '{"display_name":"Menor API"}'),
  ('ad000000-0000-4000-8000-000000000006', 'sai-da-conta@example.com',
   pg_catalog.jsonb_build_object('display_name', 'Sai da conta',
     'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '30 years')::date::text));

update public.profiles set birth_date = null
where id = 'ad000000-0000-4000-8000-000000000003';

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'ad100000-0000-4000-8000-000000000001',
  'ad000000-0000-4000-8000-000000000004',
  'curitiba', 'Casa Idade', 'Centro', 'Rua Idade', '1', '80020010',
  -25.43, -49.27, 5000, 'cnpj', '72000000000101', '41988880002', 'approved'
);
insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'ad200000-0000-4000-8000-000000000001',
  'ad100000-0000-4000-8000-000000000001',
  'Sala Idade', '', 6, 2, 60, 'medium', 9000
);
insert into public.room_sessions (id, room_id, starts_at, availability)
values (
  'ad300000-0000-4000-8000-000000000001',
  'ad200000-0000-4000-8000-000000000001',
  '2037-01-10 18:00:00+00', 'partner_grid'
);
insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values (
  'ad400000-0000-4000-8000-000000000001', 'curitiba',
  'ad100000-0000-4000-8000-000000000001',
  'ad200000-0000-4000-8000-000000000001',
  'ad300000-0000-4000-8000-000000000001',
  '2037-01-10 18:00:00+00', 4, 2, 9000, 'ad000000-0000-4000-8000-000000000002'
);

insert into public.group_members (group_id, user_id, display_name, payment_status)
values
  ('ad400000-0000-4000-8000-000000000001', 'ad000000-0000-4000-8000-000000000002', 'Adulto', 'pending');
-- Conta sem nascimento não entra: coberto em birth_date_required.sql.

-- Conta que já existia como menor (nascimento gravado pelo servidor).
update public.profiles
set birth_date = ((now() at time zone 'America/Sao_Paulo')::date - interval '16 years')::date
where id = 'ad000000-0000-4000-8000-000000000005';

do $$
begin
  begin
    insert into public.group_members (group_id, user_id, display_name, payment_status)
    values ('ad400000-0000-4000-8000-000000000001', 'ad000000-0000-4000-8000-000000000005', 'Menor API', 'pending');
    raise exception 'menor entrou em grupo';
  exception when sqlstate '42501' then null;
  end;
  begin
    insert into public.groups (
      city_id, venue_id, room_id, session_id, starts_at,
      total_spots, minimum_spots, price_cents, created_by
    ) values (
      'curitiba', 'ad100000-0000-4000-8000-000000000001',
      'ad200000-0000-4000-8000-000000000001',
      'ad300000-0000-4000-8000-000000000001',
      '2037-01-10 18:00:00+00', 4, 2, 9000, 'ad000000-0000-4000-8000-000000000005'
    );
    raise exception 'menor criou grupo';
  exception when sqlstate '42501' then null;
  end;
end
$$;

-- Cobrança não ganhou gatilho: o insert de um adulto segue como antes.
insert into public.payment_charges (
  group_id, user_id, venue_id, amount_cents, billing_type, status,
  idempotency_key, commission_bps
) values (
  'ad400000-0000-4000-8000-000000000001',
  'ad000000-0000-4000-8000-000000000002',
  'ad100000-0000-4000-8000-000000000001',
  9000, 'PIX', 'pending', 'idem-adulto', 1000
);
do $$
begin
  if exists (
    select 1 from pg_trigger
    where tgrelid = 'public.payment_charges'::regclass
      and tgname = 'charges_reject_minor'
  ) then
    raise exception 'payment_charges não devia ter gatilho de idade';
  end if;
end
$$;

-- Nascimento definido não muda pela conta do jogador.
select set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000002', true);
set local role authenticated;

do $$
begin
  begin
    update public.profiles
    set birth_date = '1980-01-01'
    where id = 'ad000000-0000-4000-8000-000000000002';
    raise exception 'jogador trocou o nascimento';
  exception when sqlstate '42501' then null;
  end;
  -- Gravar o mesmo valor é aceito (o app regrava no cadastro).
  update public.profiles
  set birth_date = ((now() at time zone 'America/Sao_Paulo')::date - interval '18 years')::date,
      display_name = 'Adulto Novo'
  where id = 'ad000000-0000-4000-8000-000000000002';
end
$$;

-- Quem não tinha nascimento define uma vez.
select set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000003', true);
do $$
begin
  update public.profiles set birth_date = '1995-03-04'
  where id = 'ad000000-0000-4000-8000-000000000003';
  if (select birth_date from public.profiles
      where id = 'ad000000-0000-4000-8000-000000000003') <> '1995-03-04' then
    raise exception 'nascimento vazio não foi definido';
  end if;
  begin
    update public.profiles set birth_date = '1999-03-04'
    where id = 'ad000000-0000-4000-8000-000000000003';
    raise exception 'segunda troca passou';
  exception when sqlstate '42501' then null;
  end;
end
$$;

reset role;

-- A exclusão da conta (que zera o nascimento) continua funcionando.
select set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000006', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;
do $$
begin
  if (select birth_date from public.profiles
      where id = 'ad000000-0000-4000-8000-000000000006') is not null
    or (select deleted_at from public.profiles
        where id = 'ad000000-0000-4000-8000-000000000006') is null
  then
    raise exception 'exclusão não zerou o nascimento';
  end if;
end
$$;

-- Permissões das funções novas.
do $$
begin
  if has_function_privilege('anon', 'private.is_adult(date)', 'execute')
    or has_function_privilege('authenticated', 'private.is_adult(date)', 'execute')
    or has_function_privilege('authenticated', 'private.reject_minor_player()', 'execute')
    or has_function_privilege('authenticated', 'private.profiles_birth_once()', 'execute')
  then
    raise exception 'função privada exposta';
  end if;
end
$$;

rollback;
