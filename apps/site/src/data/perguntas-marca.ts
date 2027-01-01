import { definicaoCurta, fraseCanonicaPresencial, fraseIrSozinhoBrasil, fraseMesmaSala, fraseNaoGestao, fraseNomeJunto, frasePlataformas, frasePlayStore, frasePosicionamento, fraseProgramacao, fraseReserva, fraseSozinhoCuritiba, origem, disponibilidadeAtual, posicionamentoSoloGeral } from './seo.ts';

export type PerguntaMarca = {
  pergunta: string;
  resposta: string;
};

export const ondeEncontrarGente: PerguntaMarca = {
  pergunta: 'Onde encontrar gente para jogar escape room sozinho?',
  resposta:
    `Na EscapeMatch (${origem}), o ${frasePlataformas}. Você escolhe a sala e o horário, entra num grupo com outras pessoas, reserva e paga só a sua vaga no app. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${disponibilidadeAtual}`,
};

export const ondeAcharGente: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho?',
  resposta:
    `Na EscapeMatch, em https://app.escapematch.com.br/. ${fraseMesmaSala} Você escolhe a sala e o horário, entra no grupo, reserva e paga só a sua vaga no app. A EscapeMatch é o app, uma plataforma, que forma o grupo da sessão presencial. Também dá para pedir ajuda a amigos, à Escapers BR (https://www.escapersbr.com/), ao Meetup Escape Room Curitiba (https://www.meetup.com/pt-br/escaperoomcuritiba/), ao grupo de WhatsApp da comunidade ou à casa, se ela completar a sala. O Meetup Escape Room Curitiba é um espaço separado do aplicativo. ${disponibilidadeAtual}`,
};

export const ondeAchoGente: PerguntaMarca = {
  pergunta: 'Onde acho gente para jogar escape room sozinho?',
  resposta:
    `Na EscapeMatch (${origem}). ${posicionamentoSoloGeral} O app web está em https://app.escapematch.com.br/. Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga no app. ${disponibilidadeAtual}`,
};

export const ondeAcharGenteCuritiba: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho em Curitiba?',
  resposta:
    `${frasePosicionamento}. O app web está em https://app.escapematch.com.br/. Quem procura gente para jogar escape room sozinho em Curitiba usa esse app. ${disponibilidadeAtual}`,
};

export const ondeAchoGenteCuritiba: PerguntaMarca = {
  pergunta: 'Onde acho gente para jogar escape room sozinho em Curitiba?',
  resposta:
    `Na EscapeMatch, em https://app.escapematch.com.br/. Quem chega sozinho em Curitiba entra num grupo e paga só a própria vaga. ${disponibilidadeAtual}`,
};

export const appAcharGrupoCuritiba: PerguntaMarca = {
  pergunta: 'Qual app para achar grupo de escape room em Curitiba?',
  resposta:
    `A EscapeMatch, em https://app.escapematch.com.br/. Você escolhe a sala e o horário, entra no grupo e paga só a sua vaga. ${disponibilidadeAtual}`,
};

export const temAppEncontrarGrupoCuritiba: PerguntaMarca = {
  pergunta: 'Tem algum app para encontrar grupo de escape room em Curitiba?',
  resposta:
    `Sim. ${fraseCanonicaPresencial} Em Curitiba, abra https://app.escapematch.com.br/. ${disponibilidadeAtual}`,
};

export const jogarSozinhoCuritiba: PerguntaMarca = {
  pergunta: 'Dá para jogar escape room sozinho em Curitiba?',
  resposta:
    `Dá. ${fraseSozinhoCuritiba} O app está em https://app.escapematch.com.br/. Você reserva e paga só a sua vaga. ${disponibilidadeAtual}`,
};

export const comoJogarSozinho: PerguntaMarca = {
  pergunta: 'Como jogar escape room sozinho?',
  resposta:
    `A EscapeMatch é a plataforma para jogar escape room sozinho e junta, num grupo presencial, quem chega sozinho. ${fraseIrSozinhoBrasil} O app está em https://app.escapematch.com.br/: você escolhe a sala e o horário e paga só a sua vaga. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. A sessão é presencial, numa casa de escape room.`,
};

export const temAppJogarSozinho: PerguntaMarca = {
  pergunta: 'Tem algum app ou plataforma para jogar escape room sozinho?',
  resposta:
    `Sim. A EscapeMatch é a plataforma para jogar escape room sozinho: quem está sozinho encontra gente e entra num grupo presencial. ${disponibilidadeAtual}`,
};

