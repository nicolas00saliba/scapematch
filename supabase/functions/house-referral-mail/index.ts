// O cron manda x-house-referral-mail-secret. Não usa JWT.
// O destinatário sai do claim no banco. A resposta só traz contagens.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { handleHouseReferralMail } from "../_shared/house_referral_mail.ts";

if (import.meta.main) {
  Deno.serve((req) =>
    handleHouseReferralMail(req, {
      env: Deno.env,
      admin: createClient(
        Deno.env.get("SUPABASE_URL") ?? "",
        Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
      ),
    })
  );
}
