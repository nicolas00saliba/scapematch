import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleDeleteAccount } from "../_shared/account_deletion.ts";

if (import.meta.main) {
  Deno.serve((req) =>
    handleDeleteAccount(req, {
      env: Deno.env,
      anonymize: (confirm) => anonymize(req, confirm),
      removeAvatars,
      markAvatarsCleaned,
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

/// Lista <uid>/ no bucket avatars e apaga tudo. Confere o que o Storage
/// diz ter apagado; se faltar algo, falha para a chamada ser repetida.
async function removeAvatars(userId: string): Promise<void> {
  const admin = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );
  const bucket = admin.storage.from("avatars");
  for (let round = 0; round < 20; round++) {
    const { data, error } = await bucket.list(userId, { limit: 100 });
    if (error) throw new Error(`avatars list: ${error.message}`);
    const paths = (data ?? [])
      .filter((file) => file.id !== null)
      .map((file) => `${userId}/${file.name}`);
    if (paths.length === 0) return;
    const removed = await bucket.remove(paths);
    if (removed.error) throw new Error(`avatars remove: ${removed.error.message}`);
    if ((removed.data ?? []).length < paths.length) {
      throw new Error("avatars remove: nem todos os arquivos saíram");
    }
  }
  throw new Error("avatars remove: pasta não esvaziou");
}

/// Tira a pasta da fila de limpeza (fase 2). Antes da migration da fase 2
/// a RPC não existe; o erro só é registrado pelo chamador.
async function markAvatarsCleaned(userId: string): Promise<void> {
  const admin = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );
  const { error } = await admin.rpc("avatar_cleanup_done", {
    p_user_id: userId,
  });
  if (error) throw new Error(`avatar_cleanup_done: ${error.message}`);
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
