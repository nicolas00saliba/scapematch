(function () {
  var aviso = document.querySelector("[data-confirmar-aviso]");
  var endpoint =
    "https://eujlhicairvksvmssruz.supabase.co/functions/v1/request-account-deletion";
  var chave = "sb_publishable_V9VlCtbVt8ogFGZkhcYGOg_GMAnG3Ie";
  var token = (location.hash || "").replace(/^#/, "");
  if (history.replaceState) {
    history.replaceState(null, "", location.pathname + location.search);
  }
  if (!aviso) return;
  if (!token) {
    aviso.textContent = "Abra o link que chegou no e-mail. Ele vale 24 horas e só pode ser usado uma vez.";
    return;
  }
  fetch(endpoint, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      apikey: chave,
      authorization: "Bearer " + chave,
    },
    body: JSON.stringify({ token: token }),
  })
    .then(function (res) {
      if (!res.ok) throw new Error("falha");
      aviso.textContent =
        "Pedido confirmado. A equipe confere as pendências e conclui a anonimização. Registros de pagamento e documentos fiscais de reservas pagas permanecem, sem nome nem documento.";
    })
    .catch(function () {
      aviso.textContent =
        "Este link não vale mais. Peça outro em Excluir conta. O link dura 24 horas e só pode ser usado uma vez.";
    });
})();
