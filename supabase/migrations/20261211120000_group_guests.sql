-- Convidado extra: cadeira sem conta, paga por quem convidou.
-- A cobrança da vaga é outra linha em payment_charges e entra no mesmo
-- split (sync_house_fixed) das demais. Não aplicado no remoto.

alter table public.group_members
  alter column user_id drop not null;

alter table public.group_members
  add column invited_by uuid references auth.users (id),
  add column avatar_path text;

alter table public.group_members
  drop constraint if exists group_members_guest_shape;

alter table public.group_members
  add constraint group_members_guest_shape check (
    (
      user_id is not null
      and invited_by is null
      and avatar_path is null
    )
    or (
      user_id is null
      and invited_by is not null
      and is_creator = false
      and (
        avatar_path is null
        or char_length(avatar_path) between 1 and 200
      )
    )
  );

create index group_members_by_inviter
  on public.group_members (invited_by)
  where invited_by is not null;

comment on column public.group_members.invited_by is
  'Conta que adicionou este convidado. Nulo quando a cadeira tem a própria conta.';

comment on column public.group_members.avatar_path is
  'Caminho no bucket guest-avatars. Só convidado. Nulo se não houver foto.';

alter table public.payment_charges
  add column member_id uuid references public.group_members (id),
  add column guest_seat boolean not null default false;

comment on column public.payment_charges.member_id is
  'Cadeira desta cobrança. Quem paga continua em user_id.';

comment on column public.payment_charges.guest_seat is
  'Verdadeiro quando a cadeira não tem conta e user_id é quem convidou.';

update public.payment_charges charge
set member_id = member.id
from public.group_members member
where charge.member_id is null
  and member.group_id = charge.group_id
  and member.user_id = charge.user_id;

do $$
declare
  v_name text;
begin
  select con.conname
    into v_name
  from pg_constraint con
  join pg_class rel on rel.oid = con.conrelid
  join pg_namespace nsp on nsp.oid = rel.relnamespace
  where nsp.nspname = 'public'
    and rel.relname = 'payment_charges'
    and con.contype = 'u'
    and pg_get_constraintdef(con.oid) like '%group_id%'
    and pg_get_constraintdef(con.oid) like '%user_id%';
  if v_name is not null then
    execute format(
      'alter table public.payment_charges drop constraint %I',
      v_name
    );
  end if;
end $$;

create unique index payment_charges_orphan_user
  on public.payment_charges (group_id, user_id)
  where member_id is null;

create unique index payment_charges_one_member
  on public.payment_charges (member_id)
  where member_id is not null;

