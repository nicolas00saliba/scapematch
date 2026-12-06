// Troca da conta que recebe: desconectar ou iniciar/concluir o Connect.
// O saque aceita senha recente quando não há autenticador. Aqui não: sem
// TOTP verificado a troca para, e com TOTP a sessão tem de ser aal2.
// Desconectar e pedir o link exigem o código fresco (mesma janela do saque)
// e um login primário recente (senha, Google, otp ou magic link). Um TOTP
// novo em sessão roubada sobe para aal2, mas não renova esse login.
// O retorno do PagBank aceita o TOTP que já subiu. O login primário cabe
// na janela da senha (5 min) mais os 10 min do state do Connect.
// iat não prova login: o access token renovado muda o iat.

import { bearerToken } from "./admin_session.ts";
import type { EnvLike } from "./http.ts";
import { sendClaimMail } from "./venue_claim.ts";
import {
  type AuthClaims,
  clockSkewSec,
  readJwtClaims,
  reauthWindowSec,
  recentStrongAuth,
} from "./venue_payouts.ts";

/// O state do Connect expira em 10 minutos (`begin_pagbank_connect`).
const connectStateTtlSec = 600;

export const connectReturnPrimaryWindowSec = reauthWindowSec +
  connectStateTtlSec;

const primaryLoginMethods = new Set(["password", "oauth", "otp", "magiclink"]);

export const ownerMfaMessage =
  "Informe o código do autenticador para trocar a conta PagBank.";

export const ownerMfaEnrollMessage =
  "Cadastre o autenticador antes de trocar a conta PagBank.";

export const ownerMfaUnavailableMessage =
  "Não foi possível confirmar o autenticador. Tente de novo.";

export type OwnerMfaCode = "mfa" | "mfa_enroll";

export type OwnerMfaRefusal = { error: OwnerMfaCode; message: string };

export type OwnerMfaIO = {
  env: EnvLike;
  nowSec?: number;
  fetchFn?: typeof fetch;
  actor(authHeader: string): Promise<{ id: string } | null>;
  /// Linha em `admins`, sem olhar o aal. Admin só vale com aal2 no handler.
  isAdmin(userId: string): Promise<boolean>;
  hasVerifiedTotp(userId: string): Promise<boolean>;
  ownerEmail(userId: string): Promise<string>;
  /// TOTP verificado mais novo. Vazio quando não há. O aviso usa este id.
  verifiedTotpFactorId?(userId: string): Promise<string>;
  /// Fator que já gerou o aviso. Nulo quando este usuário ainda não foi avisado.
  enrollNoticeFactorId?(userId: string): Promise<string | null>;
  /// Grava o fator só depois do envio. Falha de rede não grava, para tentar de novo.
  rememberEnrollNotice?(userId: string, factorId: string): Promise<void>;
};

/// Só os 4 últimos caracteres, e só se forem letras ou dígitos.
/// Conta inteira, hífen ou vazio não entram em e-mail nem em resposta.
export function accountTail(value: unknown): string {
  const raw = typeof value === "string" ? value.trim() : "";
  if (raw.length < 4) return "";
  const tail = raw.slice(-4);
  return /^[A-Za-z0-9]{4}$/.test(tail) ? tail : "";
}

function freshStamp(raw: unknown, nowSec: number, windowSec: number): boolean {
  const timestamp = Number(raw);
  return Number.isFinite(timestamp) &&
    timestamp > 0 &&
    timestamp <= nowSec + clockSkewSec &&
    nowSec - timestamp <= windowSec;
}

/// Login que a pessoa fez, não o segundo fator. `auth_time` vale quando o
/// JWT traz. `iat` fica de fora de propósito.
export function freshPrimaryLogin(
  claims: AuthClaims,
  nowSec: number,
  windowSec: number,
): boolean {
  if (freshStamp(claims.authTime, nowSec, windowSec)) return true;
  return (claims.amr ?? []).some((item) =>
    primaryLoginMethods.has(item.method ?? "") &&
    freshStamp(item.timestamp, nowSec, windowSec)
  );
}

export function ownerAccountChangeAuth(
  claims: AuthClaims,
  hasVerifiedTotp: boolean,
  nowSec: number,
  requireFreshTotp: boolean,
): "ok" | OwnerMfaCode {
  if (!hasVerifiedTotp) return "mfa_enroll";
  const primaryWindow = requireFreshTotp
    ? reauthWindowSec
    : connectReturnPrimaryWindowSec;
  if (!freshPrimaryLogin(claims, nowSec, primaryWindow)) return "mfa";
  if (!requireFreshTotp) return claims.aal === "aal2" ? "ok" : "mfa";
  return recentStrongAuth(claims, true, nowSec) === "ok" ? "ok" : "mfa";
}

