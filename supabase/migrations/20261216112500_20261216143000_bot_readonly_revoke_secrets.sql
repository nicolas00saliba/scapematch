-- Tira do bot_readonly o acesso às tabelas novas que guardam segredo.
-- Não aplicada em produção por este PR. Merge e aplicação esperam o ok do Nícolas.
--
-- Achado do Securitron (16/12/2026): o default privilege do postgres
-- (alter default privileges ... grant select on tables to bot_readonly, em
-- 20261209114452_bot_readonly_role.sql) deu SELECT ao bot_readonly em toda
-- tabela nova. As migrations da agenda e da exclusão de conta só revogaram
-- de public, anon e authenticated, então o bot_readonly ficou lendo:
--   public.calendar_connection_secrets   secret (URL iCal ou chave do Firebase)
--   public.account_deletion_requests     email, token_hash
--   public.calendar_connections          export_token_hash
--
-- O default privilege continua como está: tabela nova sem segredo segue
-- legível para as auditorias. O modelo passa a ser revogar também do
-- bot_readonly em toda tabela com segredo, e o teste
-- supabase/tests/bot_readonly_secrets.sql falha se isso for esquecido.

-- Tabelas inteiras com segredo ou dado pessoal de pedido público.
revoke all on table public.calendar_connection_secrets from bot_readonly;
revoke all on table public.account_deletion_requests from bot_readonly;

-- calendar_connections: o Postgres não deixa tirar uma coluna enquanto o
-- papel tem SELECT na tabela inteira. Tira o SELECT da tabela e devolve só
-- nas colunas sem segredo. Coluna nova criada depois nasce sem SELECT para
-- o bot_readonly (fica do lado seguro).
revoke select on table public.calendar_connections from bot_readonly;
revoke select (export_token_hash) on table public.calendar_connections from bot_readonly;
grant select (
  id,
  venue_id,
  room_id,
  provider,
  public_config,
  sync_interval_minutes,
  import_all_day,
  horizon_days,
  enabled,
  last_synced_at,
  last_error,
  created_at,
  updated_at
) on table public.calendar_connections to bot_readonly;
