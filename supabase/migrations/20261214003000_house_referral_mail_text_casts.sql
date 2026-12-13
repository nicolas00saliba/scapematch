-- RETURN QUERY de private.claim_house_referral_emails compara o select
-- com o RETURNS TABLE. Em produção auth.users.email é varchar(255),
-- e varchar não é text. O Postgres responde
-- "structure of query does not match function result type".
--
-- Colunas conferidas:
--   id uuid                 house_referral_emails.id uuid
--   kind text               house_referral_emails.kind text
--   subject text            house_referral_emails.subject text
--   body text               house_referral_emails.body text
--   to_email text           auth.users.email varchar(255)
--   attempts integer        house_referral_emails.attempts integer
-- private.finish_house_referral_email returns void. Ela só grava
-- status, attempts, last_error, sent_at e claimed_at, todos já text,
-- integer ou timestamptz. Não há select devolvido.

create or replace function private.claim_house_referral_emails(p_limit integer)
returns table (
  id uuid,
  kind text,
  subject text,
  body text,
  to_email text,
  attempts integer
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 20);
begin
  update public.house_referral_emails email
  set status = 'error',
      attempts = email.attempts + 1,
      last_error = 'sem_email'
  where email.status in ('pending', 'error')
    and email.attempts < 5
    and not exists (
      select 1
      from public.house_referrers referrer
      join auth.users users on users.id = referrer.user_id
      where referrer.id = email.referrer_id
        and users.email like '%@%'
    );

  return query
  with picked as (
    select email.id, users.email::text as destination
    from public.house_referral_emails email
    join public.house_referrers referrer on referrer.id = email.referrer_id
    join auth.users users on users.id = referrer.user_id
    where email.attempts < 5
      and users.email like '%@%'
      and (
        email.status in ('pending', 'error')
        or (
          email.status = 'sending'
          and email.claimed_at < pg_catalog.now() - interval '10 minutes'
        )
      )
    order by email.created_at
    for update of email skip locked
    limit v_limit
  ),
  claimed as (
    update public.house_referral_emails email
    set status = 'sending',
        attempts = email.attempts + 1,
        claimed_at = pg_catalog.now(),
        last_error = null
    from picked
    where email.id = picked.id
    returning
      email.id,
      email.kind,
      email.subject,
      email.body,
      email.attempts
  )
  select claimed.id::uuid,
         claimed.kind::text,
         claimed.subject::text,
         claimed.body::text,
         picked.destination::text,
         claimed.attempts::integer
  from claimed
  join picked on picked.id = claimed.id;
end;
$$;

-- CREATE OR REPLACE não troca o dono. O ACL volta ao mesmo ponto:
-- anon, authenticated e public sem EXECUTE; service_role com EXECUTE.
revoke all on function private.claim_house_referral_emails(integer)
  from public, anon, authenticated;

grant execute on function private.claim_house_referral_emails(integer)
  to service_role;
