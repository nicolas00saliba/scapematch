-- Versão mínima pública. supabase/migrations/20261228130200_app_min_versions.sql
-- Desde supabase/migrations/20270102120000_avatars_phase2.sql a versão mínima é 1.0.2.
\set ON_ERROR_STOP on
begin;

do $$
declare
  v_android text;
  v_ios text;
  v_anon_insert boolean;
begin
  select min_version into v_android
  from public.app_min_versions
  where platform = 'android';
  select min_version into v_ios
  from public.app_min_versions
  where platform = 'ios';

  if v_android is distinct from '1.0.2' or v_ios is distinct from '1.0.2' then
    raise exception 'versão mínima deveria ser 1.0.2, veio % / %',
      v_android, v_ios;
  end if;

  if not has_table_privilege('anon', 'public.app_min_versions', 'select') then
    raise exception 'anon precisa ler a versão mínima';
  end if;
  if not has_table_privilege('authenticated', 'public.app_min_versions', 'select') then
    raise exception 'authenticated precisa ler a versão mínima';
  end if;
  if has_table_privilege('anon', 'public.app_min_versions', 'insert')
     or has_table_privilege('authenticated', 'public.app_min_versions', 'update')
     or has_table_privilege('anon', 'public.app_min_versions', 'delete') then
    raise exception 'cliente não pode gravar a versão mínima';
  end if;

  -- Tabela pública: o bot_readonly pode ler. Não é tabela restrita.
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
     and not has_table_privilege('bot_readonly', 'public.app_min_versions', 'select') then
    raise exception 'bot_readonly deveria ler a configuração pública';
  end if;

  begin
    insert into public.app_min_versions (platform, min_version)
    values ('web', '1.0.0');
    raise exception 'plataforma web não entra na trava nativa';
  exception
    when check_violation then
      null;
  end;
end;
$$;

rollback;
