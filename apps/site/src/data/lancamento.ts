/** O app do jogador abre na web e, desde 31/12/2026, está na App Store.
 *  O Android segue em análise: o Google Play não aparece como disponível. */
export const fraseAppNaWeb =
  'O app está na web, em https://app.escapematch.com.br/.';

export const fraseFaixaLancamento = 'O app está na web';

export const fraseLojasNoNavegador = fraseAppNaWeb;

export function hrefDaLoja(url: string): string {
  const limpo = url.trim();
  return limpo || '/app';
}

// Ficha do EscapeMatch na App Store, publicada em 31/12/2026.
export const urlAppStore =
  'https://apps.apple.com/br/app/escapematch/id6853685000';
