# Google Play: 14 motivos e o que este PR cobre

Pedido de 15/12/2026. Atualizado em 22/12/2026 para a conta de organização da ESCAPEMATCH TECNOLOGIA LTDA. O app do jogador é Flutter nativo (não é WebView). O site público é `https://escapematch.com.br`. O app na web é `https://app.escapematch.com.br`. Lançamento previsto nas lojas: 01/02/2027.

Identificadores deste preparo: `applicationId` e namespace Android `br.com.escapematch.app`. Versão `1.0.0+1`. O `minSdk` passou a 26 porque o `sentry_flutter` 10.3.0 declara esse mínimo no manifesto Android. O AAB de release sai pelo workflow manual `.github/workflows/android-aab.yml`. Nada é publicado na loja por este repositório. O job só gera o pacote depois de análise e testes, ou com CI verde no mesmo SHA. O build usa `--obfuscate --split-debug-info` e envia os símbolos só ao Sentry.

O retorno do login nativo passou a `br.com.escapematch.app://login-callback`. O projeto remoto `eujlhicairvksvmssruz` não foi alterado. Antes de lançar, incluir exatamente essa URL em Authentication > URL Configuration > Redirect URLs.

Nada deste PR foi aplicado no projeto Supabase `eujlhicairvksvmssruz` e nada foi publicado no site nem nas funções.

Conferido em 16/12/2026, sem inventar resposta de loja:

- `https://escapematch.com.br/privacidade` respondeu 200.
- `https://escapematch.com.br/privacy`, `/privacy-policy` e `/politica-de-privacidade` responderam 404. O PR redireciona esses três caminhos para `/privacidade`. O redirect só vale depois de publicar o site.
- `https://escapematch.com.br/excluir-conta` respondeu 404. A página entra neste PR e só existe no ar depois de publicar o site.
- `https://app.escapematch.com.br/legal/privacidade` respondeu 200 porque o host entrega o app. O texto canônico da política é o do site, não essa rota.

## Os 14 itens

| # | Motivo | Status |
| --- | --- | --- |
| 1 | Teste fechado por 14 dias seguidos | Dispensado: a regra vale para conta pessoal criada depois de 13/11/2023. A conta de organização da ESCAPEMATCH TECNOLOGIA LTDA não entra nessa exigência. |
| 2 | Pelo menos 12 testadores com opt-in | Dispensado pelo mesmo motivo. Continua útil testar, mas não é o bloqueio de produção da conta pessoal. |
| 3 | Esses testadores precisam abrir o app | Dispensado junto com os itens 1 e 2. |
| 4 | Conta de desenvolvedor apta | Pendente do Nícolas no Play Console, com a conta de organização. Não é código. |
| 5 | O revisor não entra (código por e-mail, sem conta de teste) | Código já entra com e-mail e senha. A conta de teste fica no Console. Proposta abaixo. Senha não entra no repositório. |
| 6 | Trava em celular de 2 GB | Feito no PR: decode de foto limitado e cache de imagem menor. Não houve teste num aparelho de 2 GB. |
| 7 | Exclusão dentro do app e num link fora do app | Feito no PR. A exclusão logada já existia. Entrou o atalho em Perfil e em Configurações, a página `/excluir-conta` e a migration da fila. A migration não foi aplicada. A função não foi publicada. |
| 8 | Permissões de fotos e armazenamento | O manifesto do jogador continua removendo `READ_MEDIA_*` e armazenamento amplo. Hoje o jogador escolhe foto de perfil com `FilePicker.pickFiles(type: FileType.image)`, o seletor do sistema. Não pede a galeria inteira. |
| 9 | App que só embute um site | Já ok. Não há WebView no app. |
| 10 | Segurança dos dados diferente do que o app faz | Rascunho abaixo, a partir do código. O Nícolas cola no Console. |
| 11 | Link da política em 404 | Feito no PR: o app abre `https://escapematch.com.br/privacidade`. No Console, usar esse URL. |
| 12 | Preço parcelado parece mensal | Feito no PR: parcela sem juros também mostra o total cobrado. O rótulo `3x sem juros` continua. |
| 13 | Captura com "Nº 1" ou ranking de loja | Já ok no repositório: esse texto não está no código. Pendente do Nícolas conferir as imagens da ficha. |
| 14 | Faixa de teste fechado e pedido de produção | Conta de organização: o teste fechado de 12 pessoas por 14 dias não é o requisito. Ainda falta criar o app no Console, enviar o AAB e pedir produção. |

