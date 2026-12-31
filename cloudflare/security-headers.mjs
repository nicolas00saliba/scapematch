// Cabeçalhos HTTP dos quatro sites públicos. O GitHub Pages não lê
// `_headers`. A Cloudflare já faz proxy desses hosts e hoje só reescreve
// X-Frame-Options e X-Content-Type-Options. Estes valores repetem a CSP
// e o Referrer-Policy que o HTML já publica em <meta>. Permissions-Policy
// não existe no HTML: o jogador usa geolocalização e o Parceiro usa a
// câmera no check-in.

export const REFERRER_POLICY = "strict-origin-when-cross-origin";

export const SITE_CSP =
  "default-src 'self'; base-uri 'self'; object-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self' https://eujlhicairvksvmssruz.supabase.co https://*.ingest.sentry.io https://*.ingest.us.sentry.io https://*.ingest.de.sentry.io; worker-src 'none'; frame-src 'none'; manifest-src 'self'; form-action 'self'";

export const PLAYER_CSP =
  "default-src 'self'; base-uri 'self'; object-src 'none'; script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' https://www.gstatic.com/flutter-canvaskit/ blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; font-src 'self' data:; connect-src 'self' https://eujlhicairvksvmssruz.supabase.co wss://eujlhicairvksvmssruz.supabase.co https://api.pwnedpasswords.com https://www.gstatic.com/flutter-canvaskit/ https://fonts.gstatic.com/s/ https://tile.openstreetmap.org https://*.ingest.sentry.io https://*.ingest.us.sentry.io https://*.ingest.de.sentry.io; worker-src 'self' blob:; frame-src 'none'; manifest-src 'self'; form-action 'self'";

export const ADMIN_CSP =
  "default-src 'self'; base-uri 'self'; object-src 'none'; script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' https://www.gstatic.com/flutter-canvaskit/ blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; font-src 'self' data:; connect-src 'self' https://eujlhicairvksvmssruz.supabase.co wss://eujlhicairvksvmssruz.supabase.co https://www.gstatic.com/flutter-canvaskit/ https://fonts.gstatic.com/s/ https://*.ingest.sentry.io https://*.ingest.us.sentry.io https://*.ingest.de.sentry.io; worker-src 'self' blob:; frame-src 'none'; manifest-src 'self'; form-action 'self'";

export const SITE_PERMISSIONS =
  "camera=(), microphone=(), geolocation=()";
export const PLAYER_PERMISSIONS =
  "camera=(), microphone=(), geolocation=(self)";
export const PARTNER_PERMISSIONS =
  "camera=(self), microphone=(), geolocation=()";
export const ADMIN_PERMISSIONS =
  "camera=(), microphone=(), geolocation=()";

export const HOST_HEADERS = {
  "escapematch.com.br": {
    csp: SITE_CSP,
    permissions: SITE_PERMISSIONS,
  },
  "www.escapematch.com.br": {
    csp: SITE_CSP,
    permissions: SITE_PERMISSIONS,
  },
  "app.escapematch.com.br": {
    csp: PLAYER_CSP,
    permissions: PLAYER_PERMISSIONS,
  },
  "demo.escapematch.com.br": {
    csp: PLAYER_CSP,
    permissions: PLAYER_PERMISSIONS,
  },
  "parceiro.escapematch.com.br": {
    csp: PLAYER_CSP,
    permissions: PARTNER_PERMISSIONS,
  },
  "parceiro-demo.escapematch.com.br": {
    csp: PLAYER_CSP,
    permissions: PARTNER_PERMISSIONS,
  },
  "admin.escapematch.com.br": {
    csp: ADMIN_CSP,
    permissions: ADMIN_PERMISSIONS,
  },
};

export function headersForHost(hostname) {
  return HOST_HEADERS[hostname] ?? null;
}

export function applySecurityHeaders(response, hostname) {
  const policy = headersForHost(hostname);
  if (!policy) return response;
  const headers = new Headers(response.headers);
  headers.set("Content-Security-Policy", policy.csp);
  headers.set("Referrer-Policy", REFERRER_POLICY);
  headers.set("Permissions-Policy", policy.permissions);
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}
