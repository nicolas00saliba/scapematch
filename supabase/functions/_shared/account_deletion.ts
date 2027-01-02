// Exclusão da própria conta (LGPD, art. 18, VI).
//
// 1) A RPC delete_my_account roda com o JWT de quem chama: confere a
//    confirmação, barra quem tem casa, sessão futura, pagamento em aberto ou
//    estorno pendente, e anonimiza o perfil.
// 2) Apaga as fotos de perfil da pasta <uid>/ no bucket avatars.
// 3) Só depois a função tira o login do Auth (exclusão suave, sem apagar as
//    linhas que a lei manda guardar).
// Se o passo 2 ou 3 falhar, repetir a chamada termina o serviço: a RPC é idempotente.

import { bindJson, corsHeadersFor, type EnvLike } from "./http.ts";
import { logCaught } from "./pagbank_client_error.ts";

export type DeleteAccountDeps = {
  env: EnvLike;
  /// Roda delete_my_account com o JWT do chamador e devolve o id da conta.
  anonymize: (confirm: string) => Promise<{ userId: string }>;
  /// Apaga todas as fotos de <uid>/ no bucket avatars. Falha devolve 500
  /// antes de tirar o login, e repetir a chamada termina o serviço.
  removeAvatars?: (userId: string) => Promise<void>;
  /// Marca a pasta como limpa na fila private.avatar_cleanup_queue (RPC
  /// avatar_cleanup_done, service role). Falha só é registrada: a fila
  /// continua pendente e o script de ops confere de novo.
  markAvatarsCleaned?: (userId: string) => Promise<void>;
  /// Tira o login do Auth (exclusão suave).
  removeLogin: (userId: string) => Promise<void>;
};

const blockerCodes = new Set([
  "owns_venue",
  "upcoming_session",
  "open_payment",
  "pending_refund",
]);

export function blockersFromMessage(message: string): string[] | null {
  const match = /account_blocked: ([a-z_,]+)/.exec(message);
  if (!match) return null;
  return match[1].split(",").filter((code) => blockerCodes.has(code));
}

export async function handleDeleteAccount(
  req: Request,
  deps: DeleteAccountDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const auth = req.headers.get("authorization") ?? "";
  if (!/^Bearer \S+$/i.test(auth)) {
    return json({ error: "not authenticated" }, 401);
  }
  let confirm = "";
  try {
    const body = await req.json();
    if (body !== null && typeof body === "object") {
      const value = (body as Record<string, unknown>).confirm;
      if (typeof value === "string") confirm = value;
    }
  } catch {
    return json({ error: "invalid_json" }, 400);
  }
  if (confirm !== "EXCLUIR") return json({ error: "confirmacao_invalida" }, 400);

  let userId: string;
  try {
    userId = (await deps.anonymize(confirm)).userId;
  } catch (error) {
    const message = error instanceof Error ? error.message : "";
    const blockers = blockersFromMessage(message);
    if (blockers) return json({ error: "account_blocked", blockers }, 409);
    if (/not authenticated|jwt|permission denied/i.test(message)) {
      return json({ error: "not authenticated" }, 401);
    }
    logCaught("delete-account", error);
    return json({ error: "indisponivel" }, 500);
  }
  if (deps.removeAvatars) {
    try {
      await deps.removeAvatars(userId);
    } catch (error) {
      logCaught("delete-account", error);
      return json({ error: "indisponivel" }, 500);
    }
    if (deps.markAvatarsCleaned) {
      try {
        await deps.markAvatarsCleaned(userId);
      } catch (error) {
        logCaught("delete-account", error);
      }
    }
  }
  try {
    await deps.removeLogin(userId);
  } catch (error) {
    logCaught("delete-account", error);
    return json({ error: "indisponivel" }, 500);
  }
  return json({ ok: true });
}
