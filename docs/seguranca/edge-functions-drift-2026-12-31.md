# Drift das Edge Functions em 31/12/2026

Comparação só de leitura entre o código publicado no projeto Supabase
`eujlhicairvksvmssruz` e `supabase/functions` na main `1ad9841a`.
Nada foi publicado, e nenhuma função remota foi alterada.

A main tem 28 funções, as mesmas 28 do projeto. Cinco batem arquivo a
arquivo. As outras 23 diferem, o mesmo número da varredura.

O deploy remoto não é uniforme. Algumas funções sobem vários arquivos
TypeScript. Outras sobem um `index.ts` empacotado, com os módulos
`_shared` já inline. Nesse segundo caso o texto publicado nunca é igual
ao fonte da main, mesmo quando a lógica veio do mesmo commit. A
diferença abaixo separa o que deu para conferir linha a linha do que só
deu para conferir por trecho e por data.

Cada função publicada carrega a própria cópia de `_shared`. Republicar
uma função atualiza só o pacote dela. Duas funções no ar podem ter
versões diferentes do mesmo arquivo compartilhado.

Alinhar significa publicar o código da main por cima do que está no ar.
Isso não foi feito. Onde a main é mais nova, o alinhamento tende a
fechar lacuna. Onde o pacote publicado é um bundle, o alinhamento só é
seguro depois de revisar o diff da função e de confirmar que as
migrations de que ela depende já estão no banco. Função de pagamento
não deve ser republicada só para zerar este relatório.

## Iguais

| Função | Versão | verify_jwt | Publicado em | O que conferi |
| --- | --- | --- | --- | --- |
| `calendar-feed` | 2 | não | 2026-12-20 11:35 UTC | `index.ts` e os `_shared` publicados são iguais aos da main |
| `calendar-sync` | 2 | não | 2026-12-20 11:35 UTC | igual à main |
| `calendar-sync-now` | 2 | sim | 2026-12-20 11:35 UTC | igual à main |
| `venue-claim` | 14 | sim | 2026-12-17 17:49 UTC | igual à main, inclusive `claimFiscalFromBody` |
| `venue-pagbank-balance` | 6 | sim | 2026-12-08 14:43 UTC | igual à main, inclusive `adminWithMfa` |

Alinhamento: não há o que alinhar.

## Diferentes, com arquivo publicado ainda em TypeScript

Nestas o remoto guarda os fontes. O diff é direto.

### `delete-account` (versão 4, 2026-11-29)

`index.ts`, `account_deletion.ts`, `http.ts` e `redact.ts` são iguais.
Só `_shared/pagbank_client_error.ts` está atrasado: a main acrescenta
código numérico da PagBank e o caminho do campo recusado, sem devolver
dado pessoal no log.

Alinhamento: seguro para o código. A função em si não mudou. Republicar
só troca o helper de erro.

### `invoice-document` (versão 26, 2026-11-24)

`index.ts`, `remote_invoice_file.ts`, `http.ts` e `redact.ts` são iguais.
O mesmo atraso de `pagbank_client_error.ts`.

Alinhamento: seguro para o código, com a mesma ressalva do helper.

### `house-referral-mail` (versão 3, 2026-12-22)

`index.ts` e os outros `_shared` são iguais. `_shared/venue_claim.ts` na
main tem `claimFiscalFromBody` e `claimFiscalRpc`, que o publicado não
tem. Esta função não chama esses exports.

Alinhamento: seguro para o código. O helper novo não muda o envio do
e-mail.

### `request-account-deletion` (versão 1, 2026-12-16)

`index.ts`, `account_deletion_request.ts`, `http.ts`, `redact.ts` e
`pagbank_client_error.ts` são iguais. Só `venue_claim.ts` está atrasado
no mesmo bloco fiscal, que esta função também não chama.

Alinhamento: seguro para o código.

### `payments-readiness` (versão 13, 2026-11-24)

`index.ts`, `payments_readiness.ts`, `http.ts` e `redact.ts` são iguais.
Diferem `pagbank_client_error.ts`, `pagbank_provider.ts`,
`pagbank_rules.ts`, `pagbank_transfers.ts` e `pix_charge.ts`.

Alinhamento: não é um carimbo cego. A prontidão lê esses helpers. Subir
a main exige conferir se o comportamento de Pix, split e transferência
continua o esperado com o banco atual.

