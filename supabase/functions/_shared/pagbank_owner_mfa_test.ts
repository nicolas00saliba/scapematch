import { assert, assertEquals } from "jsr:@std/assert@1";
import { handlePagbankConnect } from "./pagbank_connect_http.ts";
import type { ConnectDeps } from "./pagbank_connect_http.ts";
import { handlePagbankDisconnect } from "./pagbank_disconnect_http.ts";
import type { DisconnectDeps } from "./pagbank_disconnect_http.ts";
import { handleMfaEnrolledNotice } from "./mfa_enrolled_notice_http.ts";
import {
  accountTail,
  connectReturnPrimaryWindowSec,
  freshPrimaryLogin,
  newestVerifiedTotpId,
  ownerAccountChangeAuth,
  ownerMfaEnrollMessage,
  ownerMfaMessage,
  pagbankChangeNotice,
  shouldSendEnrollNotice,
  totpEnrolledNotice,
} from "./pagbank_owner_mfa.ts";
import { handleProvisionVenueWallet } from "./pagbank_provision_http.ts";
import type { ProvisionDeps } from "./pagbank_provision_http.ts";
import type { EnvLike } from "./http.ts";
import {
  readJwtClaims,
  reauthWindowSec,
  recentStrongAuth,
} from "./venue_payouts.ts";

const actor = "a1111111-1111-4111-8111-111111111111";
const venue = "b1111111-1111-4111-8111-111111111111";
const now = 1_700_000_000;
const fullAccount = "ACCO_F74B8490-77C0-4F9C-88EA-E98735B413CA";
const accessToken = "access-token-que-nao-pode-vazar";

function token(claims: Record<string, unknown>): string {
  const payload = btoa(JSON.stringify(claims))
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
  return `h.${payload}.s`;
}

function jwt(
  aal: "aal1" | "aal2",
  ageSec: number,
  method = "totp",
  primary?: { method?: string; ageSec?: number; authTimeAge?: number },
): string {
  const amr: { method: string; timestamp: number }[] = [
    { method, timestamp: now - ageSec },
  ];
  if (method === "totp") {
    amr.push({
      method: primary?.method ?? "password",
      timestamp: now - (primary?.ageSec ?? 10),
    });
  }
  const claims: Record<string, unknown> = { sub: actor, aal, amr };
  if (primary?.authTimeAge != null) {
    claims.auth_time = now - primary.authTimeAge;
  }
  return token(claims);
}

function env(): EnvLike {
  const values: Record<string, string> = {
    PAGBANK_CONNECT_CLIENT_ID: "client",
    PAGBANK_CONNECT_CLIENT_SECRET: "secret-do-connect",
    PAGBANK_CONNECT_REDIRECT_URI:
      "https://parceiro.escapematch.com.br/pagbank/retorno",
    RESEND_API_KEY: "re_test",
    CLAIM_MAIL_FROM: "EscapeMatch <aviso@example.com>",
  };
  return { get: (name) => values[name] };
}

function post(body: unknown, jwtValue: string): Request {
  return new Request("https://parceiro.escapematch.com.br/fn", {
    method: "POST",
    headers: {
      authorization: `Bearer ${jwtValue}`,
      origin: "https://parceiro.escapematch.com.br",
    },
    body: JSON.stringify(body),
  });
}

type Mail = { to: string; subject: string; text: string };

function mailer(mails: Mail[], fail = false): typeof fetch {
  return (_input, init) => {
    if (fail) throw new Error("rede");
    const body = JSON.parse(String(init?.body)) as {
      to: string[];
      subject: string;
      text: string;
    };
    mails.push({
      to: body.to[0] ?? "",
      subject: body.subject,
      text: body.text,
    });
    return Promise.resolve(new Response("{}", { status: 200 }));
  };
}

function assertNoAccountLeak(text: string) {
  assertEquals(text.includes(fullAccount), false);
  assertEquals(text.includes("ACCO_"), false);
  assertEquals(text.includes("F74B8490"), false);
  assertEquals(text.includes(accessToken), false);
  assertEquals(text.includes("secret-do-connect"), false);
}

