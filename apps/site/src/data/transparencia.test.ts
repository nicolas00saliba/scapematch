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

test('os links legais do rodapé incluem excluir conta', () => {
  const nav = ler('../data/nav.ts');
  const rodape = ler('../components/Footer.astro');
  assert.ok(rodape.includes('rodape.map'));
  assert.ok(nav.includes("{ rotulo: 'Excluir conta', href: '/excluir-conta' }"));
  assert.ok(nav.includes("titulo: 'Legal'"));
});

test('a privacidade identifica o controlador, o CPF, os terceiros e a exclusão', () => {
  const pagina = ler('../pages/privacidade.astro');
  assert.ok(pagina.includes(cnpj));
  // O e-mail fica só em /contato, que o check_site.py exige como único lugar.
  assert.ok(!pagina.includes('mailto:'));
  assert.ok(pagina.includes('href="/contato"'));
  assert.ok(pagina.includes('O CPF é pedido só para pagar'));
  for (const terceiro of [
    'PagBank',
    'Supabase',
    'Cloudflare',
    'Sentry',
    'Google',
    'OpenStreetMap',
    'Have I Been Pwned',
  ]) {
    assert.ok(pagina.includes(terceiro), terceiro);
  }
  assert.ok(pagina.includes('cinco primeiros caracteres do hash'));
  assert.ok(pagina.includes('a partir de 13 anos'));
  assert.ok(pagina.includes('mostra menos de 13 anos'));
  assert.ok(pagina.includes('responsável legal'));
  assert.ok(pagina.includes('não conferimos documento'));
  assert.ok(!pagina.includes('nem dados de cartão'));
  assert.ok(pagina.includes('Pedir exclusão da conta'));
  assert.ok(pagina.includes('registro financeiro e fiscal'));
});
