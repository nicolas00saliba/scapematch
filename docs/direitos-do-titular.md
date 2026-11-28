# Direitos do titular: exportar e excluir a conta

Duas telas da conta real (`Conta > Dados e privacidade`) agora falam com o servidor. Na demonstração continuam sendo só exemplo.

## Meus dados

`public.export_my_data()` devolve em JSON o que o servidor guarda da conta de quem chama: cadastro (e-mail, nome, apelido, nascimento, CPF, telefone), sessões, pagamentos, pontos, cartões salvos (só bandeira e final), aceites dos termos e avaliações. Só `authenticated` executa. Token de cartão, chave do PagBank e dados de outras contas não entram.

## Excluir a conta

1. A tela pede a palavra `EXCLUIR` e chama a função de borda `delete-account` com o JWT do jogador.
2. A função chama `public.delete_my_account('EXCLUIR')`. Ela barra a exclusão e diz o motivo se a conta: é dona de casa ativa (`owns_venue`), tem sessão futura (`upcoming_session`), tem pagamento em aberto (`open_payment`) ou estorno pendente (`pending_refund`).
3. Sem impeditivo, o perfil é anonimizado (nome vira "Conta excluída"; nascimento, CPF, telefone, apelido e id do aparelho saem), e são apagados cartões salvos, amizades, convites de amizade, equipes, avisos, vínculos de staff e o histórico de CPF. O comentário das avaliações é esvaziado.
4. A função de borda tira o login do Auth com exclusão suave (`deleteUser(id, true)`).

Ficam guardados, sem nome nem documento ligado ao perfil: cobranças, extrato de pontos, presença nas sessões e aceites dos termos. É o registro financeiro e fiscal que a lei manda guardar (LGPD, art. 16, I). A conta excluída não entra nem cria grupo (`private.reject_suspended_player`).

Se o passo 4 falhar, repetir o pedido termina o serviço: a RPC é idempotente.

## Para publicar (precisa do ok do Nícolas)

- Aplicar `supabase/migrations/20261128170000_account_data_rights.sql`.
- `supabase functions deploy delete-account --project-ref <project-ref>`. A entrada `[functions.delete-account]` já está em `supabase/config.toml`. A função usa `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY`, que o Supabase já injeta.
- Publicar o app do jogador.
