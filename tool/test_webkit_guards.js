// Confere tool/webkit_guards.js com um navegador falso, sem build do Flutter.
// node tool/test_webkit_guards.js
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const root = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(__dirname, 'webkit_guards.js'), 'utf8');

// As três cópias têm de ser idênticas à fonte e entrar antes do Flutter.
for (const dir of ['web', 'apps/parceiro/web', 'apps/admin/web']) {
  const copy = fs.readFileSync(path.join(root, dir, 'webkit_guards.js'), 'utf8');
  assert.strictEqual(copy, source, dir + '/webkit_guards.js difere de tool/webkit_guards.js');
  const html = fs.readFileSync(path.join(root, dir, 'index.html'), 'utf8');
  const tag = html.indexOf('<script id="webkit-guards" src="webkit_guards.js"></script>');
  assert.ok(tag > 0, dir + '/index.html sem webkit_guards.js');
  assert.ok(tag < html.indexOf('flutter_bootstrap.js'), dir + ': webkit_guards.js tem de vir antes do Flutter');
  assert.ok(tag > html.indexOf('id="sentry-sdk-local"'), dir + ': webkit_guards.js vem depois do SDK do Sentry');
}

function navegador() {
  // createEvent nativo: só aceita ser chamado com um Document como this,
  // igual ao WebKit ("Illegal invocation").
  class Document {}
  Document.prototype.createEvent = function (type) {
    if (!(this instanceof Document)) throw new TypeError('Illegal invocation');
    return {type, initEvent() {}};
  };
  const document = new Document();
  const sentry = [];
  const window = {
    Document,
    Sentry: {captureException: (e, ctx) => sentry.push({e, ctx})},
  };
  return {window, document, sentry};
}

function carregar(nav, relogio) {
  const r = relogio || {setInterval, clearInterval};
  new Function('window', 'document', 'setInterval', 'clearInterval', source)(
    nav.window, nav.document, r.setInterval, r.clearInterval);
}

// Troca igual à do inject_content.js: guarda a função e a chama sem this.
function trocaQuebrada(document) {
  const anterior = document.createEvent;
  document.createEvent = function (type) { return anterior(type); };
}

// Controle: sem a proteção, a troca quebra igual ao ESCAPEMATCH-APP-6.
{
  const nav = navegador();
  trocaQuebrada(nav.document);
  assert.throws(() => nav.document.createEvent('Event'), /Illegal invocation/);
}

// Troca feita depois da proteção (script injetado mais tarde).
{
  const nav = navegador();
  carregar(nav);
  trocaQuebrada(nav.document);
  const ev = nav.document.createEvent('Event');
  assert.strictEqual(ev.type, 'Event');
}

// Troca feita antes da proteção (script injetado no início do documento).
{
  const nav = navegador();
  trocaQuebrada(nav.document);
  carregar(nav);
  const ev = nav.document.createEvent('Event');
  assert.strictEqual(ev.type, 'Event');
  assert.strictEqual(nav.sentry.length, 1, 'avisa o Sentry uma vez');
  assert.strictEqual(nav.sentry[0].ctx.tags.webkit_guard, 'createEvent');
  nav.document.createEvent('Event');
  assert.strictEqual(nav.sentry.length, 1, 'não repete o aviso');
}

// Uma troca que funciona continua sendo usada.
{
  const nav = navegador();
  carregar(nav);
  let chamadas = 0;
  nav.document.createEvent = function (type) { chamadas += 1; return {type, marcado: true}; };
  const ev = nav.document.createEvent('CustomEvent');
  assert.strictEqual(chamadas, 1);
  assert.strictEqual(ev.marcado, true);
  assert.strictEqual(nav.sentry.length, 0);
}

// Sem troca nenhuma, usa a nativa.
{
  const nav = navegador();
  carregar(nav);
  assert.strictEqual(nav.document.createEvent('Event').type, 'Event');
}

function canvasKitPerdido() {
  return {
    chamadas: 0,
    MakeGrContext(handle) {
      this.chamadas += 1;
      // O que o CanvasKit faz quando getShaderPrecisionFormat devolve null.
      const formato = null;
      return formato.rangeMin;
    },
  };
}

// Controle: sem a proteção, MakeGrContext estoura (ESCAPEMATCH-PARCEIRO-4/5).
assert.throws(() => canvasKitPerdido().MakeGrContext(1), TypeError);

// Motor atribui window.flutterCanvasKit depois de baixar o CanvasKit.
{
  const nav = navegador();
  carregar(nav);
  const ck = canvasKitPerdido();
  nav.window.flutterCanvasKit = ck;
  assert.strictEqual(nav.window.flutterCanvasKit, ck);
  assert.strictEqual(ck.MakeGrContext(1), null, 'devolve null para o motor cair no desenho por CPU');
  assert.strictEqual(ck.chamadas, 1, 'a original roda com o this certo');
  assert.strictEqual(nav.sentry.length, 1);
  assert.strictEqual(nav.sentry[0].ctx.tags.webkit_guard, 'MakeGrContext');
  // Atribuir de novo não embrulha duas vezes.
  nav.window.flutterCanvasKit = ck;
  ck.MakeGrContext(1);
  assert.strictEqual(ck.chamadas, 2);
}

// Contexto saudável: o valor da original passa sem mudança.
{
  const nav = navegador();
  carregar(nav);
  const gr = {ok: true};
  const ck = {MakeGrContext: () => gr};
  nav.window.flutterCanvasKit = ck;
  assert.strictEqual(ck.MakeGrContext(1), gr);
  assert.strictEqual(nav.sentry.length, 0);
}


