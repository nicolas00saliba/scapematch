-- Papel só de leitura para as revisões de segurança dos bots.
--
-- Motivo: os bots rodam consultas de revisão como `postgres`, que lê tudo.
-- Em 07/12/2026 uma dessas consultas leu parte de um access_token em
-- public.venue_pagbank_tokens. Este papel lê o public para auditar, mas não
-- alcança as tabelas que guardam token, chave, segredo ou dado bancário.
--
-- Uso, sempre numa transação de leitura:
--   begin read only;
--   set local role bot_readonly;
--   select ...;
--   rollback;
--
-- O papel é NOLOGIN e sem senha: não existe segredo para vazar. Só o
-- `postgres` entra nele, por `set role`. BYPASSRLS deixa o select ver as
-- linhas que as políticas de RLS escondem de `authenticated` (o papel só lê).
-- Sem ele, as consultas de auditoria voltariam vazias. Para tirar:
--   alter role bot_readonly nobypassrls;
--
-- Fora do papel, de propósito: auth, vault, cron, supabase_migrations e
-- as tabelas abaixo.
--   public.venue_pagbank_tokens   access_token, refresh_token
--   public.saved_cards            credit_card_token, card_key
--   public.venue_provider_keys    api_key (view)
--   public.venue_bank_accounts    pix_key, agência e conta
--   public.pagbank_connect_states state do OAuth (uso único)
--   public.partner_invites        code de convite da casa
--
-- Tabela nova do public que guarde segredo: o default privilege abaixo dá
-- select a ela. Quem criar a tabela precisa rodar
--   revoke all on public.<tabela> from bot_readonly;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    create role bot_readonly nologin bypassrls noinherit nosuperuser
      nocreatedb nocreaterole noreplication;
  end if;
end
$$;

-- Só o postgres usa o papel (set local role). Em PG 16+ o criador não é
-- membro sozinho.
grant bot_readonly to postgres;

-- Esquemas. auth fica de fora: a revisão não precisa dele.
grant usage on schema public to bot_readonly;
grant usage on schema storage to bot_readonly;
grant usage on schema extensions to bot_readonly;

-- Leitura do public.
grant select on all tables in schema public to bot_readonly;
-- Metadados do storage (buckets e nomes de objeto; o conteúdo vem pela API).
grant select on storage.buckets, storage.objects to bot_readonly;

-- Tabelas e views com segredo, token ou dado bancário.
do $$
declare
  t text;
begin
  foreach t in array array[
    'public.venue_pagbank_tokens',
    'public.saved_cards',
    'public.venue_provider_keys',
    'public.venue_bank_accounts',
    'public.pagbank_connect_states',
    'public.partner_invites'
  ]
  loop
    if to_regclass(t) is not null then
      execute format('revoke all on table %s from bot_readonly', t);
    end if;
  end loop;
end
$$;

-- Tabelas futuras do public (criadas pelo postgres) já nascem legíveis.
alter default privileges for role postgres in schema public
  grant select on tables to bot_readonly;

comment on role bot_readonly is
  'Leitura para revisões de segurança dos bots. NOLOGIN, sem senha. Uso: begin read only; set local role bot_readonly; ... Sem acesso a tokens, chaves e dados bancários.';
