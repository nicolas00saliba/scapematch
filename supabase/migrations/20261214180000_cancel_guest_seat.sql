-- Não cria outro estorno. remove_own_guest continua a cancelar só o
-- convidado e a enfileirar em member_refund_queue.
-- Aqui só há leitura do valor (pago menos a taxa) e um wrapper da casa
-- que repete o mesmo enqueue_member_refund. Não aplicado no remoto.

create or replace function public.preview_guest_refund(
  p_group_id uuid,
  p_member_id uuid
)
returns integer
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_member public.group_members%rowtype;
  v_charge public.payment_charges%rowtype;
  v_allowed boolean := false;
begin
  if v_user is null then
    return null;
  end if;

  select * into v_group from public.groups where id = p_group_id;
  if not found or v_group.cancelled_at is not null then
    return null;
  end if;
  if v_group.starts_at <= pg_catalog.now() then
    return null;
  end if;

  select * into v_member
  from public.group_members
  where id = p_member_id
    and group_id = p_group_id
    and attendance <> 'cancelled'
    and user_id is null
    and invited_by is not null
    and payment_status = 'paid';
  if not found then
    return null;
  end if;

  v_allowed := v_member.invited_by = v_user
    or private.owns_venue(v_group.venue_id)
    or private.is_admin_aal2();
  if not v_allowed then
    return null;
  end if;
  if v_member.invited_by = v_user
    and not private.owns_venue(v_group.venue_id)
    and not private.is_admin_aal2()
    and not exists (
      select 1
      from public.group_members host
      where host.group_id = p_group_id
        and host.user_id = v_user
        and host.attendance <> 'cancelled'
    )
  then
    return null;
  end if;

  select *
    into v_charge
  from public.payment_charges
  where member_id = v_member.id
    and guest_seat = true
    and provider_ref is not null
    and status = 'paid'
  order by created_at desc
  limit 1;
  if v_charge.id is null then
    return null;
  end if;

  return private.member_refund_cash_cents(v_charge, 'refund');
end;
$$;

-- Mesma fila de remove_own_guest. Quem chama é o dono da casa ou admin aal2.
create or replace function public.cancel_guest_for_house(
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
  if not (
    private.owns_venue(v_group.venue_id)
    or private.is_admin_aal2()
  ) then
    if private.is_admin() then
      raise exception 'mfa obrigatorio' using errcode = '42501';
    end if;
    raise exception 'not owner' using errcode = '42501';
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;
  if v_group.starts_at <= pg_catalog.now() then
    raise exception 'session started' using errcode = 'P0001';
  end if;

  select * into v_room from public.rooms where id = v_group.room_id;
  if v_group.starts_at + make_interval(mins => v_room.duration_minutes)
    <= pg_catalog.now()
  then
    raise exception 'session ended' using errcode = 'P0001';
  end if;

  select *
    into v_member
  from public.group_members
  where id = p_member_id
    and group_id = p_group_id
    and attendance <> 'cancelled';
  if not found
    or v_member.user_id is not null
    or v_member.invited_by is null
  then
    raise exception 'member not found' using errcode = 'P0002';
  end if;

  v_queued := private.enqueue_member_refund(
    p_group_id,
    v_member.invited_by,
    v_member.id
  );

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

revoke all on function public.preview_guest_refund(uuid, uuid)
  from public, anon;
revoke all on function public.cancel_guest_for_house(uuid, uuid)
  from public, anon;
grant execute on function public.preview_guest_refund(uuid, uuid)
  to authenticated, service_role;
grant execute on function public.cancel_guest_for_house(uuid, uuid)
  to authenticated, service_role;

comment on function public.preview_guest_refund(uuid, uuid) is
  'Centavos que remove_own_guest poria na fila: pago da vaga do convidado menos a taxa PagBank.';

comment on function public.cancel_guest_for_house(uuid, uuid) is
  'Casa ou admin aal2 cancela só o convidado pela mesma fila de remove_own_guest.';
