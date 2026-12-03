/** Data anunciada das lojas nativas. O app já funciona no navegador. */
export const dataLancamentoLojas = '1º de fevereiro de 2027';

export const fraseFaixaLancamento = `Lançamento em ${dataLancamentoLojas}`;

export const fraseLojasNoNavegador =
  `O app já funciona no navegador e pode ser instalado na tela inicial. Nas lojas Google Play e App Store, chega em ${dataLancamentoLojas}.`;

/** Preencha quando a ficha da loja existir. Vazio: o selo aponta para /app. */
export const urlAppStore = '';
export const urlGooglePlay = '';

export const nomeSeloAppStore = 'Baixar na App Store';
export const nomeSeloGooglePlay = 'Disponível no Google Play';

export const fraseSelosEmBreve = `em breve, ${dataLancamentoLojas}`;

export function hrefDaLoja(url: string): string {
  const limpo = url.trim();
  return limpo || '/app';
}

export function ariaSeloLoja(nome: string, url: string): string {
  if (url.trim()) return nome;
  return `${nome}, ${fraseSelosEmBreve}`;
}
