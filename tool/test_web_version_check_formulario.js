// Regressão do caso de 16/12/2026 (cadastro da Minos no Parceiro): a checagem de versão
// recarrega a página enquanto o formulário está preenchido, se nenhum campo
// estiver com foco naquele instante (Flutter web: ao sair do campo o foco vai
// para FLUTTER-VIEW). Roda tool/web_version_check.js com um navegador falso.
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const source = fs.readFileSync(path.join(__dirname, 'web_version_check.js'), 'utf8');

async function run({current, published, active, fields}) {
  const calls = {fetch: 0, reload: 0};
  const listeners = {};
  const doc = {
    visibilityState: 'visible',
    baseURI: 'https://parceiro.escapematch.com.br/',
    activeElement: active,
    querySelector: () => ({getAttribute: () => current}),
    querySelectorAll: () => fields,
    addEventListener: (name, fn) => { listeners['doc:' + name] = fn; },
  };
  const win = {
    fetch: true,
    location: {reload: () => { calls.reload += 1; }},
    addEventListener: (name, fn) => { listeners['win:' + name] = fn; },
  };
  const fakeFetch = () => {
    calls.fetch += 1;
    return Promise.resolve({ok: true, text: () => Promise.resolve(
      '<head><meta name="scapematch-build" content="' + published + '"></head>')});
  };
  const store = new Map();
  const timers = [];
  const fn = new Function('document', 'window', 'fetch', 'URL', 'sessionStorage', 'setTimeout', 'setInterval', 'Date', source);
  fn(doc, win, fakeFetch, URL, {getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, v)},
    (cb) => { timers.push(cb); return 1; }, () => 1, Date);
  for (const cb of timers) cb();
  await new Promise((r) => setImmediate(r));
  await new Promise((r) => setImmediate(r));
  return {calls, listeners, doc};
}

(async () => {
  const flutterView = {tagName: 'FLUTTER-VIEW'};
  let r = await run({current: 'aaa', published: 'bbb', active: flutterView,
    fields: [{tagName: 'INPUT', type: 'text', value: 'Minos Escape Room'}, {tagName: 'INPUT', type: 'text', value: ''}]});
  assert.strictEqual(r.calls.reload, 0, 'não pode recarregar com formulário preenchido mesmo sem campo em foco');

  r.listeners['doc:visibilitychange']();
  assert.strictEqual(r.calls.reload, 0, 'voltar para a aba não pode recarregar com formulário preenchido');

  r = await run({current: 'aaa', published: 'bbb', active: flutterView,
    fields: [{tagName: 'INPUT', type: 'password', value: 'segredo'}]});
  assert.strictEqual(r.calls.reload, 0, 'não pode recarregar com senha digitada');

  r = await run({current: 'aaa', published: 'bbb', active: flutterView,
    fields: [{tagName: 'INPUT', type: 'text', value: ''}]});
  assert.strictEqual(r.calls.reload, 1, 'sem formulário preenchido, versão nova recarrega');

  console.log('repro formulario ok');
})().catch((e) => { console.error(e && e.message ? 'FALHOU: ' + e.message : e); if (e && e.actual !== undefined) console.error('actual=%o expected=%o', e.actual, e.expected); process.exit(1); });
