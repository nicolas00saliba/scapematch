// Versão em inglês do site (31/12/2026): pares de páginas equivalentes
// para hreflang pt-BR / en / x-default. O x-default aponta para a página
// em português, que continua sendo a versão principal.
export type Idioma = 'pt-BR' | 'en';

export const paresDeIdioma: { pt: string; en: string }[] = [
  { pt: '/', en: '/en' },
  { pt: '/sobre', en: '/en/about' },
  { pt: '/guia/como-jogar-escape-room-sozinho', en: '/en/how-to-play-escape-room-solo' },
];

export function alternativas(caminho: string) {
  // No build com format 'file', o pathname pode vir como /sobre.html ou /index.html.
  const path = caminho.replace(/\.html$/, '').replace(/\/index$/, '/').replace(/(.)\/$/, '$1') || '/';
  const par = paresDeIdioma.find((p) => p.pt === path || p.en === path);
  if (!par) return null;
  return par;
}

// Para onde o seletor leva: a página equivalente, ou a home do outro idioma.
export function linkOutroIdioma(path: string, idioma: Idioma) {
  const par = alternativas(path);
  if (idioma === 'en') return par ? par.pt : '/';
  return par ? par.en : '/en';
}
