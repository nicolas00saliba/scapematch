import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleDeleteAccount } from "../_shared/account_deletion.ts";

if (import.meta.main) {
  Deno.serve((req) =>
    handleDeleteAccount(req, {
      env: Deno.env,
      anonymize: (confirm) => anonymize(req, confirm),
      removeLogin,
    })
  );
}

async function anonymize(
  req: Request,
  confirm: string,
): Promise<{ userId: string }> {
  const header = req.headers.get("Authorization") ?? "";
  const client = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    { global: { headers: { Authorization: header } } },
  );
  const { data, error } = await client.rpc("delete_my_account", {
    p_confirm: confirm,
  });
  if (error) throw new Error(error.message);
  const userId = (data as { user_id?: unknown } | null)?.user_id;
  if (typeof userId !== "string") throw new Error("resposta inesperada");
  return { userId };
}

async function removeLogin(userId: string): Promise<void> {
  const admin = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );
  // true = exclusão suave: o login deixa de existir e as linhas ligadas
  // ao id (pagamentos, extrato) continuam.
  const { error } = await admin.auth.admin.deleteUser(userId, true);
  if (error) throw new Error(error.message);
}
