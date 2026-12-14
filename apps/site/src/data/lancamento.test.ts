import assert from 'node:assert/strict';
import test from 'node:test';
import {
  fraseAppNaWeb,
  fraseFaixaLancamento,
  fraseLojasNoNavegador,
  hrefDaLoja,
} from './lancamento.ts';

test('o app público é só web, sem loja', () => {
  assert.equal(fraseFaixaLancamento, 'O app está na web');
  assert.equal(fraseLojasNoNavegador, fraseAppNaWeb);
  assert.match(fraseAppNaWeb, /https:\/\/app\.escapematch\.com\.br\//);
  assert.equal(/iOS|Android|App Store|Google Play/i.test(fraseAppNaWeb), false);
  assert.equal(/loja/i.test(fraseFaixaLancamento), false);
});

test('href vazio aponta para /app e URL preenchida passa direto', () => {
  assert.equal(hrefDaLoja(''), '/app');
  assert.equal(hrefDaLoja('   '), '/app');
  assert.equal(hrefDaLoja('https://app.escapematch.com.br/'), 'https://app.escapematch.com.br/');
});
