-- O claim renova attempt_id para cercar a linha. O POST do Pix usou o
-- attempt anterior na x-idempotency-key. Sem devolver esse id, o replay
-- criaria outro pedido. attempt_id segue sendo o fence novo; confirm e
-- release continuam nele. posted_attempt_id é só a chave do PagBank.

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
    select c.id, c.attempt_id as posted_attempt_id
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
      picked.posted_attempt_id,
      charge.billing_type,
      charge.group_id,
      charge.user_id,
      charge.idempotency_key
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'charge_id', updated.id,
    'attempt_id', updated.attempt_id,
    'posted_attempt_id', updated.posted_attempt_id,
    'billing_type', updated.billing_type,
    'group_id', updated.group_id,
    'user_id', updated.user_id,
    'external_reference', case
      when updated.billing_type = 'PIX'
        then 'pix:' || updated.group_id::text || ':' || updated.user_id::text
      else updated.idempotency_key
    end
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
