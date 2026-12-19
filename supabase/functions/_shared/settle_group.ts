import { logCaught } from "./pagbank_client_error.ts";
import { releaseHeldSplit } from "./custody_release.ts";
import { providerPaymentGone, PagBankProvider } from "./pagbank_provider.ts";
import { issuePaidInvoices } from "./issue_invoices.ts";
import {
  applyPaymentTransition,
  type ChargeRow,
  creditLedger,
} from "./ledger.ts";
import { syncPayerDocument } from "./payer_document.ts";
import {
  bandConfirmed,
  bandMissed,
  bandSettlement,
  joinedAtFromRows,
  minimumReachedOnTime,
} from "./group_band.ts";
import { releaseCancelledCharges } from "./release_charges.ts";
import { captureAmountCents } from "./pagbank_rules.ts";

// deno-lint-ignore no-explicit-any
type Admin = any;

const claimMissing = new Set(["PGRST202", "42883"]);

type GroupRow = {
  id: string;
  created_by?: string;
  venue_id?: string;
  cancelled_at: string | null;
  confirmed_at?: string | null;
  closed_at: string | null;
  closes_at: string | null;
  total_spots: number;
  minimum_spots: number;
};

type ChargeView = ChargeRow & {
  status: string;
  provider_ref: string | null;
  billing_type: string;
  provider_split_id?: string | null;
  custody_released_at?: string | null;
  refund_requested_at?: string | null;
  charged_amount_cents?: number | null;
  buyer_interest_cents?: number | null;
};

/// Admin, criador e dono da casa liquidam ou liberam.
/// Quem só está no grupo liquida quando ele confirma. Não estorna grupo aberto.
export async function maySettle(
  admin: Admin,
  groupId: string,
  userId: string,
  isAdmin: boolean,
): Promise<boolean> {
  if (isAdmin) return true;
  const { data: group } = await admin
    .from("groups")
    .select(
      "created_by, venue_id, cancelled_at, confirmed_at, closed_at, closes_at, total_spots, minimum_spots",
    )
    .eq("id", groupId)
    .maybeSingle();
  if (!group) return false;
  if (group.created_by === userId) return true;
  const { data: venue } = await admin
    .from("venues")
    .select("owner_id")
    .eq("id", group.venue_id)
    .maybeSingle();
  if (venue?.owner_id === userId) return true;
  if (group.cancelled_at) return false;
  const { data: member } = await admin
    .from("group_members")
    .select("attendance")
    .eq("group_id", groupId)
    .eq("user_id", userId)
    .maybeSingle();
  if (!member || member.attendance === "cancelled") return false;
  const filled = await filledSpots(admin, groupId);
  return bandConfirmed(group, filled);
}

export async function settleGroup(
  admin: Admin,
  pagbank: PagBankProvider,
  groupId: string,
): Promise<void> {
  const { data: group } = await admin
    .from("groups")
    .select(
      "id, cancelled_at, confirmed_at, closed_at, closes_at, starts_at, total_spots, minimum_spots",
    )
    .eq("id", groupId)
    .maybeSingle();
  if (!group) return;
  const row = group as GroupRow;
  const filled = await filledSpots(admin, groupId);
  let decision = bandSettlement(row, filled);
  if (
    decision === "release" &&
    !row.cancelled_at &&
    await groupReachedMinimumOnTime(admin, groupId, row)
  ) {
    decision = "capture";
  }
  if (decision === "release") {
    if (bandMissed(row, filled)) {
      await admin
        .from("groups")
        .update({
          cancelled_at: new Date().toISOString(),
          cancel_reason: "O grupo não confirmou a tempo",
        })
        .eq("id", groupId)
        .is("cancelled_at", null)
        .is("confirmed_at", null);
    }
    await releaseCancelledCharges(admin, pagbank, groupId);
    return;
  }
  if (decision === "wait") return;

  // commission_bps é a taxa fotografada na cobrança por create-charge.
  const { data: charges } = await admin
    .from("payment_charges")
    .select(
      "id, group_id, user_id, venue_id, amount_cents, charged_amount_cents, buyer_interest_cents, commission_bps, status, provider_ref, billing_type, provider_split_id, custody_released_at, refund_requested_at",
    )
    .eq("group_id", groupId);

  for (const charge of charges ?? []) {
    const item = charge as ChargeView;
    if (!item.provider_ref || item.refund_requested_at) continue;
    if (item.status === "authorized" && item.billing_type === "CREDIT_CARD") {
      await captureAuthorizedCard(admin, pagbank, item);
      continue;
    }
    if (item.status === "paid") {
      await syncPayerDocument(admin, pagbank, {
        id: item.id,
        user_id: item.user_id,
        billing_type: item.billing_type,
        provider_ref: item.provider_ref,
      });
      await creditLedger(admin, item);
      await issuePaidInvoices(admin, item, {
        sandbox: pagbank.sandbox,
        pagbank: pagbank.sandbox ? undefined : pagbank,
      });
      await releaseHeldSplit(admin, pagbank, item);
    }
  }
}

