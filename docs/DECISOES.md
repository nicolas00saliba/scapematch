# Decisões provisórias

## Janela de cancelamento só vale para reserva nova
- **Data:** 2026-12-30
- **Decisão:** a janela vai de 0 a 2880 minutos (48 h). A troca feita pelo dono atualiza as salas e vale só para reservas novas. Grupo já criado, inclusive com pagamento confirmado ou pendente, mantém o `cancel_window_minutes` com que nasceu. A unidade guarda a própria regra depois que entra na casa. Mudar a regra da rede não reescreve unidade que já tem regra; "Usar a janela da rede" copia o valor atual para aquela unidade, também só nas reservas novas. Troca de documento, tipo de empresa ou renda em unidade aprovada devolve a ficha para `pending`, sem desligar a conta PagBank. Unidade ainda não aprovada continua editável. Unidade suspensa ou desativada não edita dados fiscais nem a janela, no Parceiro e nas RPCs. CNPJ e CPF conferem o dígito verificador no Parceiro e nas RPCs de edição e de documento próprio da adoção.
- **Motivo:** o Nícolas decidiu em 30/12/2026 que reserva já feita não muda de regra no meio, e que dado fiscal novo de casa aprovada volta para o Admin.
- **Onde está no código:** `supabase/migrations/20261230201000_network_unit_house_rules.sql`, `apps/parceiro/lib/features/partner/presentation/partner_unit_house_card.dart`.
- **Como trocar depois:** aplicar esta migration depois de `20261230200000_network_unit_house.sql`. Não aplicar neste PR.

## Rede com várias unidades entra como uma casa só
- **Data:** 2026-12-30
- **Decisão:** a rede continua junta pelo `network_key`. Na adoção, o dono escolhe por unidade o CNPJ da matriz ou o CNPJ próprio. CEP, telefone e endereço ficam os da unidade. Sem escolha no pedido, a adoção ainda copia o documento da unidade já reivindicada. Depois, o Parceiro edita esses dados por unidade. A conta PagBank de recebimento continua uma só por casa, e a nota fiscal sai pelo CNPJ da conta que recebe. A janela de cancelamento da rede vale em todas as unidades, com ajuste por unidade. Unidade nova do dono e ficha pré-cadastrada que entra depois herdam a chave e as regras. As proteções do #409 permanecem: dono suspenso, desativado ou pendente não adota; unidade suspensa não é oferecida; o cliente não grava `network_key`.
- **Motivo:** a 60 Minutos reivindicou só a ParkShopping; as outras unidades foram ligadas à mão e o mesmo CNPJ foi copiado, embora cada unidade tenha CNPJ próprio.
- **Onde está no código:** `supabase/migrations/20261230200000_network_unit_house.sql`, `apps/parceiro/lib/features/partner/presentation/partner_network_units_screen.dart`, `apps/parceiro/lib/features/partner/presentation/partner_unit_house_card.dart`.
- **Como trocar depois:** aplicar a migration no remoto antes do app que manda `document_mode` e chama `update_my_unit_fiscal`. Não aplicar neste PR.

## Rede pré-cadastrada junta unidades pelo network_key
- **Data:** 2026-12-29
- **Decisão:** depois da primeira reivindicação, o Parceiro oferece as outras unidades pré-cadastradas da mesma rede. Mesma rede é `venues.network_key` igual. O dono placeholder do catálogo é o mesmo para toda ficha pré-criada, e o nome da unidade não identifica a marca. A 60 Minutos Escape Game recebeu a chave `60-minutos-escape-game`. Unidade já reivindicada, de outra rede ou sem chave não entra. A adoção copia documento, renda e tipo de empresa da unidade já reivindicada e mantém CEP e telefone próprios quando existem.
- **Motivo:** o dono reivindicava só a unidade em que entrou e as outras ficavam soltas.
- **Onde está no código:** `supabase/migrations/20261229190000_network_unit_claim.sql`, `apps/parceiro/lib/features/partner/presentation/partner_network_units_screen.dart`, `apps/admin/lib/admin_network_units.dart`.
- **Como trocar depois:** aplicar a migration no remoto antes do app que chama `list_unclaimed_network_units` e `adopt_network_units`. Não aplicar neste PR.
- **Correção 2026-12-30:** a cópia automática do documento da primeira unidade foi substituída pela escolha por unidade. Sem `document_mode` no pedido, a cópia antiga continua para o caminho já publicado.

## Idade mínima 13 anos, com responsável de 13 a 17
- **Data:** 2026-12-29
- **Decisão:** a conta do jogador é a partir de 13 anos. Abaixo de 13 o cadastro continua recusado. De 13 a 17 o cadastro pede só o nome e o contato do responsável legal e a confirmação de que ele autorizou a conta e está ciente dos pagamentos. Quando a casa exigir, quem tem menos de 18 joga acompanhado do responsável. O filtro de entrada do grupo pode descer até 13. Sem filtro, entra quem tem 13 anos ou mais. A responsável pela conta da casa no PagBank continua com 18 anos ou mais.
- **Motivo:** o Nícolas decidiu em 29/12/2026, para a classificação 13+ da Apple e o público-alvo a partir de 13 no Google Play. O tratamento segue o art. 14 da LGPD: melhor interesse do adolescente e o mínimo de dado do responsável.
- **Onde está no código:** `supabase/migrations/20261229120000_minimum_age_13_guardian.sql`, `lib/features/auth/domain/guardian_consent.dart`, `lib/features/legal/legal_documents.dart`.
- **Como trocar depois:** aplicar a migration antes do app que grava o responsável. Não aplicar neste PR.


## Denúncias ficam para moderação depois da exclusão da conta
- **Data:** 2026-12-28
- **Decisão:** as denúncias feitas pela pessoa que excluiu a conta, e as feitas contra ela, continuam guardadas com o texto, somente para moderação por admin com aal2. A exclusão não apaga nem altera a denúncia e não pode falhar por causa dela. `reporter_id` e `target_id` ficam só como id, sem nome, e-mail ou contato. `delete_my_account`, a função `delete-account` e o pedido em `/excluir-conta` seguem iguais. O ajuste é a tabela `user_reports` não apontar para `auth.users`: a exclusão suave mantém o login; a exclusão dura da linha em `auth.users` não pode ser barrada pela denúncia nem levá-la embora.
- **Motivo:** o Nícolas decidiu em 28/12/2026: "Mantenha as denúncias para moderação mesmo quando a conta for excluída."
- **Onde está no código:** `supabase/migrations/20261228163805_20261228130100_user_reports.sql`, `supabase/tests/user_reports_account_deletion.sql`.
- **Como trocar depois:** aplicar a migration antes do app que chama `report_user`. Não aplicar neste PR. A política de privacidade, a página `/excluir-conta`, `docs/direitos-do-titular.md` e o rascunho da declaração do Google Play já dizem que a denúncia permanece para moderação depois da exclusão. Nada disso foi publicado.

## Release nativo só depois de análise e testes
- **Data:** 2026-12-28
- **Decisão:** `android-aab.yml` e `ios-release.yml` não geram o pacote se `flutter analyze`, `flutter test` ou `deno test --allow-read supabase/functions` falharem. Se o CI e o workflow Edge functions já estiverem verdes no mesmo SHA, o job não repete a suíte. O build de release usa `--obfuscate --split-debug-info`. Os símbolos Dart sobem só para o Sentry, com o `SENTRY_AUTH_TOKEN` que a web já usa. Eles não entram no artefato do GitHub. Sem token, o pacote segue e o envio vira aviso. As conferências de assinatura continuam iguais.
- **Motivo:** um AAB ou IPA de loja não pode sair de um commit que não passou na análise ou nos testes. A ofuscação sem os símbolos no Sentry deixaria o stack ilegível.
- **Onde está no código:** `tool/release_quality_gate.sh`, `tool/sentry_debug_symbols.sh`, os dois workflows de release.
- **Como trocar depois:** disparar o workflow manual. Este PR não dispara release remoto.
- **Correção 2026-12-28:** o gate tratava CI vermelho como ausência de execução e rodava só analyze, flutter test e deno. Agora a execução mais recente de CI e de Edge functions desse SHA precisa ter terminado com sucesso. Falha, cancelamento, execução ainda em andamento ou erro ao consultar o GitHub bloqueiam o pacote. Sem execução, o job roda a suíte completa, inclusive SQL, Parceiro e Admin. O APK de release também passa pelo gate. Sem `SENTRY_AUTH_TOKEN` o envio dos símbolos continua aviso, não bloqueio.

## Sessão no Keystore e no Keychain
- **Data:** 2026-12-28
- **Decisão:** no Android e no iOS a sessão do Supabase e o verificador PKCE ficam no armazenamento seguro (`flutter_secure_storage`: Keystore e Keychain `first_unlock_this_device`, sem sincronizar). Na primeira abertura a sessão que estava em SharedPreferences/UserDefaults migra uma vez e some do armazenamento antigo, sem deslogar. A web continua no `localStorage` padrão. O manifesto de release desliga backup (`allowBackup=false`) e aponta `fullBackupContent` e `dataExtractionRules` que excluem os dados do app.
- **Motivo:** SharedPreferences e UserDefaults entram no backup do aparelho; o refresh token não pode viajar com esse backup.
- **Onde está no código:** `lib/core/supabase/secure_session_storage.dart`, `lib/core/supabase/scape_backend.dart`, `android/app/src/main/AndroidManifest.xml`.
- **Como trocar depois:** publicar o app nativo. Sem migration e sem mudança no projeto remoto.
- **Correção 2026-12-28:** o CI conferia o backup com `flutter build apk --release`. No GitHub Actions isso exige a keystore de release, e o job não recebe esse segredo. O passo agora gera só o manifesto mesclado com `flutter build apk --config-only` e `processReleaseMainManifest`, e continua rodando `tool/check_android_release_backup.sh`. `processReleaseMainManifest` depende de `preReleaseBuild`, e a trava atual do Gradle trata qualquer task terminada em `Release` como assemble. Por isso só esse comando do manifesto roda sem `CI` e `GITHUB_ACTIONS`. `assembleRelease` e `bundleRelease` continuam exigindo a keystore no CI. Nenhum segredo novo entra no job.

## Versão mínima obrigatória no Android e no iOS
- **Data:** 2026-12-28
- **Decisão:** a tabela pública `app_min_versions` guarda o mínimo de Android e de iOS. O app nativo real lê essa linha depois do Supabase iniciar. Abaixo do mínimo aparece a tela “Atualize o app” com o link da loja. Igual ou acima segue. A semente é `1.0.0`, então a versão atual `1.0.0+1` não é bloqueada. A web não entra na trava.
- **Sem conexão:** se já houve uma leitura boa, vale o último mínimo gravado no aparelho. Se nunca leu, o app segue. Assim a primeira abertura e uma queda do backend não trancam todo mundo, e quem já soube de um mínimo obrigatório continua bloqueado offline.
- **Motivo:** depois do lançamento nas lojas precisa existir um jeito de aposentar um binário inseguro sem depender só da loja.
- **Onde está no código:** `supabase/migrations/20261228130200_app_min_versions.sql`, `lib/features/force_update/`.
- **Como trocar depois:** aplicar a migration no remoto antes de subir o mínimo. Não aplicar neste PR. A ficha da App Store ainda não tem URL; o iOS mostra a tela sem botão até `store_url` ser preenchido.
- **Correção 2026-12-28:** o gate lê o cache antes da rede e bloqueia na hora se o mínimo gravado já for maior que a versão instalada. O fetch tem prazo de 5 segundos; timeout conta como falha de rede. Falha ao gravar ou ler o cache não descarta a resposta do servidor nem derruba o app. A tela só abre link `https` válido; URL inválida pede para abrir a loja do aparelho. Ao voltar ao primeiro plano o gate reavalia, sem chamadas concorrentes, e não libera o app no meio da reavaliação se ele já estava bloqueado. A migration e a web não mudam.

## Limites de grupo, equipe, amizade e indicação
- **Data:** 2026-12-28
- **Decisão:** o servidor limita, por conta e por hora, 10 criações de grupo, 10 equipes, 30 pedidos de amizade e 10 códigos de indicação. Vale para todas as versões de `create_group` e `create_group_with_party`. Uma chamada que atravessa outra função conta uma vez. Código de indicação inválido também conta. O app atual pede o status de `request_friend_by_username` e `request_friend_by_invite`: username inexistente, convite inexistente e pessoa bloqueada devolvem o mesmo texto de antes e a tentativa fica na mesma transação. As funções antigas, que devolvem uuid, continuam executáveis por `authenticated`, para o app web e os clientes já instalados. Quem passa do limite vê a frase em português pedindo para tentar mais tarde. As mensagens de erro do pedido de amizade no app atual também saem em português. Usuário inexistente e pessoa bloqueada usam a mesma frase.
- **Motivo:** a revisão de lançamento não achou teto nesses pedidos. A revisão de segurança pediu para a falha de amizade contar na mesma transação, sem instalar extensão. Fechar a função antiga fica para depois que o app web e os clientes estiverem atualizados, num PR separado. Nenhuma migration deste PR foi aplicada em produção.
- **Onde está no código:** `supabase/migrations/20261228144639_20261228130300_player_action_rate_limits.sql`, `supabase/migrations/20261228144651_20261228162000_friend_request_status.sql` e `lib/features/social/data/supabase_social_repository.dart`.
- **Como trocar depois:** aplicar a migration no remoto. Não aplicar neste PR. A revogação das funções antigas não entra neste PR.

## Filtros de entrada do grupo
- **Data:** 2026-12-27
- **Decisão:** o organizador pode limitar quem entra por faixa de idade (nunca abaixo de 18), gênero, experiência com escape room, idioma e preferência de jogo. Sem filtro, o grupo continua aberto, inclusive os grupos que já existiam. A idade sai de `profiles.birth_date`. Gênero e preferências são opcionais e só a própria conta lê. A trava é o insert em `group_members` e `waitlist`, antes de qualquer cobrança. Quem procura grupo filtra a lista pelos mesmos critérios e pode limpar. `bot_readonly` não lê as colunas novas do perfil.
- **Motivo:** o fundador pediu para escolher quem entra no grupo e para achar grupos com o filtro definido.
- **Onde está no código:** `supabase/migrations/20261227160000_group_entry_filters.sql`, `lib/features/groups/domain/entry_filters.dart`.
- **Como trocar depois:** aplicar a migration antes do app que grava os filtros. Não aplicar neste PR.


## Fotos oficiais da Synapse
- **Data:** 2026-12-20
- **Decisão:** a capa da Synapse passa a ser a foto real da recepção, recortada em 16:9 no mesmo `assets/images/venues/synapse-cover.jpg`, com o letreiro SYNAPSE inteiro. As seis salas usam os banners oficiais 1114×800. Gama Lab, M4tr1x e Teerrifier trocam o arquivo no caminho que o banco já lê. Box Relíquias do Infinito, Experimento e Sequestro ganham arquivo novo. A moldura mostra o banner inteiro (`BoxFit.contain` sobre preto), porque o letreiro fica na borda e o `cover` cortaria o nome no card, na capa larga e no detalhe do grupo. Um `*-wide.jpg` no padrão do Acerto ainda seria cortado nessas molduras. As verticais atuais ficam: o banner horizontal não vira faixa 9:16 sem cortar letreiro, reduzir a arte ou abrir barra.
- **Motivo:** o Edson mandou a recepção original e os banners das salas. Três salas ainda mostravam o logo da casa.
- **Onde está no código:** `assets/images/venues/synapse-cover.jpg`, `assets/demo/parceiros/synapse/`, `room_banner.dart`, `scape_photo.dart`, `sample_data.dart`.
- **Como trocar depois:** publicar o app. No banco, só Box, Experimento e Sequestro mudam de caminho. O SQL está em `supabase/ops/20261220_synapse_fotos_oficiais.sql` e não foi aplicado.

## Capas de sala: vertical no card, horizontal na moldura
- **Data:** 2026-12-20
- **Decisão:** o card de grupo continua lendo `rooms.vertical_image_path`. Billy e Andy passam a usar as artes 720×1280 com o logo original da Minos, nos mesmos arquivos. A moldura horizontal (card da sala, detalhe do grupo, página da sala) usa a foto de `room_photos`. Billy e Andy recebem capas 1920×1080 no mesmo caminho. Acerto de Contas e Operação Rússia ganham capa de celular e, ao lado, `*-wide.jpg` para o desktop, sem coluna nova. Na web, `CappedAssetImage` deixa de pedir tamanho alvo: foto mais larga que 1080 px caía no placeholder.
- **Motivo:** o pôster vertical na moldura larga cortava letreiro. Operação Rússia apontava para o logo da casa. Acerto já tinha `assets/demo/parceiros/puzzle/acerto.jpg` no banco e no bundle.
- **Onde está no código:** `assets/demo/parceiros/`, `room_labels.dart`, `capped_decode.dart`, `sample_data.dart`.
- **Como trocar depois:** Operação Rússia no app real ainda lê `room_photos.storage_path = assets/demo/parceiros/puzzle/logo.png`. Depois do merge, gravar `assets/demo/parceiros/puzzle/operacao-russia.jpg`. Sem migration e sem escrita neste PR.

## Capa própria da casa parceira
- **Data:** 2026-12-19
- **Decisão:** cada casa tem `venues.cover_image_path`. O perfil e o cartão sem logo mostram essa capa (asset local ou URL assinada do bucket privado `venue-covers`, caminho `<id>/cover.jpg`). Sem capa, entra a capa institucional: fundo da marca e a logo da casa. Foto de sala nunca vira capa de casa. As 8 parceiras atuais recebem as artes 16:9 aprovadas. No desktop o banner fica ~2,2:1 para o logo da arte não ser cortado; no celular a altura segue 200. O Parceiro ganha a aba Casa com envio, troca, remoção e prévia. Parceiro não-admin só grava nulo, mantém a capa atual ou usa `<id>/cover.jpg`; asset local fica com o admin. A adoção preserva a capa da ficha original.
- **Motivo:** sem a coluna, o perfil caía na primeira foto de sala (a Minos aparecia com o pôster de outra sala) e o banner ~4:1 cortava o topo dos logos.
- **Onde está no código:** `supabase/migrations/20261219234237_20261219223000_venue_covers.sql`, `house_listing.dart`, `house_cover.dart`, `house_profile_screen.dart`, `partner_venue_cover_card.dart`.
- **Como trocar depois:** aplicar a migration no remoto antes do app que lê `cover_image_path`. Sem a coluna, a casa abre na capa institucional.

## O saldo da casa sai das reservas, não da PagBank

- **Data:** 2026-12-08
- **Decisão:** a PagBank não tem API de saldo. `GET /accounts/balance` e a página antiga de Balance estão descontinuados. Com o token Connect, essa rota e `GET /accounts/{id}` respondem 403; `GET /orders/{id}` responde 200. O app para de consultar saldo. O número da casa é o do livro e da custódia que já existem: vendido (crédito menos débito de `house_net`, `house_refund`, `commission` e `commission_refund`), a liberar depois da sessão (a parte da casa das cobranças que `custody_release_due` aceitaria, sem olhar o relógio) e já liberado para a casa (a parte da casa das cobranças com `custody_released_at`). Não subtrai saque nem taxa PagBank. Não é o saldo do app PagBank. O alerta diário da conta PJ compara a comissão já liberada da custódia (`account = platform`, `commission` e `commission_refund`, `custody_released_at` preenchido) com `low_balance_alert_cents`. Comissão liberada zero fica abaixo de R$ 1.000 e o alerta sai até esse valor acumular. Se a função ainda não existir no banco, o cron não alerta e a tela esconde "a liberar" e "já liberado". `PAGBANK_CAC_TRANSFERS` continua desligada; com ela ligada, saldo desconhecido não envia transferência. O saque pelo app continua desligado e não lê saldo para inventar um valor.
- **Onde está no código:** `supabase/migrations/20261208144247_reservation_balance.sql`, `public.venue_reservation_balance`, `public.platform_released_commission_cents`, `private.charge_awaits_session_release`, a tela Saldo da casa no Parceiro, `ledger-reconcile` e `venue-pagbank-balance`.
- **Como trocar depois:** aplicar a migration no remoto e publicar `ledger-reconcile` e `venue-pagbank-balance`. Publicar o app Parceiro. Não publicar as outras funções só por esta troca. O app antigo, até a publicação, ainda chama a função e mostra o aviso antigo. Não há tela no Admin para o limite.