-- A reserva da própria vaga passa a gravar member_id. Sem cadeira
-- (teste antigo) continua o conflito em (group_id, user_id).
create or replace function private.reserve_with_subsidy(
  p_group_id uuid,
  p_user_id uuid,
  p_venue_id uuid,
  p_amount_cents integer,
  p_idempotency_key text,
  p_wallet_id text,
  p_commission_bps integer,
  p_billing_type text,
  p_gross_amount_cents integer default null,
  p_subsidy_cents integer default 0,
  p_points_redeemed integer default 0,
  p_split_percent numeric default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_inserted boolean := false;
  v_charge public.payment_charges%rowtype;
  v_fixed integer;
  v_member_id uuid;
begin
  if p_subsidy_cents > 0 and not exists (
    select 1
    from public.scape_point_entries e
    where e.client_key = p_idempotency_key
      and e.user_id = p_user_id
      and e.kind = 'redemption'
      and e.points = p_points_redeemed
      and e.amount_cents = p_subsidy_cents
      and not exists (
        select 1 from public.scape_point_entries r
        where r.relates_to = e.id and r.kind = 'redemption_reversal'
      )
  ) then
    raise exception 'hold ausente' using errcode = '42501';
  end if;

  select id
    into v_member_id
  from public.group_members
  where group_id = p_group_id
    and user_id = p_user_id
  limit 1;

  if v_member_id is null then
    insert into public.payment_charges (
      group_id, user_id, venue_id, amount_cents, billing_type, status,
      provider, provider_ref, idempotency_key, wallet_id, commission_bps,
      reserved_at, attempt_id, gross_amount_cents, subsidy_cents,
      points_redeemed, split_percent, guest_seat
    ) values (
      p_group_id, p_user_id, p_venue_id, p_amount_cents, p_billing_type, 'creating',
      'pagbank', null, p_idempotency_key, p_wallet_id, p_commission_bps,
      pg_catalog.now(), gen_random_uuid(),
      case when p_subsidy_cents > 0 then p_gross_amount_cents else null end,
      coalesce(p_subsidy_cents, 0),
      case when p_subsidy_cents > 0 then p_points_redeemed else 0 end,
      case when p_subsidy_cents > 0 then p_split_percent else null end,
      false
    )
    on conflict (group_id, user_id) where member_id is null do nothing
    returning id into v_id;

    select *
      into v_charge
    from public.payment_charges
    where group_id = p_group_id
      and user_id = p_user_id
      and member_id is null
    for update;
  else
    insert into public.payment_charges (
      group_id, user_id, venue_id, amount_cents, billing_type, status,
      provider, provider_ref, idempotency_key, wallet_id, commission_bps,
      reserved_at, attempt_id, gross_amount_cents, subsidy_cents,
      points_redeemed, split_percent, member_id, guest_seat
    ) values (
      p_group_id, p_user_id, p_venue_id, p_amount_cents, p_billing_type, 'creating',
      'pagbank', null, p_idempotency_key, p_wallet_id, p_commission_bps,
      pg_catalog.now(), gen_random_uuid(),
      case when p_subsidy_cents > 0 then p_gross_amount_cents else null end,
      coalesce(p_subsidy_cents, 0),
      case when p_subsidy_cents > 0 then p_points_redeemed else 0 end,
      case when p_subsidy_cents > 0 then p_split_percent else null end,
      v_member_id, false
    )
    on conflict (member_id) where member_id is not null do nothing
    returning id into v_id;

    select *
      into v_charge
    from public.payment_charges
    where member_id = v_member_id
      and guest_seat = false
    for update;
  end if;

  v_inserted := v_id is not null;

  if v_inserted and v_charge.points_redeemed > 0 then
    perform private.attach_point_hold(p_idempotency_key, v_charge.id);
  elsif not v_inserted and v_charge.points_redeemed = 0 then
    perform private.release_point_hold(p_idempotency_key);
  elsif not v_inserted and v_charge.points_redeemed > 0 then
    perform private.attach_point_hold(p_idempotency_key, v_charge.id);
  end if;

  if v_inserted then
    perform private.apply_share_adjustments(v_charge.id);
    select * into v_charge
    from public.payment_charges
    where id = v_charge.id;
  end if;

  if v_charge.provider_ref is not null then
    v_fixed := v_charge.house_fixed_cents;
  else
    v_fixed := private.sync_house_fixed(v_charge.id);
    select * into v_charge
    from public.payment_charges
    where id = v_charge.id;
  end if;

  return pg_catalog.jsonb_build_object(
    'id', v_charge.id,
    'status', v_charge.status,
    'provider_ref', v_charge.provider_ref,
    'billing_type', v_charge.billing_type,
    'amount_cents', v_charge.amount_cents,
    'inserted', v_inserted,
    'reserved_at', v_charge.reserved_at,
    'attempt_id', v_charge.attempt_id,
    'idempotency_key', v_charge.idempotency_key,
    'gross_amount_cents', v_charge.gross_amount_cents,
    'subsidy_cents', v_charge.subsidy_cents,
    'points_redeemed', v_charge.points_redeemed,
    'split_percent', v_charge.split_percent,
    'house_fixed_cents', v_fixed,
    'lease_expired', (not v_inserted)
      and v_charge.provider_ref is null
      and v_charge.status = 'creating'
      and (
        v_charge.reserved_at is null
        or v_charge.reserved_at < pg_catalog.now() - interval '2 minutes'
      )
  );
end;
$$;

-- Vaga do convidado: mesmo split do preço cheio, sem pontos e sem
-- desconto de primeira sessão de quem convidou.
create or replace function private.reserve_guest_charge(
  p_group_id uuid,
  p_user_id uuid,
  p_member_id uuid,
  p_venue_id uuid,
  p_amount_cents integer,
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
  v_id uuid;
  v_inserted boolean := false;
  v_charge public.payment_charges%rowtype;
  v_member public.group_members%rowtype;
  v_fixed integer;
begin
  select *
    into v_member
  from public.group_members
  where id = p_member_id
    and group_id = p_group_id
  for update;

  if not found
    or v_member.user_id is not null
    or v_member.invited_by is distinct from p_user_id
    or v_member.attendance = 'cancelled'
  then
    raise exception 'not member' using errcode = '42501';
  end if;

  if not exists (
    select 1
    from public.group_members host
    where host.group_id = p_group_id
      and host.user_id = p_user_id
      and host.attendance <> 'cancelled'
  ) then
    raise exception 'not member' using errcode = '42501';
  end if;

  insert into public.payment_charges (
    group_id, user_id, venue_id, amount_cents, billing_type, status,
    provider, provider_ref, idempotency_key, wallet_id, commission_bps,
    reserved_at, attempt_id, member_id, guest_seat
  ) values (
    p_group_id, p_user_id, p_venue_id, p_amount_cents, p_billing_type, 'creating',
    'pagbank', null, p_idempotency_key, p_wallet_id, p_commission_bps,
    pg_catalog.now(), gen_random_uuid(), p_member_id, true
  )
  on conflict (member_id) where member_id is not null do nothing
  returning id into v_id;
  v_inserted := v_id is not null;

  select *
    into v_charge
  from public.payment_charges
  where member_id = p_member_id
    and guest_seat = true
  for update;

  v_fixed := private.sync_house_fixed(v_charge.id);
  select * into v_charge
  from public.payment_charges
  where id = v_charge.id;

  return pg_catalog.jsonb_build_object(
    'id', v_charge.id,
    'status', v_charge.status,
    'provider_ref', v_charge.provider_ref,
    'billing_type', v_charge.billing_type,
    'amount_cents', v_charge.amount_cents,
    'inserted', v_inserted,
    'reserved_at', v_charge.reserved_at,
    'attempt_id', v_charge.attempt_id,
    'idempotency_key', v_charge.idempotency_key,
    'gross_amount_cents', v_charge.gross_amount_cents,
    'subsidy_cents', v_charge.subsidy_cents,
    'points_redeemed', v_charge.points_redeemed,
    'split_percent', v_charge.split_percent,
    'house_fixed_cents', v_fixed,
    'lease_expired', (not v_inserted)
      and v_charge.provider_ref is null
      and v_charge.status = 'creating'
      and (
        v_charge.reserved_at is null
        or v_charge.reserved_at < pg_catalog.now() - interval '2 minutes'
      )
  );
end;
$$;

create or replace function public.reserve_guest_pix_charge(
  p_group_id uuid,
  p_user_id uuid,
  p_member_id uuid,
  p_venue_id uuid,
  p_amount_cents integer,
  p_idempotency_key text,
  p_wallet_id text,
  p_commission_bps integer
)
returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select private.reserve_guest_charge(
    p_group_id, p_user_id, p_member_id, p_venue_id, p_amount_cents,
    p_idempotency_key, p_wallet_id, p_commission_bps, 'PIX'
  );
$$;

create or replace function public.reserve_guest_card_charge(
  p_group_id uuid,
  p_user_id uuid,
  p_member_id uuid,
  p_venue_id uuid,
  p_amount_cents integer,
  p_idempotency_key text,
  p_wallet_id text,
  p_commission_bps integer
)
returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select private.reserve_guest_charge(
    p_group_id, p_user_id, p_member_id, p_venue_id, p_amount_cents,
    p_idempotency_key, p_wallet_id, p_commission_bps, 'CREDIT_CARD'
  );
$$;

revoke all on function private.reserve_guest_charge(uuid, uuid, uuid, uuid, integer, text, text, integer, text)
  from public, anon, authenticated;
revoke all on function public.reserve_guest_pix_charge(uuid, uuid, uuid, uuid, integer, text, text, integer)
  from public, anon, authenticated;
revoke all on function public.reserve_guest_card_charge(uuid, uuid, uuid, uuid, integer, text, text, integer)
  from public, anon, authenticated;
grant execute on function private.reserve_guest_charge(uuid, uuid, uuid, uuid, integer, text, text, integer, text)
  to service_role;
grant execute on function public.reserve_guest_pix_charge(uuid, uuid, uuid, uuid, integer, text, text, integer)
  to service_role;
grant execute on function public.reserve_guest_card_charge(uuid, uuid, uuid, uuid, integer, text, text, integer)
  to service_role;

-- A cobrança atualiza a cadeira dela, não a de quem pagou.
create or replace function private.sync_charge_member(
  p_charge public.payment_charges
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment text;
  v_refund text;
  v_reason text;
  v_attendance text;
  v_current_refund text;
  v_current_payment text;
  v_member_id uuid;
  v_total integer;
  v_others integer;
  v_queued boolean := false;
  v_updated integer;
begin
  select total_spots
    into v_total
  from public.groups
  where id = p_charge.group_id
  for update;

  if v_total is null then
    raise exception 'group not found' using errcode = 'P0002';
  end if;

  if p_charge.member_id is not null then
    select id, attendance, refund_status, refund_reason, payment_status
      into v_member_id, v_attendance, v_current_refund, v_reason, v_current_payment
    from public.group_members
    where id = p_charge.member_id
      and group_id = p_charge.group_id
    for update;
  else
    select id, attendance, refund_status, refund_reason, payment_status
      into v_member_id, v_attendance, v_current_refund, v_reason, v_current_payment
    from public.group_members
    where group_id = p_charge.group_id
      and user_id = p_charge.user_id
    for update;
  end if;

  if v_member_id is null then
    raise exception 'member_missing' using errcode = 'P0002';
  end if;

  if v_attendance = 'cancelled'
    and v_current_refund in ('refund_pending', 'pending', 'denied', 'refunded')
  then
    v_payment := case p_charge.status
      when 'paid' then 'paid'
      when 'authorized' then 'reserved'
      when 'refunded' then 'released'
      when 'cancelled' then 'released'
      when 'failed' then 'released'
      else 'pending'
    end;
    v_refund := case
      when p_charge.status = 'refunded' then 'refunded'
      when p_charge.status = 'cancelled'
        and v_current_refund in ('refund_pending', 'pending') then 'refunded'
      else v_current_refund
    end;
    if v_reason is null or v_reason = 'none' then
      v_reason := case
        when v_refund = 'refunded' then 'group_did_not_close'
        else 'hold_released'
      end;
    end if;
  else
    v_payment := case p_charge.status
      when 'paid' then 'paid'
      when 'authorized' then 'reserved'
      when 'refunded' then 'released'
      when 'cancelled' then 'released'
      when 'failed' then 'released'
      else 'pending'
    end;
    v_refund := case
      when p_charge.status = 'refunded' then 'refunded'
      else 'none'
    end;
    if p_charge.status = 'refunded' then
      if v_reason is null or v_reason = 'none' then
        v_reason := 'group_did_not_close';
      end if;
    elsif p_charge.status = 'cancelled' or p_charge.status = 'failed' then
      if v_reason is null or v_reason = 'none' then
        v_reason := 'hold_released';
      end if;
    else
      v_reason := 'none';
    end if;

    if v_payment in ('paid', 'reserved')
      and v_attendance is distinct from 'cancelled'
      and v_current_payment not in ('paid', 'reserved')
    then
      select count(*)::integer
        into v_others
      from public.group_members
      where group_id = p_charge.group_id
        and id <> v_member_id
        and attendance <> 'cancelled'
        and payment_status in ('paid', 'reserved');
      if v_others >= v_total then
        v_queued := private.enqueue_member_refund(
          p_charge.group_id, p_charge.user_id, v_member_id
        );
        update public.group_members
        set
          attendance = 'cancelled',
          payment_status = v_payment,
          refund_status = case
            when v_payment = 'paid' or v_queued then 'refund_pending'
            else 'none'
          end,
          refund_reason = 'group_did_not_close'
        where id = v_member_id;
        return;
      end if;
    end if;
  end if;

  update public.group_members
  set
    payment_status = v_payment,
    refund_status = v_refund,
    refund_reason = v_reason,
    attendance = case
      when attendance = 'joined' and v_payment in ('paid', 'reserved')
        then 'confirmed'
      else attendance
    end
  where id = v_member_id;
  get diagnostics v_updated = row_count;
  if v_updated = 0 then
    raise exception 'member_missing' using errcode = 'P0002';
  end if;
end;
$$;

-- Estorno da cadeira, não da última cobrança de quem pagou.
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
  select *
    into v_charge
  from public.payment_charges
  where (
      member_id = p_member_id
      or (
        member_id is null
        and p_user_id is not null
        and group_id = p_group_id
        and user_id = p_user_id
      )
    )
    and provider_ref is not null
    and status in ('paid', 'authorized', 'pending', 'creating')
  order by case when member_id = p_member_id then 0 else 1 end, created_at desc
  limit 1
  for update;

  if not found then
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

create or replace function private.guest_avatar_name_ok(p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid text := pg_catalog.split_part(p_name, '/', 1);
  v_group text := pg_catalog.split_part(p_name, '/', 2);
  v_file text := pg_catalog.split_part(p_name, '/', 3);
begin
  if p_name is null or auth.uid() is null then
    return false;
  end if;
  if pg_catalog.split_part(p_name, '/', 4) <> '' then
    return false;
  end if;
  if v_uid is distinct from auth.uid()::text then
    return false;
  end if;
  if v_group !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  if v_file !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$' then
    return false;
  end if;
  return exists (
    select 1
    from public.group_members member
    where member.group_id = v_group::uuid
      and member.user_id = auth.uid()
      and member.attendance <> 'cancelled'
  );
end;
$$;

revoke all on function private.guest_avatar_name_ok(text)
  from public, anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'guest-avatars',
  'guest-avatars',
  false,
  2097152,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists guest_avatars_read on storage.objects;
create policy guest_avatars_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'guest-avatars'
    and (
      pg_catalog.split_part(name, '/', 1) = (select auth.uid())::text
      or exists (
        select 1
        from public.group_members member
        where member.user_id = (select auth.uid())
          and member.attendance <> 'cancelled'
          and member.group_id::text = pg_catalog.split_part(name, '/', 2)
      )
    )
  );

drop policy if exists guest_avatars_insert on storage.objects;
create policy guest_avatars_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'guest-avatars'
    and pg_catalog.split_part(name, '/', 1) = (select auth.uid())::text
    and pg_catalog.split_part(name, '/', 4) = ''
    and pg_catalog.split_part(name, '/', 2) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    and pg_catalog.split_part(name, '/', 3) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$'
    and exists (
      select 1
      from public.group_members member
      where member.group_id::text = pg_catalog.split_part(name, '/', 2)
        and member.user_id = (select auth.uid())
        and member.attendance <> 'cancelled'
    )
  );

drop policy if exists guest_avatars_delete on storage.objects;
create policy guest_avatars_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'guest-avatars'
    and pg_catalog.split_part(name, '/', 1) = (select auth.uid())::text
  );

create or replace function public.add_group_guest(
  p_group_id uuid,
  p_name text,
  p_avatar_path text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_room public.rooms%rowtype;
  v_name text;
  v_path text;
  v_holding integer;
  v_offer integer;
  v_member_id uuid;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select *
    into v_group
  from public.groups
  where id = p_group_id
  for update;
  if not found then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;
  if v_group.starts_at <= pg_catalog.now() then
    raise exception 'session started' using errcode = 'P0001';
  end if;
  if v_group.confirmed_at is null
    and v_group.closes_at is not null
    and v_group.closes_at <= pg_catalog.now()
  then
    raise exception 'O prazo deste grupo acabou' using errcode = 'P0001';
  end if;
  if v_group.closed_at is not null then
    raise exception 'group full' using errcode = 'P0001';
  end if;

  select * into v_room from public.rooms where id = v_group.room_id;
  if v_group.starts_at + make_interval(mins => v_room.duration_minutes) <= pg_catalog.now() then
    raise exception 'session ended' using errcode = 'P0001';
  end if;

  if not exists (
    select 1
    from public.group_members host
    where host.group_id = p_group_id
      and host.user_id = v_user
      and host.attendance <> 'cancelled'
  ) then
    raise exception 'not member' using errcode = '42501';
  end if;

  v_name := pg_catalog.btrim(pg_catalog.regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  if v_name is null
    or pg_catalog.char_length(v_name) < 1
    or pg_catalog.char_length(v_name) > 80
    or v_name ~ '[[:cntrl:]]'
  then
    raise exception 'invalid name' using errcode = '22023';
  end if;

  v_path := nullif(pg_catalog.btrim(coalesce(p_avatar_path, '')), '');
  if v_path is not null and (
    not private.guest_avatar_name_ok(v_path)
    or pg_catalog.split_part(v_path, '/', 2) is distinct from p_group_id::text
  ) then
    raise exception 'invalid avatar' using errcode = '22023';
  end if;

  select count(*)::integer
    into v_holding
  from public.group_members member
  where member.group_id = p_group_id
    and member.attendance <> 'cancelled'
    and (
      member.payment_status in ('paid', 'reserved')
      or member.user_id is null
    );

  select count(*)::integer
    into v_offer
  from public.waitlist
  where group_id = p_group_id
    and offer_expires_at is not null
    and offer_expires_at > pg_catalog.now();

  if v_holding + v_offer >= v_group.total_spots then
    raise exception 'group full' using errcode = 'P0001';
  end if;

  insert into public.group_members (
    group_id, user_id, display_name, is_creator, payment_status, invited_by, avatar_path
  ) values (
    p_group_id, null, v_name, false, 'pending', v_user, v_path
  )
  returning id into v_member_id;

  return v_member_id;
end;
$$;

create or replace function public.remove_own_guest(
  p_group_id uuid,
  p_member_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_room public.rooms%rowtype;
  v_member public.group_members%rowtype;
  v_queued boolean := false;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select *
    into v_group
  from public.groups
  where id = p_group_id
  for update;
  if not found then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;
  if v_group.starts_at <= pg_catalog.now() then
    raise exception 'session started' using errcode = 'P0001';
  end if;

  select * into v_room from public.rooms where id = v_group.room_id;
  if v_group.starts_at + make_interval(mins => v_room.duration_minutes) <= pg_catalog.now() then
    raise exception 'session ended' using errcode = 'P0001';
  end if;

  if not exists (
    select 1
    from public.group_members host
    where host.group_id = p_group_id
      and host.user_id = v_user
      and host.attendance <> 'cancelled'
  ) then
    raise exception 'not member' using errcode = '42501';
  end if;

  select *
    into v_member
  from public.group_members
  where id = p_member_id
    and group_id = p_group_id
    and attendance <> 'cancelled';
  if not found
    or v_member.user_id is not null
    or v_member.invited_by is distinct from v_user
  then
    raise exception 'member not found' using errcode = 'P0002';
  end if;

  v_queued := private.enqueue_member_refund(p_group_id, v_user, v_member.id);

  update public.group_members
  set attendance = 'cancelled',
      refund_status = case
        when payment_status = 'paid' or v_queued then 'refund_pending'
        else 'none'
      end,
      refund_reason = case
        when payment_status = 'paid' or v_queued then 'organizer_removed_member'
        else 'hold_released'
      end,
      payment_status = case
        when payment_status = 'paid' then payment_status
        when v_queued then payment_status
        else 'released'
      end
  where id = v_member.id;

  update public.groups
  set closed_at = null
  where id = p_group_id
    and private.group_filled_spots(p_group_id) < total_spots;
  perform private.offer_waitlist(p_group_id);
end;
$$;

revoke all on function public.add_group_guest(uuid, text, text)
  from public, anon;
revoke all on function public.remove_own_guest(uuid, uuid)
  from public, anon;
grant execute on function public.add_group_guest(uuid, text, text)
  to authenticated, service_role;
grant execute on function public.remove_own_guest(uuid, uuid)
  to authenticated, service_role;
