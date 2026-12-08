# Conta PagBank única por casa

A conta PagBank é da casa e fica no servidor (`venues.pagbank_account_id` e o
token em `venue_pagbank_tokens`). Nada dela fica no aparelho, no
`localStorage` ou na sessão. Qualquer login do dono, em qualquer aparelho, lê a
mesma conta pelo RPC `venue_pagbank_account_view`.

## Regras

- Uma conta por casa. Conectar outra conta com uma já ligada devolve **409**
  (`pagbank_account_exists`) e não muda nada.
- A mesma conta não liga a casas de **donos diferentes**. Conectar uma conta
  que já é de casa de outro dono devolve **409** (`pagbank_account_in_use`) e
  não grava nada. Vale também para duas conexões ao mesmo tempo (gatilho
  `venues_pagbank_account_one_owner`, com trava por conta). Casas de teste
  ficam de fora.
- **Mesmo dono, várias cidades (decisão do Nícolas, 27/11):** a mesma conta
  pode receber por todas as unidades do mesmo dono, inclusive com CNPJs
  diferentes. Ver "Conta compartilhada entre cidades" abaixo.
- Trocar de conta é desconectar e conectar de novo. O dono faz isso no
  Parceiro (decisão do Nícolas, 03/12): confirma na tela e a função
  `pagbank-disconnect` apaga o token. Desde a revisão da troca, o dono
  precisa de sessão `aal2` com autenticador fresco para desconectar e para
  pedir o link (`provision-venue-wallet`); o retorno (`pagbank-connect`)
  exige `aal2` da sessão que já subiu, sem os 5 minutos, porque a pessoa
  está no site da PagBank. Sem TOTP cadastrado a troca para (`mfa_enroll`).
  O Admin com MFA também pode. A
  desconexão recusa (409 `pagbank_in_flight`) se houver
  saque pendente ou cobrança a caminho para a conta atual. "A caminho" é:
  reserva `creating` ou `pending` com menos de 1 dia, `authorized` com menos de
  7 dias, ou `paid` **com split**, custódia ainda não solta, sem estorno e sem
  estorno pedido. Cobrança paga sem split, já liquidada, estornada ou velha
  não trava a troca.
- Desconectar e reservar não se atropelam. A reserva (`payment_charges` com
  status `creating` e conta `ACCO_...`) lê a casa com `FOR SHARE` e é
  recusada com 409 (`pagbank_account_changed`) se a conta mudou ou saiu; o
  disconnect trava a casa com `FOR UPDATE`. Nenhum split sai para a conta
  antiga depois do disconnect.
- A criação de cobrança falha fechada: erro ou resposta ilegível na checagem
  da conta também devolvem 409 e não cobram.
- Ao desconectar, e ao recusar uma conexão (409), as funções revogam no
  PagBank o token que a casa deixa de usar (`POST /oauth2/revoke`), em melhor
  esforço: se o PagBank recusar, só registram um aviso sem token, e o fluxo
  segue. O script SQL da Ninja não consegue chamar a API: o token dela é
  apagado sem revogar. Quem quiser cortar o acesso de verdade revoga no app do
  PagBank.
- A tela mostra o nome da casa, o banco (PagBank), o final da conta e o
  CPF/CNPJ **da casa** (cadastro do EscapeMatch, mascarado). O PagBank só
  devolve o id da conta na conexão, então não há "titular" verificado e a tela
  não usa esse rótulo.
