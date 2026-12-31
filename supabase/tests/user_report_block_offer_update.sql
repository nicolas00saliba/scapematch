-- Abrir oferta da espera para quem está bloqueado é recusado.
-- Encerrar a oferta continua permitido. Não fala com o remoto.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  (
    'd9a10000-0000-4000-8000-000000000001',
    'ana-oferta@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Ana Oferta',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '24 years')::date::text
    )
  ),
  (
    'd9a10000-0000-4000-8000-000000000002',
    'bruno-oferta@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Bruno Oferta',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '26 years')::date::text
    )
  ),
  (
    'd9a10000-0000-4000-8000-000000000003',
    'casa-oferta@example.com',
    '{"display_name":"Casa Oferta"}'
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'd9a20000-0000-4000-8000-000000000001',
  'd9a10000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Oferta', 'Centro', 'Rua da Oferta', '8',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '73000000000994', '4191000097',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'd9a30000-0000-4000-8000-000000000001',
  'd9a20000-0000-4000-8000-000000000001',
  'Sala Oferta', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values (
  'd9a40000-0000-4000-8000-000000000001',
  'd9a30000-0000-4000-8000-000000000001',
  '2037-06-10 18:00:00+00',
  'partner_grid'
);

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values (
  'd9a50000-0000-4000-8000-000000000001', 'curitiba',
  'd9a20000-0000-4000-8000-000000000001',
  'd9a30000-0000-4000-8000-000000000001',
  'd9a40000-0000-4000-8000-000000000001',
  '2037-06-10 18:00:00+00', 2, 2, 9000,
  'd9a10000-0000-4000-8000-000000000001'
);

insert into public.group_members (group_id, user_id, display_name, is_creator, payment_status)
values (
  'd9a50000-0000-4000-8000-000000000001',
  'd9a10000-0000-4000-8000-000000000001',
  'Ana Oferta', true, 'pending'
);

insert into public.waitlist (group_id, user_id, display_name)
values (
  'd9a50000-0000-4000-8000-000000000001',
  'd9a10000-0000-4000-8000-000000000002',
  'Bruno Oferta'
);

select set_config('request.jwt.claim.sub', 'd9a10000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
select public.block_user('d9a10000-0000-4000-8000-000000000002');
reset role;

do $$
declare
  v_msg text;
begin
  begin
    update public.waitlist
    set offer_expires_at = now() + interval '2 hours'
    where group_id = 'd9a50000-0000-4000-8000-000000000001'
      and user_id = 'd9a10000-0000-4000-8000-000000000002';
    raise exception 'oferta bloqueada passou';
  exception
    when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> 'blocked' then
        raise exception 'oferta bloqueada: %', v_msg;
      end if;
  end;
end
$$;

update public.waitlist
set display_name = 'Bruno Oferta'
where group_id = 'd9a50000-0000-4000-8000-000000000001'
  and user_id = 'd9a10000-0000-4000-8000-000000000002';

rollback;