## O que o Nícolas faz no Play Console

Itens 4 e 14, mais o que o código não publica sozinho. Os itens 1, 2 e 3 (12 testadores e 14 dias) valem para conta pessoal criada depois de 13/11/2023. A publicação usa conta de organização, então essa trava não se aplica.

1. Confirmar no Play Console que a conta é de organização da ESCAPEMATCH TECNOLOGIA LTDA e que está apta.
2. Criar o app com o pacote `br.com.escapematch.app`, enviar o AAB assinado e pedir produção quando a ficha estiver completa. Teste interno continua recomendado.
3. Em "Acesso ao app", colar o texto da seção seguinte e a senha. A senha não vai para o git.
4. Política de privacidade: `https://escapematch.com.br/privacidade`.
5. URL de exclusão de conta: `https://escapematch.com.br/excluir-conta`, depois de publicar o site deste PR.
6. Preencher Segurança dos dados com o rascunho abaixo.
7. Tirar das capturas qualquer "Nº 1", "número 1", "mais baixado" ou ranking de loja.
8. Publicar o site para a página e os redirects saírem do 404.
9. A migration `supabase/migrations/20261216013952_20261216120000_account_deletion_requests.sql` já está aplicada no remoto, e a função `request-account-deletion` já está publicada (v1, 15/12/2026 22:40 BRT). Sem a migration e a função, o formulário do site não grava e a página manda a pessoa para a exclusão logada ou para `/contato`. A exclusão de quem está logado continua na função `delete-account`, que já estava no código. A função precisa de `RESEND_API_KEY` e de `CLAIM_MAIL_FROM` (ou `PAYOUT_MAIL_FROM`), o mesmo Resend da reivindicação de casa.
10. A fila `account_deletion_requests` não apaga a conta. O pedido público só fica `confirmed` depois do clique no link. Aí o Resend avisa `nicolas.saliba@escapematch.com.br`. Alguém confere o e-mail e conclui pela mesma anonimização de `delete_my_account`, que recusa sessão marcada, pagamento em aberto, estorno pendente e casa ativa, e guarda o registro financeiro e fiscal.

## Acesso ao app (texto para o revisor)

A tela Entrar pede e-mail e senha (`signInWithPassword`). Não pede código. Criar uma conta nova pode parar no e-mail de confirmação: o cadastro devolve sessão só depois que o Supabase confirma o e-mail. "Esqueci a senha" também manda um link. Por isso o revisor não cria conta e não pede outra senha.

Proposta, sem criar a conta neste PR:

- No Auth do projeto `eujlhicairvksvmssruz`, criar um usuário só do revisor, com o e-mail já confirmado.
- Sugestão de e-mail: um endereço que o Nícolas controla, por exemplo `revisor-play@escapematch.com.br`.
- A senha existe só no Play Console, no campo de acesso ao app.

Texto sugerido para colar no Console, trocando a senha na hora de colar:

```
Instruções de acesso
1. Abra o EscapeMatch.
2. Toque em Entrar.
3. E-mail: revisor-play@escapematch.com.br
4. Senha: (a senha desta ficha, não um código).
5. Não crie outra conta. Não use Esqueci a senha. Os dois caminhos dependem de um e-mail que o revisor não abre.
6. A entrada é e-mail e senha. Não há código OTP nessa tela.
7. Para ver a exclusão sem apagar esta conta: Conta, ícone de configurações, Excluir conta. A tela pede a palavra EXCLUIR. Não confirme se esta conta ainda precisa existir para a revisão.
8. Política de privacidade: https://escapematch.com.br/privacidade
9. Pedido de exclusão sem o app: https://escapematch.com.br/excluir-conta
```

Não há bypass por e-mail no código. Um bypass novo seria outra mudança de Auth, fora deste PR.

## Exclusão de conta

Dentro do app, com a palavra EXCLUIR:

