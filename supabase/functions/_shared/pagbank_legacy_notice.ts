// Aviso no formato antigo da PagBank: `notificationCode` + `notificationType`.
//
// A PagBank manda para a mesma URL do pedido dois formatos. O JSON do pedido
// vem assinado (`x-authenticity-token`). Os eventos pós-transação
// (disponibilização de saldo, devolução, cancelamento e chargeback) chegam
// como formulário, sem assinatura e sem dados da transação:
//   https://developer.pagbank.com.br/reference/webhooks
//   https://developer.pagbank.com.br/v1/docs/api-notificacao-v1
//
// O corpo desse aviso não prova nada. Quem prova é a consulta autenticada
// `GET /v3/transactions/notifications/{notificationCode}`: só a conta dona
// consegue abrir o código. O estado da cobrança nunca sai do corpo nem do
// XML da consulta. Ele sai da API de Pedidos (Bearer), com as transições que
// o webhook em JSON já usa.

import { logCaught, providerStatus } from "./pagbank_client_error.ts";
import { PagBankProvider } from "./pagbank_provider.ts";
import { type LegacyGuard } from "./pagbank_legacy_guard.ts";
import {
  applyPagBankNotice,
  loadNoticeCharge,
  type NoticeCharge,
} from "./charge_notice.ts";

// deno-lint-ignore no-explicit-any
type Admin = any;
type EnvLike = { get(name: string): string | undefined };

export const legacyProductionBase = "https://ws.pagseguro.uol.com.br";
export const legacySandboxBase = "https://ws.sandbox.pagseguro.uol.com.br";

const maxBodyBytes = 1024;
const lookupTimeoutMs = 8000;
/// notificationCode real: 6-12-12-6 em hexadecimal, 39 caracteres com os
/// hífens (ex.: 766B9C-AD4B044B04DA-77742F5FA653-E1AB24). Qualquer outro
/// valor é recusado antes de qualquer consulta à PagBank.
export const legacyNoticeCode =
  /^[0-9A-Fa-f]{6}-[0-9A-Fa-f]{12}-[0-9A-Fa-f]{12}-[0-9A-Fa-f]{6}$/;
const transactionCode = /^[A-Za-z0-9-]{8,64}$/;

export type LegacyNotice = { code: string; type: "transaction" };

/// Só aceita formulário com notificationType=transaction e um código no
/// formato esperado. Os campos podem vir separados por `&` ou por quebra de
/// linha (o exemplo da documentação usa quebra de linha, 85 bytes).
/// Qualquer outro campo (por exemplo `token_api`) é ignorado e nunca usado.
export function parseLegacyNotice(raw: string): LegacyNotice | null {
  if (raw.length === 0 || raw.length > maxBodyBytes) return null;
  if (raw.trimStart().startsWith("{")) return null;
  const fields = new Map<string, string>();
  for (const part of raw.split(/[&\r\n]+/)) {
    const eq = part.indexOf("=");
    if (eq <= 0) continue;
    const key = part.slice(0, eq).trim();
    let value = part.slice(eq + 1).trim();
    try {
      value = decodeURIComponent(value.replace(/\+/g, " "));
    } catch {
      return null;
    }
    if (!fields.has(key)) fields.set(key, value);
  }
  if (fields.get("notificationType") !== "transaction") return null;
  const code = (fields.get("notificationCode") ?? "").trim();
  if (!legacyNoticeCode.test(code)) return null;
  return { code, type: "transaction" };
}

/// 1 aguardando, 2 em análise, 3 paga, 4 disponível, 5 em disputa,
/// 6 devolvida, 7 cancelada, 8 debitado, 9 retenção temporária (chargeback).
export type LegacyStatusKind =
  | "waiting"
  | "paid"
  | "refunded"
  | "canceled"
  | "dispute"
  | "unknown";

export function legacyStatusKind(status: number | null): LegacyStatusKind {
  switch (status) {
    case 1:
    case 2:
      return "waiting";
    case 3:
    case 4:
      return "paid";
    case 6:
    case 8:
      return "refunded";
    case 7:
      return "canceled";
    case 5:
    case 9:
      return "dispute";
    default:
      return "unknown";
  }
}

export type LegacyTransaction = {
  transactionCode: string;
  status: number | null;
  reference: string;
};