Deno.test("a troca não aceita senha recente sem autenticador", () => {
  const claims = {
    aal: "aal1",
    amr: [{ method: "password", timestamp: now - 10 }],
  };
  assertEquals(recentStrongAuth(claims, false, now), "ok");
  assertEquals(ownerAccountChangeAuth(claims, false, now, true), "mfa_enroll");
  assertEquals(
    ownerAccountChangeAuth(
      { aal: "aal2", amr: [{ method: "totp", timestamp: now - 10 }] },
      true,
      now,
      true,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "password", timestamp: now - 10 },
        ],
      },
      true,
      now,
      true,
    ),
    "ok",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "oauth", timestamp: now - 10 },
        ],
      },
      true,
      now,
      true,
    ),
    "ok",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "password", timestamp: now - 301 },
        ],
      },
      true,
      now,
      true,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      { aal: "aal2", amr: [{ method: "totp", timestamp: now - 301 }] },
      true,
      now,
      true,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      { aal: "aal1", amr: [{ method: "totp", timestamp: now - 10 }] },
      true,
      now,
      false,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      { aal: "aal2", amr: [{ method: "totp", timestamp: now - 301 }] },
      true,
      now,
      false,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        amr: [
          { method: "totp", timestamp: now - 400 },
          { method: "password", timestamp: now - 400 },
        ],
      },
      true,
      now,
      false,
    ),
    "ok",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        authTime: now - 10,
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "password", timestamp: now - 301 },
        ],
      },
      true,
      now,
      true,
    ),
    "ok",
  );
  assertEquals(
    recentStrongAuth(
      { aal: "aal2", amr: [{ method: "totp", timestamp: now + 30 }] },
      true,
      now,
    ),
    "ok",
  );
  assertEquals(
    recentStrongAuth(
      { aal: "aal2", amr: [{ method: "totp", timestamp: now + 31 }] },
      true,
      now,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        authTime: now + 30,
        amr: [
          { method: "totp", timestamp: now + 30 },
          { method: "oauth", timestamp: now + 30 },
        ],
      },
      true,
      now,
      true,
    ),
    "ok",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        authTime: now + 31,
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "password", timestamp: now - 301 },
        ],
      },
      true,
      now,
      true,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "oauth", timestamp: now + 31 },
        ],
      },
      true,
      now,
      true,
    ),
    "mfa",
  );
  assertEquals(
    ownerAccountChangeAuth(
      {
        aal: "aal2",
        amr: [
          { method: "totp", timestamp: now - 10 },
          { method: "password", timestamp: now - 300 },
        ],
      },
      true,
      now,
      true,
    ),
    "ok",
  );
  assertEquals(reauthWindowSec, 300);
  assertEquals(connectReturnPrimaryWindowSec, 900);
  const stalePrimary = readJwtClaims(token({
    sub: actor,
    aal: "aal2",
    iat: now,
    amr: [
      { method: "totp", timestamp: now - 10 },
      { method: "password", timestamp: now - 301 },
    ],
  }));
  assertEquals(stalePrimary.authTime, undefined);
  assertEquals(freshPrimaryLogin(stalePrimary, now, 300), false);
  const enrolled = totpEnrolledNotice();
  assert(enrolled.text.includes("Se não foi você"));
  assert(enrolled.text.includes("PagBank"));
  assertNoAccountLeak(enrolled.text);
  assertNoAccountLeak(enrolled.subject);
  assertEquals(accountTail(fullAccount), "13CA");
  assertEquals(accountTail("12"), "");
  assertEquals(accountTail("12-3"), "");
  const notice = pagbankChangeNotice({
    kind: "connected",
    account: fullAccount,
  });
  assert(notice.text.includes("final 13CA"));
  assertNoAccountLeak(notice.text);
  assertNoAccountLeak(notice.subject);
});

function disconnectDeps(options?: {
  totp?: boolean;
  admin?: boolean;
  owner?: string | null;
  failMail?: boolean;
  mails?: Mail[];
  calls?: string[];
}): DisconnectDeps {
  const calls = options?.calls ?? [];
  const mails = options?.mails ?? [];
  return {
    env: env(),
    nowSec: now,
    fetchFn: mailer(mails, options?.failMail),
    actor: () => Promise.resolve({ id: actor }),
    isAdmin: () => {
      calls.push("admin");
      return Promise.resolve(options?.admin === true);
    },
    hasVerifiedTotp: () => {
      calls.push("totp");
      return Promise.resolve(options?.totp !== false);
    },
    ownerEmail: () => Promise.resolve("dona@example.com"),
    venueOwner: () =>
      Promise.resolve(options?.owner === undefined ? actor : options.owner),
    readTokens: () => {
      calls.push("tokens");
      return Promise.resolve({
        accessToken,
        refreshToken: "refresh-token",
      });
    },
    disconnect: () => {
      calls.push("disconnect");
      return Promise.resolve({
        ok: true,
        disconnected: true,
        shared: false,
        accountLast4: fullAccount,
      });
    },
    revoke: () => {
      calls.push("revoke");
      return Promise.resolve();
    },
  };
}

