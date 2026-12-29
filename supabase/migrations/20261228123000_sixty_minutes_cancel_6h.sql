-- Desistência e reembolso da 60 Minutos Escape Game: 6 horas.
-- Pedido da casa em 28/12/2026. O padrão das outras casas continua 120.
-- Localiza as quatro unidades do pré-cadastro por nome e cidade.
-- Não mexe em Escape 60 nem em "60 Minutos Escape Rooms" de São Paulo.
-- Percentuais e valores de reembolso permanecem os mesmos.
-- Não aplicar no projeto remoto neste PR.

create table if not exists private.venue_cancel_window_rules (
  venue_id uuid primary key references public.venues (id) on delete cascade,
  cancel_window_minutes integer not null check (cancel_window_minutes >= 0)
);

comment on table private.venue_cancel_window_rules is
  'Janela de cancelamento própria da casa. Sem linha, vale rooms.cancel_window_minutes.';

revoke all on table private.venue_cancel_window_rules
  from public, anon, authenticated, service_role, bot_readonly;

insert into private.venue_cancel_window_rules (venue_id, cancel_window_minutes)
select venue.id, 360
from public.venues venue
where (venue.name, venue.city_id) in (
  ('60 Minutos Píer 21', 'brasilia-df'),
  ('60 Minutos ParkShopping', 'brasilia-df'),
  ('60 Minutos Taguatinga', 'brasilia-df'),
  ('60 Minutos Santa Úrsula', 'ribeirao-preto-sp')
)
on conflict (venue_id) do update
set cancel_window_minutes = excluded.cancel_window_minutes;

do $$
declare
  v_found integer;
begin
  select count(*) into v_found from private.venue_cancel_window_rules;
  if v_found <> 4 then
    raise exception 'esperava 4 unidades da 60 Minutos, achei %', v_found;
  end if;
end $$;

update public.rooms room
set cancel_window_minutes = rule.cancel_window_minutes
from private.venue_cancel_window_rules rule
where room.venue_id = rule.venue_id
  and room.cancel_window_minutes is distinct from rule.cancel_window_minutes;

-- Grupos futuros dessas unidades que ainda copiaram o padrão de 2 h.
update public.groups grp
set cancel_window_minutes = rule.cancel_window_minutes
from private.venue_cancel_window_rules rule
where grp.venue_id = rule.venue_id
  and grp.starts_at > pg_catalog.now()
  and grp.cancel_window_minutes = 120
  and grp.cancel_window_minutes is distinct from rule.cancel_window_minutes;

create or replace function private.rooms_apply_venue_cancel_window()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_minutes integer;
begin
  select rule.cancel_window_minutes
    into v_minutes
  from private.venue_cancel_window_rules rule
  where rule.venue_id = new.venue_id;
  if v_minutes is not null then
    new.cancel_window_minutes := v_minutes;
  end if;
  return new;
end;
$$;

revoke all on function private.rooms_apply_venue_cancel_window()
  from public, anon, authenticated, service_role, bot_readonly;

drop trigger if exists rooms_apply_venue_cancel_window on public.rooms;
create trigger rooms_apply_venue_cancel_window
  before insert or update on public.rooms
  for each row
  execute function private.rooms_apply_venue_cancel_window();

-- O organizador usa a mesma janela do grupo. No instante exato ainda exclui.
-- Cancelamento pela casa e reembolso do Admin continuam em 2 h.
create or replace function public.delete_group(p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_member record;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_group from public.groups where id = p_group_id for update;
  if not found then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if v_group.created_by is distinct from v_user then
    raise exception 'not creator' using errcode = '42501';
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'already cancelled' using errcode = 'P0001';
  end if;
  if pg_catalog.now() > v_group.starts_at
    - pg_catalog.make_interval(mins => v_group.cancel_window_minutes)
  then
    raise exception 'too close to delete' using errcode = 'P0001';
  end if;

  update public.groups
    set cancelled_at = pg_catalog.now(), cancel_reason = 'organizer'
    where id = p_group_id;

  update public.group_members
    set attendance = 'cancelled',
        refund_status = case
          when payment_status = 'paid' then 'pending'
          else 'none'
        end,
        refund_reason = 'organizer_cancelled_event',
        payment_status = case
          when payment_status = 'paid' then payment_status
          else 'released'
        end
    where group_id = p_group_id
      and attendance <> 'cancelled';

  for v_member in
    select user_id
    from public.group_members
    where group_id = p_group_id
      and attendance = 'cancelled'
      and refund_reason = 'organizer_cancelled_event'
  loop
    perform private.post_app_notice(
      v_member.user_id,
      'group_cancelled',
      'Sessão cancelada',
      'O organizador cancelou a sessão. Se você pagou, o estorno está em andamento.',
      p_group_id,
      'delete-group-' || p_group_id::text
    );
  end loop;
end;
$$;

revoke all on function public.delete_group(uuid) from public, anon;
grant execute on function public.delete_group(uuid) to authenticated, service_role;
