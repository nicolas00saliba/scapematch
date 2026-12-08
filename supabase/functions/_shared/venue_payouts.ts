// Saque da casa. A apiKey da subconta e a PAGBANK_TOKEN não saem daqui.
// A Reserva de pontos não é casa: wallet ou chave iguais às dela param o fluxo.

import { clientFailure, logCaught, storedFailure } from "./pagbank_client_error.ts";
import { freshConnectAccess } from "./pagbank_connect.ts";
import {
  PagBankProvider,
  pagbankSignatureMatches,
} from "./pagbank_provider.ts";
import {
  bindingAlertCode,
  bindingBlocksMoney,
  parseBinding,
} from "./pagbank_binding.ts";
import { captureOpsAlert, type OpsFetch } from "./sentry_ops.ts";
import { resolveCronSecret, type SecretCache } from "./cron_secret.ts";
import {
  isPixRejected,
  isPointsReserve,
  mergeReceivables,
  nextWebhookAction,
  requestFromBank,
  transferWebhookBody,
  transferWebhookUrl,
  webhookAuthToken,
  webhookEmail,
  type EnvLike,
  type TransferRequest,
  type TransferResult,
  type WebhookView,
} from "./pagbank_transfers.ts";
import { bindJson, corsHeadersFor, todayInSaoPaulo } from "./http.ts";

/// Senha, código ou login social recentes. O access token renovado não
/// conta: o `iat` muda sem uma autenticação nova.
export const reauthWindowSec = 300;

/// Relógio do Auth um pouco à frente do nosso. Não alarga a janela.
export const clockSkewSec = 30;

/// A transferência Pix da PagBank pede liberação comercial e mTLS.
/// O aviso vai em notification_urls no próprio POST /transfers.
/// O cadastro com authToken, e-mail e TRANSFER_* não é dessa API.
/// O valor fica na conta PagBank da casa. Não há saque automático.
export const venuePayoutsForcedOff = true;

const knownErrors = [
  "titularidade",
  "saldo",
  "bloqueado",
  "saques desligados",
  "not owner",
  "valor",
  "sem subconta",
  "sem conta",
  "conta ambigua",
  "sem pix",
  "minimo",
  "agenda",
];

export type Amr = { method?: string; timestamp?: number };

export type AuthClaims = { aal?: string; amr?: Amr[]; authTime?: number };

export type PayoutActor = { id: string; email: string };

export type ReceivableView = {
  cents: number;
  creditDate: string;
  description: string;
};

export type TransferClient = {
  balanceCents(): Promise<number>;
  receivables(today: string): Promise<ReceivableView[]>;
  findTransfer(externalReference: string): Promise<TransferResult | null>;
  createTransfer(input: TransferRequest): Promise<TransferResult>;
  readTransfer(id: string): Promise<TransferResult | null>;
  listWebhooks(): Promise<WebhookView[]>;
  saveWebhook(body: Record<string, unknown>, id?: string): Promise<void>;
};

export type PayoutStore = {
  actor(jwt: string): Promise<PayoutActor | null>;
  verifiedTotp(userId: string): Promise<boolean>;
  isAdmin(userId: string): Promise<boolean>;
  rpc(fn: string, args: Record<string, unknown>): Promise<unknown>;
  ownerEmail(userId: string): Promise<string>;
};

export type PayoutDeps = {
  env: EnvLike;
  store: PayoutStore;
  clientFor(
    apiKey: string,
    refresh?: () => Promise<string>,
  ): TransferClient;
  fetchFn?: typeof fetch;
  nowSec?: number;
  today?: string;
  secretCache?: SecretCache;
};

type Subaccount =
  | { kind: "ok"; client: TransferClient }
  | { kind: "reserve" }
  | { kind: "ambiguous" }
  | { kind: "missing" };

