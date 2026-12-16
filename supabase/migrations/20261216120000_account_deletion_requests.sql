-- Pedidos de exclusão feitos em https://escapematch.com.br/excluir-conta,
-- sem sessão. Este arquivo NÃO foi aplicado no projeto de produção.
--
-- Não apaga nem anonimiza. A anonimização continua em
-- public.delete_my_account, que preserva o registro financeiro e fiscal
-- das reservas pagas.
--
-- O token do link de confirmação não entra nesta tabela: só o SHA-256.
-- status pending espera o clique. confirming segura o clique enquanto o
-- aviso à equipe sai. confirmed é o pedido pronto para a equipe.
-- void não é usado. done e blocked ficam para o passo manual.

create table public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  created_at timestamptz not null default now(),
  status text not null default 'pending',
  token_hash text,
  expires_at timestamptz,
  confirmed_at timestamptz,
  ip_hash text,
  constraint account_deletion_requests_email_len
    check (char_length(email) between 3 and 320),
  constraint account_deletion_requests_status
    check (status in ('pending', 'confirming', 'confirmed', 'done', 'blocked'))
);

comment on table public.account_deletion_requests is
  'Pedido público de exclusão. O token do e-mail fica só como hash. A anonimização é outro passo.';

comment on column public.account_deletion_requests.token_hash is
  'SHA-256 do token do link. O token em claro não é gravado.';

comment on column public.account_deletion_requests.ip_hash is
  'SHA-256 do IP, só para o limite de pedidos. O IP em claro não é gravado.';

create index account_deletion_requests_email_created
  on public.account_deletion_requests (email, created_at desc);

create index account_deletion_requests_ip_created
  on public.account_deletion_requests (ip_hash, created_at desc);

create unique index account_deletion_requests_token_hash
  on public.account_deletion_requests (token_hash)
  where token_hash is not null;

alter table public.account_deletion_requests enable row level security;

revoke all on table public.account_deletion_requests from public;
revoke all on table public.account_deletion_requests from anon;
revoke all on table public.account_deletion_requests from authenticated;
