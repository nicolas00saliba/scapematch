-- Saldo calculado pelas reservas. Sem PagBank. Desfaz no final.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('e8c10000-0000-4000-8000-000000000001', 'saldo-dono@example.com', '{"display_name":"Dono"}'),
  ('e8c10000-0000-4000-8000-000000000002', 'saldo-jog@example.com', '{"display_name":"Jog"}'),
  ('e8c10000-0000-4000-8000-000000000003', 'saldo-outro@example.com', '{"display_name":"Outro"}'),
  ('e8c10000-0000-4000-8000-000000000004', 'saldo-admin@example.com', '{"display_name":"Admin"}');

insert into public.admins (user_id)
values ('e8c10000-0000-4000-8000-000000000004');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'e8c20000-0000-4000-8000-000000000001',
  'e8c10000-0000-4000-8000-000000000001',
  'curitiba', 'Casa do Livro', 'Centro', 'Rua do Livro', '8',
  '80010000', -25.43, -49.27, 5000, 'cnpj', '71234567000983',
  '4130000984', 'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'e8c30000-0000-4000-8000-000000000001',
  'e8c20000-0000-4000-8000-000000000001',
  'Sala do Livro', '', 6, 2, 60, 'medium', 10000
);

insert into public.room_sessions (id, room_id, starts_at, availability, cancelled_at)
values
  ('e8c31000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', '2027-06-01 18:00:00+00', 'partner_grid', null),
  ('e8c31000-0000-4000-8000-000000000002', 'e8c30000-0000-4000-8000-000000000001', '2026-01-01 18:00:00+00', 'partner_grid', null),
  ('e8c31000-0000-4000-8000-000000000003', 'e8c30000-0000-4000-8000-000000000001', '2026-02-01 18:00:00+00', 'partner_grid', null),
  ('e8c31000-0000-4000-8000-000000000004', 'e8c30000-0000-4000-8000-000000000001', '2026-03-01 18:00:00+00', 'partner_grid', null),
  ('e8c31000-0000-4000-8000-000000000005', 'e8c30000-0000-4000-8000-000000000001', '2027-07-01 18:00:00+00', 'partner_grid', null),
  ('e8c31000-0000-4000-8000-000000000006', 'e8c30000-0000-4000-8000-000000000001', '2026-01-02 18:00:00+00', 'partner_grid', null);

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by, confirmed_at, cancelled_at
) values
  ('e8c40000-0000-4000-8000-000000000001', 'curitiba', 'e8c20000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', 'e8c31000-0000-4000-8000-000000000001', '2027-06-01 18:00:00+00', 4, 2, 10000, 'e8c10000-0000-4000-8000-000000000002', '2026-11-01 12:00:00+00', null),
  ('e8c40000-0000-4000-8000-000000000002', 'curitiba', 'e8c20000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', 'e8c31000-0000-4000-8000-000000000002', '2026-01-01 18:00:00+00', 4, 2, 10000, 'e8c10000-0000-4000-8000-000000000002', '2025-12-01 12:00:00+00', null),
  ('e8c40000-0000-4000-8000-000000000003', 'curitiba', 'e8c20000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', 'e8c31000-0000-4000-8000-000000000003', '2026-02-01 18:00:00+00', 4, 2, 10000, 'e8c10000-0000-4000-8000-000000000002', '2026-01-01 12:00:00+00', '2026-01-15 12:00:00+00'),
  ('e8c40000-0000-4000-8000-000000000004', 'curitiba', 'e8c20000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', 'e8c31000-0000-4000-8000-000000000004', '2026-03-01 18:00:00+00', 4, 2, 10000, 'e8c10000-0000-4000-8000-000000000002', '2026-02-01 12:00:00+00', null),
  ('e8c40000-0000-4000-8000-000000000005', 'curitiba', 'e8c20000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', 'e8c31000-0000-4000-8000-000000000005', '2027-07-01 18:00:00+00', 4, 2, 10000, 'e8c10000-0000-4000-8000-000000000002', '2026-11-01 12:00:00+00', null),
  ('e8c40000-0000-4000-8000-000000000006', 'curitiba', 'e8c20000-0000-4000-8000-000000000001', 'e8c30000-0000-4000-8000-000000000001', 'e8c31000-0000-4000-8000-000000000006', '2026-01-02 18:00:00+00', 4, 2, 10000, 'e8c10000-0000-4000-8000-000000000002', null, null);