- Conta, Perfil, Excluir conta.
- Conta, ícone de configurações, Excluir conta.
- Conta, Meus dados e privacidade, Pedir exclusão da conta. Este caminho já existia.

Fora do app: `https://escapematch.com.br/excluir-conta`.

Quem está logado no site do app abre `https://app.escapematch.com.br/account/delete`. Isso chama `delete-account`, que anonimiza e só então tira o login (exclusão suave). Pagamentos, aceites e o restante que a lei manda guardar ficam ligados ao id, sem nome, CPF, telefone, nascimento nem login. Detalhe em `docs/direitos-do-titular.md`.

Quem não entra preenche o formulário. A função não consulta se a conta existe: a resposta é sempre a mesma. Ela grava só o SHA-256 de um token de 32 bytes, com validade de 24 horas, e manda o link para o e-mail informado. O token em claro não entra no banco. O clique em `https://escapematch.com.br/excluir-conta/confirmar` confirma uma vez. Sem o clique, o status fica `pending` e a equipe não é avisada.

Limite, na função, na janela de uma hora: 3 pedidos por e-mail e 10 por IP. O IP também fica só como SHA-256. Acima do limite a resposta é 429, igual para qualquer e-mail, e nada novo é gravado.

O aviso à equipe usa o Resend (`RESEND_API_KEY` e `CLAIM_MAIL_FROM`, ou `PAYOUT_MAIL_FROM`), o mesmo provedor da reivindicação de casa. O destino é `nicolas.saliba@escapematch.com.br`. Se essas variáveis não estiverem no ambiente da função, o clique ainda confirma e o log registra `aviso a equipe sem provedor`.

A tabela só existe depois de aplicar a migration. A função só existe depois de publicar. Até lá, a página aponta a exclusão logada e o contato.

## Permissões

O manifesto do jogador pede localização fina e aproximada, para o mapa, só quando a pessoa abre o mapa e o sistema concede. Não há localização em segundo plano: `ACCESS_BACKGROUND_LOCATION` é removido no merge.

O jogador escolhe a foto de perfil com `FilePicker.pickFiles(type: FileType.image)` em `lib/features/account/data/profile_photo_service.dart`. É o seletor do sistema: a pessoa aponta um arquivo, o app lê os bytes, recorta e envia JPEG ao bucket `avatars`. O manifesto remove, no merge, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE` e `WRITE_EXTERNAL_STORAGE`. Não há leitura ampla da galeria.

O app Parceiro escolhe foto com `FilePicker.pickFiles(type: FileType.image)`, que é o seletor do sistema. Não há pasta `android` do Parceiro neste repositório.

## Memória

`ScapePhoto`, a capa da casa e o avatar decodificam no tamanho da tela, com teto de 1080 px. O cache de imagens fica em 48 MB e 100 imagens. O padrão do Flutter é 100 MB e mil imagens. Não há player de vídeo no app.

## Preço

Na grade, parcela habilitada com mais de uma vez mostra "Total" com o valor cobrado, também quando não há juros. No resumo do cartão, abaixo de `3x sem juros`, aparece "Total cobrado" com o mesmo valor da compra. À vista não ganha essa linha: o valor grande já é o total.

## Segurança dos dados (rascunho)

Controlador, como na página de privacidade: ESCAPEMATCH TECNOLOGIA LTDA, CNPJ 70.100.608/0001-73, Curitiba-PR. Canal do encarregado: a página `https://escapematch.com.br/contato`.

O app não manda dados a um modelo de IA. Não há SDK de anúncio. Não há coleta de ID de publicidade no código.

Marcar coleta e, onde houver terceiro, compartilhamento. Criptografia em trânsito: sim (HTTPS). A pessoa pode pedir exclusão.

