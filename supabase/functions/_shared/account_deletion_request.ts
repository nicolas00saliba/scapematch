// Pedido de exclusão no site, sem sessão.
//
// Não anonimiza e não tira o login. Só grava o e-mail para a equipe
// concluir depois, pela mesma RPC delete_my_account de quem está logado.
// Essa RPC é que preserva o registro financeiro e fiscal.

import { bindJson, corsHeadersFor, type EnvLike } from "./http.ts";
import { logCaught } from "./pagbank_client_error.ts";

export type DeletionRequestDeps = {
  env: EnvLike;
  /// Grava o e-mail já normalizado. `already` quando já há pedido pendente.
  record: (email: string) => Promise<"created" | "already">;
};

export function normalizeDeletionEmail(raw: string): string | null {
  const email = raw.trim().toLowerCase();
  if (email.length < 3 || email.length > 320) return null;
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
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
  try {
    const body = await req.json();
    if (body !== null && typeof body === "object") {
      const record = body as Record<string, unknown>;
      if (typeof record.email === "string") email = record.email;
      if (typeof record.confirm === "string") confirm = record.confirm;
      if (typeof record.company === "string") company = record.company;
    }
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  if (company.trim() !== "") return json({ error: "recusado" }, 400);
  if (confirm !== "EXCLUIR") return json({ error: "confirmacao_invalida" }, 400);
  const normalized = normalizeDeletionEmail(email);
  if (!normalized) return json({ error: "email_invalido" }, 400);

  try {
    await deps.record(normalized);
  } catch (error) {
    logCaught("request-account-deletion", error);
    return json({ error: "indisponivel" }, 500);
  }
  return json({ ok: true });
}
