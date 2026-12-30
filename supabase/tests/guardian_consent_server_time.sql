-- O consentimento do responsável usa a hora do servidor. Desfaz no fim.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data)
values (
  'b2000000-0000-4000-8000-000000000017',
  'consentimento@example.com',
  '{"display_name":"Dezessete"}'
);

update public.profiles
set birth_date = ((now() at time zone 'America/Sao_Paulo')::date - interval '17 years')::date
where id = 'b2000000-0000-4000-8000-000000000017';

select set_config(
  'request.jwt.claim.sub',
  'b2000000-0000-4000-8000-000000000017',
  true
);
set local role authenticated;

do $$
declare
  v_saved timestamptz;
begin
  update public.profiles
  set guardian_name = 'Helena',
      guardian_contact = '41999990000',
      guardian_consent_at = timestamptz '2000-01-01 00:00:00+00'
  where id = 'b2000000-0000-4000-8000-000000000017';

  select guardian_consent_at into v_saved
  from public.profiles
  where id = 'b2000000-0000-4000-8000-000000000017';

  if v_saved is null or v_saved < pg_catalog.now() - interval '1 minute' then
    raise exception 'consentimento ficou com a data do cliente: %', v_saved;
  end if;
  if v_saved = timestamptz '2000-01-01 00:00:00+00' then
    raise exception 'consentimento aceitou a data mandada pelo cliente';
  end if;

  begin
    update public.profiles
    set guardian_consent_at = timestamptz '2001-01-01 00:00:00+00'
    where id = 'b2000000-0000-4000-8000-000000000017';
    raise exception 'conta trocou a data do consentimento';
  exception when sqlstate '42501' then null;
  end;
end
$$;

reset role;

do $$
begin
  if has_column_privilege('bot_readonly', 'public.profiles', 'guardian_name', 'select')
    or has_column_privilege('bot_readonly', 'public.profiles', 'guardian_contact', 'select')
    or has_column_privilege('bot_readonly', 'public.profiles', 'guardian_consent_at', 'select')
  then
    raise exception 'bot_readonly lê o responsável';
  end if;
end
$$;

rollback;
