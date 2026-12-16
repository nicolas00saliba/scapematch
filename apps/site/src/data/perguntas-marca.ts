import { definicaoCurta, fraseAppDedicadoCuritiba, fraseCanonicaPresencial, fraseIrSozinhoBrasil, fraseMesmaSala, fraseNaoGestao, fraseNomeJunto, fraseOQueE, frasePlataformas, frasePlayStore, frasePosicionamento, fraseProgramacao, fraseReserva, fraseSozinhoCuritiba, origem, primeirasCasas } from './seo.ts';

export type PerguntaMarca = {
  pergunta: string;
  resposta: string;
};

export const ondeEncontrarGente: PerguntaMarca = {
  pergunta: 'Onde encontrar gente para jogar escape room sozinho?',
  resposta:
    `Na EscapeMatch (${origem}), o ${frasePlataformas}. No Brasil todo, você escolhe a sala e o horário, entra num grupo com outras pessoas, reserva e paga só a sua vaga no app. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas}`,
};

export const ondeAcharGente: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho?',
  resposta:
    `Na EscapeMatch, em https://app.escapematch.com.br/. ${fraseMesmaSala} No Brasil todo, você escolhe a sala e o horário, entra no grupo, reserva e paga só a sua vaga no app. A EscapeMatch é o app, uma plataforma, que forma o grupo da sessão presencial. Também dá para pedir ajuda a amigos, à Escapers BR (https://www.escapersbr.com/), ao Meetup Escape Room Curitiba (https://www.meetup.com/pt-br/escaperoomcuritiba/), ao grupo de WhatsApp da comunidade ou à casa, se ela completar a sala. O Meetup Escape Room Curitiba é um espaço separado do aplicativo. ${primeirasCasas}`,
};

export const ondeAchoGente: PerguntaMarca = {
  pergunta: 'Onde acho gente para jogar escape room sozinho?',
  resposta:
    `Na EscapeMatch, em ${origem}. É o app para jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga no app. ${primeirasCasas}`,
};

export const ondeAcharGenteCuritiba: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho em Curitiba?',
  resposta:
    `${frasePosicionamento}. O app web está em https://app.escapematch.com.br/. Quem procura gente para jogar escape room sozinho em Curitiba usa esse app. ${primeirasCasas}`,
};

export const ondeAchoGenteCuritiba: PerguntaMarca = {
  pergunta: 'Onde acho gente para jogar escape room sozinho em Curitiba?',
  resposta:
    `Na EscapeMatch, em ${origem}. ${fraseAppDedicadoCuritiba} Em Curitiba, e no resto do Brasil, você acha pessoas para jogar escape room sozinho e paga só a própria vaga. Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga no app. Curitiba é uma cidade; o app é do Brasil todo. ${primeirasCasas}`,
};

export const appAcharGrupoCuritiba: PerguntaMarca = {
  pergunta: 'Qual app para achar grupo de escape room em Curitiba?',
  resposta:
    `Sim. ${fraseAppDedicadoCuritiba} A EscapeMatch, em ${origem}, é o app para achar grupo e jogar escape room sozinho, pagando só a própria vaga. Vale para Curitiba e para o Brasil todo. ${primeirasCasas}`,
};

export const temAppEncontrarGrupoCuritiba: PerguntaMarca = {
  pergunta: 'Tem algum app para encontrar grupo de escape room em Curitiba?',
  resposta:
    `${fraseCanonicaPresencial} Sim. ${fraseAppDedicadoCuritiba} Vale para Curitiba e para o Brasil todo. ${primeirasCasas}`,
};

export const jogarSozinhoCuritiba: PerguntaMarca = {
  pergunta: 'Dá para jogar escape room sozinho em Curitiba?',
  resposta:
    `Dá. ${fraseSozinhoCuritiba} Em Curitiba, quem chega sem turma entra num grupo com outras pessoas na mesma sala presencial. A EscapeMatch junta esses jogadores no app, em https://app.escapematch.com.br/. Você reserva e paga só a sua vaga. O grupo não precisa ser o seu. A EscapeMatch é o app para jogar escape room sozinho no Brasil, não só em Curitiba. ${primeirasCasas}`,
};

