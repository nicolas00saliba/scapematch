// Peças de campanha (páginas /palmilha e /holerite). Só o que o site
// público pode dizer: 10% na primeira reserva e pontos da reserva.
export const CODIGO_PECAS = '18581880';

export const FORMATO_CODIGO = /^[A-Z0-9]{8}$/;

export const textosPecas = {
  pontos: 'Cada reserva rende pontos que pagam até a vaga inteira na próxima.',
  pagamento: 'Dá para pagar a vaga em dinheiro, em pontos ou nos dois.',
  carencia: 'Crie a conta e ganhe 10% de desconto na primeira reserva.',
  indicacao: 'Crie a conta e ganhe 10% de desconto na primeira reserva.',
  desconto: 'Crie a conta e ganhe 10% de desconto na primeira reserva.',
} as const;

export type NivelHolerite = {
  // A partir de quantos ativos o nível interno vale. Fora do texto público.
  minimo: number;
  taxa: string;
  // Pontos numa vaga de exemplo. Não entra no texto público.
  pontos: number;
  reais: string;
};

export const VAGA_EXEMPLO_REAIS = 100;

// Tabela interna da paródia. O site público não publica esses percentuais.
export const niveisHolerite: readonly NivelHolerite[] = [
  { minimo: 0, taxa: '0%', pontos: 0, reais: 'R$ 0,00' },
  { minimo: 1, taxa: '1%', pontos: 100, reais: 'R$ 1,00' },
  { minimo: 5, taxa: '2,5%', pontos: 250, reais: 'R$ 2,50' },
  { minimo: 8, taxa: '5%', pontos: 500, reais: 'R$ 5,00' },
];

export function nivelDoHolerite(ativos: number): NivelHolerite {
  const n = Number.isFinite(ativos) ? Math.max(0, Math.floor(ativos)) : 0;
  let atual = niveisHolerite[0];
  for (const nivel of niveisHolerite) {
    if (n >= nivel.minimo) atual = nivel;
  }
  return atual;
}

// Frases da calculadora interna. A página pública não as mostra.
export function progressoHolerite(ativos: number): string {
  const n = Number.isFinite(ativos) ? Math.max(0, Math.floor(ativos)) : 0;
  if (n < 1) return 'Falta 1 indicado ativo para começar a ganhar pontos.';
  const proximo = niveisHolerite.find((nivel) => nivel.minimo > n);
  if (!proximo) return 'Este é o nível mais alto.';
  const faltam = proximo.minimo - n;
  const quantos = faltam === 1 ? 'Falta 1 indicado ativo' : `Faltam ${faltam} indicados ativos`;
  return `${quantos} para o próximo nível.`;
}
