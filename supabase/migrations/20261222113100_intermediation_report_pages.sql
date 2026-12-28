-- O informe da tela continua em páginas de até 500.
-- A exportação repete a função com offset até o mês acabar.
-- Não aplicar no projeto remoto por este arquivo sozinho.

drop function if exists public.admin_intermediation_report(integer, integer, uuid);

create or replace function public.admin_intermediation_report(
  p_year integer,
  p_month integer,
  p_venue_id uuid default null,
  p_limit integer default 500,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.admin_require();
  v_start timestamptz;
  v_end timestamptz;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_year < 2020 or p_year > 2100 or p_month < 1 or p_month > 12 then
    raise exception 'periodo invalido' using errcode = '22023';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'limite invalido' using errcode = '22023';
  end if;
  if p_offset is null or p_offset < 0 then
    raise exception 'offset invalido' using errcode = '22023';
  end if;

  v_start := pg_catalog.timezone(
    'America/Sao_Paulo',
    pg_catalog.make_timestamp(p_year, p_month, 1, 0, 0, 0)
  );
  v_end := v_start + interval '1 month';

  return pg_catalog.jsonb_build_object(
    'count', (
      select count(*)::integer
      from public.payment_charges charge
      join public.venues venue on venue.id = charge.venue_id
      where charge.status = 'paid'
        and charge.paid_at >= v_start
        and charge.paid_at < v_end
        and venue.is_test = false
        and (p_venue_id is null or charge.venue_id = p_venue_id)
    ),
    'rows', coalesce((
      select pg_catalog.jsonb_agg(line.item order by line.paid_at, line.id)
      from (
        select
          charge.paid_at,
          charge.id,
          pg_catalog.jsonb_build_object(
            'venue_id', venue.id,
            'venue_name', venue.name,
            'document_kind', venue.document_kind,
            'document_number', venue.document_number,
            'paid_at', charge.paid_at,
            'paid_on', pg_catalog.to_char(
              charge.paid_at at time zone 'America/Sao_Paulo',
              'YYYY-MM-DD'
            ),
            'total_cents', line_total.total_cents,
            'billing_type', charge.billing_type,
            'commission_cents', line_total.commission_cents,
            'transferred_cents', line_total.transferred_cents,
            'commission_source', line_total.commission_source
          ) as item
        from public.payment_charges charge
        join public.venues venue on venue.id = charge.venue_id
        cross join lateral (
          select
            coalesce(charge.gross_amount_cents, charge.amount_cents) as total_cents,
            (
              select sum(
                case
                  when entry.direction = 'credit' then entry.amount_cents
                  else -entry.amount_cents
                end
              )::integer
              from public.ledger_entries entry
              where entry.payment_charge_id = charge.id
                and entry.account = 'platform'
                and entry.kind in ('commission', 'commission_refund')
            ) as ledger_commission,
            (
              select sum(
                case
                  when entry.direction = 'credit' then entry.amount_cents
                  else -entry.amount_cents
                end
              )::integer
              from public.ledger_entries entry
              where entry.payment_charge_id = charge.id
                and entry.account = 'house'
                and entry.kind in ('house_net', 'house_refund')
            ) as ledger_transfer
        ) ledger
        cross join lateral (
          select
            ledger.total_cents,
            coalesce(
              ledger.ledger_commission,
              (ledger.total_cents * charge.commission_bps + 5000) / 10000
            ) as commission_cents,
            coalesce(
              ledger.ledger_transfer,
              ledger.total_cents - coalesce(
                ledger.ledger_commission,
                (ledger.total_cents * charge.commission_bps + 5000) / 10000
              )
            ) as transferred_cents,
            case
              when ledger.ledger_commission is null then 'snapshot'
              else 'ledger'
            end as commission_source
        ) line_total
        where charge.status = 'paid'
          and charge.paid_at >= v_start
          and charge.paid_at < v_end
          and venue.is_test = false
          and (p_venue_id is null or charge.venue_id = p_venue_id)
        order by charge.paid_at, charge.id
        limit p_limit
        offset p_offset
      ) line
    ), '[]'::jsonb)
  );
end;
$$;

comment on function public.admin_intermediation_report(
  integer, integer, uuid, integer, integer
) is
  'Informe mensal das operações intermediadas, só para admin, em páginas de até 500. A exportação repete com offset até o mês acabar.';

revoke all on function public.admin_intermediation_report(
  integer, integer, uuid, integer, integer
) from public, anon, service_role;

grant execute on function public.admin_intermediation_report(
  integer, integer, uuid, integer, integer
) to authenticated;
