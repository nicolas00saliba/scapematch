import 'package:dominio/dominio.dart';
import 'package:scapematch_parceiro/features/partner/data/room_photo_prepare.dart';

/// Textos do EscapeMatch Parceiro.
abstract final class PartnerMessages {
  static const title = 'Parceiro';
  static const loginTitle = 'Entrar como casa';
  static const loginBody =
      'Conta de demonstração da Ninja Escape Room. O saldo é de exemplo e não sai deste aparelho.';
  static const loginBodyLive =
      'Entre com a conta da casa. A senha é a do EscapeMatch, não um atalho fixo.';
  static const signUp = 'Criar conta da casa';
  static const badLogin = 'E-mail ou senha não conferem neste exemplo.';
  static const badLoginLive = 'E-mail ou senha não conferem.';
  static const sessionExpired = 'Sua sessão expirou. Entre de novo.';
  static const couldNotOpenAccount =
      'Não foi possível abrir a conta. Tente entrar.';
  static const couldNotRefresh = 'Não foi possível atualizar a casa.';
  static const awaitingTitle = 'Aguardando aprovação';
  static const awaitingBody =
      'Recebemos o cadastro da casa. O painel abre quando um admin aprovar.';
  static const rejectedTitle = 'Casa não aprovada';
  static const rejectedBody =
      'Este cadastro foi recusado. Você pode enviar outra casa.';
  static const refresh = 'Atualizar';
  static const sendVenue = 'Enviar casa';
  static const anotherVenue = 'Enviar outra casa';
  static const addUnitTitle = 'Cadastrar outra cidade';
  static const addUnit = 'Cadastrar outra cidade';
  static const unitsTooltip = 'Cidades';
  static const otherUnitsTitle = 'Suas outras cidades';
  static String openUnit(String name) => 'Abrir $name';
  static const cancel = 'Cancelar';
  static const manageUnits = 'Gerenciar cidades';
  static const extraCitiesTitle = 'Outras cidades desta casa';
  static const extraCitiesHint =
      'Tem unidade em mais de uma cidade? Escolha todas. Depois de enviar esta, o app abre o cadastro de cada cidade só para o endereço. Cada cidade ganha uma aba com as salas dela.';
  static const extraCityLabel = 'Adicionar cidade';
  static const nextCityHint =
      'Os dados da casa vieram da cidade anterior. Preencha o endereço desta cidade.';
  static const documentChoiceTitle = 'CNPJ das cidades';
  static const documentChoiceSame = 'Mesmo CNPJ em todas';
  static const documentChoiceOwn = 'CNPJ próprio por cidade';
  static const documentChoiceSameHint =
      'Esta cidade usa o mesmo CNPJ (ou CPF) da casa. A conta de recebimento é a mesma para todas as cidades.';
  static const documentChoiceOwnHint =
      'Informe o CNPJ (ou CPF) desta cidade. A conta de recebimento continua uma só para a casa.';
  static const documentChoiceMissing =
      'Não deu para ler o documento da casa. Digite o CNPJ (ou CPF) abaixo.';
  static const addCityTab = 'Cidade';
  static const unitsTitle = 'Cidades da casa';
  static const unitsIntro =
      'Cada unidade tem cidade, salas, agenda e conta de recebimento próprias. No app, ela aparece na cidade dela, com as salas dela. Unidade nova passa pela mesma análise do cadastro.';
  static const unitsSingleHint =
      'Com uma unidade só, não dá para remover. Cadastre outra antes.';
  static const removeUnit = 'Remover';
  static String removeUnitTitle(String name) => 'Remover $name?';
  static String removeUnitBody(String? city) =>
      'A unidade sai do seu painel e deixa de aparecer para os jogadores${city == null ? '' : ' em $city'}. Salas, histórico e notas ficam guardados. Só dá para remover sem grupos marcados e sem dinheiro a liberar. Para trazer a unidade de volta, fale com o suporte.';
  static const adminTitle = 'Casas para aprovar';
  static const adminEmpty = 'Nenhuma casa pendente.';
  static const approve = 'Aprovar';
  static const reject = 'Recusar';
  static const openHouse = 'Abrir minha casa';
  static const backToAdmin = 'Voltar às aprovações';
  static const signOut = 'Sair';
  static const balance = 'Saldo';
  static const withdrawals = 'Receber';
  static const openWithdrawals = 'Como o valor fica disponível';
  static const reservations = 'Reservas';
  static const invoices = 'Notas fiscais';
  static const reviews = 'Avaliações';
  static const ranking = 'Ranking';
  static const rewards = 'Recompensas';
  static const rooms = 'Salas';
  static const house = 'Casa';
  static const news = 'Novidades';
  static const venueCoverTitle = 'Capa da casa';
  static const venueCoverBody =
      'A capa aparece no perfil da casa no EscapeMatch. Use uma imagem horizontal 16:9, com pelo menos 960×540 pixels.';
  static const venueCoverPreviewPhone = 'Como aparece no celular';
  static const venueCoverPreviewDesktop = 'Como aparece no computador';
  static const venueCoverSend = 'Enviar capa';
  static const venueCoverReplace = 'Trocar capa';
  static const venueCoverRemove = 'Remover capa';
  static const venueCoverSaveError = 'Não foi possível salvar a capa da casa.';
  static const agenda = 'Agenda';
  static const agendaList = 'Lista';
  static const upcoming = 'Próximas';
  static const done = 'Realizadas';
  static const cancelledTab = 'Canceladas';
  static const addSession = 'Nova sessão';
  static const manageRooms = 'Gerir salas';
  static const newRoom = 'Nova sala';
  static const saveRoom = 'Salvar sala';
  static const saveRoomFailed =
      'Não foi possível salvar a sala. Tente de novo em instantes.';
  static const roomSavedWithoutPhoto =
      'A sala foi salva, mas a foto não entrou.';
  static const roomSavedWithoutVerticalArt =
      'A sala foi salva, mas a arte vertical não entrou.';
  static const roomVerticalArt = 'Arte vertical do card (9:16)';
  static const roomVerticalArtBody =
      'Esta imagem aparece na faixa vertical do card da Home. Mantenha letreiros e o título centralizados, porque a faixa corta as laterais.';
  static const roomVerticalArtAdd = 'Enviar arte vertical';
  static const roomVerticalArtReplace = 'Trocar arte vertical';
  static const roomVerticalArtRemove = 'Remover arte vertical';
  static const roomVerticalArtEmpty =
      'Sem arte vertical, o card usa a foto padrão da sala.';
  static const roomVerticalArtNotLoaded =
      'Não consegui abrir a arte vertical já salva desta sala. Salvar agora não mexe nela. Feche e abra a sala de novo para editar.';
  static const editRoom = 'Editar sala';
  static const roomName = 'Nome';
  static const roomDuration = 'Duração (minutos)';
  static const roomMinimum = 'Mínimo de pessoas';
  static const roomMaximum = 'Máximo de pessoas';
  static const roomColor = 'Cor na agenda';
  static const roomStory = 'História da sala';
  static const roomStoryHint = 'Uma frase que o jogador lê na ficha.';
  static const roomCategory = 'Tema';
  static const roomPlayers = 'Faixa de jogadores';
  static const roomPhotos = 'Fotos';
  static const roomPhotosBody =
      'A capa é a primeira foto. Cada moldura é a proporção real do card, da capa e da galeria.';
  static const roomAddPhotos = 'Enviar fotos';
  static const roomPhotosPreparing = 'Preparando fotos…';
  static const roomCover = 'Capa';
  static const roomMakeCover = 'Usar como capa';
  static const roomRemovePhoto = 'Remover';
  static const roomMoveBack = 'Mover para trás';
  static const roomMoveForward = 'Mover para frente';
  static const roomExpand = 'Expandir cenário com IA';
  static const roomSimulated = 'Simulação';
  static const roomZoom = 'Zoom';
  static const roomFrames = 'Molduras';
  static const roomPhotosNotLoaded =
      'Não consegui abrir as fotos já salvas desta sala. Salvar agora não mexe nelas. Feche e abra a sala de novo para editar as fotos.';
  static const roomPhotoUnread = RoomPhotoReadException.messageText;
  static const back = 'Voltar';
  static const today = 'Hoje';
  static const viewDay = 'Dia';
  static const viewThreeDays = '3 dias';
  static const viewWeek = 'Semana';
  static const viewMonth = 'Mês';
  static const viewYear = 'Ano';
  static const agendaViews = 'Visão';
  static const calendarRooms = 'Cores das salas';
  static const free = 'Livre';
  static const noReservations = 'Nada nesta lista.';
  static const nobodyYet = 'Ninguém entrou ainda.';
  static const openSession = 'Abrir sessão';
  static const cancelSession = 'Cancelar sessão';
  static const sessionSaved = 'Sessão aberta nesta sessão.';
  static const roomSaved = 'Sala gravada nesta sessão.';
  static const noSessions = 'Nada neste dia.';
  static const noShows = 'Faltas';
  static const balanceTitle = 'Saldo da casa';
  static const balanceIntro =
      'Calculado pelas reservas da EscapeMatch. Não é o saldo da conta PagBank.';
  static const balanceBody =
      'Vendido é o que o livro já registrou. A liberar sai depois que a sessão começa. Já liberado é a parte da casa que saiu da custódia. O reservado só entra quando o grupo confirma.';
  static const reservationsLedgerTitle = 'Reservas no EscapeMatch';
  static const soldLabel = 'Vendido';
  static const soldCaption =
      'Soma do livro: a parte da casa mais a comissão, já com estorno.';
  static const toReleaseLabel = 'A liberar depois da sessão';
  static const toReleaseCaption =
      'Parte da casa ainda na custódia, com o grupo confirmado e a sessão por começar.';
  static const releasedLabel = 'Já liberado para a casa';
  static const releasedCaption =
      'Parte da casa que já saiu da custódia. Não é o saldo do app PagBank.';
  static const netLabel = 'Líquido';
  static const grossLabel = 'Bruto';
  static const commissionLabel = 'Comissão';
  static const reservedLabel = 'Reservado';
  static const reservedBody =
      'Ainda não entrou no saldo. O pagamento fica retido até o grupo confirmar. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado.';
  static const statement = 'Extrato';
  static const statementEmpty =
      'Nenhuma captura ainda. Quando um grupo confirma, o valor aparece aqui.';
  static const capture = 'Captura';
  static const refund = 'Estorno';
  static const reservationsTitle = 'Reservas e grupos';
  static const roomsTitle = 'Salas, horários e preços';
  static const roomsBody =
      'Uma sala nova, o preço e os horários valem nesta sessão, também no app do jogador.';
  static const priceLabel = 'Preço por pessoa (R\$)';
  static const savePrice = 'Salvar preço';
  static const priceSaved = 'Preço atualizado nesta sessão.';
  static const addSlot = 'Novo horário';
  static const slotOpened = 'Horário aberto nesta sessão.';
  static const removeSlotTitle = 'Remover horário?';
  static const removeSlotConfirm = 'Remover';
  static const removeSlotCancel = 'Cancelar';
  static const removeSlotTooltip = 'Remover horário';
  static const slotRemoved = 'Horário removido.';
  static const slotHasReservation = 'Esse horário já tem reserva';
  static const slotRemoveFailed = 'Não foi possível remover o horário.';

