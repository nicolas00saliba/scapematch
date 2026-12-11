import { appendFileSync } from 'node:fs';

import { expect, test } from '@playwright/test';

const LIMITE_MS = 2000;
const ARQUIVO = 'tempos-clique.tsv';

async function cronometrar(nome: string, acao: () => Promise<void>) {
  const inicio = Date.now();
  await acao();
  const ms = Date.now() - inicio;
  const projeto = test.info().project.name;
  const texto = `${projeto} ${nome}: ${ms} ms`;
  test.info().annotations.push({ type: 'tempo-clique', description: texto });
  appendFileSync(ARQUIVO, `${projeto}\t${nome}\t${ms}\n`);
  expect(ms, texto).toBeLessThan(LIMITE_MS);
}

test('Escape room sozinho abre o guia', async ({ page }) => {
  await page.goto('/');
  await cronometrar('Escape room sozinho', async () => {
    await page.getByRole('link', { name: 'Escape room sozinho' }).first().click();
    await page.waitForURL(/\/guia\/escape-room-sozinho$/);
  });
});

test('os selos das lojas abrem o app enquanto a loja não tem ficha', async ({ page }) => {
  await page.goto('/');
  await expect(page.getByText('em breve, 1º de fevereiro de 2027').first()).toBeVisible();
  const apple = page.getByRole('link', { name: /Baixar na App Store/ }).first();
  await expect(apple).toHaveAttribute('href', '/app');
  await cronometrar('Selo da App Store', async () => {
    await apple.click();
    await page.waitForURL(/\/app$/);
  });
});

test('Como funciona abre a explicação', async ({ page }) => {
  await page.goto('/');
  await cronometrar('Como funciona', async () => {
    await page.getByRole('link', { name: 'Como funciona' }).first().click();
    await page.waitForURL(/\/como-funciona$/);
  });
});

test('Tenho uma casa e Seja parceiro abrem o cadastro', async ({ page }) => {
  await page.goto('/');
  await cronometrar('Seja parceiro', async () => {
    await page.getByRole('tab', { name: 'Tenho uma casa' }).click();
    await page.getByRole('link', { name: 'Seja parceiro' }).last().click();
    await page.waitForURL(/\/para-casas\/cadastro$/);
  });
});
