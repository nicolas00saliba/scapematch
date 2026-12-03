import assert from 'node:assert/strict';
import test from 'node:test';
import {
  ariaSeloLoja,
  dataLancamentoLojas,
  fraseFaixaLancamento,
  fraseLojasNoNavegador,
  fraseSelosEmBreve,
  hrefDaLoja,
  nomeSeloAppStore,
  nomeSeloGooglePlay,
  urlAppStore,
  urlGooglePlay,
} from './lancamento.ts';

test('a faixa e o texto das lojas usam a data anunciada, sem contradizer o app no navegador', () => {
  assert.equal(dataLancamentoLojas, '1º de fevereiro de 2027');
  assert.equal(fraseFaixaLancamento, 'Lançamento em 1º de fevereiro de 2027');
  assert.match(fraseLojasNoNavegador, /já funciona no navegador/i);
  assert.match(fraseLojasNoNavegador, /Google Play e App Store/);
  assert.ok(fraseLojasNoNavegador.includes(dataLancamentoLojas));
});

test('selos apontam para /app enquanto as URLs das lojas estão vazias', () => {
  assert.equal(urlAppStore, '');
  assert.equal(urlGooglePlay, '');
  assert.equal(hrefDaLoja(urlAppStore), '/app');
  assert.equal(hrefDaLoja(urlGooglePlay), '/app');
  assert.equal(hrefDaLoja('https://exemplo.loja/app'), 'https://exemplo.loja/app');
  assert.equal(fraseSelosEmBreve, 'em breve, 1º de fevereiro de 2027');
  assert.equal(
    ariaSeloLoja(nomeSeloAppStore, urlAppStore),
    'Baixar na App Store, em breve, 1º de fevereiro de 2027',
  );
  assert.equal(
    ariaSeloLoja(nomeSeloGooglePlay, urlGooglePlay),
    'Disponível no Google Play, em breve, 1º de fevereiro de 2027',
  );
  assert.equal(ariaSeloLoja(nomeSeloAppStore, 'https://exemplo.loja/app'), nomeSeloAppStore);
});
