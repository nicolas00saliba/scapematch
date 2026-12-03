import assert from 'node:assert/strict';
import test from 'node:test';
import {
  dataLancamentoLojas,
  fraseFaixaLancamento,
  fraseLojasNoNavegador,
} from './lancamento.ts';

test('a faixa e o texto das lojas usam a data anunciada, sem contradizer o app no navegador', () => {
  assert.equal(dataLancamentoLojas, '1º de fevereiro de 2027');
  assert.equal(fraseFaixaLancamento, 'App chega em 1º de fevereiro de 2027');
  assert.match(fraseLojasNoNavegador, /já funciona no navegador/i);
  assert.match(fraseLojasNoNavegador, /Google Play e App Store/);
  assert.ok(fraseLojasNoNavegador.includes(dataLancamentoLojas));
});