## A custódia sai depois que a sessão começa

- **Data:** 2026-11-25
- **Decisão:** a captura do cartão e a confirmação do grupo (mínimo de jogadores) continuam no mesmo ponto. O dinheiro da casa e da EscapeMatch só sai da custódia HELD quando `now()` alcança o `starts_at` da sessão. Se o grupo aponta para `room_sessions`, vale o horário da sessão; sem horário na sessão, vale `groups.starts_at`. Grupo cancelado, sessão cancelada ou cobrança com estorno pedido não liberam, mesmo depois do horário. O cron `reconcile-payments` (5 minutos) e o `settle-charges` repetem a liberação, no máximo 8 falhas. O botão do Admin que zera essas tentativas (`admin_reopen_custody`) continua olhando `groups.starts_at`; a liberação automática usa o relógio da sessão. Uma tentativa antes do horário não conta. A PagBank, sem `release.scheduled`, libera sozinha em 90 dias: o estorno de uma sessão cancelada precisa concluir na PagBank antes disso. O estorno parcial (valor pago menos a taxa PagBank, no Pix e no cartão capturado; autorização não capturada cancelada por inteiro) e o bloqueio de reembolso nas 2 horas anteriores ao início não mudam. O saldo disponível da conta PJ é lido uma vez por dia no `ledger-reconcile` (08:30 em Brasília) com o mesmo `GET /accounts/balance`, sempre em reais decimais. Abaixo de `platform_settings.low_balance_alert_cents` (padrão 100000 centavos), inclusive saldo negativo, sai o alerta `pagbank-balance` / `low_balance`. No limite, não. Grupo que bateu o mínimo até o `closes_at` sem gravar `confirmed_at` conta como confirmado na liberação e não é cancelado pelo prazo. Sem essa prova de `joined_at`, o cron não libera e alerta `pagbank-custody` / `unconfirmed_held`. Não há tela no Admin para esse número. `PAGBANK_CAC_TRANSFERS` continua desligada.
- **Onde está no código:** `supabase/migrations/20261125201906_custody_after_session.sql`, `supabase/functions/_shared/custody_release.ts`, `supabase/functions/_shared/pj_balance.ts`, `supabase/functions/_shared/ledger_reconcile.ts`.
- **Como trocar depois:** a migration foi aplicada no remoto em 25/11/2026 como `20261125201906` e as funções de pagamento foram republicadas do commit do #194. O limite do alerta muda direto em `platform_settings.low_balance_alert_cents`. Não ligar `PAGBANK_CAC_TRANSFERS` por causa desta decisão.

## Eliminação total do Asaas em 25/11/2026

- **Data:** 2026-11-25
- **Decisão:** o Nícolas confirmou eliminar o Asaas por completo. O pagamento fica só na PagBank. A migration `20261125200103_eliminar_provedor_antigo.sql` aponta funções, índices e travas para as colunas `pagbank_*`, renomeia o cliente do cartão salvo para `provider_customer_id`, apaga tabelas, funções e colunas espelho, e troca o item do Vault que cifra o token do Connect. Cartão salvo ainda ativo cujo customer não é o `pagbank_customer_id` do dono, ou cujo token não é PagBank (`CARD_` ou `tok_`), ganha `deactivated_at` e a linha permanece, para o app pedir o recadastro. O valor do segredo é copiado dentro do banco. Não há recifra. Cobrança já gravada com `provider` antigo permanece como registro contábil.
- **Onde está no código:** `supabase/migrations/20261125200103_eliminar_provedor_antigo.sql`. O guia `tool/check_site.py` continua recusando a palavra no site. As migrations anteriores não são reescritas.
- **Como trocar depois:** esta migration não foi aplicada no remoto e nenhuma função foi publicada por causa dela. Na main ela vem depois de `20261125182808_admin_operations`, `20261125182816_admin_money`, `20261125182826_admin_people` e `20261125182833_admin_reports`. `admin_payments_board` fica com o corpo do painel de pagamentos e lê só `pagbank_transfer_id`. `admin_merge_venues` deixa de consultar as tabelas apagadas. A Edge Function deste repositório já grava as colunas PagBank e não precisa ser republicada só por esta troca. Se o painel tiver uma função mais antiga que ainda seleciona coluna removida, publicar a versão do repositório antes de aplicar a migration.

## Auditoria de recompensas em 25/11/2026

- **Data:** 2026-11-25
- **Decisão:** o indicador (jogador ou casa que indica jogador) e o cashback recebem a taxa cheia. O que não cabe na comissão fica em `platform_cac_transfers.assumed_cents`, sem transferência enquanto `PAGBANK_CAC_TRANSFERS` estiver desligada. A casa da reserva fica com a parte exata: o que o caixa não cobre entra em `free_slot_topup_cents` e no `amount_cents` do CAC. Casa que indica casa (5%) só deixa de ganhar na reserva cujo desconto aplicado é o de 20% com código. O de 10% paga. Pontos cobrem até 100% do que o jogador pagaria depois do desconto, sem mínimo. O teto configurável `redeem_max_bps` continua valendo e já está em 10000. A flag `backed_full_slot_enabled` permanece desligada; o caminho desligado é que abre esse teto. Fraude continua no teto antigo da comissão. Com a flag ligada, pontos sem lastro continuam no teto da comissão. Bronze é 0% com zero indicados ativos, 1% do 1º ao 4º, 2,5% do 5º ao 7º e 5% a partir do 8º. Cartão é no máximo 3x sem juros. 4x ou mais é recusado.
- **Onde está no código:** `supabase/migrations/20261125120937_reward_audit_20261125.sql`, `private.book_platform_cac`, `private.subsidy_quote`, `private.quote_redemption`, `public.settle_points_covered_charge`, `public.player_payable_cents`, `supabase/functions/create-charge` e `supabase/functions/_shared/pagbank_rules.ts`. O timestamp 20261125120000 ficou com o PR #181.
- **Como trocar depois:** a migration não foi aplicada no remoto e nenhuma função foi publicada. Não ligar `backed_full_slot_enabled` nem `PAGBANK_CAC_TRANSFERS` por causa desta decisão. O PR #179 continua separado: ele só troca a taxa exibida no Admin para `referrer_c2c_bps`.

## A primeira sessão é 20% com código e 10% sem

- **Data:** 2026-11-24
- **Decisão:** quem entrou com código de jogador ou de casa ganha 20% na primeira sessão. Quem se cadastrou sem código ganha 10%. Os dois ficam em `referral_program_settings` (`first_booking_discount_bps` 2000 e `organic_first_booking_discount_bps` 1000) e o Admin grava os dois por `admin_save_reward_settings`. `public.reward_rules_public()` devolve os dois e mantém `first_booking_discount_bps`. O cálculo lê o snapshot do cadastro (`profiles.signup_referred`, gravado quando o código entra). A cotação, o `create-charge` e o CAC usam o centavo dessa conta. O desconto continua podendo passar da comissão. A casa recebe o valor cheio.
- **Onde está no código:** `supabase/migrations/20261124230000_first_session_discount.sql`, o formulário de regras do Admin, o cadastro do jogador, o cadastro da casa no Parceiro e o código que cada um compartilha.
- **Como trocar depois:** a migration não foi aplicada no remoto e nenhuma função foi publicada. O site e os termos estáticos repetem 20% e 10% em texto fixo.

## A regra vigente chega no app sem versão nova

- **Data:** 2026-11-24
- **Decisão:** o Admin continua gravando em `referral_program_settings` por `admin_save_reward_settings`. O app lê `public.reward_rules_public()`, que devolve só taxa, limiar, valor do ponto, desconto da primeira reserva, teto de resgate e a faixa de cashback, mais `updated_at` como versão. Não devolve a distribuição do sorteio nem trava de antifraude. O jogador e o Parceiro carregam isso ao abrir, a cada 15 minutos e ao voltar ao primeiro plano. Sem rede, usam o último cache. O padrão do código só entra se nunca houve cache. A prévia e os textos de percentual usam esses números. A próxima cobrança lê a tabela na hora de calcular desconto, pontos e split. Um pedido que já virou Order no PagBank fica com o valor, o `split_percent` e o `house_fixed_cents` gravados na cobrança: com `provider_ref` preenchido o banco não recalcula o fixo da casa. Mudar a regra não chama o PagBank e não pede reconfiguração da conta. O PagBank não guarda a taxa de indicação. O lançamento de pontos de uma cobrança que ainda não foi paga continua na confirmação, com a tabela daquele momento. Não existe coluna `max_installments_interest_free`; as parcelas sem juros seguem a constante do checkout.
- **Onde está no código:** `supabase/migrations/20261124210000_reward_rules_public.sql`, `packages/dominio/lib/src/public_reward_rules.dart`, a tela de pontos e a folha de pagamento do jogador, e o texto de cashback do Parceiro.
- **Como trocar depois:** a migration não foi aplicada no remoto e nenhuma função foi publicada. O site em `apps/site/src/data/programas.ts` e os termos estáticos em `lib/features/legal/legal_documents.dart` continuam com percentuais fixos.

## Regras de pontos e indicação em 24/11/2026

- **Data:** 2026-11-24
- **Decisão:** a seção de 25/11 substitui o teto da comissão, o corte do resgate acima dela e a grade de 4x a 12x. O restante desta seção continua valendo. Horário vazio não dobra cashback nem indicação. Jogador que indica jogador ganha 1% desde o primeiro indicado ativo, 2,5% a partir de 5 e 5% a partir de 8. Sem indicado ativo, a taxa é zero. Ativo continua sendo atribuição `active` com cobrança paga do sujeito dentro de `tier_active_days` (90). Jogador que indica casa e casa que indica jogador ficam em 5%, sem nível. Casa que indica casa continua em 5%. 100 pontos = R$ 1. Não há mínimo de 1.000 pontos nem teto de 30%. A flag `backed_full_slot_enabled` continua desligada, como em produção; ligar a vaga inteira em pontos é uma decisão separada. O desconto de 20% da primeira reserva permanece mesmo quando passa da comissão. Quando desconto, pontos e indicações passam da comissão, a casa fica com o valor cheio e a conta PagBank da EscapeMatch cobre o que o split não alcança. Esse complemento não vira crédito em `free_slot_topups`. A execução da transferência fica desligada até `PAGBANK_CAC_TRANSFERS=on`.
- **Onde está no código:** migrations `20261124195000_reward_rules_20261124.sql` e `20261124200000_platform_cac.sql`, `private.book_platform_cac`, `supabase/functions/_shared/platform_cac.ts`, o painel de pagamentos do Admin e o seletor de pagamento do app.
- **Como trocar depois:** as migrations não foram aplicadas no remoto e nenhuma função foi publicada. Sem a carteira `PAGBANK_POINTS_RESERVE_ACCOUNT_ID`, o resgate acima da comissão é cortado. A vaga inteira em pontos só passa a valer se o Nícolas ligar `backed_full_slot_enabled`. A transferência P2P só sai depois do certificado, da liberação comercial e de `PAGBANK_CAC_TRANSFERS=on`.

## A nota fiscal nasce desligada em produção

- **Data:** 2026-11-13
- **Decisão:** sem certificado A1 a NFS-e da comissão falha em produção. A emissão fica desligada até a variável `FISCAL_INVOICE_EMISSION` valer `on`. Qualquer outro valor, inclusive vazio, desliga. Desligada, a cobrança não chama `/v3/invoices`. A nota que seria enviada fica `scheduled`, sem `provider_invoice_id`, para sair quando a chave ligar. Com a chave ligada, só quem ganha o update condicional para `processing` (ainda `scheduled` e sem id) chama o PagBank. Falha volta para `error` com `sem_certificado` ou `pagbank_unavailable`. Esses dois motivos podem ser reprocessados, no máximo 5 vezes. `processing` parado há mais de 15 minutos procura a nota por `externalReference` antes de criar outra. Uma falha na emissão não desfaz a cobrança. O sandbox continua gravando `simulated`.
- **Onde está no código:** `supabase/functions/_shared/issue_invoices.ts`, chamado por `pagbank-webhook` e `settle-charges`. `retryFailedInvoices` varre as notas em `error`.
- **Como trocar depois:** a migration `20261113181000_fiscal_invoice_retry.sql` não foi aplicada no remoto. Depois do certificado A1, o Nícolas aplica essa migration, grava `FISCAL_INVOICE_EMISSION=on` e publica as funções. Rodar de novo o settle emite as `scheduled` e tenta de novo as `error` transitórias.

## A reserva de pontos vale na API oficial

- **Data:** 2026-11-13
- **Decisão:** o lastro da indicação e o pagamento da vaga grátis deixam de existir só no sandbox. O split e a transferência usam a mesma conta, no sandbox ou em `https://api.pagseguro.com`. Outra URL não chama a rede. O valor do jogador não muda: a linha é o centavo que o banco já calculou, em `fixedValue`, e só entra se esse valor cabe no líquido. O claim grava a linha `pending` antes de qualquer chamada ao PagBank. A listagem `GET /v3/transfers` não filtra por `externalReference` (só `dateCreated`, `transferDate` e `type`), então a busca usa `dateCreated[ge]` a partir do dia dessa linha, percorre `offset`/`hasMore` e compara a referência no código. Status `AWAITING_CRITICAL_ACTION_AUTHORIZATION` ou `authorized: false` não liquida a reserva: a linha fica `awaiting_authorization`, com o id gravado, e o log avisa. Sem a carteira `PAGBANK_POINTS_RESERVE_ACCOUNT_ID` ou sem a chave, nada é enviado.
- **Onde está no código:** `supabase/functions/_shared/points_reserve.ts` e `create-charge`.
- **Como trocar depois:** as funções não foram publicadas por esta mudança. Produção precisa da subconta Reserva de pontos, da carteira e da chave no painel. Sem isso o split não entra e a cobrança segue como hoje.

## Documentos da subconta seguem o link do PagBank

- **Data:** 2026-11-13
- **Decisão:** o saque da casa espera a aprovação cadastral. A tela de saque do Parceiro consulta `GET /v3/myAccount/documents` e `GET /v3/myAccount/status` pela Edge Function `venue-documents`, com a chave da subconta. O PagBank devolve `onboardingUrl` (em geral `https://cadastro.io/...`) quando o envio é no site dele. Esse link é o caminho: a documentação diz que `POST /v3/myAccount/documents/{id}` é recusado se o grupo tem `onboardingUrl`. O app abre o link e não guarda o arquivo. Só o grupo sem link aceita upload (PDF, JPG ou PNG), direto para o PagBank, depois de reautenticar. O saque fica desligado enquanto `documentation` ou `general` não estão `APPROVED`. Uma consulta nos primeiros 15 segundos depois de criar a subconta pode listar documento que ainda não é obrigatório; a tela pede para atualizar.
- **Onde está no código:** `supabase/functions/venue-documents`, `supabase/functions/_shared/venue_documents.ts`, `apps/parceiro` na tela de saque.
- **Como trocar depois:** esta função não foi publicada. O Nícolas publica `venue-documents` junto com o app, sem migration. A chave da subconta continua só em `venue_provider_keys`.

## O host escolhe o mínimo e o máximo

- **Data:** 2026-11-10
- **Decisão:** o grupo deixa de ter um alvo exato Z. Na criação o host escolhe um mínimo e um máximo, os dois dentro da faixa da sala, com mínimo menor ou igual ao máximo. Os dois podem ser iguais. Ao atingir o mínimo o jogo confirma: a cobrança que antes acontecia ao lotar passa a acontecer aqui, com a mesma Pix, cartão, pré-autorização, reserva do horário e prazo. O grupo continua aberto até o máximo. Quem entra depois paga a própria parte na hora. O preço é por pessoa: quem já pagou não recebe reembolso nem reajuste. No máximo o grupo lota e a lista de espera vale a partir daí. Se o prazo vence sem o mínimo, o grupo não confirma: cancela, estorna e libera a pré-autorização. Não há mais “fechar com menos gente”.
- **Migração:** grupos que já existiam tinham o alvo Z em `total_spots` e o mínimo da sala em `minimum_spots`. A opção segura é `minimum_spots = total_spots`. O grupo continua confirmando e lotando no mesmo número, sem abrir vaga nova e sem capturar antes. `confirmed_at` recebe `closed_at` quando o grupo já estava fechado. Efeito colateral: o prazo desses grupos passa a exigir Z, não só o mínimo da sala. Quem estava entre o mínimo da sala e Z−1 e perder o prazo é liberado, em vez de seguir aberto para um fechamento manual.
- **Onde está no código:** `groups.confirmed_at`, `private.mark_group_bounds`, `create_group` / `edit_group` com `p_minimum_spots`, `supabase/functions/_shared/group_band.ts`. O app mostra “N jogadores · mín. A · máx. B” e os status “Faltam K para confirmar”, “Confirmado — ainda cabem K” e “Lotado”.
- **Prazo:** `join_group` e `join_group_with_party` recusam com “O prazo deste grupo acabou” quando `closes_at` já passou e `confirmed_at` ainda é nulo. Grupo já confirmado continua aceitando gente até o máximo, mesmo depois desse prazo. `expire_unconfirmed_groups` marca esses grupos como cancelados (`O grupo não confirmou a tempo`). O cron de reconcile e a varredura de `settle-charges` chamam essa função e então liberam as cobranças. O mínimo não confirma um grupo com prazo vencido.
- **Como trocar depois:** esta migração (`20261110180000_group_player_band.sql`) não foi aplicada no projeto remoto. As funções `settle-charges`, `reconcile-payments`, `create-charge` e `pagbank-webhook` precisam ser publicadas junto com ela. O helper de nota em `_shared/issue_invoices.ts` vai junto, porque a nota também espera a confirmação. Sem isso o banco confirma e o servidor ainda espera o grupo lotar para capturar.

## Scape Points saem da comissão, 1 ponto = R$ 0,01

