-- remove_own_guest cancela só o convidado. 10000 no Pix vira 9801 na fila.
-- A casa, pelo wrapper, também não mexe no participante.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'd9100001-0000-4000-8000-000000000001',
    'cancel-guest-host@example.com',
    '{"display_name":"Quem Convidou"}'
  ),
  (
    'd9100001-0000-4000-8000-000000000002',
    'cancel-guest-casa@example.com',
    '{"display_name":"Casa"}'
  ),
  (
    'd9100001-0000-4000-8000-000000000005',
    'cancel-guest-alheio@example.com',
    '{"display_name":"Alheio"}'
  );

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'd9200001-0000-4000-8000-000000000001',
  'd9100001-0000-4000-8000-000000000002',
  'curitiba',
  'Casa do Convidado',
  'Centro',
  'Rua do Convidado',
  '14',
  '80010014',
  -25.43,
  -49.27,
  5000,
  'cnpj',
  '77666555000155',
  '41988880014',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'd9300001-0000-4000-8000-000000000001',
  'd9200001-0000-4000-8000-000000000001',
  'Sala do Convidado',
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
    'd9400001-0000-4000-8000-000000000001',
    'd9300001-0000-4000-8000-000000000001',
    now() + interval '3 days',
    'partner_grid'
  ),
  (
    'd9400001-0000-4000-8000-000000000002',
    'd9300001-0000-4000-8000-000000000001',
    now() + interval '30 minutes',
    'partner_grid'
  );

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by, confirmed_at
) values
  (
    'd9500001-0000-4000-8000-000000000001',
    'curitiba',
    'd9200001-0000-4000-8000-000000000001',
    'd9300001-0000-4000-8000-000000000001',
    'd9400001-0000-4000-8000-000000000001',
    now() + interval '3 days',
    6,
    2,
    10000,
    'd9100001-0000-4000-8000-000000000001',
    now()
  ),
  (
    'd9500001-0000-4000-8000-000000000002',
    'curitiba',
    'd9200001-0000-4000-8000-000000000001',
    'd9300001-0000-4000-8000-000000000001',
    'd9400001-0000-4000-8000-000000000002',
    now() + interval '30 minutes',
    4,
    2,
    10000,
    'd9100001-0000-4000-8000-000000000001',
    now()
  );

insert into public.group_members (
  id, group_id, user_id, display_name, is_creator, attendance, payment_status
) values
  (
    'd9600001-0000-4000-8000-000000000001',
    'd9500001-0000-4000-8000-000000000001',
    'd9100001-0000-4000-8000-000000000001',
    'Quem Convidou',
    true,
    'confirmed',
    'paid'
  ),
  (
    'd9600001-0000-4000-8000-000000000005',
    'd9500001-0000-4000-8000-000000000001',
    'd9100001-0000-4000-8000-000000000005',
    'Alheio',
    false,
    'confirmed',
    'pending'
  ),
  (
    'd9600001-0000-4000-8000-000000000011',
    'd9500001-0000-4000-8000-000000000002',
    'd9100001-0000-4000-8000-000000000001',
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
    'd9600001-0000-4000-8000-000000000002',
    'd9500001-0000-4000-8000-000000000001',
    null,
    'Prima',
    false,
    'confirmed',
    'paid',
    'd9100001-0000-4000-8000-000000000001'
  ),
  (
    'd9600001-0000-4000-8000-000000000003',
    'd9500001-0000-4000-8000-000000000001',
    null,
    'Sol',
    false,
    'confirmed',
    'paid',
    'd9100001-0000-4000-8000-000000000001'
  ),
  (
    'd9600001-0000-4000-8000-000000000004',
    'd9500001-0000-4000-8000-000000000001',
    null,
    'Lua',
    false,
    'confirmed',
    'paid',
    'd9100001-0000-4000-8000-000000000001'
  ),
  (
    'd9600001-0000-4000-8000-000000000012',
    'd9500001-0000-4000-8000-000000000002',
    null,
    'Tarde',
    false,
    'confirmed',
    'paid',
    'd9100001-0000-4000-8000-000000000001'
  ),
  (
    'd9600001-0000-4000-8000-000000000013',
    'd9500001-0000-4000-8000-000000000002',
    null,
    'Casa Tira',
    false,
    'confirmed',
    'paid',
    'd9100001-0000-4000-8000-000000000001'
  );