/// Cancela no banco os grupos cujo prazo venceu sem confirmação.
/// O cron libera as cobranças desses ids em seguida.
export async function expireUnconfirmedGroups(admin: Admin): Promise<string[]> {
  if (typeof admin?.rpc !== "function") return [];
  const { data, error } = await admin.rpc("expire_unconfirmed_groups");
  if (error) {
    if (!claimMissing.has(error.code)) logCaught("settle-charges", error);
    return [];
  }
  if (!Array.isArray(data)) return [];
  return data.filter((id): id is string =>
    typeof id === "string" && id.length > 0
  );
}

/// Cobranças ainda pagas em grupo já cancelado. O cron tenta de novo
/// quando o estorno da rodada anterior falhou.
export async function retryCancelledPaidCharges(
  admin: Admin,
  pagbank: PagBankProvider,
): Promise<void> {
  if (typeof admin?.from !== "function") return;
  const { data, error } = await admin
    .from("payment_charges")
    .select("id, group_id")
    .eq("status", "paid")
    .limit(40);
  if (error) {
    console.error("release-charges", { group_id: "", charge_id: "" });
    logCaught("release-charges", error);
    return;
  }
  if (!Array.isArray(data)) return;
  const seen = new Set<string>();
  for (const row of data) {
    const chargeId = (row as { id?: unknown }).id;
    const groupId = (row as { group_id?: unknown }).group_id;
    if (typeof groupId !== "string" || groupId.length === 0) continue;
    if (seen.has(groupId)) continue;
    seen.add(groupId);
    try {
      const { data: group, error: groupError } = await admin
        .from("groups")
        .select("cancelled_at")
        .eq("id", groupId)
        .maybeSingle();
      if (groupError) {
        console.error("release-charges", {
          group_id: groupId,
          charge_id: typeof chargeId === "string" ? chargeId : "",
        });
        logCaught("release-charges", groupError);
        continue;
      }
      if (!group?.cancelled_at) continue;
      await settleGroup(admin, pagbank, groupId);
    } catch (caught) {
      console.error("release-charges", {
        group_id: groupId,
        charge_id: typeof chargeId === "string" ? chargeId : "",
      });
      logCaught("release-charges", caught);
    }
  }
}

/// Varre autorizações ainda abertas. O cron de reconcile chama isto.
/// Um grupo que falha não impede o próximo.
export async function settleAuthorizedCards(
  admin: Admin,
  pagbank: PagBankProvider,
): Promise<void> {
  if (typeof admin?.from !== "function") return;
  const { data, error } = await admin
    .from("payment_charges")
    .select("group_id")
    .eq("status", "authorized")
    .eq("billing_type", "CREDIT_CARD")
    .limit(40);
  if (error || !Array.isArray(data)) return;
  const ids = new Set<string>();
  for (const row of data) {
    const id = (row as { group_id?: unknown }).group_id;
    if (typeof id === "string" && id.length > 0) ids.add(id);
  }
  for (const id of ids) {
    try {
      await settleGroup(admin, pagbank, id);
    } catch (error) {
      logCaught("settle-charges", error);
    }
  }
}

