import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { PagBankProvider, providerPaymentGone } from "./pagbank_provider.ts";
import { captureAmountCents } from "./pagbank_rules.ts";
import { cancelInvoicesForCharge } from "./issue_invoices.ts";
import { logCaught } from "./pagbank_client_error.ts";
import {
  applyPaymentTransition,
  type ChargeRow,
  reverseLedger,
} from "./ledger.ts";

type Admin = ReturnType<typeof createClient>;

type Charge = ChargeRow & {
  status: string;
  provider_ref: string | null;
  billing_type: string;
  charged_amount_cents?: number | null;
  refund_requested_at?: string | null;
};

function logReleaseFailure(
  groupId: string,
  chargeId: string,
  error: unknown,
): void {
  console.error("release-charges", {
    group_id: groupId,
    charge_id: chargeId,
  });
  logCaught("release-charges", error);
}

/// Estorna o que já foi pago. Pix pendente sai com DELETE. A pré-autorização
/// do cartão sai com refund. O status local só muda depois da API.
/// Falha de um estorno fica no log com group_id e charge_id e a cobrança
/// continua pendente para a próxima rodada.
export async function releaseCancelledCharges(
  admin: Admin,
  pagbank: PagBankProvider,
  groupId: string,
): Promise<string[]> {
  const { data: charges, error } = await admin
    .from("payment_charges")
    .select(
      "id, group_id, user_id, venue_id, amount_cents, charged_amount_cents, commission_bps, status, provider_ref, billing_type, refund_requested_at",
    )
    .eq("group_id", groupId);

  const stillPending: string[] = [];
  if (error) {
    logReleaseFailure(groupId, "", error);
    return stillPending;
  }
  for (const charge of charges ?? []) {
    const row = charge as Charge;
    if (!row.provider_ref) continue;
    if (row.refund_requested_at) {
      stillPending.push(row.id);
      continue;
    }
    if (
      row.status === "refunded" || row.status === "cancelled" ||
      row.status === "failed"
    ) {
      continue;
    }
    try {
      if (row.status === "paid") {
        const remote = await pagbank.getPayment(row.provider_ref);
        if (!providerPaymentGone(remote)) {
          await pagbank.refund(row.provider_ref, captureAmountCents(row));
        }
        await reverseLedger(admin, row);
        await cancelInvoicesForCharge(admin, row.id, {
          sandbox: pagbank.sandbox,
          pagbank,
        });
        continue;
      }
      if (row.billing_type === "PIX") {
        const gone = await pagbank.cancelPaymentConfirmed(row.provider_ref);
        if (!gone) throw new Error("erro");
      } else {
        await pagbank.cancelAuthorization(
          row.provider_ref,
          captureAmountCents(row),
        );
      }
      const cancelled = await applyPaymentTransition(
        admin,
        row.id,
        "cancelled",
        false,
      );
      if (cancelled.status !== "cancelled") {
        stillPending.push(row.id);
        continue;
      }
    } catch (caught) {
      logReleaseFailure(groupId, row.id, caught);
      stillPending.push(row.id);
    }
  }
  return stillPending;
}