insert into public.payment_charges (
  id, group_id, user_id, venue_id, amount_cents, billing_type, status,
  provider, provider_ref, idempotency_key, commission_bps, paid_at,
  created_at, member_id, guest_seat
) values
  (
    'd9700001-0000-4000-8000-000000000001',
    'd9500001-0000-4000-8000-000000000001',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 'pagbank', 'CHAR_HOST_CANCEL',
    'idem-cancel-host', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000001', false
  ),
  (
    'd9700001-0000-4000-8000-000000000002',
    'd9500001-0000-4000-8000-000000000001',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 'pagbank', 'CHAR_GUEST_A',
    'idem-cancel-guest-a', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000002', true
  ),
  (
    'd9700001-0000-4000-8000-000000000003',
    'd9500001-0000-4000-8000-000000000001',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    5000, 'PIX', 'paid', 'pagbank', 'CHAR_GUEST_B',
    'idem-cancel-guest-b', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000003', true
  ),
  (
    'd9700001-0000-4000-8000-000000000004',
    'd9500001-0000-4000-8000-000000000001',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    7000, 'PIX', 'paid', 'pagbank', 'CHAR_GUEST_E',
    'idem-cancel-guest-e', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000004', true
  ),
  (
    'd9700001-0000-4000-8000-000000000011',
    'd9500001-0000-4000-8000-000000000002',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    10000, 'PIX', 'paid', 'pagbank', 'CHAR_HOST_LATE',
    'idem-cancel-host-late', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000011', false
  ),
  (
    'd9700001-0000-4000-8000-000000000012',
    'd9500001-0000-4000-8000-000000000002',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    4000, 'PIX', 'paid', 'pagbank', 'CHAR_GUEST_LATE',
    'idem-cancel-guest-late', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000012', true
  ),
  (
    'd9700001-0000-4000-8000-000000000013',
    'd9500001-0000-4000-8000-000000000002',
    'd9100001-0000-4000-8000-000000000001',
    'd9200001-0000-4000-8000-000000000001',
    6000, 'PIX', 'paid', 'pagbank', 'CHAR_GUEST_HOUSE',
    'idem-cancel-guest-house', 1000, now(), now(),
    'd9600001-0000-4000-8000-000000000013', true
  );

do $$
declare
  v_preview integer;
  v_rows integer;
  v_filled integer;
  v_host_attendance text;
  v_host_payment text;
  v_host_charge text;
  v_other text;
  v_amount integer;