### `mfa-enrolled-notice` (versão 4, 2026-12-06)

`index.ts` e a maior parte dos `_shared` são iguais, inclusive
`admin_session.ts` e `mfa_enrolled_notice_http.ts`. Diferem
`pagbank_client_error.ts`, `pagbank_provider.ts`,
`pagbank_transfers.ts`, `pix_charge.ts`, `venue_claim.ts` e
`venue_payouts.ts` (+2/−1).

Alinhamento: o aviso de MFA em si está igual. O risco está nos helpers
de PagBank e de saque que o pacote carrega sem esta função precisar
deles para o aviso. Revisar o diff de `venue_payouts.ts` antes de
republicar.

## Diferentes, publicados como bundle

O remoto devolve um `index.ts` só. Comparei data de publicação, presença
de `adminWithMfa` / `aal2` e o fonte da main. Não tratei o bundle como
prova de que a lógica é outra em cada linha.

| Função | Versão | verify_jwt | Publicado em | O que diferiu | Alinhamento |
| --- | --- | --- | --- | --- | --- |
| `cancel-house-group` | 30 | sim | 2026-12-09 19:27 UTC | bundle; a main segue com `adminWithMfa` | só depois de revisar cancelamento e migrations posteriores a 09/12 |
| `configure-venue-fiscal` | 30 | sim | 2026-12-09 19:27 UTC | bundle; main exige MFA de admin | só depois de revisar a ficha fiscal |
| `create-charge` | 43 | sim | 2026-12-11 11:47 UTC | bundle; o publicado já traz `parameter_name`; a main de `create-charge` mudou em 27/12 (filtros de entrada) | não é seguro sem revisar cobrança, Pix e cartão |
| `ledger-reconcile` | 20 | não | 2026-12-09 19:47 UTC | bundle; cron sem JWT | só com o segredo do cron e o razão conferidos |
| `pagbank-connect` | 12 | sim | 2026-12-09 19:27 UTC | bundle; troca de conta pede aal2 na main | só depois de revisar o Connect |
| `pagbank-disconnect` | 10 | sim | 2026-12-09 19:27 UTC | bundle | só depois de revisar o disconnect |
| `pagbank-signup` | 6 | sim | 2026-11-26 19:42 UTC | bundle; o publicado já chama `adminWithMfa` | só depois de revisar o cadastro SELLER |
| `pagbank-signup-probe` | 6 | não | 2026-11-27 11:42 UTC | bundle; sonda com `verify_jwt` falso | só com o segredo do cron conferido |
| `pagbank-transfer-webhook` | 10 | não | 2026-12-09 19:27 UTC | bundle; webhook sem JWT | não republicar sem revalidar assinatura e releitura da transferência |
| `pagbank-webhook` | 17 | não | 2026-12-09 19:27 UTC | bundle; o fonte da main mudou em 09/12 | não republicar sem revalidar o webhook |
| `provision-venue-wallet` | 38 | sim | 2026-12-09 19:27 UTC | bundle | só depois de revisar provisionamento |
| `reconcile-payments` | 31 | não | 2026-12-09 19:27 UTC | bundle; cron | não republicar sem revisar conciliação |
| `schedule-venue-withdrawals` | 18 | não | 2026-12-09 19:27 UTC | bundle; cron de saque | não republicar sem revisar saque |
| `settle-charges` | 42 | sim | 2026-12-09 19:27 UTC | bundle; main usa `adminWithMfa` na varredura | não republicar sem revisar captura e estorno |
| `tokenize-card` | 26 | sim | 2026-12-09 19:27 UTC | bundle | não republicar sem revisar tokenização |
| `venue-documents` | 16 | sim | 2026-12-09 18:57 UTC | bundle; main exige aal2 para admin | só depois de revisar o acesso a documento |
| `venue-payouts` | 17 | sim | 2026-12-09 19:27 UTC | bundle; main exige aal2 no ramo de admin | não republicar sem revisar saque |

Nenhuma função existe só na main ou só no projeto.

## O que este relatório não faz

Não publica Edge Function. Não aplica migration. Não afirma que o
bundle publicado é equivalente ao TypeScript da main. Para as 17
funções empacotadas, o alinhamento fica para um passo separado, com
diff revisado e com o ok de quem publica.
