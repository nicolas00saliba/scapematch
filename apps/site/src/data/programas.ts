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
      'Cada reserva paga rende pontos. Esses pontos pagam até a vaga inteira na próxima reserva.',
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
    id: 'indique-amigos',
    rota: '/vantagens/indique-amigos',
    publico: 'jogador',
    icone: 'pessoas',
    titulo: 'Pontos na reserva',
    beneficio: 'Até a vaga inteira na próxima',
    apoio: 'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    passos: ['Crie a conta', 'Reserve sua vaga', 'Use os pontos na próxima'],
    regras:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    seoTitulo: 'Pontos na reserva | EscapeMatch',
    seoDescricao:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    og: '/assets/og/indique-amigos.png',
    cta: {
      rotulo: 'Crie sua conta e ganhe 10% de desconto na primeira reserva',
      href: 'https://app.escapematch.com.br/',
      externo: true,
    },
  },
  {
    id: 'indique-uma-casa',
    rota: '/vantagens/indique-uma-casa',
    publico: 'jogador',
    icone: 'casa',
    titulo: 'Como usar os pontos',
    beneficio: 'Dinheiro, pontos ou os dois',
    apoio: 'Dá para pagar a vaga em dinheiro, em pontos ou nos dois.',
    passos: ['Reserve', 'Escolha como pagar', 'Jogue'],
    regras:
      'Os pontos não viram dinheiro para saque. Dá para pagar a vaga em dinheiro, em pontos ou nos dois.',
    seoTitulo: 'Como usar os pontos | EscapeMatch',
    seoDescricao:
      'Cada reserva rende pontos que pagam até a vaga inteira na próxima. Dá para pagar em dinheiro, em pontos ou nos dois.',
    og: '/assets/og/indique-uma-casa.png',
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
    titulo: 'Pontos na próxima reserva',
    beneficio: 'Até a vaga inteira',
    apoio: 'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    passos: ['Jogue', 'Ganhe pontos', 'Use na próxima'],
    regras:
      'Crie a conta e ganhe 10% de desconto na primeira reserva. Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
    seoTitulo: 'Pontos na próxima reserva | EscapeMatch',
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
    id: 'casa-indique-casa',
    rota: '/para-casas/indique-uma-casa',
    publico: 'casa',
    icone: 'casa',
    titulo: 'Repasse das reservas',
    beneficio: 'Sobre o que o app vender',
    apoio: 'A comissão incide só sobre o que o app vender. O repasse entra nas próximas reservas.',
    passos: ['A casa entra', 'O jogador reserva', 'O repasse entra'],
    regras:
      'A comissão fica registrada na reserva. Se a reserva for cancelada ou estornada, o valor dela sai do repasse.',
    seoTitulo: 'Repasse das reservas | EscapeMatch',
    seoDescricao:
      'A comissão incide só sobre o que o app vender. O repasse entra nas próximas reservas.',
    og: '/assets/og/casa-indique-uma-casa.png',
    cta: {
      rotulo: 'Entrar no Parceiro',
      href: 'https://parceiro.escapematch.com.br/',
      externo: true,
    },
  },
  {
    id: 'casa-indique-jogadores',
    rota: '/para-casas/indique-jogadores',
    publico: 'casa',
    icone: 'pessoas',
    titulo: 'Reservas pelo app',
    beneficio: 'Cada pessoa paga a própria vaga',
    apoio: 'O jogador reserva e paga só a própria vaga no app. A casa recebe o repasse do que o app vender.',
    passos: ['O jogador cria a conta', 'Reserva a vaga', 'A casa recebe'],
    regras:
      'A comissão incide só sobre o que o app vender. O que a casa vende por fora fica de fora.',
    seoTitulo: 'Reservas pelo app | EscapeMatch',
    seoDescricao:
      'O jogador reserva e paga só a própria vaga no app. A casa recebe o repasse do que o app vender.',
    og: '/assets/og/indique-jogadores.png',
    cta: {
      rotulo: 'Entrar no Parceiro',
      href: 'https://parceiro.escapematch.com.br/',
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
    apoio: 'Horário vazio não muda os pontos da reserva. A casa não paga um extra por causa do horário.',
    passos: ['Sem faixa extra', 'O ponto não muda', 'A casa não paga extra'],
    regras:
      'Desde 24/11/2026 nenhuma faixa de horário muda os pontos da reserva. A casa não marca horário para isso e nada extra sai do repasse por causa do horário.',
    seoTitulo: 'Horário vazio não muda os pontos | EscapeMatch',
    seoDescricao:
      'Horário vazio não muda os pontos da reserva. A casa não paga um extra por causa do horário.',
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

export const regrasCasa = [
  'A comissão incide só sobre o que o app vender.',
  'Se a reserva for cancelada ou estornada, o valor dela sai do repasse.',
];

export const regrasFraude = [
  {
    titulo: 'Desconto da primeira reserva',
    texto: 'Os 10% de desconto na primeira reserva valem uma vez por pessoa.',
  },
];

export const sorteioPontos =
  'Cada reserva rende pontos que pagam até a vaga inteira na próxima.';
