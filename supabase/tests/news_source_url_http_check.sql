-- source_url de notícia só aceita http ou https com host.
-- supabase/migrations/20261209120000_news_source_url_http_check.sql
-- Desfaz no fim.

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_validated boolean;
begin
  select convalidated into v_validated
  from pg_constraint
  where conrelid = 'public.news_items'::regclass
    and conname = 'news_items_source_url_http';
  if v_validated is null then
    raise exception 'constraint news_items_source_url_http ausente';
  end if;
  if v_validated then
    raise exception 'constraint deveria entrar como not valid';
  end if;
end;
$$;

insert into auth.users (id, email, raw_user_meta_data)
values (
  'e1e1e1e1-e1e1-41e1-81e1-e1e1e1e1e1e1',
  'dono-news@example.com',
  '{"display_name":"Dono News"}'
)
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2',
  'e1e1e1e1-e1e1-41e1-81e1-e1e1e1e1e1e1',
  'curitiba',
  'Casa News',
  'Batel',
  'Rua das Notícias',
  '10',
  '80420010',
  -25.44,
  -49.29,
  1000,
  'cnpj',
  '31415926000153',
  '41999990000',
  'approved'
);

-- Aceita: nulo, https e http, com ou sem caminho, maiúsculas.
insert into public.news_items (venue_id, title, summary, category, source_url)
values
  ('e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2', 'Sem link', 'Notícia sem link', 'event', null),
  ('e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2', 'Com https', 'Notícia com https', 'event', 'https://ninjaescaperoom.com.br/'),
  ('e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2', 'Com http', 'Notícia com http', 'event', 'http://exemplo.com.br'),
  ('e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2', 'Maiúsculas', 'Notícia com HTTPS', 'event', 'HTTPS://Exemplo.com.br/x');

-- Recusa: javascript:, data:, sem esquema, sem host e ftp.
do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    'javascript:alert(1)',
    'data:text/html,<script>alert(1)</script>',
    'www.exemplo.com.br',
    'https://',
    'https:///caminho',
    'ftp://exemplo.com.br/arquivo'
  ] loop
    begin
      insert into public.news_items (venue_id, title, summary, category, source_url)
      values ('e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2', 'Link ruim', 'Notícia com link ruim', 'event', v_bad);
      raise exception 'source_url inválido passou: %', v_bad;
    exception when check_violation then
      null;
    end;
  end loop;

  -- Update também é barrado.
  begin
    update public.news_items
    set source_url = 'javascript:alert(1)'
    where venue_id = 'e2e2e2e2-e2e2-42e2-82e2-e2e2e2e2e2e2';
    raise exception 'update com source_url inválido passou';
  exception when check_violation then
    null;
  end;
end;
$$;

rollback;