function firstTag(xml: string, tag: string): string {
  const match = new RegExp(`<${tag}>([^<]*)</${tag}>`).exec(xml);
  return match ? match[1].trim() : "";
}

/// Lê só code, status e reference do primeiro nível de `<transaction>`.
/// Nada do comprador (nome, e-mail, telefone, endereço) é lido.
export function parseLegacyTransactionXml(
  xml: string,
): LegacyTransaction | null {
  if (!/<transaction[\s>]/.test(xml)) return null;
  const top = xml
    .replace(/<paymentMethod>[\s\S]*?<\/paymentMethod>/g, "")
    .replace(/<items>[\s\S]*?<\/items>/g, "")
    .replace(/<sender>[\s\S]*?<\/sender>/g, "")
    .replace(/<shipping>[\s\S]*?<\/shipping>/g, "");
  const code = firstTag(top, "code");
  if (!transactionCode.test(code)) return null;
  const statusText = firstTag(top, "status");
  const status = /^\d{1,2}$/.test(statusText) ? Number(statusText) : null;
  const reference = firstTag(top, "reference").slice(0, 80);
  return { transactionCode: code, status, reference };
}

export type LegacyLookup =
  | { kind: "ok"; transaction: LegacyTransaction }
  | { kind: "not_found" }
  | { kind: "unauthorized" }
  | { kind: "no_credentials" }
  | { kind: "unavailable" };

/// A credencial da consulta antiga é e-mail da conta + token. O token cai em
/// PAGBANK_TOKEN quando não há um próprio. Nada disso vai para o log.
export function legacyCredentials(
  env: EnvLike,
): { email: string; token: string } | null {
  const email = (env.get("PAGBANK_NOTIFICATION_EMAIL") ?? "").trim();
  const token = (env.get("PAGBANK_NOTIFICATION_TOKEN") ?? "").trim() ||
    (env.get("PAGBANK_TOKEN") ?? "").trim();
  if (!email || !token) return null;
  return { email, token };
}

export function legacyBaseUrl(env: EnvLike): string {
  const mode = (env.get("PAGBANK_ENV") ?? "production").trim().toLowerCase();
  return mode === "sandbox" ? legacySandboxBase : legacyProductionBase;
}

export async function lookupLegacyTransaction(
  env: EnvLike,
  code: string,
  fetchFn: typeof fetch = fetch,
): Promise<LegacyLookup> {
  if (!legacyNoticeCode.test(code)) return { kind: "not_found" };
  const credentials = legacyCredentials(env);
  if (!credentials) return { kind: "no_credentials" };
  const query = new URLSearchParams({
    email: credentials.email,
    token: credentials.token,
  });
  const url = `${
    legacyBaseUrl(env)
  }/v3/transactions/notifications/${code}?${query}`;
  let response: Response;
  try {
    response = await fetchFn(url, {
      method: "GET",
      headers: { Accept: "application/xml" },
      signal: AbortSignal.timeout(lookupTimeoutMs),
    });
  } catch {
    return { kind: "unavailable" };
  }
  let text = "";
  try {
    text = await response.text();
  } catch {
    return { kind: "unavailable" };
  }
  if (response.status === 401 || response.status === 403) {
    return { kind: "unauthorized" };
  }
  if (response.status === 400 || response.status === 404) {
    return { kind: "not_found" };
  }
  if (!response.ok) return { kind: "unavailable" };
  const transaction = parseLegacyTransactionXml(text);
  return transaction ? { kind: "ok", transaction } : { kind: "unavailable" };
}

export type LegacyDeps = {
  env: EnvLike;
  admin: Admin;
  pagbank: PagBankProvider;
  fetchFn?: typeof fetch;
  /// Grava um código curto em payment_webhook_errors (RPC note_webhook_error).
  note: (code: string, providerRef: string) => Promise<void>;
  /// Dedupe e teto das consultas. Sem ele, não há limite (só nos testes).
  guard?: LegacyGuard;
  /// IP de quem chamou, para o teto por IP. Nunca vai para o log.
  ip?: string | null;
  log?: (line: Record<string, unknown>) => void;
};

export type LegacyResult = { status: number; body: Record<string, unknown> };

const retry: LegacyResult = { status: 503, body: { error: "retry" } };
const okBody: LegacyResult = { status: 200, body: { ok: true } };

