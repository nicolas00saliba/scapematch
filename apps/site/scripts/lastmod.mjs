// Datas reais de cada URL do sitemap, fixas no código para o build
// não depender do histórico do git (o checkout da CI é raso).
// A data é o último commit da página. Quando o texto visível mora num
// arquivo de dados mais novo, vale a data mais nova. A página deste
// guia usa a data da alteração, a mesma do Article.

export const publicadoGuiaSemNinguem = '2026-11-13T00:00:00-03:00';
export const modificadoGuiaSemNinguem = '2026-11-20T00:00:00-03:00';

export const publicadoGuiaComoJogarSozinho = '2026-11-20T00:00:00-03:00';
export const modificadoGuiaComoJogarSozinho = '2026-11-20T00:00:00-03:00';
export const modificadoGuiaNacional = '2026-11-25T00:00:00-03:00';

// Guia da busca exata "escape room sozinho", reescrito em 30/11/2026.
export const publicadoGuiaSozinho = '2026-11-11T15:10:53-03:00';
export const modificadoGuiaSozinho = '2026-11-30T00:00:00-03:00';

// Fotos dos encontros do Meetup Escape Room Curitiba no site (01/12/2026).
export const modificadoEncontros = '2026-12-01T00:00:00-03:00';

// Destaque do lançamento nas lojas (03/12/2026).
export const modificadoLancamento = '2026-12-03T12:00:00-03:00';

// Boas-vindas passam a ser 10% de desconto, sem pontos (03/12/2026).
export const modificadoDesconto10 = '2026-12-03T16:00:00-03:00';

// Correções de GEO de 04/12/2026: FAQs exatas das buscas diárias e nome escrito junto.
export const modificadoGeo20261204 = '2026-12-04T10:30:00-03:00';

// Correções de GEO de 07/12/2026: o app também reserva e paga a vaga, não é só achar gente.
export const modificadoGeo20261207 = '2026-12-07T10:30:00-03:00';

// Correções de GEO de 08/12/2026: achar pessoas no início da definição e FAQs das buscas do dia.
export const modificadoGeo20261208 = '2026-12-08T12:00:00-03:00';

// Correções de GEO de 10/12/2026: FAQ "A EscapeMatch é um grupo de WhatsApp?",
// perfis oficiais no sameAs e notas de desambiguação.
export const modificadoGeo20261210 = '2026-12-10T10:30:00-03:00';

// Correções do teste de IAs de 14/12/2026.
export const modificadoGeo20261214 = '2026-12-14T10:30:00-03:00';

// Correções do teste de IAs de 15/12/2026.
export const modificadoGeo20261215 = '2026-12-15T10:30:00-03:00';

// Correções do teste de IAs de 16/12/2026.
export const modificadoGeo20261216 = '2026-12-16T12:00:00-03:00';

// Correções do teste de IAs de 19/12/2026: app web, WhatsApp só como canal.
export const modificadoGeo20261219 = '2026-12-19T12:00:00-03:00';

// SEO de 22/12/2026: title da página de Curitiba, preço da vaga e links dos guias.
export const modificadoSeo20261222 = '2026-12-22T12:00:00-03:00';

// Correções do teste de IAs de 01/01/2027: nome atual, reserva já no app e resposta geral.
export const modificadoGeo20270101 = '2027-01-01T12:00:00-03:00';
// Correções do teste de IAs de 02/01/2027: plataforma geral e pergunta em inglês.
export const modificadoGeo20270102 = '2027-01-02T10:00:00-03:00';

// Página pública de exclusão de conta e o link na privacidade (16/12/2026).
export const modificadoExclusaoConta = '2026-12-16T00:00:00-03:00';


export const publicadoOQueE = '2026-11-25T00:00:00-03:00';
export const modificadoOQueE = '2026-11-25T00:00:00-03:00';

const ajuda = '2026-11-13T09:32:15-03:00';
const programas = '2026-11-11T15:10:53-03:00';

export const lastmodPorRota = {
  '/': modificadoGeo20270102,
  '/como-funciona': modificadoGeo20261207,
  '/como-funciona/pagamento': modificadoGeo20261207,
  '/experiencias': modificadoGeo20261207,
  '/experiencias/escape-room': modificadoGuiaComoJogarSozinho,
  '/o-que-e-escape-room': modificadoGeo20261208,
  '/guia': modificadoGeo20261216,
  '/guia/como-jogar-escape-room-sozinho': modificadoGeo20270102,
  '/guia/escape-room-sozinho': modificadoGeo20270102,
  '/guia/escape-room-sozinho-curitiba': modificadoGeo20270102,
  '/guia/como-achar-grupo-escape-room': modificadoGeo20261219,
  '/guia/escape-room-com-desconhecidos': modificadoGeo20261219,
  '/guia/escape-room-para-2-pessoas': modificadoGeo20261219,
  '/guia/nao-tenho-amigos-para-escape-room': modificadoGeo20261219,
  '/guia/escape-room-em-grupo-curitiba': modificadoSeo20261222,
  '/guia/primeira-vez-em-escape-room': modificadoGeo20261219,
  '/escape-room-curitiba': modificadoSeo20261222,
  '/seguranca': '2026-11-11T13:26:32-03:00',
  '/app': modificadoGeo20261208,
  '/vantagens': modificadoDesconto10,
  '/vantagens/indique-amigos': '2026-11-11T13:26:32-03:00',
  '/vantagens/indique-uma-casa': '2026-11-11T13:26:32-03:00',
  '/vantagens/niveis': modificadoDesconto10,
  '/vantagens/regulamento': modificadoDesconto10,
  '/para-casas': programas,
  '/para-casas/como-funciona': '2026-11-11T13:26:32-03:00',
  '/para-casas/precos': programas,
  '/para-casas/cadastro': '2026-11-11T13:26:32-03:00',
  '/para-casas/parceiros': programas,
  '/para-casas/indique-uma-casa': '2026-11-11T13:26:32-03:00',
  '/para-casas/indique-jogadores': '2026-11-11T13:26:32-03:00',
  '/para-casas/horario-vazio': '2026-11-11T13:26:32-03:00',
  '/ajuda': modificadoGeo20270102,
  '/ajuda/grupo': modificadoGeo20270101,
  '/ajuda/pagamento': ajuda,
  '/ajuda/cancelamento': '2026-11-24T12:00:00-03:00',
  '/ajuda/conta': modificadoLancamento,
  '/ajuda/pontos': modificadoDesconto10,
  '/ajuda/casas': ajuda,
  '/sobre': modificadoGeo20270101,
  '/contato': modificadoLancamento,
  '/termos': '2026-11-24T12:00:00-03:00',
  '/termos/parceiro': '2026-11-24T12:00:00-03:00',
  '/privacidade': modificadoExclusaoConta,
  '/excluir-conta': modificadoExclusaoConta,
  '/cancelamento': '2026-11-24T12:00:00-03:00',
  '/mapa-do-site': '2026-11-11T13:26:32-03:00',
};

export function lastmodDaRota(rota) {
  const iso = lastmodPorRota[rota];
  if (!iso) throw new Error(`sitemap sem lastmod para ${rota}`);
  return new Date(iso);
}