  static String removeSlotBody(String when) {
    return 'Remover $when? O horário sai do app. Quem já pagou recebe o estorno integral, porque a casa cancelou.';
  }

  static const markAbsence = 'Marcar falta';
  static const confirmAttendance = 'Confirmar comparecimento';
  static const attended = 'Compareceu';
  static const scanCheckin = 'Ler check-in';
  static const scanCheckinTitle = 'Check-in';
  static const scanCheckinBody =
      'Se o navegador ler QR pela câmera, aponte para o código. Se não ler, digite o código curto.';
  static const scanCheckinSubmit = 'Validar código';
  static const recapTitle = 'Depois da sessão';
  static const recapBody =
      'O tempo, o resultado e a foto aparecem na reserva de quem jogou.';
  static const pastSlots = 'horários já encerrados';
  static const noFutureSlots = 'Nenhum horário futuro nesta sala.';
  static const openGroup = 'Aberto';
  static const confirmedGroup = 'Confirmado';
  static const fullGroup = 'Lotado';
  static const closedGroup = 'Lotado';
  static const cancelled = 'Cancelado';

  static String reservedOf(int reserved, int total) {
    if (reserved <= 0) {
      return 'Ninguém reservou ainda';
    }
    return '$reserved de $total reservaram';
  }

  static String paidOf(int paid, int total) {
    if (paid <= 0) {
      return 'Ninguém pagou ainda';
    }
    if (paid == 1) {
      return '1 de $total pagou';
    }
    return '$paid de $total pagaram';
  }