export function recentStrongAuth(
  claims: AuthClaims,
  hasTotp: boolean,
  nowSec: number,
): "ok" | "reauth" | "mfa" {
  const fresh = (method: string) =>
    (claims.amr ?? []).some((item) => {
      const timestamp = Number(item.timestamp);
      return item.method === method &&
        Number.isFinite(timestamp) &&
        timestamp > 0 &&
        timestamp <= nowSec + clockSkewSec &&
        nowSec - timestamp <= reauthWindowSec;
    });
  if (hasTotp) {
    if (claims.aal === "aal2" && fresh("totp")) return "ok";
    return "mfa";
  }
  if (fresh("password") || fresh("otp")) return "ok";
  return "reauth";
}

export function readJwtClaims(jwt: string): AuthClaims & { sub: string } {
  const part = jwt.split(".")[1] ?? "";
  if (!part) return { sub: "" };
  try {
    const json = JSON.parse(decodeBase64Url(part)) as Record<string, unknown>;
    const amr = Array.isArray(json.amr)
      ? json.amr.filter((item) => item && typeof item === "object") as Amr[]
      : [];
    return {
      sub: typeof json.sub === "string" ? json.sub : "",
      aal: typeof json.aal === "string" ? json.aal : "",
      amr,
      // auth_time é o login. iat renova com o access token e não entra.
      authTime: unixSeconds(json.auth_time),
    };
  } catch {
    return { sub: "" };
  }
}

export function publicCode(error: unknown): string {
  const text = error instanceof Error ? error.message : "";
  for (const code of knownErrors) {
    if (text.includes(code)) return code;
  }
  return "erro";
}

export function payoutProvider(env: EnvLike, apiKey: string): PagBankProvider {
  return PagBankProvider.fromEnv(env).withKey(apiKey);
}

/// Cliente de saque. No 401, troca o access token uma vez e repete.
export function payoutClientFor(
  env: EnvLike,
): (apiKey: string, refresh?: () => Promise<string>) => TransferClient {
  return (apiKey, refresh) => {
    const provider = payoutProvider(env, apiKey);
    if (refresh) provider.bindAccessRefresh(refresh);
    return transferClient(provider);
  };
}

export function transferClient(provider: PagBankProvider): TransferClient {
  return {
    // A PagBank não tem API de saldo. Não inventamos um valor sacável.
    balanceCents: () => Promise.reject(new Error("saldo")),
    async receivables(today: string) {
      const [payments, movements] = await Promise.all([
        provider.confirmedReceivables(),
        provider.financialTransactions(),
      ]);
      return mergeReceivables(payments, movements, today);
    },
    findTransfer: (externalReference) => provider.findTransfer(externalReference),
    createTransfer: (input) => provider.createTransfer(input),
    readTransfer: (id) =>
      provider.readTransfer(id).catch((error: unknown) => {
        if (error instanceof Error && error.message.startsWith("PagBank 404")) {
          return null;
        }
        throw error;
      }),
    listWebhooks: () => provider.listWebhooks(),
    saveWebhook: (body, id) => provider.saveWebhook(body, id),
  };
}

/// Uma transferência pendente há mais de 6 horas é consultada na API.
/// O webhook continua sendo o caminho normal. Isto só destrava o que ele não viu.
const stalePendingHours = 6;

export async function ensureTransferWebhook(
  client: Pick<TransferClient, "listWebhooks" | "saveWebhook">,
  env: EnvLike,
): Promise<"ready" | "skipped"> {
  const url = transferWebhookUrl(env);
  const email = webhookEmail(env);
  const token = webhookAuthToken(env);
  if (!url || !email || !token) return "skipped";
  const action = nextWebhookAction(await client.listWebhooks(), url);
  if (action.action === "ready") return "ready";
  try {
    await client.saveWebhook(
      transferWebhookBody(url, email, token),
      action.action === "update" ? action.id : undefined,
    );
  } catch (error) {
    throw scrubSecret(error, token);
  }
  return "ready";
}

export async function secretMatches(
  header: string,
  secret: string,
): Promise<boolean> {
  const encoder = new TextEncoder();
  const [left, right] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(header)),
    crypto.subtle.digest("SHA-256", encoder.encode(secret)),
  ]);
  return sameBytes(new Uint8Array(left), new Uint8Array(right)) &&
    secret.length > 0;
}

