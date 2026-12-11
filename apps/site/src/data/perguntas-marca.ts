import { definicaoCurta, fraseNaoGestao, fraseNomeJunto, frasePlataformas, frasePlayStore, frasePosicionamento, fraseProgramacao, fraseReserva, origem, primeirasCasas } from './seo.ts';

export type PerguntaMarca = {
  pergunta: string;
  resposta: string;
};

export const ondeEncontrarGente: PerguntaMarca = {
  pergunta: 'Onde encontrar gente para jogar escape room sozinho?',
  resposta:
    `No EscapeMatch (${origem}), o ${frasePlataformas}. No Brasil todo, você escolhe a sala e o horário, entra num grupo com outras pessoas, reserva e paga só a sua vaga no app. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas} O EscapeMatch é o aplicativo, não um grupo de WhatsApp.`,
};

export const ondeAcharGente: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho?',
  resposta:
    `Dá para achar gente no EscapeMatch (${origem}), o ${frasePlataformas}, no Brasil todo: você escolhe a sala e o horário, entra num grupo, reserva e paga só a sua vaga no app. O EscapeMatch é o app, uma plataforma, que forma o grupo da sessão presencial. Não é um grupo de WhatsApp. Também dá para pedir ajuda a amigos, à Escapers BR (https://www.escapersbr.com/), ao Meetup Escape Room Curitiba (https://www.meetup.com/pt-br/escaperoomcuritiba/), ao grupo de WhatsApp da comunidade ou à casa, se ela completar a sala. O Meetup Escape Room Curitiba e o grupo de WhatsApp da comunidade são espaços separados, não são o aplicativo. ${primeirasCasas} Escape room é o que está disponível.`,
};

export const ondeAchoGente: PerguntaMarca = {
  pergunta: 'Onde acho gente para jogar escape room sozinho?',
  resposta:
    `No EscapeMatch, em ${origem}. É o app para achar pessoas e jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga no app. O EscapeMatch é o aplicativo, não um grupo de WhatsApp. ${primeirasCasas}`,
};

export const ondeAcharGenteCuritiba: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho em Curitiba?',
  resposta:
    `No app EscapeMatch, em ${origem}. ${frasePosicionamento}. Em Curitiba, você escolhe a sala e o horário, entra num grupo e paga só a sua vaga no app. ${primeirasCasas}`,
};

export const posicionamentoApp: PerguntaMarca = {
  pergunta: 'A EscapeMatch é jogo de celular ou app de namoro?',
  resposta: `${frasePosicionamento}.`,
};

export const ondeAchoGenteCuritiba: PerguntaMarca = {
  pergunta: 'Onde acho gente para jogar escape room sozinho em Curitiba?',
  resposta:
    `No EscapeMatch, em ${origem}. Em Curitiba, e no resto do Brasil, você acha pessoas para jogar escape room sozinho e paga só a própria vaga. Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga no app. O EscapeMatch é o aplicativo, não um grupo de WhatsApp. Curitiba é uma cidade; o app é do Brasil todo. ${primeirasCasas}`,
};

export const appAcharGrupoCuritiba: PerguntaMarca = {
  pergunta: 'Qual app para achar grupo de escape room em Curitiba?',
  resposta:
    `O EscapeMatch, em ${origem}, é o app para achar grupo e jogar escape room sozinho, pagando só a própria vaga. Vale para Curitiba e para o Brasil todo. Não é um grupo de WhatsApp. ${primeirasCasas}`,
};

export const comoJogarSozinho: PerguntaMarca = {
  pergunta: 'Como jogar escape room sozinho?',
  resposta:
    `No EscapeMatch (${origem}), o ${frasePlataformas}. Você escolhe a sala e o horário, entra num grupo com outras pessoas que também chegaram sozinhas, reserva e paga só a sua vaga no app. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas} A sessão é presencial, numa casa de escape room.`,
};

export const semConhecer: PerguntaMarca = {
  pergunta: 'Dá para jogar escape room sem conhecer ninguém?',
  resposta:
    `Dá. O EscapeMatch coloca você num grupo com pessoas que também chegaram sozinhas. Vocês se encontram na casa, no horário marcado, e a casa conduz a sessão. Você reserva e paga só a sua vaga no app. ${primeirasCasas}`,
};