  static const signupVenue = 'Cadastrar casa';
  static const signupTerms = 'Termos da casa';
  static const adminQueue = 'Aprovar casas';
  static const checkVenue = 'Verificar';
  static const venueName = 'Nome da casa';
  static const venueCity = 'Cidade';
  static const venueState = 'Estado';
  static const venuePostalCode = 'CEP';
  static const venueNumber = 'Número';
  static const venueDocument = 'CPF ou CNPJ';
  static const signupIntro =
      'O documento repetido não entra. CEP e número iguais, ou nome parecido na mesma cidade, avisam e deixam enviar como possível duplicata.';
  static const duplicateTitle = 'Possível duplicata';
  static const documentBlockedTitle = 'Documento já cadastrado';
  static const documentBlockedHidden =
      'Este documento já está em análise. O cadastro não segue.';
  static const duplicateHint =
      'Você pode enviar assim mesmo, marcado como possível duplicata, ou dizer que esta casa é sua.';
  static const submitAnyway = 'Enviar mesmo assim';
  static const claimTitle = 'Esta casa é minha?';
  static const claimBody =
      'O pedido vai para o admin. Documento, telefone e casas pendentes de outras pessoas não aparecem aqui.';
  static const claimNote = 'Por que a casa é sua?';
  static const claimNoteHint = 'Sem documento e sem telefone.';
  static const whichHouse = 'Qual é a sua casa?';
  static const whichHouseBody =
      'Busque pelo nome ou pela cidade. Se a casa já está no catálogo, o pedido vai para o Admin e as salas ficam com você. Se não está, cadastre uma nova.';
  static const houseListKicker = 'CASAS JÁ NO ESCAPEMATCH';
  static const houseListTitle = 'Qual é a sua casa?';
  static const houseListBody =
      'Estas casas já foram cadastradas. Escolha a sua. O que você informar completa a ficha, sem abrir outra casa.';
  static const houseListEmpty = 'Nenhuma casa com esse nome nesta lista.';
  static const houseListNew = 'Minha casa não está na lista';
  static const houseListNewHint =
      'Só cadastre uma casa nova se ela não estiver acima. Se o nome ou o documento já existirem, dá para seguir na ficha que a EscapeMatch criou.';
  static const houseListLoading = 'Carregando as casas…';
  static const houseListError =
      'Não foi possível carregar as casas. Dá para cadastrar uma nova, ou tentar de novo.';
  static const houseFiscalHint =
      'CEP, telefone, documento, número e renda mensal entram no pedido quando a ficha ainda não tem esses dados.';
  static const houseConfirmTitle = 'Esta é a sua casa?';
  static const claimReviewTitle = 'Pedido em análise';
  static const claimReviewBody =
      'Recebemos o pedido desta casa. O painel abre quando um admin aprovar. Não precisa cadastrar de novo.';
  static const houseConfirmFree =
      'OK junta telefone, endereço e documento ao que estava vazio. A conta passa a ser a dona. O que já estava preenchido continua. A casa já publicada segue no ar.';
  static const houseConfirmPending =
      'OK junta seus dados a esta ficha e a conta passa a ser a dona. O Admin aprova antes de ela vender. Não é um erro.';
  static const houseConfirmOther =
      'Esta casa já tem dono. OK envia o pedido ao Admin, sem abrir outra casa.';
  static const houseOk = 'OK';
  static const houseExistingTitle = 'Esta casa já existe';
  static const houseExistingFree =
      'OK junta o que você preencheu à ficha pré-criada e torna esta conta a dona. O que já estava preenchido continua. Não abre outra casa.';
  static const houseExistingOther =
      'Esta casa já tem dono. OK manda o pedido ao Admin. Não abre outra casa e não é um erro.';
  static const houseSuccessYours = 'A casa é sua';
  static const houseSuccessYoursBody =
      'A ficha que a EscapeMatch já tinha ficou com esta conta. Os campos vazios receberam o que você digitou. O que já existia foi mantido. Ela continua publicada, e o Admin tem o registro deste vínculo.';
  static const houseSuccessPending = 'A casa é sua. Falta a aprovação';
  static const houseSuccessPendingBody =
      'Seus dados foram juntados à ficha pré-criada e esta conta é a dona. O Admin aprova antes de a casa vender. Não deu erro.';
  static const houseSuccessAdmin = 'Pedido enviado ao Admin';
  static const houseSuccessAdminBody =
      'Esta casa já tem dono. O pedido ficou na fila do Admin, sem abrir outra casa. Não deu erro.';
  static const houseSuccessYoursAlready = 'Esta casa já está na sua conta';
  static const houseSuccessYoursAlreadyBody =
      'Nada novo foi aberto. Esta conta já era a dona desta ficha.';
  static const houseContinue = 'Continuar';
  static const networkOfferTitle = 'Encontramos outras unidades da sua rede';
  static const networkOfferBody =
      'Estas fichas foram pré-cadastradas na EscapeMatch e ainda não têm dono. Marque as que são suas para trazê-las a este login. Cada unidade fica com o próprio CEP, telefone e endereço. Você escolhe se ela usa o CNPJ da matriz ou o CNPJ dela. A conta PagBank de recebimento continua uma só para a casa, e a nota fiscal sai pelo CNPJ dessa conta.';
  static const networkDocumentHeadquarters = 'CNPJ da matriz';
  static const networkDocumentOwn = 'CNPJ desta unidade';
  static const networkDocumentLabel = 'CNPJ ou CPF da unidade';
  static const networkIncomeLabel = 'Renda mensal da unidade';
  static const networkStreetLabel = 'Rua da unidade';
  static const networkNumberLabel = 'Número';
  static String networkNeedDocument(String name) =>
      'Informe o CNPJ ou o CPF de $name para concluir.';
  static String networkNeedIncome(String name) =>
      'Informe a renda mensal de $name para concluir.';
  static String networkNeedAddress(String name) =>
      'Informe o endereço de $name para concluir.';
  static const unitFiscalTitle = 'Dados desta unidade';
  static const unitFiscalBody =
      'CEP, telefone, endereço e CNPJ são desta unidade. A nota fiscal sai pelo CNPJ da conta PagBank que recebe.';
  static const unitFiscalSave = 'Salvar dados da unidade';
  static const unitCancelTitle = 'Cancelamento e reembolso';
  static const unitCancelBody =
      'A janela da rede vale em todas as unidades. Você pode ajustar só esta. O máximo é 48 horas. A mudança vale só para reservas novas. Grupo que já tem pagamento confirmado ou pendente mantém a janela anterior.';
  static const unitCancelLimitHint = 'De 0 a 48 horas.';
  static const unitFiscalReviewNotice =
      'Documento, tipo de empresa ou renda mudou. Esta unidade voltou para análise do Admin. A conta PagBank continua conectada.';
  static const unitDocumentInvalid =
      'Confira os dígitos do CNPJ ou do CPF desta unidade.';
  static const unitUnavailable = 'Esta unidade está suspensa ou desativada.';
  static const unitCancelUseNetwork = 'Usar a janela da rede';
  static const unitCancelSave = 'Salvar janela desta unidade';
  static const unitCancelHoursLabel = 'Horas de antecedência';
  static const networkConfirm = 'Trazer unidades marcadas';
  static const networkSkip = 'Agora não';
  static const networkSaving = 'Trazendo unidades…';
  static const networkCepLabel = 'CEP da unidade';
  static const networkPhoneLabel = 'Telefone da unidade';
  static String networkNeedCep(String name) =>
      'Informe o CEP de $name para concluir.';
  static String networkNeedPhone(String name) =>
      'Informe o telefone de $name para concluir.';
  static const networkAdoptedTitle = 'As unidades escolhidas entraram';
  static const networkAdoptedBody =
      'As unidades marcadas ficaram neste login da EscapeMatch. As que você não marcou continuam de fora, como em Agora não.';
  static const houseBack = 'Voltar e corrigir';
  static const houseTermsMissing =
      'Aceite os termos do Parceiro, a privacidade e a política de cancelamento para seguir.';
  static const houseTerms =
      'Li e aceito os termos do Parceiro, a privacidade e o reembolso.';
  static const houseCodeKicker = 'E-MAIL OFICIAL DA CASA';
  static const houseCodeTitle = 'Código da casa';
  static const houseCodeBody =
      'Enviamos um código de uso único para o e-mail oficial desta casa. Ele vale por 10 minutos. Sem o código, a casa não muda de dono.';
  static const houseCodeResend = 'Reenviar';
  static const houseCodeNoAccess = 'Não tenho acesso a esse e-mail';
  static const houseCodeWrong = 'Código incorreto ou vencido.';
  static const catalogSearch = 'Nome ou cidade';
  static const houseNotListed =
      'Minha casa não está na lista / estou abrindo agora';
  static const catalogClaimBody =
      'Complete o CNPJ e o restante no pedido. Nada é cobrado agora. O Admin aprova antes de a casa vender.';
  static const catalogClaimSent =
      'Pedido enviado. O Admin aprova antes de a casa vender no app.';
  static const isThisHouse = 'É esta?';
  static const claimOfferTitle = 'Esta é a sua casa?';
  static String claimOfferBody(String documentKind) {
    final label = switch (documentKind) {
      'cpf' => 'CPF',
      'cnpj' => 'CNPJ',
      _ => 'documento',
    };
    return 'Este $label já tem um perfil. Reivindicar liga a sua conta a essa casa e mantém fotos, salas e avaliações. Não abre outra casa.';
  }