export async function requireOwnerMfa(
  deps: OwnerMfaIO,
  input: {
    userId: string;
    authHeader: string;
    nowSec: number;
    requireFreshTotp: boolean;
  },
): Promise<OwnerMfaRefusal | null> {
  let hasTotp = false;
  try {
    hasTotp = await deps.hasVerifiedTotp(input.userId);
  } catch (_error) {
    return { error: "mfa", message: ownerMfaUnavailableMessage };
  }
  const claims = readJwtClaims(bearerToken(input.authHeader));
  const decision = ownerAccountChangeAuth(
    claims,
    hasTotp,
    input.nowSec,
    input.requireFreshTotp,
  );
  if (decision === "ok") return null;
  if (decision === "mfa_enroll") {
    return { error: "mfa_enroll", message: ownerMfaEnrollMessage };
  }
  return { error: "mfa", message: ownerMfaMessage };
}

export function pagbankChangeNotice(input: {
  kind: "disconnected" | "connected";
  account: unknown;
}): { subject: string; text: string } {
  const tail = accountTail(input.account);
  const where = tail ? ` (final ${tail})` : "";
  if (input.kind === "disconnected") {
    return {
      subject: "Conta PagBank desconectada no EscapeMatch",
      text:
        `A conta PagBank da sua casa foi desconectada${where}. Até conectar de novo, as próximas reservas pagas não caem nela. Se não foi você, entre no app Parceiro e confira.`,
    };
  }
  return {
    subject: "Conta PagBank conectada no EscapeMatch",
    text:
      `Uma conta PagBank foi conectada à sua casa${where}. O dinheiro das próximas reservas cai nela. Se não foi você, desconecte no app Parceiro.`,
  };
}

export function totpEnrolledNotice(): { subject: string; text: string } {
  return {
    subject: "Autenticador cadastrado no EscapeMatch",
    text:
      "Um autenticador foi cadastrado na sua conta do EscapeMatch. Ele passa a ser exigido para trocar a conta PagBank que recebe as reservas. Se não foi você, entre no app Parceiro e fale com o suporte.",
  };
}

/// Um aviso por fator verificado. O mesmo id não manda de novo.
export function shouldSendEnrollNotice(
  factorId: string,
  alreadyNotified: string | null,
): boolean {
  return factorId !== "" && factorId !== alreadyNotified;
}

/// TOTP verificado com o `updated_at` mais novo. Sem data, fica o último.
export function newestVerifiedTotpId(
  factors: {
    id?: string;
    factor_type?: string;
    status?: string;
    updated_at?: string;
    created_at?: string;
  }[],
): string {
  const verified = factors.filter((item) =>
    item.factor_type === "totp" &&
    item.status === "verified" &&
    typeof item.id === "string" &&
    item.id !== ""
  );
  verified.sort((left, right) => {
    const a = left.updated_at || left.created_at || "";
    const b = right.updated_at || right.created_at || "";
    return a < b ? -1 : a > b ? 1 : 0;
  });
  return verified.at(-1)?.id ?? "";
}

/// Mesmo Resend da troca de conta. Sem chave, sem remetente ou com a rede
/// fora, o cadastro do fator não desfaz.
export async function notifyTotpEnrolled(
  deps: { env: EnvLike; fetchFn?: typeof fetch },
  to: string,
): Promise<"sent" | "unconfigured" | "failed"> {
  const notice = totpEnrolledNotice();
  try {
    return await sendClaimMail(
      deps.env,
      deps.fetchFn ?? fetch,
      { to, subject: notice.subject, text: notice.text },
    );
  } catch (_error) {
    return "failed";
  }
}

/// Melhor esforço. Sem chave, sem remetente ou com a rede fora, a troca segue.
export async function notifyPagbankAccountChange(
  deps: { env: EnvLike; fetchFn?: typeof fetch },
  input: {
    to: string;
    kind: "disconnected" | "connected";
    account: unknown;
  },
): Promise<"sent" | "unconfigured" | "failed"> {
  const notice = pagbankChangeNotice(input);
  try {
    return await sendClaimMail(
      deps.env,
      deps.fetchFn ?? fetch,
      { to: input.to, subject: notice.subject, text: notice.text },
    );
  } catch (_error) {
    return "failed";
  }
}

export async function safeNotifyOwner(
  deps: OwnerMfaIO,
  ownerId: string | null,
  kind: "disconnected" | "connected",
  account: unknown,
): Promise<void> {
  try {
    if (!ownerId) return;
    const to = await deps.ownerEmail(ownerId);
    await notifyPagbankAccountChange(deps, { to, kind, account });
  } catch (_error) {
    console.warn("pagbank: aviso por e-mail nao enviado");
  }
}

export function nowSec(deps: { nowSec?: number }): number {
  return deps.nowSec ?? Math.floor(Date.now() / 1000);
}

export function actorIsAdmin(
  adminRow: boolean,
  authHeader: string,
): boolean {
  return adminRow && readJwtClaims(bearerToken(authHeader)).aal === "aal2";
}
