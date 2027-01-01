/// Rascunhos. O aviso no topo deixa claro que um advogado ainda não revisou.
abstract final class LegalDocuments {
  static const reviewBanner =
      'A revisar juridicamente. Rascunho para revisão de advogado. Este texto ainda não é um contrato.';

  static const termsTitle = 'Termos de uso';
  static const privacyTitle = 'Política de privacidade';
  static const refundTitle = 'Política de cancelamento e reembolso';

  static const termsBody = '''
O EscapeMatch ajuda você a achar pessoas para completar um grupo e dividir a reserva de uma sessão presencial, começando por escape room. A casa é quem realiza a sessão. O EscapeMatch intermedia a formação do grupo e a cobrança da sua parte.

Ao criar a conta você confirma que leu este rascunho, a política de privacidade e a política de cancelamento e reembolso. O aceite fica registrado com a versão do texto e a data.

A conta é a partir de 13 anos. Menores de 13 anos não criam conta. De 13 a 17 anos, o cadastro pede o nome e um contato do responsável legal e a confirmação de que ele autorizou a conta e está ciente dos pagamentos. Quando a casa exigir, quem tem menos de 18 anos joga acompanhado do responsável.

Você paga só a sua parte. A cobrança é confirmada quando o grupo atinge o mínimo. Enquanto o grupo não confirma, o Pix ainda não é liquidado como receita da sessão e o cartão fica só autorizado. Se o grupo não confirmar, o Pix pago é estornado e a autorização do cartão não é capturada. Quem entra depois paga a própria parte na hora, sem reajuste de quem já pagou.

A nota fiscal do serviço, quando a casa emite, é da casa para você. A comissão da intermediação é uma nota à parte, da EscapeMatch para a casa, e não aparece como nota sua.

Scape Points. 100 pontos valem R\$ 1. Não há saque. Dá para pagar a sua parte em dinheiro, em pontos ou nos dois. Não há mínimo de pontos nem teto de 30%. O servidor calcula quanto do saldo cabe na reserva. Se os pontos cobrem o valor inteiro e a reserva de pontos cobre a parte da casa, não há cobrança no PagBank. Se não cobrem, o restante sai em dinheiro. Pontos de boas-vindas e de promoção não têm lastro na reserva: eles abatem até a comissão. Pontos de indicação e de cashback podem cobrir a vaga quando a reserva tem saldo.

Boas-vindas. Quando o cadastro fica com um CPF válido, a conta recebe 100 pontos uma única vez. Esses pontos entram no saldo e podem abater uma reserva até o limite da comissão.

Cashback. Em cada reserva paga, o servidor sorteia uma taxa entre 0,5% e 5% do valor que você pagou. A distribuição é configurada para que a média não passe de 1% (o padrão esperado é 0,9%). A taxa sorteada e a semente da auditoria ficam gravadas. O resultado aparece no extrato depois que o pagamento confirma. A tela, antes de pagar, mostra a faixa de 0,5% a 5%. O cashback nasce da comissão da EscapeMatch, fica pendente por 30 dias e é estornado se o pagamento for cancelado. Horário vazio não dobra esse valor.

Indicação de pessoas. A taxa é absoluta e só muda com o número de indicados ativos: 1% desde o primeiro, 2,5% a partir de 5 e 5% a partir de 8. Sem indicado ativo, a taxa é zero. Ativo é o indicado com atribuição ativa e reserva paga nos últimos 90 dias. O nível é recalculado quando a recompensa é lançada. Jogador que indica casa ganha 5%, sem níveis. Casa que indica jogador ganha 5% em crédito, sem níveis, e só sobre gasto em outra casa. Casa que indica casa continua em 5%. A primeira sessão de quem entrou com código de indicação tem 20% de desconto. Quem se cadastrou sem código tem 10%.

Nesta versão de demonstração os dados de exemplo continuam no aparelho até a conta real entrar no ar. As regras acima são o combinado que a versão ligada ao servidor vai aplicar.
''';

