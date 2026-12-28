-- Impede contornar o bloqueio com UPDATE e pula bloqueados na oferta da espera.
-- Não aplicar no projeto remoto neste PR.
-- Não mexe em user_reports, user_report_attempts, block_user,
-- delete_my_account nem delete_group.

create or replace function private.reject_blocked_group_peer()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is null then
    return new;
  end if;
  if tg_table_name = 'group_members' then
    if new.attendance = 'cancelled' then
      return new;
    end if;
    -- Quem já está na cadeira pode ter o pagamento ou o nome atualizado
    -- mesmo depois de um bloqueio. A trava vale quando a pessoa volta
    -- a ocupar a vaga ou troca de grupo.
    if tg_op = 'UPDATE'
       and old.user_id is not distinct from new.user_id
       and old.group_id is not distinct from new.group_id
       and old.attendance is distinct from 'cancelled' then
      return new;
    end if;
  elsif tg_table_name = 'waitlist' then
    if tg_op = 'UPDATE'
       and old.user_id is not distinct from new.user_id
       and old.group_id is not distinct from new.group_id then
      -- Nome e encerrar oferta não reativam a espera.
      -- Abrir ou renovar a oferta de quem está bloqueado, sim.
      if new.offer_expires_at is not distinct from old.offer_expires_at
         or new.offer_expires_at is null
         or new.offer_expires_at <= pg_catalog.now() then
        return new;
      end if;
    end if;
  end if;
  if private.group_has_block(new.group_id, new.user_id) then
    raise exception 'blocked' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function private.reject_blocked_group_peer()
  from public, anon, authenticated, service_role, bot_readonly;

drop trigger if exists members_reject_blocked_update on public.group_members;
create trigger members_reject_blocked_update
  before update on public.group_members
  for each row execute function private.reject_blocked_group_peer();

drop trigger if exists waitlist_reject_blocked_update on public.waitlist;
create trigger waitlist_reject_blocked_update
  before update on public.waitlist
  for each row execute function private.reject_blocked_group_peer();

create or replace function private.offer_waitlist(p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_open integer;
  v_offers integer;
  v_next uuid;
begin
  update public.waitlist
    set offer_expires_at = null
    where group_id = p_group_id
      and offer_expires_at is not null
      and offer_expires_at <= now();

  select greatest(g.total_spots - private.group_filled_spots(g.id), 0)
    into v_open
  from public.groups g
  where g.id = p_group_id
    and g.cancelled_at is null
    and g.closed_at is null;

  if v_open is null or v_open = 0 then
    return;
  end if;

  select count(*)::integer
    into v_offers
  from public.waitlist
  where group_id = p_group_id
    and offer_expires_at is not null
    and offer_expires_at > now();

  while v_offers < v_open loop
    select id
      into v_next
    from public.waitlist
    where group_id = p_group_id
      and offer_expires_at is null
      and not private.group_has_block(p_group_id, user_id)
    order by joined_at
    limit 1;
    exit when v_next is null;
    update public.waitlist
      set offer_expires_at = now() + interval '2 hours'
      where id = v_next;
    v_offers := v_offers + 1;
  end loop;
end;
$$;

revoke all on function private.offer_waitlist(uuid)
  from public, anon, authenticated, service_role, bot_readonly;
