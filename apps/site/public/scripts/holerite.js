(function () {
  var entrada = document.querySelector("[data-holerite-entrada]");
  if (!entrada) return;
  var caixa = entrada.closest(".so-js");
  if (caixa) caixa.hidden = false;
  var linhas = [].slice.call(document.querySelectorAll("[data-nivel-minimo]")).map(function (tr) {
    return {
      el: tr,
      minimo: Number(tr.getAttribute("data-nivel-minimo")),
      taxa: tr.getAttribute("data-nivel-taxa"),
      pontos: tr.getAttribute("data-nivel-pontos"),
      reais: tr.getAttribute("data-nivel-reais"),
    };
  });
  function saida(nome, texto) {
    var el = document.querySelector('[data-saida="' + nome + '"]');
    if (el) el.textContent = texto;
  }
  function atualizar() {
    var n = Math.floor(Number(entrada.value));
    if (!isFinite(n) || n < 0) n = 0;
    if (n > 99) n = 99;
    var atual = linhas[0];
    var proximo = null;
    linhas.forEach(function (l) {
      if (n >= l.minimo) atual = l;
    });
    for (var i = 0; i < linhas.length; i++) {
      if (linhas[i].minimo > n) {
        proximo = linhas[i];
        break;
      }
    }
    linhas.forEach(function (l) {
      l.el.classList.toggle("atual", l === atual);
    });
    saida("ativos", String(n));
    saida("taxa", atual.taxa);
    saida("pontos", atual.pontos + " pontos");
    saida("reais", atual.reais);
    var texto;
    if (n < 1) {
      texto = "Falta 1 indicado ativo para começar a ganhar pontos.";
    } else if (!proximo) {
      texto = "Este é o nível mais alto.";
    } else {
      var faltam = proximo.minimo - n;
      texto = (faltam === 1 ? "Falta 1 indicado ativo" : "Faltam " + faltam + " indicados ativos") + " para o próximo nível.";
    }
    saida("progresso", texto);
  }
  entrada.addEventListener("input", atualizar);
  entrada.addEventListener("change", atualizar);
  atualizar();
})();
