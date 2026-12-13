/** O app do jogador é só web. Não há ficha em loja. */
export const fraseAppNaWeb =
  'O app está na web, em https://app.escapematch.com.br/. Dá para abrir no navegador e adicionar à tela inicial.';

export const fraseFaixaLancamento = 'O app está na web';

export const fraseLojasNoNavegador = fraseAppNaWeb;

export function hrefDaLoja(url: string): string {
  const limpo = url.trim();
  return limpo || '/app';
}
