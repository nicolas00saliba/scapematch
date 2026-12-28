-- Versão mínima obrigatória do app nativo, por plataforma.
-- Leitura pública: o app consulta antes do login.
-- A semente 1.0.0 não bloqueia a versão atual (1.0.0+1).
-- Tabela pública, sem segredo. bot_readonly segue o SELECT padrão.
-- Não aplicar no projeto remoto neste PR.

create table public.app_min_versions (
  platform text primary key
    check (platform in ('android', 'ios')),
  min_version text not null
    check (min_version ~ '^[0-9]+(\.[0-9]+){0,3}$'),
  store_url text
    check (
      store_url is null
      or store_url ~* '^https://[^/]+'
    ),
  updated_at timestamptz not null default now()
);

comment on table public.app_min_versions is
  'Versão mínima do app nativo. Abaixo disso o Android e o iOS pedem atualização. A web não lê esta trava.';
comment on column public.app_min_versions.platform is
  'android ou ios.';
comment on column public.app_min_versions.min_version is
  'Versão mínima no formato 1.0.0. Igual ou acima segue normalmente.';
comment on column public.app_min_versions.store_url is
  'Link https da ficha na loja. Nulo enquanto a ficha da App Store não existir.';

insert into public.app_min_versions (platform, min_version, store_url)
values
  (
    'android',
    '1.0.0',
    'https://play.google.com/store/apps/details?id=br.com.escapematch.app'
  ),
  (
    'ios',
    '1.0.0',
    null
  );

alter table public.app_min_versions enable row level security;

revoke all on table public.app_min_versions from public, anon, authenticated;
grant select on table public.app_min_versions to anon, authenticated;

create policy app_min_versions_select on public.app_min_versions
  for select to anon, authenticated
  using (true);