  static const privacyBody = '''
Esta política descreve, em rascunho, o tratamento de dados pessoais pelo EscapeMatch, nos termos da Lei 13.709/2018 (LGPD). Quem trata os dados é a ESCAPEMATCH TECNOLOGIA LTDA, CNPJ 70.100.608/0001-73, Curitiba-PR.

Dados coletados. Do jogador: nome, e-mail, senha (guardada pelo provedor de conta, não em texto puro no app), data de nascimento, cidade, telefone, CPF, identificador da instalação do app, participação em grupos, pontos, avaliações e o estado do pagamento da parte (sem número completo de cartão, validade ou código de segurança; do cartão salvo ficam só a bandeira, o final e um identificador do PagBank). De quem tem de 13 a 17 anos, também o nome e o contato do responsável legal e a data da confirmação. Da casa: nome, documento (CPF ou CNPJ), telefone, endereço, renda informada para a subconta de pagamento e, quando houver, inscrição municipal, código de serviço e alíquota de ISS. Também ficam o aceite dos termos (versão e data) e os identificadores das notas fiscais emitidas.

Finalidade. O CPF é pedido só para pagar, porque o PagBank exige o documento do pagador, e para dar o bônus de boas-vindas uma única vez por pessoa. O identificador da instalação serve para detectar bônus e indicações repetidos no mesmo aparelho. Criar e manter a conta, formar o grupo, cobrar só a parte de cada pessoa quando o grupo confirma, estornar o que a política de cancelamento manda devolver, emitir ou registrar a nota fiscal, avisar sobre a sessão e cumprir obrigação legal.

Base. Execução do contrato de intermediação, obrigação legal (incluindo documento fiscal, quando couber) e, para avisos opcionais, o consentimento que você pode retirar.

Compartilhamento. A casa da sessão vê o necessário para receber o grupo. O PagBank processa a cobrança e recebe nome, e-mail e CPF do pagador. Banco de dados e login ficam no Supabase, e o site e os apps são entregues pela Cloudflare. Quando o monitoramento de erros está ligado, erros técnicos vão ao Sentry: antes do envio o app tira e-mail, CPF, telefone e tokens do texto do erro, e não manda o perfil do usuário, o IP, cookies nem o corpo das requisições. A nota do serviço, quando existe, é emitida pela casa. Não vendemos dados.

Direitos. Você pode pedir confirmação do tratamento, acesso, correção, anonimização, portabilidade, informação sobre compartilhamento e eliminação dos dados desnecessários, além de revogar um consentimento. Em Conta, Dados e privacidade, você vê e copia os seus dados (Meus dados) e exclui a conta de verdade. A exclusão apaga nome, CPF, telefone, nascimento, apelido, cartões salvos, amigos e avisos e encerra o login. Pagamentos, pontos e aceites dos termos ficam guardados, sem nome nem documento ligado ao perfil, porque a lei manda guardar o registro financeiro e fiscal. As denúncias que você fez, e as feitas contra você, continuam guardadas com o texto e só com os identificadores da conta, para moderação, mesmo depois da exclusão. A pessoa denunciada não lê a denúncia. Não dá para excluir com sessão marcada, pagamento em andamento ou reembolso a caminho, nem sendo dono de casa ativa.

Menores. A conta é a partir de 13 anos. Quando a data de nascimento informada mostra menos de 13 anos, o cadastro é recusado e a conta não entra em grupo. De 13 a 17 anos, tratamos o dado no melhor interesse do adolescente e pedimos só o nome e o contato do responsável legal, mais a confirmação de que ele autorizou a conta e está ciente dos pagamentos. A data e o responsável são informados pela própria conta e não conferimos documento. O grupo não vê a idade nem o responsável. Na vitrine e no convite, quem não está no grupo vê de quem tem menos de 18 anos, ou de quem ainda não informou a data de nascimento, só o primeiro nome e a inicial do sobrenome, sem foto.

Encarregado. O contato do encarregado pelo tratamento de dados é contato@escapematch.com.br.

Nesta demonstração, parte dos dados ainda fica só no aparelho. Quando a conta real estiver ligada, vale o que estiver gravado no servidor, com as mesmas finalidades.
''';

  static const refundBody = '''
O pagamento fica retido até o grupo confirmar. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado.

Pix. Se o grupo não atingir o mínimo até o prazo, ou se for cancelado antes de confirmar, o Pix que já tiver sido pago é estornado. A tela avisa que o valor foi liberado.

Cartão. A autorização não é capturada enquanto o grupo não confirma. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. Se o grupo confirmar, a captura acontece e a parte entra no extrato da casa, já com a comissão da intermediação separada.

Cancelamento pelo jogador. Cada casa define a antecedência mínima. O padrão é 2 horas; a 60 Minutos Escape Game usa 6 horas. A sala e o grupo mostram o prazo daquela casa. Sair dentro dessa janela, antes do início, devolve o valor pago menos a taxa de pagamento. Se o cartão ainda não foi capturado, a autorização é cancelada por inteiro. Sair depois da janela não devolve. O organizador pode excluir o grupo até essa mesma antecedência. No instante exato ainda pode. A exclusão pelo organizador devolve o valor cobrado integralmente.

Arrependimento. Nas compras feitas fora do estabelecimento, o Código de Defesa do Consumidor (art. 49) prevê o direito de arrependimento em 7 dias a contar da contratação, enquanto o serviço não tiver sido usufruído. Como a sessão tem data marcada, a aplicação desse prazo a um horário já reservado precisa da revisão do advogado. Até lá, a janela prática desta versão é a da casa e a regra de o grupo não confirmar.

Não confirmar presença não conta como falta. A falta sem aviso é marcada pela casa. A primeira falta avisa. A terceira pode bloquear novas entradas por um tempo. Os dois números são configuração, não estão escritos neste texto.

Nada nesta tela autoriza a casa a ficar com um valor que a regra manda devolver.
''';

  static const under18 =
      'Menores de 13 anos não criam conta. De 13 a 17 anos, o cadastro pede o responsável legal.';

  static const underMinimumAge =
      'Menores de 13 anos não criam conta.';

  static const guardianRequired =
      'De 13 a 17 anos, informe o nome e o contato do responsável e confirme a autorização.';

  static const guardianPaymentNotice =
      'O responsável informado no cadastro precisa estar ciente deste pagamento.';

  static const termsRequired =
      'Aceite os termos, a privacidade e a política de cancelamento e reembolso para criar a conta.';
}