insert into public.payment_charges (
  id, group_id, user_id, venue_id, amount_cents, billing_type, status,
  provider, provider_ref, provider_split_id, idempotency_key, wallet_id,
  commission_bps, paid_at, refund_requested_at, custody_release_attempts,
  custody_released_at
) values
  ('e8c50000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000001', 'e8c10000-0000-4000-8000-000000000002', 'e8c20000-0000-4000-8000-000000000001', 10000, 'PIX', 'paid', 'pagbank', 'ORDE_A', 'SPLI_A', 'idem-saldo-a', 'wal', 1000, '2026-11-01 12:00:00+00', null, 0, null),
  ('e8c50000-0000-4000-8000-000000000002', 'e8c40000-0000-4000-8000-000000000002', 'e8c10000-0000-4000-8000-000000000002', 'e8c20000-0000-4000-8000-000000000001', 10000, 'PIX', 'paid', 'pagbank', 'ORDE_B', 'SPLI_B', 'idem-saldo-b', 'wal', 1000, '2025-12-01 12:00:00+00', null, 0, '2026-01-01 18:05:00+00'),
  ('e8c50000-0000-4000-8000-000000000003', 'e8c40000-0000-4000-8000-000000000003', 'e8c10000-0000-4000-8000-000000000002', 'e8c20000-0000-4000-8000-000000000001', 7500, 'PIX', 'paid', 'pagbank', 'ORDE_C', 'SPLI_C', 'idem-saldo-c', 'wal', 1000, '2026-01-01 12:00:00+00', null, 0, null),
  ('e8c50000-0000-4000-8000-000000000004', 'e8c40000-0000-4000-8000-000000000004', 'e8c10000-0000-4000-8000-000000000002', 'e8c20000-0000-4000-8000-000000000001', 6400, 'PIX', 'paid', 'pagbank', 'ORDE_D', 'SPLI_D', 'idem-saldo-d', 'wal', 1000, '2026-02-01 12:00:00+00', null, 0, '2026-03-01 18:05:00+00'),
  ('e8c50000-0000-4000-8000-000000000005', 'e8c40000-0000-4000-8000-000000000005', 'e8c10000-0000-4000-8000-000000000002', 'e8c20000-0000-4000-8000-000000000001', 3100, 'PIX', 'paid', 'pagbank', 'ORDE_E', 'SPLI_E', 'idem-saldo-e', 'wal', 1000, '2026-11-01 12:00:00+00', null, 8, null),
  ('e8c50000-0000-4000-8000-000000000006', 'e8c40000-0000-4000-8000-000000000006', 'e8c10000-0000-4000-8000-000000000002', 'e8c20000-0000-4000-8000-000000000001', 1650, 'PIX', 'paid', 'pagbank', 'ORDE_F', 'SPLI_F', 'idem-saldo-f', 'wal', 1000, '2026-01-02 12:00:00+00', null, 0, null);

