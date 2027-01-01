import { acharGenteSozinho, eJogo, ehComunidade, oQueEEscapeMatch, temAppJogarSozinho } from './perguntas-marca';
import { fraseCanalWhatsapp, fraseNomeAtual, frasePlataformaReserva, fraseReservaJaFunciona } from './seo';

export type Pergunta = {
  pergunta: string;
  resposta: string;
};

export type Tema = {
  slug: string;
  nome: string;
  frase: string;
  seoTitulo: string;
  seoDescricao: string;
  perguntas: Pergunta[];
  relacionados: string[];
  saibaMais?: { rotulo: string; href: string };
};

export const temas: Tema[] = [
  {
    slug: 'grupo',
    nome: 'Grupo',
    frase: 'Como o time se forma e quando o jogo confirma.',
    seoTitulo: 'Grupo para quem está sozinho | EscapeMatch',
    seoDescricao: 'Dá para jogar escape room sozinho. O app te coloca num grupo e o jogo confirma no mínimo.',
    saibaMais: { rotulo: 'Guia: escape room sozinho', href: '/guia/escape-room-sozinho' },
    relacionados: ['pagamento', 'cancelamento'],
    perguntas: [
      {
        pergunta: 'Posso ir sozinho?',
        resposta:
          'Sim. Você escolhe a sala e o horário. O app te coloca num grupo com outros jogadores.',
      },
      {
        pergunta: 'Quando o jogo confirma?',
        resposta:
          'Quando o grupo bate o mínimo. A partir daí o jogo está confirmado e o grupo segue aberto até lotar.',
      },
      {
        pergunta: 'Quem chega depois do mínimo paga como?',
        resposta: 'Paga a própria vaga na hora, até o grupo lotar.',
      },
      {
        pergunta: 'Já tenho turma. Dá para usar o app?',
        resposta:
          'Dá. Você completa as vagas que faltam. Cada pessoa paga a própria vaga.',
      },
      {
        pergunta: 'E se o grupo não bater o mínimo?',
        resposta:
          'O jogo não confirma. O Pix é estornado e o cartão não é capturado.',
      },
      {
        pergunta: 'Como achar gente para jogar escape room sozinho?',
        resposta:
          'Pelo app: escolha a sala e o horário e entre no grupo. O guia de escape room sozinho descreve o caminho.',
      },
      oQueEEscapeMatch,
      ehComunidade,
      eJogo,
      temAppJogarSozinho,
      acharGenteSozinho,
      {
        pergunta: 'Qual é o nome atual da plataforma?',
        resposta: `${fraseNomeAtual} ${fraseReservaJaFunciona}`,
      },
      {
        pergunta: 'A EscapeMatch é um grupo de WhatsApp?',
        resposta: `${frasePlataformaReserva} ${fraseCanalWhatsapp}`,
      },
    ],
  },
  {
    slug: 'pagamento',
    nome: 'Pagamento',
    frase: 'Quando cobra, quanto e por onde o pagamento passa.',
    seoTitulo: 'Pagamento: dúvidas frequentes | EscapeMatch',
    seoDescricao: 'Você paga só a sua vaga, por Pix ou cartão, quando o grupo confirma.',
    relacionados: ['grupo', 'cancelamento'],
    perguntas: [
      {
        pergunta: 'Eu pago a reserva inteira?',
        resposta: 'Não. O preço é por pessoa. Você paga só a sua vaga.',
      },
      {
        pergunta: 'Quais formas de pagamento existem?',
        resposta:
          'Pix e cartão, processados pela PagBank. O app não guarda o número do cartão.',
      },
      {
        pergunta: 'Quando a cobrança acontece?',
        resposta:
          'Quando o grupo bate o mínimo e o jogo confirma. Quem entra depois paga a própria vaga na hora. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado.',
      },
      {
        pergunta: 'O app guarda o meu cartão?',
        resposta: 'Não. O app não guarda o número do cartão.',
      },
    ],
  },
  {
    slug: 'cancelamento',
    nome: 'Cancelamento',
    frase: 'O que acontece se você, o grupo ou a casa cancelar.',
    seoTitulo: 'Cancelamento: dúvidas frequentes | EscapeMatch',
    seoDescricao: 'Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado. Sair no prazo da sala (padrão de 2 horas) devolve o dinheiro.',
    relacionados: ['pagamento', 'grupo'],
    perguntas: [
      {
        pergunta: 'E se o grupo não confirmar?',
        resposta:
          'O Pix é estornado e o cartão não é capturado.',
      },
      {
        pergunta: 'Tem reembolso depois que o grupo confirma?',
        resposta:
          'Sim, dentro da antecedência da sala, no padrão de 2 horas. Fora desse prazo, o que já foi capturado não volta.',
      },
      {
        pergunta: 'E se a casa cancelar?',
        resposta: 'O valor é devolvido integralmente.',
      },
    ],
  },
  {
    slug: 'conta',
    nome: 'Conta',
    frase: 'Cadastro e entrada no app na web.',
    seoTitulo: 'Conta: dúvidas frequentes | EscapeMatch',
    seoDescricao: 'Crie a conta e ganhe 10% de desconto na primeira reserva.',
    relacionados: ['pontos', 'grupo'],
    perguntas: [
      {
        pergunta: 'Onde crio a conta?',
        resposta: 'No app, em https://app.escapematch.com.br/. A página do app explica como abrir no navegador.',
      },
      {
        pergunta: 'O desconto da primeira reserva vale para quem já tem conta?',
        resposta:
          'Não. Crie a conta e ganhe 10% de desconto na primeira reserva. Vale só para conta nova.',
      },
    ],
  },
  {
    slug: 'pontos',
    nome: 'Pontos',
    frase: 'Como ganhar, quando liberam e como usar.',
    seoTitulo: 'Pontos para jogar de graça | EscapeMatch',
    seoDescricao: 'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    relacionados: ['conta', 'pagamento'],
    perguntas: [
      {
        pergunta: 'Os pontos pagam a vaga?',
        resposta:
          'Cada reserva rende pontos que pagam até a vaga inteira na próxima. Os pontos não viram dinheiro para saque. Dá para pagar a reserva em dinheiro, em pontos ou nos dois.',
      },
      {
        pergunta: 'Quando os pontos entram?',
        resposta:
          'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
      },
      {
        pergunta: 'A partir de quando dá para usar?',
        resposta:
          'Dá para pagar a vaga em dinheiro, em pontos ou nos dois. Se a reserva for cancelada, os pontos usados são devolvidos.',
      },
      {
        pergunta: 'Quanto de desconto eu ganho na primeira reserva?',
        resposta: '10% de desconto na primeira reserva.',
      },
    ],
  },
  {
    slug: 'casas',
    nome: 'Casas',
    frase: 'Para quem tem uma casa parceira ou quer ser.',
    seoTitulo: 'Casas: dúvidas frequentes | EscapeMatch',
    seoDescricao: 'Como a casa recebe, o que entra na conta e como marcar um horário vazio.',
    relacionados: ['pagamento', 'cancelamento'],
    perguntas: [
      {
        pergunta: 'A casa paga sobre a agenda inteira?',
        resposta:
          'Não. A comissão incide só sobre o que o app vender. O padrão é 25%. Casas podem ter condição combinada.',
      },
      {
        pergunta: 'O horário vazio ainda dobra os pontos?',
        resposta:
          'Não. Desde 24/11/2026 a casa não paga um extra por causa do horário.',
      },
    ],
  },
];

export function temaPorSlug(slug: string): Tema {
  const achado = temas.find((item) => item.slug === slug);
  if (!achado) throw new Error(`tema ausente: ${slug}`);
  return achado;
}

export const perguntasVistas: { tema: string; pergunta: Pergunta }[] = [
  { tema: 'grupo', pergunta: temas[0].perguntas[9] },
  { tema: 'grupo', pergunta: temas[0].perguntas[10] },
  { tema: 'grupo', pergunta: temas[0].perguntas[1] },
  { tema: 'pagamento', pergunta: temas[1].perguntas[2] },
  { tema: 'cancelamento', pergunta: temas[2].perguntas[0] },
  { tema: 'pontos', pergunta: temas[4].perguntas[0] },
  { tema: 'conta', pergunta: temas[3].perguntas[1] },
  { tema: 'casas', pergunta: temas[5].perguntas[0] },
];
