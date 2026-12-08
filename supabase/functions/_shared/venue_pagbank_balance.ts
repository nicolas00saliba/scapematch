// Saldo da casa calculado pelas reservas. Não chama a PagBank.
// O número vem de venue_reservation_balance.

import { bindJson, corsHeadersFor } from "./http.ts";

export const venuePagbankBalanceScope = "venue-pagbank-balance";

type EnvLike = { get(name: string): string | undefined };

export type ReservationMoney = {
  soldCents: number;
  toReleaseCents: number;
  releasedCents: number;
};

export type VenuePagbankBalanceDeps = {
  env: EnvLike;
  userFrom(authHeader: string): Promise<{ id: string } | null>;
  isAdmin(userId: string, authHeader: string): Promise<boolean>;
  ownerOf(venueId: string): Promise<string | null>;
  reservationBalance(venueId: string): Promise<ReservationMoney | null>;
};

/// A função SQL devolve uma linha. Lista ou objeto servem. Centavo
/// fracionário não vira número.
export function reservationMoneyFromRpc(data: unknown): ReservationMoney | null {
  const row = Array.isArray(data) ? data[0] : data;
  if (!row || typeof row !== "object") return null;
  const value = row as Record<string, unknown>;
  const sold = centsOf(value.sold_cents);
  const toRelease = centsOf(value.to_release_cents);
  const released = centsOf(value.released_cents);
  if (sold == null || toRelease == null || released == null) return null;
  return {
    soldCents: sold,
    toReleaseCents: toRelease,
    releasedCents: released,
  };
}

function centsOf(value: unknown): number | null {
  if (typeof value === "number" && Number.isInteger(value)) return value;
  if (typeof value === "string" && /^-?\d+$/.test(value)) {
    const parsed = Number(value);
    if (Number.isSafeInteger(parsed)) return parsed;
  }
  return null;
}

export async function handleVenuePagbankBalance(
  req: Request,
  deps: VenuePagbankBalanceDeps,
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, deps.env) });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    const user = await deps.userFrom(authHeader);
    if (!user) return json({ error: "not authenticated" }, 401);
    const body = await req.json().catch(() => ({})) as { venue_id?: string };
    const venueId = (body.venue_id ?? "").trim();
    if (!venueId) return json({ error: "venue" }, 400);
    const owner = await deps.ownerOf(venueId);
    if (!owner) return json({ error: "venue" }, 404);
    if (owner !== user.id && !await deps.isAdmin(user.id, authHeader)) {
      return json({ error: "forbidden" }, 403);
    }
    const money = await deps.reservationBalance(venueId);
    if (!money) return json({ status: "calculated" });
    return json({
      status: "calculated",
      sold_cents: money.soldCents,
      to_release_cents: money.toReleaseCents,
      released_cents: money.releasedCents,
    });
  } catch (_error) {
    console.error(JSON.stringify({
      scope: venuePagbankBalanceScope,
      code: "internal",
    }));
    return json({ status: "calculated" });
  }
}