Deno.test("desconectar recusa aal1 e aceita aal2 com totp fresco", async () => {
  const refusedCalls: string[] = [];
  const refused = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal1", 10, "password")),
    disconnectDeps({ calls: refusedCalls }),
  );
  const refusedBody = await refused.json();
  assertEquals(refused.status, 403);
  assertEquals(refusedBody.error, "mfa");
  assertEquals(refusedBody.message, ownerMfaMessage);
  assertEquals(refusedCalls.includes("disconnect"), false);
  assertEquals(refusedCalls.includes("tokens"), false);
  assertNoAccountLeak(JSON.stringify(refusedBody));

  const enrollCalls: string[] = [];
  const enroll = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal2", 10)),
    disconnectDeps({ totp: false, calls: enrollCalls }),
  );
  const enrollBody = await enroll.json();
  assertEquals(enroll.status, 403);
  assertEquals(enrollBody.error, "mfa_enroll");
  assertEquals(enrollBody.message, ownerMfaEnrollMessage);
  assertEquals(enrollCalls.includes("disconnect"), false);

  const stale = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal2", 301)),
    disconnectDeps(),
  );
  assertEquals(stale.status, 403);
  assertEquals((await stale.json()).error, "mfa");

  const stolenCalls: string[] = [];
  const stolen = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal2", 10, "totp", { ageSec: 301 })),
    disconnectDeps({ calls: stolenCalls }),
  );
  assertEquals(stolen.status, 403);
  assertEquals((await stolen.json()).error, "mfa");
  assertEquals(stolenCalls.includes("disconnect"), false);
  assertEquals(stolenCalls.includes("tokens"), false);

  const googleCalls: string[] = [];
  const google = await handlePagbankDisconnect(
    post(
      { venue_id: venue },
      jwt("aal2", 10, "totp", { method: "oauth", ageSec: 10 }),
    ),
    disconnectDeps({ calls: googleCalls }),
  );
  assertEquals(google.status, 200);
  assertEquals(googleCalls.includes("disconnect"), true);

  const aheadCalls: string[] = [];
  const ahead = await handlePagbankDisconnect(
    post(
      { venue_id: venue },
      jwt("aal2", 10, "totp", { method: "oauth", ageSec: -31 }),
    ),
    disconnectDeps({ calls: aheadCalls }),
  );
  assertEquals(ahead.status, 403);
  assertEquals((await ahead.json()).error, "mfa");
  assertEquals(aheadCalls.includes("disconnect"), false);

  const mails: Mail[] = [];
  const calls: string[] = [];
  const accepted = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal2", 10)),
    disconnectDeps({ mails, calls }),
  );
  const body = await accepted.json();
  assertEquals(accepted.status, 200);
  assertEquals(body, { disconnected: true });
  assertEquals(calls.includes("disconnect"), true);
  assertEquals(mails.length, 1);
  assertEquals(mails[0].to, "dona@example.com");
  assert(mails[0].text.includes("final 13CA"));
  assert(mails[0].subject.includes("desconectada"));
  assertNoAccountLeak(mails[0].text);
  assertNoAccountLeak(JSON.stringify(body));

  const broken: Mail[] = [];
  const still = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal2", 10)),
    disconnectDeps({ mails: broken, failMail: true }),
  );
  assertEquals(still.status, 200);
  assertEquals((await still.json()).disconnected, true);
  assertEquals(broken.length, 0);
});

Deno.test("admin aal2 desconecta sem o totp do dono", async () => {
  const calls: string[] = [];
  const response = await handlePagbankDisconnect(
    post({ venue_id: venue }, jwt("aal2", 400)),
    disconnectDeps({ admin: true, totp: false, calls }),
  );
  assertEquals(response.status, 200);
  assertEquals(calls.includes("totp"), false);
  assertEquals(calls.includes("disconnect"), true);
});

