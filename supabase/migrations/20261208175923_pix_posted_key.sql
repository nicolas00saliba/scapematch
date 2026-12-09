-- Chave do POST gravada uma vez, antes do pedido. O claim renova
-- attempt_id e não mexe nesta coluna. Sem provider_ref a conciliação
-- não consulta a PagBank: solta só depois de pix_expires_at + margem.
-- Versão posterior a 20261208144247, já aplicada em produção.

alter table public.payment_charges
  add column if not exists posted_idempotency_key text,
  add column if not exists pix_expires_at timestamptz,
  add column if not exists pix_key_generation integer not null default 0;

alter table public.payment_charges
  drop constraint if exists payment_charges_pix_key_generation_nonneg;

alter table public.payment_charges
  add constraint payment_charges_pix_key_generation_nonneg
  check (pix_key_generation >= 0);

alter table public.payment_charges
  drop constraint if exists payment_charges_posted_key_alnum;

alter table public.payment_charges
  add constraint payment_charges_posted_key_alnum
  check (
    posted_idempotency_key is null
    or posted_idempotency_key ~ '^[A-Za-z0-9]{1,200}$'
  );

create or replace function private.freeze_posted_idempotency_key()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.posted_idempotency_key is not null
    and new.posted_idempotency_key is distinct from old.posted_idempotency_key
  then
    -- O detach de um pedido que já não existe zera a chave. O claim não.
    if old.provider_ref is not null
      and new.provider_ref is null
      and new.posted_idempotency_key is null
    then
      null;
    else
      new.posted_idempotency_key := old.posted_idempotency_key;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists payment_charges_freeze_posted_key
  on public.payment_charges;

create trigger payment_charges_freeze_posted_key
  before update on public.payment_charges
  for each row
  execute function private.freeze_posted_idempotency_key();

