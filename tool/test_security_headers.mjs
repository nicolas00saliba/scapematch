import assert from "node:assert/strict";
import {
  ADMIN_CSP,
  PARTNER_PERMISSIONS,
  PLAYER_CSP,
  PLAYER_PERMISSIONS,
  REFERRER_POLICY,
  SITE_CSP,
  SITE_PERMISSIONS,
  applySecurityHeaders,
} from "../cloudflare/security-headers.mjs";
import { handle as handleApp } from "../cloudflare/app-spa/worker.mjs";
import { handle as handleSite } from "../cloudflare/site-headers/worker.mjs";
import { handle as handlePartner } from "../cloudflare/parceiro-headers/worker.mjs";
import { handle as handleAdmin } from "../cloudflare/admin-headers/worker.mjs";
import { handle as handleDemo } from "../cloudflare/demo-headers/worker.mjs";

function origin() {
  return new Response("OK", {
    status: 200,
    headers: { "content-type": "text/html; charset=utf-8" },
  });
}

function assertHeaders(response, csp, permissions) {
  assert.equal(response.headers.get("content-security-policy"), csp);
  assert.equal(response.headers.get("referrer-policy"), REFERRER_POLICY);
  assert.equal(response.headers.get("permissions-policy"), permissions);
  assert.equal(response.headers.get("content-type"), "text/html; charset=utf-8");
}

const untouched = applySecurityHeaders(origin(), "nicolas00saliba.github.io");
assert.equal(untouched.headers.get("content-security-policy"), null);

const site = await handleSite(
  new Request("https://escapematch.com.br/"),
  origin,
);
assertHeaders(site, SITE_CSP, SITE_PERMISSIONS);

const app = await handleApp(
  new Request("https://app.escapematch.com.br/indicar"),
  async () =>
    new Response("INDEX", {
      status: 404,
      headers: { "content-type": "text/html; charset=utf-8" },
    }),
);
assert.equal(app.status, 200);
assertHeaders(app, PLAYER_CSP, PLAYER_PERMISSIONS);

const partner = await handlePartner(
  new Request("https://parceiro.escapematch.com.br/"),
  origin,
);
assertHeaders(partner, PLAYER_CSP, PARTNER_PERMISSIONS);

const admin = await handleAdmin(
  new Request("https://admin.escapematch.com.br/"),
  origin,
);
assertHeaders(admin, ADMIN_CSP, "camera=(), microphone=(), geolocation=()");

const demo = await handleDemo(
  new Request("https://demo.escapematch.com.br/"),
  origin,
);
assertHeaders(demo, PLAYER_CSP, PLAYER_PERMISSIONS);

console.log("security headers ok");
