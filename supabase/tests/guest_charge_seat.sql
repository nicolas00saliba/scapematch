-- Cobrança de convidado não é a vaga, a partida nem o estorno de quem convidou.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'c8100001-0000-4000-8000-000000000001',
    'cadeira-host@example.com',
    '{"display_name":"Quem Convidou"}'
  ),
  (
    'c8100001-0000-4000-8000-000000000002',
    'cadeira-casa@example.com',
    '{"display_name":"Casa Cadeira"}'
  ),
  (
    'c8100001-0000-4000-8000-000000000003',
    'cadeira-admin@example.com',
    '{"display_name":"Admin Cadeira"}'
  );

insert into public.admins (user_id)
values ('c8100001-0000-4000-8000-000000000003');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'c8200001-0000-4000-8000-000000000001',
  'c8100001-0000-4000-8000-000000000002',
  'curitiba',
  'Casa da Cadeira',
  'Centro',
  'Rua da Cadeira',
  '18',
  '80010018',
  -25.43,
  -49.27,
  5000,
  'cnpj',
  '77666555000144',
  '41988880018',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'c8300001-0000-4000-8000-000000000001',
  'c8200001-0000-4000-8000-000000000001',
  'Sala da Cadeira',
  '',
  6,
  2,
  60,
  'medium',
  10000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values
  (
    'c8400001-0000-4000-8000-000000000001',
    'c8300001-0000-4000-8000-000000000001',
    now() + interval '3 days',
    'partner_grid'
  ),
  (
    'c8400001-0000-4000-8000-000000000002',
    'c8300001-0000-4000-8000-000000000001',
    now() - interval '2 hours',
    'partner_grid'
  );

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by, confirmed_at
) values
  (
    'c8500001-0000-4000-8000-000000000001',
    'curitiba',
    'c8200001-0000-4000-8000-000000000001',
    'c8300001-0000-4000-8000-000000000001',
    'c8400001-0000-4000-8000-000000000001',
    now() + interval '3 days',
    4,
    2,
    10000,
    'c8100001-0000-4000-8000-000000000001',
    now()
  ),
  (
    'c8500001-0000-4000-8000-000000000002',
    'curitiba',
    'c8200001-0000-4000-8000-000000000001',
    'c8300001-0000-4000-8000-000000000001',
    'c8400001-0000-4000-8000-000000000002',
    now() - interval '2 hours',
    4,
    2,
    10000,
    'c8100001-0000-4000-8000-000000000001',
    now() - interval '1 day'
  );

insert into public.group_members (
  id, group_id, user_id, display_name, is_creator, attendance, payment_status
) values
  (
    'c8600001-0000-4000-8000-000000000001',
    'c8500001-0000-4000-8000-000000000001',
    'c8100001-0000-4000-8000-000000000001',
    'Quem Convidou',
    true,
    'confirmed',
    'paid'
  ),
  (
    'c8600001-0000-4000-8000-000000000003',
    'c8500001-0000-4000-8000-000000000002',
    'c8100001-0000-4000-8000-000000000001',
    'Quem Convidou',
    true,
    'confirmed',
    'paid'
  );

insert into public.group_members (
  id, group_id, user_id, display_name, is_creator, attendance, payment_status,
  invited_by
) values
  (
    'c8600001-0000-4000-8000-000000000002',
    'c8500001-0000-4000-8000-000000000001',
    null,
    'Prima',
    false,
    'confirmed',
    'paid',
    'c8100001-0000-4000-8000-000000000001'
  ),
  (
    'c8600001-0000-4000-8000-000000000004',
    'c8500001-0000-4000-8000-000000000002',
    null,
    'Prima',
    false,
    'confirmed',
    'paid',
    'c8100001-0000-4000-8000-000000000001'
  );

insert into public.payment_charges (
  id, group_id, user_id, venue_id, amount_cents, billing_type, status,
  provider, provider_ref, idempotency_key, commission_bps, paid_at, created_at
) values (
  'c8700001-0000-4000-8000-000000000001',
  'c8500001-0000-4000-8000-000000000001',
  'c8100001-0000-4000-8000-000000000001',
  'c8200001-0000-4000-8000-000000000001',
  10000,
  'PIX',
  'paid',
  'pagbank',
  'CHAR_CADEIRA_HOST',
  'idem-cadeira-host',
  1000,
  now() - interval '2 hours',
  now() - interval '2 hours'
);

