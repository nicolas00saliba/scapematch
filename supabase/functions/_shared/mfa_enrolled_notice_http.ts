// Aviso de autenticador cadastrado, pelo mesmo Resend da troca de conta.
// O app chama depois que o código confere. Quem falar com o Auth direto não
// passa aqui: o e-mail do Auth cobre esse caminho quando a notificação está
// ligada. O destinatário é o e-mail da sessão. O corpo não escolhe ninguém.

import { bindJson, corsHeadersFor } from "./http.ts";
import { notifyTotpEnrolled, type OwnerMfaIO } from "./pagbank_owner_mfa.ts";

export async function handleMfaEnrolledNotice(
  req: Request,
  deps: OwnerMfaIO,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  try {
    const user = await deps.actor(req.headers.get("Authorization") ?? "");
    if (!user) return json({ error: "not authenticated" }, 401);
    let hasTotp = false;
    try {
      hasTotp = await deps.hasVerifiedTotp(user.id);
    } catch (_error) {
      return json({ sent: false }, 200);
    }
    if (!hasTotp) return json({ sent: false }, 200);
    let to = "";
    try {
      to = await deps.ownerEmail(user.id);
    } catch (_error) {
      return json({ sent: false }, 200);
    }
    const result = await notifyTotpEnrolled(deps, to);
    return json({ sent: result === "sent" }, 200);
  } catch (_error) {
    return json({ sent: false }, 200);
  }
}
