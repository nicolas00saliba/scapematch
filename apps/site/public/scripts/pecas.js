(function () {
  var copiar = document.querySelector("[data-copiar]");
  var aviso = document.querySelector("[data-codigo-aviso]");
  if (copiar) {
    var codigo = (copiar.getAttribute("data-copiar") || "").trim().toUpperCase();
    if (/^[A-Z0-9]{8}$/.test(codigo)) {
      copiar.hidden = false;
      copiar.addEventListener("click", function () {
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(codigo).then(function () {
            if (aviso) aviso.textContent = "Código copiado.";
          }).catch(function () {
            if (aviso) aviso.textContent = "Selecione o código e copie.";
          });
          return;
        }
        if (aviso) aviso.textContent = "Selecione o código e copie.";
      });
    }
  }
  var imprimir = document.querySelector("[data-imprimir]");
  if (imprimir) {
    imprimir.hidden = false;
    imprimir.addEventListener("click", function () {
      window.print();
    });
  }
})();