- Conectar a mesma conta de novo só renova o token (botão "Renovar
  autorização").
- O token guarda a conta a que pertence (`venue_pagbank_tokens.account_id`). Se
  a conta da casa e a do token divergirem, `venue_pagbank_binding` devolve
  `ambiguous`: o repasse (`venue-payouts`, `schedule-venue-withdrawals`), a
  liberação de custódia (`settle-charges`) e a criação de cobrança param e
  alertam (`pagbank-payout` / `pagbank-custody`, códigos `conta_ambigua`,
  `token_sem_conta`, `conta_ilegivel`). Não escolhem conta.
- **O dono desconecta a própria casa** (decisão do Nícolas, 03/12):
  `ownerMayDisconnect = true` em `_shared/pagbank_binding.ts`, espelhado em
  `partnerOwnerMayDisconnect` no Parceiro. A tela pede confirmação, o código
  do autenticador (o mesmo diálogo do saque) e explica
  que, até conectar de novo, não entram reservas pagas novas. Quem ainda não
  cadastrou o autenticador cadastra antes; a ação não segue. Reserva já paga
  não fica pausada: se ainda houver dinheiro a caminho, o botão nem abre e o
  RPC recusa. Quem não é dono nem Admin com MFA recebe 403 (`not owner`). O
  RPC `disconnect_venue_pagbank` só é executável por `service_role`; a função
  confere o dono de novo. Publicar o app sem publicar `pagbank-disconnect`
  deixa o botão no ar e a função antiga responde 403.
- Auditoria em `admin_audit_log` (`connect_pagbank`, `disconnect_pagbank`), só
  com os 4 últimos caracteres da conta.
- Cada desconexão e cada conexão concluída manda um e-mail ao dono pelo
  Resend que o saque e a reivindicação já usam (`RESEND_API_KEY` e
  `CLAIM_MAIL_FROM` ou `PAYOUT_MAIL_FROM`). O texto leva só os 4 últimos
  caracteres. Sem chave ou sem remetente, ou se o envio falhar, a troca
  segue e o aviso fica de fora.

## Ordem do deploy (produção)

Só com o ok do Nícolas, passo a passo.

1. Merge do PR. Merge não aplica nada no banco.
2. `supabase/ops/20261126_desativar_pagbank_ninja.sql`: desconecta a Ninja
   (conta final 13CA) e grava o histórico na auditoria (só os 4 últimos
   dígitos, nunca a conta inteira).
3. Migration `20261126194154_pagbank_conta_unica.sql`. Ela falha, sem alterar
   nada, se achar conta repetida entre casas ou token sem conta na casa.
4. Functions, todas do mesmo commit (as que importam os módulos alterados):
   `pagbank-connect`, `pagbank-disconnect` (nova), `provision-venue-wallet`,
   `create-charge`, `settle-charges`, `reconcile-payments`, `pagbank-webhook`,
   `venue-payouts`, `schedule-venue-withdrawals`, `pagbank-transfer-webhook`,
   `venue-documents`, `venue-pagbank-balance`, `pagbank-signup`,
   `pagbank-signup-probe`. `venue-pagbank-balance` não lê mais
   `GET /accounts/balance`: devolve o saldo calculado pelas reservas.
5. Deploy web do Parceiro e do Admin (reais e demos).
6. O dono conecta a conta pelo Parceiro (Saques > Entrar com PagBank). Conferir
   a tela e rodar o roteiro abaixo.

**A migration vem antes das functions**: as functions novas chamam RPCs que a
migration cria (`connect_venue_pagbank`, `disconnect_venue_pagbank`,
`venue_pagbank_binding`), e a trava de reserva também mora nela. A desativação antes da migration: a casa fica sem conta e sem token, e a
migration não encontra nada para recusar.

## Roteiro: reserva simulada (sem cobrança real)

Local, sem tocar produção:

1. `bash supabase/tests/run_local.sh` (com `DATABASE_URL`). O teste
   `tests/pagbank_conta_unica.sql` conecta, mostra a conta nos dois logins,
   recusa a segunda, desconecta, conecta outra e confere que
   `venue_payout_wallet` (a conta do repasse) é a nova.
2. `deno test --allow-read supabase/functions`. O teste "reserva simulada"
   monta o split de R$ 100,00 e mostra o recebedor "Repasse da casa" na conta
   da casa, nunca na antiga.

Demo ou sandbox, com conta de teste:

1. Na demo (ou no projeto `escapematch-sandbox`), com a casa de teste
   desconectada, tente reservar: a cobrança é recusada ("A casa ainda não tem
   subconta PagBank").
2. Conecte a conta de teste da casa. Abra o Parceiro por outro aparelho ou
   janela anônima, entre na mesma conta: a mesma conta aparece, sem botão de
   conectar.
3. Tente conectar outra conta: o retorno mostra a mensagem do 409.
4. Faça a reserva de teste (conta PagBank sandbox, nada real). Confira em
   `payment_charges.wallet_id` e no corpo do split enviado ao sandbox que o
   recebedor da casa é a conta conectada no passo 2.

## Conta compartilhada entre cidades (migration 20261127190000)

- A cidade que conectou pelo PagBank guarda o token. Na outra cidade, o dono
  toca **Usar a conta de <cidade>** (RPCs `my_pagbank_share_sources` e
  `share_venue_pagbank_account`, que conferem o dono das duas). A outra cidade
  grava a mesma `pagbank_account_id` e aponta para a origem em
  `pagbank_token_venue_id`. O token não é copiado: ler e renovar passam pela
  origem (`private.venue_pagbank_token_venue`), então uma renovação vale para
  as duas.
- Split, custódia, repasse e livro-caixa continuam **por cidade**: cada
  cobrança usa a `pagbank_account_id` da cidade e o saldo interno é da cidade.
- Desconectar a cidade que usa a conta da outra só solta a ligação e **não
  revoga** o token no PagBank (`shouldRevokeAfterDisconnect`). A origem não
  desconecta enquanto outra cidade usa a conta (409
  `pagbank_account_shared`): solte as outras antes.
- Conectar um login PagBank próprio numa cidade que usava a conta da outra
  limpa o ponteiro e passa a guardar o token dela.
- Nota fiscal (decisão do Nícolas, 27/11): **a nota sai pelo CNPJ da conta
  PagBank que recebe**. `issue_invoices` usa os dados (`venues` e
  `venue_fiscal`) da cidade dona da conta (`fiscalVenueIdOf`); a nota continua
  registrada na cidade que vendeu. `configure-venue-fiscal` recusa (409) a
  cidade que usa a conta de outra: a nota é configurada na cidade dona da
  conta.
- Saque (decisão do Nícolas): qualquer cidade da casa saca do saldo da conta.
  Saldo, repasse e saque leem o token pela cidade dona da conta.

## Conta de recebimento única por casa (migration 20261127200000)

Esclarecimento do Nícolas (27/11): "uma mesma casa pode ter vários CNPJs
diferentes pra cada cidade ou optar por um CNPJ abrangendo tudo; a conta pra
saque é única e fica por conta da casa escolher".

- A casa (o dono) conecta **uma** conta PagBank em qualquer cidade. Ao
  conectar, todas as cidades dela sem conta passam a receber por essa conta
  (`private.link_house_cities`). Cidade nova já nasce ligada (gatilho
  `venues_link_house_account`).
- Conectar outra conta numa cidade da casa é recusado (409
  `pagbank_account_exists`). Conectar a mesma conta por outra cidade renova o
  token na cidade que guarda a conta.
- Trocar a conta da casa: desconectar a cidade que guarda o token desconecta
  todas as cidades (trava se houver dinheiro a caminho em qualquer uma) e
  revoga o token. Depois, conectar a nova conta liga todas de novo.
- Entre donos diferentes, continua recusado.
- Admin (com MFA): `admin_share_venue_pagbank_account`,
  `admin_reactivate_unit` e `admin_venue_units`, com auditoria.

## Onde a conexão de cada casa fica

Nada no aparelho. O servidor guarda:

| O quê | Onde |
| --- | --- |
| Conta ligada | `public.venues.pagbank_account_id` (id `ACCO_...`). Vazio = desconectada. |
| Cidade que guarda o token | `public.venues.pagbank_token_venue_id`. Nulo na cidade dona do token; nas outras, aponta para ela. |
| Token cifrado | `public.venue_pagbank_tokens`: `venue_id`, `access_token`, `refresh_token`, `access_expires_at`, `account_id`. RLS ligada, sem policy, e `revoke all` para `anon` e `authenticated`. Só `service_role` lê, via `read_venue_pagbank_tokens`. |
| State do OAuth ainda não usado | `public.pagbank_connect_states` (`used_at` nulo). |
| Leitura da tela | RPC `venue_pagbank_account_view` (final da conta, nunca o token). |
| Desconectar | Edge Function `pagbank-disconnect` → RPC `disconnect_venue_pagbank`. Apaga o token da cidade dona, zera `pagbank_account_id` (e o das cidades que apontavam para ela), apaga states não usados e grava `admin_audit_log` só com os 4 últimos caracteres. Em seguida chama `POST /oauth2/revoke` no PagBank. Se a revogação falhar, a casa já está desconectada e a função só registra um aviso, sem token. |

Conectar de novo é o OAuth (`provision-venue-wallet` → `connect_venue_pagbank`). Não existe SQL que devolva o token apagado.

## Desconectar a Ninja (não executar)

Casa: `venues.id = 8e6cbbc4-ff74-4976-85b0-c684e7eb528f`, nome `Ninja Escape Room`.

O caminho que também revoga no PagBank, depois do deploy de `pagbank-disconnect`, é o dono (ou o Admin com MFA) chamar a função com `{ "venue_id": "8e6cbbc4-ff74-4976-85b0-c684e7eb528f" }`. Isso não foi executado daqui.

SQL equivalente, só desta casa, para conferir sem gravar. Roda como dono do banco (o papel que já executa os scripts em `supabase/ops`): `private.venue_pagbank_in_flight` não é concedida a `service_role`. O `rollback` no fim desfaz tudo. Trocar por `commit` grava: o token some e a volta é conectar de novo no Parceiro, não um update. Este SQL não chama o PagBank, então não revoga o token lá (a função `pagbank-disconnect` revoga). Não seleciona token nem a conta inteira. Não apaga casa, cobrança nem auditoria. O script antigo `supabase/ops/20261126_desativar_pagbank_ninja.sql` não solta cidades que apontam para a Ninja (`pagbank_token_venue_id`); o bloco abaixo segue o RPC atual.

```sql
begin;

do $$
declare
  v_venue constant uuid := '8e6cbbc4-ff74-4976-85b0-c684e7eb528f';
  v_name text;
  v_owner uuid;
  v_account text;
  v_pointer uuid;
  v_busy integer;
  v_city uuid;
begin
  select v.name, v.owner_id, v.pagbank_account_id, v.pagbank_token_venue_id
    into v_name, v_owner, v_account, v_pointer
  from public.venues v
  where v.id = v_venue
  for update;
  if not found or v_name is distinct from 'Ninja Escape Room' then
    raise exception 'a casa não é a Ninja Escape Room; nada foi feito';
  end if;
  if v_account is null or pg_catalog.btrim(v_account) = '' then
    raise exception 'a Ninja já está sem conta; nada foi feito';
  end if;
  v_busy := private.venue_pagbank_in_flight(v_venue);
  if v_busy > 0 then
    raise exception 'há % item(ns) a caminho; nada foi feito', v_busy;
  end if;

  if v_pointer is not null then
    update public.venues
    set pagbank_account_id = null, pagbank_token_venue_id = null
    where id = v_venue;
  else
    for v_city in
      select o.id from public.venues o
      where o.pagbank_token_venue_id = v_venue
      order by o.id
      for update
    loop
      v_busy := private.venue_pagbank_in_flight(v_city);
      if v_busy > 0 then
        raise exception 'há % item(ns) a caminho em outra cidade; nada foi feito', v_busy;
      end if;
    end loop;
    update public.venues
    set pagbank_account_id = null, pagbank_token_venue_id = null
    where pagbank_token_venue_id = v_venue;
    delete from public.venue_pagbank_tokens where venue_id = v_venue;
    delete from public.pagbank_connect_states
    where venue_id = v_venue and used_at is null;
    update public.venues set pagbank_account_id = null where id = v_venue;
  end if;

  insert into public.admin_audit_log (
    actor_id, action, target_table, target_id, before_state, after_state
  ) values (
    v_owner, 'disconnect_pagbank', 'venues', v_venue::text,
    pg_catalog.jsonb_build_object('account_last4', right(v_account, 4)),
    pg_catalog.jsonb_build_object('account_last4', null, 'by_admin', false)
  );
end $$;

select
  v.name,
  v.pagbank_account_id is null as sem_conta,
  not exists (
    select 1 from public.venue_pagbank_tokens t where t.venue_id = v.id
  ) as sem_token
from public.venues v
where v.id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and v.name = 'Ninja Escape Room';

rollback;
```