-- Escreve a chave e a validade só se ainda estão vazias. Se já existem,
-- devolve o que está gravado e não troca. Attempt diferente não escreve.
create or replace function private.stamp_pix_post(
  p_charge_id uuid,
  p_attempt_id uuid,
  p_key text,
  p_expires_at timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_key text;
  v_expires timestamptz;
begin
  if p_key is not null and p_key !~ '^[A-Za-z0-9]{1,200}$' then
    raise exception 'chave invalida' using errcode = '22023';
  end if;
  if p_expires_at is null then
    raise exception 'validade ausente' using errcode = '22023';
  end if;

  -- A chave gravada é em<id>g<geração>. p_key não manda: o detach
  -- incrementa a geração na mesma linha.
  update public.payment_charges
  set
    posted_idempotency_key = coalesce(
      posted_idempotency_key,
      'em' || replace(id::text, '-', '') || 'g' || pix_key_generation::text
    ),
    pix_expires_at = coalesce(pix_expires_at, p_expires_at)
  where id = p_charge_id
    and status = 'creating'
    and provider_ref is null
    and attempt_id is not distinct from p_attempt_id
  returning posted_idempotency_key, pix_expires_at
  into v_key, v_expires;

  if v_key is null then
    return null;
  end if;

  return pg_catalog.jsonb_build_object(
    'posted_idempotency_key', v_key,
    'pix_expires_at', v_expires
  );
end;
$$;

create or replace function public.stamp_pix_post(
  p_charge_id uuid,
  p_attempt_id uuid,
  p_key text,
  p_expires_at timestamptz
)
returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select private.stamp_pix_post(
    p_charge_id, p_attempt_id, p_key, p_expires_at
  );
$$;

revoke all on function private.stamp_pix_post(uuid, uuid, text, timestamptz)
  from public, anon, authenticated;
revoke all on function public.stamp_pix_post(uuid, uuid, text, timestamptz)
  from public, anon, authenticated;
grant execute on function public.stamp_pix_post(uuid, uuid, text, timestamptz)
  to service_role;
-- public.stamp_pix_post é security invoker. Sem este grant o
-- service_role toma permission denied e o create-charge responde 409.
grant execute on function private.stamp_pix_post(uuid, uuid, text, timestamptz)
  to service_role;
grant execute on function private.claim_payment_reconciliation()
  to service_role;
grant execute on function private.clear_pix_provider_ref(uuid, text)
  to service_role;
grant execute on function private.detach_gone_pix(uuid, text)
  to service_role;

-- O claim continua renovando attempt_id (fence). Não lê nem grava
-- posted_idempotency_key como se fosse o attempt. A validade vai no JSON
-- para a função soltar a vaga sem chamar a PagBank.
create or replace function private.claim_payment_reconciliation()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_creating jsonb;
  v_orphans jsonb;
begin
  with picked as (
    select c.id
    from public.payment_charges c
    where c.status = 'creating'
      and c.provider_ref is null
      and (
        c.reserved_at is null
        or c.reserved_at < pg_catalog.now() - interval '2 minutes'
      )
    order by c.reserved_at nulls first, c.id
    limit 10
    for update skip locked
  ),
  updated as (
    update public.payment_charges charge
    set
      attempt_id = gen_random_uuid(),
      reserved_at = pg_catalog.now()
    from picked
    where charge.id = picked.id
    returning
      charge.id,
      charge.attempt_id,
      charge.billing_type,
      charge.group_id,
      charge.user_id,
      charge.idempotency_key,
      charge.posted_idempotency_key,
      charge.pix_expires_at,
      charge.created_at
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'charge_id', updated.id,
    'attempt_id', updated.attempt_id,
    'billing_type', updated.billing_type,
    'group_id', updated.group_id,
    'user_id', updated.user_id,
    'external_reference', case
      when updated.billing_type = 'PIX'
        then 'pix:' || updated.group_id::text || ':' || updated.user_id::text
      else updated.idempotency_key
    end,
    'posted_idempotency_key', updated.posted_idempotency_key,
    'pix_expires_at', updated.pix_expires_at,
    'created_at', updated.created_at
  )), '[]'::jsonb)
  into v_creating
  from updated;

  with picked as (
    select o.id
    from private.orphan_payments o
    where o.resolved_at is null
      and (
        o.claimed_at is null
        or o.claimed_at < pg_catalog.now() - interval '2 minutes'
      )
    order by o.created_at, o.id
    limit 10
    for update skip locked
  ),
  updated as (
    update private.orphan_payments orphan
    set claimed_at = pg_catalog.now()
    from picked
    where orphan.id = picked.id
    returning
      orphan.id,
      orphan.provider_ref,
      orphan.charge_id,
      orphan.attempt_id,
      orphan.billing_type,
      orphan.claimed_at
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', updated.id,
    'provider_ref', updated.provider_ref,
    'charge_id', updated.charge_id,
    'attempt_id', updated.attempt_id,
    'billing_type', updated.billing_type,
    'claimed_at', updated.claimed_at
  )), '[]'::jsonb)
  into v_orphans
  from updated;

  return jsonb_build_object('creating', v_creating, 'orphans', v_orphans);
end;
$$;

-- Pedido provado ausente: a próxima criação grava outra chave. O claim
-- não passa por aqui.
create or replace function private.clear_pix_provider_ref(
  p_charge_id uuid,
  p_provider_ref text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempt uuid;
begin
  update public.payment_charges
  set
    provider_ref = null,
    billing_type = 'CREDIT_CARD',
    status = 'creating',
    qr_code = null,
    qr_code_base64 = null,
    posted_idempotency_key = null,
    pix_expires_at = null,
    pix_key_generation = pix_key_generation + 1,
    reserved_at = pg_catalog.now(),
    attempt_id = gen_random_uuid()
  where id = p_charge_id
    and provider_ref = p_provider_ref
    and billing_type = 'PIX'
    and status in ('pending', 'creating')
  returning attempt_id into v_attempt;
  return v_attempt;
end;
$$;

create or replace function private.detach_gone_pix(
  p_charge_id uuid,
  p_provider_ref text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_charge public.payment_charges%rowtype;
begin
  update public.payment_charges
  set
    provider_ref = null,
    qr_code = null,
    qr_code_base64 = null,
    posted_idempotency_key = null,
    pix_expires_at = null,
    pix_key_generation = pix_key_generation + 1,
    status = 'creating',
    reserved_at = pg_catalog.now() - interval '3 minutes',
    attempt_id = gen_random_uuid()
  where id = p_charge_id
    and provider_ref = p_provider_ref
    and billing_type = 'PIX'
    and status in ('pending', 'creating')
  returning * into v_charge;
  if v_charge.id is null then
    return null;
  end if;
  perform private.sync_charge_member(v_charge);
  return v_charge.attempt_id;
end;
$$;