| Dado | Onde o código usa | Compartilha com | Observação para o formulário |
| --- | --- | --- | --- |
| Nome, e-mail, senha | Cadastro e entrada. A senha fica no Auth do Supabase, não em texto no app. | Supabase. Google só se a pessoa escolhe entrar com Google. | O `config.toml` local deixa o provedor Google desligado. Se em produção estiver ligado, marcar o Google. |
| Data de nascimento | Cadastro. Menor de 18 não cria conta. A data é a que a pessoa informa. | Supabase | Não é conferida com documento. |
| Telefone | Opcional no cadastro. | Supabase | |
| Cidade | Escolha da pessoa, na conta e neste aparelho. | Supabase | Não é GPS. |
| Localização precisa | Mapa, se o sistema conceder. Cai no centro da cidade se negar. | O servidor do EscapeMatch não grava essa coordenada no código visto. O tile `tile.openstreetmap.org` recebe o pedido do mapa visível. | Opcional. Não é segundo plano. Não é anúncio. |
| CPF | Só para pagar e para o bônus de cadastro uma vez por documento. | PagBank recebe nome, e-mail e CPF do pagador. Supabase guarda o documento. | Não é marketing. |
| Identificador da instalação | Gravado na conta, para bônus repetido no mesmo aparelho. | Supabase | Não é ID de publicidade. |
| Cartão | Bandeira, final e identificador do PagBank. Sem número completo, validade nem código de segurança no app. | PagBank processa a cobrança. | |
| Histórico de pagamento e de reservas | Cobrança da vaga, estado, estorno. | PagBank e Supabase. A casa da sessão vê nome e a situação do pagamento. | Depois da exclusão, o registro financeiro e fiscal permanece, sem nome nem documento. |
| Avaliações, grupos, amigos, avisos | Conta e sessões. | Supabase. A casa vê o necessário para receber o grupo. | Comentário de avaliação é esvaziado na exclusão. |
| Denúncia de jogador | Texto, motivo e ids de quem denunciou e de quem foi denunciado. | Supabase. Só admin com segundo fator lê a fila. | Coletada, ligada à conta, usada para segurança e moderação, não vendida. Permanece depois do pedido de exclusão enquanto a moderação exigir. Quem foi denunciado não lê a denúncia. |
| Aceite dos termos | Versão e data. | Supabase | Permanece depois da exclusão, como prova do aceite. |
| Fotos | Foto de perfil: a pessoa escolhe um arquivo no seletor do sistema (`FilePicker`). O app recorta, grava JPEG e envia. Fotos de sala continuam sendo da casa. | Supabase (bucket `avatars` e arquivos da casa). | Marcar fotos do usuário. A coleta é opcional e ligada à conta. Não é anúncio. |
| Erros e desempenho | Sentry, só se o build tiver `SENTRY_DSN`. Amostra de trace 5%. Corpo de requisição não sai. | Sentry | `sendDefaultPii` é falso. E-mail, CPF, telefone e token saem do texto antes do envio. IP e perfil não são enviados. Sem DSN, o SDK não sobe. |
| Prefixo de senha vazada | No cadastro e na troca de senha, os 5 primeiros caracteres do SHA-1 vão para `api.pwnedpasswords.com`. A senha não vai. O e-mail não vai. Se a API falhar, o cadastro segue. | Have I Been Pwned | Marcar como dado de segurança enviado a esse terceiro, não como a senha em si. |
| Site | Sem cookie de medição, como a página de privacidade descreve. Entrega na Cloudflare. | Cloudflare | |

Terceiros para listar: Supabase, PagBank, Cloudflare, Sentry (quando o DSN existe), Have I Been Pwned, OpenStreetMap (tiles do mapa), Resend (o link de confirmação da exclusão e o aviso à equipe). Google, só se o login Google estiver ligado em produção.

Não marcar venda de dados nem publicidade de terceiros. O código não faz isso.

URL da política no formulário: `https://escapematch.com.br/privacidade`.

URL de exclusão no formulário: `https://escapematch.com.br/excluir-conta`.

## O que este PR não faz

- Não cria a conta do revisor e não grava senha.
- Não aplica a migration e não publica função nem site.
- Não mexe em teste fechado, nos 12 testadores, nos 14 dias nem na conta de desenvolvedor. A conta de organização dispensa essa trava; a confirmação fica no Console.
- Não troca as capturas da ficha da loja.
- Não publica o AAB e não cria a ficha.
- Não altera o Supabase remoto. A URL `br.com.escapematch.app://login-callback` ainda precisa entrar na lista de redirects.