- **Data:** 2026-11-08
- **Decisão:** o Modelo 2 vira lançamento automático quando a cobrança fica paga. C2C e C2B creditam Scape Points. B2C e B2B creditam a casa, marcados como pendentes, sem abater o repasse. As taxas moram em `referral_program_settings` (250, 250, 250 e 500 basis points; janela de 365 dias; carência de 30 dias). O B2B de 5% vale em toda reserva da casa indicada no ano, menos na que recebeu o desconto de 20% da primeira reserva. Não há teto mensal de indicados. Em toda reserva paga o jogador ganha cashback de 1% (`cashback_bps`, padrão 100) da parte que pagou, em Scape Points, com a mesma carência de 30 dias e o mesmo estorno. O cashback vale com ou sem indicação e também sai da comissão. A recompensa é lançada no pagamento confirmado, sem esperar a sessão ser jogada. 1 ponto vale 1 centavo e não vence. Não há saque. A soma das recompensas não passa da comissão que sobrou depois de um abatimento. O líquido da casa no livro não muda.
- **Abatimento:** o jogador pode usar o saldo disponível na própria parte. O PagBank continua no percentual. Com pontos, o valor cobrado cai e o percentual da casa sobe (4 casas, arredondado para cima) para o líquido cheio caber no valor menor. O percentual do PagBank incide sobre o líquido depois da taxa do PagBank, então a casa pode receber alguns centavos a menos; a diferença fica com a EscapeMatch. Não usamos `fixedValue`: quando o abatimento come a comissão inteira, um valor fixo igual ao líquido pode passar do `netValue` e a cobrança é recusada. O desconto de 20% sai na primeira reserva paga de quem se cadastrou com código (C2C ou B2C) e na primeira ida à casa 2 de um cliente que já pagou na casa 1. É um desconto por conta. Ele abaixa só a parte do jogador; a casa fica com o líquido cheio. O crédito B2C/B2B fica 30 dias pendente e, depois, entra no split das próximas cobranças da casa, também tirado da comissão. Não há transferência PagBank separada: o repasse acompanha um pagamento real, sem depender do saldo da plataforma. Um crédito maior do que a comissão da cobrança espera a próxima.
- **Indicação:** um código de 8 caracteres por jogador e por casa, gravado no cadastro (`referral_code` no metadado, ou nas primeiras 24 horas). `partner_invites` continua sendo o convite da casa, não a indicação. `venues.referred_by` recebe a casa indicadora no B2B. Jogador que indicou casa fica só em `referral_attributions`, porque `referred_by` aponta para outra casa.
- **Antifraude:** CPF igual, telefone igual (quando os dois existem) ou o mesmo token de cartão entre indicador e indicado bloqueia a atribuição. Dono ou sócio não indica a própria casa. Pagamento por terceiro libera recompensa e desconto: o CPF de quem pagou não precisa ser o da conta. Três travas novas, na mesma configuração: se o pagador é o próprio indicador, aquela indicação não sai (`payer_is_referrer`); um pagador premia no máximo 3 contas indicadas (`payer_referred_account_cap`, da 4ª fica `payer_account_cap`); contas do mesmo indicador criadas no mesmo aparelho ficam `em_revisao` (`same_device_review_threshold`, padrão 2) até o admin aprovar ou recusar. O aparelho é um UUID gerado na instalação, sem dado pessoal. O PagBank não devolve fingerprint de cartão e o token não vale entre clientes, então a chave do cartão é bandeira + 4 finais. O documento vira SHA-256 e não é guardado. Sem documento inteiro e sem cartão, essas duas travas do pagador não têm o que comparar e a indicação segue. O cashback não usa nenhuma delas. A recompensa nasce quando o pagamento é capturado, não quando a sessão é jogada. Fica pendente 30 dias, salvo `em_revisao`, e o cron `reconcile-payments` libera. Estorno ou cancelamento da cobrança estorna o lançamento.
- **Onde está no código:** `packages/dominio/lib/src/scape_points.dart`, `supabase/migrations/20261108140000_scape_points.sql`, `supabase/functions/_shared/scape_points.ts`, `create-charge` e a tela Indique e ganhe. O painel de manutenção mostra o passivo (pontos emitidos e ainda não usados).
- **Como trocar depois:** as taxas, o valor do ponto, a janela, a carência, o cashback, o teto de contas do pagador e o desconto de primeira reserva estão na linha única de `referral_program_settings`. `first_booking_discount_bps = 0` desliga o desconto. O crédito da casa espera a próxima cobrança com comissão bastante. Estas migrações não foram aplicadas no projeto remoto.

## A demo do Parceiro tem host próprio

- **Data:** 2026-11-07
- **Decisão:** a demonstração da casa sai de `https://demo.escapematch.com.br/parceiro/` e passa a `https://parceiro-demo.escapematch.com.br/`, com `id`, `start_url` e `scope` nessa URL. O nome continua EscapeMatch Parceiro Demo (atalho: Parceiro Demo). O PWA do jogador em `https://demo.escapematch.com.br/` não muda de nome, `id`, `start_url` nem `scope`. O caminho antigo só redireciona, sem manifest e sem service worker próprio, e solta um worker antigo cujo escopo era `/parceiro/`. O Pages antigo em `nicolas00saliba.github.io/scapematch/parceiro/demo/` continua. Ícones e splash do Parceiro não mudam.
- **Motivo:** o manifest da demo do jogador tem escopo `https://demo.escapematch.com.br/`. No Android, o endereço aninhado do Parceiro demo abre dentro desse PWA.
- **Onde está no código:** `tool/web_install_identity.py`, `tool/stamp_web_manifest.sh`, `tool/parceiro_demo_redirect/`, `web/index.html`, `lib/core/sharing/public_origins.dart`, `site_links.dart`, `apps/landing/index.html` e `.github/workflows/deploy-web.yml`. O repo de Pages é `nicolas00saliba/scapematch-parceiro-demo`.
- **Como trocar depois:** outro host entra em `web_install_identity.py` e em `partnerDemoOrigin`. O DNS, o repo de Pages e, se `ALLOWED_ORIGINS` estiver definido no painel, a lista de CORS são manuais. O Auth, em Redirect URLs, só precisa da URL nova se um build real passar a usar esse host. A demonstração não chama o Supabase.

## A demo instala como outro app

- **Data:** 2026-11-06
- **Decisão:** o atalho de `https://app.escapematch.com.br/` e o de `https://demo.escapematch.com.br/` são PWAs diferentes. O manifest de cada build leva `id`, `start_url` e `scope` absolutos: o real em `https://app.escapematch.com.br/`, a demo em `https://demo.escapematch.com.br/`. O nome da demo é EscapeMatch Demo (atalho: Escape Demo). O Parceiro real fica em `https://parceiro.escapematch.com.br/` e a demo da casa em `https://parceiro-demo.escapematch.com.br/`, com o nome EscapeMatch Parceiro Demo. O Pages antigo continua em `nicolas00saliba.github.io` mais o caminho (`/scapematch/`, `/scapematch/demo/`, …). O worker que só apaga cache antigo carrega essa mesma URL e não mexe no cache nem nas abas do outro app. Não há worker de cache novo. A splash do celular vale para os dois builds do jogador e para o Parceiro. “Ver introdução” continua só na Ajuda da demo.
- **Motivo:** os dois hosts publicavam `id: "/"`. No Android essa string crua junta os atalhos num ícone só, e os dois se chamavam EscapeMatch.
- **Onde está no código:** `tool/web_install_identity.py`, `tool/stamp_web_manifest.sh`, `tool/check_web_manifest.sh`, `tool/flutter_service_worker.js`. Os workflows de CI e de deploy passam papel e modo ao carimbo.
- **Como trocar depois:** outro host entra em `web_install_identity.py` e em `public_origins.dart`.

## Os cabeçalhos de segurança vão no HTML, porque o Pages não os envia

- **Data:** 2026-11-06
- **Decisão:** app, Parceiro, demo e a landing em escapematch.com.br são GitHub Pages (`server: GitHub.com`). O Pages clássico ignora `_headers` e o `netlify.toml`. Não há arquivo de cabeçalho no build. O que o HTML consegue publicar é a CSP em `<meta http-equiv="Content-Security-Policy">` e o `Referrer-Policy` em `<meta name="referrer">`. A CSP dos apps libera dart2js (`unsafe-eval`), CanvasKit (`wasm-unsafe-eval` e `gstatic.com/flutter-canvaskit` ou a pasta local), Supabase (`eujlhicairvksvmssruz`, https e wss), o tile `tile.openstreetmap.org`, a API `api.pwnedpasswords.com`, worker `blob:` e imagens `https:`. O `connect-src` também libera o prefixo `https://fonts.gstatic.com/s/`: o CanvasKit baixa a Roboto e as Noto de fallback com `fetch` aí. `font-src` dos apps continua `'self' data:`, porque esse `fetch` não passa por `font-src`. A landing fica em `'self'` e não usa essa URL. `frame-ancestors` não entra na meta: o navegador ignora. O cliquejacking usa um guarda no HTML (o app esconde a página fora do topo; a landing, que funciona sem script, só esconde se o script vir um iframe). O CORS das Edge Functions continua a allowlist; o `Access-Control-Allow-Origin: *` é do Pages, não das funções.
- **Motivo:** o achado pede HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy e reclama do `*` nas páginas estáticas. Meta não substitui HSTS, X-Frame-Options nem X-Content-Type-Options. O github.io já manda HSTS da própria plataforma; os domínios próprios, não. Sem o prefixo `fonts.gstatic.com/s/` no `connect-src`, o cold start no Chrome deixa o texto do tema (Roboto) sem glifo. Ícone local, foto e o flyer do Combo, que é imagem, continuam. Liberar só `font-src` não devolve o texto.
- **Onde está no código:** `web/index.html`, `apps/parceiro/web/index.html`, `apps/landing/` e `tool/check_security_meta.sh`. O CodeQL default setup do GitHub já cobre actions, JavaScript/TypeScript e Python; um workflow extra no repo seria duplicado e foi retirado. Dart continua fora do CodeQL. A landing de produção copia `apps/landing` no `sync.sh` de `nicolas00saliba/scapematch-site` depois do merge. O deploy deste monorepo publica os apps e a cópia legada em `/scapematch/site/`.
- **Como trocar depois:** um host que deixe cabeçalho (na frente do Pages) é o único jeito de mandar HSTS, `nosniff`, `X-Frame-Options` e de tirar o `*` do Pages. Aí a CSP pode sair da meta e ganhar `frame-ancestors`.

## O SDK JS do Sentry sai do próprio site

- **Data:** 2026-11-13
- **Decisão:** o `sentry_flutter` 10.3.0 carrega o JavaScript 11.0.0 de `browser.sentry-cdn.com`. A CSP dos apps não libera essa origem: `script-src` continua `'self'` mais o que já estava, e o `connect-src` do ingest (`*.ingest.sentry.io`, `*.ingest.us.sentry.io`, `*.ingest.de.sentry.io`) não muda. Jogador, Parceiro e Admin publicam `bundle.tracing.min.js` e `bundle.tracing.js` em `sentry/11.0.0/`, com o SHA-384 que o pacote grava. O `index.html` inclui o bundle minificado antes do Flutter. Um gancho troca, ao inserir o script, o endereço da CDN pela cópia local, para o `init` do Dart achar o SDK sem pedido à CDN. Sem `SENTRY_DSN`, o Dart não chama `SentryFlutter.init`. Replay na web continua desligado; esses bundles não entram.
- **Motivo:** o pacote não tem opção de URL local. Liberar a CDN em `script-src` alargaria a política. O beacon do Cloudflare (`static.cloudflareinsights.com`) fica de fora: a injeção se desliga na Cloudflare.
- **Onde está no código:** `web/sentry/`, `apps/parceiro/web/sentry/`, `apps/admin/web/sentry/`, os três `web/index.html` e `tool/check_security_meta.sh`.
- **Como trocar depois:** ao subir o `sentry_flutter`, ler `sentry_js_sdk_version.dart` e trocar os arquivos se a versão ou o hash mudar. O check falha se o pub-cache divergir.

## Os apps saem do github.io para subdomínios próprios

- **Data:** 2026-11-05
- **Decisão:** o jogador real fica em `https://app.escapematch.com.br/`, o Parceiro real em `https://parceiro.escapematch.com.br/`, a demo do jogador em `https://demo.escapematch.com.br/` e a demo da casa em `https://parceiro-demo.escapematch.com.br/`. O caminho `demo.escapematch.com.br/parceiro/` só redireciona. A landing continua em `https://escapematch.com.br/`. Cada app tem o próprio repositório de GitHub Pages, porque o Pages aceita um domínio customizado por repo. O monorepo continua a fonte; o deploy publica o build em cada repo. Enquanto a virada não termina, o Pages antigo em `nicolas00saliba.github.io/scapematch/` segue no ar. O CORS das Edge Functions aceita os subdomínios de escapematch.com.br, mantém os de scapematch.com.br enquanto o 301 durar, e o Pages antigo. Os CTAs da landing apontam para `app.` e `parceiro.`.
- **Motivo:** o endereço do github.io aparece na barra do celular e nos e-mails; o domínio próprio já é nosso.
- **Onde está no código:** `lib/core/sharing/public_origins.dart`, `site_links.dart`, `supabase/functions/_shared/http.ts`, `apps/landing/index.html` e os templates em `supabase/templates/`. O workflow novo fica preparado fora do push até haver escopo `workflow`.
- **Como trocar depois:** DNS CNAME no Registro.br, Pages + HTTPS em cada repo, `site_url` e `uri_allow_list` no Auth, republicar funções e, se quiser, desligar o Pages antigo.


## O cadastro real termina na confirmação do e-mail

- **Data:** 2026-11-05
- **Decisão:** no jogador real e no Parceiro real, o cadastro que o Auth aceita sem abrir sessão mostra uma tela de sucesso: check verde grande, “Conta criada. Confirme o e-mail que enviamos para o endereço e depois entre.”, “Ir para o login” e “Reenviar e-mail”. O reenvio chama `auth.resend` (`OtpType.signup`) e fica 60 segundos desligado, de novo depois de cada pedido. A frase é a mesma se o pedido saiu ou se a conta não existe: “Se houver um cadastro pendente para este e-mail, enviamos um novo link.” Só rede e limite de taxa têm texto próprio, sem dizer se o endereço está cadastrado. A demonstração continua entrando na hora. Os e-mails do Auth (confirmação, senha, magic link, troca e convite) estão em HTML pt-BR com a paleta do app, em `supabase/templates/`, apontados no `config.toml`. A marca é texto. Não há imagem remota. Cada um diz que o link leva a app.escapematch.com.br. Publicar no projeto remoto é manual: colar em Authentication > Email Templates ou rodar `tool/apply_auth_email_templates.sh` com `SUPABASE_ACCESS_TOKEN`.
- **Motivo:** com a confirmação ligada, a frase de erro no formulário não dizia que a conta já existia. O e-mail padrão do Supabase não parece o EscapeMatch.
- **Onde está no código:** `SignupSuccessView`, o cadastro do jogador, o cadastro da casa, `resendSignupConfirmation` e `supabase/templates/`.
- **Como trocar depois:** a espera do reenvio é `signupResendCooldown`. Outro desenho de e-mail entra no HTML e, para valer no remoto, precisa ser colado de novo ou reaplicado com o script.

## O app real instala na tela inicial sem religar o cache

- **Data:** 2026-11-05
- **Decisão:** o jogador real (`/scapematch/`) e o Parceiro real (`/scapematch/parceiro/`) instalam como app. O manifest de cada build leva `id`, `start_url` e `scope` iguais ao `<base href>`: `/scapematch/`, `/scapematch/demo/`, `/scapematch/parceiro/` e `/scapematch/parceiro/demo/`. O `id` é o que separa os quatro no mesmo domínio, então instalar a demonstração não substitui o app real. O nome real do jogador é EscapeMatch, sem a frase de dados de exemplo. O Parceiro real se chama EscapeMatch Parceiro (atalho: Parceiro). A demonstração conserva a frase. Ícones de 192 e 512, normais (`purpose: any`) e maskable. No iPhone: `apple-touch-icon`, `apple-mobile-web-app-capable`, `apple-mobile-web-app-status-bar-style: black`, título, `theme-color` e `viewport-fit=cover`. O Flutter 3.47 apaga o `viewport-fit` ao subir; um script devolve. No iPhone e no iPad o Safari amplia a página ao focar um campo com fonte abaixo de 16px, porque essa versão passou o viewport para `maximum-scale=5` e o input invisível não tem piso de 16px; o `touch-action: none` do body impede o pinça de desfazer. Outro script, nos três `index.html`, sobe a fonte desse input para 16px e, se a escala passar de 1, devolve ao soltar o campo. O site estático usa o mesmo piso em `input`, `textarea` e `select`. O motor dessa versão não lê `env(safe-area-inset-*)`, então o app mede o recuo e entrega ao `MediaQuery`. A barra do celular e o rodapé do Parceiro usam esse recuo. O aviso “Instalar o app” só existe no release real, em janela estreita. No Chrome, o toque chama o `beforeinstallprompt` guardado na página. No iPhone, o texto é “Compartilhar > Adicionar à Tela de Início”. Some em `display-mode: standalone` (ou `navigator.standalone`) e ao fechar. O e-mail de cadastro e o de senha voltam para essa mesma raiz, que é o `start_url` do ícone, dentro do escopo. `--pwa-strategy=none` continua. Não há worker de cache. O arquivo publicado só apaga o worker antigo de quem ainda tem um.
- **Motivo:** o teste no celular abre o site real pelo ícone. O Chrome Android não exige service worker para instalar: o menu deixou de pedir um `fetch` handler no Chrome 108 (Android) e no 112 (desktop). Em 2024 o guia do web.dev já não lista service worker. No Chrome atual de 2026 (a partir do 153) o `beforeinstallprompt` também dispara sem worker. Conferido no Chrome 156: o build real, sem nenhum worker registrado, recebeu `beforeinstallprompt`, e o viewport que o Flutter reescreve continuou com `viewport-fit=cover`. Religar o cache do Flutter voltaria o problema que o projeto desligou de propósito. Sem o worker, o app instalado fica sem página offline própria: o Chrome mostra a página offline padrão dele. No Flutter 3.47.8 `--pwa-strategy=none` ainda é o interruptor e o build avisa que a opção será removida; enquanto existir, o deploy continua com ela.
- **Onde está no código:** `web/manifest.json`, `web/index.html`, os equivalentes em `apps/parceiro/web/`, `tool/stamp_web_manifest.sh`, `tool/check_web_manifest.sh`, `tool/mark_real_web_copy.sh`, `PwaFrame` e `authReturnUrl`. Os workflows de CI e de deploy chamam o carimbo nos quatro builds.
- **Como trocar depois:** no Flutter 3.50 ou mais novo o motor passa a honrar `viewport-fit=cover` sozinho. A medição em CSS só soma o que o motor ainda não reporta. Se um dia o cache voltar, o interruptor é trocar `--pwa-strategy=none` e retirar o worker que se desregistra. O escopo é um prefixo: `/scapematch/` contém a demonstração e o Parceiro. Com os dois instalados, o Chrome abre o de escopo mais longo. O `id` impede que um substitua o outro. A partir de 2026-11-06 o carimbo grava esse `id` como URL absoluta; a seção “A demo instala como outro app” substitui a frase “iguais ao `<base href>`” para os hosts atuais.

## A introdução obrigatória é só do app real

- **Data:** 2026-11-05
- **Decisão:** no app do jogador com `APP_MODE=real`, a primeira abertura é a introdução, no site e no celular. Pular ou Começar abre a Home e grava `onboarding_seen_real` neste aparelho (na web, o localStorage). A abertura seguinte entra na Home. A Ajuda do app real não tem “Ver introdução”. Na demonstração, a abertura continua na Home e a Ajuda mantém o botão, que abre a mesma introdução. A demonstração não grava `onboarding_seen_real`: real e demo saem no mesmo domínio. Um convite direto não passa pela introdução. A tela em si não muda: no site, duas colunas, “← Voltar” ao lado de Pular a partir da segunda página, barra embaixo. O Parceiro não entra nisso.
- **Motivo:** a introdução é o começo do app de verdade. Na demonstração ela continua um replay, para quem já está olhando a Home.
- **Onde está no código:** `introIsFirstScreen` e `showsIntroReplay` em `onboarding_controller.dart`, o redirect de `/` em `router.dart`, `OnboardingStore` e o botão em `AccountDestinationScreen`.
- **Como trocar depois:** se a demonstração também passar a abrir na introdução, `introIsFirstScreen` deixa de olhar o modo. Outra chave entra em `OnboardingStore.storageKey`.

## A nota fiscal sai no servidor, em duas vias

- **Data:** 2026-11-04
- **Decisão:** cada parte paga, com o grupo fechado, gera duas NFS-e. A casa (subconta PagBank dela) emite a do serviço para o jogador. A EscapeMatch emite só a da comissão, contra a casa. Casa com CPF recebe o valor e a nota de serviço fica sem emissão. Casa com CNPJ ou MEI só emite com inscrição municipal, código de serviço e alíquota de ISS. No sandbox a emissão é de teste. Produção troca a chave e a base URL. O app não guarda chave e não escreve na tabela `fiscal_invoices`.
- **Motivo:** a EscapeMatch é intermediadora. A nota do jogo é da casa. A nota da comissão é da plataforma.
- **Onde está no código:** `supabase/migrations/20261104120600_fiscal_terms.sql`, `issue_invoices.ts`, a aba Notas fiscais do Parceiro e o cartão da nota na reserva do jogador.
- **Como trocar depois:** outro código de serviço entra nos dados fiscais da casa ou nos segredos `FISCAL_*` da plataforma.

## O aceite dos termos grava versão e data

- **Data:** 2026-11-04
- **Decisão:** jogador e casa só concluem o cadastro se aceitarem os termos da sua audiência, a privacidade e a política de cancelamento e reembolso. O registro leva a versão `2026-11-06` e a data. Os textos são rascunho para revisão de advogado e também estão na landing. O Pix estornado e o cartão não capturado, quando o grupo não fecha, estão na política de cancelamento. O arrependimento de sete dias do CDC fica marcado como ponto para o advogado.
- **Motivo:** a demonstração precisa mostrar o aceite e o combinado, sem fingir que um advogado já revisou.
- **Onde está no código:** `terms_acceptances`, `accept_terms`, o cadastro do jogador, o cadastro da casa e `apps/landing`.
- **Como trocar depois:** uma versão nova entra em `legal_documents` e na constante `legalDocumentVersion`.

