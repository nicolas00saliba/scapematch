-- Desconto permanente na comissão padrão da casa indicada.
-- Padrão: 500 bps (25% vira 20%). Piso 0. Não acumula com venue_commissions.
-- Esta migration mexe em dinheiro: só entra no ar com ok explícito.

alter table public.referral_program_settings
  add column if not exists referred_venue_commission_discount_bps integer
    not null default 500
    check (referred_venue_commission_discount_bps between 0 and 10000);

comment on column public.referral_program_settings.referred_venue_commission_discount_bps is
  'Pontos percentuais a menos na comissão padrão da casa que se cadastrou com código de outra casa. Permanente. Não se soma a um override em venue_commissions.';

create or replace function public.commission_bps_for_venue(p_venue_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select c.commission_bps
      from public.venue_commissions c
      where c.venue_id = p_venue_id
    ),
    greatest(
      0,
      (
        select s.commission_bps
        from public.platform_settings s
        where s.id = 1
      )
      - case
          when exists (
            select 1
            from public.venues v
            where v.id = p_venue_id
              and v.referred_by is not null
          )
          then coalesce(
            (
              select r.referred_venue_commission_discount_bps
              from public.referral_program_settings r
              where r.id = 1
            ),
            0
          )
          else 0
        end
    )
  );
$$;

revoke all on function public.commission_bps_for_venue(uuid)
  from public, anon, authenticated;
grant execute on function public.commission_bps_for_venue(uuid) to service_role;

create or replace function public.reward_rules_public()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'updated_at', s.updated_at,
    'c2c_from_bps', s.c2c_from_bps,
    'c2c_mid_active', s.c2c_mid_active,
    'c2c_mid_bps', s.c2c_mid_bps,
    'c2c_high_active', s.c2c_high_active,
    'c2c_high_bps', s.c2c_high_bps,
    'c2b_bps', s.c2b_bps,
    'b2c_bps', s.b2c_bps,
    'b2b_bps', s.b2b_bps,
    'point_value_cents', s.point_value_cents,
    'first_booking_discount_bps', s.first_booking_discount_bps,
    'organic_first_booking_discount_bps', s.organic_first_booking_discount_bps,
    'redeem_max_bps', s.redeem_max_bps,
    'cashback_min_bps', s.cashback_min_bps,
    'cashback_max_bps', s.cashback_max_bps,
    'referred_venue_commission_discount_bps',
      s.referred_venue_commission_discount_bps
  )
  from public.referral_program_settings s
  where s.id = 1;
$$;

comment on function public.reward_rules_public() is
  'Regras vigentes para o app. referred_venue_commission_discount_bps é o desconto permanente na comissão padrão da casa indicada.';

revoke all on function public.reward_rules_public() from public;
grant execute on function public.reward_rules_public() to anon, authenticated, service_role;

