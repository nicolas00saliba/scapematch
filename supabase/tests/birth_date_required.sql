-- Sem data de nascimento não entra nem cria grupo. Desfaz no fim.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('bd000000-0000-4000-8000-000000000001', 'adulto-bd@example.com',
   pg_catalog.jsonb_build_object('display_name', 'Adulto BD',
     'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '20 years')::date::text)),
  ('bd000000-0000-4000-8000-000000000002', 'sem-data-bd@example.com',
   '{"display_name":"Sem data BD"}'),
  ('bd000000-0000-4000-8000-000000000003', 'dona-bd@example.com',
   '{"display_name":"Dona BD"}');

update public.profiles set birth_date = null
where id = 'bd000000-0000-4000-8000-000000000002';

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'bd100000-0000-4000-8000-000000000001',
  'bd000000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Nascimento', 'Centro', 'Rua Nasc', '1', '80020010',
  -25.43, -49.27, 5000, 'cnpj', '73000000000101', '41988880003', 'approved'
);
insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'bd200000-0000-4000-8000-000000000001',
  'bd100000-0000-4000-8000-000000000001',
  'Sala Nascimento', '', 6, 2, 60, 'medium', 9000
);
insert into public.room_sessions (id, room_id, starts_at, availability)
values (
  'bd300000-0000-4000-8000-000000000001',
  'bd200000-0000-4000-8000-000000000001',
  '2037-02-10 18:00:00+00', 'partner_grid'
);

-- Adulto cria o grupo âncora.
insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values (
  'bd400000-0000-4000-8000-000000000001', 'curitiba',
  'bd100000-0000-4000-8000-000000000001',
  'bd200000-0000-4000-8000-000000000001',
  'bd300000-0000-4000-8000-000000000001',
  '2037-02-10 18:00:00+00', 4, 2, 9000, 'bd000000-0000-4000-8000-000000000001'
);
insert into public.group_members (group_id, user_id, display_name, payment_status)
values (
  'bd400000-0000-4000-8000-000000000001',
  'bd000000-0000-4000-8000-000000000001', 'Adulto BD', 'pending'
);

do $$
declare
  v_msg text;
begin
  begin
    insert into public.group_members (group_id, user_id, display_name, payment_status)
    values (
      'bd400000-0000-4000-8000-000000000001',
      'bd000000-0000-4000-8000-000000000002', 'Sem data BD', 'pending'
    );
    raise exception 'conta sem nascimento entrou em grupo' using errcode = 'XX000';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'birth_date_required' then
      raise exception 'motivo inesperado ao entrar: %', v_msg;
    end if;
  end;

  begin
    insert into public.groups (
      city_id, venue_id, room_id, session_id, starts_at,
      total_spots, minimum_spots, price_cents, created_by
    ) values (
      'curitiba', 'bd100000-0000-4000-8000-000000000001',
      'bd200000-0000-4000-8000-000000000001',
      'bd300000-0000-4000-8000-000000000001',
      '2037-02-10 18:00:00+00', 4, 2, 9000, 'bd000000-0000-4000-8000-000000000002'
    );
    raise exception 'conta sem nascimento criou grupo' using errcode = 'XX000';
  exception when sqlstate 'P0001' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'birth_date_required' then
      raise exception 'motivo inesperado ao criar: %', v_msg;
    end if;
  end;
end
$$;

-- Depois de informar um nascimento adulto, entra.
update public.profiles
set birth_date = ((now() at time zone 'America/Sao_Paulo')::date - interval '19 years')::date
where id = 'bd000000-0000-4000-8000-000000000002';

insert into public.group_members (group_id, user_id, display_name, payment_status)
values (
  'bd400000-0000-4000-8000-000000000001',
  'bd000000-0000-4000-8000-000000000002', 'Sem data BD', 'pending'
);

rollback;
