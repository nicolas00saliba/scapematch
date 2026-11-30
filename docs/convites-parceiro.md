# Convites de casa parceira

Os códigos de convite deixaram de ser palavras curtas escolhidas à mão. Cada
código novo tem um prefixo legível opcional e um sufixo aleatório de 12
caracteres em base32, gerado com `extensions.gen_random_bytes`.

## Depois do deploy (não faça isso neste PR)

A migration `supabase/migrations/20261129115704_partner_invite_entropy.sql`
ainda **não deve ser aplicada em produção**. Quando o Nícolas autorizar a
aplicação e o deploy:

1. A migration troca os códigos de todos os convites **ativos** (entre eles
   o convite-semente antigo, conhecido como `ninja-cwb`). Os códigos antigos
   deixam de valer. Convites inativos ficam como estão.
2. O Nícolas abre o Admin (MFA obrigatório), vai em **Convites** e lê ou
   copia o código novo de cada casa.
3. Reenvia o código novo a cada casa. Não publique os códigos em issue, PR,
   log, captura de tela compartilhada ou auditoria. A auditoria registra só
   o rótulo, a cidade e se houve prefixo.

O limite de tentativas em `check_partner_invite` (10 falhas por hora)
permanece o mesmo.

A data de nascimento, no mesmo PR, passa a ser obrigatória para entrar ou
criar grupo. Quem já está em um grupo permanece; para entrar ou criar outro,
precisa informar a data uma vez (depois o perfil não deixa trocar).
