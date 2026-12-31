// parceiro.escapematch.com.br e parceiro-demo.escapematch.com.br saem
// do GitHub Pages. O Pages clássico ignora `_headers`. Este worker
// acrescenta CSP, Referrer-Policy e Permissions-Policy. A câmera fica
// liberada só neste host, porque o check-in do Parceiro usa getUserMedia.
// Não publicar daqui.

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