## Entrar com a turma: cada um paga a própria parte

- **Data:** 2026-11-04
- **Decisão:** ao entrar num grupo aberto, a pessoa escolhe “eu sozinho” ou “eu + turma/amigos”. As vagas saem de uma vez. Se não couber a turma inteira, ninguém senta. Quem entra com amigos já senta com `payment_status` pendente e paga a própria parte no fluxo que já existe (`payShare` / `create-charge`). O líder não paga pelas outras cadeiras. Criar grupo com a turma dentro deixa ao menos uma vaga aberta para quem não é da turma. Avisos ficam só no app, sem push e sem e-mail.
- **Motivo:** o pagamento já é por cadeira e por pessoa. Cobrar várias partes na carteira do líder abriria outro caminho de cobrança e de reembolso quando alguém sai. A demo de sexta precisa do gesto, e o banco precisa impedir estourar vaga.
- **Onde está no código:** `joinParty` no repositório em memória, a folha “Entrar com a turma” e a migração `20261104120700_friends_crews.sql` (`join_group_with_party`, `create_group_with_party`). A migração não foi aplicada no Supabase.
- **Como trocar depois:** se o líder passar a pagar por todos, a função deixa de gravar `pending` nos companheiros e cria as cobranças na conta dele. A trava de vagas continua a mesma.

## A Home no site completa a grade, e o celular só mostra quem está jogando

- **Data:** 2026-11-04
- **Decisão:** no site (largura a partir de 960), a grade de grupos abaixo de Promoções e Novidades completa pelo menos 3 linhas. Cada frase entra uma vez: “Crie um grupo” (abre o formulário), “Novas salas chegando em breve…”, “Tem uma casa de jogos? Seja parceiro” (no app real abre `https://parceiro.escapematch.com.br/`; na demo do jogador, `https://parceiro-demo.escapematch.com.br/`; no Pages antigo, `/scapematch/parceiro/`) e “Convide seus amigos” (compartilha ou copia o convite). As outras vagas são esqueleto tracejado, sem texto. Com zero grupos, as quatro frases ficam na primeira linha de quatro colunas. A busca sem resultado continua com o aviso. O filtro de tipo vale. A seção Salas segue carrossel. No celular, a janela do topo só lista grupo aberto, com sessão ainda futura, aceitando gente e faltando 1 ou 2 pessoas. Sessão que já começou não aparece, e o cartão não diz “Sessão já começou”. Se não houver nenhum, a janela some e Promoções sobe. A busca no celular continua achando qualquer grupo da cidade.
- **Motivo:** com poucas salas a grade do site ficava furada, e repetir as quatro frases poluía. No celular, “acontecendo agora” é o grupo que ainda está se formando, não a sessão que já começou.
- **Onde está no código:** `home_grid_slots.dart`, `filterGroupsHappeningAndClosing` e `FindGroupsSection`.
- **Como trocar depois:** o mínimo de linhas é `minRows` em `HomeGroupGrid`. Incluir grupo já fechado é alargar `GroupRules.isAlmostFull`.

## O Parceiro é um app à parte

- **Data:** 2026-11-03
- **Decisão:** o EscapeMatch Parceiro não fica dentro do app do jogador. É o app `apps/parceiro`, com nome, título, manifest e ícone próprios. O ícone é o símbolo aprovado, sem letreiro, com o selo “Parceiro”. O Pages publica os dois builds: o jogador em `/scapematch/` e a casa em `/scapematch/parceiro/`. Nenhum dos dois apps tem rota, botão ou texto que abra o outro. Login de exemplo `xv@scapematch.exemplo`, senha `demo`, casa Mistério da Rua XV. Cada app sobe o próprio livro de exemplo na memória. O `PartnerRepository` continua lendo o mesmo `PaymentBook` quando recebe o mesmo banco.
- **Motivo:** o Nícolas rejeitou a mistura dos PRs #29 e #30. A casa e o jogador são produtos diferentes. A decisão anterior, de deixar a casa em `/parceiro` no mesmo app e com atalho na Conta, não vale mais.
- **Onde está no código:** `apps/parceiro`. A Agenda é uma grade no estilo do Google Agenda: Dia, 3 dias, Semana, Mês e Ano. No celular o mini calendário abre na largura da tela; no desktop ele fica compacto no topo da coluna Visão. No Ano, tocar um dia abre a visão Dia e tocar o nome do mês abre a visão Mês; as setas trocam o ano. Próximas, Realizadas e Canceladas ficam em Reservas, com bruto, comissão, líquido e falta. Uma sala nova grava no mesmo livro da sessão que o preço e o horário. Na lista de reservas, o grupo aberto mostra “N de Z reservaram” e o selo Aberto. Quando N chega em Z, o selo é Fechado, cada parte fica Paga e o líquido entra no saldo. Os horários de exemplo caem em 14:00, 16:30, 19:00 ou 21:00.
- **Como trocar depois:** outra casa entra em `partnerDemoAccount`. O Supabase troca o miolo de `PartnerRepository` e passa a unir os dois apps.

## Só cobra se o grupo fechar

- **Data:** 2026-11-03
- **Decisão:** pagar a parte reserva o valor. A captura, com a comissão no extrato da casa, só acontece quando o grupo confirma. Se o prazo vence sem fechar, ou se o grupo é excluído, o Pix é estornado e o cartão não é capturado. A tela diz “O pagamento fica retido até o grupo confirmar. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado.”
- **Motivo:** o Nícolas não quer cobrar quem entrou num grupo que não se formou.
- **Onde está no código:** `PaymentBook.payShare`, `captureReservation`, `releaseReservation` e o cartão de pagamento do grupo.
- **Como trocar depois:** o provedor real troca a pré-autorização simulada. A frase da tela fica em `GroupMessages.chargeOnlyIfCloses`.

## O host pode fechar com menos gente

- **Data:** 2026-11-03
- **Decisão:** o host fecha o grupo com menos gente do que o Z planejado, desde que N seja pelo menos o mínimo X da sala. O botão é “Fechar com N pessoas”, com confirmação. No preço por pessoa, cada um paga só a própria parte. No preço fixo do grupo, o novo valor por pessoa aparece e quem já reservou confirma antes da captura. Abaixo de X o botão fica desabilitado, com “Mínimo da sala: X”.
- **Motivo:** um grupo que já tem o mínimo da sala não precisa esperar o alvo do host.
- **Onde está no código:** `canCloseWithFewer`, `repriceFixedClose` e o botão `closeWithFewer`.
- **Como trocar depois:** outro mínimo entra em `roomMinimum`. O texto do botão entra em `GroupMessages.closeWith`.

## Excluir o grupo só até 2 horas antes

- **Data:** 2026-11-03
- **Decisão:** o host exclui o grupo até 2 horas antes do início. No instante exato ainda pode. Depois disso o botão fica desabilitado com “Exclusão bloqueada (menos de 2 h)”. A exclusão libera as reservas ou reembolsa o que já foi capturado, e os membros veem o aviso.
- **Motivo:** perto da sessão a casa já se organizou.
- **Onde está no código:** `canDeleteGroup` e o botão `deleteGroup`.
- **Como trocar depois:** outro prazo entra em `deleteLead`.

## Falta sem aviso avisa e depois bloqueia

- **Data:** 2026-11-03
- **Decisão:** a casa marca no Parceiro quem não compareceu. A falta entra no domínio. A primeira falta avisa. A terceira bloqueia por um tempo. Os dois números são configuração, não estão escritos na conta.
- **Motivo:** o Nícolas quer uma trava simples contra falta repetida, ajustável depois.
- **Onde está no código:** `AbsencePolicy`, `AbsenceBook` e o botão Marcar falta no Parceiro. O aviso padrão é 1 e o bloqueio é 3.
- **Como trocar depois:** outra política entra no construtor de `AbsencePolicy`. A tela do Parceiro chama `markAbsent`.

## O produto é escape room

- **Data:** 2026-11-25
- **Decisão:** o foco é escape room. O seletor oferece Todos e Escape room. O catálogo de exemplo, as notícias e o cadastro da casa não oferecem outro tipo. O site não anuncia outra modalidade.
- **Motivo:** o Nícolas decidiu, em 25/11/2026, que por enquanto o produto é só escape room.
- **Onde está no código:** `GameTypes.choices`, `VenueDraft.categories` e o texto do site em `apps/site`.
- **Como trocar depois:** outra lista no app entra em `GameTypes.choices`. O check do banco não muda neste registro.

## O site fala do Brasil

- **Data:** 2026-11-25
- **Decisão:** a mensagem principal do site é escape room no Brasil. O selo, os títulos, a definição, o FAQ, o `llms.txt` e o `areaServed` dizem Brasil. O app está começando com as primeiras casas e vai crescer. O site não lista casa, cidade nova nem número de cobertura. `/escape-room-curitiba` e os guias de Curitiba continuam como páginas dessa cidade. O endereço da empresa e o Meetup Escape Room Curitiba continuam em Curitiba.
- **Motivo:** o Nícolas pediu, em 25/11/2026, para tirar o foco do site em Curitiba.
- **Onde está no código:** `apps/site/src/data/seo.ts`, a home, `o-que-e-escape-room.astro` e `tool/check_site.py`.
- **Como trocar depois:** outra área atendida entra em `organizacao.areaServed`. As páginas de cidade ficam.

## O que as IAs leem fala do Brasil e do nome atual

- **Data:** 2026-11-25
- **Decisão:** a definição pública é que a EscapeMatch é o app para achar grupo e jogar escape room sozinho no Brasil. O guia `/guia/como-jogar-escape-room-sozinho` é nacional e tem a pergunta “O EscapeMatch é só em Curitiba?”. `/escape-room-curitiba` e os guias de Curitiba são páginas de cidade. O nome antigo e o domínio antigo saem do site, da landing, dos arquivos `llms`, do JSON-LD público, dos manifestos e dos textos visíveis dos apps. `alternateName` fica só `Escape Match` e `escapematch`. O `legalName` publicado já é `ESCAPEMATCH TECNOLOGIA LTDA`.
- **Motivo:** o Nícolas pediu, em 25/11/2026, que o que as IAs leem não trate a EscapeMatch como um app só de Curitiba e não republica o nome antigo.
- **Onde está no código:** `apps/site/src/data/seo.ts`, `perguntas-marca.ts`, o guia nacional, `apps/site/public/llms.txt`, `llms-full.txt` e `tool/check_site.py`.
- **Como trocar depois:** outra definição entra em `definicaoCurta`. O nome antigo não volta para `alternateName`.

## O site institucional fica separado do app

- **Data:** 2026-11-03
- **Decisão:** o GitHub Pages atual passa a ser o app, o link de celular. O site institucional é uma landing própria, em `apps/site`, com hero, como funciona, jogadores, casas, categorias e os badges das lojas. O deploy externo fica com o Nícolas.
- **Motivo:** o app rodando no navegador não é a primeira impressão do produto.
- **Onde está no código:** esta decisão fica registrada agora. A landing entra no PR do site.
- **Como trocar depois:** outro host lê o `netlify.toml` da pasta `apps/site`.

## Na web o app pede login e organiza a busca como um site

- **Data:** 2026-11-03
- **Decisão:** na web, login e cadastro simulados vêm antes da tela principal, com a sessão guardada. No celular a introdução continua. No desktop a busca ganha filtros à esquerda e mapa ao lado, e a sala e o grupo ganham um painel fixo de reserva. Meus grupos separa Próximos, Aguardando pagamento e Histórico.
- **Motivo:** o uso no computador precisa parecer um produto de mercado, não o app esticado.
- **Onde está no código:** esta decisão fica registrada agora. A tela entra no PR da web.
- **Como trocar depois:** outro filtro entra na coluna da busca.

## O logo definitivo tem duas formas

- **Data:** 2026-11-03
- **Decisão:** o Nícolas aprovou o logo. O pin é verde-petróleo `#0F4C4A`, o círculo é branco, as três pessoas são cobre `#D2642A` e a fechadura é do mesmo petróleo do pin. O letreiro é Poppins 500: “Scape” em petróleo e “Match” em cobre. O logo completo (pin e letreiro) vai onde há espaço: topo do site largo, landing e introdução. O símbolo, sem letreiro, vai nos lugares compactos: ícone do app, favicon, barra do celular, avatar e ícones PWA. O app Parceiro usa esse símbolo com o selo “Parceiro”, sem o letreiro. No tema escuro, ou sobre foto escura, o pin e a palavra “Scape” ficam claros (`#F4F1EA`); as pessoas e “Match” continuam cobre. Os ícones do app são o símbolo com pin branco e pessoas cobre, centralizado em fundo `#0F4C4A`.
- **Motivo:** a marca deixou de ser só o texto “EscapeMatch” e passou a ter um desenho único, com regra de onde entra cada versão.
- **Onde está no código:** `assets/brand/`, `ScapeLogo` e os ícones em `web/`, `android/` e `ios/`. O letreiro é desenhado no widget com Poppins 500, porque o SVG aponta para a fonte e não traz as letras em traço. A barra do site usa a variante completa.
- **Como trocar depois:** outro desenho entra nos arquivos de `assets/brand/` e o widget só troca o arquivo. A landing usa `ScapeLogo` completo. O app Parceiro usa só o símbolo, com o selo “Parceiro”.

## A capa é o pin oficial inteiro, no branco

- **Data:** 2026-11-06
- **Decisão:** o pin oficial (contorno petróleo, disco branco circular, pessoas cobre e fechadura) entra inteiro, em escala uniforme, sobre fundo branco. Não se corta a ponta nem o topo, não se estica o disco e não se troca o branco por transparência ou floresta. No ícone comum há margem para a ponta não encostar na borda. No maskable o pin cabe no círculo seguro de 80%. A splash do celular, no jogador (real e demo) e no Parceiro, mostra primeiro o logo completo com o letreiro, parado o bastante para ler; o letreiro entra no pin como um trem; só então o pin avança, gira no eixo vertical e cresce até sumir. Desktop a partir de 960px, voltar do segundo plano e navegar entre telas não repetem. Reduzir movimento fica em 180ms, sem trem e sem giro.
- **Motivo:** a capa anterior encostava na borda, a máscara cortava o pin, e a splash pulava o letreiro.
- **Onde está no código:** `ScapeLogo`, `SplashGate`, `web/icons/`, `web/favicon.png`, `assets/brand/pin_capa.jpg` e os mesmos ícones em `apps/parceiro/web/`.
- **Como trocar depois:** outro desenho entra no SVG do pin. Os ícones saem de novo desse arquivo, em escala uniforme, com a mesma folga.

## No computador o jogador usa um site

- **Data:** 2026-11-03
- **Decisão:** a partir de 960px de largura o EscapeMatch deixa de ser uma coluna de celular no centro. A navegação (Home, Perto de você, Meus grupos, Conta) sobe para o topo, ao lado da marca. A Home mostra os grupos em grade, com promoções e novidades lado a lado. A sala abre a galeria à esquerda e os botões Achar grupo e Criar grupo numa coluna à direita. O mapa largo, que já tinha a lista ao lado, continua. Abaixo de 960px o app de celular não muda: barra embaixo e janela de grupos. A marca no topo largo é o logo completo.
- **Motivo:** no computador a página era o app esticado. A demonstração de sexta precisa parecer um site, e a pessoa tem que conseguir fazer tudo por lá.
- **Onde está no código:** `isScapeDesktop`, `AppShell`, `AppScaffold`, `ScapeWrapGrid`, `ScapeLogo` e a ficha da sala.
- **Como trocar depois:** outro corte de largura entra em `scapeDesktopMinWidth`. O desenho da marca entra em `ScapeLogo`.

## Quem não pagou até o prazo perde a vaga

- **Data:** 2026-11-03
- **Decisão:** entrar no grupo deixa a parte pendente. A pessoa paga a própria parte, no valor por pessoa, por Pix ou cartão simulado. A comissão não aparece para o jogador. Quem não pagou até o prazo de fechar do grupo perde a vaga, sem estorno, porque não houve cobrança. Se isso deixar o grupo abaixo do mínimo e o prazo já passou, vale a regra antiga: o grupo é cancelado e quem tinha pagado recebe o estorno da política que já existe. Sair, ser removido ou o organizador cancelar continua devolvendo só o que foi pago, dentro da janela de sempre. O livro fica na memória do aparelho.
- **Motivo:** a apresentação de sexta precisa de um pagamento simulado completo, com uma regra simples para quem não paga a tempo.
- **Onde está no código:** `PaymentStatus.pending`, `FakeGroupRepository.payShare`, `_releaseUnpaid` e `PayShareSheet`.
- **Como trocar depois:** outro prazo entra em `_releaseUnpaid`. A frase da tela entra em `GroupMessages`.

## A comissão é uma configuração, com foto na reserva

- **Data:** 2026-11-03
- **Decisão:** a comissão começa em 10% (1000 basis points) como primeira linha de `platform_settings`. A conta da cobrança recebe a taxa de fora e não traz esse 10% escrito nela. Só `platform_admin` muda a taxa, pela função auditada `setPlatformCommission`. Uma casa pode ter override no futuro, pela função `setHouseCommission`, com a mesma trava. Cada reserva guarda a taxa vigente na hora em que abre, nas partes e em `commissionBps`. Mudar a taxa não reescreve reserva antiga. O estorno entra como lançamento novo. O app continua na raiz do repositório; o domínio mora em `packages/dominio`. A tela para mudar a taxa fica no app de manutenção, que chama essa função.
- **Motivo:** o Nícolas aprovou a arquitetura e pediu a comissão configurável, com foto na reserva, para uma mudança de taxa não alterar o passado.
- **Onde está no código:** `packages/dominio`. O app lê o pacote por dependência de caminho. O CI analisa e testa o pacote.
- **Como trocar depois:** a tela de manutenção chama `setPlatformCommission`. O Supabase grava a mesma linha e a mesma auditoria. A fórmula de centavos continua em `commissionCents`.

## Voltar leva para a Home quando não há histórico

- **Data:** 2026-11-03
- **Decisão:** toda tela empilhada mostra a seta de voltar, no app e na web. Se a pilha tem uma tela anterior, a seta volta para ela. Se a página abriu direto, por URL ou link, sem histórico, a seta vai para a Home. Na sala, a seta fica sobre a foto de capa, num círculo branco translúcido no canto superior esquerdo. Nas outras telas, a seta fica na barra. As abas Home, Perto de você, Meus grupos e Conta não têm seta.
- **Motivo:** a sala aberta no navegador não tinha como voltar, e o voltar automático do Flutter some quando a rota não pode dar pop.
- **Onde está no código:** `scapeBack`, `ScapeBackButton` e `ScapeCoverBackButton`.
- **Como trocar depois:** outro destino sem histórico entra em `scapeBack`. O desenho do círculo entra em `ScapeCoverBackButton`.

## O host escolhe quantas pessoas fecham o grupo

- **Data:** 2026-11-03
- **Decisão:** cada sala tem mínimo X e máximo Y. O host escolhe Z, com X ≤ Z ≤ Y, na criação do grupo. N é quem está no grupo agora, contando o host. O contador é N/Z. “Faltam” conta Z − N. Quando N chega em Z, o grupo fecha: ninguém mais entra e o botão de entrar fica desabilitado. A lista de espera continua. O prazo antigo, de não atingir o mínimo da sala, continua valendo para cancelar o grupo que não formou.
- **Motivo:** os cards só diziam “4 de 10 vagas” e “faltam” a partir do mínimo da sala, sem mostrar X, Y e o alvo do host.
- **Onde está no código:** `Group.totalSpots`, `Group.spotsUntilClose`, `GroupSeatFacts` e a criação do grupo.
- **Como trocar depois:** outro texto entra em `GroupMessages`. O intervalo de Z entra em `GroupRules.validateGroupSize`.

