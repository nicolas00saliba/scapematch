import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import {
  handlePartnerMetricsApi,
  metricsStoreFromSupabase,
} from "../_shared/partner_metrics_api.ts";

if (import.meta.main) {
  Deno.serve((req) => {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );
    return handlePartnerMetricsApi(req, {
      env: Deno.env,
      store: metricsStoreFromSupabase(admin),
    });
  });
}