insert into public.ledger_entries (
  venue_id, group_id, user_id, account, direction, kind, amount_cents, payment_charge_id
) values
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000001', 'e8c10000-0000-4000-8000-000000000002', 'house', 'credit', 'house_net', 9000, 'e8c50000-0000-4000-8000-000000000001'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000001', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'credit', 'commission', 1000, 'e8c50000-0000-4000-8000-000000000001'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000002', 'e8c10000-0000-4000-8000-000000000002', 'house', 'credit', 'house_net', 8000, 'e8c50000-0000-4000-8000-000000000002'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000002', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'credit', 'commission', 2000, 'e8c50000-0000-4000-8000-000000000002'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000003', 'e8c10000-0000-4000-8000-000000000002', 'house', 'credit', 'house_net', 7000, 'e8c50000-0000-4000-8000-000000000003'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000003', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'credit', 'commission', 500, 'e8c50000-0000-4000-8000-000000000003'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000004', 'e8c10000-0000-4000-8000-000000000002', 'house', 'credit', 'house_net', 6000, 'e8c50000-0000-4000-8000-000000000004'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000004', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'credit', 'commission', 400, 'e8c50000-0000-4000-8000-000000000004'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000004', 'e8c10000-0000-4000-8000-000000000002', 'house', 'debit', 'house_refund', 6000, 'e8c50000-0000-4000-8000-000000000004'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000004', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'debit', 'commission_refund', 400, 'e8c50000-0000-4000-8000-000000000004'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000005', 'e8c10000-0000-4000-8000-000000000002', 'house', 'credit', 'house_net', 3000, 'e8c50000-0000-4000-8000-000000000005'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000005', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'credit', 'commission', 100, 'e8c50000-0000-4000-8000-000000000005'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000006', 'e8c10000-0000-4000-8000-000000000002', 'house', 'credit', 'house_net', 1500, 'e8c50000-0000-4000-8000-000000000006'),
  ('e8c20000-0000-4000-8000-000000000001', 'e8c40000-0000-4000-8000-000000000006', 'e8c10000-0000-4000-8000-000000000002', 'platform', 'credit', 'commission', 150, 'e8c50000-0000-4000-8000-000000000006');

do $$
declare
  v_sold bigint;
  v_hold bigint;
  v_released bigint;
  v_platform bigint;
begin
  if has_function_privilege(
    'anon', 'public.venue_reservation_balance(uuid)', 'execute'
  ) or not has_function_privilege(
    'authenticated', 'public.venue_reservation_balance(uuid)', 'execute'
  ) or has_function_privilege(
    'anon', 'public.platform_released_commission_cents()', 'execute'
  ) or has_function_privilege(
    'authenticated', 'public.platform_released_commission_cents()', 'execute'
  ) or not has_function_privilege(
    'service_role', 'public.platform_released_commission_cents()', 'execute'
  ) then
    raise exception 'grant do saldo calculado saiu do combinado';
  end if;

  perform set_config('request.jwt.claim.sub', '', true);
  if exists (
    select 1 from public.venue_reservation_balance('e8c20000-0000-4000-8000-000000000001')
  ) then
    raise exception 'sem login leu o saldo da casa';
  end if;

  perform set_config(
    'request.jwt.claim.sub', 'e8c10000-0000-4000-8000-000000000003', true
  );
  if exists (
    select 1 from public.venue_reservation_balance('e8c20000-0000-4000-8000-000000000001')
  ) then
    raise exception 'outra pessoa leu o saldo da casa';
  end if;

  perform set_config(
    'request.jwt.claim.sub', 'e8c10000-0000-4000-8000-000000000001', true
  );
  select sold_cents, to_release_cents, released_cents
    into v_sold, v_hold, v_released
  from public.venue_reservation_balance('e8c20000-0000-4000-8000-000000000001');

  -- 10000 + 10000 + 7500 + 0 + 3100 + 1650
  if v_sold is distinct from 32250
    or v_hold is distinct from 9000
    or v_released is distinct from 8000
  then
    raise exception 'saldo da casa % / % / %', v_sold, v_hold, v_released;
  end if;

  if private.charge_awaits_session_release('e8c50000-0000-4000-8000-000000000001') is not true
    or private.charge_awaits_session_release('e8c50000-0000-4000-8000-000000000002')
    or private.charge_awaits_session_release('e8c50000-0000-4000-8000-000000000003')
    or private.charge_awaits_session_release('e8c50000-0000-4000-8000-000000000005')
    or private.charge_awaits_session_release('e8c50000-0000-4000-8000-000000000006')
  then
    raise exception 'a espera da sessão misturou cobrança que não libera';
  end if;

  select public.platform_released_commission_cents() into v_platform;
  if v_platform is distinct from 2000 then
    raise exception 'comissão liberada %', v_platform;
  end if;

  perform set_config(
    'request.jwt.claim.sub', 'e8c10000-0000-4000-8000-000000000004', true
  );
  select sold_cents into v_sold
  from public.venue_reservation_balance('e8c20000-0000-4000-8000-000000000001');
  if v_sold is distinct from 32250 then
    raise exception 'admin não leu o vendido %', v_sold;
  end if;
end;
$$;

rollback;
