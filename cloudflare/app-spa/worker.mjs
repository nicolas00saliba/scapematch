// app.escapematch.com.br é o Flutter web do jogador. O deploy
// (`.github/workflows/deploy-web.yml`) gera `build/app-root` e envia
// para o GitHub Pages do repo scapematch-app. O DNS da Cloudflare só
// faz proxy desse Pages (CNAME nicolas00saliba.github.io).
//
// O build copia index.html para 404.html. O Pages entrega esse HTML
// com status 404 em qualquer caminho sem arquivo. A raiz continua 200.
// Um `_redirects` com `/* /index.html 200` não é lido pelo GitHub Pages.
// No Cloudflare Pages esse splat também reescreve arquivo estático
// existente, porque o redirect vale mesmo quando o asset existe.
//
// Aqui o fetch vai à origem. Resposta 200 (arquivo ou a raiz) volta
// igual. Rota sem extensão que veio 404 vira 200, com o mesmo corpo.
// Arquivo ausente (tem ponto no último segmento) continua 404.
//
// O Pages não envia CSP, Referrer-Policy nem Permissions-Policy.
// Este worker acrescenta os três na resposta HTTP, com as mesmas
// diretivas da meta do jogador. Publicar o worker fica fora deste PR.

import { applySecurityHeaders } from "../security-headers.mjs";

export function spaStatus(httpStatus, pathname) {
  if (httpStatus !== 404) return httpStatus;
  const last = pathname.split("/").filter(Boolean).pop() ?? "";
  if (last.includes(".")) return httpStatus;
  return 200;
}

export function rewriteSpaResponse(response, pathname) {
  const status = spaStatus(response.status, pathname);
  if (status === response.status) return response;
  return new Response(response.body, {
    status,
    statusText: "OK",
    headers: response.headers,
  });
}

export async function handle(request, fetchImpl) {
  const url = new URL(request.url);
  const response = await fetchImpl(request);
  const next = rewriteSpaResponse(response, url.pathname);
  if (next.status !== response.status) {
    console.log(JSON.stringify({
      message: "spa status",
      from: response.status,
      to: next.status,
    }));
  }
  return applySecurityHeaders(next, url.hostname);
}

export default {
  async fetch(request) {
    return handle(request, fetch);
  },
};
