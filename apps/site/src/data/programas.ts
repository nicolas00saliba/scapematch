export const regrasVersao = '2026-12-03';

export const comissaoPadrao = {
  percentual: 25,
  exemploReais: 100,
  nota: 'Casas podem ter condição combinada.',
} as const;

export type Icone =
  | 'presente'
  | 'moeda'
  | 'pessoas'
  | 'casa'
  | 'niveis'
  | 'relogio';

export type Programa = {
  id: string;
  rota: string;
  publico: 'jogador' | 'casa';
  icone: Icone;
  titulo: string;
  beneficio: string;
  apoio: string;
  passos: [string, string, string];
  regras: string;
  seoTitulo: string;
  seoDescricao: string;
  og: string;
  cta: { rotulo: string; href: string; externo?: boolean };
};

export const programas: Programa[] = [
  {
    id: 'boas-vindas',
    rota: '/vantagens',
    publico: 'jogador',
    icone: 'presente',
    titulo: 'Boas-vindas',
    beneficio: '10% de desconto na primeira reserva',
    apoio: '10% de desconto na primeira reserva.',
    passos: ['Crie a conta', 'Ganhe 10% na primeira reserva', 'Jogue'],
    regras:
      '10% de desconto na primeira reserva.',
    seoTitulo: 'Vantagens e pontos | EscapeMatch',
    seoDescricao:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    og: '/assets/og/vantagens.png',
    cta: {
      rotulo: 'Crie sua conta e ganhe 10% de desconto na primeira reserva',
      href: 'https://app.escapematch.com.br/',
      externo: true,
    },
  },
  {
    id: 'pontos-de-volta',
    rota: '/vantagens',
    publico: 'jogador',
    icone: 'moeda',
    titulo: 'Pontos da reserva',
    beneficio: 'Até a vaga inteira na próxima',
    apoio: 'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    passos: ['Reserve', 'Pague sua vaga', 'Use os pontos na próxima'],
    regras:
      'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    seoTitulo: 'Vantagens e pontos | EscapeMatch',
    seoDescricao:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    og: '/assets/og/vantagens.png',
    cta: {
      rotulo: 'Crie sua conta e ganhe 10% de desconto na primeira reserva',
      href: 'https://app.escapematch.com.br/',
      externo: true,
    },
  },
  {
    id: 'niveis',
    rota: '/vantagens/niveis',
    publico: 'jogador',
    icone: 'niveis',
    titulo: 'Pontos na reserva',
    beneficio: 'Até a vaga inteira',
    apoio: 'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    passos: ['Jogue', 'Ganhe pontos', 'Use na próxima'],
    regras:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    seoTitulo: 'Pontos na reserva | EscapeMatch',
    seoDescricao:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    og: '/assets/og/niveis.png',
    cta: {
      rotulo: 'Crie sua conta e ganhe 10% de desconto na primeira reserva',
      href: 'https://app.escapematch.com.br/',
      externo: true,
    },
  },
  {
    id: 'horario-vazio',
    rota: '/para-casas/horario-vazio',
    publico: 'casa',
    icone: 'relogio',
    titulo: 'Horário vazio',
    beneficio: 'Sem pontos em dobro',
    apoio: 'A casa não paga um extra por causa do horário.',
    passos: ['Sem faixa extra', 'O ponto não dobra', 'A casa não paga o dobro'],
    regras:
      'Desde 24/11/2026 nenhuma faixa de horário dobra pontos. A casa não marca horário para isso e nada extra sai do repasse por causa do horário.',
    seoTitulo: 'Horário vazio não dobra pontos | EscapeMatch',
    seoDescricao:
      'A casa não paga um extra por causa do horário.',
    og: '/assets/og/horario-vazio.png',
    cta: {
      rotulo: 'Marcar no Parceiro',
      href: 'https://parceiro.escapematch.com.br/',
      externo: true,
    },
  },
];

export const programasJogador = programas.filter((item) => item.publico === 'jogador');
export const programasCasa = programas.filter((item) => item.publico === 'casa');

export function programaPorId(id: string): Programa {
  const achado = programas.find((item) => item.id === id);
  if (!achado) throw new Error(`programa ausente: ${id}`);
  return achado;
}

export const regrasVagaGratis = [
  'Dá para pagar em dinheiro, em pontos ou nos dois. Não há mínimo de pontos nem teto de 30%.',
  'Se a reserva for cancelada, os pontos usados são devolvidos.',
];

export const regrasJogador = [
  'Cada reserva rende pontos que pagam até a vaga inteira na próxima. Os pontos não viram dinheiro para saque.',
  'Crie a conta e ganhe 10% de desconto na primeira reserva.',
  'Se a reserva for cancelada, os pontos ganhos nela também saem da conta.',
];

export const regrasCasa: string[] = [];

export const regrasFraude: { titulo: string; texto: string }[] = [];