## Dividir a reserva mostra a maquininha e as mãos

- **Data:** 2026-11-03
- **Decisão:** a tela “Dividir a reserva” usa uma imagem gerada por IA para o EscapeMatch: uma maquininha no centro e seis mãos em volta, cada uma com um cartão. A foto cobre a tela inteira com `BoxFit.cover`. O alinhamento é `Alignment(0, -0.35)`, para a maquininha e as mãos ficarem acima do título.
- **Motivo:** a foto anterior mostrava só uma mão inserindo o cartão.
- **Onde está no código:** a página da reserva em `OnboardingScreen` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra foto entra em `assets/images/onboarding/reservar.jpg`. O enquadramento entra no `alignment` dessa página.

## Porto Alegre é a Casa de Cultura Mario Quintana

- **Data:** 2026-11-02
- **Decisão:** Porto Alegre passa a ser a Casa de Cultura Mario Quintana, o prédio rosa do antigo Hotel Majestic, com a cúpula e as passarelas entre as torres. A foto é vertical, de dia, e cobre a tela inteira. A cúpula fica na metade de cima, acima do título. Belo Horizonte, Curitiba, Rio e São Paulo não mudam.
- **Motivo:** o pôr do sol no rio não era um marco urbano da cidade. A chaminé do Gasômetro continua de fora.
- **Onde está no código:** `cityLandmarks` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra foto entra em `assets/images/landmarks/porto-alegre.jpg`, já no formato alto da tela.

## A foto cobre a tela inteira

- **Data:** 2026-11-02
- **Decisão:** a foto de Belo Horizonte e a de Porto Alegre são retratos verticais do lugar, no mesmo formato da tela. O `BoxFit.cover` mostra a foto de ponta a ponta, atrás do título e do cartão. A igreja fica na metade de cima, com a calçada embaixo. Porto Alegre passou a ser a Casa de Cultura Mario Quintana na decisão acima. Curitiba, Rio e São Paulo já cobriam a área visível e continuam iguais.
- **Motivo:** as fotos anteriores eram largas. O retrato montado deixava uma faixa preta entre a imagem e o título.
- **Onde está no código:** `assets/images/landmarks/` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra foto entra no mesmo arquivo, já no formato alto da tela, com o assunto na metade de cima.

## Belo Horizonte e Porto Alegre trocam de foto

- **Data:** 2026-11-02
- **Decisão:** Belo Horizonte passa a ser a Igreja São Francisco de Assis da Pampulha vista de fora, com as abóbadas onduladas e o campanário inteiros, sob o céu azul. A igreja fica na metade de cima, acima do título. Porto Alegre passa a ser o pôr do sol no Guaíba visto da orla, com céu laranja e pessoas na beira da água, também na metade de cima. O ponto focal de cada uma continua próprio, com y negativo. Curitiba, Rio e São Paulo não mudam.
- **Motivo:** o close do painel de azulejos não se reconhece, e a Usina do Gasômetro à noite ficou escura. O pôr do sol na orla substitui a chaminé.
- **Onde está no código:** `cityLandmarks` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra foto entra em `assets/images/landmarks/` e no crédito. O enquadramento entra no `alignment` da cidade.

## A foto da cidade fica na metade de cima

- **Data:** 2026-11-02
- **Decisão:** na introdução, a foto de “Perto de você” é um retrato já enquadrado para o celular. O ponto turístico ocupa a metade de cima, acima do título e do cartão. Cada cidade tem um `Alignment` próprio, com y negativo, para o recorte do `BoxFit.cover` não devolver o assunto para trás do cartão. Curitiba é a estufa do Jardim Botânico, centralizada. São Paulo é o MASP de frente. O Rio mostra o Cristo inteiro. Belo Horizonte e Porto Alegre foram trocadas na decisão acima: a igreja inteira da Pampulha e o pôr do sol na orla do Guaíba. O crossfade continua.
- **Motivo:** no celular a estufa saía cortada, o Cristo ficava atrás do texto e em Belo Horizonte só aparecia o céu.
- **Onde está no código:** `CityLandmark.alignment` e `_PagePhoto`.
- **Como trocar depois:** outro enquadramento entra no `alignment` da cidade. Outra foto entra em `assets/images/landmarks/` e em `docs/CREDITOS_IMAGENS.md`.

## O mínimo é da sala

- **Data:** 2026-11-02
- **Decisão:** cada sala do catálogo tem mínimo e máximo de jogadores. O mínimo fica entre 2 e 6, em faixas como 2–6, 3–8 e 4–10. O card, a ficha da sala e o mapa mostram “mín–máx jogadores”. O grupo nasce com esse mínimo e não pode fechar abaixo dele nem acima da capacidade. “Falta X para fechar” usa o mínimo do grupo. O rascunho do Supabase ganha `rooms.minimum_players` e `groups.minimum_spots`.
- **Motivo:** a sala só anunciava o máximo, e o grupo podia parecer que fechava com menos gente do que a sala pede.
- **Onde está no código:** `EscapeRoom.minimumPlayers`, `Group.roomMinimum`, `playerRangeLabel` e `docs/SUPABASE_ESQUEMA.md`.
- **Como trocar depois:** outro par entra em `suggestedRoomMinimum` ou no dado da sala. O texto é `playerRangeLabel`.

## Claro é o padrão, e o mapa claro é limpo

- **Data:** 2026-11-02
- **Decisão:** sem escolha salva, o app abre no tema Claro. Claro é a paleta Cofre de Cobre antiga, verde-petróleo `#0F4C4A` e cobre `#9A4F24` no fundo claro. Escuro continua exatamente o desenho que já está no ar. Automático segue como opção. No mapa, os dois temas usam o tile padrão do OpenStreetMap. O claro não aplica filtro. O escuro mantém o filtro que já escurece o tile. A atribuição continua “© OpenStreetMap”. O Voyager da CARTO ficou de fora porque o endereço público passou a pedir chave.
- **Motivo:** o claro estava com um filtro que deixava o mapa rosado, e quem abre o app pela primeira vez deve ver o claro.
- **Onde está no código:** `ThemeChoice.parse`, `buildAppTheme`, `liveMapTileUrl` e `NearbyScreen`.
- **Como trocar depois:** outro provedor de tile entra em `liveMapTileUrl`. A chave salva continua `theme_choice`.

## A introdução mostra a cidade, e a Conta cabe numa lista

- **Data:** 2026-11-02
- **Decisão:** a tela “Perto de você” da introdução usa a foto de um ponto turístico da cidade escolhida e troca com crossfade. Curitiba é o Jardim Botânico, São Paulo o MASP, Rio o Cristo Redentor, Belo Horizonte a Igreja da Pampulha e Porto Alegre a orla do Guaíba. Cidade desconhecida cai em Curitiba. “Dividir a reserva” usa uma foto de maquininha com mãos e cartão. Na Conta, Ajuda reúne a introdução e as perguntas, Termos e políticas reúne uso, privacidade e reembolso, Meus dados e privacidade reúne os dados e a exclusão, e Avisos fica em Configurações junto das notificações. Indique e ganhe, Cartões e Sair da conta continuam. As rotas antigas continuam abrindo a mesma tela.
- **Motivo:** a introdução mostrava uma pessoa no lugar da cidade, e a Conta empilhava pílulas para coisas que cabem em poucos itens.
- **Onde está no código:** `cityLandmarks`, `OnboardingScreen`, `AccountScreen` e `AccountDestinationScreen`.
- **Como trocar depois:** outra cidade entra em `cityLandmarks` e em `docs/CREDITOS_IMAGENS.md`. Outro agrupamento da Conta entra em `AccountDestination`.

## O tema é uma escolha da pessoa

- **Data:** 2026-11-02
- **Decisão:** em Configurações, na aba Conta, a aparência é Claro, Escuro ou Automático. Automático segue o aparelho. A escolha fica em `shared_preferences` (na web, localStorage) e entra no primeiro frame, no mesmo jeito da cidade. A troca usa a animação do `MaterialApp`, sem recriar a rota. Os dois temas continuam na paleta Cofre de Cobre. O padrão inicial e o tile claro foram revistos na decisão de 2026-11-02, acima. Quem está deslogado abre a mesma engrenagem.
- **Motivo:** o app só seguia o sistema, e a pessoa quer escolher, inclusive no celular.
- **Onde está no código:** `ThemeChoiceStore`, `ThemeChoiceController`, `ThemeChoiceControl` e `ScapeMatchApp`.
- **Como trocar depois:** outro valor entra em `ThemeChoice`. A chave salva é `theme_choice`.

## O mapa não recarrega no gesto

- **Data:** 2026-10-31
- **Decisão:** “Carregando o mapa...” só aparece na primeira entrada, enquanto ainda não há posição nem lista. Uma atualização que já tem dados (o convidado fictício, o raio, a troca de aba) mantém o `FlutterMap` e a câmera. O gesto não chama `setState` e trava o reenquadramento, para um resize do navegador não puxar o mapa de volta. O tile novo entra com fade por cima do anterior; o fundo vazio é a cor do tema. No Chrome do Android, `overscroll-behavior: none` impede o recarregar da página ao arrastar.
- **Motivo:** no celular, arrastar o mapa trocava a tela inteira pelo esqueleto. `isLoading` é verdadeiro também quando a lista anterior ainda está lá, e o timer de presença invalida o catálogo.
- **Onde está no código:** `NearbyScreen`, `mapTileProvider` e `web/index.html`.
- **Como trocar depois:** o canal Realtime substitui o `invalidate` do timer. A câmera continua no mesmo `MapController`.

## O mapa largo e o pino com foto

- **Data:** 2026-10-31
- **Decisão:** em telas a partir de 960 px a lista fica num painel à esquerda, com 380 px, e o mapa ocupa o resto até a borda. No celular a gaveta continua embaixo. O círculo do raio é desenhado com `drawCircle`: o `CircleLayer` do flutter_map usa `drawPoints` e o disco some na web e quando o raio fica grande. A câmera enquadra esse círculo no tamanho do mapa. Ao fechar a ficha, a câmera volta para o raio, para não ficar presa no zoom da sala. O pino é a foto da sala num círculo, com o selo de vagas; o escolhido cresce. Os grupos de exemplo nos arredores variam de 4 a 10 pessoas, uns quase cheios e outros no começo. O ponto azul fica numa camada acima dos pinos, e um pino colado nele anda na tela só o bastante para os dois aparecerem. A ficha usa um retrato diferente por membro, recortado das fotos de exemplo, mostra duração e dificuldade com ícone, e não repete a capa nas miniaturas.
- **Motivo:** no print largo o círculo, o ponto e os pinos sumiam, o mapa não ia até a borda, e a ficha mostrava letras e miniaturas vazias.
- **Onde está no código:** `NearbyScreen`, `RadiusCircleLayer`, `RoomPhotoPin`, `GroupPinSheet` e `PersonAvatar`.
- **Como trocar depois:** a largura do painel é `_panelWidth`. Outro retrato entra em `assets/images/people/`.

## Perto de você

- **Data:** 2026-10-31
- **Decisão:** o mapa sai da Home e vira a aba **Perto de você**, entre Home e Meus grupos, com o ícone de radar. A Home volta a ser só a lista, com promoções, novidades e os grupos. O ponto da pessoa é azul, com ondas que se abrem e somem. Sem permissão, ou sem GPS, o mapa usa o centro da cidade selecionada, explica o motivo e oferece Tentar de novo. Um círculo translúcido marca o raio: 2, 5, 10 ou 20 km, começando em 5. Só grupos se formando dentro do raio viram pino. A gaveta lista esses grupos do mais perto ao mais longe, com a distância. Tocar no pino abre uma ficha arrastável, da metade da tela até quase cheia: a sala em cima (capa, nome, casa, distância, dificuldade, duração e preço) e o grupo embaixo (horário, vagas, avatares, prazo e Ver o grupo). O pino cresce e a câmera centraliza nele. Cada cidade de exemplo ganha dez casas nos arredores, cada uma com um grupo se formando. Se o raio não pega ninguém, um botão leva ao centro da cidade mais próxima que tem grupo. O convidado fictício a cada 5 segundos só entra enquanto a aba está aberta. Ondas e pulso param com reduzir movimento. A atribuição do OpenStreetMap continua visível.
- **Motivo:** a pessoa quer sentir o que está perto, no celular e na web, sem misturar o mapa com a lista da Home.
- **Onde está no código:** `NearbyScreen`, `formingWithinRadius`, `GeolocatorUserLocation`, `GroupPinSheet` e `UserDot`.
- **Como trocar depois:** outro raio entra em `nearbyRadiiKm`. A permissão continua em `UserLocationSource`.

## Mapa ao vivo

- **Data:** 2026-10-31
- **Decisão:** a Home tem Lista e Mapa. A lista continua como estava. O mapa ocupa a tela da cidade, com uma gaveta de cartões por cima, no jeito de um app de reserva. Cada casa de exemplo é um pino. Pino com grupo se formando mostra a contagem e pulsa; os outros mostram o menor preço da casa, em reais, sem centavos. Tocar no pino destaca os cartões daquela casa e traz o primeiro para a vista. O ícone de localização no cartão faz o caminho de volta e destaca o pino. Tocar no cartão abre o grupo com o mesmo voo da capa da lista. A faixa diz quantos grupos estão se formando agora na cidade, e o número conta até o valor. A cada 5 segundos um convidado fictício senta num grupo da cidade, de preferência num que ainda está se formando. Isso só roda com o mapa aberto. Não há backend: `SampleLivePresence` escreve no banco em memória. O canal que substitui esse timer está em [SUPABASE_ESQUEMA.md](SUPABASE_ESQUEMA.md). Os tiles são do OpenStreetMap, sem chave. O claro fica levemente aquecido; o escuro escurece o mesmo tile para acompanhar o petróleo. A atribuição “© OpenStreetMap” fica visível e abre o crédito em outra aba na web. Pinos próximos demais na tela viram um cluster; tocar nele aproxima. Cada pino e o mapa ficam num `RepaintBoundary`. O pulso e a contagem param com reduzir movimento. A rotação do mapa fica desligada. A frase antiga que deixava o mapa para outro PR fica substituída por esta.
- **Motivo:** a pessoa quer ver a cidade viva, no celular e na web, sem chave paga e sem trocar as regras dos grupos.
- **Onde está no código:** `LiveMapView`, `HomeSurfaceToggle`, `SampleLivePresence`, `clusterHousePins` e `mapTileProvider`.
- **Como trocar depois:** o provider `sampleLivePresenceProvider` sai, e o mapa passa a reagir ao insert em `group_members`. Outro tile entra em `liveMapTileUrl`, com a atribuição correspondente. O raster gratuito do CARTO passou a pedir chave, por isso esta versão usa o servidor do OpenStreetMap.

## Sensação das telas

- **Data:** 2026-10-30
- **Decisão:** a introdução abre com foto em tela cheia, degradê escuro e a frase por cima. A primeira tela diz “Encontre pessoas para jogar”. O cartão da sala tem capa do tema e, ao toque na foto, cresce até a tela da sala, que tem uma galeria de três fotos locais. Os grupos da Home ganham a mesma capa e avatares empilhados de quem já entrou. Toque encolhe o cartão um pouco; no celular há uma vibração leve, na web não. No lugar do spinner fica uma faixa de brilho. Listas entram em cascata e o número de gente no cartão conta até o valor. Com reduzir movimento, isso tudo fica parado. Cantos ficam mais redondos e o cartão ganha sombra leve. A paleta continua Cofre de Cobre. Promoções, novidades e grupos que estão se formando continuam na Home. O mapa ao vivo fica para outro PR. Links externos continuam abrindo em outra aba na web.
- **Motivo:** o dono quer a fluidez de um app de reserva, no celular e na web, sem trocar as regras.
- **Onde está no código:** `OnboardingScreen`, `ScapePhoto`, `PressableScale`, `ShimmerBox`, `RoomDetailScreen`, `GroupCard` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra foto entra em `assets/` e no crédito. O voo da sala é a tag `roomHeroTag`.

## A tela do grupo mostra a sala

- **Data:** 2026-10-30
- **Decisão:** a tela do grupo abre com a capa da sala escolhida, a mesma foto do cartão. Um degradê escuro segura o nome, a casa e a cidade por cima. O voo usa `groupHeroTag`, separada de `roomHeroTag`, para a capa do grupo e a capa da sala não disputarem a mesma tag. Abaixo, cartões separam quando, vagas, pagamento, o recado e quem já está. A seção Sobre a sala traz a galeria do tema, a história curta da sala, duração, dificuldade, capacidade, preço, casa, endereço, Maps, Waze e o link “Ver a sala completa”. Esse link abre a mesma tela da sala, no caminho `/salas/:id`, por cima do grupo: `/sala/:id` vive na aba Home e abriria por baixo. Prazo, presenças, membros, convidar e entrar continuam. O botão principal segue fixo embaixo. A primeira foto da introdução é um grupo numeroso num fliperama, em ambiente interno (Pexels 17368156). A foto do Jenga e a de uma pessoa sozinha saíram.
- **Motivo:** a tela do grupo estava só em texto, e a primeira impressão pedia gente jogando junta.
- **Onde está no código:** `GroupDetailScreen`, `GroupCard`, `OnboardingScreen` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra capa entra no tema da sala. Outra foto de abertura entra em `assets/images/onboarding/encontrar.jpg` e no crédito.

## A primeira foto da introdução é um grupo grande

- **Data:** 2026-10-31
- **Decisão:** a tela “Encontre pessoas para jogar” usa Pexels 17368156 (Matheus Bertelli): cerca de dez adultos num fliperama, rostos visíveis, em ambiente interno. O enquadramento fica no centro. O corte do celular e o da largura 1280 ainda mostram o grupo, com o texto embaixo no degradê. A foto do Jenga saiu. A festa (Pexels 20826894) também saiu.
- **Motivo:** o fliperama é diversão presencial em grupo e continua com mais de cinco rostos nos dois cortes. A festa tinha gente junta, sem o lugar da brincadeira. O karaokê (Pexels 29298514) tem a placa e a alegria, com poucos rostos nítidos no corte largo. A foto Pexels 7429776 enquadra bem e para em quatro pessoas. A foto Pexels 31107755 tem muita gente, com máscara e crianças. Nenhuma candidata era uma escape room com grupo.
- **Onde está no código:** `OnboardingScreen` e `docs/CREDITOS_IMAGENS.md`.
- **Como trocar depois:** outra foto entra em `assets/images/onboarding/encontrar.jpg` e no crédito.

Decisões do dono do produto que o código segue agora. Cada uma pode mudar. A data é o dia em que ela foi registrada neste arquivo.

## Grupo que fecha, casa, fila e conta

