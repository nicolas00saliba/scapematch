import assert from 'node:assert/strict';
import test from 'node:test';
import {
  CODIGO_PECAS,
  FORMATO_CODIGO,
  nivelDoHolerite,
  niveisHolerite,
  progressoHolerite,
  textosPecas,
} from './pecas.ts';

test('o código das peças tem 8 letras ou números', () => {
  assert.match(CODIGO_PECAS, FORMATO_CODIGO);
});

test('os níveis seguem /vantagens/niveis: 1% desde 1, 2,5% desde 5, 5% desde 8', () => {
  assert.equal(nivelDoHolerite(0).taxa, '0%');
  assert.equal(nivelDoHolerite(1).taxa, '1%');
  assert.equal(nivelDoHolerite(4).taxa, '1%');
  assert.equal(nivelDoHolerite(5).taxa, '2,5%');
  assert.equal(nivelDoHolerite(7).taxa, '2,5%');
  assert.equal(nivelDoHolerite(8).taxa, '5%');
  assert.equal(nivelDoHolerite(99).taxa, '5%');
});

test('100 pontos valem R$ 1,00 numa vaga de R$ 100', () => {
  assert.deepEqual(
    niveisHolerite.map((nivel) => nivel.pontos),
    [0, 100, 250, 500],
  );
  assert.equal(nivelDoHolerite(1).reais, 'R$ 1,00');
  assert.equal(nivelDoHolerite(8).reais, 'R$ 5,00');
});

test('valores inválidos viram zero indicados', () => {
  assert.equal(nivelDoHolerite(Number.NaN).taxa, '0%');
  assert.equal(nivelDoHolerite(-3).taxa, '0%');
});

test('o progresso usa as frases do app', () => {
  assert.equal(progressoHolerite(0), 'Falta 1 indicado ativo para começar a ganhar pontos.');
  assert.equal(progressoHolerite(1), 'Faltam 4 indicados ativos para o próximo nível.');
  assert.equal(progressoHolerite(4), 'Falta 1 indicado ativo para o próximo nível.');
  assert.equal(progressoHolerite(5), 'Faltam 3 indicados ativos para o próximo nível.');
  assert.equal(progressoHolerite(8), 'Este é o nível mais alto.');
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