function defaultLog(line: Record<string, unknown>): void {
  console.warn(JSON.stringify(line));
}

/// Resolve a cobrança local da transação confirmada. Primeiro o CHAR_ (código
/// da transação com o prefixo da API de Pedidos), depois o ORDE_ que a consulta
/// de pedido por charge_id devolve. Se a consulta traz `reference` já no
/// formato ORDE_ ou CHAR_, ele entra na frente.
async function findChargeFor(
  deps: LegacyDeps,
  tx: LegacyTransaction,
): Promise<NoticeCharge | null> {
  const refs: string[] = [];
  if (/^(ORDE|CHAR)_[A-Za-z0-9-]{8,60}$/.test(tx.reference)) {
    refs.push(tx.reference);
  }
  const chargeRef = `CHAR_${tx.transactionCode.toUpperCase()}`;
  refs.push(chargeRef);
  const direct = await loadNoticeCharge(deps.admin, refs);
  if (direct) return direct;
  let viaOrder: string[] = [];
  try {
    viaOrder = await deps.pagbank.orderRefsForCharge(chargeRef);
  } catch (error) {
    if (providerStatus(error) === 404) return null;
    throw error;
  }
  const rest = viaOrder.filter((ref) => !refs.includes(ref));
  return rest.length ? await loadNoticeCharge(deps.admin, rest) : null;
}

export function handleLegacyNotice(
  notice: LegacyNotice,
  deps: LegacyDeps,
): Promise<LegacyResult> {
  const work = () => resolveLegacyNotice(notice, deps);
  if (!deps.guard) return work();
  const log = deps.log ?? defaultLog;
  return deps.guard.run(deps.ip ?? null, notice.code, work, (by) => {
    log({
      scope: "pagbank-webhook",
      event: "legacy_notice",
      notice_id: notice.code,
      result: "rate_limited",
      limited_by: by,
    });
  });
}

async function resolveLegacyNotice(
  notice: LegacyNotice,
  deps: LegacyDeps,
): Promise<LegacyResult> {
  const log = deps.log ?? defaultLog;
  const base = {
    scope: "pagbank-webhook",
    event: "legacy_notice",
    notice_id: notice.code,
  };
  const lookup = await lookupLegacyTransaction(
    deps.env,
    notice.code,
    deps.fetchFn,
  );
  if (lookup.kind !== "ok") {
    log({ ...base, result: `lookup_${lookup.kind}` });
    // 400/404: o código não existe na conta. Quem manda código falso não deve
    // ganhar retentativa, e a PagBank real não manda código que ela não abre.
    return lookup.kind === "not_found" ? okBody : retry;
  }
  const tx = lookup.transaction;
  const kind = legacyStatusKind(tx.status);
  try {
    const charge = await findChargeFor(deps, tx);
    if (!charge) {
      log({ ...base, result: "unmatched", legacy_status: tx.status });
      return okBody;
    }
    const ref = (charge.provider_ref ?? "").trim();
    if (kind === "dispute") {
      // Não há estado de disputa nem de chargeback no banco. Fica registrado
      // para a revisão humana, sem mexer na cobrança.
      await deps.note("legacy_dispute", ref);
      log({
        ...base,
        result: "dispute_noted",
        legacy_status: tx.status,
        charge_id: charge.id,
      });
      return okBody;
    }
    if (kind === "unknown") {
      log({ ...base, result: "status_unknown", legacy_status: tx.status });
      return okBody;
    }
    if (!ref) {
      log({ ...base, result: "charge_without_ref", charge_id: charge.id });
      return okBody;
    }
    // Estado só da API de Pedidos, nunca do XML nem do corpo do aviso.
    const remote = await deps.pagbank.getPayment(ref);
    const applied = await applyPagBankNotice({
      admin: deps.admin,
      env: deps.env,
      pagbank: deps.pagbank,
      charge,
      paymentStatus: remote.status,
    });
    log({
      ...base,
      result: "applied",
      legacy_status: tx.status,
      charge_id: charge.id,
      from: charge.status,
      to: applied,
    });
    return okBody;
  } catch (error) {
    logCaught("pagbank-webhook", error);
    log({ ...base, result: "apply_failed" });
    return retry;
  }
}
