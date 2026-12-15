import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleCalendarFeed } from "../_shared/calendar_sync.ts";

if (import.meta.main) {
  Deno.serve((req) => {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );
    return handleCalendarFeed(req, { admin });
  });
}