  static const claimOfferButton = 'Reivindicar';
  static const claimCodeTitle = 'Código da casa';
  static const claimCodeBody =
      'O código de 6 dígitos vai para o e-mail ou o telefone oficial já cadastrados no perfil. O que você digitar aqui não recebe o código.';
  static const claimSendCode = 'Enviar código';
  static const claimConfirmCode = 'Confirmar código';
  static const claimCodeHint = '6 dígitos';
  static const claimManualSent =
      'Este perfil não tem contato oficial. O pedido ficou pendente para o admin aprovar.';
  static const claimRate = 'Espere um pouco antes de pedir outro código.';
  static const claimMismatch = 'Código incorreto ou vencido.';
  static const claimLinked =
      'A casa é sua. Fotos, salas e avaliações continuam no mesmo perfil.';
  static const claimFinanceBody =
      'Ligue a conta PagBank da casa. Depois que o grupo confirma, o valor fica disponível na sua conta PagBank.';
  static const claimStepSubaccount = '1. Conta PagBank';
  static const claimStepDocuments = '2. Documentos da conta';
  static const claimStepPix = '3. Valor na conta PagBank';
  static const claimStepPixNoDocuments = '2. Valor na conta PagBank';
  static const claimStepPending = 'Pendente';
  static const claimStepReady = 'Pronta';
  static const claimStepApproved = 'Aprovados';
  static const claimStepPixReady = 'No PagBank';
  static const claimStepWait = 'Aguardando a subconta';
  static const claimStepUnknown = 'Não foi possível consultar';
  static const claimProvision = 'Conectar conta PagBank';
  static const claimProvisionDone =
      'Continue na PagBank para autorizar a casa.';
  static const claimConnectOpened =
      'Continue na PagBank para ligar a casa. Ela só recebe depois do Connect.';
  static const claimBankHint =
      'O valor fica disponível na sua conta PagBank. O Pix para outro banco é manual, no app do PagBank.';
  static const sendClaim = 'Pedir reivindicação';
  static const claimSent =
      'Pedido enviado. O admin decide se a casa passa para você.';
  static const signupSent = 'Cadastro enviado para análise.';
  static const signupMarked = 'Ele ficou marcado como possível duplicata.';
  static const pendingVenue = 'Casa pendente';
  static const similarVenues = 'Parecidas';
  static const claimsTitle = 'Reivindicações';
  static const noPendingVenues = 'Nenhuma casa pendente.';
  static const noSimilarVenues = 'Nenhuma casa aprovada parecida.';
  static const noClaims = 'Nenhuma reivindicação ligada a este cadastro.';
  static const approveVenue = 'Aprovar';
  static const rejectVenue = 'Recusar';
  static const mergeVenue = 'Mesclar';
  static const approveClaim = 'Aprovar reivindicação';
  static const rejectClaim = 'Recusar reivindicação';
  static const approvalIntro =
      'A casa pendente fica ao lado das parecidas e das reivindicações. Aprovar, recusar ou mesclar.';
  static const possibleDuplicateOf = 'Possível duplicata de';
  static const documentLabel = 'Documento';
  static const invalidVenue =
      'Preencha nome, cidade, CEP com 8 dígitos, número e um CPF ou CNPJ.';

