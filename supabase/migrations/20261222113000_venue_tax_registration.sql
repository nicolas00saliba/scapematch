-- Cadastro fiscal da casa para a obrigação de informar da LC 214/2025,
-- art. 22. O dono grava o regime e se emite a nota pelo valor total.
-- O Admin só lê, pelas funções abaixo. Não mexe em pagamento, token,
-- convite nem conta bancária.
-- Não aplicar no projeto remoto por este arquivo sozinho.

create table public.venue_tax_registrations (
  venue_id uuid primary key references public.venues (id) on delete cascade,
  regime text not null default 'nao_informado' check (
    regime in (
      'cpf',
      'mei',
      'simples_puro',
      'simples_hibrido',
      'lucro_presumido',
      'lucro_real',
      'nao_informado'
    )
  ),
  emits_full_operation_invoice boolean not null default false,
  updated_at timestamptz not null default now()
);

comment on table public.venue_tax_registrations is
  'Regime fiscal declarado pela casa e se ela emite NFS-e pelo valor total da operação. Não liga a emissão.';

comment on column public.venue_tax_registrations.emits_full_operation_invoice is
  'Declaração da casa. A NFS-e da comissão continua no interruptor FISCAL_INVOICE_EMISSION.';

create or replace function private.touch_venue_tax_registration()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = pg_catalog.now();
  return new;
end;
$$;

revoke all on function private.touch_venue_tax_registration()
  from public, anon, authenticated, service_role;

create trigger venue_tax_registrations_touch
  before update on public.venue_tax_registrations
  for each row
  execute function private.touch_venue_tax_registration();

alter table public.venue_tax_registrations enable row level security;

-- Dono lê e edita a própria casa. Admin com aal2 lê todas, como venue_fiscal.
create policy venue_tax_registrations_select
  on public.venue_tax_registrations
  for select to authenticated
  using (
    private.owns_venue(venue_id)
    or (select private.is_admin_aal2())
  );

create policy venue_tax_registrations_insert
  on public.venue_tax_registrations
  for insert to authenticated
  with check (private.owns_venue(venue_id));

create policy venue_tax_registrations_update
  on public.venue_tax_registrations
  for update to authenticated
  using (private.owns_venue(venue_id))
  with check (private.owns_venue(venue_id));

revoke all on table public.venue_tax_registrations
  from public, anon, authenticated;
grant select, insert, update on table public.venue_tax_registrations
  to authenticated;

-- O default privilege dá SELECT ao bot_readonly em tabela nova.
-- O regime fiscal da casa não é leitura de auditoria.
-- Banco local sem o papel segue: o revoke só roda se ele existir.
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on table public.venue_tax_registrations from bot_readonly;
  end if;
end $$;

create index payment_charges_paid_at
  on public.payment_charges (paid_at)
  where status = 'paid';

-- Dados fiscais que liberam a NFS-e de serviço: inscrição, código e ISS.
-- A mesma barra de canEmitService no app.
create or replace function private.venue_has_fiscal_data(p_venue_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.venue_fiscal fiscal
    where fiscal.venue_id = p_venue_id
      and fiscal.emission = 'habilitada'
      and btrim(fiscal.municipal_inscription) <> ''
      and btrim(fiscal.service_code) <> ''
      and fiscal.iss_rate > 0
  );
$$;

revoke all on function private.venue_has_fiscal_data(uuid)
  from public, anon, authenticated, service_role;

