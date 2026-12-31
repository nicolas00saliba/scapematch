// escapematch.com.br sai do GitHub Pages (tool/sync-site.sh →
// nicolas00saliba/scapematch-site). O Pages clássico ignora `_headers`.
// Este worker só repassa a origem e acrescenta CSP, Referrer-Policy e
// Permissions-Policy. Não publicar daqui.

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