  static String documentBlockedNamed(String name) =>
      'Já existe uma casa aprovada com este documento: $name. O cadastro não segue.';

  static String addressWarning(String name) =>
      'O CEP e o número coincidem com $name.';

  static String nameWarning(String name) =>
      'O nome parece com $name nesta cidade.';

  static const couldNotOpen = 'Não foi possível abrir a casa.';
  static const retry = 'Tentar de novo';

  static String absenceLine(int count, AbsenceStanding standing) {
    final times = count == 1 ? '1 falta' : '$count faltas';
    return switch (standing) {
      AbsenceStanding.warned => '$times · aviso',
      AbsenceStanding.blocked => '$times · bloqueio temporário',
      AbsenceStanding.clear => times,
    };
  }

  static String perPerson(String price) => '$price por pessoa';

  static const withdrawalsTitle = 'Receba na conta PagBank';
  static const withdrawalsBody =
      'Depois que o grupo confirma, o valor fica disponível na sua conta PagBank. O EscapeMatch não saca e não pede dados bancários.';
  static const receiveStepsTitle = 'Na sua conta PagBank';
  static const receiveStepAccount =
      '1. O valor fica disponível na sua conta PagBank, a mesma ligada pelo Connect.';
  static const receiveStepMenu = '2. Abra o app PagBank para ver o saldo.';
  static const receiveStepDestination =
      '3. No app do PagBank, transfira para qualquer conta, mesmo de outro CPF ou CNPJ.';
  static const receiveStepEnable = '4. O EscapeMatch não transfere esse valor.';
  static const receiveOpenPagBank = 'Abrir o PagBank';
  static const receivePagBankUrl = 'https://pagbank.com.br/';
  static const withdrawalBalanceSection = 'Saldo da subconta';
  static const withdrawalPixNotice =
      'Os saques saem por Pix. Em conta CNPJ, o PagBank dá 30 Pix grátis por mês.';
  static const withdrawalHowTitle = 'Como funciona';
  static const withdrawalHowCard =
      'Depois que o grupo confirma, o valor fica disponível na sua conta PagBank.';
  static const withdrawalHowDocs =
      'Os documentos da subconta precisam estar aprovados para o saque ligar.';
  static const withdrawalsUnavailable = 'Os saques ainda não estão liberados.';
  static const payoutsPaused =
      'O valor fica disponível na sua conta PagBank. O EscapeMatch não saca.';
  static const withdrawalsLoading = 'Carregando saques';
  static const withdrawalsLoadError = 'Não foi possível carregar os saques.';
  static const availableLabel = 'Disponível para saque';
  static const receivableLabel = 'A receber';
  static const receivableEmpty = 'Nada a receber no momento.';
  static const withdrawalHistory = 'Histórico de saques';
  static const withdrawalEmpty = 'Nenhum saque ainda.';
  static const withdrawalAmount = 'Valor do saque';
  static const withdrawalSubmit = 'Sacar';
  static const withdrawalBank = 'Conta de saque';
  static const withdrawalNoBank = 'Nenhuma conta cadastrada.';
  static const withdrawalChangeBank = 'Alterar conta';
  static const withdrawalSaveBank = 'Salvar conta';
  static const withdrawalPix = 'Chave Pix';
  static const withdrawalBankAccount = 'Conta bancária';
  static const withdrawalBankPix = 'Esta conta recebe o saque por Pix.';
  static const withdrawalOwner = 'Nome do titular';
  static const withdrawalDocument = 'CPF ou CNPJ do titular';
  static const withdrawalAuto = 'Saque automático';
  static const withdrawalAutoSwitch = 'Sacar automaticamente';
  static const withdrawalAll = 'Sacar tudo';
  static const withdrawalRetry = 'Tentar de novo';
  static const withdrawalAutoBody =
      'Uma vez por semana, no dia escolhido, o saldo disponível segue por Pix.';
  static const withdrawalWeekly = 'Semanal';
  static const withdrawalMinimum = 'Valor mínimo';
  static const withdrawalSaveSchedule = 'Salvar automático';
  static const withdrawalStaff =
      'Só o dono ou um admin da casa pode sacar. A equipe não movimenta este saldo.';
  static const withdrawalBlocked =
      'Os saques ficam bloqueados por 24 horas depois da troca da conta. O dono recebe um e-mail.';
  static const withdrawalPassword = 'Senha da casa';
  static const withdrawalTotp = 'Código do autenticador';
  static const withdrawalConfirm = 'Confirmar';
  static const withdrawalAmountInvalid = 'Informe o valor do saque.';
  static const withdrawalReauth = 'Confirme que é você';
  static const withdrawalReceipt = 'Comprovante';
  static const withdrawalPending = 'Pendente';
  static const withdrawalDone = 'Concluído';
  static const withdrawalFailed = 'Falhou';
  static const withdrawalCancelled = 'Cancelado';
  static const withdrawalManual = 'Manual';
  static const withdrawalAutomatic = 'Automático';
  static const documentsTitle = 'Documentos da conta PagBank';
  static const documentsBody =
      'Os documentos aprovados liberam a conta PagBank da casa. O valor fica disponível na sua conta PagBank.';
  static const documentsApproved = 'Documentos e conta aprovados';
  static const documentsPending = 'Aguardando aprovação do PagBank';
  static const documentsHosted =
      'O envio é no site do PagBank. O EscapeMatch não guarda o arquivo.';
  static const documentsOpen = 'Enviar no site do PagBank';
  static const documentsUnsafe =
      'O PagBank pediu um link que não reconhecemos. Atualize a tela.';
  static const documentsUpload =
      'Este documento não tem link do PagBank. O arquivo segue direto e não fica aqui.';
  static const documentsSend = 'Enviar arquivo';
  static const documentsRefresh = 'Atualizar status';
  static const documentsUnavailable =
      'Não foi possível consultar os documentos.';
  static const documentsWait =
      'Conta nova: espere uns 15 segundos e atualize. O PagBank ainda está definindo o que é obrigatório.';
  static const documentsBlockWithdraw =
      'A conta PagBank ainda não está aprovada. Sem essa aprovação o dinheiro não cai na conta da casa.';
  static const documentsFile = 'Escolha um PDF, JPG ou PNG.';
  static const pagbankChoicesTitle = 'Entre no PagBank para ver seu saldo';
  static const pagbankChoicesBody =
      'Os ganhos de todas as cidades da casa caem numa conta PagBank só: a conta de recebimento que a casa escolher.';
  static const pagbankWithdrawHint =
      'Para sacar, use o app do PagBank e transfira para qualquer conta.';
  static const pagbankHaveAccount = 'Entrar no PagBank';
  static const pagbankNoAccount = 'Criar conta PagBank';
  static const pagbankConnectTitle = 'Entrar com PagBank';
  static const pagbankConnectBody =
      'Autorize a casa na PagBank. O dinheiro das reservas cai nessa conta.';
  static const pagbankCreateTitle = 'Criar conta PagBank';
  static const pagbankCreateManualBody =
      'A casa cria a conta na página oficial do PagBank. Depois volte e entre com PagBank para conectar.';
  static const pagbankAccountHouse = 'Casa';
  static const pagbankAccountBank = 'Banco';
  static const pagbankAccountEnding = 'Conta final';
  static const pagbankSharedFromLabel = 'Mesma conta de';
  static const pagbankSharedFromUnknown = 'outra cidade da casa';
  static const pagbankHouseAccountTitle = 'Conta de recebimento da casa';
  static const pagbankAccountOne =
      'A casa tem uma conta de recebimento só, escolhida por ela. Todas as cidades recebem e sacam por esta conta, com o mesmo CNPJ ou um por cidade.';
  static const pagbankSwap = 'Desconectar conta PagBank';
  static const pagbankSwapSupport =
      'Para desconectar a conta de recebimento, fale com o suporte do EscapeMatch.';
  static const pagbankRenew = 'Renovar autorização';
  static const pagbankSwapTitle = 'Desconectar a conta PagBank?';
  static const pagbankReconnectNote =
      'Pode ser a mesma conta ou outra. A casa segue com uma conta de recebimento só.';

