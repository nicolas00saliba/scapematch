-- As funções antigas de pedido de amizade lançam erro e desfazem a
-- tentativa. Quem chama por authenticated não pode mais executá-las.
-- O app atual usa a versão que devolve status, na mesma transação.
-- Não aplicar no projeto remoto neste PR.

revoke all on function public.request_friend_by_username(text)
  from public, anon, authenticated;
revoke all on function public.request_friend_by_invite(text)
  from public, anon, authenticated;
