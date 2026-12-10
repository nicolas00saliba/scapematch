// Saldo da casa pelas reservas. O token da PagBank não entra aqui.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { adminWithMfa } from "../_shared/admin_session.ts";
import {
  handleVenuePagbankBalance,
  reservationMoneyFromRpc,
} from "../_shared/venue_pagbank_balance.ts";

if (import.meta.main) {
  Deno.serve((req) => {
    const url = Deno.env.get("SUPABASE_URL") ?? "";
    const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const admin = createClient(url, service);
    const authHeader = req.headers.get("Authorization") ?? "";
    return handleVenuePagbankBalance(req, {
      env: Deno.env,
      userFrom: async (header) => {
        const userClient = createClient(url, anon, {
          global: { headers: { Authorization: header } },
        });
        const { data, error } = await userClient.auth.getUser();
        if (error || !data.user) return null;
        return { id: data.user.id };
      },
      isAdmin: async (userId, header) => {
        const { data } = await admin
          .from("admins")
          .select("user_id")
          .eq("user_id", userId)
          .maybeSingle();
        return adminWithMfa(Boolean(data), header);
      },
      ownerOf: async (venueId) => {
        const { data } = await admin
          .from("venues")
          .select("owner_id")
          .eq("id", venueId)
          .maybeSingle();
        const owner = data?.owner_id;
        return typeof owner === "string" ? owner : null;
      },
      reservationBalance: async (venueId) => {
        const userClient = createClient(url, anon, {
          global: { headers: { Authorization: authHeader } },
        });
        const { data, error } = await userClient.rpc(
          "venue_reservation_balance",
          { p_venue_id: venueId },
        );
        if (error) return null;
        return reservationMoneyFromRpc(data);
      },
    });
  });
}
