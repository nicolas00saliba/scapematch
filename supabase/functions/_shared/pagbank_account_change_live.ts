// Adaptador do service role. Os testes não importam este arquivo.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import type { EnvLike } from "./http.ts";
import { conflictFromRpc } from "./pagbank_binding.ts";
import { PagBankProvider } from "./pagbank_provider.ts";
import { revokeConnectTokens } from "./pagbank_revoke.ts";
import type { ConnectDeps } from "./pagbank_connect_http.ts";
import type {
  DisconnectDeps,
  DisconnectOutcome,
} from "./pagbank_disconnect_http.ts";
import {
  newestVerifiedTotpId,
  type OwnerMfaIO,
} from "./pagbank_owner_mfa.ts";
import type { ProvisionDeps } from "./pagbank_provision_http.ts";

type AuthFactor = {
  id?: string;
  factor_type?: string;
  status?: string;
  updated_at?: string;
  created_at?: string;
};

/// O aviso guarda o id do fator em app_metadata. Não cria tabela.
async function listAuthFactors(
  url: string,
  service: string,
  userId: string,
): Promise<AuthFactor[]> {
  const response = await fetch(
    `${url}/auth/v1/admin/users/${encodeURIComponent(userId)}/factors`,
    {
      headers: {
        apikey: service,
        authorization: `Bearer ${service}`,
      },
    },
  );
  if (!response.ok) throw new Error("fatores");
  const body = await response.json().catch(() => null) as
    | { factors?: AuthFactor[] }
    | AuthFactor[]
    | null;
  if (body == null) throw new Error("fatores");
  if (Array.isArray(body)) return body;
  return Array.isArray(body.factors) ? body.factors : [];
}

function shared(env: EnvLike) {
  const url = env.get("SUPABASE_URL") ?? "";
  const anon = env.get("SUPABASE_ANON_KEY") ?? "";
  const service = env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const admin = createClient(url, service);
  const io: OwnerMfaIO = {
    env,
    async actor(authHeader) {
      if (!authHeader) return null;
      const userClient = createClient(url, anon, {
        global: { headers: { Authorization: authHeader } },
      });
      const { data, error } = await userClient.auth.getUser();
      if (error || !data.user) return null;
      return { id: data.user.id };
    },
    async isAdmin(userId) {
      const { data } = await admin
        .from("admins")
        .select("user_id")
        .eq("user_id", userId)
        .maybeSingle();
      return Boolean(data);
    },
    async hasVerifiedTotp(userId) {
      const factors = await listAuthFactors(url, service, userId);
      return factors.some((item) =>
        item.factor_type === "totp" && item.status === "verified"
      );
    },
    async verifiedTotpFactorId(userId) {
      return newestVerifiedTotpId(
        await listAuthFactors(url, service, userId),
      );
    },
    async enrollNoticeFactorId(userId) {
      const { data, error } = await admin.auth.admin.getUserById(userId);
      if (error || !data.user) return null;
      const value = data.user.app_metadata?.mfa_enrolled_notice_factor;
      return typeof value === "string" && value !== "" ? value : null;
    },
    async rememberEnrollNotice(userId, factorId) {
      const { data, error } = await admin.auth.admin.getUserById(userId);
      if (error || !data.user) throw new Error("aviso");
      const current = data.user.app_metadata ?? {};
      const { error: updateError } = await admin.auth.admin.updateUserById(
        userId,
        {
          app_metadata: {
            ...current,
            mfa_enrolled_notice_factor: factorId,
          },
        },
      );
      if (updateError) throw new Error("aviso");
    },
    async ownerEmail(userId) {
      const { data, error } = await admin.auth.admin.getUserById(userId);
      if (error || !data.user?.email) return "";
      return data.user.email;
    },
  };
  async function ownerOf(venueId: string): Promise<string | null> {
    const { data, error } = await admin
      .from("venues")
      .select("owner_id")
      .eq("id", venueId)
      .maybeSingle();
    if (error || !data?.owner_id) return null;
    return String(data.owner_id);
  }
  return { admin, io, ownerOf };
}

function disconnectError(error: {
  code?: string;
  message?: string;
}): DisconnectOutcome {
  const conflict = conflictFromRpc(error);
  if (conflict) return { ok: false, kind: "conflict", code: conflict.code };
  if ((error.message ?? "").includes("not owner")) {
    return { ok: false, kind: "not_owner" };
  }
  return { ok: false, kind: "error" };
}

export function mfaEnrolledNoticeDeps(env: EnvLike): OwnerMfaIO {
  return shared(env).io;
}