function provisionDeps(options?: {
  totp?: boolean;
  calls?: string[];
  accountId?: string;
}): ProvisionDeps {
  const calls = options?.calls ?? [];
  return {
    env: env(),
    nowSec: now,
    fetchFn: () => Promise.reject(new Error("sem e-mail neste passo")),
    actor: () => Promise.resolve({ id: actor }),
    isAdmin: () => Promise.resolve(false),
    hasVerifiedTotp: () => Promise.resolve(options?.totp !== false),
    ownerEmail: () => Promise.resolve("dona@example.com"),
    venue: () =>
      Promise.resolve({
        ownerId: actor,
        status: "approved",
        accountId: options?.accountId ?? "",
      }),
    beginConnect: () => {
      calls.push("begin");
      return Promise.resolve("state-aleatorio");
    },
    authorizeUrl: () =>
      "https://connect.pagbank.com.br/oauth2/authorize?state=state-aleatorio",
  };
}

Deno.test("pedir o link recusa aal1 e aceita aal2", async () => {
  const refusedCalls: string[] = [];
  const refused = await handleProvisionVenueWallet(
    post({ venue_id: venue, reconnect: true }, jwt("aal1", 10, "password")),
    provisionDeps({ calls: refusedCalls, accountId: fullAccount }),
  );
  const refusedBody = await refused.json();
  assertEquals(refused.status, 403);
  assertEquals(refusedBody.error, "mfa");
  assertEquals(refusedBody.message, ownerMfaMessage);
  assertEquals(refusedCalls, []);
  assertNoAccountLeak(JSON.stringify(refusedBody));

  const enroll = await handleProvisionVenueWallet(
    post({ venue_id: venue }, jwt("aal2", 10)),
    provisionDeps({ totp: false }),
  );
  assertEquals(enroll.status, 403);
  assertEquals((await enroll.json()).error, "mfa_enroll");

  const calls: string[] = [];
  const accepted = await handleProvisionVenueWallet(
    post({ venue_id: venue }, jwt("aal2", 10)),
    provisionDeps({ calls }),
  );
  const body = await accepted.json();
  assertEquals(accepted.status, 200);
  assertEquals(calls, ["begin"]);
  assertEquals(body.venue_id, venue);
  assert(
    String(body.connect_url).startsWith("https://connect.pagbank.com.br/"),
  );
  assertNoAccountLeak(JSON.stringify(body));

  const stale = await handleProvisionVenueWallet(
    post({ venue_id: venue }, jwt("aal2", 301)),
    provisionDeps(),
  );
  assertEquals(stale.status, 403);
  assertEquals((await stale.json()).error, "mfa");

  const stolenCalls: string[] = [];
  const stolen = await handleProvisionVenueWallet(
    post({ venue_id: venue }, jwt("aal2", 10, "totp", { ageSec: 301 })),
    provisionDeps({ calls: stolenCalls }),
  );
  assertEquals(stolen.status, 403);
  assertEquals((await stolen.json()).error, "mfa");
  assertEquals(stolenCalls, []);

  const googleCalls: string[] = [];
  const google = await handleProvisionVenueWallet(
    post(
      { venue_id: venue },
      jwt("aal2", 10, "totp", { method: "oauth", ageSec: 10 }),
    ),
    provisionDeps({ calls: googleCalls }),
  );
  assertEquals(google.status, 200);
  assertEquals(googleCalls, ["begin"]);
});

function connectDeps(options?: {
  totp?: boolean;
  calls?: string[];
  mails?: Mail[];
  failMail?: boolean;
}): ConnectDeps {
  const calls = options?.calls ?? [];
  const mails = options?.mails ?? [];
  return {
    env: env(),
    nowSec: now,
    fetchFn: mailer(mails, options?.failMail),
    actor: () => Promise.resolve({ id: actor }),
    isAdmin: () => Promise.resolve(false),
    hasVerifiedTotp: () => Promise.resolve(options?.totp !== false),
    ownerEmail: () => Promise.resolve("dona@example.com"),
    venueOwner: () => Promise.resolve(actor),
    consume: () => {
      calls.push("consume");
      return Promise.resolve({
        venueId: venue,
        redirectUri: "https://parceiro.escapematch.com.br/pagbank/retorno",
      });
    },
    exchange: () => {
      calls.push("exchange");
      return Promise.resolve({
        accessToken,
        refreshToken: "refresh-token",
        expiresIn: 60,
        accountId: fullAccount,
      });
    },
    link: (_venueId, accountId) => {
      calls.push(`link:${accountId}`);
      return Promise.resolve();
    },
    revokeRefused: () => {
      calls.push("revoke");
      return Promise.resolve();
    },
  };
}

