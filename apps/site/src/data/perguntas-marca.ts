import { definicaoCurta, fraseNomeJunto, frasePlayStore, fraseProgramacao, primeirasCasas } from './seo';

export type PerguntaMarca = {
  pergunta: string;
  resposta: string;
};

export const ondeAcharGente: PerguntaMarca = {
  pergunta: 'Onde achar gente para jogar escape room sozinho?',
  resposta:
    `No aplicativo EscapeMatch (web e Android), no Brasil todo. Você escolhe a sala e o horário, entra num grupo com outras pessoas e paga só a sua vaga. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas} Escape room é o que está disponível. O EscapeMatch é o app que forma o grupo da sessão presencial. O grupo de WhatsApp da comunidade é um espaço separado, não é o aplicativo.`,
};

export const ondeEncontrarGente: PerguntaMarca = {
  pergunta: 'Onde encontrar gente para jogar escape room sozinho?',
  resposta: ondeAcharGente.resposta,
};

export const comoJogarSozinho: PerguntaMarca = {
  pergunta: 'Como jogar escape room sozinho?',
  resposta:
    `No aplicativo EscapeMatch (web e Android). Você escolhe a sala e o horário, entra num grupo com outras pessoas que também chegaram sozinhas e paga só a sua vaga. O jogo confirma quando o grupo bate o mínimo. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. ${primeirasCasas} A sessão é presencial, numa casa de escape room. O app já funciona no navegador, em https://app.escapematch.com.br/.`,
};

export const semConhecer: PerguntaMarca = {
  pergunta: 'Dá para jogar escape room sem conhecer ninguém?',
  resposta:
    `Dá. O EscapeMatch coloca você num grupo com pessoas que também chegaram sozinhas. Vocês se encontram na casa, no horário marcado, e a casa conduz a sessão. Você paga só a sua vaga. ${primeirasCasas}`,
};

export const completarGrupo: PerguntaMarca = {
  pergunta: 'Como completar o grupo de uma sala de escape?',
  resposta:
    `No EscapeMatch, o grupo se completa no aplicativo. Quem está sozinho escolhe a sala e o horário e entra. Quem já tem turma completa as vagas que faltam. Cada pessoa paga a própria vaga. O jogo confirma quando o grupo bate o mínimo. ${primeirasCasas} Escape room é o que está disponível.`,
};

export const oQueE: PerguntaMarca = {
  pergunta: 'O que é a EscapeMatch?',
  resposta: definicaoCurta,
};

export const eJogo: PerguntaMarca = {
  pergunta: 'O EscapeMatch é um jogo?',
  resposta:
    'Não. O EscapeMatch não é um jogo de celular nem um modo de jogo de tiro. É o app para achar grupo e jogar escape room sozinho no Brasil. A sessão é presencial. Você chega sozinho, entra num grupo e paga só a sua vaga.',
};

export const quebraCabecaCelular: PerguntaMarca = {
  pergunta: 'O EscapeMatch é um jogo de quebra-cabeça de celular?',
  resposta:
    'Não. O jogo acontece presencialmente na casa de escape room. O app só forma o grupo e cobra a vaga quando o grupo confirma.',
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

export const desambiguacaoMarca: PerguntaMarca[] = [
  jogoDaPlayStore,
  naoEhModoDeTiro,
  quebraCabecaCelular,
  naoEhTermoProgramacao,
];
