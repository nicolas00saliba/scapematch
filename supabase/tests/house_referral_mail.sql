-- A fila da indicação só sai uma vez. O claim não devolve Pix nem documento.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values (
  'ce111111-1111-4111-8111-111111111111',
  'indicador-mail@example.com',
  '{"display_name":"Ana"}'
), (
  'ce222222-2222-4222-8222-222222222222',
  'sem-arroba',
  '{"display_name":"Sem"}'
)
on conflict (id) do nothing;

insert into public.house_referrers (id, user_id, display_name, code)
values (
  'ce311111-1111-4111-8111-111111111111',
  'ce111111-1111-4111-8111-111111111111',
  'Ana',
  'MAIL7F3A'
), (
  'ce411111-1111-4111-8111-111111111111',
  'ce222222-2222-4222-8222-222222222222',
  'Sem',
  'SEMARROB'
)
on conflict (id) do nothing;

insert into public.house_referrer_payout_details (
  referrer_id, pix_key, holder_name, holder_document_last4
) values (
  'ce311111-1111-4111-8111-111111111111',
  'chave-pix-secreta-nao-sair',
  'Ana',
  '6789'
);

insert into public.house_referral_emails (
  id, referrer_id, kind, subject, body
) values (
  'ce511111-1111-4111-8111-111111111111',
  'ce311111-1111-4111-8111-111111111111',
  'joined',
  'A casa que você indicou entrou na EscapeMatch',
  'A casa foi aprovada.'
), (
  'ce611111-1111-4111-8111-111111111111',
  'ce411111-1111-4111-8111-111111111111',
  'monthly',
  'Resumo',
  'Sem destino.'
);

do $$
declare
  v_count integer;
  v_attempts integer;
  v_status text;
  v_payload text;
  v_error text;
begin
  select coalesce(string_agg(coalesce(to_email, '') || coalesce(body, ''), ' '), '')
    into v_payload
  from private.claim_house_referral_emails(20)
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_payload not like '%indicador-mail@example.com%' then
    raise exception 'claim nao pegou o e-mail da Ana: %', v_payload;
  end if;
  if v_payload like '%chave-pix-secreta%' then
    raise exception 'claim devolveu a chave Pix';
  end if;

  select status, attempts into v_status, v_attempts
  from public.house_referral_emails
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_status <> 'sending' or v_attempts <> 1 then
    raise exception 'claim nao marcou envio: % %', v_status, v_attempts;
  end if;

  select status, last_error into v_status, v_error
  from public.house_referral_emails
  where id = 'ce611111-1111-4111-8111-111111111111';
  if v_status <> 'error' or v_error <> 'sem_email' then
    raise exception 'sem e-mail deveria parar: % %', v_status, v_error;
  end if;

  select count(*) into v_count
  from private.claim_house_referral_emails(20)
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_count <> 0 then
    raise exception 'segundo claim devolveu a mesma linha';
  end if;

  perform private.finish_house_referral_email(
    'ce511111-1111-4111-8111-111111111111', false, 'failed 12345678901'
  );
  select status, last_error into v_status, v_error
  from public.house_referral_emails
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_status <> 'error' or v_error <> 'failed' then
    raise exception 'erro do provedor vazou ou nao marcou: % %', v_status, v_error;
  end if;

  select attempts into v_attempts
  from private.claim_house_referral_emails(20)
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_attempts <> 2 then
    raise exception 'retry deveria ser a tentativa 2, veio %', v_attempts;
  end if;

  update public.house_referral_emails
  set claimed_at = pg_catalog.now() - interval '11 minutes'
  where id = 'ce511111-1111-4111-8111-111111111111';
  select attempts into v_attempts
  from private.claim_house_referral_emails(20)
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_attempts <> 3 then
    raise exception 'claim velho deveria repetir, veio %', v_attempts;
  end if;

  perform private.finish_house_referral_email(
    'ce511111-1111-4111-8111-111111111111', true, ''
  );
  select status into v_status
  from public.house_referral_emails
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_status <> 'sent' then
    raise exception 'envio nao fechou: %', v_status;
  end if;

  select count(*) into v_count
  from private.claim_house_referral_emails(20)
  where id = 'ce511111-1111-4111-8111-111111111111';
  if v_count <> 0 then
    raise exception 'enviado voltou para a fila';
  end if;

  update public.house_referral_emails
  set status = 'error', attempts = 5
  where id = 'ce611111-1111-4111-8111-111111111111';
  select count(*) into v_count
  from private.claim_house_referral_emails(20)
  where id = 'ce611111-1111-4111-8111-111111111111';
  if v_count <> 0 then
    raise exception 'limite de tentativas nao segurou';
  end if;

  if not has_function_privilege(
      'service_role', 'private.claim_house_referral_emails(integer)', 'execute'
    )
    or not has_function_privilege(
      'service_role',
      'private.finish_house_referral_email(uuid, boolean, text)',
      'execute'
    )
  then
    raise exception 'service_role nao executa a fila privada de e-mail';
  end if;

  if has_function_privilege(
      'anon', 'private.claim_house_referral_emails(integer)', 'execute'
    )
    or has_function_privilege(
      'authenticated', 'private.claim_house_referral_emails(integer)', 'execute'
    )
    or has_function_privilege(
      'public', 'private.claim_house_referral_emails(integer)', 'execute'
    )
    or has_function_privilege(
      'anon',
      'private.finish_house_referral_email(uuid, boolean, text)',
      'execute'
    )
    or has_function_privilege(
      'authenticated',
      'private.finish_house_referral_email(uuid, boolean, text)',
      'execute'
    )
    or has_function_privilege(
      'public',
      'private.finish_house_referral_email(uuid, boolean, text)',
      'execute'
    )
  then
    raise exception 'anon, authenticated ou public executa a fila privada de e-mail';
  end if;
end $$;