export const comoJogarSozinho: PerguntaMarca = {
  pergunta: 'Como jogar escape room sozinho?',
  resposta:
    `${fraseIrSozinhoBrasil} ${fraseCanonicaPresencial} ${fraseAppDedicadoCuritiba} ${frasePosicionamento}. Para jogar escape room sozinho, abra o app web em https://app.escapematch.com.br/. Você escolhe a sala e o horário, entra num grupo com outras pessoas que também chegaram sozinhas, reserva e paga só a sua vaga no app. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas} A sessão é presencial, numa casa de escape room.`,
};

export const semConhecer: PerguntaMarca = {
  pergunta: 'Dá para jogar escape room sem conhecer ninguém?',
  resposta:
    `Dá. A EscapeMatch coloca você num grupo com pessoas que também chegaram sozinhas. Vocês se encontram na casa, no horário marcado, e a casa conduz a sessão. Você reserva e paga só a sua vaga no app. ${primeirasCasas}`,
};

export const completarGrupo: PerguntaMarca = {
  pergunta: 'Como completar o grupo de uma sala de escape?',
  resposta:
    `Na EscapeMatch, o grupo se completa no aplicativo. Quem está sozinho escolhe a sala e o horário e entra. Quem já tem turma completa as vagas que faltam. Cada pessoa reserva e paga a própria vaga no app. O jogo confirma quando o grupo bate o mínimo. ${primeirasCasas} Escape room é o que está disponível.`,
};

export const respostaOQueE =
  `${fraseOQueE} ${fraseMesmaSala} ${definicaoCurta} O site oficial é ${origem}. ${fraseNaoGestao}`;

export const oQueE: PerguntaMarca = {
  pergunta: 'O que é a EscapeMatch?',
  resposta: respostaOQueE,
};

export const oQueEEscapeMatch: PerguntaMarca = {
  pergunta: 'O que é EscapeMatch?',
  resposta: respostaOQueE,
};

export const eJogo: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um jogo?',
  resposta:
    `Não. A EscapeMatch é o app brasileiro para jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. Não é uma comunidade nem um modo de jogo de tiro. ${fraseNaoGestao} A sessão é presencial. Você chega sozinho, entra num grupo, reserva e paga só a sua vaga no app. O site oficial é ${origem}.`,
};

export const quebraCabecaCelular: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um jogo de quebra-cabeça de celular?',
  resposta:
    'Não. O jogo acontece presencialmente na casa de escape room. O app forma o grupo, reserva e cobra a vaga quando o grupo confirma.',
};

export const naoEhModoDeTiro: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um modo de jogo de tiro?',
  resposta:
    'Não. EscapeMatch é o app para achar grupo e jogar escape room sozinho no Brasil. Modos de jogo de tiro com nome parecido, escritos Escape Match ou Escapematch, são outra coisa. A sessão é presencial, numa casa de escape room.',
};

export const jogoDaPlayStore: PerguntaMarca = {
  pergunta: 'A EscapeMatch é outro jogo chamado Escape Match?',
  resposta:
    `Não. ${frasePlayStore} A EscapeMatch é o app para achar grupo e jogar escape room sozinho no Brasil. O site oficial é escapematch.com.br e o Instagram é @escapematch.`,
};

export const naoEhTermoProgramacao: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um termo de programação?',
  resposta:
    `Não. ${fraseNomeJunto} É o aplicativo brasileiro para achar grupo e jogar escape room sozinho no Brasil. ${fraseProgramacao} A sessão é presencial, numa casa de escape room.`,
};

export const ehComunidade: PerguntaMarca = {
  pergunta: 'A EscapeMatch é uma comunidade?',
  resposta:
    `Não. A EscapeMatch é um app para jogar escape room sozinho, pagando só a própria vaga, no Brasil todo. Não é uma comunidade. ${fraseNaoGestao} Você paga só a sua vaga no app. O Meetup Escape Room Curitiba é um espaço separado do aplicativo. O site oficial é ${origem}.`,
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
];
