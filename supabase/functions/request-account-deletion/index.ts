import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleDeletionRequest } from "../_shared/account_deletion_request.ts";

if (import.meta.main) {
  Deno.serve((req) =>
    handleDeletionRequest(req, {
      env: Deno.env,
      record,
    })
  );
}

async function record(email: string): Promise<"created" | "already"> {
  const admin = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );
  const since = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  const existing = await admin
    .from("account_deletion_requests")
    .select("id")
    .eq("email", email)
    .eq("status", "pending")
    .gte("created_at", since)
    .limit(1);
  if (existing.error) throw new Error(existing.error.message);
  if ((existing.data ?? []).length > 0) return "already";
  const inserted = await admin
    .from("account_deletion_requests")
    .insert({ email, status: "pending" });
  if (inserted.error) throw new Error(inserted.error.message);
  return "created";
}