export async function handleVenuePayouts(
  req: Request,
  deps: PayoutDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  try {
    const body = await req.json().catch(() => null) as
      | Record<string, unknown>
      | null;
    const action = text(body?.action);
    const venueId = text(body?.venue_id);
    if (!isUuid(venueId)) return json({ error: "valor" }, 400);
    const jwt = bearer(req);
    const actor = await deps.store.actor(jwt);
    if (!actor) return json({ error: "not authenticated" }, 401);
    const claims = readJwtClaims(jwt);
    if (action === "snapshot") {
      return json(await loadSnapshot(deps, actor, claims, venueId));
    }
    const gate = recentStrongAuth(
      claims,
      await deps.store.verifiedTotp(actor.id),
      deps.nowSec ?? Math.floor(Date.now() / 1000),
    );
    if (gate !== "ok") return json({ error: gate }, 401);
    if (action === "save_bank" || action === "save_schedule") {
      return json({ error: "dados_bancarios_recusados" }, 403);
    }
    if (action === "withdraw") {
      if (venuePayoutsForcedOff) {
        return json({ error: "saques_desligados" }, 403);
      }
      const amount = integerOrNull(body?.amount_cents);
      if (amount == null || amount <= 0) return json({ error: "valor" }, 400);
      const result = await sendWithdrawal(deps, {
        venueId,
        actorId: actor.id,
        source: "manual",
        periodKey: "",
        amountCents: amount,
      });
      return json(result.body, result.status);
    }
    return json({ error: "valor" }, 400);
  } catch (error) {
    const code = publicCode(error);
    if (code !== "erro") {
      return json({ error: code }, code === "valor" ? 400 : 403);
    }
    const failure = clientFailure(error, "venue-payouts");
    return json(failure.body, failure.status);
  }
}

export async function handleTransferWebhook(
  req: Request,
  deps: PayoutDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const raw = await req.text();
  const header = req.headers.get("x-authenticity-token");
  const override = (deps.env.get("PAGBANK_WEBHOOK_SECRET") ?? "").trim();
  const platform = override || (deps.env.get("PAGBANK_TOKEN") ?? "").trim();
  const authentic = await pagbankSignatureMatches(header, platform, raw) ||
    await venueSignatureMatches(deps, header, raw);
  if (!authentic) return json({ error: "unauthorized" }, 401);
  let transferId = "";
  try {
    const payload = JSON.parse(raw) as Record<string, unknown>;
    const reference = text(payload.reference_id);
    transferId = text(payload.id);
    if (!reference) return json({ ok: true });
    const venueId = text(await deps.store.rpc("transfer_ref_venue", {
      p_reference: reference,
    }));
    if (!venueId) return json({ ok: true });
    const keys = await subaccount(deps, venueId);
    if (keys.kind !== "ok") return json({ ok: true });
    const transfer = transferId
      ? await keys.client.readTransfer(transferId)
      : await keys.client.findTransfer(reference);
    if (!transfer) return json({ ok: true });
    const applied = await deps.store.rpc("apply_transfer_event", {
      p_external_reference: transfer.externalReference || reference,
      p_transfer_id: transfer.id,
      p_status: transfer.status,
      p_receipt: transfer.receiptUrl,
      p_reason: transfer.failReason.slice(0, 80),
    });
    await deliverNotice(deps, record(applied)?.notice_id);
    return json({ ok: true });
  } catch (error) {
    const failure = clientFailure(error, "pagbank-transfer-webhook");
    try {
      await deps.store.rpc("note_webhook_error", {
        p_source: "pagbank-transfer-webhook",
        p_code: failure.body.error,
        p_provider_ref: transferId,
      });
    } catch (noteError) {
      logCaught("pagbank-transfer-webhook", noteError);
    }
    return json(failure.body, failure.status);
  }
}

