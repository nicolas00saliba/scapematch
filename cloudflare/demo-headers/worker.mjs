// demo.escapematch.com.br sai do GitHub Pages. O Pages clássico ignora
// `_headers`. Este worker acrescenta CSP, Referrer-Policy e
// Permissions-Policy com a CSP do jogador. Não publicar daqui.

import { applySecurityHeaders } from "../security-headers.mjs";

export async function handle(request, fetchImpl) {
  const response = await fetchImpl(request);
  return applySecurityHeaders(response, new URL(request.url).hostname);
}

export default {
  async fetch(request) {
    return handle(request, fetch);
  },
};