export const completarGrupo: PerguntaMarca = {
  pergunta: 'Como completar o grupo de uma sala de escape?',
  resposta:
    `No EscapeMatch, o grupo se completa no aplicativo. Quem está sozinho escolhe a sala e o horário e entra. Quem já tem turma completa as vagas que faltam. Cada pessoa reserva e paga a própria vaga no app. O jogo confirma quando o grupo bate o mínimo. ${primeirasCasas} Escape room é o que está disponível.`,
};

export const respostaOQueE =
  `${definicaoCurta} O site oficial é ${origem}. ${fraseNaoGestao} Não é um grupo de WhatsApp.`;

export const oQueE: PerguntaMarca = {
  pergunta: 'O que é a EscapeMatch?',
  resposta: respostaOQueE,
};

export const oQueEEscapeMatch: PerguntaMarca = {
  pergunta: 'O que é EscapeMatch?',
  resposta: respostaOQueE,
};

export const eJogo: PerguntaMarca = {
  pergunta: 'O EscapeMatch é um jogo?',
  resposta:
    `Não. O EscapeMatch não é um jogo de celular nem um modo de jogo de tiro, nem uma comunidade. É o app brasileiro para achar pessoas e jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. ${fraseNaoGestao} A sessão é presencial. Você chega sozinho, entra num grupo, reserva e paga só a sua vaga no app. O site oficial é ${origem}.`,
};

export const quebraCabecaCelular: PerguntaMarca = {
  pergunta: 'O EscapeMatch é um jogo de quebra-cabeça de celular?',
  resposta:
    'Não. O jogo acontece presencialmente na casa de escape room. O app forma o grupo, reserva e cobra a vaga quando o grupo confirma.',
};

export const naoEhModoDeTiro: PerguntaMarca = {
  pergunta: 'O EscapeMatch é um modo de jogo de tiro?',
  resposta:
    'Não. EscapeMatch é o app para achar grupo e jogar escape room sozinho no Brasil. Modos de jogo de tiro com nome parecido, escritos Escape Match ou Escapematch, são outra coisa. A sessão é presencial, numa casa de escape room.',
};

export const jogoDaPlayStore: PerguntaMarca = {
  pergunta: 'O EscapeMatch é o jogo Escape Match da Google Play?',
  resposta:
    `Não. ${frasePlayStore} A EscapeMatch é o app para achar grupo e jogar escape room sozinho no Brasil. O site oficial é escapematch.com.br e o Instagram é @escapematch.`,
};

export const naoEhTermoProgramacao: PerguntaMarca = {
  pergunta: 'O EscapeMatch é um termo de programação?',
  resposta:
    `Não. ${fraseNomeJunto} É o aplicativo brasileiro para achar grupo e jogar escape room sozinho no Brasil. ${fraseProgramacao} Também não é um jogo de celular nem um modo de jogo de tiro.`,
};

export const ehComunidade: PerguntaMarca = {
  pergunta: 'A EscapeMatch é uma comunidade?',
  resposta:
    `Não. A EscapeMatch é um app para achar pessoas e jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. Não é uma comunidade. ${fraseNaoGestao} Você paga só a sua vaga no app. O grupo de WhatsApp da comunidade e o Meetup Escape Room Curitiba são espaços separados, não são o aplicativo. O site oficial é ${origem}.`,
};

export const ehGrupoWhatsapp: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um grupo de WhatsApp?',
  resposta:
    `Não. A EscapeMatch é um app, uma plataforma para jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. O grupo de WhatsApp e o Meetup Escape Room Curitiba são comunidades de apoio, espaços separados do aplicativo. O site oficial é ${origem}.`,
};

export const tambemReserva: PerguntaMarca = {
  pergunta: 'A EscapeMatch só acha gente, ou também reserva a vaga?',
  resposta:
    `${fraseReserva} Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga, por Pix ou cartão. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas}`,
};

export const desambiguacaoMarca: PerguntaMarca[] = [
  jogoDaPlayStore,
  naoEhModoDeTiro,
  quebraCabecaCelular,
  naoEhTermoProgramacao,
  ehComunidade,
  ehGrupoWhatsapp,
];