Deno.test("concluir o Connect recusa aal1 e aceita aal2", async () => {
  const refusedCalls: string[] = [];
  const refused = await handlePagbankConnect(
    post({ code: "code-1", state: "state-1" }, jwt("aal1", 10, "password")),
    connectDeps({ calls: refusedCalls }),
  );
  const refusedBody = await refused.json();
  assertEquals(refused.status, 403);
  assertEquals(refusedBody.error, "mfa");
  assertEquals(refusedBody.message, ownerMfaMessage);
  assertEquals(refusedCalls, []);
  assertNoAccountLeak(JSON.stringify(refusedBody));

  const enrollCalls: string[] = [];
  const enroll = await handlePagbankConnect(
    post({ code: "code-1", state: "state-1" }, jwt("aal2", 10)),
    connectDeps({ totp: false, calls: enrollCalls }),
  );
  assertEquals(enroll.status, 403);
  assertEquals((await enroll.json()).error, "mfa_enroll");
  assertEquals(enrollCalls, []);

  const mails: Mail[] = [];
  const calls: string[] = [];
  const accepted = await handlePagbankConnect(
    post({ code: "code-1", state: "state-1" }, jwt("aal2", 301)),
    connectDeps({ mails, calls }),
  );
  const body = await accepted.json();
  assertEquals(accepted.status, 200);
  assertEquals(body, { venue_id: venue, linked: true });
  assertEquals(calls[0], "consume");
  assertEquals(calls[1], "exchange");
  assertEquals(calls[2], `link:${fullAccount}`);
  assertEquals(mails.length, 1);
  assert(mails[0].text.includes("final 13CA"));
  assert(mails[0].subject.includes("conectada"));
  assertNoAccountLeak(mails[0].text);
  assertNoAccountLeak(JSON.stringify(body));

  const broken = await handlePagbankConnect(
    post({ code: "code-1", state: "state-1" }, jwt("aal2", 10)),
    connectDeps({ failMail: true }),
  );
  assertEquals(broken.status, 200);
  assertEquals((await broken.json()).linked, true);

  const late = await handlePagbankConnect(
    post(
      { code: "code-1", state: "state-1" },
      jwt("aal2", 10, "totp", { ageSec: 800 }),
    ),
    connectDeps(),
  );
  assertEquals(late.status, 200);

  const expiredCalls: string[] = [];
  const expired = await handlePagbankConnect(
    post(
      { code: "code-1", state: "state-1" },
      jwt("aal2", 10, "totp", { ageSec: 901 }),
    ),
    connectDeps({ calls: expiredCalls }),
  );
  assertEquals(expired.status, 403);
  assertEquals((await expired.json()).error, "mfa");
  assertEquals(expiredCalls, []);

  const google = await handlePagbankConnect(
    post(
      { code: "code-1", state: "state-1" },
      jwt("aal2", 10, "totp", { method: "oauth", ageSec: 800 }),
    ),
    connectDeps(),
  );
  assertEquals(google.status, 200);

  const googleExpiredCalls: string[] = [];
  const googleExpired = await handlePagbankConnect(
    post(
      { code: "code-1", state: "state-1" },
      jwt("aal2", 10, "totp", { method: "oauth", ageSec: 901 }),
    ),
    connectDeps({ calls: googleExpiredCalls }),
  );
  assertEquals(googleExpired.status, 403);
  assertEquals((await googleExpired.json()).error, "mfa");
  assertEquals(googleExpiredCalls, []);
});

