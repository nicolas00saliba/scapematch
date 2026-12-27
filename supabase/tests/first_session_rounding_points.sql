-- Auditoria de recompensas de 09/12/2026.
-- Regras de 24/11: 20% na 1ª sessão só com código; 10% sem código.
-- 100 pontos = R$ 1, sem mínimo e sem limite (pontos cobrem até 100% do que
-- sobra depois do desconto). Este teste trava os centavos e a soma.
-- Só lê funções; tudo roda numa transação desfeita no fim.
\set ON_ERROR_STOP on
begin;
do $$
declare
  v_owner uuid := 'e9120000-0000-4000-8000-0000000000b1';
  v_ref uuid := 'e9120000-0000-4000-8000-0000000000d1';
  v_org uuid := 'e9120000-0000-4000-8000-0000000000c1';
  v_ind uuid := 'e9120000-0000-4000-8000-0000000000c2';
  v_venue uuid := 'e9120000-0000-4000-8000-000000000a01';
  v_code text;
  v_gross integer;
  v_bps integer;
  v_disc integer;
  v_exact numeric;
  q jsonb;
  r text;
begin
  update public.referral_program_settings
  set first_booking_discount_bps = 2000,
      organic_first_booking_discount_bps = 1000,
      redeem_min_points = 0,
      redeem_max_bps = 10000,
      point_value_cents = 1,
      backed_full_slot_enabled = false
  where id = 1;

  insert into auth.users (id, email, raw_user_meta_data) values
    (v_owner, 'r0912-b1@example.com', '{"display_name":"Dono"}'),
    (v_ref, 'r0912-d1@example.com', '{"display_name":"Indicador"}'),
    (v_org, 'r0912-c1@example.com', '{"display_name":"Organico"}'),
    (v_ind, 'r0912-c2@example.com', '{"display_name":"Indicado"}');
  insert into public.venues (
    id, owner_id, city_id, name, neighborhood, street_address, address_number,
    postal_code, latitude, longitude, income_value, document_kind,
    document_number, phone, status, pagbank_account_id
  ) values (
    v_venue, v_owner, 'curitiba', 'Casa Centavos', 'Centro', 'Rua', '1',
    '80010000', -25.43, -49.27, 5000, 'cnpj', '61234567000912',
    '4130002712', 'approved', 'ACCO_29121111-1111-4111-8111-111111111111'
  );

  select code into v_code from public.referral_codes where owner_user_id = v_ref;
  r := private.attach_referral('player', v_ind, null, v_code, true);
  if r <> 'ok' then
    raise exception 'o código válido não entrou no cadastro: %', r;
  end if;

  -- Desconto em centavos inteiros, entre o piso e o teto do valor exato.
  foreach v_gross in array array[1, 2, 5, 9, 10, 99, 3333, 3334, 3335, 9999, 10000, 12345]
  loop
    foreach v_bps in array array[1000, 2000]
    loop
      v_disc := private.first_booking_discount_for(
        case when v_bps = 2000 then v_ind else v_org end,
        v_venue, v_gross, 2500, 0, null
      );
      v_exact := v_gross::numeric * v_bps / 10000;
      if v_disc is null or v_disc < floor(v_exact) or v_disc > ceil(v_exact) then
        raise exception 'desconto de % bps em % centavos saiu % (exato %)',
          v_bps, v_gross, v_disc, v_exact;
      end if;
    end loop;
  end loop;

  -- Pontos: 100 pontos = R$ 1; até 100% do que sobra depois do desconto.
  insert into public.scape_point_entries (
    user_id, kind, points, amount_cents, program, idempotency_key, available_at
  )
  select u, 'accrual', 20000, 20000, 'welcome', 'r0912:' || u::text, now()
  from unnest(array[v_org, v_ind]) as u;
  insert into public.scape_point_entries (
    user_id, kind, points, amount_cents, program, relates_to, idempotency_key
  )
  select e.user_id, 'release', 20000, 20000, 'welcome', e.id,
         e.idempotency_key || ':rel'
  from public.scape_point_entries e
  where e.idempotency_key in ('r0912:' || v_org::text, 'r0912:' || v_ind::text);

  q := private.quote_redemption(v_org, v_venue, 10000, 2500, 0);
  if (q->>'first_booking_discount_cents')::int <> 1000
    or (q->>'charged_cents')::int <> 9000
    or (q->>'max_points')::int <> 9000
  then
    raise exception 'sem código e sem pontos a cotação errou: %', q;
  end if;

  q := private.quote_redemption(v_org, v_venue, 10000, 2500, 1);
  if (q->>'points')::int <> 1 or (q->>'charged_cents')::int <> 8999 then
    raise exception '1 ponto não tirou 1 centavo: %', q;
  end if;

  q := private.quote_redemption(v_org, v_venue, 10000, 2500, 20000);
  if (q->>'points')::int <> 9000
    or (q->>'charged_cents')::int <> 0
    or (q->>'points_only')::boolean is not true
  then
    raise exception 'sem código os pontos não cobriram 100%% depois dos 10%%: %', q;
  end if;

  q := private.quote_redemption(v_ind, v_venue, 10000, 2500, 20000);
  if (q->>'first_booking_discount_cents')::int <> 2000
    or (q->>'points')::int <> 8000
    or (q->>'charged_cents')::int <> 0
  then
    raise exception 'com código os pontos não cobriram 100%% depois dos 20%%: %', q;
  end if;

  q := private.quote_redemption(v_ind, v_venue, 10000, 2500, 3333);
  if (q->>'points')::int + (q->>'charged_cents')::int
       + (q->>'first_booking_discount_cents')::int <> 10000
  then
    raise exception 'misto pontos + dinheiro não fecha o bruto: %', q;
  end if;

  q := private.quote_redemption(v_org, v_venue, 10000, 2500, -5);
  if (q->>'points')::int <> 0 or (q->>'charged_cents')::int <> 9000 then
    raise exception 'pontos negativos mudaram a cotação: %', q;
  end if;

  q := private.quote_redemption(v_ind, v_venue, 3335, 2500, 0);
  if (q->>'charged_cents')::int + (q->>'first_booking_discount_cents')::int <> 3335 then
    raise exception 'o centavo do desconto sumiu ou sobrou: %', q;
  end if;
end $$;
rollback;
