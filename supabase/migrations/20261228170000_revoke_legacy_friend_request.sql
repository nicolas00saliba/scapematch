-- Fecha as funções antigas de pedido de amizade.
-- Elas lançam erro e desfazem a tentativa, então authenticated
-- deixa de executá-las. O app atual usa a versão que devolve status.
--
-- Aplicar só depois que o app web e os clientes estiverem atualizados
-- para chamar request_friend_by_username e request_friend_by_invite
-- com p_return_status = true. Antes disso, o cliente antigo perde o pedido.
-- Não aplicar no projeto remoto neste PR.

revoke all on function public.request_friend_by_username(text)
  from public, anon, authenticated;
revoke all on function public.request_friend_by_invite(text)
  from public, anon, authenticated;
