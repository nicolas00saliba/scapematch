-- Gatilho de UPDATE, espera sem bloqueado e bot_readonly fora das tabelas
-- restritas. Roda no Postgres local. Não fala com o remoto.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  (
    'b1000000-0000-4000-8000-000000000001',
    'ana-guarda@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Ana Guarda',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '24 years')::date::text
    )
  ),
  (
    'b1000000-0000-4000-8000-000000000002',
    'bruno-guarda@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Bruno Guarda',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '26 years')::date::text
    )
  ),
  (
    'b1000000-0000-4000-8000-000000000003',
    'casa-guarda@example.com',
    '{"display_name":"Casa Guarda"}'
  ),
  (
    'b1000000-0000-4000-8000-000000000005',
    'caio-guarda@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Caio Guarda',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '22 years')::date::text
    )
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'b1100000-0000-4000-8000-000000000001',
  'b1000000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Guarda', 'Centro', 'Rua da Guarda', '8',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '73000000000992', '4191000098',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'b1200000-0000-4000-8000-000000000001',
  'b1100000-0000-4000-8000-000000000001',
  'Sala Guarda', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values
  (
    'b1300000-0000-4000-8000-000000000001',
    'b1200000-0000-4000-8000-000000000001',
    '2037-05-10 18:00:00+00',
    'partner_grid'
  ),
  (
    'b1300000-0000-4000-8000-000000000002',
    'b1200000-0000-4000-8000-000000000001',
    '2037-05-11 18:00:00+00',
    'partner_grid'
  );

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values
  (
    'b1400000-0000-4000-8000-000000000001', 'curitiba',
    'b1100000-0000-4000-8000-000000000001',
    'b1200000-0000-4000-8000-000000000001',
    'b1300000-0000-4000-8000-000000000001',
    '2037-05-10 18:00:00+00', 2, 2, 9000,
    'b1000000-0000-4000-8000-000000000001'
  ),
  (
    'b1400000-0000-4000-8000-000000000002', 'curitiba',
    'b1100000-0000-4000-8000-000000000001',
    'b1200000-0000-4000-8000-000000000001',
    'b1300000-0000-4000-8000-000000000002',
    '2037-05-11 18:00:00+00', 2, 2, 9000,
    'b1000000-0000-4000-8000-000000000001'
  );

insert into public.group_members (group_id, user_id, display_name, is_creator, payment_status)
values
  (
    'b1400000-0000-4000-8000-000000000001',
    'b1000000-0000-4000-8000-000000000001',
    'Ana Guarda', true, 'pending'
  ),
  (
    'b1400000-0000-4000-8000-000000000001',
    'b1000000-0000-4000-8000-000000000002',
    'Bruno Guarda', false, 'pending'
  ),
  (
    'b1400000-0000-4000-8000-000000000002',
    'b1000000-0000-4000-8000-000000000001',
    'Ana Guarda', true, 'pending'
  );

-- Bruno entra na espera antes do bloqueio. O insert ainda aceita.
insert into public.waitlist (group_id, user_id, display_name, joined_at)
values
  (
    'b1400000-0000-4000-8000-000000000002',
    'b1000000-0000-4000-8000-000000000002',
    'Bruno Guarda',
    now() - interval '3 minutes'
  ),
  (
    'b1400000-0000-4000-8000-000000000002',
    'b1000000-0000-4000-8000-000000000005',
    'Caio Guarda',
    now() - interval '2 minutes'
  );

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
select public.block_user('b1000000-0000-4000-8000-000000000002');
reset role;

-- Bruno sai e tenta voltar por UPDATE, sem passar pelo insert.
update public.group_members
set attendance = 'cancelled'
where group_id = 'b1400000-0000-4000-8000-000000000001'
  and user_id = 'b1000000-0000-4000-8000-000000000002';

do $$
declare
  v_msg text;
begin
  begin
    update public.group_members
    set attendance = 'joined'
    where group_id = 'b1400000-0000-4000-8000-000000000001'
      and user_id = 'b1000000-0000-4000-8000-000000000002';
    raise exception 'update recolocou bloqueado na cadeira';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'blocked' then
        raise exception 'update da cadeira: %', v_msg;
      end if;
  end;
end
$$;

-- Pagamento de quem já está sentado continua podendo ser atualizado.
update public.group_members
set payment_status = 'pending'
where group_id = 'b1400000-0000-4000-8000-000000000001'
  and user_id = 'b1000000-0000-4000-8000-000000000001';

do $$
declare
  v_msg text;
begin
  begin
    update public.waitlist
    set user_id = 'b1000000-0000-4000-8000-000000000002'
    where group_id = 'b1400000-0000-4000-8000-000000000002'
      and user_id = 'b1000000-0000-4000-8000-000000000005';
    raise exception 'update da espera passou o bloqueio';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'blocked' then
        raise exception 'update da espera: %', v_msg;
      end if;
  end;
end
$$;

-- Grupo 2 tem uma cadeira livre. A oferta pula Bruno, que está bloqueado.
select private.offer_waitlist('b1400000-0000-4000-8000-000000000002');

do $$
declare
  v_bruno timestamptz;
  v_caio timestamptz;
begin
  select offer_expires_at into v_bruno
  from public.waitlist
  where group_id = 'b1400000-0000-4000-8000-000000000002'
    and user_id = 'b1000000-0000-4000-8000-000000000002';
  select offer_expires_at into v_caio
  from public.waitlist
  where group_id = 'b1400000-0000-4000-8000-000000000002'
    and user_id = 'b1000000-0000-4000-8000-000000000005';
  if v_bruno is not null then
    raise exception 'bloqueado recebeu a oferta da espera';
  end if;
  if v_caio is null then
    raise exception 'a espera não ofereceu a vaga para quem não está bloqueado';
  end if;
end
$$;

do $$
begin
  if has_table_privilege('bot_readonly', 'public.user_reports', 'select')
     or has_table_privilege('bot_readonly', 'public.user_report_attempts', 'select')
     or has_table_privilege('authenticated', 'public.user_reports', 'select')
     or has_table_privilege('anon', 'public.user_reports', 'select') then
    raise exception 'tabela restrita voltou a ser legível';
  end if;
end
$$;

rollback;