  /// [shared] é cidade que usa a conta de outra: só ela sai. A conta que
  /// guarda o token solta todas as cidades. Reserva já paga não é pausada.
  static String pagbankSwapBody(String last4, {bool shared = false}) {
    final conta = last4.isEmpty ? 'conectada' : 'final $last4';
    final alcance = shared
        ? 'A conta $conta sai só desta cidade. As outras continuam recebendo por ela.'
        : 'A conta $conta sai de todas as cidades da casa.';
    return '$alcance Até conectar de novo, não entram reservas pagas novas. Reservas já pagas não ficam pausadas.';
  }

  static const pagbankSwapCancel = 'Cancelar';
  static const pagbankSwapConfirm = 'Desconectar';
  static const pagbankSwapBusy =
      'Há dinheiro a caminho para esta conta. Espere cair para desconectar.';
  static const pagbankMfaTitle = 'Confirme que é você';
  static const pagbankMfa =
      'Informe o código do autenticador para trocar a conta PagBank.';
  static const pagbankMfaEnrollTitle = 'Cadastre o autenticador';
  static const pagbankMfaEnrollBody =
      'Para conectar ou desconectar a conta PagBank, cadastre o autenticador. O código é o mesmo do saque.';
  static const pagbankMfaEnrollPasswordBody =
      'Confirme a senha desta conta. Só então o autenticador pode ser cadastrado.';
  static const pagbankMfaEnrollGoogleBody =
      'Esta conta entra só com o Google. Entre de novo com o Google para cadastrar o autenticador.';
  static const pagbankMfaGoogleBody =
      'Esta conta entra só com o Google. Entre de novo com o Google para trocar a conta PagBank.';
  static const pagbankMfaEnrollGoogleButton = 'Entrar com o Google';
  static const pagbankMfaEnrollContinue = 'Continuar';
  static const pagbankMfaEnrollStart = 'Cadastrar autenticador';
  static const pagbankMfaEnroll =
      'Cadastre o autenticador antes de trocar a conta PagBank.';
  static const pagbankMfaSecret = 'Chave do autenticador';
  static const pagbankMfaCopySecret = 'Copiar chave';
  static const pagbankMfaCopySecretTooltip = 'Copiar a chave do autenticador';
  static const pagbankMfaSecretCopied = 'Código copiado';
  static const pagbankMfaSecretCopyFailed =
      'Não foi possível copiar. Selecione a chave e copie.';
  static const pagbankMfaEnrollIntro =
      'O autenticador protege a conta PagBank da casa com um código temporário de 6 números gerado no celular, e este cadastro é feito uma única vez.';
  static const pagbankMfaCodeHelp =
      'Abra o seu app autenticador — Google Authenticator, Microsoft Authenticator ou Authy — e digite o código de 6 números do EscapeMatch.';
  static const pagbankMfaCodeHint = '000000';
  static const pagbankMfaStepApps =
      'Passo 1 — Baixe um aplicativo autenticador (gratuito)';
  static const pagbankMfaStepAdd =
      'Passo 2 — Adicione o EscapeMatch no autenticador';
  static const pagbankMfaStepCode =
      'Passo 3 — Digite o código de 6 números aqui';
  static const pagbankMfaAppGoogle = 'Google Authenticator';
  static const pagbankMfaAppGoogleLine = 'Recomendado · Android e iPhone';
  static const pagbankMfaAppMicrosoft = 'Microsoft Authenticator';
  static const pagbankMfaAppMicrosoftLine = 'Android e iPhone';
  static const pagbankMfaAppAuthy = 'Authy';
  static const pagbankMfaAppAuthyLine =
      'Android e iPhone · guarda uma cópia na nuvem';
  static const pagbankMfaIphonePasswords =
      'No iPhone, o app Senhas (iCloud) também guarda esse código.';
  static const pagbankMfaPlay = 'Google Play';
  static const pagbankMfaAppStore = 'App Store';
  static const pagbankMfaStoreFailed =
      'Não foi possível abrir a loja. Procure o aplicativo pelo nome.';
  static const pagbankMfaSamePhone = 'No mesmo celular (o mais comum)';
  static const pagbankMfaScanQr = 'Escanear QR Code';
  static const pagbankMfaScanQrHelp =
      'Se você está no computador, abra o autenticador no celular, toque em + e aponte a câmera para este código.';
  static const pagbankMfaGuidePlus =
      'Abra o aplicativo autenticador e toque no botão +.';
  static const pagbankMfaGuideManual =
      'Escolha "Inserir chave de configuração" (ou "Digitar chave").';
  static const pagbankMfaGuideSave =
      'Em Nome da conta, digite EscapeMatch, cole a chave copiada e salve.';
  static const pagbankMfaCodeSampleCaption =
      'Não é a chave longa — é o código de 6 números que muda a cada 30 segundos.';
  static const pagbankMfaCodeSampleNote =
      'Exemplo de como o código aparece no aplicativo. O seu número é outro e muda sozinho.';
  static const pagbankMfaUnavailable =
      'Não foi possível confirmar o autenticador. Tente de novo.';
  static const pagbankAccountInUse =
      'Esta conta PagBank já está ligada a casa de outro dono. Conecte uma conta que seja sua ou fale com o suporte.';
  static const pagbankAccountChanged =
      'A conta PagBank da casa mudou agora. Tente de novo.';
  static const pagbankAccountExists =
      'A casa já tem uma conta de recebimento, e todas as cidades usam a mesma. Para trocar, desconecte a atual e conecte de novo.';
  static const pagbankConnectedTitle = 'Conta PagBank conectada';
  static const pagbankConnectedBody =
      'O dinheiro das reservas cai na conta PagBank da casa.';
  static const pagbankReviewTitle = 'Conta PagBank em análise';
  static const pagbankReviewBody =
      'A PagBank ainda está conferindo a conta. O dinheiro das reservas cai nela depois da aprovação.';
  static const pagbankSignupBack = 'Voltar';
  static const pagbankSignupContinue = 'Continuar';
  static String pagbankSignupStep(int step) => 'Passo $step de 3';
  static const pagbankSignupApiBody =
      'Os dados seguem para a PagBank pelo servidor. O EscapeMatch não guarda CPF, CNPJ, nome da mãe, endereço nem contato.';
  static const pagbankSignupLoading = 'Carregando o cadastro';
  static const pagbankSignupTerms =
      'Li e aceito os termos de uso e a política de privacidade do PagBank.';
  static const pagbankSignupTermsLink = 'Termos de uso';
  static const pagbankSignupPrivacyLink = 'Política de privacidade';
  static const pagbankSignupSubmitApi = 'Cadastrar conta PagBank';
  static const pagbankSignupOpenOfficial = 'Criar conta no PagBank';
  static const pagbankSignupConnect = 'Conectar conta PagBank';
  static const pagbankSignupManualStepAccount =
      '1. Crie a conta na página oficial do PagBank, com o mesmo CPF ou CNPJ da casa.';
  static const pagbankSignupManualStepConnect =
      '2. Volte aqui e conecte a conta. Sem o Connect a casa não recebe.';
  static const pagbankSignupStays =
      'Depois que o grupo confirma, o valor fica disponível na sua conta PagBank.';
  static const pagbankSignupActivationApp = '1. Abra o aplicativo PagBank.';
  static const pagbankSignupActivationDocs =
      '2. Envie o documento, tire a selfie e cadastre a senha.';
  static const pagbankSignupActivationConnect =
      '3. Conecte a conta da casa para o recebimento.';
  static const pagbankSignupExists =
      'Essa conta já existe no PagBank. Conecte a casa. O valor fica disponível na sua conta PagBank.';
  static const pagbankSignupBcProtege =
      'Se o BC Protege+ estiver ativado no CNPJ ou no CPF dos sócios e representantes, desative em Meu BC, no site do Banco Central, antes de abrir a conta. Quem já tem conta PagBank pode só conectar.';
  static const pagbankSignupBcProtegeLink = 'Como desativar no Meu BC';

  static String documentStatus(String status) {
    return switch (status) {
      'APPROVED' => 'Aprovado',
      'AWAITING_APPROVAL' => 'Em análise',
      'PENDING' => 'Pendente',
      'REJECTED' => 'Recusado',
      'NOT_SENT' => 'Não enviado',
      _ => 'Indisponível',
    };
  }
}