export async function handleScheduledWithdrawals(
  req: Request,
  deps: PayoutDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  const header = req.headers.get("x-venue-withdrawals-secret") ?? "";
  // verify_jwt = false. Sem env e sem Vault, qualquer um chamaria esta URL.
  // 503 e nenhum evento: o alerta sai uma vez no cron, não por request.
  const secret = await resolveCronSecret({
    envValue: deps.env.get("VENUE_WITHDRAWALS_SECRET"),
    vaultName: "venue_withdrawals_secret",
    cache: deps.secretCache,
    now: deps.nowSec == null ? undefined : deps.nowSec * 1000,
    readVault: () =>
      deps.store.rpc("cron_vault_secret", {
        p_name: "venue_withdrawals_secret",
      }),
  });
  if (secret === "") {
    return json({ error: "config_ausente" }, 503);
  }
  if (!(await secretMatches(header, secret))) {
    return json({ error: "not authenticated" }, 401);
  }
  try {
    if (venuePayoutsForcedOff) {
      const reconciled = await reconcileStaleWithdrawals(deps);
      return json({ ok: true, created: 0, webhooks: 0, reconciled });
    }
    const webhooks = await syncTransferWebhooks(deps);
    const reconciled = await reconcileStaleWithdrawals(deps);
    const enabled = await deps.store.rpc("venue_payouts_enabled", {});
    if (enabled !== true) {
      return json({ ok: true, created: 0, webhooks, reconciled });
    }
    const due = asRows(await deps.store.rpc("list_due_venue_payouts", {}));
    let created = 0;
    for (const row of due) {
      try {
        const venueId = text(row.venue_id);
        const min = Number(row.min_amount_cents) || 0;
        const keys = await subaccount(deps, venueId);
        if (keys.kind !== "ok") continue;
        const balance = await keys.client.balanceCents();
        // O saldo disponível do PagBank já desconta a transferência em andamento.
        // O cancelamento devolve o valor. Subtrair o pendente local de novo
        // recusaria um saque que ainda cabe nesse saldo.
        const amount = balance;
        if (amount <= 0 || amount < min) continue;
        const result = await sendWithdrawal(deps, {
          venueId,
          actorId: null,
          source: "automatic",
          periodKey: text(row.period_key),
          amountCents: amount,
          balanceCents: balance,
          keys,
        });
        if (result.body.created === true) created += 1;
      } catch (error) {
        logCaught("schedule-venue-withdrawals", error);
      }
    }
    await flushNotices(deps);
    return json({ ok: true, created, webhooks, reconciled });
  } catch (error) {
    const failure = clientFailure(error, "schedule-venue-withdrawals");
    return json(failure.body, failure.status);
  }
}

async function venueSignatureMatches(
  deps: PayoutDeps,
  header: string | null,
  raw: string,
): Promise<boolean> {
  try {
    const payload = JSON.parse(raw) as Record<string, unknown>;
    const reference = text(payload.reference_id);
    if (!reference) return false;
    const venueId = text(await deps.store.rpc("transfer_ref_venue", {
      p_reference: reference,
    }));
    if (!venueId) return false;
    const session = record(await deps.store.rpc("read_venue_pagbank_tokens", {
      p_venue_id: venueId,
    }));
    let access = text(session?.access_token);
    if (!access) {
      access = text(await deps.store.rpc("read_venue_provider_key", {
        p_venue_id: venueId,
      }));
    }
    return await pagbankSignatureMatches(header, access, raw);
  } catch {
    return false;
  }
}

async function syncTransferWebhooks(deps: PayoutDeps): Promise<number> {
  if (!transferWebhookUrl(deps.env) || !webhookEmail(deps.env)) return 0;
  if (!webhookAuthToken(deps.env)) return 0;
  const venues = asRows(await deps.store.rpc("list_venue_subaccounts", {}));
  let ready = 0;
  for (const row of venues) {
    try {
      const keys = await subaccount(deps, text(row.venue_id));
      if (keys.kind !== "ok") continue;
      const result = await ensureTransferWebhook(keys.client, deps.env);
      if (result === "ready") ready += 1;
    } catch (error) {
      logCaught("schedule-venue-withdrawals", error);
    }
  }
  return ready;
}

