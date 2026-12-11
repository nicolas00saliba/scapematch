-- A cobrança do convidado não é a vaga, a partida nem o estorno de quem
-- convidou. Cada leitura acha a cadeira. Não aplicado no remoto.

create or replace function private.enqueue_member_refund(
  p_group_id uuid,
  p_user_id uuid,
  p_member_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_charge public.payment_charges%rowtype;
  v_action text;
  v_amount integer;
begin
  if p_member_id is not null then
    select *
      into v_charge
    from public.payment_charges
    where member_id = p_member_id
      and provider_ref is not null
      and status in ('paid', 'authorized', 'pending', 'creating')
    order by created_at desc
    limit 1
    for update;
  end if;

  -- Cobrança antiga, sem member_id, só se a cadeira for da mesma conta.
  -- Convidado sem cobrança não herda a cobrança de quem convidou.
  if v_charge.id is null and p_user_id is not null then
    select *
      into v_charge
    from public.payment_charges
    where member_id is null
      and guest_seat = false
      and group_id = p_group_id
      and user_id = p_user_id
      and exists (
        select 1
        from public.group_members member
        where member.id = p_member_id
          and member.user_id = p_user_id
      )
      and provider_ref is not null
      and status in ('paid', 'authorized', 'pending', 'creating')
    order by created_at desc
    limit 1
    for update;
  end if;

  if v_charge.id is null then
    return false;
  end if;
  if length(pg_catalog.btrim(v_charge.provider_ref)) = 0 then
    return false;
  end if;

  v_action := case
    when v_charge.status = 'paid' then 'refund'
    else 'void'
  end;
  v_amount := private.member_refund_cash_cents(v_charge, v_action);

  update public.payment_charges
  set refund_requested_at = coalesce(refund_requested_at, pg_catalog.now())
  where id = v_charge.id;

  insert into public.member_refund_queue (
    charge_id, member_id, group_id, user_id, action, amount_cents
  )
  values (
    v_charge.id, p_member_id, p_group_id, v_charge.user_id, v_action, v_amount
  )
  on conflict (charge_id) do nothing;

  return true;
end;
$$;

create or replace function public.preview_member_refund(p_group_id uuid)
returns integer
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_member uuid;
  v_charge public.payment_charges%rowtype;
begin
  if v_user is null then
    return null;
  end if;

  select * into v_group
  from public.groups
  where id = p_group_id;

  if not found or v_group.cancelled_at is not null then
    return null;
  end if;

  if v_group.starts_at - pg_catalog.now()
    < make_interval(mins => v_group.cancel_window_minutes)
  then
    return null;
  end if;

  select id into v_member
  from public.group_members
  where group_id = p_group_id
    and user_id = v_user
    and attendance <> 'cancelled'
    and payment_status = 'paid';

  if v_member is null then
    return null;
  end if;

  select *
    into v_charge
  from public.payment_charges
  where guest_seat = false
    and provider_ref is not null
    and status = 'paid'
    and (
      member_id = v_member
      or (
        member_id is null
        and group_id = p_group_id
        and user_id = v_user
      )
    )
  order by case when member_id = v_member then 0 else 1 end, created_at desc
  limit 1;

  if v_charge.id is null then
    return null;
  end if;

  return private.member_refund_cash_cents(v_charge, 'refund');
end;
$$;

create or replace function public.confirm_points_booking(
  p_group_id uuid,
  p_user_id uuid,
  p_venue_id uuid,
  p_idempotency_key text,
  p_wallet_id text,
  p_commission_bps integer,
  p_billing_type text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_redeem public.scape_point_entries%rowtype;
  v_charge public.payment_charges%rowtype;
  v_house integer;
  v_id uuid;
  v_member uuid;
  v_enabled boolean;
begin
  if p_idempotency_key is null or length(pg_catalog.btrim(p_idempotency_key)) < 8 then
    raise exception 'idempotency ausente' using errcode = '22023';
  end if;
  if p_billing_type not in ('PIX', 'CREDIT_CARD') then
    raise exception 'billing invalido' using errcode = '22023';
  end if;
  perform 1 from public.profiles where id = p_user_id for update;

  select id into v_member
  from public.group_members
  where group_id = p_group_id
    and user_id = p_user_id;

  select *
    into v_charge
  from public.payment_charges
  where guest_seat = false
    and (
      member_id = v_member
      or (
        member_id is null
        and group_id = p_group_id
        and user_id = p_user_id
      )
    )
  order by case when member_id = v_member then 0 else 1 end
  limit 1
  for update;

  if v_charge.id is not null then
    if v_charge.provider is distinct from 'points' then
      raise exception 'cobranca existente' using errcode = '23505';
    end if;
    return pg_catalog.jsonb_build_object(
      'id', v_charge.id,
      'status', v_charge.status,
      'amount_cents', v_charge.amount_cents,
      'points_only', true,
      'house_fixed_cents', v_charge.house_fixed_cents,
      'topup_cents', v_charge.free_slot_topup_cents
    );
  end if;
  select * into v_redeem
  from public.scape_point_entries e
  where e.user_id = p_user_id
    and e.client_key = p_idempotency_key
    and e.kind = 'redemption'
    and not exists (
      select 1 from public.scape_point_entries r
      where r.relates_to = e.id and r.kind = 'redemption_reversal'
    );
  if v_redeem.id is null or v_redeem.amount_cents is distinct from v_redeem.gross_cents then
    raise exception 'hold ausente' using errcode = '42501';
  end if;
  v_house := v_redeem.gross_cents - private.reward_cents(
    v_redeem.gross_cents, p_commission_bps
  );
  insert into public.payment_charges (
    group_id, user_id, venue_id, amount_cents, billing_type, status,
    provider, idempotency_key, wallet_id, commission_bps,
    gross_amount_cents, subsidy_cents, points_redeemed,
    free_slot_topup_cents, house_fixed_cents, member_id, guest_seat
  ) values (
    p_group_id, p_user_id, p_venue_id, 0, p_billing_type, 'creating',
    'points', p_idempotency_key, p_wallet_id, p_commission_bps,
    v_redeem.gross_cents, v_redeem.amount_cents, v_redeem.points,
    greatest(v_house, 0), 0, v_member, false
  )
  returning id into v_id;
  perform private.attach_point_hold(p_idempotency_key, v_id);
  select coalesce(backed_full_slot_enabled, false) into v_enabled
  from public.referral_program_settings where id = 1;
  if v_house > 0 and v_enabled then
    insert into public.free_slot_topups (
      venue_id, user_id, redemption_id, payment_charge_id, amount_cents
    ) values (
      p_venue_id, p_user_id, v_redeem.id, v_id, v_house
    );
  end if;
  perform private.sync_house_fixed(v_id);
  perform private.apply_payment_transition(v_id, 'paid', true);
  select * into v_charge from public.payment_charges where id = v_id;
  return pg_catalog.jsonb_build_object(
    'id', v_charge.id,
    'status', v_charge.status,
    'amount_cents', v_charge.amount_cents,
    'points_only', true,
    'house_fixed_cents', v_charge.house_fixed_cents,
    'topup_cents', v_charge.free_slot_topup_cents
  );
end;
$$;

create or replace function private.passport_apply_charge(p_charge_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_charge public.payment_charges%rowtype;
  v_group public.groups%rowtype;
  v_member public.group_members%rowtype;
  v_play public.passport_plays%rowtype;
  v_on boolean;
  v_bad boolean;
  v_checked boolean;
  v_at timestamptz;
  v_inserted uuid;
begin
  select * into v_charge from public.payment_charges where id = p_charge_id;
  if v_charge.id is null or v_charge.guest_seat then
    return;
  end if;
  select passport_enabled into v_on
  from public.referral_program_settings where id = 1;
  select * into v_play
  from public.passport_plays
  where payment_charge_id = p_charge_id;
  if not coalesce(v_on, false) and v_play.id is null then
    return;
  end if;

  select * into v_group from public.groups where id = v_charge.group_id;
  if v_charge.member_id is not null then
    select * into v_member
    from public.group_members
    where id = v_charge.member_id;
  else
    select * into v_member
    from public.group_members
    where group_id = v_charge.group_id
      and user_id = v_charge.user_id;
  end if;

  v_bad := v_charge.status is distinct from 'paid'
    or v_charge.refunded_at is not null
    or v_group.id is null
    or v_group.cancelled_at is not null
    or v_member.id is null
    or v_member.user_id is null
    or v_member.payment_status is distinct from 'paid'
    or v_member.refund_status is distinct from 'none'
    or v_member.attendance = 'cancelled';
  v_checked := exists (
    select 1
    from public.session_checkins k
    where k.group_id = v_charge.group_id
      and k.user_id = v_member.user_id
  );

  if v_play.id is not null and v_play.reversed_at is null and v_bad then
    perform private.passport_reverse_play(v_play.id);
    return;
  end if;
  if v_bad
    or not coalesce(v_on, false)
    or not v_checked
    or v_group.starts_at > pg_catalog.now()
  then
    return;
  end if;
  if v_play.id is not null and v_play.reversed_at is null then
    return;
  end if;

  select k.marked_at into v_at
  from public.session_checkins k
  where k.group_id = v_charge.group_id
    and k.user_id = v_member.user_id;

  perform 1 from public.profiles where id = v_member.user_id for update;
  if v_play.id is null then
    insert into public.passport_plays (
      user_id, room_id, venue_id, payment_charge_id, completed_at
    ) values (
      v_member.user_id, v_group.room_id, v_group.venue_id,
      v_charge.id, v_at
    )
    on conflict (payment_charge_id) do nothing
    returning id into v_inserted;
    if v_inserted is null then
      return;
    end if;
  else
    update public.passport_plays
    set reversed_at = null
    where id = v_play.id
      and reversed_at is not null;
    if not found then
      return;
    end if;
  end if;
  perform private.passport_bump_stamp(
    v_member.user_id, v_group.room_id, v_group.venue_id, v_at
  );
  perform private.passport_sync_user(v_member.user_id);
end;
$$;

create or replace function private.passport_on_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  for v_id in
    select c.id
    from public.payment_charges c
    where c.guest_seat = false
      and (
        c.member_id = new.id
        or (
          c.member_id is null
          and new.user_id is not null
          and c.group_id = new.group_id
          and c.user_id = new.user_id
        )
      )
  loop
    perform private.passport_apply_charge(v_id);
  end loop;
  return new;
end;
$$;

create or replace function private.passport_catch_up()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_n integer := 0;
begin
  if not coalesce((
    select passport_enabled
    from public.referral_program_settings
    where id = 1
  ), false) then
    return 0;
  end if;
  for v_id in
    select c.id
    from public.payment_charges c
    where c.guest_seat = false
      and (
        exists (
          select 1
          from public.session_checkins k
          where k.group_id = c.group_id
            and k.user_id = c.user_id
        )
        or exists (
          select 1
          from public.passport_plays p
          where p.payment_charge_id = c.id
            and p.reversed_at is null
        )
      )
  loop
    perform private.passport_apply_charge(v_id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

create or replace function public.confirm_session_attendance(
  p_group_id uuid,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups%rowtype;
  v_member public.group_members%rowtype;
  v_id uuid;
  v_charge uuid;
  v_had boolean;
  v_has boolean;
  v_already boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_group from public.groups where id = p_group_id;
  if v_group.id is null then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if not private.owns_venue(v_group.venue_id) then
    if not private.is_admin() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    perform private.admin_require();
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;
  if v_group.starts_at > pg_catalog.now() then
    raise exception 'session not started' using errcode = 'P0001';
  end if;
  select * into v_member
  from public.group_members
  where group_id = p_group_id
    and user_id = p_user_id
    and attendance <> 'cancelled';
  if v_member.id is null then
    raise exception 'not member' using errcode = 'P0002';
  end if;
  if v_member.refund_status is distinct from 'none' then
    raise exception 'reserva estornada' using errcode = 'P0001';
  end if;
  if v_member.payment_status is distinct from 'paid' then
    raise exception 'reserva nao paga' using errcode = 'P0001';
  end if;
  if not exists (
    select 1
    from public.payment_charges c
    where c.guest_seat = false
      and c.status = 'paid'
      and c.refunded_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  ) then
    raise exception 'reserva nao paga' using errcode = 'P0001';
  end if;

  insert into public.session_checkins (
    venue_id, group_id, user_id, room_id, marked_by
  ) values (
    v_group.venue_id, p_group_id, p_user_id, v_group.room_id, v_uid
  )
  on conflict (group_id, user_id) do nothing
  returning id into v_id;
  v_already := v_id is null;
  if v_already then
    select id into v_id
    from public.session_checkins
    where group_id = p_group_id
      and user_id = p_user_id;
  else
    perform private.admin_audit(
      v_uid,
      'confirm_session_attendance',
      'session_checkins',
      v_id::text,
      null,
      pg_catalog.jsonb_build_object(
        'group_id', p_group_id,
        'user_id', p_user_id,
        'venue_id', v_group.venue_id,
        'room_id', v_group.room_id
      )
    );
  end if;

  select exists (
    select 1
    from public.passport_plays p
    join public.payment_charges c on c.id = p.payment_charge_id
    where c.guest_seat = false
      and p.reversed_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  ) into v_had;
  for v_charge in
    select c.id
    from public.payment_charges c
    where c.guest_seat = false
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  loop
    perform private.passport_apply_charge(v_charge);
  end loop;
  select exists (
    select 1
    from public.passport_plays p
    join public.payment_charges c on c.id = p.payment_charge_id
    where c.guest_seat = false
      and p.reversed_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  ) into v_has;

  return pg_catalog.jsonb_build_object(
    'already', v_already,
    'stamped', v_has and not v_had
  );
end;
$$;

create or replace function public.admin_refund_charge(
  p_charge_id uuid,
  p_confirm text,
  p_amount_cents integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := private.admin_require();
  v_charge public.payment_charges%rowtype;
  v_member_id uuid;
  v_starts timestamptz;
  v_full integer;
  v_queued boolean;
begin
  if p_confirm is distinct from 'REEMBOLSAR' then
    raise exception 'confirmacao invalida' using errcode = '22023';
  end if;
  select * into v_charge
  from public.payment_charges
  where id = p_charge_id
  for update;
  if not found then
    raise exception 'cobranca nao encontrada' using errcode = 'P0002';
  end if;
  v_full := case
    when v_charge.charged_amount_cents > 0 then v_charge.charged_amount_cents
    else v_charge.amount_cents
  end;
  if p_amount_cents is not null and p_amount_cents is distinct from v_full then
    raise exception 'reembolso parcial sem fila' using errcode = '22023';
  end if;
  if exists (
    select 1
    from public.member_refund_queue
    where charge_id = p_charge_id
  ) then
    return pg_catalog.jsonb_build_object(
      'charge_id', p_charge_id,
      'group_id', v_charge.group_id,
      'queued', true,
      'amount_cents', v_full
    );
  end if;
  select starts_at into v_starts
  from public.groups
  where id = v_charge.group_id;
  if v_starts is null then
    raise exception 'grupo nao encontrado' using errcode = 'P0002';
  end if;
  if v_starts - pg_catalog.now() < interval '2 hours' then
    raise exception 'reembolso a menos de 2h do inicio' using errcode = 'P0001';
  end if;
  if v_charge.member_id is not null then
    v_member_id := v_charge.member_id;
  else
    select id into v_member_id
    from public.group_members
    where group_id = v_charge.group_id
      and user_id = v_charge.user_id
      and user_id is not null
    order by case when attendance <> 'cancelled' then 0 else 1 end
    limit 1;
  end if;
  if v_member_id is null then
    raise exception 'membro nao encontrado' using errcode = 'P0002';
  end if;
  v_queued := private.enqueue_member_refund(
    v_charge.group_id, v_charge.user_id, v_member_id
  );
  if not v_queued then
    raise exception 'cobranca sem estorno' using errcode = 'P0001';
  end if;
  perform private.admin_audit(
    v_actor,
    'refund_charge',
    'payment_charges',
    p_charge_id::text,
    '{}'::jsonb,
    pg_catalog.jsonb_build_object('amount_cents', v_full, 'queued', true)
  );
  return pg_catalog.jsonb_build_object(
    'charge_id', p_charge_id,
    'group_id', v_charge.group_id,
    'queued', true,
    'amount_cents', v_full
  );
end;
$$;

create or replace function private.first_booking_discount_for(
  p_user_id uuid,
  p_venue_id uuid,
  p_gross integer,
  p_commission_bps integer,
  p_subsidy_cents integer,
  p_except_charge uuid
)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_bps integer;
  v_wanted integer;
  v_room integer;
  v_referrer_venue uuid;
  v_referred boolean := false;
  v_first boolean := false;
  v_qualifies boolean := false;
begin
  if p_gross is null or p_gross <= 1 then
    return 0;
  end if;
  perform 1 from public.profiles where id = p_user_id for update;
  if exists (
    select 1
    from public.payment_charges c
    where c.user_id = p_user_id
      and c.guest_seat = false
      and c.first_booking_discount_cents > 0
      and c.status in ('creating', 'pending', 'authorized', 'paid')
      and c.id is distinct from p_except_charge
  ) then
    return 0;
  end if;

  select coalesce(p.signup_referred, false) into v_referred
  from public.profiles p
  where p.id = p_user_id;
  if not coalesce(v_referred, false) and exists (
    select 1
    from public.referral_attributions a
    where a.subject_user_id = p_user_id
      and a.status = 'active'
      and a.referrer_kind in ('player', 'venue')
  ) then
    v_referred := true;
  end if;

  v_first := not exists (
    select 1
    from public.payment_charges c
    where c.user_id = p_user_id
      and c.guest_seat = false
      and c.status in ('creating', 'pending', 'authorized', 'paid')
      and c.id is distinct from p_except_charge
  );

  if v_referred and v_first then
    v_qualifies := true;
    select s.first_booking_discount_bps into v_bps
    from public.referral_program_settings s
    where s.id = 1;
  end if;

  if not v_qualifies then
    select a.referrer_venue_id into v_referrer_venue
    from public.referral_attributions a
    where a.subject_venue_id = p_venue_id
      and a.status = 'active'
      and a.referrer_kind = 'venue'
      and a.referrer_venue_id is not null;
    if v_referrer_venue is not null
      and exists (
        select 1
        from public.payment_charges c
        where c.user_id = p_user_id
          and c.guest_seat = false
          and c.venue_id = v_referrer_venue
          and c.status = 'paid'
      )
      and not exists (
        select 1
        from public.payment_charges c
        where c.user_id = p_user_id
          and c.guest_seat = false
          and c.venue_id = p_venue_id
          and c.status in ('creating', 'pending', 'authorized', 'paid')
          and c.id is distinct from p_except_charge
      )
    then
      v_qualifies := true;
      select s.first_booking_discount_bps into v_bps
      from public.referral_program_settings s
      where s.id = 1;
    end if;
  end if;

  if not v_qualifies and v_first then
    v_qualifies := true;
    select s.organic_first_booking_discount_bps into v_bps
    from public.referral_program_settings s
    where s.id = 1;
  end if;

  if not v_qualifies then
    return 0;
  end if;

  v_wanted := private.reward_cents(p_gross, coalesce(v_bps, 0));
  v_room := greatest(p_gross - coalesce(p_subsidy_cents, 0), 0);
  return least(v_wanted, v_room);
end;
$$;
