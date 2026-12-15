import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleCalendarSync } from "../_shared/calendar_sync.ts";
import { createSecretCache } from "../_shared/cron_secret.ts";

const secretCache = createSecretCache();

if (import.meta.main) {
  Deno.serve((req) => {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );
    return handleCalendarSync(req, { env: Deno.env, admin, secretCache });
  });
}