create or replace function public.admin_save_reward_settings(p_patch jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.admin_require();
  v_row public.referral_program_settings%rowtype;
  v_before jsonb;
  v_after jsonb;
  v_key text;
  v_item jsonb;
  v_bps integer;
  v_weight integer;
  v_weights integer := 0;
  v_ev numeric := 0;
  v_dist_msg text := 'A distribuição de cashback não vale: cada faixa tem de ficar entre o mínimo e o máximo, o peso tem de ser um inteiro maior que zero, e a média ponderada não pode passar do teto.';
begin
  if p_patch is null
    or pg_catalog.jsonb_typeof(p_patch) <> 'object'
    or p_patch = '{}'::jsonb
  then
    raise exception 'patch invalido' using errcode = '22023';
  end if;
  for v_key in select pg_catalog.jsonb_object_keys(p_patch)
  loop
    if v_key not in (
      'c2c_bps', 'b2c_bps', 'c2b_bps', 'b2b_bps',
      'point_value_cents', 'attribution_days', 'hold_days',
      'cashback_bps', 'first_booking_discount_bps',
      'organic_first_booking_discount_bps',
      'redeem_min_points', 'redeem_max_bps', 'welcome_points',
      'cashback_min_bps', 'cashback_max_bps', 'cashback_ev_cap_bps',
      'cashback_distribution', 'empty_slot_house_share_bps',
      'tier_silver_active', 'tier_silver_bonus_bps',
      'tier_gold_active', 'tier_gold_bonus_bps', 'tier_active_days',
      'c2c_from_bps', 'c2c_mid_active', 'c2c_mid_bps',
      'c2c_high_active', 'c2c_high_bps',
      'block_self_payer', 'payer_referred_account_cap',
      'same_device_review_threshold',
      'backed_full_slot_enabled',
      'referred_venue_commission_discount_bps'
    ) then
      raise exception 'campo % nao editavel', v_key using errcode = '22023';
    end if;
  end loop;
  select * into v_row
  from public.referral_program_settings
  where id = 1
  for update;
  v_before := pg_catalog.to_jsonb(v_row);
  v_row.c2c_bps := private.admin_int(p_patch, 'c2c_bps', v_row.c2c_bps, 0, 10000);
  v_row.b2c_bps := private.admin_int(p_patch, 'b2c_bps', v_row.b2c_bps, 0, 10000);
  v_row.c2b_bps := private.admin_int(p_patch, 'c2b_bps', v_row.c2b_bps, 0, 10000);
  v_row.b2b_bps := private.admin_int(p_patch, 'b2b_bps', v_row.b2b_bps, 0, 10000);
  v_row.point_value_cents := private.admin_int(
    p_patch, 'point_value_cents', v_row.point_value_cents, 1, 100
  );
  v_row.attribution_days := private.admin_int(
    p_patch, 'attribution_days', v_row.attribution_days, 1, 3650
  );
  v_row.hold_days := private.admin_int(p_patch, 'hold_days', v_row.hold_days, 0, 3650);
  v_row.cashback_bps := private.admin_int(
    p_patch, 'cashback_bps', v_row.cashback_bps, 0, 10000
  );
  v_row.first_booking_discount_bps := private.admin_int(
    p_patch, 'first_booking_discount_bps', v_row.first_booking_discount_bps, 0, 10000
  );
  v_row.organic_first_booking_discount_bps := private.admin_int(
    p_patch, 'organic_first_booking_discount_bps',
    v_row.organic_first_booking_discount_bps, 0, 10000
  );
  v_row.redeem_min_points := private.admin_int(
    p_patch, 'redeem_min_points', v_row.redeem_min_points, 0, 100000000
  );
  v_row.redeem_max_bps := private.admin_int(
    p_patch, 'redeem_max_bps', v_row.redeem_max_bps, 0, 10000
  );
  v_row.welcome_points := private.admin_int(
    p_patch, 'welcome_points', v_row.welcome_points, 0, 100000000
  );
  v_row.cashback_min_bps := private.admin_int(
    p_patch, 'cashback_min_bps', v_row.cashback_min_bps, 0, 10000
  );
  v_row.cashback_max_bps := private.admin_int(
    p_patch, 'cashback_max_bps', v_row.cashback_max_bps, 0, 10000
  );
  v_row.cashback_ev_cap_bps := private.admin_int(
    p_patch, 'cashback_ev_cap_bps', v_row.cashback_ev_cap_bps, 0, 10000
  );
  v_row.empty_slot_house_share_bps := private.admin_int(
    p_patch, 'empty_slot_house_share_bps', v_row.empty_slot_house_share_bps, 0, 10000
  );
  v_row.tier_silver_active := private.admin_int(
    p_patch, 'tier_silver_active', v_row.tier_silver_active, 0, 1000000
  );
  v_row.tier_silver_bonus_bps := private.admin_int(
    p_patch, 'tier_silver_bonus_bps', v_row.tier_silver_bonus_bps, 0, 10000
  );
  v_row.tier_gold_active := private.admin_int(
    p_patch, 'tier_gold_active', v_row.tier_gold_active, 0, 1000000
  );
  v_row.tier_gold_bonus_bps := private.admin_int(
    p_patch, 'tier_gold_bonus_bps', v_row.tier_gold_bonus_bps, 0, 10000
  );
  v_row.tier_active_days := private.admin_int(
    p_patch, 'tier_active_days', v_row.tier_active_days, 1, 3650
  );
  v_row.c2c_from_bps := private.admin_int(
    p_patch, 'c2c_from_bps', v_row.c2c_from_bps, 0, 10000
  );
  v_row.c2c_mid_active := private.admin_int(
    p_patch, 'c2c_mid_active', v_row.c2c_mid_active, 1, 1000000
  );
  v_row.c2c_mid_bps := private.admin_int(
    p_patch, 'c2c_mid_bps', v_row.c2c_mid_bps, 0, 10000
  );
  v_row.c2c_high_active := private.admin_int(
    p_patch, 'c2c_high_active', v_row.c2c_high_active, 1, 1000000
  );
  v_row.c2c_high_bps := private.admin_int(
    p_patch, 'c2c_high_bps', v_row.c2c_high_bps, 0, 10000
  );
  v_row.payer_referred_account_cap := private.admin_int(
    p_patch, 'payer_referred_account_cap', v_row.payer_referred_account_cap, 0, 1000
  );
  v_row.same_device_review_threshold := private.admin_int(
    p_patch, 'same_device_review_threshold', v_row.same_device_review_threshold, 0, 1000
  );
  v_row.referred_venue_commission_discount_bps := private.admin_int(
    p_patch, 'referred_venue_commission_discount_bps',
    v_row.referred_venue_commission_discount_bps, 0, 10000
  );
  if p_patch ? 'block_self_payer' then
    if pg_catalog.jsonb_typeof(p_patch -> 'block_self_payer') <> 'boolean' then
      raise exception 'trava invalida' using errcode = '22023';
    end if;
    v_row.block_self_payer := (p_patch ->> 'block_self_payer')::boolean;
  end if;
  if p_patch ? 'backed_full_slot_enabled' then
    if pg_catalog.jsonb_typeof(p_patch -> 'backed_full_slot_enabled') <> 'boolean' then
      raise exception 'trava invalida' using errcode = '22023';
    end if;
    v_row.backed_full_slot_enabled := (p_patch ->> 'backed_full_slot_enabled')::boolean;
  end if;
  if v_row.cashback_min_bps > v_row.cashback_max_bps then
    raise exception 'faixa de cashback invalida' using errcode = '22023';
  end if;
  if p_patch ? 'cashback_distribution' then
    v_row.cashback_distribution := p_patch -> 'cashback_distribution';
  end if;
  -- O sorteio descarta faixa fora de [mínimo, máximo] e, se a média
  -- passa do teto, volta para o mínimo fixo. O painel não pode gravar
  -- uma configuração que esse sorteio ignoraria.
  v_weights := 0;
  v_ev := 0;
  if pg_catalog.jsonb_typeof(v_row.cashback_distribution) <> 'array'
    or pg_catalog.jsonb_array_length(v_row.cashback_distribution) < 1
  then
    raise exception '%', v_dist_msg using errcode = '22023';
  end if;
  for v_item in
    select value from pg_catalog.jsonb_array_elements(v_row.cashback_distribution)
  loop
    if pg_catalog.jsonb_typeof(v_item) <> 'object'
      or (v_item ->> 'bps') is null
      or (v_item ->> 'weight') is null
      or (v_item ->> 'bps') !~ '^[0-9]+$'
      or (v_item ->> 'weight') !~ '^[0-9]+$'
    then
      raise exception '%', v_dist_msg using errcode = '22023';
    end if;
    v_bps := (v_item ->> 'bps')::integer;
    v_weight := (v_item ->> 'weight')::integer;
    if v_weight <= 0
      or v_bps < v_row.cashback_min_bps
      or v_bps > v_row.cashback_max_bps
    then
      raise exception '%', v_dist_msg using errcode = '22023';
    end if;
    v_weights := v_weights + v_weight;
    v_ev := v_ev + (v_bps::numeric * v_weight);
  end loop;
  if v_weights <= 0
    or v_ev / v_weights > v_row.cashback_ev_cap_bps
  then
    raise exception '%', v_dist_msg using errcode = '22023';
  end if;
  update public.referral_program_settings
  set c2c_bps = v_row.c2c_bps,
      b2c_bps = v_row.b2c_bps,
      c2b_bps = v_row.c2b_bps,
      b2b_bps = v_row.b2b_bps,
      point_value_cents = v_row.point_value_cents,
      attribution_days = v_row.attribution_days,
      hold_days = v_row.hold_days,
      cashback_bps = v_row.cashback_bps,
      first_booking_discount_bps = v_row.first_booking_discount_bps,
      organic_first_booking_discount_bps = v_row.organic_first_booking_discount_bps,
      redeem_min_points = v_row.redeem_min_points,
      redeem_max_bps = v_row.redeem_max_bps,
      welcome_points = v_row.welcome_points,
      cashback_min_bps = v_row.cashback_min_bps,
      cashback_max_bps = v_row.cashback_max_bps,
      cashback_ev_cap_bps = v_row.cashback_ev_cap_bps,
      cashback_distribution = v_row.cashback_distribution,
      empty_slot_house_share_bps = v_row.empty_slot_house_share_bps,
      tier_silver_active = v_row.tier_silver_active,
      tier_silver_bonus_bps = v_row.tier_silver_bonus_bps,
      tier_gold_active = v_row.tier_gold_active,
      tier_gold_bonus_bps = v_row.tier_gold_bonus_bps,
      tier_active_days = v_row.tier_active_days,
      c2c_from_bps = v_row.c2c_from_bps,
      c2c_mid_active = v_row.c2c_mid_active,
      c2c_mid_bps = v_row.c2c_mid_bps,
      c2c_high_active = v_row.c2c_high_active,
      c2c_high_bps = v_row.c2c_high_bps,
      block_self_payer = v_row.block_self_payer,
      payer_referred_account_cap = v_row.payer_referred_account_cap,
      same_device_review_threshold = v_row.same_device_review_threshold,
      backed_full_slot_enabled = v_row.backed_full_slot_enabled,
      referred_venue_commission_discount_bps = v_row.referred_venue_commission_discount_bps,
      updated_at = pg_catalog.now()
  where id = 1;
  select pg_catalog.to_jsonb(s) into v_after
  from public.referral_program_settings s where s.id = 1;
  insert into public.reward_settings_changes (actor_id, before_state, after_state)
  values (v_uid, v_before, v_after);
  perform private.admin_audit(
    v_uid, 'save_reward_settings', 'referral_program_settings', '1', v_before, v_after
  );
  return v_after - 'id';
end;
$$;

