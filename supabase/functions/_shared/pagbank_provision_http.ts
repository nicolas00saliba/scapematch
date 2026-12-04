// Não cria subconta. Devolve o link do PagBank Connect.
// O dono só recebe o link com autenticador fresco (aal2). Admin já entra
// com MFA. O state continua aleatório, de uso único, preso a esta sessão.

import { clientFailure, logCaught } from "./pagbank_client_error.ts";
import { connectRedirectUri } from "./pagbank_connect.ts";
import { accountExistsMessage } from "./pagbank_binding.ts";
import { PagBankProvider } from "./pagbank_provider.ts";
import { bindJson, corsHeadersFor } from "./http.ts";
import {
  actorIsAdmin,
  nowSec,
  type OwnerMfaIO,
  requireOwnerMfa,
} from "./pagbank_owner_mfa.ts";

export type ProvisionVenue = {
  ownerId: string;
  status: string;
  accountId: string;
};

export type ProvisionDeps = OwnerMfaIO & {
  venue(venueId: string): Promise<ProvisionVenue | null>;
  beginConnect(input: {
    venueId: string;
    userId: string;
    redirectUri: string;
  }): Promise<string>;
  /// Teste injeta a URL. Em produção o handler chama connectAuthorizeUrl.
  authorizeUrl?(input: {
    clientId: string;
    redirectUri: string;
    state: string;
  }): string;
};

export async function handleProvisionVenueWallet(
  req: Request,
  deps: ProvisionDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    const user = await deps.actor(authHeader);
    if (!user) return json({ error: "not authenticated" }, 401);
    const isAdmin = actorIsAdmin(await deps.isAdmin(user.id), authHeader);
    const body = await req.json().catch(() => ({})) as {
      venue_id?: string;
      surface?: string;
      reconnect?: boolean;
    };
    const venueId = (body.venue_id ?? "").trim();
    if (!venueId) return json({ error: "venue_id" }, 400);

    const venue = await deps.venue(venueId);
    if (!venue) return json({ error: "erro" }, 400);
    if (!isAdmin && venue.ownerId !== user.id) {
      return json({ error: "not admin" }, 403);
    }
    if (venue.status !== "approved") return json({ error: "casa" }, 400);
    const hasAccount = venue.accountId.trim() !== "";
    if (hasAccount && body.reconnect !== true) {
      return json({
        error: "pagbank_account_exists",
        message: accountExistsMessage,
      }, 409);
    }
    if (!isAdmin) {
      const refusal = await requireOwnerMfa(deps, {
        userId: user.id,
        authHeader,
        nowSec: nowSec(deps),
        requireFreshTotp: true,
      });
      if (refusal) return json(refusal, 403);
    }

    const clientId = (deps.env.get("PAGBANK_CONNECT_CLIENT_ID") ?? "").trim();
    const redirect = connectRedirectUri({
      partner: deps.env.get("PAGBANK_CONNECT_REDIRECT_URI") ?? "",
      admin: deps.env.get("PAGBANK_CONNECT_ADMIN_REDIRECT_URI") ?? "",
      surface: body.surface === "admin" ? "admin" : "parceiro",
    });
    if (!clientId) return json({ error: "pagbank_connect" }, 500);
    const connectState = (await deps.beginConnect({
      venueId,
      userId: user.id,
      redirectUri: redirect,
    })).trim();
    if (!connectState || connectState === venueId) {
      return json({ error: "state" }, 500);
    }
    const connectUrl = (deps.authorizeUrl ??
      ((input) =>
        PagBankProvider.fromEnv(deps.env).connectAuthorizeUrl(input)))(
        {
          clientId,
          redirectUri: redirect,
          state: connectState,
        },
      );
    return json({ venue_id: venueId, connect_url: connectUrl });
  } catch (error) {
    logCaught("provision-venue-wallet", error);
    const failure = clientFailure(error, "provision-venue-wallet");
    return json(failure.body, failure.status);
  }
}
