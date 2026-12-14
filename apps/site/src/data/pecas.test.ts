import assert from 'node:assert/strict';
import test from 'node:test';
import { CODIGO_PECAS, FORMATO_CODIGO, textosPecas } from './pecas.ts';

test('o código das peças tem 8 letras ou números', () => {
  assert.match(CODIGO_PECAS, FORMATO_CODIGO);
});

test('os textos aprovados não prometem sala nem renda', () => {
  for (const texto of Object.values(textosPecas)) {
    assert.doesNotMatch(texto, /renda extra|ganhe dinheiro|comiss/i);
  }
});

test('os textos das peças não divulgam os pontos de boas-vindas', () => {
  const junto = Object.values(textosPecas).join('\n');
  assert.equal(junto.includes('100 pontos uma única vez'), false);
  assert.doesNotMatch(junto, /boas-vindas/i);
});
