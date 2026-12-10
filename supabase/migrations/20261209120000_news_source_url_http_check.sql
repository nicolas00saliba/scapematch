-- Defesa no banco para news_items.source_url.
-- O dono da casa pode gravar source_url pela policy news_write. O #259 protege
-- o app (só abre http ou https com host), mas o banco ainda aceitava qualquer
-- texto, como javascript: ou data:. Esta constraint exige que source_url seja
-- nulo ou comece com http:// ou https:// seguido de um host.
--
-- NOT VALID: a constraint vale para insert e update novos, mas não confere as
-- linhas que já existem. Hoje há 0 notícias em produção, então ela pode ser
-- validada depois, sem risco, com:
--   alter table public.news_items validate constraint news_items_source_url_http;
-- Não aplicada no banco remoto neste PR.

alter table public.news_items
  add constraint news_items_source_url_http
  check (source_url is null or source_url ~* '^https?://[^/]+')
  not valid;
