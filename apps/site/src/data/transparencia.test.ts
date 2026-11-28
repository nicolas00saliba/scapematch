import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const ler = (caminho: string) =>
  readFileSync(new URL(caminho, import.meta.url), 'utf8');

const cnpj = '70.100.608/0001-73';

test('o rodapé de todas as páginas traz a razão social e o CNPJ', () => {
  const rodape = ler('../components/Footer.astro');
  assert.ok(rodape.includes('ESCAPEMATCH TECNOLOGIA LTDA'));
  assert.ok(rodape.includes(cnpj));
});

test('a privacidade identifica o controlador, o CPF, os terceiros e a exclusão', () => {
  const pagina = ler('../pages/privacidade.astro');
  assert.ok(pagina.includes(cnpj));
  assert.ok(pagina.includes('contato@escapematch.com.br'));
  assert.ok(pagina.includes('O CPF é pedido só para pagar'));
  for (const terceiro of ['PagBank', 'Supabase', 'Cloudflare', 'Sentry']) {
    assert.ok(pagina.includes(terceiro), terceiro);
  }
  assert.ok(pagina.includes('maiores de 18 anos'));
  assert.ok(pagina.includes('Pedir exclusão da conta'));
  assert.ok(pagina.includes('registro financeiro e fiscal'));
});
