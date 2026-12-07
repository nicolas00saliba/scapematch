// Peças de campanha (páginas /palmilha e /holerite). Só regras que já estão
// no produto e nos textos públicos de /vantagens, /convite e /ajuda.

// Código de indicação de 8 caracteres da conta admin, autorizado pelo Nícolas
// em 07/12/2026 para as peças P1, P2 e P4. O código é público: quem usa a
// palmilha o digita no cadastro ou nas primeiras 24 horas.
export const CODIGO_PECAS = '18581880';

export const FORMATO_CODIGO = /^[A-Z0-9]{8}$/;

export const textosPecas = {
  pontos: '100 pontos = R$ 1,00. Não vencem e não sacam. Servem para pagar a sua parte da sala.',
  pagamento: 'Dá para pagar a sala em dinheiro, em pontos ou nos dois.',
  carencia: 'Pontos de indicação e de cashback, 30 dias depois do pagamento.',
  indicacao:
    'O código de quem indicou entra no cadastro ou nas primeiras 24 horas. Uma indicação vale por 1 ano.',
  desconto:
    'O desconto de 20% entra com o código, no cadastro ou nas primeiras 24 horas. Sem código, a primeira sessão fica em 10%.',
  boasVindas: 'Quando o cadastro fica com um CPF válido, a conta recebe 100 pontos uma única vez.',
} as const;

export type NivelHolerite = {
  // A partir de quantos indicados ativos o nível vale.
  minimo: number;
  taxa: string;
  // Pontos numa vaga de R$ 100: 100 pontos = R$ 1,00.
  pontos: number;
  reais: string;
};

export const VAGA_EXEMPLO_REAIS = 100;

// Níveis de /vantagens/niveis: 1% desde o primeiro indicado ativo,
// 2,5% a partir de 5 e 5% a partir de 8.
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

// Mesmas frases do app (scape_wallet.dart), sem a palavra "comissão".
export function progressoHolerite(ativos: number): string {
  const n = Number.isFinite(ativos) ? Math.max(0, Math.floor(ativos)) : 0;
  if (n < 1) return 'Falta 1 indicado ativo para começar a ganhar pontos.';
  const proximo = niveisHolerite.find((nivel) => nivel.minimo > n);
  if (!proximo) return 'Este é o nível mais alto.';
  const faltam = proximo.minimo - n;
  const quantos = faltam === 1 ? 'Falta 1 indicado ativo' : `Faltam ${faltam} indicados ativos`;
  return `${quantos} para o próximo nível.`;
}
