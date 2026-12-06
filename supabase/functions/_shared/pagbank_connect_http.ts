// Troca o code do PagBank Connect. O dono precisa de sessão aal2 (o código
// do autenticador que pediu antes de abrir a PagBank). A frescura de 5
// minutos do código fica no pedido do link: aqui a pessoa pode ter demorado
// no site da PagBank. O login primário (senha ou Google) ainda precisa caber
// nos 5 minutos mais os 10 do state. O token não volta na resposta. O e-mail
// leva só os 4 últimos.

import { clientFailure, logCaught } from "./pagbank_client_error.ts";
import {
  completePagbankConnect,
  type ConnectSession,
} from "./pagbank_connect.ts";
import { conflictBody, PagbankAccountConflict } from "./pagbank_binding.ts";
import { bindJson, corsHeadersFor } from "./http.ts";
import {
  accountTail,
  actorIsAdmin,
  nowSec,
  type OwnerMfaIO,
  requireOwnerMfa,
  safeNotifyOwner,
} from "./pagbank_owner_mfa.ts";

export type ConnectExchange = {
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
  accountId: string;
};

export type ConnectTokens = {
  accessToken: string;
  refreshToken: string;
  expiresAt: string | null;
};

export type ConnectDeps = OwnerMfaIO & {
  consume(
    state: string,
    userId: string,
    asAdmin: boolean,
  ): Promise<ConnectSession | null>;
  exchange(code: string, redirectUri: string): Promise<ConnectExchange>;
  link(
    venueId: string,
    accountId: string,
    tokens: ConnectTokens,
  ): Promise<void>;
  revokeRefused(tokens: {
    accessToken: string;
    refreshToken: string;
  }): Promise<void>;
  venueOwner(venueId: string): Promise<string | null>;
};

const revokeOn = new Set([
  "pagbank_account_exists",
  "pagbank_account_in_use",
  "pagbank_account_mismatch",
]);

export async function handlePagbankConnect(
  req: Request,
  deps: ConnectDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    const user = await deps.actor(authHeader);
    if (!user) return json({ error: "not authenticated" }, 401);
    const isAdmin = actorIsAdmin(await deps.isAdmin(user.id), authHeader);
    if (!isAdmin) {
      const refusal = await requireOwnerMfa(deps, {
        userId: user.id,
        authHeader,
        nowSec: nowSec(deps),
        requireFreshTotp: false,
      });
      if (refusal) return json(refusal, 403);
    }
    const body = await req.json().catch(() => ({})) as {
      code?: string;
      state?: string;
    };
    const code = (body.code ?? "").trim();
    const state = (body.state ?? "").trim();
    if (!code || !state) return json({ error: "code" }, 400);
    const clientId = (deps.env.get("PAGBANK_CONNECT_CLIENT_ID") ?? "").trim();
    const clientSecret = (deps.env.get("PAGBANK_CONNECT_CLIENT_SECRET") ?? "")
      .trim();
    if (!clientId || !clientSecret) {
      return json({ error: "pagbank_connect" }, 500);
    }
    let linkedTail = "";
    const done = await completePagbankConnect({
      userId: user.id,
      code,
      state,
      consume: (connectState, ownerId) =>
        deps.consume(connectState, ownerId, isAdmin),
      exchange: (authCode, redirectUri) => deps.exchange(authCode, redirectUri),
      link: async (venueId, accountId, tokens) => {
        linkedTail = accountTail(accountId);
        try {
          await deps.link(venueId, accountId, tokens);
        } catch (error) {
          if (
            error instanceof PagbankAccountConflict &&
            revokeOn.has(error.code)
          ) {
            await deps.revokeRefused(tokens);
          }
          throw error;
        }
      },
    });
    const ownerId = isAdmin ? await deps.venueOwner(done.venueId) : user.id;
    await safeNotifyOwner(deps, ownerId, "connected", linkedTail);
    return json({ venue_id: done.venueId, linked: true });
  } catch (error) {
    if (error instanceof PagbankAccountConflict) {
      return json(conflictBody(error), 409);
    }
    logCaught("pagbank-connect", error);
    const failure = clientFailure(error, "pagbank-connect");
    return json(failure.body, failure.status);
  }
}
