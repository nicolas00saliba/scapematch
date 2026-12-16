import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const pagina = readFileSync(
  new URL('../pages/excluir-conta.astro', import.meta.url),
  'utf8',
);

test('a exclusão pública não pede o app e não promove programa', () => {
  assert.ok(pagina.includes('path="/excluir-conta"'));
  assert.equal(
    pagina.split('href="https://app.escapematch.com.br/account/delete"').length,
    2,
  );
  assert.ok(pagina.includes('href="/contato"'));
  assert.ok(pagina.includes('href="/privacidade"'));
  assert.ok(pagina.includes('documentos fiscais'));
  assert.ok(pagina.includes('EXCLUIR'));
  assert.ok(!pagina.includes('mailto:'));
  assert.ok(!pagina.includes('!'));
  for (const proibido of ['cashback', 'parcel', 'gift', 'Google Play', 'App Store']) {
    assert.equal(pagina.toLowerCase().includes(proibido), false, proibido);
  }
});