- **Data:** 2026-10-30
- **Decisão:** cada sala tem um mínimo de jogadores, além da capacidade. O grupo mostra “Faltam X para fechar” até chegar nesse mínimo e, então, “Pronto para reservar”. Isso some depois que o jogo começa, e o texto “Prazo para fechar” só aparece enquanto o grupo ainda está se formando. O prazo é 24 h antes do início quando o grupo nasce com essa antecedência. Se nasce com mais de 1 h e menos de 24 h, o prazo é 1 h antes do início. Com 1 h ou menos a criação é recusada, porque esse prazo já estaria no passado. Os lembretes também nascem ao abrir Avisos, não só quando Meus grupos carrega. Grupo de exemplo sem data própria usa a mesma conta. Se o mínimo não for atingido até esse prazo, e a sessão ainda não começou, o grupo é cancelado e quem estava na cadeira recebe reembolso integral simulado, com um aviso no app. A faixa diz que o grupo não fechou, não que o organizador cancelou. Depois do início, a sessão não é reclassificada como “não fechou”. A janela de cancelamento com reembolso é a da casa (o padrão continua 2 h; o Ópera de Curitiba usa 24 h), no lugar de um número único espalhado. Não confirmar presença não conta como falta. A falta sem aviso fica para a casa marcar no futuro; esta versão não marca sozinha. A conta de três faltas em 60 dias, com pausa de 30 dias, continua valendo quando essa marca existir. Ela é provisória. Grupo cheio tem lista de espera. A vaga aberta fica reservada para a primeira pessoa da fila, que tem 2 h para aceitar ou recusar. Enquanto a oferta vale, o botão Entrar não entrega essa vaga a outra pessoa. Oferta vencida passa à próxima. Sair do grupo ou ser removido também oferece a próxima pessoa. A sala mostra o endereço de exemplo, com Google Maps e Waze. O cadastro exige aceite dos rascunhos de termos, privacidade (LGPD) e reembolso, todos marcados “a revisar juridicamente”, e a data de nascimento, que fica salva na conta de exemplo. Menor de 18 não cria conta; a frase é que menores só jogam acompanhados. A Conta liga termos, privacidade, reembolso, os dados da conta e o pedido de exclusão, que nesta versão só fica registrado e pode ser lido de novo na mesma tela. Dá para denunciar e bloquear um membro. O bloqueio vale para qualquer pessoa do grupo, não só quem criou. Quem foi bloqueado some da lista e dos cartões da Home de quem bloqueou, e não entra em grupo em que essa pessoa esteja. Avisos no app: 24 h antes, 2 h antes e quando o prazo de fechar está a menos de 6 h. A janela de 24 h não usa a constante de reembolso de 2 h. Cada tipo liga e desliga por conta. Os lembretes nascem ao abrir Avisos e quando Meus grupos carrega, fora do build da tela. O push real espera o backend; hoje o quadro é só a memória do app. Link externo (WhatsApp, mapa, Waze, notícia) abre em outra aba na web e no app correspondente no celular, por um helper só. Os estados “aguardando a casa”, “confirmada”, “recusada” e “aguardando pagamentos” existem no modelo e ainda não são acionados: a confirmação da casa e o pagamento dividido esperam o portal de parceiros.
- **Motivo:** o dono quer o esqueleto dessas regras com dados de exemplo, sem cobrar e sem o portal.
- **Onde está no código:** `GroupPhase`, `GroupRules`, `CommunityBoard`, `FakeGroupRepository`, `SignupScreen`, `LegalScreen`, `NoticeScreen` e `openExternalUrl`.
- **Como trocar depois:** o portal grava `phaseOverride`. O push ocupa o mesmo quadro de avisos. O texto jurídico substitui os rascunhos.

## Paleta Cofre de Cobre

- **Data:** 2026-10-30
- **Decisão:** o app volta ao verde-petróleo e ao cobre, na paleta Cofre de Cobre, nos tokens do `ColorScheme` do Material 3, com tema claro e tema escuro. O escuro segue o modo do sistema. O verde `#0F4C4A` é a cor principal. O cobre é `#9A4F24`, não o antigo `#B8612E`: branco em cima do cobre antigo não passava no contraste AA. O cobre colore ações secundárias, como Convidar e o botão tonal Criar grupo. O dourado `#E3A83F` (`tertiary`) é destaque de preenchimento, como o selo “Quase cheio” e o marcador de Promoções, com o texto escuro `onTertiary` por cima. Esse dourado não é cor de texto em fundo claro. Sucesso e alerta ficam em `ScapeStatusColors`. O fundo da página é o `scaffoldBackgroundColor` (`#F5F1EA` no claro); o cartão é `surface`. A Home fica com a cara de antes, sem o chip Quase cheios. Não há cor de marca solta fora desses tokens.
- **Motivo:** o dono desistiu da Noite de Mistério e pediu o desenho anterior, com um cobre que aguenta texto branco.
- **Onde está no código:** `buildAppTheme` em `lib/app/theme.dart`. `ScapeMatchApp` liga `theme`, `darkTheme` e `ThemeMode.system`.
- **Como trocar depois:** editar os dois `ColorScheme` e o `ScapeStatusColors`. As telas leem o tema, então não precisam de outro hex.

## Introdução na primeira abertura

- **Data:** 2026-10-30
- **Decisão:** substituída em 2026-11-05 pela seção “A introdução obrigatória é só do app real”. O texto abaixo vale para o desenho da tela, que não mudou. Quem abre o app pela primeira vez vê quatro telas curtas antes da Home: achar gente para completar o grupo, salas e grupos na cidade, criar um grupo e convidar, dividir e pagar a reserva. Há Pular e Próximo. Na última tela, Começar abre a Home. Pular também abre a Home e marca a introdução como vista. A segunda tela escolhe a cidade, com Curitiba como padrão, e o tipo de jogo. As duas escolhas usam as mesmas preferências da Home (`selected_city_id` e `selected_game_type`). A chave `onboarding_seen` no aparelho impede a introdução de voltar sozinha. A aba Conta, com ou sem sessão, tem “Ver introdução”. Não pede conta. Um link de convite não é interceptado: só a Home (`/`) redireciona enquanto a introdução não foi vista.
- **Motivo:** a pessoa precisa entender a proposta antes da lista, e poder pular. A cidade já existia como preferência; a introdução só a mostra no começo.
- **Onde está no código:** `OnboardingScreen`, `OnboardingStore`, o redirect de `/` em `router.dart`, o `main` que lê o store antes do primeiro frame, e o botão em `AccountScreen`.
- **Como trocar depois:** outra ordem ou outro texto fica em `OnboardingMessages`. Uma conta de verdade continua sem ser exigida aqui. Se a introdução passar a voltar para a Conta quando foi aberta de lá, o destino deixa de ser sempre `/`.

## O chip Quase cheios saiu da Home

- **Data:** 2026-10-30
- **Decisão:** o chip “Quase cheios” sai da Home, junto com o estado que só existia para ligá-lo. A janela de grupos continua como estava com o filtro desligado: cidade, busca e tipo de jogo. O selo “Quase cheio” do cartão permanece. A regra continua sendo 1 ou 2 vagas abertas (`GroupRules.almostFullMaxOpenSeats`).
- **Motivo:** a janela já é o lugar dos grupos que estão se formando. O chip repetia isso.
- **Onde está no código:** `FindGroupsSection` não tem mais o chip. O selo está em `GroupCard`. A regra está em `GroupRules.isAlmostFull`.
- **Como trocar depois:** se a janela passar a listar só os quase cheios, o filtro volta para `listByCity`, não para um chip separado.

## Sair da conta

- **Data:** 2026-10-29
- **Decisão:** a aba Conta, com sessão, tem “Sair da conta” no fim da lista. Um diálogo pergunta “Sair da conta?” e oferece Ficar ou Sair. Sair chama `AuthRepository.signOut` na instância que o app já usa. A sessão fica nula e a Conta mostra “Você saiu da conta” com Entrar, que abre o login de exemplo e, ao concluir, volta para a Conta. O e-mail `nicolas@exemplo.invalid` e a senha `senha-exemplo` entram de novo. O app continua abrindo logado como Nícolas; sair não cria outro `FakeAuthRepository` já logado. Sem sessão, a carteira e a lista da conta não aparecem. Meus grupos mostra “Entre para ver seus grupos” e não lista o usuário de exemplo. Criar grupo sem sessão abre o login e, ao entrar, volta para o formulário. O convite público continua sem conta. Recarregar a página volta logado como Nícolas: a sessão só existe na memória e o disco não guarda quem saiu.
- **Motivo:** o dono quer encerrar a sessão de exemplo e entrar de novo, sem um backend, e sem ver os grupos do usuário de exemplo enquanto está de fora.
- **Onde está no código:** `AccountScreen`, `AccountMessages`, `AuthController.signOut`, `authRepositoryProvider`, `MyGroupsScreen`, `MyGroupsViewModel`, o redirect de `/groups/new` e `afterAuthLocation`.
- **Como trocar depois:** o Supabase Auth ocupa o mesmo `signOut` e persiste a sessão. Aí um reload não volta logado sozinho, e `currentUserProvider` deixa de cair no usuário de exemplo.

## Conta: carteira, cartões e saldo

- **Data:** 2026-10-28
- **Decisão:** a lista da Conta é Perfil, Meus parceiros de jogo, Indique e ganhe, Cartões cadastrados e Ajuda. “Resgatar vale-presente” saiu. Cartões cadastrados abre uma lista vazia, “Nenhum cartão cadastrado”, e o botão Adicionar cartão só avisa que o cadastro chega em breve. Não há campo de número, validade nem código de segurança. No quadro verde da Carteira EscapeMatch há o botão Adicionar saldo, em branco com texto verde. Ele abre uma tela de preparativos com R$ 20, R$ 50, R$ 100 e outro valor, e as formas Cartão cadastrado e Pix desligadas, com “Em breve”. Confirmar fica desligado. Nada é cobrado e o saldo não muda. O saldo da carteira é o do `WalletRepository` (hoje R$ 40,00, a soma de um crédito de exemplo). Os cartões vêm do `PaymentMethodsRepository`, hoje vazio. Um método de pagamento só guarda bandeira, quatro últimos dígitos e apelido. O plano do que falta está em [PAGAMENTOS_PLANO.md](PAGAMENTOS_PLANO.md).
- **Motivo:** o dono quer o lugar da carteira e dos cartões antes do pagamento de verdade, sem coletar dado de cartão nesta versão.
- **Onde está no código:** `AccountScreen`, `PaymentMethodsBody`, `AddBalanceScreen`, `WalletRepository`, `PaymentMethodsRepository` e os providers em `lib/providers/repositories.dart`.
- **Como trocar depois:** o provider aponta para a implementação do Supabase e do gateway. A tela de confirmar passa a chamar `addBalance` com uma chave de idempotência. O cadastro de cartão passa a guardar o token do provedor, não o número.

## Ordem da Home e quadros inteiros

- **Data:** 2026-10-28
- **Decisão:** a Home, de cima para baixo, é o seletor de cidade e de jogo, a janela de grupos quase cheios (como já estava), Promoções, o carrossel de Novidades e um único carrossel de Salas. Não há mais um carrossel por tema nem a seção “Salas mais procuradas” na Home: ela repetia as salas. As rotas `/rooms/category/:category` e `/rooms/popular` continuam, para um link antigo não quebrar; a Home não aponta para elas. Cada seta (promoções, novidades e salas) anda um quadro e descansa com os quadros inteiros. A largura do quadro sai da largura visível: se só cabe um na largura desejada de 250 px, ele preenche a faixa e o vão fica fora da borda; se cabem dois, os dois dividem a faixa. Soltar o dedo alinha no quadro mais próximo. A seta some na ponta. A coluna da página continua limitada a 560 px, então numa janela de 1280 a faixa útil é cerca de 528 px e mostra dois quadros; no celular de 390, um. As promoções ganharam o título “Promoções”. O cartaz continua sem desconto de verdade.
- **Motivo:** o dono pediu essa ordem e reclamou que o quadro ficava cortado tanto na posição A quanto na B.
- **Onde está no código:** `HomeScreen`, `PromoCarousel`, `NewsSection`, `RoomsCarousel` e `ArrowCarousel` (`CarouselLayout` e a física de snap).
- **Como trocar depois:** outra ordem é a sequência em `HomeScreen`. Outra largura de quadro é `carouselPreferredItemWidth`. Se a Home passar a usar a largura inteira do desktop, o mesmo cálculo cabe mais quadros inteiros.

## Tipo de jogo no topo

- **Data:** 2026-10-28
- **Decisão:** ao lado da cidade há um seletor de tipo de jogo: Todos e Escape room. A escolha fica no aparelho, na chave `selected_game_type`, do mesmo jeito que a cidade. Ela filtra a janela de grupos, o carrossel de novidades e o carrossel de salas. O catálogo de exemplo é escape room. No seletor fechado os rótulos são Todos e Escape; a folha mantém o nome completo. A cidade é que encolhe com reticências, para o jogo não cortar.
- **Motivo:** o dono quer o mesmo filtro na janela de grupos e nas salas. Em 25/11/2026 a lista ficou só com escape room.
- **Onde está no código:** `GameTypeSelector`, `SelectedGameTypeStore`, `filterGroupsByGameType`, `filterNewsByGameType` e `filterRoomsByGameType`. O `main` lê o store antes do primeiro frame. O tipo da sala é `EscapeRoom.gameType`. O da notícia é `NewsItem.gameType`.
- **Como trocar depois:** uma fonte real preenche o mesmo id. Mudar a lista é editar `GameTypes.choices`.

## Janela de grupos na Home

- **Data:** 2026-10-28
- **Decisão:** os grupos formados voltam para a abertura, numa janela que encolhe até o conteúdo e no máximo cabe cerca de um cartão e o começo do seguinte. A barra de rolagem vertical só aparece quando os cartões não cabem. Um arrasto que passa do fim ou do começo da janela continua na página. Curitiba tem grupos quase cheios a mais, de exemplo, para essa barra existir no protótipo. As promoções ficam logo abaixo dessa janela — ver “Ordem da Home e quadros inteiros”.
- **Motivo:** a compressão tinha tirado os grupos e empurrado as promoções para fora da vista. A janela devolve os grupos sem ocupar a página inteira.
- **Onde está no código:** `FindGroupsSection` (`groupWindowMaxHeight`, alto o bastante para o cartão inteiro) e os grupos extras em `sample_data.dart`.
- **Como trocar depois:** o teto da janela é a constante `groupWindowMaxHeight`. Um feed real substitui os grupos extras.

## Entrada livre no grupo

- **Data:** 2026-10-27
- **Decisão:** entrar num grupo é imediato. O organizador não aprova nem recusa a pessoa. Se há vaga e a pessoa ainda não está no grupo, a vaga é dela.
- **Motivo:** a dor desta versão é achar gente para jogar, não administrar um convite. Uma fila de aprovação atrasaria o único gesto da tela de detalhe.
- **Onde está no código:** `GroupRepository.join` insere o participante na hora. Não existe estado “pendente”.
- **Como trocar depois:** se um grupo passar a pedir aprovação, o `join` deixa de inserir o membro e passa a gravar um pedido. A função `join_group` do rascunho em [SUPABASE_ESQUEMA.md](SUPABASE_ESQUEMA.md) teria de criar esse pedido em vez do membro, e a tela precisaria de um estado “aguardando”. Até lá, a função insere direto.

## Quase cheios

- **Data:** 2026-10-27
- **Decisão:** “Quase cheios” significa que ainda dá para entrar e faltam 1 ou 2 vagas. O 2 não fica espalhado pelo código: é a constante `GroupRules.almostFullMaxOpenSeats`.
- **Motivo:** o filtro é para quem quer um grupo que está perto de fechar, não para listar todo mundo. O dono pediu 1 ou 2, com a porta aberta para mudar o número sem reescrever a regra.
- **Onde está no código:** `lib/features/groups/domain/group_rules.dart`. O selo “Quase cheio” do cartão usa essa constante. O chip da Home saiu em 2026-10-30.
- **Como trocar depois:** alterar `almostFullMaxOpenSeats`. Os testes que fixam o valor 2 vão falhar de propósito, para a mudança ser vista. O texto “1 ou N” acompanha a constante. Um limite diferente de 2 pode pedir uma frase melhor (por exemplo “até N vagas”).

## Um grupo por sala e horário

- **Data:** 2026-10-27
- **Decisão:** não podem existir dois grupos na mesma sala com o mesmo horário de início. A pessoa vê a frase: “Já existe um grupo nessa sala nesse horário. Escolha outro horário.”
- **Motivo:** duas turmas na mesma sala no mesmo minuto não têm onde jogar. O horário é o relógio da sessão, não um id interno de slot, para dois registros com a mesma hora também conflitarem.
- **Onde está no código:** `GroupRules.roomAndTimeTaken`, recusado de novo em `FakeGroupRepository.create` com `CreateGroupFailureReason.duplicateSession`. A frase fica em `CreateGroupScreen`.
- **Como trocar depois:** se a casa passar a aceitar mais de um grupo no mesmo horário (duas salas físicas com o mesmo nome, ou uma lista de espera), a regra sai de `GroupRules` e do índice único `(room_id, starts_at)` do rascunho Supabase. A mensagem da tela sai junto.

## Usuário atual fictício

- **Data:** 2026-10-27
- **Decisão:** o nome “Você” não está escrito dentro do repositório de grupos. Ele é o usuário atual fictício devolvido por `currentUserProvider`, pronto para ser trocado por login.
- **Motivo:** o app ainda não tem conta, mas o lugar do usuário precisa existir antes, senão o nome fica cravado em cada chamada de entrar e de criar.
- **Onde está no código:** `CurrentUser` em `lib/features/account/domain/current_user.dart` e o provider em `lib/features/account/presentation/current_user_provider.dart`. O valor de exemplo é `sampleCurrentUser` (id `user-local`). Em 2026-10-28 o nome de exemplo passou de “Você” para “Nícolas”, para a aba Conta cumprimentar a pessoa. Criar grupo e entrar no grupo leem esse provider e mandam o id e o nome para o repositório. O id do participante (a cadeira) continua separado do id do usuário. A frase “Você está neste grupo” continua sendo texto da interface, não o nome.
- **Como trocar depois:** o provider passa a ler a sessão de verdade (Supabase Auth ou outro) e devolve o mesmo `CurrentUser`, com o id da conta e o nome do perfil. As telas e o `FakeGroupRepository` não precisam conhecer o login. No banco, `group_members.user_id` guarda esse id. A frase “Você está neste grupo” é texto da interface, não o nome da pessoa, e pode continuar.

## O criador exclui o grupo, não sai dele

- **Data:** 2026-10-27
- **Decisão:** quem criou o grupo não tem “sair”. Para desfazer a própria presença, exclui o grupo, e só enquanto a sessão não começou. Não há transferência de organizador nesta versão. Excluir cancela o evento para todo mundo que ainda está no grupo e devolve o pagamento simulado integral, mesmo que falte menos de 2 horas, porque o cancelamento é do organizador. O grupo some da busca e continua em Meus grupos, na aba Cancelados, com o reembolso. O horário da sala volta a ficar livre.
- **Motivo:** um grupo sem organizador fica sem ninguém para excluir ou editar. Transferir a cadeira de criador pede uma escolha de sucessor que esta versão não tem. O reembolso integral evita punir quem só entrou porque o organizador marcou o jogo.
- **Onde está no código:** `GroupRules.refundForOrganizer`, `FakeGroupRepository.deleteGroup` e `LeaveGroupFailureReason.creatorMustDelete`. O botão “Excluir grupo” só aparece para o criador. A frase do diálogo está em `GroupMessages.deleteBody`.
- **Como trocar depois:** para permitir transferência, o `leave` do criador passa a exigir um `newCreatorUserId` e só então tira a cadeira antiga. A função SQL `delete_group` do rascunho ganharia uma irmã `transfer_group`. Até lá, o criador exclui.

## Reembolso simulado na saída voluntária

- **Data:** 2026-10-27
- **Decisão:** sair com 2 horas ou mais de antecedência devolve o pagamento simulado. Sair com menos de 2 horas não devolve. Exatamente 2 horas ainda devolve. Entrar numa sessão que começa em menos de 2 horas e depois sair também não devolve: a conta é o instante da saída contra o início, não o instante da entrada. O limite é `GroupRules.refundDeadline`. O “agora” vem de um `Clock` injetável (`clockProvider`). Não há `DateTime.now` espalhado; só `SystemClock` lê o relógio do aparelho. O diálogo lê o relógio na hora em que abre. Quem decide o reembolso é o repositório, de novo, na confirmação. Se o relógio andou com o diálogo aberto e o resultado for outro, a tela avisa que o horário mudou e diz o que foi registrado.
- **Motivo:** o dono pediu um aviso antes de confirmar, e testes que não dependem do minuto em que a suíte roda. Uma constante única deixa o texto da tela e a regra no mesmo número. O diálogo não pode travar o resultado, senão um aviso de reembolso vira mentira quando o prazo vence com ele aberto.
- **Onde está no código:** `GroupRules.refundsOnParticipantCancel` e `refundForParticipantCancel`. O diálogo está em `GroupDetailScreen._leave`. O repositório calcula de novo na hora da saída. A frase de divergência é `GroupMessages.leavePreviewChanged`.
- **Como trocar depois:** mudar `refundDeadline`. Os testes que fixam 2 horas, 1 minuto a mais e 1 minuto a menos falham de propósito. Se a casa passar a reembolsar por percentual, a função devolve um valor em centavos em vez de sim ou não, e o diálogo mostra esse valor.

