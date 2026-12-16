-- Pedidos de exclusão feitos em https://escapematch.com.br/excluir-conta,
-- sem sessão. Este arquivo NÃO foi aplicado no projeto de produção.
--
-- Não apaga nem anonimiza. A anonimização continua em
-- public.delete_my_account, que preserva o registro financeiro e fiscal
-- das reservas pagas. A função request-account-deletion só insere aqui,
-- com a service role.

create table public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  created_at timestamptz not null default now(),
  status text not null default 'pending',
  constraint account_deletion_requests_email_len
    check (char_length(email) between 3 and 320),
  constraint account_deletion_requests_status
    check (status in ('pending', 'done', 'blocked'))
);

comment on table public.account_deletion_requests is
  'Pedido público de exclusão. A anonimização é outro passo e não roda aqui.';

create index account_deletion_requests_email_created
  on public.account_deletion_requests (email, created_at desc);

alter table public.account_deletion_requests enable row level security;

revoke all on table public.account_deletion_requests from public;
revoke all on table public.account_deletion_requests from anon;
revoke all on table public.account_deletion_requests from authenticated;