begin
  perform set_config(
    'request.jwt.claim.sub',
    'd9100001-0000-4000-8000-000000000005',
    true
  );
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  begin
    perform public.remove_own_guest(
      'd9500001-0000-4000-8000-000000000001',
      'd9600001-0000-4000-8000-000000000002'
    );
    raise exception 'alheio cancelou o convidado';
  exception
    when others then
      if sqlerrm not like '%member not found%' then
        raise;
      end if;
  end;
  if (
    select attendance from public.group_members
    where id = 'd9600001-0000-4000-8000-000000000002'
  ) is distinct from 'confirmed' then
    raise exception 'alheio mudou o convidado';
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'd9100001-0000-4000-8000-000000000001',
    true
  );
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  v_preview := public.preview_guest_refund(
    'd9500001-0000-4000-8000-000000000001',
    'd9600001-0000-4000-8000-000000000002'
  );
  if v_preview is distinct from 9801 then
    raise exception 'prévia do convidado (10000 menos a taxa Pix): %', v_preview;
  end if;
  if public.preview_guest_refund(
    'd9500001-0000-4000-8000-000000000001',
    'd9600001-0000-4000-8000-000000000001'
  ) is not null then
    raise exception 'prévia aceitou a cadeira do participante';
  end if;

  perform public.remove_own_guest(
    'd9500001-0000-4000-8000-000000000001',
    'd9600001-0000-4000-8000-000000000002'
  );

  select attendance, payment_status
    into v_host_attendance, v_host_payment
  from public.group_members
  where id = 'd9600001-0000-4000-8000-000000000001';
  if v_host_attendance is distinct from 'confirmed'
    or v_host_payment is distinct from 'paid'
  then
    raise exception 'participante mudou % %', v_host_attendance, v_host_payment;
  end if;
  select status into v_host_charge
  from public.payment_charges
  where id = 'd9700001-0000-4000-8000-000000000001';
  if v_host_charge is distinct from 'paid' then
    raise exception 'cobrança do participante: %', v_host_charge;
  end if;
  if exists (
    select 1 from public.member_refund_queue
    where charge_id = 'd9700001-0000-4000-8000-000000000001'
  ) then
    raise exception 'fila pegou a cobrança do participante';
  end if;

  select attendance into v_other
  from public.group_members
  where id = 'd9600001-0000-4000-8000-000000000003';
  if v_other is distinct from 'confirmed' then
    raise exception 'outro convidado saiu';
  end if;

  select count(*), max(amount_cents)
    into v_rows, v_amount
  from public.member_refund_queue
  where charge_id = 'd9700001-0000-4000-8000-000000000002';
  if v_rows <> 1 or v_amount is distinct from 9801 then
    raise exception 'fila do convidado % valor %', v_rows, v_amount;
  end if;

  v_filled := private.group_filled_spots(
    'd9500001-0000-4000-8000-000000000001'
  );
  if v_filled <> 3 then
    raise exception 'vagas depois de cancelar a prima: %', v_filled;
  end if;

  begin
    perform public.remove_own_guest(
      'd9500001-0000-4000-8000-000000000001',
      'd9600001-0000-4000-8000-000000000002'
    );
    raise exception 'segunda chamada não falhou';
  exception
    when others then
      if sqlerrm not like '%member not found%' then
        raise;
      end if;
  end;
  select count(*) into v_rows
  from public.member_refund_queue
  where charge_id = 'd9700001-0000-4000-8000-000000000002';
  if v_rows <> 1 then
    raise exception 'segunda chamada enfileirou de novo: %', v_rows;
  end if;

  perform set_config(
    'request.jwt.claim.sub',
    'd9100001-0000-4000-8000-000000000002',
    true
  );
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  begin
    perform public.cancel_guest_for_house(
      'd9500001-0000-4000-8000-000000000002',
      'd9600001-0000-4000-8000-000000000011'
    );
    raise exception 'a casa cancelou o participante';
  exception
    when others then
      if sqlerrm not like '%member not found%' then
        raise;
      end if;
  end;
  if (
    select attendance from public.group_members
    where id = 'd9600001-0000-4000-8000-000000000011'
  ) is distinct from 'confirmed' then
    raise exception 'participante da casa saiu';
  end if;

  v_preview := public.preview_guest_refund(
    'd9500001-0000-4000-8000-000000000002',
    'd9600001-0000-4000-8000-000000000013'
  );
  if v_preview is distinct from 5801 then
    raise exception 'prévia da casa: %', v_preview;
  end if;
  perform public.cancel_guest_for_house(
    'd9500001-0000-4000-8000-000000000002',
    'd9600001-0000-4000-8000-000000000013'
  );
  if (
    select amount_cents from public.member_refund_queue
    where charge_id = 'd9700001-0000-4000-8000-000000000013'
  ) is distinct from 5801 then
    raise exception 'casa não enfileirou só o convidado';
  end if;
  if (
    select payment_status from public.group_members
    where id = 'd9600001-0000-4000-8000-000000000011'
  ) is distinct from 'paid' then
    raise exception 'casa mexeu no pagamento do participante';
  end if;
  if exists (
    select 1 from public.member_refund_queue
    where charge_id = 'd9700001-0000-4000-8000-000000000011'
  ) then
    raise exception 'fila da casa pegou o participante';
  end if;
end;
$$;
