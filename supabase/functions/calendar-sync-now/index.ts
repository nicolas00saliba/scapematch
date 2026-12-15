import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleCalendarSyncNow } from "../_shared/calendar_sync.ts";

if (import.meta.main) {
  Deno.serve((req) => {
    const url = Deno.env.get("SUPABASE_URL") ?? "";
    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "");
    const user = createClient(url, Deno.env.get("SUPABASE_ANON_KEY") ?? "", {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    });
    return handleCalendarSyncNow(req, { env: Deno.env, admin, user });
  });
}