## Sair do grupo é definitivo

- **Data:** 2026-10-27
- **Decisão:** quem saiu, ou foi removido, não entra de novo naquele grupo. A vaga abre para outra pessoa. O histórico da saída (reembolsado ou sem reembolso) fica na cadeira, para Meus grupos.
- **Motivo:** reentrar apagaria o reembolso que a pessoa acabou de ver, ou criaria duas cadeiras da mesma conta. Uma cadeira só, fechada, é mais simples de explicar.
- **Onde está no código:** `JoinFailureReason.membershipClosed`. A frase é “Você já saiu deste grupo e não pode entrar de novo.”
- **Como trocar depois:** o `join` reabre a cadeira cancelada, zera o reembolso e marca o pagamento simulado de novo. A frase sai da tela.

## Não entrar em grupo que já começou

- **Data:** 2026-10-27
- **Decisão:** no instante do início, ou depois, ninguém novo entra e ninguém cria grupo naquele horário. A sessão que já terminou sai da busca e vai para Passados. Uma sessão em andamento continua visível, sem o botão de entrar. Confirmar presença ainda pode, até a sessão terminar, inclusive depois de começar. Sair depois de começar não reembolsa. O criador não exclui nem remove ninguém depois que a sessão começou.
- **Motivo:** chegar no meio do jogo não cabe numa sala que já fechou a porta. Esconder o grupo no minuto em que começa tiraria a tela de quem já está nele.
- **Onde está no código:** `GroupRules.hasStarted` e `hasEnded`. `listByCity` esconde cancelados e encerrados. Criar num horário passado devolve “Esse horário já passou. Escolha um horário que ainda não começou.”
- **Como trocar depois:** se a casa aceitar entrada atrasada, `hasStarted` deixa de bloquear o `join` e o botão volta. O encerramento pode passar a usar só a data, sem a duração.

## Depois que a sessão começou, o criador não desfaz o grupo

- **Data:** 2026-10-27
- **Decisão:** no instante do início, ou depois, o criador não exclui o grupo e não remove participante. A tela mostra “A sessão já começou.” e esconde esses botões. O repositório recusa mesmo assim, com `sessionStarted`. Sessão já encerrada continua recusada com `sessionEnded`. Antes do início, excluir e remover seguem com reembolso integral do organizador.
- **Motivo:** com a sessão em andamento, cancelar a sala ou tirar alguém no meio do jogo apaga o que já está acontecendo. O plano se desfaz antes de começar; depois disso o grupo fica até terminar.
- **Onde está no código:** `FakeGroupRepository.deleteGroup` e `removeMember`, `GroupMessages.sessionAlreadyStarted`, e a barra do detalhe.
- **Como trocar depois:** tirar a checagem `hasStarted` desses dois métodos e voltar a mostrar Excluir e Remover até a sessão terminar. A frase sai da tela.

## Uma pessoa, um horário

- **Data:** 2026-10-27
- **Decisão:** a mesma conta não fica em dois grupos cujos intervalos se cruzam. O intervalo é `[início, início + duração)`. Encerrar exatamente quando o outro começa não conta como cruzamento. Cadeira cancelada e sessão já encerrada não bloqueiam. Vale para entrar e para criar.
- **Motivo:** a pessoa não joga duas salas ao mesmo tempo. O limite é dela, não da sala: salas diferentes no mesmo minuto continuam podendo ter grupos de gente diferente.
- **Onde está no código:** `GroupRules.sessionsOverlap`. A frase ao entrar é “Você já está em outro grupo nesse horário. Saia dele ou escolha outro horário.” Ao criar, “Escolha um horário que não se sobreponha.”
- **Como trocar depois:** se o produto passar a permitir lista de espera ou dois papéis, a checagem sai do `join` e do `create`. O teste de sobreposição deixa de esperar recusa.

## Presença, pagamento e reembolso são simulados

- **Data:** 2026-10-27
- **Decisão:** cada cadeira tem um estado: entrou, presença confirmada ou cancelou. Confirmar presença não é obrigatório para jogar; é um registro. O criador também confirma a própria. Todo mundo que entra fica com pagamento simulado “pago”. O preço é fictício, por pessoa, copiado da sala no momento do grupo, em centavos. Não há cobrança real. O reembolso é “reembolsado” ou “sem reembolso”, com o motivo. Remover um participante é decisão do organizador e reembolsa integral, com a mesma regra da exclusão do grupo.
- **Motivo:** o dono quer o fluxo logístico completo antes de ligar um provedor de pagamento. O preço na sala, copiado para o grupo, evita que uma mudança futura de tabela reescreva o que a pessoa “pagou”.
- **Onde está no código:** `AttendanceStatus`, `PaymentStatus`, `RefundStatus`, `RefundReason`. O preço nasce em `EscapeRoom.priceCents` e vai para `Group.priceCents`. A contagem de presenças confirmadas aparece no cartão e no detalhe.
- **Como trocar depois:** o `join` deixa de marcar `paid` na hora e passa a esperar a confirmação de um provedor. Os estados de reembolso continuam os mesmos; muda quem os grava. Se confirmar presença passar a ser obrigatório, o detalhe esconde o jogo até `confirmed`.

## Meus grupos

- **Data:** 2026-10-27
- **Decisão:** Meus grupos é a aba da direita na barra inferior, não um cartão da Home. Dentro dela ficam três abas: Próximos, Passados e Cancelados. Entram grupos criados e grupos em que a pessoa entrou. Próximos são cadeiras ainda ativas cuja sessão não terminou, inclusive a que já começou. Passados são sessões que já terminaram e não foram canceladas, com a pessoa ainda na cadeira. Cancelados são grupo excluído, saída voluntária ou remoção pelo organizador, mesmo que a sessão também já tenha acabado. Cada aba tem a própria lista e o próprio texto de vazio.
- **Motivo:** a busca é para achar vaga. O histórico da pessoa, inclusive o reembolso, não pode sumir quando o grupo sai da lista da cidade. Misturar sessão encerrada com cancelamento na mesma aba escondia o motivo de cada linha.
- **Onde está no código:** rota `/groups/mine`, segundo ramo do `StatefulShellRoute`, `MyGroupsScreen`, `splitMyGroups` e `GroupRules.bucketForMember`. A separação das três listas não mudou.
- **Como trocar depois:** uma aba “Em andamento” usaria `hasStarted` sem `hasEnded` e sairia de Próximos. Voltar a juntar Passados e Cancelados é desfazer `bucketForMember` num único “não é próximo”.

## Editar o grupo

- **Data:** 2026-10-27
- **Decisão:** o criador edita o número de pessoas desejado e uma observação. O número não fica abaixo das vagas ocupadas, não fica abaixo de 2 e não passa da capacidade da sala. Ocupadas é um número só, `Group.occupiedSpots`: o maior entre `filledSpots` e as cadeiras que ainda ocupam lugar. A tela e o repositório leem esse número. A observação tem no máximo 280 caracteres, já sem espaços nas pontas. Não se edita grupo cancelado nem sessão encerrada.
- **Motivo:** o tamanho pedido na criação erra, e o grupo precisa de um lugar curto para “chegar 15 minutos antes” sem virar um chat. Dois cálculos de “quem já entrou” fariam o stepper aceitar um tamanho que o repositório recusa.
- **Onde está no código:** `Group.occupiedSpots`, `GroupRules.validateTotalSpots`, `GroupRules.maxNoteLength` e `FakeGroupRepository.edit`.
- **Como trocar depois:** se a observação virar mensagem para cada pessoa, ela sai do grupo e vira uma tabela de avisos. O teto de 280 caracteres muda na constante.

## Convite do grupo

- **Data:** 2026-10-28
- **Decisão:** cada grupo tem Convidar na tela do grupo, nos cartões da busca e em Meus grupos. A folha mostra a mensagem (sala, casa, cidade, data e hora, vagas restantes e o link), Copiar link, WhatsApp (`https://wa.me/?text=...`) e Compartilhar. Compartilhar usa a Web Share API no navegador quando ela existe; nos testes e onde ela falta, a folha avisa para copiar a mensagem. O cartão visual (sala, casa, cidade, horário, vagas e a marca) aparece na folha. Enviar esse cartão como imagem fica para depois: na web isso não é estável, então o convite que viaja é o texto com o link. O link é `/convite/:groupId`, com a URL sem `#`. O GitHub Pages já publica o `index.html` também como `404.html`, então o caminho abre o app. Quem abre sem sessão vê o grupo inteiro, só para ler, inclusive os nomes de “Quem vai”. Mostrar essa lista sem conta é decisão provisória de privacidade. Participar sem sessão grava o id em `pending_group_id` e abre Entrar, com Fazer cadastro embaixo. O `main` chama `PendingInviteStore.load` antes do primeiro frame, então recarregar a página entre Participar e o cadastro não perde a intenção. Login e cadastro são fictícios, atrás de `AuthRepository`. Ao terminar o cadastro ou um login, a intenção é consumida e a pessoa entra na hora, com as regras que já existem. Se a vaga acabou, a mensagem diz isso e a intenção some. Quem já está na sessão entra direto. O app publicado abre logado com o usuário de exemplo do `FakeAuthRepository`. Sair encerra essa sessão — ver “Sair da conta”. A regra de o criador não remover nem excluir depois que a sessão começou não muda.
- **Motivo:** o dono quer mandar o grupo e deixar a pessoa entrar pelo link, sem cobrar e sem um backend ainda.
- **Onde está no código:** `groupLink`, `inviteMessage`, `InviteScreen`, `showInviteSheet`, `PendingInviteStore`, `AuthRepository` e `consumePendingInvite`.
- **Como trocar depois:** ver [CONVITES_PLANO.md](CONVITES_PLANO.md).

## Link do grupo

- **Data:** 2026-10-27
- **Decisão:** atualizada em “Convite do grupo”. Antes, o detalhe só copiava `/groups/:id`. No navegador, a URL usa o `<base href>` (por exemplo `/scapematch/`) e a rota `/convite/:id`, sem repetir a página que está aberta.
- **Motivo:** a rota já existe. Copiar é o bastante para mandar o grupo no chat, sem pedir permissão de compartilhamento nativo.
- **Onde está no código:** `groupLink` em `lib/core/sharing/group_link.dart`.
- **Como trocar depois:** trocar a função por `Share.share` quando o app for para as lojas. A rota continua a mesma.

## Horários de exemplo relativos a agora

- **Data:** 2026-10-27
- **Decisão:** os dois grupos de exemplo de cada cidade não usam mais uma data fixa de novembro. O quase cheio começa 90 minutos depois do “agora” do app, para o dono testar a saída sem reembolso. O outro começa 3 dias e 6 horas depois, para testar a saída com reembolso. Cada sala continua com pelo menos quatro horários futuros livres o bastante para criar grupo, mais um horário já passado. Os dois grupos de uma cidade não se sobrepõem e não ocupam a mesma sala.
- **Motivo:** uma data fixa em novembro fica o tempo todo fora da janela de 2 horas, e o dono não consegue ver o aviso de sem reembolso. Voltar a ocupar todos os horários impediria criar grupo.
- **Onde está no código:** `buildSampleDatabase({required DateTime now})`, chamado com `clockProvider` em `fakeDatabaseProvider`.
- **Como trocar depois:** quando o catálogo for real, esta função sai. O `Clock` fica, porque a regra de 2 horas continua.

## A Home é a busca, com o feed embaixo

- **Data:** 2026-10-27
- **Decisão:** a tela inicial deixa de ser três cartões grandes. Em cima fica a busca de grupo, mais curta: cidade bem visível, campo “Buscar sala ou casa”, filtro Quase cheios, atalho Criar grupo e cartões de grupo com menos linhas. Logo abaixo, o feed de novidades. Os dois seguem a mesma cidade. A cidade inicial, quando não há escolha salva, é Curitiba — ver “Sem cidade salva, a Home abre em Curitiba”. A lista nunca junta o Brasil inteiro. A rota antiga `/groups` volta para `/`.
- **Motivo:** o dono pediu a busca na própria Home, comprimida, e o feed no mesmo scroll. Um destino separado para “encontrar grupo” repetiria a tela.
- **Onde está no código:** `HomeScreen`, `FindGroupsSection`, `NewsSection`. O texto da busca filtra em memória (`filterGroupsByText`); não cria outro método no `GroupRepository`. O cartão da lista não mostra mais preço, presenças confirmadas nem a barra de progresso. Isso continua no detalhe e em Meus grupos.
- **Como trocar depois:** se a busca voltar a ser uma tela só dela, a seção sai da Home e a rota `/groups` deixa de redirecionar. Se o preço precisar aparecer no cartão, ele volta para `GroupCard`. O atalho Criar grupo pode sair se a barra ganhar um botão de criar.

## Barra inferior: Home à esquerda, Meus grupos à direita

- **Data:** 2026-10-27
- **Decisão:** a barra começou com dois destinos, nesta ordem: Home, Meus grupos. A ordem final daquele dia foi Home à esquerda e Meus grupos à direita. O dono mudou de ideia no mesmo dia: a primeira versão desta decisão punha Meus grupos à esquerda. O app continua abrindo na Home. Cada aba guarda o próprio scroll. Criar grupo, o detalhe do grupo e o detalhe da notícia abrem por cima da barra, com voltar. O rótulo da aba é “Home”, a palavra que o dono usou. A terceira aba, Conta, entrou em 2026-10-28 — ver “Aba Conta”.
- **Motivo:** Meus grupos precisava de um lugar fixo, sem misturar o histórico com a busca. Duas abas bastam para o que existe hoje. A posição à direita foi o pedido final do dono.
- **Onde está no código:** `StatefulShellRoute.indexedStack` em `lib/app/router.dart` e `AppShell`. O ramo 0 é `/` (Home). O ramo 1 é `/groups/mine`.
- **Como trocar depois:** uma aba nova entra como outro `StatefulShellBranch`, na posição em que deve aparecer. Se o nome da aba passar a ser “Início”, muda o `label` da `NavigationDestination`.

## Novidades com gênero

- **Data:** 2026-10-28
- **Decisão:** o cartão de novidade da Home mostra título, resumo curto, etiqueta de gênero e data. A data é o relativo que o app já usava (“há 2 h”) mais o dia e o mês (“27 out”). O gênero usa o mesmo id do seletor de jogo. O chip mostra o nome completo, Escape room. As notícias de exemplo são escape room. A tela “Ver tudo” segue filtrando por cidade e pela categoria (novas salas, horários, promoções, eventos), não pelo tipo de jogo. Uma fonte real preenche o mesmo `NewsItem`, inclusive `gameType`.
- **Motivo:** o dono pediu a etiqueta de gênero e a data no cartão.
- **Onde está no código:** `NewsItem.gameType`, `buildSampleNews`, `homeNewsProvider` e `_NewsStripCard`.
- **Como trocar depois:** apontar `newsRepositoryProvider` para a fonte real. Se “Ver tudo” também passar a respeitar o jogo, o filtro entra em `NewsFeedViewModel`.

## Feed de notícias fictícias

- **Data:** 2026-10-27
- **Decisão:** o feed lê `NewsRepository`. Hoje isso é o `FakeNewsRepository`, com notícias inventadas e datas relativas ao `clockProvider`. O modelo é `NewsItem`: id, título, resumo, categoria, casa, cidade, imagem, data, link de origem opcional e tipo de fonte (site, Instagram ou curadoria). Há dez notícias em Curitiba e mais algumas em São Paulo, Rio de Janeiro, Belo Horizonte e Porto Alegre. O chip “Todas” começa selecionado. Os outros chips são Novas salas, Horários, Promoções e Eventos. Tocar de novo num chip de categoria não tira o filtro; “Todas” tira. A ordem é a mais recente primeiro. Ranking, nesta versão, entra como Evento, porque não há um quinto chip. Tocar no cartão abre um detalhe simples. O link de origem aparece como texto e o app não abre o navegador. Duas notícias de Curitiba não usam arquivo: a grade de sexta desenha o ícone da categoria, e o combo de café desenha um degradê com xícara (`NewsIllustration.coffee`), porque a foto da biblioteca não combina com essa história. As duas escrevem “Ilustração fictícia” na imagem. O rótulo de acessibilidade da figura é o título da notícia. Trocar cidade ou chip não pisca o spinner: `skipLoadingOnReload` mantém o que já estava na tela. O spinner aparece na primeira carga.
- **Motivo:** o dono pediu o feed agora, com dados caprichados, e a troca por uma fonte real sem mexer na tela. Abrir um link fictício levaria a um endereço que não existe. Um quinto chip de ranking esperaria uma categoria que ele não listou.
- **Onde está no código:** `lib/features/news/`. A lista passa por `filterNews`. As imagens ficam em `assets/images/news/`. O provider é `newsRepositoryProvider`.
- **Como trocar depois:** apontar `newsRepositoryProvider` para uma classe que implementa `NewsRepository`. A imagem pode ser um asset ou uma URL `http(s)`; o widget `NewsArtwork` já trata os dois, e o vazio continua no degradê. Se o link passar a abrir, a troca é no detalhe, não no modelo. Um chip de ranking seria um valor novo em `NewsCategory`.

## A imagem da notícia não prende a tela ao asset

- **Data:** 2026-10-27
- **Decisão:** o campo `image` é um texto opcional. Caminho `assets/...` desenha um asset. URL `http` ou `https` desenha a rede. Qualquer outro valor, ou vazio, vira a ilustração gerada. Os exemplos usam só assets e vazios. Nenhum exemplo chama a rede. Os JPEG de `assets/images/news/` têm cerca de 800 px de largura e qualidade perto de 75, cada um abaixo de 150 KB. `NewsArtwork` decodifica com `cacheWidth` 800. O `semanticLabel` é o título, não a frase “Ilustração fictícia”.
- **Motivo:** uma fonte real vai mandar URL. Se o campo se chamasse só “asset”, a tela teria de mudar no dia da troca. Arquivo grande demais pesa no repositório e na web sem ganho visível no cartão, que cabe em menos de 560 px.
- **Onde está no código:** `NewsItem.image`, `NewsIllustration` e `NewsArtwork`.
- **Como trocar depois:** o repositório real preenche `image` com a URL pública que a casa autorizou. Foto de marketing continua sujeita à seção de termos em [DADOS_REAIS.md](DADOS_REAIS.md). Um ícone novo entra em `NewsIllustration` e no `switch` de `NewsArtwork`.

## A busca da Home zera quando a Home sai da árvore

- **Data:** 2026-10-27
- **Decisão:** `groupSearchQueryProvider` é autoDispose. O provider da lista já filtrada (`filteredGroupsProvider`) também é, senão ele seguraria a busca viva para sempre e a Home recriada mostraria a lista filtrada com o campo vazio. Trocar para a aba Meus grupos não apaga o texto: o `IndexedStack` do shell mantém a Home montada, e o campo de texto vive nela. Preservar a busca ao trocar de aba é o comportamento desejado. Se a Home sair da árvore, a busca zera.
- **Motivo:** a busca é estado da tela, não um filtro global. AutoDispose acompanha os outros providers de tela. Deixar o provider comum faria o texto sobreviver a uma Home que já foi destruída, sem o campo mostrar esse texto.
- **Onde está no código:** `groupSearchQueryProvider` e `filteredGroupsProvider` em `find_groups_view_model.dart`.
- **Como trocar depois:** se a busca precisar sobreviver mesmo com a Home fora da árvore, os dois providers deixam de ser autoDispose e o campo passa a ler o texto guardado ao abrir.

## Criar grupo abre o detalhe no lugar do formulário

- **Data:** 2026-10-27
- **Decisão:** depois que o grupo nasce, o detalhe substitui o formulário. O voltar vai para a Home. O formulário preenchido não fica na pilha.
- **Motivo:** voltar para o formulário deixava o mesmo envio disponível, e a pessoa criava um grupo duplicado sem querer.
- **Onde está no código:** `CreateGroupScreen._submit`, com `pushReplacement`.
- **Como trocar depois:** se o formulário precisar continuar atrás do detalhe, a chamada volta a ser `push`.

## Criar grupo também atualiza Meus grupos

