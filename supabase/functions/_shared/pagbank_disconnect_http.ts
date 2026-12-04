// Desconecta a conta PagBank da casa. Dono com autenticador fresco (aal2)
// ou Admin com MFA. Recusa com 409 se houver dinheiro a caminho.
// A resposta não leva a conta; o e-mail, só os 4 últimos caracteres.

import { clientFailure, logCaught } from "./pagbank_client_error.ts";
import {
  conflictBody,
  type ConflictCode,
  ownerMayDisconnect,
  PagbankAccountConflict,
  shouldRevokeAfterDisconnect,
} from "./pagbank_binding.ts";
import { bindJson, corsHeadersFor } from "./http.ts";
import {
  actorIsAdmin,
  nowSec,
  type OwnerMfaIO,
  requireOwnerMfa,
  safeNotifyOwner,
} from "./pagbank_owner_mfa.ts";

export type DisconnectTokens = {
  accessToken: string;
  refreshToken: string;
};

export type DisconnectOutcome =
  | {
    ok: true;
    disconnected: boolean;
    shared: boolean;
    accountLast4: string;
  }
  | { ok: false; kind: "conflict"; code: ConflictCode }
  | { ok: false; kind: "not_owner" }
  | { ok: false; kind: "error" };

export type DisconnectDeps = OwnerMfaIO & {
  venueOwner(venueId: string): Promise<string | null>;
  readTokens(venueId: string): Promise<DisconnectTokens | null>;
  disconnect(input: {
    venueId: string;
    actorId: string;
    asAdmin: boolean;
  }): Promise<DisconnectOutcome>;
  revoke(tokens: DisconnectTokens): Promise<void>;
};

export async function handlePagbankDisconnect(
  req: Request,
  deps: DisconnectDeps,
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
    const body = await req.json().catch(() => ({})) as { venue_id?: string };
    const venueId = (body.venue_id ?? "").trim();
    if (!venueId) return json({ error: "venue_id" }, 400);
    // com a flag falsa, a recusa ao dono vem antes de ler o token ou desconectar
    if (!isAdmin && !ownerMayDisconnect) {
      return json({ error: "not admin" }, 403);
    }
    if (!isAdmin) {
      const ownerId = await deps.venueOwner(venueId);
      if (!ownerId) return json({ error: "casa" }, 400);
      if (ownerId !== user.id) return json({ error: "not owner" }, 403);
      const refusal = await requireOwnerMfa(deps, {
        userId: user.id,
        authHeader,
        nowSec: nowSec(deps),
        requireFreshTotp: true,
      });
      if (refusal) return json(refusal, 403);
    }
    const tokens = await deps.readTokens(venueId);
    const result = await deps.disconnect({
      venueId,
      actorId: user.id,
      asAdmin: isAdmin,
    });
    if (!result.ok) {
      if (result.kind === "conflict") {
        return json(conflictBody(new PagbankAccountConflict(result.code)), 409);
      }
      if (result.kind === "not_owner") return json({ error: "not owner" }, 403);
      throw new Error("erro");
    }
    if (shouldRevokeAfterDisconnect(result) && tokens) {
      await deps.revoke(tokens);
    }
    if (result.disconnected) {
      const ownerId = isAdmin ? await deps.venueOwner(venueId) : user.id;
      await safeNotifyOwner(
        deps,
        ownerId,
        "disconnected",
        result.accountLast4,
      );
    }
    return json({ disconnected: result.disconnected === true });
  } catch (error) {
    logCaught("pagbank-disconnect", error);
    const failure = clientFailure(error, "pagbank-disconnect");
    return json(failure.body, failure.status);
  }
}
