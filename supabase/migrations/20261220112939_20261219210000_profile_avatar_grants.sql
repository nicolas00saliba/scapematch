-- A foto sobe no bucket e o perfil recusa gravar o endereço.
--
-- profiles concede SELECT e UPDATE coluna a coluna desde
-- 20261105191000_player_cpf.sql. A migration 20261217220000 criou
-- avatar_url e não devolveu o grant. authenticated ficou sem ler e
-- sem gravar a coluna: o PATCH volta 403 e o app mostra falha em
-- qualquer foto. anon continua de fora. bot_readonly não ganha
-- privilégio novo aqui.
--
-- Não aplicar no remoto sem o Nícolas.

grant select (avatar_url) on table public.profiles to authenticated;
grant update (avatar_url) on table public.profiles to authenticated;
