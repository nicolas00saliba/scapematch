import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import {
  deletionConfirmOrigin,
  deletionConfirmUrl,
  deletionTeamMailbox,
  deletionToken,
  deletionTokenTtlMs,
  handleDeletionRequest,
  hashDeletionToken,
} from "../_shared/account_deletion_request.ts";
import { sendClaimMail } from "../_shared/venue_claim.ts";

if (import.meta.main) {
  Deno.serve((req) =>
    handleDeletionRequest(req, {
      env: Deno.env,
      record: () => Promise.reject(new Error("issue obrigatorio")),
      rateOf: (input) => countRecent(input.email, input.ip),
      issue: (input) => issueLink(input.email, input.ip),
      sendLink: (input) =>
        sendClaimMail(Deno.env, fetch, {
          to: input.email,
          subject: "Confirme a exclusão da conta no EscapeMatch",
          text: [
            "Alguém pediu a exclusão da conta EscapeMatch deste e-mail.",
            "Se foi você, abra o link nas próximas 24 horas. Ele só funciona uma vez.",
            "Se não foi você, ignore esta mensagem. A conta não muda.",
            "",
            input.url,
          ].join("\n"),
        }),
      consume: consumeToken,
      notifyTeam: (email) =>
        sendClaimMail(Deno.env, fetch, {
          to: deletionTeamMailbox,
          subject: "Pedido de exclusão confirmado no EscapeMatch",
          text: [
            "O link de exclusão foi confirmado.",
            `E-mail: ${email}`,
            "A conta ainda não foi anonimizada.",
            "Confira sessão, pagamento, estorno e casa ativa antes de concluir.",
          ].join("\n"),
        }),
    })
  );
}

function admin() {
  return createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );
}

async function countRecent(email: string, ip: string): Promise<{
  email: number;
  ip: number;
}> {
  const since = new Date(Date.now() - 60 * 60 * 1000).toISOString();
  const ipHash = await hashDeletionToken(ip || "unknown");
  const [byEmail, byIp] = await Promise.all([
    countWhere("email", email, since),
    countWhere("ip_hash", ipHash, since),
  ]);
  return { email: byEmail, ip: byIp };
}

async function countWhere(
  column: "email" | "ip_hash",
  value: string,
  since: string,
): Promise<number> {
  const { count, error } = await admin()
    .from("account_deletion_requests")
    .select("id", { count: "exact", head: true })
    .eq(column, value)
    .gte("created_at", since);
  if (error) throw new Error(error.message);
  return count ?? 0;
}

async function issueLink(email: string, ip: string): Promise<{ url: string }> {
  const token = deletionToken();
  const tokenHash = await hashDeletionToken(token);
  const ipHash = await hashDeletionToken(ip || "unknown");
  const { error } = await admin().from("account_deletion_requests").insert({
    email,
    status: "pending",
    token_hash: tokenHash,
    expires_at: new Date(Date.now() + deletionTokenTtlMs).toISOString(),
    ip_hash: ipHash,
  });
  if (error) throw new Error(error.message);
  const origin = Deno.env.get("DELETION_CONFIRM_ORIGIN") ?? deletionConfirmOrigin;
  return { url: deletionConfirmUrl(origin, token) };
}

async function consumeToken(token: string): Promise<
  | {
    email: string;
    finish: () => Promise<void>;
    rollback: () => Promise<void>;
  }
  | null
> {
  const tokenHash = await hashDeletionToken(token);
  const now = new Date().toISOString();
  const { data, error } = await admin()
    .from("account_deletion_requests")
    .update({ status: "confirming", token_hash: null })
    .eq("token_hash", tokenHash)
    .eq("status", "pending")
    .gt("expires_at", now)
    .select("id, email")
    .maybeSingle();
  if (error) throw new Error(error.message);
  if (!data || typeof data.email !== "string" || typeof data.id !== "string") {
    return null;
  }
  const id = data.id;
  const email = data.email;
  return {
    email,
    finish: async () => {
      const done = await admin()
        .from("account_deletion_requests")
        .update({
          status: "confirmed",
          confirmed_at: new Date().toISOString(),
        })
        .eq("id", id)
        .eq("status", "confirming");
      if (done.error) throw new Error(done.error.message);
    },
    rollback: async () => {
      const back = await admin()
        .from("account_deletion_requests")
        .update({ status: "pending", token_hash: tokenHash })
        .eq("id", id)
        .eq("status", "confirming");
      if (back.error) throw new Error(back.error.message);
    },
  };
}
