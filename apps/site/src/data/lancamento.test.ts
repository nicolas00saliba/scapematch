import assert from 'node:assert/strict';
import test from 'node:test';
import { existsSync, readFileSync } from 'node:fs';
import {
  fraseAppNaWeb,
  fraseLojasNoNavegador,
  hrefDaLoja,
  urlAppStore,
} from './lancamento.ts';

test('a frase do app na web não cita loja nem plataforma', () => {
  assert.equal(fraseLojasNoNavegador, fraseAppNaWeb);
  assert.match(fraseAppNaWeb, /https:\/\/app\.escapematch\.com\.br\//);
  assert.equal(/iOS|Android|App Store|Google Play/i.test(fraseAppNaWeb), false);
});

test('href vazio aponta para /app e URL preenchida passa direto', () => {
  assert.equal(hrefDaLoja(''), '/app');
  assert.equal(hrefDaLoja('   '), '/app');
  assert.equal(hrefDaLoja('https://app.escapematch.com.br/'), 'https://app.escapematch.com.br/');
});

test('o link da App Store aponta para a ficha do EscapeMatch', () => {
  assert.equal(urlAppStore, 'https://apps.apple.com/br/app/escapematch/id6853685000');
});

test('a faixa de lançamento saiu da home depois da publicação na App Store', () => {
  assert.equal(existsSync(new URL('../components/FaixaApp.astro', import.meta.url)), false);
  const home = readFileSync(new URL('../pages/index.astro', import.meta.url), 'utf8');
  assert.equal(/FaixaApp|faixa-app/.test(home), false);
});
