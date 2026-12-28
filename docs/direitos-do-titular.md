# Direitos do titular: exportar e excluir a conta

Duas telas da conta real (`Conta > Dados e privacidade`) agora falam com o servidor. Na demonstração continuam sendo só exemplo.

## Meus dados

`public.export_my_data()` devolve em JSON o que o servidor guarda da conta de quem chama: cadastro (e-mail, nome, apelido, nascimento, CPF, telefone), sessões, pagamentos, pontos, cartões salvos (só bandeira e final), aceites dos termos, avaliações, amigos (nome público e apelido de cada um, com o estado e a direção do pedido), faltas, check-ins, tempos de sala, fila de espera, denúncias de avaliação feitas pela conta, equipes (nome e o estado da participação), código de indicação e indicações, presentes do passaporte e avisos. Só `authenticated` executa. Token de cartão, chave do PagBank, e-mail ou id de outras contas, quem marcou falta ou check-in e o motivo de bloqueio antifraude não entram. Quem bloqueou a conta não aparece na lista de amigos.

No app, a tela mostra o CPF parcial e o botão "Baixar arquivo (JSON)" salva o arquivo completo. Não há botão de copiar: o CPF não vai para a área de transferência.

## Excluir a conta

1. A tela pede a palavra `EXCLUIR` e chama a função de borda `delete-account` com o JWT do jogador.
2. A função chama `public.delete_my_account('EXCLUIR')`. Ela barra a exclusão e diz o motivo se a conta: é dona de casa ativa (`owns_venue`), tem sessão futura (`upcoming_session`), tem pagamento em aberto (`open_payment`) ou estorno pendente (`pending_refund`).
3. Sem impeditivo, o perfil é anonimizado (nome vira "Conta excluída"; nascimento, CPF, telefone, apelido e id do aparelho saem), e são apagados cartões salvos, amizades, convites de amizade, equipes, avisos, vínculos de staff e o histórico de CPF. O comentário das avaliações é esvaziado.
4. A função de borda tira o login do Auth com exclusão suave (`deleteUser(id, true)`).

O ranking de tempo também é limpo: `room_time_members.label` vira "Conta excluída" e `published` vira falso, o nome sai dos estados guardados em `room_time_audit`, e o ranking público só mostra nome de quem está publicado e com `show_in_room_ranking` ligado (a exclusão desliga). O que não é conta: o nome de equipe (`group_name`) que a casa digitou ao registrar o tempo continua, porque é texto da casa.

A conta excluída não entra nem cria grupo (`private.reject_suspended_player`).

### O que fica guardado e por quê

Tudo abaixo continua ligado só ao id interno da conta, que depois da exclusão não tem nome, CPF, telefone, nascimento nem login.

| Dado | Por que fica |
| --- | --- |
| Cobranças (`payment_charges`), lançamentos do extrato e dos pontos, presença e pagamento nas sessões | Registro financeiro e fiscal: obrigação legal (LGPD, art. 16, I e art. 7, II) e defesa em contestação de pagamento (art. 7, VI). A guarda segue o prazo fiscal. |
| `profiles.pagbank_customer_id` | É um identificador opaco do PagBank, sem dado pessoal por si. Sem ele não dá para conciliar estorno, contestação (chargeback) nem investigar fraude no PagBank. Os cartões salvos aqui são apagados, mas o cartão no cofre do PagBank continua ligado a esse cliente até o PagBank remover. Isso é um passo do provedor, fora do banco. |
| Aceites dos termos (`terms_acceptances`) | Prova do que foi aceito, com versão e data. |
| Faltas (`absences`) e check-ins (`session_checkins`) | Registro operacional da casa e do antiabuso: sem eles quem tem faltas apagaria a conta e voltaria sem restrição. Só id e data, sem nome. |
| Código de indicação (`referral_codes`) e indicações (`referral_attributions`) | Contabilidade de recompensas e antifraude (mesmo CPF, telefone ou cartão). Sem nome. Quem foi indicado por essa conta continua com o próprio benefício. |
| Presentes do passaporte (`passport_gift_claims`) | Comprovante de entrega da casa. |
| Equipes (`crews`) | A equipe pertence também aos outros membros. Sai só o vínculo da conta excluída (`crew_members`). A equipe criada por ela continua com o nome que os outros membros já usam, ligada ao id sem nome. |
| Denúncias de avaliação feitas pela conta (`review_reports`) | Integridade da moderação. Sem nome. |
| Denúncias de jogador feitas pela conta, e as feitas contra ela (`user_reports`) | Moderação. O texto fica. `reporter_id` e `target_id` continuam só como id, sem nome, e-mail ou contato. A pessoa denunciada não lê a denúncia. A exclusão não apaga nem altera a denúncia. |

O que muda de lugar: nome em grupos e fila de espera vira "Conta excluída", comentário de avaliação é esvaziado, e a nota fica (a média da sala não muda).

Se o passo 4 falhar, repetir o pedido termina o serviço: a RPC é idempotente.

## Para publicar (precisa do ok do Nícolas)

- Aplicar `supabase/migrations/20261128170000_account_data_rights.sql`.
- `supabase functions deploy delete-account --project-ref <project-ref>`. A entrada `[functions.delete-account]` já está em `supabase/config.toml`. A função usa `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY`, que o Supabase já injeta.
- Publicar o app do jogador.
