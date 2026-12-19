-- bot_readonly não lê segredo das tabelas da agenda nem dos pedidos de exclusão.
-- Achado do Securitron em 16/12/2026.
-- Confere só privilégios (has_table_privilege / has_column_privilege), nunca conteúdo.
-- supabase/migrations/20261216143000_bot_readonly_revoke_secrets.sql
\set ON_ERROR_STOP on
begin;

do $$
declare
  v_col text;
  r record;
begin
  if not exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    raise exception 'papel bot_readonly não existe';
  end if;

  -- Tabelas inteiras fechadas.
  foreach v_col in array array[
    'public.calendar_connection_secrets',
    'public.account_deletion_requests',
    'public.calendar_unmapped_activities',
    'public.session_recaps'
  ] loop
    if has_table_privilege('bot_readonly', v_col, 'select') then
      raise exception 'bot_readonly ainda lê a tabela %', v_col;
    end if;
  end loop;

  foreach v_col in array array[
    'connection_id', 'secret', 'updated_at'
  ] loop
    if has_column_privilege('bot_readonly', 'public.calendar_connection_secrets', v_col, 'select') then
      raise exception 'bot_readonly ainda lê calendar_connection_secrets.%', v_col;
    end if;
  end loop;

  foreach v_col in array array[
    'id', 'email', 'created_at', 'status', 'token_hash', 'expires_at',
    'confirmed_at', 'ip_hash'
  ] loop
    if has_column_privilege('bot_readonly', 'public.account_deletion_requests', v_col, 'select') then
      raise exception 'bot_readonly ainda lê account_deletion_requests.%', v_col;
    end if;
  end loop;

  -- Coluna com segredo fechada, o resto da agenda continua legível.
  if has_column_privilege('bot_readonly', 'public.calendar_connections', 'export_token_hash', 'select') then
    raise exception 'bot_readonly ainda lê calendar_connections.export_token_hash';
  end if;

  foreach v_col in array array[
    'id', 'venue_id', 'room_id', 'provider', 'public_config',
    'sync_interval_minutes', 'import_all_day', 'horizon_days', 'enabled',
    'last_synced_at', 'last_error', 'created_at', 'updated_at'
  ] loop
    if not has_column_privilege('bot_readonly', 'public.calendar_connections', v_col, 'select') then
      raise exception 'bot_readonly perdeu calendar_connections.%', v_col;
    end if;
  end loop;

  if not has_table_privilege('bot_readonly', 'public.calendar_busy_blocks', 'select')
     or not has_table_privilege('bot_readonly', 'public.calendar_sync_settings', 'select') then
    raise exception 'bot_readonly perdeu a leitura das tabelas da agenda sem segredo';
  end if;

  -- As tabelas antigas com segredo continuam fechadas.
  foreach v_col in array array[
    'public.venue_pagbank_tokens',
    'public.saved_cards',
    'public.venue_provider_keys',
    'public.venue_bank_accounts',
    'public.pagbank_connect_states',
    'public.partner_invites'
  ] loop
    if to_regclass(v_col) is not null
       and has_table_privilege('bot_readonly', v_col, 'select') then
      raise exception 'bot_readonly voltou a ler %', v_col;
    end if;
  end loop;

  -- A service role continua lendo o que as Edge Functions precisam.
  if not has_table_privilege('service_role', 'public.calendar_connection_secrets', 'select')
     or not has_column_privilege('service_role', 'public.calendar_connections', 'export_token_hash', 'select')
     or not has_table_privilege('service_role', 'public.account_deletion_requests', 'select') then
    raise exception 'service_role perdeu leitura da agenda ou dos pedidos de exclusão';
  end if;

  -- Guarda para tabelas futuras: o default privilege dá SELECT ao
  -- bot_readonly em toda tabela nova. Tabela com "secret" no nome e coluna
  -- com "secret" ou "token_hash" no nome não podem ficar legíveis.
  for r in
    select c.oid, n.nspname, c.relname, a.attname
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
    where n.nspname = 'public'
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (c.relname ~* 'secret' or a.attname ~* 'secret' or a.attname ~* 'token_hash')
  loop
    if has_column_privilege('bot_readonly', r.oid, r.attname, 'select') then
      raise exception 'bot_readonly lê %.%.% (segredo); revogue do bot_readonly na migration que cria a tabela',
        r.nspname, r.relname, r.attname;
    end if;
  end loop;
end $$;

rollback;