// --- Perda de contexto WebGL: o ouvinte do motor espera a GPU voltar. ---
function navegadorComCanvas() {
  const nav = navegador();
  const gpu = {viva: false};
  class Alvo {
    constructor() { this.ouvintes = {}; }
    addEventListener(tipo, fn) { (this.ouvintes[tipo] = this.ouvintes[tipo] || []).push(fn); }
    removeEventListener(tipo, fn) { this.ouvintes[tipo] = (this.ouvintes[tipo] || []).filter((f) => f !== fn); }
    disparar(tipo, ev) { for (const f of [...(this.ouvintes[tipo] || [])]) f.call(this, ev); }
  }
  class HTMLCanvasElement extends Alvo {
    getContext() {
      return {
        FRAGMENT_SHADER: 1, HIGH_FLOAT: 2,
        isContextLost: () => !gpu.viva,
        getShaderPrecisionFormat: () => (gpu.viva ? {rangeMin: 1} : null),
        getExtension: () => ({loseContext() {}}),
      };
    }
  }
  nav.window.HTMLCanvasElement = HTMLCanvasElement;
  nav.document.createElement = () => new HTMLCanvasElement();
  nav.document.visibilityState = 'visible';
  const relogio = {
    fila: [],
    setInterval(fn) { relogio.fila.push(fn); return relogio.fila.length; },
    clearInterval(id) { if (id) relogio.fila[id - 1] = null; },
    passar(n) { for (let i = 0; i < n; i++) for (const fn of [...relogio.fila]) if (fn) fn(); },
  };
  return {nav, gpu, relogio, HTMLCanvasElement};
}

function eventoPerda() {
  return {prevenido: false, preventDefault() { this.prevenido = true; }};
}

// Volta pelo webglcontextrestored.
{
  const {nav, gpu, relogio, HTMLCanvasElement} = navegadorComCanvas();
  carregar(nav, relogio);
  const canvas = new HTMLCanvasElement();
  let chamadas = 0;
  const ouvinteDoMotor = function () { chamadas += 1; assert.strictEqual(this, canvas); };
  canvas.addEventListener('webglcontextlost', ouvinteDoMotor);
  const ev = eventoPerda();
  canvas.disparar('webglcontextlost', ev);
  assert.strictEqual(ev.prevenido, true, 'pede ao navegador para restaurar');
  assert.strictEqual(chamadas, 0, 'não recria com a GPU fora');
  relogio.passar(3);
  assert.strictEqual(chamadas, 0, 'sonda vê a GPU fora');
  gpu.viva = true;
  canvas.disparar('webglcontextrestored', {});
  assert.strictEqual(chamadas, 1, 'recria quando a GPU volta');
  relogio.passar(20);
  canvas.disparar('webglcontextrestored', {});
  assert.strictEqual(chamadas, 1, 'só uma vez');
}

// Volta pela sonda (sem webglcontextrestored), só com a página visível.
{
  const {nav, gpu, relogio, HTMLCanvasElement} = navegadorComCanvas();
  carregar(nav, relogio);
  const canvas = new HTMLCanvasElement();
  let chamadas = 0;
  canvas.addEventListener('webglcontextlost', () => { chamadas += 1; });
  canvas.disparar('webglcontextlost', eventoPerda());
  nav.document.visibilityState = 'hidden';
  gpu.viva = true;
  relogio.passar(30);
  assert.strictEqual(chamadas, 0, 'espera a aba voltar ao primeiro plano');
  nav.document.visibilityState = 'visible';
  relogio.passar(1);
  assert.strictEqual(chamadas, 1);
}

// GPU que nunca volta: depois do limite, deixa o motor seguir (MakeGrContext protegido).
{
  const {nav, relogio, HTMLCanvasElement} = navegadorComCanvas();
  carregar(nav, relogio);
  const canvas = new HTMLCanvasElement();
  let chamadas = 0;
  canvas.addEventListener('webglcontextlost', () => { chamadas += 1; });
  canvas.disparar('webglcontextlost', eventoPerda());
  relogio.passar(14);
  assert.strictEqual(chamadas, 0);
  relogio.passar(1);
  assert.strictEqual(chamadas, 1);
}

// removeEventListener com o ouvinte original tira o embrulho; outros eventos não mudam.
{
  const {nav, relogio, HTMLCanvasElement} = navegadorComCanvas();
  carregar(nav, relogio);
  const canvas = new HTMLCanvasElement();
  let chamadas = 0;
  const ouvinte = () => { chamadas += 1; };
  canvas.addEventListener('webglcontextlost', ouvinte);
  canvas.removeEventListener('webglcontextlost', ouvinte);
  assert.strictEqual((canvas.ouvintes.webglcontextlost || []).length, 0);
  let clique = 0;
  canvas.addEventListener('click', () => { clique += 1; });
  canvas.disparar('click', {});
  assert.strictEqual(clique, 1);
  canvas.disparar('webglcontextlost', eventoPerda());
  relogio.passar(20);
  assert.strictEqual(chamadas, 0);
}

// CanvasKit pré-carregado pelo flutter.js (window.flutterCanvasKitLoaded).
(async () => {
  const nav = navegador();
  carregar(nav);
  const ck = canvasKitPerdido();
  nav.window.flutterCanvasKitLoaded = Promise.resolve(ck);
  const recebido = await nav.window.flutterCanvasKitLoaded;
  assert.strictEqual(recebido.MakeGrContext(1), null);
  console.log('webkit_guards.js: ok');
})().catch((e) => { console.error(e); process.exit(1); });
