(function () {
  var form = document.querySelector("[data-excluir-conta]");
  if (!form) return;
  var aviso = document.querySelector("[data-excluir-aviso]");
  var endpoint =
    "https://eujlhicairvksvmssruz.supabase.co/functions/v1/request-account-deletion";
  var chave = "sb_publishable_V9VlCtbVt8ogFGZkhcYGOg_GMAnG3Ie";

  form.addEventListener("submit", function (event) {
    event.preventDefault();
    var email = String(form.email.value || "").trim();
    var confirmacao = String(form.confirm.value || "").trim();
    var company = String(form.company.value || "");
    if (company !== "") return;
    if (!email.includes("@") || confirmacao !== "EXCLUIR") {
      mostrar("Informe o e-mail da conta e digite EXCLUIR.");
      return;
    }
    var botao = form.querySelector("button");
    if (botao) botao.disabled = true;
    fetch(endpoint, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        apikey: chave,
        authorization: "Bearer " + chave,
      },
      body: JSON.stringify({
        email: email,
        confirm: confirmacao,
        company: company,
      }),
    })
      .then(function (res) {
        if (!res.ok) throw new Error("falha");
        mostrar(
          "Pedido registrado. Os dados pessoais são anonimizados depois da conferência. Registros de pagamento e documentos fiscais de reservas pagas permanecem, sem nome nem documento.",
        );
        form.reset();
      })
      .catch(function () {
        mostrar(
          "Não deu para registrar agora. Abra a exclusão no site do app, se você entra na conta, ou peça pela página de contato.",
        );
      })
      .finally(function () {
        if (botao) botao.disabled = false;
      });
  });

  function mostrar(texto) {
    if (!aviso) return;
    aviso.hidden = false;
    aviso.textContent = texto;
  }
})();
