-- Envio da fila de e-mails da indicação.
-- O texto já está na fila. Esta migration só marca o claim, o erro e o envio.
-- Sem pg_cron ou pg_net, o agendamento não acontece e a migration não falha.
-- Segredos no Vault, fora do git:
--   house_referral_mail_url = https://<ref>.supabase.co/functions/v1/house-referral-mail
--   house_referral_mail_secret = o mesmo valor da env HOUSE_REFERRAL_MAIL_SECRET

alter table public.house_referral_emails
  add column status text not null default 'pending'
    check (status in ('pending', 'sending', 'sent', 'error')),
  add column attempts integer not null default 0
    check (attempts between 0 and 20),
  add column claimed_at timestamptz,
  add column last_error text
    check (last_error is null or char_length(last_error) <= 40);

comment on column public.house_referral_emails.status is
  'pending espera, sending está com um worker, sent saiu, error pode tentar de novo até 5 vezes.';

comment on column public.house_referral_emails.last_error is
  'Código curto da falha. Não guarda e-mail, documento nem chave Pix.';

update public.house_referral_emails
set status = 'sent'
where sent_at is not null
  and status = 'pending';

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
    select email.id, users.email as destination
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
  select claimed.id, claimed.kind, claimed.subject, claimed.body,
         picked.destination, claimed.attempts
  from claimed
  join picked on picked.id = claimed.id;
end;
$$;

revoke all on function private.claim_house_referral_emails(integer)
  from public, anon, authenticated;

create or replace function private.finish_house_referral_email(
  p_id uuid,
  p_ok boolean,
  p_error text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_error text := left(
    pg_catalog.regexp_replace(coalesce(p_error, ''), '[^a-z_]', '', 'g'),
    40
  );
begin
  if p_id is null then
    return;
  end if;
  if p_ok then
    update public.house_referral_emails
    set status = 'sent',
        sent_at = pg_catalog.now(),
        last_error = null
    where id = p_id
      and status = 'sending';
    return;
  end if;
  update public.house_referral_emails
  set status = 'error',
      last_error = case when v_error = '' then 'failed' else v_error end
  where id = p_id
    and status = 'sending';
end;
$$;

revoke all on function private.finish_house_referral_email(uuid, boolean, text)
  from public, anon, authenticated;

create or replace function public.claim_house_referral_emails(p_limit integer)
returns table (
  id uuid,
  kind text,
  subject text,
  body text,
  to_email text,
  attempts integer
)
language sql
security invoker
set search_path = ''
as $$
  select * from private.claim_house_referral_emails(p_limit);
$$;

create or replace function public.finish_house_referral_email(
  p_id uuid,
  p_ok boolean,
  p_error text
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  perform private.finish_house_referral_email(p_id, p_ok, p_error);
end;
$$;

revoke all on function public.claim_house_referral_emails(integer)
  from public, anon, authenticated;
revoke all on function public.finish_house_referral_email(uuid, boolean, text)
  from public, anon, authenticated;

grant execute on function public.claim_house_referral_emails(integer)
  to service_role;
grant execute on function public.finish_house_referral_email(uuid, boolean, text)
  to service_role;

-- O cron e o insert avisam a função. Sem segredo no Vault, não sai pedido.
create or replace function private.invoke_house_referral_mail()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  select pg_catalog.btrim(secret.decrypted_secret) into v_url
  from vault.decrypted_secrets secret
  where secret.name = 'house_referral_mail_url'
  limit 1;
  select pg_catalog.btrim(secret.decrypted_secret) into v_secret
  from vault.decrypted_secrets secret
  where secret.name = 'house_referral_mail_secret'
  limit 1;
  if v_url is null or v_url = '' or v_secret is null or v_secret = '' then
    return;
  end if;
  if not exists (
    select 1 from pg_catalog.pg_extension where extname = 'pg_net'
  ) then
    return;
  end if;
  perform net.http_post(
    url := v_url,
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object(
      'Content-Type', 'application/json',
      'x-house-referral-mail-secret', v_secret
    ),
    timeout_milliseconds := 20000
  );
end;
$$;

revoke all on function private.invoke_house_referral_mail()
  from public, anon, authenticated, service_role;

create or replace function private.house_referral_email_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  begin
    perform private.invoke_house_referral_mail();
  exception
    when others then
      null;
  end;
  return new;
end;
$$;

revoke all on function private.house_referral_email_notify()
  from public, anon, authenticated, service_role;

drop trigger if exists house_referral_emails_notify on public.house_referral_emails;
create trigger house_referral_emails_notify
  after insert on public.house_referral_emails
  for each row
  execute function private.house_referral_email_notify();

do $cron$
begin
  if exists (select 1 from pg_catalog.pg_available_extensions where name = 'pg_cron')
     and exists (select 1 from pg_catalog.pg_available_extensions where name = 'pg_net')
  then
    create extension if not exists pg_cron;
    create extension if not exists pg_net;
    if exists (
      select 1 from cron.job where jobname = 'house-referral-mail'
    ) then
      perform cron.unschedule('house-referral-mail');
    end if;
    perform cron.schedule(
      'house-referral-mail',
      '*/2 * * * *',
      'select private.invoke_house_referral_mail()'
    );
  else
    raise notice 'pg_cron ou pg_net ausente; house-referral-mail não foi agendado';
  end if;
end
$cron$;