create or replace function public.admin_fiscal_attention()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.admin_require();
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  return pg_catalog.jsonb_build_object(
    'houses', coalesce((
      select pg_catalog.jsonb_agg(house.item order by house.name)
      from (
        select
          venue.name,
          pg_catalog.jsonb_build_object(
            'venue_id', venue.id,
            'name', venue.name,
            'document_kind', venue.document_kind,
            'document_last4', right(venue.document_number, 4),
            'regime', coalesce(tax.regime, 'nao_informado'),
            'emits_full_operation_invoice',
              coalesce(tax.emits_full_operation_invoice, false),
            'has_fiscal_data', private.venue_has_fiscal_data(venue.id),
            'reasons', (
              select coalesce(
                pg_catalog.jsonb_agg(reason.code order by reason.ord),
                '[]'::jsonb
              )
              from (
                select 1 as ord, 'regime_cpf' as code
                where coalesce(tax.regime, 'nao_informado') = 'cpf'
                union all
                select 2, 'regime_nao_informado'
                where coalesce(tax.regime, 'nao_informado') = 'nao_informado'
                union all
                select 3, 'sem_cnpj_sem_dados_fiscais'
                where venue.document_kind is distinct from 'cnpj'
                  and not private.venue_has_fiscal_data(venue.id)
              ) reason
            )
          ) as item
        from public.venues venue
        left join public.venue_tax_registrations tax
          on tax.venue_id = venue.id
        where venue.is_test = false
          and venue.status not in ('rejected', 'merged')
          and (
            coalesce(tax.regime, 'nao_informado') in ('cpf', 'nao_informado')
            or (
              venue.document_kind is distinct from 'cnpj'
              and not private.venue_has_fiscal_data(venue.id)
            )
          )
        order by venue.name
        limit 200
      ) house
    ), '[]'::jsonb),
    'operations', coalesce((
      select pg_catalog.jsonb_agg(op.item order by op.paid_at desc)
      from (
        select
          charge.paid_at,
          pg_catalog.jsonb_build_object(
            'charge_id', charge.id,
            'venue_id', charge.venue_id,
            'venue_name', venue.name,
            'paid_at', charge.paid_at,
            'paid_on', pg_catalog.to_char(
              charge.paid_at at time zone 'America/Sao_Paulo',
              'YYYY-MM-DD'
            ),
            'total_cents',
              coalesce(charge.gross_amount_cents, charge.amount_cents),
            'billing_type', charge.billing_type,
            'service_status', (
              select invoice.status
              from public.fiscal_invoices invoice
              where invoice.payment_charge_id = charge.id
                and invoice.kind = 'service'
              limit 1
            )
          ) as item
        from public.payment_charges charge
        join public.venues venue on venue.id = charge.venue_id
        where charge.status = 'paid'
          and charge.paid_at is not null
          and venue.is_test = false
          and not exists (
            select 1
            from public.fiscal_invoices invoice
            where invoice.payment_charge_id = charge.id
              and invoice.kind = 'service'
              and invoice.status in ('authorized', 'simulated')
          )
        order by charge.paid_at desc
        limit 40
      ) op
    ), '[]'::jsonb),
    'operation_count', (
      select count(*)::integer
      from public.payment_charges charge
      join public.venues venue on venue.id = charge.venue_id
      where charge.status = 'paid'
        and charge.paid_at is not null
        and venue.is_test = false
        and not exists (
          select 1
          from public.fiscal_invoices invoice
          where invoice.payment_charge_id = charge.id
            and invoice.kind = 'service'
            and invoice.status in ('authorized', 'simulated')
        )
    )
  );
end;
$$;

comment on function public.admin_fiscal_attention() is
  'Casas com regime CPF ou não informado, ou sem CNPJ e sem dados fiscais, e cobranças pagas sem NFS-e de serviço autorizada ou simulada.';

revoke all on function public.admin_fiscal_attention()
  from public, anon, service_role;
grant execute on function public.admin_fiscal_attention() to authenticated;

create or replace function public.admin_venue_tax(p_venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.admin_require();
  v_row jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select pg_catalog.jsonb_build_object(
    'venue_id', venue.id,
    'regime', coalesce(tax.regime, 'nao_informado'),
    'emits_full_operation_invoice',
      coalesce(tax.emits_full_operation_invoice, false),
    'document_kind', venue.document_kind,
    'has_fiscal_data', private.venue_has_fiscal_data(venue.id)
  )
  into v_row
  from public.venues venue
  left join public.venue_tax_registrations tax on tax.venue_id = venue.id
  where venue.id = p_venue_id;

  if v_row is null then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  return v_row;
end;
$$;

revoke all on function public.admin_venue_tax(uuid)
  from public, anon, service_role;
grant execute on function public.admin_venue_tax(uuid) to authenticated;

-- Informe mensal das operações intermediadas. Só admin.
-- Valor total: bruto da cobrança, ou o valor pago quando o bruto não existe.
-- Comissão e repasse: livro, quando há lançamento. Senão, a taxa da cobrança
-- (meio centavo sobe, a mesma conta de commissionCents).
create or replace function public.admin_intermediation_report(
  p_year integer,
  p_month integer,
  p_venue_id uuid default null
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
        limit 500
      ) line
    ), '[]'::jsonb)
  );
end;
$$;

comment on function public.admin_intermediation_report(integer, integer, uuid) is
  'Informe mensal das operações intermediadas, só para admin. Prepara o art. 22, § 5º, da LC 214/2025. O leiaute oficial ainda não existe.';

revoke all on function public.admin_intermediation_report(integer, integer, uuid)
  from public, anon, service_role;
grant execute on function public.admin_intermediation_report(integer, integer, uuid)
  to authenticated;
