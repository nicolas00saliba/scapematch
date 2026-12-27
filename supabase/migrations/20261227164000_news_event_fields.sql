-- Eventos das casas na aba Novidades.
-- Acrescenta data, local e link do evento. A leitura pública esconde o
-- que já terminou. Dono e admin continuam vendo para gerenciar.
-- Não cria tabela restrita. bot_readonly segue o default de SELECT
-- das tabelas públicas; news_items já era legível.
-- Não aplicar no projeto remoto neste PR.

alter table public.news_items
  add column if not exists starts_at timestamptz,
  add column if not exists ends_at timestamptz,
  add column if not exists location text,
  add column if not exists event_url text;

alter table public.news_items
  drop constraint if exists news_items_event_window,
  drop constraint if exists news_items_location_len,
  drop constraint if exists news_items_event_url_http;

alter table public.news_items
  add constraint news_items_event_window check (
    starts_at is null
    or ends_at is null
    or ends_at >= starts_at
  ),
  add constraint news_items_location_len check (
    location is null
    or char_length(location) between 2 and 160
  ),
  add constraint news_items_event_url_http check (
    event_url is null
    or event_url ~* '^https?://[^/]+'
  );

comment on column public.news_items.starts_at is
  'Início do evento. Nulo quando a novidade não tem data marcada.';
comment on column public.news_items.ends_at is
  'Fim do evento. Depois disso a leitura pública deixa de devolver a linha.';
comment on column public.news_items.location is
  'Local do evento, em texto curto. Nulo quando a casa não informou.';
comment on column public.news_items.event_url is
  'Link da casa ou do evento. Nulo ou http(s) com host.';

create index if not exists news_by_venue_ends
  on public.news_items (venue_id, ends_at);

drop policy if exists news_select on public.news_items;
create policy news_select on public.news_items
  for select to anon, authenticated
  using (
    private.venue_is_visible(venue_id)
    and (
      ends_at is null
      or ends_at >= pg_catalog.now()
      or private.owns_venue(venue_id)
      or private.is_admin_aal2()
    )
  );

grant select on table public.news_items to anon, authenticated;
grant insert, update, delete on table public.news_items to authenticated;