async function groupReachedMinimumOnTime(
  admin: Admin,
  groupId: string,
  group: GroupRow,
): Promise<boolean> {
  const { data, error } = await admin
    .from("group_members")
    .select("joined_at")
    .eq("group_id", groupId)
    .neq("attendance", "cancelled");
  if (error) return false;
  const joined = joinedAtFromRows(data);
  if (!joined) return false;
  return minimumReachedOnTime(group.closes_at, group.minimum_spots, joined);
}

async function captureAuthorizedCard(
  admin: Admin,
  pagbank: PagBankProvider,
  row: ChargeView,
): Promise<void> {
  if (!row.provider_ref) return;
  const claimed = await claimCardCapture(admin, row.id);
  if (!claimed) return;
  try {
    const remote = await pagbank.getPayment(row.provider_ref);
    if (providerPaymentGone(remote)) {
      await releaseCardCaptureClaim(admin, row.id);
      const transition = await applyPaymentTransition(
        admin,
        row.id,
        goneProviderLocalStatus(remote.status),
        false,
      );
      if (transition.status === "authorized") throw new Error("erro");
      return;
    }
    const already = remote.status === "CONFIRMED" ||
      remote.status === "RECEIVED";
    let paid = already;
    if (!already) {
      const captured = await pagbank.capture(
        row.provider_ref,
        captureAmountCents(row),
      );
      paid = captured.status === "CONFIRMED" || captured.status === "RECEIVED";
    }
    if (!paid) {
      await releaseCardCaptureClaim(admin, row.id);
      return;
    }
    const transition = await applyPaymentTransition(
      admin,
      row.id,
      "paid",
      true,
    );
    if (transition.status !== "paid") return;
    await issuePaidInvoices(admin, row, {
      sandbox: pagbank.sandbox,
      pagbank: pagbank.sandbox ? undefined : pagbank,
    });
    await releaseHeldSplit(admin, pagbank, row);
  } catch (error) {
    await releaseCardCaptureClaim(admin, row.id);
    throw error;
  }
}

/// REFUNDED vira estorno. deleted, CANCELED e CANCELLED viram cancelamento.
/// O membro sai de reserved/paid e fica released pela transição do ledger.
export function goneProviderLocalStatus(
  status: string,
): "refunded" | "cancelled" {
  return status.trim().toUpperCase() === "REFUNDED" ? "refunded" : "cancelled";
}

/// Sem a função no banco, segue em frente: a leitura do status no PagBank
/// evita uma segunda captura na tentativa seguinte.
async function claimCardCapture(
  admin: Admin,
  chargeId: string,
): Promise<boolean> {
  const { data, error } = await admin.rpc("claim_card_capture", {
    p_charge_id: chargeId,
  });
  if (error) {
    const code = typeof error.code === "string" ? error.code : "";
    if (claimMissing.has(code)) return true;
    throw new Error("erro");
  }
  return data === true;
}

async function releaseCardCaptureClaim(
  admin: Admin,
  chargeId: string,
): Promise<void> {
  const { error } = await admin.rpc("release_card_capture_claim", {
    p_charge_id: chargeId,
  });
  if (!error) return;
  const code = typeof error.code === "string" ? error.code : "";
  if (claimMissing.has(code)) return;
  throw new Error("erro");
}

async function filledSpots(admin: Admin, groupId: string): Promise<number> {
  const { count } = await admin
    .from("group_members")
    .select("id", { count: "exact", head: true })
    .eq("group_id", groupId)
    .neq("attendance", "cancelled");
  return count ?? 0;
}
