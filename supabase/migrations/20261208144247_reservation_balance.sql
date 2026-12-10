-- Saldo calculado pelas reservas. A PagBank não tem API de saldo.
-- Não aplica no banco remoto neste PR.

-- A cobrança paga que a custódia ainda vai soltar quando a sessão começar.
-- É a mesma trava de custody_release_due, sem o relógio: grupo confirmado,
-- nem grupo nem sessão cancelados, sem estorno pedido, com split, e com
-- menos de 8 falhas. Sem horário de sessão, não entra.
create or replace function private.charge_awaits_session_release(p_charge_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_charge public.payment_charges%rowtype;
  v_group public.groups%rowtype;
  v_session public.room_sessions%rowtype;
  v_starts timestamptz;
  v_filled integer;
  v_confirmed boolean;
begin
  if p_charge_id is null then
    return false;
  end if;

  select * into v_charge
  from public.payment_charges
  where id = p_charge_id;

  if not found then
    return false;
  end if;

  if v_charge.status is distinct from 'paid'
    or v_charge.custody_released_at is not null
    or v_charge.refund_requested_at is not null
    or v_charge.provider_split_id is null
    or pg_catalog.btrim(v_charge.provider_split_id) = ''
    or coalesce(v_charge.custody_release_attempts, 0) >= 8
  then
    return false;
  end if;

  select * into v_group
  from public.groups
  where id = v_charge.group_id;

  if not found or v_group.cancelled_at is not null then
    return false;
  end if;

  v_starts := v_group.starts_at;
  if v_group.session_id is not null then
    select * into v_session
    from public.room_sessions
    where id = v_group.session_id;
    if found then
      if v_session.cancelled_at is not null then
        return false;
      end if;
      if v_session.starts_at is not null then
        v_starts := v_session.starts_at;
      end if;
    end if;
  end if;

  if v_starts is null then
    return false;
  end if;

  select count(*)::integer into v_filled
  from public.group_members m
  where m.group_id = v_group.id
    and m.attendance <> 'cancelled';

  v_confirmed := v_group.confirmed_at is not null
    or v_group.closed_at is not null
    or (
      (v_group.closes_at is null or v_group.closes_at > pg_catalog.now())
      and v_filled >= v_group.minimum_spots
    )
    or private.minimum_reached_on_time(v_group.id);

  return v_confirmed;
end;
$$;

comment on function private.charge_awaits_session_release(uuid) is
  'True quando a cobrança paga ainda está na custódia e a regra atual vai soltá-la no horário da sessão. Não olha o relógio.';

revoke all on function private.charge_awaits_session_release(uuid)
  from public, anon, authenticated;

-- Vendido: créditos menos estornos de house_net, house_refund, commission
-- e commission_refund. É o bruto do livro.
-- A liberar: a parte da casa (house_net menos house_refund) das cobranças
-- que charge_awaits_session_release aceita.
-- Já liberado: a parte da casa das cobranças com custody_released_at.
-- Não subtrai saque: o saque pelo app está desligado. Não é saldo bancário.
-- Não subtrai a taxa PagBank: ela não é lançamento do livro.
create or replace function public.venue_reservation_balance(p_venue_id uuid)
returns table (
  sold_cents bigint,
  to_release_cents bigint,
  released_cents bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_venue_id is null
    or not (
      private.owns_venue(p_venue_id)
      or private.is_admin()
    )
  then
    return;
  end if;

  return query
  select
    coalesce(sum(v.signed) filter (
      where v.kind in (
        'house_net', 'house_refund', 'commission', 'commission_refund'
      )
    ), 0)::bigint,
    coalesce(sum(v.signed) filter (
      where v.kind in ('house_net', 'house_refund')
        and v.awaits
    ), 0)::bigint,
    coalesce(sum(v.signed) filter (
      where v.kind in ('house_net', 'house_refund')
        and v.released
    ), 0)::bigint
  from (
    select
      e.kind,
      case e.direction
        when 'credit' then e.amount_cents
        else -e.amount_cents
      end::bigint as signed,
      e.payment_charge_id is not null
        and private.charge_awaits_session_release(e.payment_charge_id) as awaits,
      c.custody_released_at is not null as released
    from public.ledger_entries e
    left join public.payment_charges c on c.id = e.payment_charge_id
    where e.venue_id = p_venue_id
  ) v;
end;
$$;

comment on function public.venue_reservation_balance(uuid) is
  'Vendido, a liberar depois da sessão e já liberado para a casa, em centavos, a partir do livro e da custódia. Não é o saldo da PagBank. Sem linha se quem chama não é dono nem admin.';

revoke all on function public.venue_reservation_balance(uuid)
  from public, anon;
grant execute on function public.venue_reservation_balance(uuid)
  to authenticated, service_role;

-- Comissão já saída da custódia, líquida de estorno. É o número que o
-- alerta diário compara com low_balance_alert_cents. Não é o saldo
-- bancário da conta PJ e não desconta a taxa PagBank.
create or replace function public.platform_released_commission_cents()
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(
    case e.direction
      when 'credit' then e.amount_cents
      else -e.amount_cents
    end
  ), 0)::bigint
  from public.ledger_entries e
  join public.payment_charges c on c.id = e.payment_charge_id
  where e.account = 'platform'
    and e.kind in ('commission', 'commission_refund')
    and c.custody_released_at is not null;
$$;

comment on function public.platform_released_commission_cents() is
  'Comissão já liberada da custódia, em centavos, líquida de estorno. O alerta de saldo PJ compara este número com o limite. Não é o saldo bancário.';

revoke all on function public.platform_released_commission_cents()
  from public, anon, authenticated;
grant execute on function public.platform_released_commission_cents()
  to service_role;

comment on column public.platform_settings.low_balance_alert_cents is
  'Alerta diário quando a comissão já liberada da custódia fica abaixo deste valor, em centavos. Não é o saldo bancário da PagBank. Padrão 100000 (R$ 1.000).';

comment on function public.pj_balance_alert_due(bigint) is
  'True quando a comissão já liberada da custódia está abaixo do limite, inclusive negativa. No limite, não alerta.';
