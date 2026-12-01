import { expect, test } from '@playwright/test';

const paginas = [
  ['inicio', '/'],
  ['o-que-e', '/o-que-e-escape-room'],
  ['como-funciona', '/como-funciona'],
  ['para-casas', '/para-casas'],
  ['vantagens', '/vantagens'],
  ['ajuda', '/ajuda'],
  ['app', '/app'],
  ['guia-sozinho-curitiba', '/guia/escape-room-sozinho-curitiba'],
] as const;

for (const [nome, caminho] of paginas) {
  test(`página ${nome}`, async ({ page }, testInfo) => {
    await page.goto(caminho);
    await page.evaluate(() => document.fonts.ready);
    // O print full-page do Playwright percorre a página em fatias; imagens
    // ainda não decodificadas saem como retângulo vazio na primeira fatia.
    await page.evaluate(async () => {
      const imagens = [...document.querySelectorAll('img')];
      for (const img of imagens) {
        img.removeAttribute('loading');
        img.loading = 'eager';
      }
      for (const img of imagens) {
        img.scrollIntoView({ block: 'center' });
        if (!img.complete || img.naturalWidth === 0) {
          await new Promise<void>((resolve) => {
            img.addEventListener('load', () => resolve(), { once: true });
            img.addEventListener('error', () => resolve(), { once: true });
          });
        }
        try {
          await img.decode();
        } catch {
          /* imagem quebrada não pode travar o print */
        }
      }
      const fotos = [...document.querySelectorAll('figure.foto-encontro img')];
      if (fotos.some((img) => !img.complete || img.naturalWidth === 0)) {
        throw new Error('foto de encontro não carregou antes do print');
      }
      window.scrollTo(0, 0);
      await new Promise<void>((resolve) => {
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()));
      });
    });
    if (nome === 'guia-sozinho-curitiba' && testInfo.project.name === 'desktop') {
      const h1 = await page.locator('header.pagina-topo h1').boundingBox();
      const h2 = await page.locator('article.leitura h2').first().boundingBox();
      expect(h1).not.toBeNull();
      expect(h2).not.toBeNull();
      expect(Math.abs(h1!.x - h2!.x)).toBeLessThanOrEqual(2);
    }
    await expect(page).toHaveScreenshot(`${nome}.png`, { fullPage: true });
  });
}
