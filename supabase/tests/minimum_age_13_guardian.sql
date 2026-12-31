-- Idade mínima 13 e responsável de 13 a 17. Desfaz no fim.

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_today date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  -- 12 anos: cadastro recusado.
  begin
    insert into auth.users (id, email, raw_user_meta_data)
    values (
      'b1000000-0000-4000-8000-000000000012',
      'doze@example.com',
      jsonb_build_object(
        'display_name', 'Doze',
        'birth_date', (v_today - interval '12 years')::date::text
      )
    );
    raise exception 'cadastro de 12 anos passou';
  exception when sqlstate '22023' then null;
  end;

  -- 13 anos sem responsável: cadastro recusado.
  begin
    insert into auth.users (id, email, raw_user_meta_data)
    values (
      'b1000000-0000-4000-8000-000000000013',
      'treze-sem@example.com',
      jsonb_build_object(
        'display_name', 'Treze',
        'birth_date', (v_today - interval '13 years')::date::text
      )
    );
    raise exception 'cadastro de 13 sem responsável passou';
  exception when sqlstate '22023' then null;
  end;

  -- 13 e 17 com responsável entram. 18 não precisa.
  insert into auth.users (id, email, raw_user_meta_data) values
    (
      'b1000000-0000-4000-8000-000000000023',
      'treze@example.com',
      jsonb_build_object(
        'display_name', 'Treze',
        'birth_date', (v_today - interval '13 years')::date::text,
        'guardian_name', 'Helena',
        'guardian_contact', '41999990000',
        'guardian_consent', true
      )
    ),
    (
      'b1000000-0000-4000-8000-000000000017',
      'dezessete@example.com',
      jsonb_build_object(
        'display_name', 'Dezessete',
        'birth_date', (v_today - interval '17 years')::date::text,
        'guardian_name', 'Paulo',
        'guardian_contact', 'paulo@example.com',
        'guardian_consent', true
      )
    ),
    (
      'b1000000-0000-4000-8000-000000000018',
      'dezoito@example.com',
      jsonb_build_object(
        'display_name', 'Dezoito',
        'birth_date', (v_today - interval '18 years')::date::text
      )
    ),
    (
      'b1000000-0000-4000-8000-000000000099',
      'antiga@example.com',
      '{"display_name":"Antiga"}'
    );

  if (select guardian_name from public.profiles
      where id = 'b1000000-0000-4000-8000-000000000023') <> 'Helena' then
    raise exception 'responsável de 13 anos não gravou';
  end if;
  if (select guardian_name from public.profiles
      where id = 'b1000000-0000-4000-8000-000000000018') is not null then
    raise exception 'conta de 18 anos não devia ter responsável';
  end if;
end
$$;

-- O harness local completa nascimento vazio com 1990. Essa conta antiga
-- adulta segue sem responsável.
do $$
begin
  if (select birth_date from public.profiles
      where id = 'b1000000-0000-4000-8000-000000000099') is null then
    raise exception 'conta antiga ficou sem nascimento no harness';
  end if;
  if (select guardian_name from public.profiles
      where id = 'b1000000-0000-4000-8000-000000000099') is not null then
    raise exception 'conta antiga adulta ganhou responsável';
  end if;
end
$$;

-- Nascimento de 17 anos gravado pelo servidor, ainda sem responsável.
-- A própria conta completa só o responsável. O nascimento não muda.
update public.profiles
set birth_date = ((now() at time zone 'America/Sao_Paulo')::date - interval '17 years')::date
where id = 'b1000000-0000-4000-8000-000000000099';

select set_config('request.jwt.claim.sub', 'b1000000-0000-4000-8000-000000000099', true);
set local role authenticated;
do $$
begin
  begin
    update public.profiles
    set display_name = 'Antiga'
    where id = 'b1000000-0000-4000-8000-000000000099';
  exception when others then
    raise exception 'conta de 17 sem responsável não devia falhar só no nome';
  end;
  update public.profiles
  set guardian_name = 'Paulo',
      guardian_contact = '41988887777',
      guardian_consent_at = now()
  where id = 'b1000000-0000-4000-8000-000000000099';
  if (select guardian_name from public.profiles
      where id = 'b1000000-0000-4000-8000-000000000099') <> 'Paulo' then
    raise exception 'conta antiga não gravou o responsável';
  end if;
  begin
    update public.profiles
    set guardian_name = 'Outro'
    where id = 'b1000000-0000-4000-8000-000000000099';
    raise exception 'responsável trocado pela conta';
  exception when sqlstate '42501' then null;
  end;
end
$$;
reset role;

-- bot_readonly não lê o responsável.
do $$
begin
  if has_column_privilege('bot_readonly', 'public.profiles', 'guardian_name', 'select')
    or has_column_privilege('bot_readonly', 'public.profiles', 'guardian_contact', 'select')
    or has_column_privilege('bot_readonly', 'public.profiles', 'guardian_consent_at', 'select')
  then
    raise exception 'bot_readonly lê o responsável';
  end if;
  if has_function_privilege('authenticated', 'private.profiles_age_guard()', 'execute')
    or has_function_privilege('anon', 'private.player_age(date)', 'execute')
  then
    raise exception 'função privada exposta';
  end if;
end
$$;

rollback;
