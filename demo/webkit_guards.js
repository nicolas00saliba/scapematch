// Proteções para o Flutter web no WebKit do iOS e em navegadores embutidos.
// Este arquivo é a fonte única. web/, apps/parceiro/web/ e apps/admin/web/
// têm cópias idênticas (tool/test_webkit_guards.js confere).
//
// 1. document.createEvent (ESCAPEMATCH-APP-6)
//    Alguns navegadores embutidos e robôs de pré-visualização injetam um
//    script (inject_content.js) que troca document.createEvent por uma
//    versão que chama a original sem o this certo. O motor do Flutter usa
//    createEvent('Event') ao mandar o evento "first-frame", e a troca joga
//    "Illegal invocation". Aqui, qualquer função posta em
//    document.createEvent passa a rodar dentro de um try. Se ela falhar, o
//    evento sai da função nativa de Document.prototype.
//
// 2. Perda do contexto WebGL (ESCAPEMATCH-PARCEIRO-4/5)
//    Quando o iOS derruba o contexto WebGL (aba em segundo plano, troca de
//    app, falta de memória da GPU), o motor do Flutter 3.47 cria um canvas
//    novo na mesma hora, dentro do evento webglcontextlost, e chama
//    MakeGrContext. Com a GPU ainda fora, o contexto novo também nasce
//    perdido, getShaderPrecisionFormat devolve null e o CanvasKit lê
//    null.rangeMin. O erro sobe sem tratamento ("Null check operator") e a
//    tela fica em branco.
//    a) Causa: o ouvinte de webglcontextlost do motor só roda quando a GPU
//       volta. O evento recebe preventDefault() (pede ao navegador para
//       restaurar) e o ouvinte espera o webglcontextrestored, ou uma sonda
//       que consegue criar um contexto WebGL vivo, com a página visível.
//    b) Última defesa: se MakeGrContext ainda estourar, a exceção vira null
//       (o motor trata null como falha de GPU) e o Sentry recebe um aviso
//       tratado, em vez de um erro fatal sem pista.
(function () {
  'use strict';

  function avisar(erro, onde) {
    try {
      var s = window.Sentry;
      if (s && typeof s.captureException === 'function') {
        s.captureException(erro, {
          level: 'warning',
          tags: { webkit_guard: onde },
        });
      }
    } catch (e) {}
  }

  // --- 1. createEvent ---
  try {
    var proto = window.Document && window.Document.prototype;
    var nativo = proto && proto.createEvent;
    if (typeof nativo === 'function') {
      var atual = Object.prototype.hasOwnProperty.call(document, 'createEvent')
        ? document.createEvent
        : null;
      var avisouCreateEvent = false;
      var dentro = false;
      var protegido = function createEvent() {
        // Quem trocou a função costuma guardar a anterior (esta) e chamá-la
        // de dentro da sua. Na volta, vai direto para a nativa.
        if (!dentro && typeof atual === 'function' && atual !== protegido) {
          dentro = true;
          try {
            return atual.apply(this, arguments);
          } catch (erro) {
            if (!avisouCreateEvent) {
              avisouCreateEvent = true;
              avisar(erro, 'createEvent');
            }
          } finally {
            dentro = false;
          }
        }
        return nativo.apply(this === undefined || this === window ? document : this, arguments);
      };
      Object.defineProperty(document, 'createEvent', {
        configurable: true,
        enumerable: true,
        get: function () { return protegido; },
        set: function (fn) { atual = fn; },
      });
    }
  } catch (e) {}


  // --- 2a. Adiar a recriação do contexto até a GPU voltar ---
  var SONDA_MS = 1000;
  var LIMITE_MS = 15000;

  function gpuViva() {
    try {
      var c = document.createElement('canvas');
      c.width = 1;
      c.height = 1;
      var gl = c.getContext('webgl2') || c.getContext('webgl');
      if (!gl) return false;
      var viva = !gl.isContextLost() &&
        gl.getShaderPrecisionFormat(gl.FRAGMENT_SHADER, gl.HIGH_FLOAT) !== null;
      var ext = gl.getExtension('WEBGL_lose_context');
      if (ext) ext.loseContext();
      return viva;
    } catch (e) {
      return false;
    }
  }

  function adiarPerda(canvas, ouvinte, evento) {
    try { evento.preventDefault(); } catch (e) {}
    var feito = false;
    var esperado = 0;
    var timer = 0;
    function seguir() {
      if (feito) return;
      feito = true;
      clearInterval(timer);
      try { canvas.removeEventListener('webglcontextrestored', seguir); } catch (e) {}
      ouvinte.call(canvas, evento);
    }
    try { canvas.addEventListener('webglcontextrestored', seguir); } catch (e) {}
    timer = setInterval(function () {
      if (document.visibilityState === 'hidden') return;
      esperado += SONDA_MS;
      if (gpuViva() || esperado >= LIMITE_MS) seguir();
    }, SONDA_MS);
  }

  var embrulhos = new WeakMap();
  function protegerOuvintes(C) {
    try {
      if (!C || !C.prototype) return;
      var proto = C.prototype;
      var add = proto.addEventListener;
      var remove = proto.removeEventListener;
      if (typeof add !== 'function' || typeof remove !== 'function') return;
      proto.addEventListener = function (tipo, ouvinte, opcoes) {
        if (tipo === 'webglcontextlost' && typeof ouvinte === 'function') {
          var embrulho = embrulhos.get(ouvinte);
          if (!embrulho) {
            embrulho = function (evento) { adiarPerda(this, ouvinte, evento); };
            embrulhos.set(ouvinte, embrulho);
          }
          return add.call(this, tipo, embrulho, opcoes);
        }
        return add.apply(this, arguments);
      };
      proto.removeEventListener = function (tipo, ouvinte, opcoes) {
        if (tipo === 'webglcontextlost' && typeof ouvinte === 'function' && embrulhos.has(ouvinte)) {
          return remove.call(this, tipo, embrulhos.get(ouvinte), opcoes);
        }
        return remove.apply(this, arguments);
      };
    } catch (e) {}
  }
  protegerOuvintes(window.HTMLCanvasElement);
  protegerOuvintes(window.OffscreenCanvas);

  // --- 2b. MakeGrContext ---
  var marca = '__scapeGrGuard';
  function protegerCanvasKit(ck) {
    try {
      if (!ck || ck[marca] || typeof ck.MakeGrContext !== 'function') return ck;
      var original = ck.MakeGrContext;
      ck.MakeGrContext = function (handle) {
        try {
          return original.apply(this, arguments);
        } catch (erro) {
          avisar(erro, 'MakeGrContext');
          return null;
        }
      };
      ck[marca] = true;
    } catch (e) {}
    return ck;
  }

  function vigiar(nome, aoReceber) {
    try {
      var valor = window[nome];
      if (valor !== undefined) aoReceber(valor);
      Object.defineProperty(window, nome, {
        configurable: true,
        enumerable: true,
        get: function () { return valor; },
        set: function (v) { valor = v; aoReceber(v); },
      });
    } catch (e) {}
  }

  vigiar('flutterCanvasKit', protegerCanvasKit);
  vigiar('flutterCanvasKitLoaded', function (p) {
    if (p && typeof p.then === 'function') p.then(protegerCanvasKit, function () {});
  });
})();