Deno.test("o aviso do autenticador sai para o e-mail da sessão", async () => {
  const html = await Deno.readTextFile(
    new URL(
      "../../templates/mfa_factor_enrolled_notification.html",
      import.meta.url,
    ),
  );
  assert(html.includes("{{ .FactorType }}"));
  assert(html.includes("{{ .Email }}"));
  assert(html.includes("Se não foi você"));
  assertEquals(html.toLowerCase().includes("https://"), false);
  assertEquals(html.toLowerCase().includes("<script"), false);
  assertNoAccountLeak(html);

  const mails: Mail[] = [];
  const sent = await handleMfaEnrolledNotice(
    post({}, jwt("aal2", 10)),
    noticeDeps(mails),
  );
  assertEquals(sent.status, 200);
  assertEquals((await sent.json()).sent, true);
  assertEquals(mails.length, 1);
  assertEquals(mails[0].to, "dona@example.com");
  assert(mails[0].subject.includes("Autenticador"));
  assertNoAccountLeak(mails[0].text);

  const skipped: Mail[] = [];
  const quiet = await handleMfaEnrolledNotice(
    post({ to: "outro@example.com" }, jwt("aal2", 10)),
    {
      env: env(),
      fetchFn: mailer(skipped),
      actor: () => Promise.resolve({ id: actor }),
      isAdmin: () => Promise.resolve(false),
      hasVerifiedTotp: () => Promise.resolve(false),
      ownerEmail: () => Promise.resolve("dona@example.com"),
    },
  );
  assertEquals((await quiet.json()).sent, false);
  assertEquals(skipped.length, 0);

  const anon = await handleMfaEnrolledNotice(
    post({}, ""),
    {
      env: env(),
      actor: () => Promise.resolve(null),
      isAdmin: () => Promise.resolve(false),
      hasVerifiedTotp: () => Promise.resolve(true),
      ownerEmail: () => Promise.resolve("dona@example.com"),
    },
  );
  assertEquals(anon.status, 401);
});

function noticeDeps(
  mails: Mail[],
  options?: { fail?: boolean; factorId?: string; remembered?: string | null },
) {
  const state = {
    factorId: options?.factorId ?? "factor-1",
    remembered: options?.remembered ?? null as string | null,
  };
  return {
    env: env(),
    fetchFn: mailer(mails, options?.fail),
    actor: () => Promise.resolve({ id: actor }),
    isAdmin: () => Promise.resolve(false),
    hasVerifiedTotp: () => Promise.resolve(true),
    ownerEmail: () => Promise.resolve("dona@example.com"),
    verifiedTotpFactorId: () => Promise.resolve(state.factorId),
    enrollNoticeFactorId: () => Promise.resolve(state.remembered),
    rememberEnrollNotice: (_userId: string, factorId: string) => {
      state.remembered = factorId;
      return Promise.resolve();
    },
    state,
  };
}

Deno.test("o aviso do autenticador sai uma vez por fator", async () => {
  assertEquals(shouldSendEnrollNotice("factor-1", null), true);
  assertEquals(shouldSendEnrollNotice("factor-1", "factor-1"), false);
  assertEquals(shouldSendEnrollNotice("", null), false);
  assertEquals(
    newestVerifiedTotpId([
      {
        id: "antigo",
        factor_type: "totp",
        status: "verified",
        updated_at: "2026-01-01T00:00:00Z",
      },
      {
        id: "novo",
        factor_type: "totp",
        status: "verified",
        updated_at: "2026-06-01T00:00:00Z",
      },
      { id: "aberto", factor_type: "totp", status: "unverified" },
    ]),
    "novo",
  );

  const mails: Mail[] = [];
  const deps = noticeDeps(mails);
  const first = await handleMfaEnrolledNotice(post({}, jwt("aal2", 10)), deps);
  assertEquals((await first.json()).sent, true);
  assertEquals(mails.length, 1);
  assertEquals(deps.state.remembered, "factor-1");

  const again = await handleMfaEnrolledNotice(post({}, jwt("aal2", 10)), deps);
  assertEquals((await again.json()).sent, false);
  assertEquals(mails.length, 1);

  deps.state.factorId = "factor-2";
  const next = await handleMfaEnrolledNotice(post({}, jwt("aal2", 10)), deps);
  assertEquals((await next.json()).sent, true);
  assertEquals(mails.length, 2);
  assertEquals(deps.state.remembered, "factor-2");

  const failed: Mail[] = [];
  const retry = noticeDeps(failed, { fail: true, factorId: "factor-3" });
  const broken = await handleMfaEnrolledNotice(
    post({}, jwt("aal2", 10)),
    retry,
  );
  assertEquals((await broken.json()).sent, false);
  assertEquals(retry.state.remembered, null);
  assertEquals(failed.length, 0);

  const open: Mail[] = [];
  const missing = await handleMfaEnrolledNotice(post({}, jwt("aal2", 10)), {
    env: env(),
    fetchFn: mailer(open),
    actor: () => Promise.resolve({ id: actor }),
    isAdmin: () => Promise.resolve(false),
    hasVerifiedTotp: () => Promise.resolve(true),
    ownerEmail: () => Promise.resolve("dona@example.com"),
  });
  assertEquals((await missing.json()).sent, false);
  assertEquals(open.length, 0);
});