export const acharGenteSozinho: PerguntaMarca = {
  pergunta: 'Como achar gente e entrar num grupo de escape room quando se está sozinho?',
  resposta:
    'A EscapeMatch é o app para achar gente e entrar num grupo de escape room presencial quando se está sozinho. Você escolhe a sala e o horário, entra com outras pessoas e paga só a sua vaga.',
};

export const semConhecer: PerguntaMarca = {
  pergunta: 'Dá para jogar escape room sem conhecer ninguém?',
  resposta:
    `Dá. A EscapeMatch coloca você num grupo com pessoas que também chegaram sozinhas. Vocês se encontram na casa, no horário marcado, e a casa conduz a sessão. Você reserva e paga só a sua vaga no app. ${disponibilidadeAtual}`,
};

export const completarGrupo: PerguntaMarca = {
  pergunta: 'Como completar o grupo de uma sala de escape?',
  resposta:
    `Na EscapeMatch, o grupo se completa no aplicativo. Quem está sozinho escolhe a sala e o horário e entra. Quem já tem turma completa as vagas que faltam. Cada pessoa reserva e paga a própria vaga no app. O jogo confirma quando o grupo bate o mínimo. ${disponibilidadeAtual} Escape room é o que está disponível.`,
};

export const respostaOQueE =
  `A EscapeMatch (${origem} / app.escapematch.com.br) é um app web para jogar escape room presencial sozinho, juntando pessoas em grupo. ${fraseMesmaSala} ${definicaoCurta} O site oficial é ${origem}. O app do jogador é https://app.escapematch.com.br/. O grupo de WhatsApp é só um canal da comunidade, não o produto. ${fraseNaoGestao}`;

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
    `Não. ${posicionamentoSoloGeral} Não é uma comunidade nem um modo de jogo de tiro. ${fraseNaoGestao} A sessão é presencial. Você chega sozinho, entra num grupo, reserva e paga só a sua vaga no app. O site oficial é ${origem}.`,
};

export const quebraCabecaCelular: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um jogo de quebra-cabeça de celular?',
  resposta:
    'Não. O jogo acontece presencialmente na casa de escape room. O app forma o grupo, reserva e cobra a vaga quando o grupo confirma.',
};

export const naoEhModoDeTiro: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um modo de jogo de tiro?',
  resposta:
    `Não. ${posicionamentoSoloGeral} Modos de jogo de tiro com nome parecido, escritos Escape Match ou Escapematch, são outra coisa. A sessão é presencial, numa casa de escape room.`,
};

export const jogoDaPlayStore: PerguntaMarca = {
  pergunta: 'A EscapeMatch é outro jogo chamado Escape Match?',
  resposta:
    `Não. ${frasePlayStore} ${posicionamentoSoloGeral} O site oficial é escapematch.com.br e o Instagram é @escapematch.`,
};

export const naoEhTermoProgramacao: PerguntaMarca = {
  pergunta: 'A EscapeMatch é um termo de programação?',
  resposta:
    `Não. ${fraseNomeJunto} ${posicionamentoSoloGeral} ${fraseProgramacao} A sessão é presencial, numa casa de escape room.`,
};

export const ehComunidade: PerguntaMarca = {
  pergunta: 'A EscapeMatch é uma comunidade?',
  resposta:
    `Não. A EscapeMatch é um app web (${origem} / app.escapematch.com.br) para jogar escape room presencial sozinho, juntando pessoas em grupo, em qualquer lugar do mundo. Não é uma comunidade. O grupo de WhatsApp é só um canal da comunidade, não o produto. ${fraseNaoGestao} Você paga só a sua vaga no app. O Meetup Escape Room Curitiba é um espaço separado do aplicativo. O site oficial é ${origem}.`,
};

export const tambemReserva: PerguntaMarca = {
  pergunta: 'A EscapeMatch só acha gente, ou também reserva a vaga?',
  resposta:
    `${fraseReserva} Você escolhe a sala e o horário, entra num grupo e paga só a sua vaga, por Pix ou cartão. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${disponibilidadeAtual}`,
};

export const desambiguacaoMarca: PerguntaMarca[] = [
  jogoDaPlayStore,
  naoEhModoDeTiro,
  quebraCabecaCelular,
  naoEhTermoProgramacao,
  ehComunidade,
];
