# App Store: privacidade, ficha e o que ainda falta

Pedido de 22/12/2026. App do jogador EscapeMatch, conta de organização da ESCAPEMATCH TECNOLOGIA LTDA. Lançamento previsto: 01/02/2027. Bundle id `br.com.escapematch.app` (Runner) e `br.com.escapematch.app.RunnerTests`. Versão `1.0.0+1`.

Nada foi publicado na App Store. O workflow `.github/workflows/ios-release.yml` só compila. IPA assinado só sai quando os segredos existirem.

O Supabase remoto `eujlhicairvksvmssruz` não muda neste preparo. Antes de lançar, incluir exatamente `br.com.escapematch.app://login-callback` em Authentication > URL Configuration > Redirect URLs.

## Info.plist

- `CFBundleDisplayName` e `CFBundleName`: EscapeMatch.
- `CFBundleLocalizations`: `pt-BR`.
- `ITSAppUsesNonExemptEncryption`: `false`.

O código usa HTTPS/TLS do sistema e do Dart (`Supabase`, PagBank via funções, tiles do OpenStreetMap, Sentry quando há DSN, `api.pwnedpasswords.com`). O pacote `crypto` só calcula SHA-1 e SHA-256. Não há cifra própria, VPN nem algoritmo fora do TLS padrão. Isso é criptografia isenta: o valor `false` evita o questionário a cada envio e declara que o app não usa criptografia não isenta.

## Login no iOS

Ainda não existe Sign in with Apple. No iPhone e no iPad nativos o botão Continuar com Google some no login e no cadastro. Android e web seguem iguais.

Quem criou conta só com Google: o código não impede a recuperação. A tela Entrar no iOS continua com e-mail, senha e Esqueci a senha. `requestPasswordReset` chama `resetPasswordForEmail` sem olhar o provedor. A mensagem é a mesma para qualquer e-mail: "Se o e-mail tiver conta, o link já foi enviado." No app nativo, `webAuthRedirect()` devolve nulo, então o link usa a Site URL do Auth, hoje o app na web. Depois de gravar uma senha, `signInWithPassword` entra com e-mail e senha. Isso não foi exercido no Auth remoto neste preparo. Conta Google com e-mail oculto da Apple ("Hide My Email") recebe o link nesse endereço de relay, se o Google tiver gravado esse e-mail.

## Privacidade (rótulos tirados do código)

Arquivo: `ios/Runner/PrivacyInfo.xcprivacy`, incluído no target Runner.

Rastreamento: não. Sem SDK de anúncio. Sem ID de publicidade.

| Dado Apple | O código | Ligado à conta | Uso |
| --- | --- | --- | --- |
| Nome | Cadastro e perfil | Sim | Funcionamento do app |
| E-mail | Cadastro, entrada, recuperação | Sim | Funcionamento do app |
| Telefone | Opcional no cadastro | Sim | Funcionamento do app |
| Outras informações de contato | Cidade escolhida pela pessoa | Sim | Funcionamento do app |
| Localização precisa | Mapa, se o sistema conceder. Sem segundo plano. | Não no servidor visto; o tile `tile.openstreetmap.org` recebe o pedido do mapa | Funcionamento do app |
| Fotos | Foto de perfil via `FilePicker` | Sim | Funcionamento do app |
| Informações de pagamento | CPF, bandeira e final do cartão. Número completo não fica no app. | Sim | Funcionamento do app |
| Histórico de compras | Reservas e cobranças | Sim | Funcionamento do app |
| ID do usuário | Conta Supabase | Sim | Funcionamento do app |
| ID do dispositivo | `InstallId` da instalação, para bônus repetido | Sim | Funcionamento do app |
| Outro conteúdo do usuário | Grupos, avaliações, amigos | Sim | Funcionamento do app |
| Dados de falha | Sentry, só com `SENTRY_DSN`. `sendDefaultPii` falso. | Não | Funcionamento e análise |
| Dados de desempenho | Sentry, amostra de trace 5% | Não | Análise |
| Outros tipos | Data de nascimento e CPF | Sim | Funcionamento do app |

API de motivo obrigatório no código Dart: `UserDefaults` via `shared_preferences` (cidade, tema, instalação, avisos). Motivo `CA92.1`.

Terceiros: Supabase, PagBank, OpenStreetMap, Have I Been Pwned, Sentry quando o DSN existe, Cloudflare na web. Google só entra no iOS quando houver Sign in with Apple e o botão voltar.

## Pendências fora do código

1. Conta Apple Developer de organização, app no App Store Connect, bundle id `br.com.escapematch.app`.
2. Certificado, perfil de provisionamento e os segredos `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROVISION_PROFILE_BASE64`, `IOS_KEYCHAIN_PASSWORD`. Não gerar nem gravar isso no repositório público.
3. Sign in with Apple, se o Google voltar ao iOS.
4. Conta de revisor com e-mail e senha. A senha fica só no App Store Connect.
5. URL de privacidade `https://escapematch.com.br/privacidade` e exclusão `https://escapematch.com.br/excluir-conta`, depois de o site estar no ar.
6. Redirect `br.com.escapematch.app://login-callback` no Auth remoto.
7. Capturas de tela da ficha, sem ranking e sem texto promocional proibido.
8. Textos da ficha em `docs/fichas-lojas.md`.
9. Ícone 1024 já existe. Conferir no Transporter se o asset catalog fecha.
10. Disparar o workflow iOS no runner `macos-26` e conferir o build sem assinatura.