do $$
declare
  v_queued boolean;
  v_rows integer;
  v_host integer;
  v_guest integer;
  v_preview integer;
  v_message text;
  v_discount integer;
  v_wanted integer;
  v_plays integer;
begin
  v_queued := private.enqueue_member_refund(
    'c8500001-0000-4000-8000-000000000001',
    'c8100001-0000-4000-8000-000000000001',
    'c8600001-0000-4000-8000-000000000002'
  );
  if v_queued then
    raise exception 'convidado sem cobrança entrou na fila';
  end if;
  select count(*) into v_rows from public.member_refund_queue
  where member_id = 'c8600001-0000-4000-8000-000000000002';
  if v_rows <> 0 then
    raise exception 'fila do convidado sem cobrança: %', v_rows;
  end if;

  v_queued := private.enqueue_member_refund(
    'c8500001-0000-4000-8000-000000000001',
    'c8100001-0000-4000-8000-000000000001',
    'c8600001-0000-4000-8000-000000000001'
  );
  if not v_queued then
    raise exception 'a própria vaga antiga não entrou na fila';
  end if;
  if (
    select charge_id from public.member_refund_queue
    where member_id = 'c8600001-0000-4000-8000-000000000001'
  ) is distinct from 'c8700001-0000-4000-8000-000000000001' then
    raise exception 'a fila da própria vaga pegou outra cobrança';
  end if;

  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, billing_type, status,
    provider, provider_ref, idempotency_key, commission_bps, paid_at,
    created_at, member_id, guest_seat
  ) values (
    'c8700001-0000-4000-8000-000000000002',
    'c8500001-0000-4000-8000-000000000001',
    'c8100001-0000-4000-8000-000000000001',
    'c8200001-0000-4000-8000-000000000001',
    3000,
    'PIX',
    'paid',
    'pagbank',
    'CHAR_CADEIRA_GUEST',
    'idem-cadeira-guest',
    1000,
    now(),
    now(),
    'c8600001-0000-4000-8000-000000000002',
    true
  );

  select private.member_refund_cash_cents(c, 'refund') into v_host
  from public.payment_charges c
  where c.id = 'c8700001-0000-4000-8000-000000000001';
  select private.member_refund_cash_cents(c, 'refund') into v_guest
  from public.payment_charges c
  where c.id = 'c8700001-0000-4000-8000-000000000002';
  if v_host is null or v_guest is null or v_host = v_guest then
    raise exception 'valores de estorno não separam as cadeiras % %', v_host, v_guest;
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'c8100001-0000-4000-8000-000000000001',
    true
  );
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  v_preview := public.preview_member_refund(
    'c8500001-0000-4000-8000-000000000001'
  );
  if v_preview is distinct from v_host then
    raise exception 'prévia pegou a cobrança do convidado: % em vez de %', v_preview, v_host;
  end if;

  insert into auth.users (id, email, raw_user_meta_data)
  values (
    'c8100001-0000-4000-8000-000000000004',
    'cadeira-so-convidado@example.com',
    '{"display_name":"Só Convidou"}'
  );
  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, billing_type, status,
    provider, provider_ref, idempotency_key, commission_bps, paid_at,
    member_id, guest_seat
  ) values (
    'c8700001-0000-4000-8000-000000000005',
    'c8500001-0000-4000-8000-000000000001',
    'c8100001-0000-4000-8000-000000000004',
    'c8200001-0000-4000-8000-000000000001',
    3000,
    'PIX',
    'paid',
    'pagbank',
    'CHAR_CADEIRA_SO',
    'idem-cadeira-so',
    1000,
    now(),
    null,
    true
  );
  update public.referral_program_settings
  set organic_first_booking_discount_bps = 1000
  where id = 1;
  v_discount := private.first_booking_discount_for(
    'c8100001-0000-4000-8000-000000000004',
    'c8200001-0000-4000-8000-000000000001',
    10000,
    1000,
    0,
    null
  );
  v_wanted := private.reward_cents(10000, 1000);
  if v_discount is distinct from v_wanted or v_discount = 0 then
    raise exception 'convidado comeu a primeira vaga: %', v_discount;
  end if;

  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, billing_type, status,
    provider, provider_ref, idempotency_key, commission_bps, paid_at,
    member_id, guest_seat
  ) values (
    'c8700001-0000-4000-8000-000000000004',
    'c8500001-0000-4000-8000-000000000002',
    'c8100001-0000-4000-8000-000000000001',
    'c8200001-0000-4000-8000-000000000001',
    3000,
    'PIX',
    'paid',
    'pagbank',
    'CHAR_CADEIRA_PASS_GUEST',
    'idem-cadeira-pass-guest',
    1000,
    now(),
    'c8600001-0000-4000-8000-000000000004',
    true
  );

  begin
    perform public.confirm_points_booking(
      'c8500001-0000-4000-8000-000000000002',
      'c8100001-0000-4000-8000-000000000001',
      'c8200001-0000-4000-8000-000000000001',
      'idem-cadeira-pontos',
      'wallet-cadeira',
      1000,
      'PIX'
    );
    raise exception 'pontos deveriam parar no hold';
  exception
    when others then
      get stacked diagnostics v_message = message_text;
      if v_message like '%cobranca existente%' then
        raise exception 'convidado bloqueou a própria vaga com pontos';
      end if;
      if v_message not like '%hold ausente%' then
        raise exception 'pontos falharam por outro motivo: %', v_message;
      end if;
  end;

  insert into public.payment_charges (
    id, group_id, user_id, venue_id, amount_cents, billing_type, status,
    provider, provider_ref, idempotency_key, commission_bps, paid_at,
    member_id, guest_seat
  ) values (
    'c8700001-0000-4000-8000-000000000003',
    'c8500001-0000-4000-8000-000000000002',
    'c8100001-0000-4000-8000-000000000001',
    'c8200001-0000-4000-8000-000000000001',
    10000,
    'PIX',
    'paid',
    'pagbank',
    'CHAR_CADEIRA_PASS',
    'idem-cadeira-pass',
    1000,
    now() - interval '1 day',
    'c8600001-0000-4000-8000-000000000003',
    false
  );

  update public.referral_program_settings
  set passport_enabled = true
  where id = 1;
  perform private.passport_apply_charge('c8700001-0000-4000-8000-000000000004');
  perform set_config(
    'request.jwt.claim.sub',
    'c8100001-0000-4000-8000-000000000002',
    true
  );
  perform public.confirm_session_attendance(
    'c8500001-0000-4000-8000-000000000002',
    'c8100001-0000-4000-8000-000000000001'
  );
  update public.group_members
  set payment_status = payment_status
  where id = 'c8600001-0000-4000-8000-000000000003';

  select count(*) into v_plays
  from public.passport_plays
  where payment_charge_id = 'c8700001-0000-4000-8000-000000000004';
  if v_plays <> 0 then
    raise exception 'convidado gerou partida no passaporte: %', v_plays;
  end if;
  select count(*) into v_plays
  from public.passport_plays
  where payment_charge_id = 'c8700001-0000-4000-8000-000000000003'
    and reversed_at is null;
  if v_plays <> 1 then
    raise exception 'a própria vaga não carimbou uma vez: %', v_plays;
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'c8100001-0000-4000-8000-000000000003',
    true
  );
  perform set_config('request.jwt.claim.aal', 'aal2', true);
  perform public.admin_refund_charge(
    'c8700001-0000-4000-8000-000000000002',
    'REEMBOLSAR'
  );
  if (
    select member_id from public.member_refund_queue
    where charge_id = 'c8700001-0000-4000-8000-000000000002'
  ) is distinct from 'c8600001-0000-4000-8000-000000000002' then
    raise exception 'estorno do admin saiu da cadeira do convidado';
  end if;
end $$;