async function reconcileStaleWithdrawals(deps: PayoutDeps): Promise<number> {
  const rows = asRows(await deps.store.rpc("list_stale_pending_withdrawals", {
    p_hours: stalePendingHours,
  }));
  let updated = 0;
  for (const row of rows) {
    try {
      const keys = await subaccount(deps, text(row.venue_id));
      if (keys.kind !== "ok") continue;
      const transferId = text(row.pagbank_transfer_id);
      const transfer = transferId
        ? await keys.client.readTransfer(transferId)
        : await keys.client.findTransfer(text(row.external_reference));
      if (!transfer) continue;
      const applied = record(await deps.store.rpc("apply_transfer_event", {
        p_external_reference: text(row.external_reference) || transfer.externalReference,
        p_transfer_id: transfer.id,
        p_status: transfer.status,
        p_receipt: transfer.receiptUrl,
        p_reason: transfer.failReason,
      }));
      if (applied?.changed === true) {
        updated += 1;
        await deliverNotice(deps, applied.notice_id);
      }
    } catch (error) {
      logCaught("schedule-venue-withdrawals", error);
    }
  }
  return updated;
}

type SendInput = {
  venueId: string;
  actorId: string | null;
  source: "manual" | "automatic";
  periodKey: string;
  amountCents: number;
  balanceCents?: number;
  keys?: Subaccount;
};

async function sendWithdrawal(
  deps: PayoutDeps,
  input: SendInput,
): Promise<{ status: number; body: Record<string, unknown> }> {
  const keys = input.keys ?? await subaccount(deps, input.venueId);
  if (keys.kind === "reserve") return { status: 403, body: { error: "reserva" } };
  if (keys.kind === "ambiguous") {
    return { status: 409, body: { error: "conta ambigua" } };
  }
  if (keys.kind !== "ok") return { status: 403, body: { error: "sem subconta" } };
  const balance = input.balanceCents ?? await keys.client.balanceCents();
  const claimed = record(await deps.store.rpc("claim_venue_withdrawal", {
    p_venue_id: input.venueId,
    p_actor: input.actorId,
    p_source: input.source,
    p_period_key: input.periodKey,
    p_amount_cents: input.amountCents,
    p_available_cents: balance,
  }));
  const id = text(claimed?.id);
  const cents = Number(claimed?.amount_cents);
  if (!isUuid(id) || !Number.isInteger(cents) || cents <= 0) {
    return { status: 400, body: { error: "valor" } };
  }
  const send = await deps.store.rpc("begin_withdrawal_dispatch", { p_id: id });
  if (send !== true) return { status: 200, body: { ok: true, duplicate: true } };
  try {
    const bank = record(await deps.store.rpc("venue_bank_for_transfer", {
      p_venue_id: input.venueId,
    }));
    if (!bank) throw new Error("sem conta");
    const existing = await keys.client.findTransfer(id);
    const transfer = existing ?? await keys.client.createTransfer(
      requestFromBank(bank, cents, id),
    );
    await deps.store.rpc("attach_venue_transfer", {
      p_id: id,
      p_transfer_id: transfer.id,
      p_status: transfer.status,
      p_receipt: transfer.receiptUrl,
    });
    return {
      status: 200,
      body: {
        ok: true,
        id,
        status: transfer.status,
        created: existing == null,
      },
    };
  } catch (error) {
    const rejected = isPixRejected(error);
    const reason = rejected ? "sem pix" : storedFailure("venue-payouts", error);
    await deps.store.rpc("fail_venue_withdrawal", {
      p_id: id,
      p_reason: reason,
    }).catch(() => undefined);
    if (rejected) return { status: 403, body: { error: "sem pix" } };
    const code = publicCode(error);
    if (code !== "erro") return { status: 403, body: { error: code } };
    return { status: 502, body: { error: "pagbank_unavailable" } };
  }
}