- **Data:** 2026-10-27
- **Decisão:** toda mudança de grupo invalida a busca e Meus grupos. Criar, entrar, sair, cancelar (excluir o grupo), confirmar presença, remover participante e editar. O detalhe já fazia isso em `_publish`. Criar grupo passou a fazer o mesmo. A aba fica montada no `StatefulShellRoute`, então o provider não se recria sozinho.
- **Motivo:** abrir Meus grupos, voltar à Home e criar um grupo deixava a aba com a lista antiga. A pessoa só via o grupo novo se a aba tivesse sido descartada.
- **Onde está no código:** `CreateGroupViewModel.submit` e `GroupDetailViewModel._publish`.
- **Como trocar depois:** se Meus grupos deixar de ficar montada, a invalidação continua correta. Um provider que escuta o repositório no lugar de `invalidate` pode substituir as duas chamadas.

## Detalhe da notícia aberto direto tem volta para a Home

- **Data:** 2026-10-27
- **Decisão:** `/news/:id` aberto sem pilha (deep link, ou `go`) mostra um botão que leva para a Home. Se a pessoa chegou pelo cartão, o voltar normal continua, porque há pilha.
- **Motivo:** sem pilha o AppBar não desenha voltar, e a notícia ficava sem saída.
- **Onde está no código:** `NewsDetailScreen`, botão `AppKeys.newsBackHome`.
- **Como trocar depois:** se o detalhe passar a abrir dentro do shell, o botão sai e a barra inferior volta a ser o caminho.

## Sem cidade salva, a Home abre em Curitiba

- **Data:** 2026-10-27
- **Decisão:** quando não há cidade salva, a cidade padrão é Curitiba, a primeira cidade do produto. Ela já entra selecionada na primeira abertura. O seletor continua visível para trocar. Uma escolha salva prevalece sobre Curitiba. A escolha é gravada com `shared_preferences` (na web, o localStorage do navegador), na chave `selected_city_id`. A ausência da chave, ou um valor vazio, significa Curitiba. O padrão não é gravado sozinho: só a troca feita pela pessoa. O valor é lido antes do primeiro frame, para a Home não piscar o aviso de escolher cidade.
- **Motivo:** no site publicado, abrir o app no celular sem cidade escolhida mostrava só “Escolha a cidade acima para ver os grupos / as novidades”. O feed não aparecia. O dono esperava ver Curitiba, como nos prints.
- **Onde está no código:** `SelectedCityStore` e `SelectedCityController`. O `main` chama `load` e coloca o store no `selectedCityStoreProvider` antes do `runApp`. `FindGroupsSection` e `NewsSection` leem essa cidade e não têm mais o aviso de cidade vazia.
- **Como trocar depois:** outra cidade padrão é a constante usada em `SelectedCityStore.resolve` (`SampleIds.curitiba`). Se a escolha passar a viver na conta, o store lê o perfil em vez do `shared_preferences`. A chave antiga pode ser ignorada.

## Salas em carrosséis na Home

- **Data:** 2026-10-28
- **Decisão:** substituída no mesmo dia pela seção “Ordem da Home e quadros inteiros”. O texto abaixo descreve a versão anterior. A Home mostrava as salas de escape da cidade selecionada em carrosséis horizontais, um por tema: Terror, Mistério, Aventura, Sci-fi, Steampunk e Egito. Tema sem sala na cidade não aparece. Cada seção tem o título e “Ver tudo”. O cartão tem a foto do tema, o nome da sala, o nome da casa, um pino desenhado no app (verde e cobre, não um emoji) com o nome da cidade, e dois botões: “Achar grupo” e “Criar grupo”. Achar grupo abre a lista de grupos daquela sala na cidade atual. Criar grupo abre o formulário com a casa e a sala já preenchidas; o horário continua vazio. A ordem da Home é: cidade, busca compacta de grupos, carrosséis de salas, feed de novidades. A busca continua acima porque achar gente para jogar segue sendo o gesto principal. Os carrosséis ficam no meio, antes das notícias, para a pessoa ver salas e em seguida o que mudou na cidade. A faixa do carrossel tem a altura do cartão mais alto daquele tema, já com o tamanho da fonte, sem uma faixa vazia fixa. No cartão, o pino e a cidade ficam à esquerda e os botões à direita, com o texto no tamanho desenhado e alvo de toque de pelo menos 48 px de altura. Se pino, cidade e botões não couberem na mesma linha, os botões descem para a linha de baixo; se os dois botões também não couberem lado a lado, um fica embaixo do outro. Cada tema que aparece numa cidade tem pelo menos duas salas, para o carrossel rolar. O botão “Criar grupo” da lista da sala não reutiliza a chave do cartão. Os ícones da barra e da Conta não repetem o nome que o texto ao lado já anuncia.
- **Motivo:** o dono pediu a descoberta no estilo de carrosséis, sem tirar a busca nem o feed. As fotos reaproveitam as figuras fictícias do feed. Aventura ganhou um arquivo novo em `assets/images/rooms/`, porque não havia uma figura desse tema. Tudo continua inventado.
- **Onde está no código:** `RoomCategory` em cada `EscapeRoom` de `sample_data.dart`. A Home usa `RoomCarouselsSection` e `roomCardHeight`. “Ver tudo” é `/rooms/category/:category`. “Achar grupo” é `/rooms/:roomId/groups`. “Criar grupo” do cartão é `/groups/new?roomId=`. O da lista da sala usa `AppKeys.roomGroupsCreate`. O pino é `ScapePinIcon`.
- **Como trocar depois:** um tema novo entra no enum, na ordem, no rótulo e na foto. Se a busca passar a ficar abaixo dos carrosséis, a troca é a ordem dos widgets em `HomeScreen`. Se a foto passar a ser por sala, o cartão deixa de ler `roomCategoryImage`.

## A Home começa pelos carrosséis

- **Data:** 2026-10-28
- **Decisão:** a ordem desta seção foi substituída no mesmo dia por “Ordem da Home e quadros inteiros”. O que segue vale para o que não mudou: o topo da Home fica baixo: “EscapeMatch” e a cidade na mesma linha, o aviso de dados de exemplo é um chip pequeno alinhado à esquerda, e não uma barra da largura da tela. A busca fica larga o bastante para o texto “Buscar sala ou casa”; quando essa linha não cabe, Criar grupo vira um botão + com o nome acessível “Criar grupo”. O chip Quase cheios continua abaixo. O subtítulo longo sai. A lista de grupos fica numa janela de altura fixa logo abaixo da busca. A barra de rolagem só aparece quando os cartões passam dessa altura. A busca, o chip Quase cheios, a cidade e o tipo de jogo filtram essa lista. Logo abaixo vêm os carrosséis, nesta ordem: Novidades (primário, no lugar em que o primeiro tema ficava), os dois primeiros temas com sala (secundários; em Curitiba, Terror e Mistério), o carrossel de promoções sem título de seção (só o flyer, setas e pontos), os temas restantes (terciários) e Salas mais procuradas. A ordem fictícia de procura está em `popularRoomRank`. Todo carrossel tem setas Anterior e Próximo, que somem na ponta e avançam com animação, além do arraste. Novidades, temas e Salas mais procuradas avançam a largura visível. As promoções avançam um flyer por vez (o cartaz mais o vão), para não pular um cartaz. Os pontos são um por parada que a seta alcança, contados pela largura do flyer desde o primeiro frame, e o último acende quando a faixa chega ao fim. Setas e pontos se recalculam quando a tela ou a fonte mudam. Novidades, temas e Salas mais procuradas têm “Ver tudo”. As promoções são quatro flyers fictícios e não aplicam desconto. Na tela de 390×844, com a barra inferior e sem inset extra de status, a faixa de Novidades cabe inteira. O Terror entra cortado: a foto e o título da primeira sala já aparecem. Isso passa de um terço do bloco, porque os botões do cartão ficam abaixo do título.
- **Motivo:** o dono pediu a densidade de apps como o Sympla e a Buser: o que se descobre (novidades e salas) entra na primeira tela, e a busca não empurra isso para baixo com uma lista longa.
- **Onde está no código:** `HomeScreen`, `NewsSection`, `RoomThemeSpan`, `PromoCarousel`, `PopularRoomsSection`, `ArrowCarousel` e `FindGroupsSection`. “Ver tudo” de novidades é `/news`. O das salas mais procuradas é `/rooms/popular`.
- **Como trocar depois:** outra ordem é a sequência em `HomeScreen`. Um ranking real substitui `popularRoomRank`. Se a promoção passar a valer no preço, o flyer deixa de ser só imagem e o repositório de grupos aplica a regra.

## Aba Conta

- **Data:** 2026-10-28
- **Decisão:** a lista e a carteira desta seção foram atualizadas em “Conta: carteira, cartões e saldo”. O que segue vale para o resto: a barra fica Home, Meus grupos, Conta. A Conta cumprimenta com “Olá,” e o nome do usuário atual. O exemplo é “Olá, Nícolas”. A engrenagem no topo abre Configurações. Cada destino é uma tela curta que diz que o dado é de exemplo. Nada disso cobra, paga ou grava um perfil de verdade.
- **Motivo:** o dono pediu um lugar de conta no espírito de um app de passagens, com o visual do EscapeMatch e os nomes adaptados (viajantes viram parceiros de jogo).
- **Onde está no código:** ramo 2 do `StatefulShellRoute` (`/account`), `AccountScreen` e `AccountDestinationScreen`. O nome vem de `currentUserProvider`.
- **Como trocar depois:** login de verdade substitui o provider. O saldo e os cartões seguem o plano em [PAGAMENTOS_PLANO.md](PAGAMENTOS_PLANO.md). Os textos de “fictício” saem dessas telas.

## Customer que sumiu da conta e o tipo da empresa

- **Data:** 2026-11-13
- **Decisão:** se o customer salvo do jogador responde 404 ou vem com `deleted`, a cobrança e a tokenização criam outro customer na conta PagBank atual, gravam o id novo e desativam os cartões do id antigo. O jogador vê “Este cartão não vale mais nesta conta. Cadastre o cartão de novo.” A desativação acontece antes de trocar o id no perfil. Duas chamadas ao mesmo tempo gravam o id com `where pagbank_customer_id = id anterior`: quem perde relê o perfil, usa o customer que ficou e tenta apagar o próprio no PagBank. Um erro que não é 404 continua sem criar outro customer. Cobrança pendente do customer antigo que responde 404 no cancelamento ou na leitura conta como já cancelada: o livro solta a reserva e segue, sem órfão. A subconta da casa manda `companyType` só no CNPJ, lido de `venues.company_type` (`MEI`, `LIMITED`, `INDIVIDUAL`, `ASSOCIATION`). Valor desconhecido vira `LIMITED`. CPF não envia a chave. O cadastro da casa pergunta o tipo quando o documento é CNPJ. A coluna nasce `LIMITED`. O dono só altera o tipo enquanto a casa está pendente e sem subconta; depois, só admin com aal2. As migrations `20261113193000_customer_company_type.sql` e `20261113194000_company_type_guard.sql` não são aplicadas no remoto por este PR.
- **Motivo:** clientes criados no sandbox, ou antes da troca da chave de CPF para a conta PJ, não existem na conta atual. A cobrança respondia 502 e o cartão tokenizado ficava órfão. A provisão mandava `LIMITED` para todo CNPJ, inclusive MEI.
- **Onde está no código:** `resolveCustomerWithCpf` e `storeReplacedCustomer` em `player_cpf.ts`, usados por `create-charge` e `tokenize-card`. O código `card_reregister` vira texto em `liveChargeErrorMessage`. `companyTypeForSubaccount` entra em `provision-venue-wallet`. A pergunta fica em `CompanyTypeField`, no cadastro da casa.
- **Como trocar depois:** outro tipo da API entra no check da coluna, em `companyTypes` e em `VenueDraft.companyTypes`. Aplicar a migration antes de publicar `create-charge`, `tokenize-card` e `provision-venue-wallet`.

## Todo mundo recebe a versão publicada
- **Decisão:** cada build web ganha um ID (12 caracteres do hash de `main.dart.js`, `flutter_bootstrap.js` e `index.html`). `tool/stamp_web_build.sh` grava o ID numa meta `scapematch-build`, troca `flutter_bootstrap.js` por `flutter_bootstrap.js?v=ID` no `index.html` e `main.dart.js` por `main.dart.js?v=ID` no `mainJsPath` do bootstrap. O mesmo script injeta `tool/web_version_check.js`: com a aba aberta, a página busca o `index.html` sem cache ao voltar para o primeiro plano, ao reconectar e a cada 10 minutos, e recarrega uma vez quando o ID publicado muda. Não recarrega com campo de texto em foco; espera o foco sair. Vale para o jogador, o Parceiro e o Admin (real e demo). O Pages antigo em `/scapematch/` fica de fora. Continua sem service worker de cache.
- **Motivo:** o Cloudflare na frente do GitHub Pages entrega `.js` e `.json` com `cache-control: max-age=14400` (4 h) e os nomes não mudam entre builds; só o `index.html` vence em 10 min. A casa Ninja viu o formulário único do PagBank de antes do #199 (CPF, Razão social, Rua, Número, Complemento, Bairro, Cidade, CEP, tudo numa tela). O bundle publicado já era o novo. Como o Flutter web é uma página só e não tem worker, uma aba ou um app instalado aberto desde a versão anterior nunca buscava o bundle novo.
- **Onde está no código:** `tool/stamp_web_build.sh`, `tool/web_version_check.js`, testes em `tool/test_stamp_web_build.sh` e `tool/test_web_version_check.js`; chamado em `ci.yml` e `deploy-web.yml` logo depois de `install_cleanup_service_worker.sh`.
- **Como trocar depois:** o TTL de 4 h está no Cloudflare (Browser Cache TTL) e não muda neste PR. Os arquivos de `assets/` (AssetManifest, fontes) seguem sem versão na URL. Se um dia o Flutter aceitar assets com hash, versionar também.

## Páginas de campanha: palmilha e holerite
- **Data:** 2026-12-07
- **Decisão:** o site ganha duas páginas estáticas, `/palmilha` e `/holerite`, no molde de `/convite`: `noindex`, fora do sitemap, sem formulário, sem POST e sem banco. Os dois CTA levam a `https://app.escapematch.com.br/`. A palmilha traz o código de indicação da conta admin (autorizado pelo Nícolas para as peças P1, P2 e P4), o botão Copiar código e uma versão para imprimir em A4 (CSS `@media print`, duas peças de 9 x 25 cm). O holerite é uma paródia: o visitante digita quantos indicados ativos teria e vê o nível de `/vantagens/niveis` (1% desde o 1º, 2,5% desde 5 e 5% desde 8) e os pontos numa vaga de R$ 100. O holerite não traz código, porque o código de cada jogador fica na carteira do app.
- **Motivo:** peças de marketing (Simpatia com nota fiscal e 14º em pontos) precisam de um endereço que aceite impressão e compartilhamento sem expor regra nova. Hoje não há sala real reservável, então as páginas dizem "crie a conta e guarde o código" e não anunciam salas.
- **Onde está no código:** `apps/site/src/pages/palmilha.astro`, `holerite.astro`, `src/data/pecas.ts` (código, níveis e textos, com teste), `public/scripts/pecas.js` e `holerite.js` (a CSP só aceita script do próprio domínio), estilos no fim de `global.css`. `tool/check_site.py` confere o noindex e a ausência no sitemap.
- **Como trocar depois:** outro código entra em `CODIGO_PECAS` (8 letras ou números). Se os níveis mudarem, `niveisHolerite` é a única fonte da tabela e do cálculo.

## Foto da sala que a casa sobe aparece no app do jogador
- **Data:** 2026-12-08
- **Decisão:** o app do jogador lê `room_photos` e mostra a foto real da sala (cartão, detalhe, perfil da casa, grupo, pino do mapa e folha de pagamento). A capa é a de menor `sort_order`. O bucket `room-photos` continua privado: o app pede URL assinada de 1 hora (`createSignedUrlsResult`), renovada quando faltam menos de 10 minutos. Sem foto, sem permissão, sem rede ou com a URL vencida, o app mostra a imagem do tema, como antes. O app mostra no máximo 6 fotos por sala.
- **Motivo:** a sala da Ninja aparecia com a selva do tema mesmo com duas fotos salvas, porque o app nunca lia `room_photos`.
- **Segurança:** sem migration. Quem decide é o RLS que já existe (`room_photos_select` e `room_photos_storage_read` com `private.room_photo_object_allowed`): só foto de casa aprovada sai para visitante e jogador; a casa vê as dela e o admin vê todas. `supabase/tests/private_functions.sql` já testa esse recorte.
- **Duplicadas:** o Parceiro grava `sort_order` pela posição em cada "Salvar" e não apaga a foto antiga, então salvar de novo deixa duas linhas na posição 0. O app mostra uma foto por posição, a mais recente (`created_at`; no empate, o caminho). Nada é apagado do banco.
- **Onde está no código:** `lib/features/catalog/data/room_photo_urls.dart` (`RoomPhotoUrls`, `pickRoomPhotoPaths`), `ScapePhoto(url:)`, `EscapeRoom.photoUrls` e `Group.photoUrls`.
- **Como trocar depois:** outro prazo da URL e o limite de fotos são as constantes `roomPhotoUrlTtl` e `maxRoomPhotosPerRoom`. Se o catálogo crescer, a assinatura pode ir para um RPC no servidor.

## Parceiro não duplica mais a foto da sala a cada "Salvar"
- **Data:** 2026-12-08
- **Decisão:** ao editar uma sala, o Parceiro lê as fotos já salvas em `room_photos` (uma por posição, a mais recente, igual ao app do jogador), baixa o arquivo do bucket privado `room-photos` e mostra no formulário, com a ordem que a casa vê. Ao salvar, compara o formulário com o banco:
  - foto que já estava salva e continua: não sobe de novo; só o `sort_order` muda se a ordem mudou;
  - foto nova: o arquivo sobe antes de qualquer linha ser gravada ou apagada;
  - foto tirada: a linha e o arquivo saem por último, depois que as fotos que ficam já estão gravadas. As duplicadas antigas da mesma posição saem junto, para a foto tirada não reaparecer;
  - duplicadas antigas de uma foto que continua: ficam onde estão (acompanham a posição). A limpeza delas é proposta à parte e não roda neste PR.
  - Se o formulário não conseguiu ler as fotos salvas, salvar não mexe nas fotos e a tela avisa.
- **Motivo:** a sala da Ninja ficou com duas linhas na posição 0 e dois arquivos iguais, porque cada "Salvar" inseria a foto de novo e o formulário não mostrava a foto salva.
- **Segurança:** sem migration. As políticas atuais já deixam a dona da casa alterar e apagar: `room_photos_write` (`FOR ALL`, dona ou admin com AAL2) e, no bucket, `room_photos_storage_insert`, `room_photos_storage_update` e `room_photos_storage_delete` (dona, pelo primeiro trecho do caminho). O arquivo sai pela Storage API, porque apagar direto em `storage.objects` é bloqueado.
- **Onde está no código:** `apps/parceiro/lib/features/partner/data/room_photo_sync.dart`, `SupabasePartnerRepository.saveRoom` e `loadRoomPhotos`, `PartnerRoomForm._loadPictures`.
- **Falha no meio do salvar:** se o sync das fotos falha depois de gravar parte, o formulário continua aberto e relê as fotos salvas (`loadRoomPhotos`) para marcar cada rascunho com a linha e o caminho já gravados, sem mudar a ordem que a casa escolheu. Se a releitura também falhar, o próximo salvar não mexe nas fotos. Mesmo sem essa marca, um rascunho cujo arquivo (`<casa>/<sala>/<id do rascunho>.jpg`) já está gravado é tratado como foto salva e não é gravado de novo.
- **Posições temporárias:** renumerar passa por `sort_order` a partir de 1.000.000. Se o salvar falha depois disso, ficam linhas com posição alta. O próximo salvar renumera pela ordem do formulário, que continua aberto com a ordem da casa. Se a casa fechar sem salvar, a ordem exibida continua a mesma (as posições altas mantêm a ordem relativa entre si), mas os números ficam altos até o próximo salvar. Tornar o sync atômico pede uma RPC no banco (melhoria futura, não feita).
