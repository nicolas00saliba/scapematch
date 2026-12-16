// Pedido de exclusão no site, sem sessão.
//
// O formulário não apaga a conta. Ele manda um link ao e-mail digitado.
// O token fica só como hash, vale 24 horas e só pode ser usado uma vez.
// A resposta do pedido é a mesma exista a conta ou não.
// A anonimização continua em delete_my_account, com o JWT de quem entrou.

import { bindJson, corsHeadersFor, type EnvLike } from "./http.ts";
import { logCaught } from "./pagbank_client_error.ts";

export const deletionTokenTtlMs = 24 * 60 * 60 * 1000;
export const deletionEmailHourLimit = 3;
export const deletionIpHourLimit = 10;
export const deletionConfirmOrigin = "https://escapematch.com.br";
export const deletionTeamMailbox = "nicolas.saliba@escapematch.com.br";

export const deletionAck = { ok: true };

export type DeletionRequestDeps = {
  env: EnvLike;
  /// Caminho do teste antigo: grava o e-mail. O servidor real usa [issue].
  record: (email: string) => Promise<"created" | "already">;
  /// Conta pedidos recentes deste e-mail e deste IP.
  rateOf?: (input: { email: string; ip: string }) => Promise<{
    email: number;
    ip: number;
  }>;
  /// Grava o hash do token e devolve o link. Não grava o token.
  issue?: (input: { email: string; ip: string }) => Promise<{ url: string }>;
  sendLink?: (input: { email: string; url: string }) => Promise<
    "sent" | "failed" | "unconfigured"
  >;
  /// Confirma o clique. Devolve o e-mail só se o hash ainda vale.
  consume?: (token: string) => Promise<
    | {
      email: string;
      finish: () => Promise<void>;
      rollback: () => Promise<void>;
    }
    | null
  >;
  notifyTeam?: (email: string) => Promise<"sent" | "failed" | "unconfigured">;
};

export function normalizeDeletionEmail(raw: string): string | null {
  const email = raw.trim().toLowerCase();
  if (email.length < 3 || email.length > 320) return null;
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
}

export function deletionRate(counts: { email: number; ip: number }): "ok" | "limited" {
  if (counts.email >= deletionEmailHourLimit || counts.ip >= deletionIpHourLimit) {
    return "limited";
  }
  return "ok";
}

export function deletionToken(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

export async function hashDeletionToken(token: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(token),
  );
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

export function deletionConfirmUrl(origin: string, token: string): string {
  const base = origin.replace(/\/$/, "");
  return `${base}/excluir-conta/confirmar#${token}`;
}

export function clientIp(req: Request): string {
  const cf = req.headers.get("cf-connecting-ip")?.trim() ?? "";
  if (cf) return cf;
  const forwarded = req.headers.get("x-forwarded-for") ?? "";
  const first = forwarded.split(",")[0]?.trim() ?? "";
  return first;
}

export async function handleDeletionRequest(
  req: Request,
  deps: DeletionRequestDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);

  let email = "";
  let confirm = "";
  let company = "";
  let token = "";
  try {
    const body = await req.json();
    if (body !== null && typeof body === "object") {
      const record = body as Record<string, unknown>;
      if (typeof record.email === "string") email = record.email;
      if (typeof record.confirm === "string") confirm = record.confirm;
      if (typeof record.company === "string") company = record.company;
      if (typeof record.token === "string") token = record.token.trim();
    }
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  if (token) return confirmDeletion(token, deps, json);

  if (company.trim() !== "") return json({ error: "recusado" }, 400);
  if (confirm !== "EXCLUIR") return json({ error: "confirmacao_invalida" }, 400);
  const normalized = normalizeDeletionEmail(email);
  if (!normalized) return json({ error: "email_invalido" }, 400);

  const ip = clientIp(req);
  try {
    if (deps.rateOf) {
      const counts = await deps.rateOf({ email: normalized, ip });
      if (deletionRate(counts) === "limited") {
        return json({ error: "limite" }, 429);
      }
    }
    if (deps.issue) {
      const issued = await deps.issue({ email: normalized, ip });
      const sent = deps.sendLink
        ? await deps.sendLink({ email: normalized, url: issued.url })
        : "unconfigured";
      if (sent !== "sent") return json({ error: "indisponivel" }, 500);
      return json(deletionAck);
    }
    await deps.record(normalized);
  } catch (error) {
    logCaught("request-account-deletion", error);
    return json({ error: "indisponivel" }, 500);
  }
  return json(deletionAck);
}

async function confirmDeletion(
  token: string,
  deps: DeletionRequestDeps,
  json: (body: unknown, status?: number) => Response,
): Promise<Response> {
  if (!deps.consume) return json({ error: "link_invalido" }, 400);
  try {
    const found = await deps.consume(token);
    if (!found) return json({ error: "link_invalido" }, 400);
    const notice = deps.notifyTeam
      ? await deps.notifyTeam(found.email)
      : "unconfigured";
    if (notice === "failed") {
      await found.rollback();
      return json({ error: "indisponivel" }, 500);
    }
    if (notice === "unconfigured") {
      logCaught(
        "request-account-deletion",
        new Error("aviso a equipe sem provedor"),
      );
    }
    await found.finish();
  } catch (error) {
    logCaught("request-account-deletion", error);
    return json({ error: "indisponivel" }, 500);
  }
  return json(deletionAck);
}