async function loadSnapshot(
  deps: PayoutDeps,
  actor: PayoutActor,
  claims: AuthClaims,
  venueId: string,
): Promise<Record<string, unknown>> {
  const asAdmin = claims.aal === "aal2" && await deps.store.isAdmin(actor.id);
  const snap = record(await deps.store.rpc("venue_payout_snapshot", {
    p_venue_id: venueId,
    p_actor: actor.id,
    p_as_admin: asAdmin,
  })) ?? { enabled: false, can_withdraw: false };
  const paused = (body: Record<string, unknown>) =>
    venuePayoutsForcedOff
      ? { ...body, enabled: false, payouts_paused: true }
      : body;
  if (snap.enabled !== true) return paused(snap);
  const role = text(snap.role);
  if (role !== "owner" && role !== "partner" && role !== "admin") {
    return paused(snap);
  }
  const keys = await subaccount(deps, venueId);
  if (keys.kind !== "ok") {
    return paused({ ...snap, available_cents: 0, receivables: [] });
  }
  const today = deps.today ?? todayInSaoPaulo();
  const [available, receivables] = await Promise.all([
    keys.client.balanceCents(),
    keys.client.receivables(today),
  ]);
  return paused({ ...snap, available_cents: available, receivables });
}

async function subaccount(
  deps: PayoutDeps,
  venueId: string,
): Promise<Subaccount> {
  const wallet = text(await deps.store.rpc("venue_payout_wallet", {
    p_venue_id: venueId,
  }));
  if (isPointsReserve(deps.env, wallet, "")) return { kind: "reserve" };
  // Conta da casa e token têm de ser da mesma conta PagBank. Se não forem,
  // ou se a conferência falhar, o repasse para e alerta. Não escolhe.
  const binding = await readBinding(deps, venueId);
  if (bindingBlocksMoney(binding)) {
    await captureOpsAlert(deps.env, (deps.fetchFn ?? fetch) as OpsFetch, {
      scope: "pagbank-payout",
      code: bindingAlertCode(binding),
    });
    return { kind: "ambiguous" };
  }
  const creds = await venueCredentials(deps, venueId);
  if (!creds.access) return { kind: "missing" };
  if (isPointsReserve(deps.env, wallet, creds.access)) return { kind: "reserve" };
  const refresh = creds.refresh
    ? () => rotateVenueAccess(deps, venueId, creds.refresh)
    : undefined;
  return { kind: "ok", client: deps.clientFor(creds.access, refresh) };
}

async function readBinding(deps: PayoutDeps, venueId: string) {
  try {
    return parseBinding(
      await deps.store.rpc("venue_pagbank_binding", { p_venue_id: venueId }),
    );
  } catch {
    return parseBinding(null);
  }
}

async function venueCredentials(
  deps: PayoutDeps,
  venueId: string,
): Promise<{ access: string; refresh: string }> {
  const session = record(await deps.store.rpc("read_venue_pagbank_tokens", {
    p_venue_id: venueId,
  }));
  let refreshToken = text(session?.refresh_token);
  let accessToken = text(session?.access_token);
  const expiresAt = text(session?.access_expires_at);
  const expiresAtMs = expiresAt ? Date.parse(expiresAt) : null;
  if (accessToken && refreshToken) {
    const fresh = await freshConnectAccess({
      accessToken,
      refreshToken,
      expiresAtMs: Number.isFinite(expiresAtMs) ? expiresAtMs : null,
      nowMs: (deps.nowSec ?? Math.floor(Date.now() / 1000)) * 1000,
      refresh: () => refreshVenueToken(deps, refreshToken),
    });
    accessToken = fresh.accessToken;
    refreshToken = fresh.refreshToken;
    if (fresh.refreshed) {
      await deps.store.rpc("store_venue_pagbank_tokens", {
        p_venue_id: venueId,
        p_access_token: fresh.accessToken,
        p_refresh_token: fresh.refreshToken,
        p_expires_at: fresh.expiresAtMs == null
          ? null
          : new Date(fresh.expiresAtMs).toISOString(),
      });
    }
  }
  if (accessToken) return { access: accessToken, refresh: refreshToken };
  return {
    access: text(await deps.store.rpc("read_venue_provider_key", {
      p_venue_id: venueId,
    })),
    refresh: "",
  };
}

async function rotateVenueAccess(
  deps: PayoutDeps,
  venueId: string,
  refreshToken: string,
): Promise<string> {
  const next = await refreshVenueToken(deps, refreshToken);
  const expiresAt = next.expiresIn > 0
    ? new Date(Date.now() + next.expiresIn * 1000).toISOString()
    : null;
  await deps.store.rpc("store_venue_pagbank_tokens", {
    p_venue_id: venueId,
    p_access_token: next.accessToken,
    p_refresh_token: next.refreshToken || refreshToken,
    p_expires_at: expiresAt,
  });
  return next.accessToken;
}