export function disconnectDeps(env: EnvLike): DisconnectDeps {
  const { admin, io, ownerOf } = shared(env);
  return {
    ...io,
    venueOwner: ownerOf,
    async readTokens(venueId) {
      try {
        const { data } = await admin.rpc("read_venue_pagbank_tokens", {
          p_venue_id: venueId,
        });
        const row = (Array.isArray(data) ? data[0] : data) as
          | { access_token?: string; refresh_token?: string }
          | null
          | undefined;
        const accessToken = (row?.access_token ?? "").trim();
        if (!accessToken) return null;
        return {
          accessToken,
          refreshToken: (row?.refresh_token ?? "").trim(),
        };
      } catch (_error) {
        return null;
      }
    },
    async disconnect(input) {
      const { data, error } = await admin.rpc("disconnect_venue_pagbank", {
        p_venue_id: input.venueId,
        p_actor: input.actorId,
        p_admin: input.asAdmin,
      });
      if (error) return disconnectError(error);
      const row = (data ?? {}) as {
        disconnected?: boolean;
        shared?: boolean;
        account_last4?: string;
      };
      return {
        ok: true,
        disconnected: row.disconnected === true,
        shared: row.shared === true,
        accountLast4: typeof row.account_last4 === "string"
          ? row.account_last4
          : "",
      };
    },
    async revoke(tokens) {
      try {
        const clientId = (env.get("PAGBANK_CONNECT_CLIENT_ID") ?? "").trim();
        const clientSecret = (env.get("PAGBANK_CONNECT_CLIENT_SECRET") ?? "")
          .trim();
        if (!clientId || !clientSecret) return;
        const provider = PagBankProvider.fromEnv(env);
        const result = await revokeConnectTokens(
          (call) =>
            provider.revokeConnectToken({ clientId, clientSecret, ...call }),
          tokens,
        );
        if (result.failed > 0) {
          console.warn(
            `pagbank-disconnect: revogacao falhou em ${result.failed} de ${result.attempted}`,
          );
        }
      } catch (_error) {
        console.warn("pagbank-disconnect: revogacao indisponivel");
      }
    },
  };
}

export function provisionDeps(env: EnvLike): ProvisionDeps {
  const { admin, io } = shared(env);
  return {
    ...io,
    async venue(venueId) {
      const { data, error } = await admin
        .from("venues")
        .select("id, owner_id, status, pagbank_account_id")
        .eq("id", venueId)
        .maybeSingle();
      if (error || !data) return null;
      return {
        ownerId: data.owner_id == null ? "" : String(data.owner_id),
        status: typeof data.status === "string" ? data.status : "",
        accountId: typeof data.pagbank_account_id === "string"
          ? data.pagbank_account_id
          : "",
      };
    },
    async beginConnect(input) {
      const { data, error } = await admin.rpc("begin_pagbank_connect", {
        p_venue_id: input.venueId,
        p_user_id: input.userId,
        p_redirect_uri: input.redirectUri,
      });
      if (error || typeof data !== "string") return "";
      return data.trim();
    },
  };
}

export function connectDeps(env: EnvLike): ConnectDeps {
  const { admin, io, ownerOf } = shared(env);
  let actorId = "";
  return {
    ...io,
    async actor(authHeader) {
      const user = await io.actor(authHeader);
      actorId = user?.id ?? "";
      return user;
    },
    venueOwner: ownerOf,
    async consume(state, userId, asAdmin) {
      const { data, error } = await admin.rpc("consume_pagbank_connect", {
        p_state: state,
        p_user_id: userId,
      });
      const rows = Array.isArray(data) ? data : data ? [data] : [];
      if (error || rows.length === 0) return null;
      const row = rows[0] as { venue_id?: string; redirect_uri?: string };
      const venueId = (row.venue_id ?? "").trim();
      const redirectUri = (row.redirect_uri ?? "").trim();
      if (!venueId) return null;
      if (!asAdmin) {
        const owner = await ownerOf(venueId);
        if (owner !== userId) return null;
      }
      return { venueId, redirectUri };
    },
    exchange(code, redirectUri) {
      const clientId = (env.get("PAGBANK_CONNECT_CLIENT_ID") ?? "").trim();
      const clientSecret = (env.get("PAGBANK_CONNECT_CLIENT_SECRET") ?? "")
        .trim();
      return PagBankProvider.fromEnv(env).exchangeConnectCode({
        clientId,
        clientSecret,
        code,
        redirectUri,
      });
    },
    async link(venueId, accountId, tokens) {
      const { error } = await admin.rpc("connect_venue_pagbank", {
        p_venue_id: venueId,
        p_actor: actorId,
        p_account_id: accountId,
        p_access_token: tokens.accessToken,
        p_refresh_token: tokens.refreshToken,
        p_expires_at: tokens.expiresAt,
      });
      if (!error) return;
      const conflict = conflictFromRpc(error);
      if (conflict) throw conflict;
      throw new Error("erro");
    },
    async revokeRefused(tokens) {
      try {
        const clientId = (env.get("PAGBANK_CONNECT_CLIENT_ID") ?? "").trim();
        const clientSecret = (env.get("PAGBANK_CONNECT_CLIENT_SECRET") ?? "")
          .trim();
        if (!clientId || !clientSecret) return;
        const provider = PagBankProvider.fromEnv(env);
        const result = await revokeConnectTokens(
          (call) =>
            provider.revokeConnectToken({ clientId, clientSecret, ...call }),
          tokens,
        );
        if (result.failed > 0) {
          console.warn(
            `pagbank-connect: revogacao do token recusado falhou em ${result.failed} de ${result.attempted}`,
          );
        }
      } catch (_error) {
        console.warn("pagbank-connect: revogacao indisponivel");
      }
    },
  };
}