async function refreshVenueToken(
  deps: PayoutDeps,
  refreshToken: string,
): Promise<{ accessToken: string; refreshToken: string; expiresIn: number }> {
  const clientId = (deps.env.get("PAGBANK_CONNECT_CLIENT_ID") ?? "").trim();
  const clientSecret = (deps.env.get("PAGBANK_CONNECT_CLIENT_SECRET") ?? "")
    .trim();
  return await PagBankProvider.fromEnv(deps.env, 0, deps.fetchFn)
    .refreshConnectToken({
    clientId,
    clientSecret,
    refreshToken,
  });
}

async function deliverNotice(deps: PayoutDeps, notice: unknown): Promise<void> {
  const id = typeof notice === "string" ? notice : text(record(notice)?.id);
  if (!isUuid(id)) return;
  const row = record(await deps.store.rpc("payout_notice", { p_id: id }));
  if (!row || row.sent_at) return;
  const owner = text(row.owner_id);
  const email = owner ? await deps.store.ownerEmail(owner) : "";
  const result = await sendPayoutMail(deps, {
    to: email,
    subject: subjectFor(text(row.kind)),
    text: text(row.body),
  });
  if (result === "sent") {
    await deps.store.rpc("mark_payout_notice_sent", { p_id: id });
  }
}

async function flushNotices(deps: PayoutDeps): Promise<void> {
  const rows = asRows(await deps.store.rpc("unsent_payout_notices", {}));
  for (const row of rows) await deliverNotice(deps, text(row.id));
}

export async function sendPayoutMail(
  deps: { env: EnvLike; fetchFn?: typeof fetch },
  input: { to: string; subject: string; text: string },
): Promise<"sent" | "unconfigured" | "failed"> {
  const key = deps.env.get("RESEND_API_KEY") ?? "";
  const from = deps.env.get("PAYOUT_MAIL_FROM") ?? "";
  if (!key || !from || !input.to.includes("@")) return "unconfigured";
  const fetchFn = deps.fetchFn ?? fetch;
  const response = await fetchFn("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      authorization: `Bearer ${key}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      from,
      to: [input.to],
      subject: input.subject,
      text: input.text,
    }),
  });
  return response.ok ? "sent" : "failed";
}

function subjectFor(kind: string): string {
  if (kind === "withdrawal_done") return "Saque concluído no EscapeMatch";
  if (kind === "withdrawal_failed") return "Saque não concluído no EscapeMatch";
  return "Conta de saque alterada no EscapeMatch";
}

function bearer(req: Request): string {
  const header = req.headers.get("Authorization") ?? "";
  return header.replace(/^Bearer\s+/i, "").trim();
}

function text(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function integerOrNull(value: unknown): number | null {
  if (typeof value === "number" && Number.isInteger(value)) return value;
  return null;
}

function isUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
    .test(value);
}

function record(value: unknown): Record<string, unknown> | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  return value as Record<string, unknown>;
}

function asRows(value: unknown): Record<string, unknown>[] {
  if (!Array.isArray(value)) return [];
  return value.filter((item) => item && typeof item === "object") as Record<
    string,
    unknown
  >[];
}

function unixSeconds(value: unknown): number | undefined {
  const n = Number(value);
  if (!Number.isFinite(n) || n <= 0) return undefined;
  return n;
}

function decodeBase64Url(value: string): string {
  const padded = value.replace(/-/g, "+").replace(/_/g, "/") +
    "=".repeat((4 - (value.length % 4)) % 4);
  return atob(padded);
}

function scrubSecret(error: unknown, secret: string): Error {
  const message = error instanceof Error ? error.message : "erro";
  const clean = secret ? message.split(secret).join("[redacted]") : message;
  return new Error(clean);
}

function sameBytes(left: Uint8Array, right: Uint8Array): boolean {
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let index = 0; index < length; index++) {
    diff |= (left[index] ?? 0) ^ (right[index] ?? 0);
  }
  return diff === 0;
}
