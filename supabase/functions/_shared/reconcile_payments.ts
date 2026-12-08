import {
  pagbankOrderOrChargeId,
  providerPaymentGone,
  PagBankProvider,
} from "./pagbank_provider.ts";
import { detachGonePix } from "./detach_gone_pix.ts";
import { lostAttemptCompensation, pixLeaseMs } from "./pix_charge.ts";

/// Cada chamada ao PagBank cabe várias vezes dentro do lease de 2 minutos.
export const reconcilePagBankTimeoutMs = 8_000;

if (reconcilePagBankTimeoutMs * 4 >= pixLeaseMs) {
  throw new Error("timeout do PagBank perto do lease");
}

type CreatingRow = {
  charge_id: string;
  attempt_id: string | null;
  /// Attempt que entrou na x-idempotency-key, antes do claim renovar o fence.
  posted_attempt_id?: string | null;
  billing_type: string;
  external_reference: string;
  provider_ref?: string | null;
};

type OrphanRow = {
  id: string;
  provider_ref: string;
  charge_id: string | null;
  attempt_id: string | null;
  billing_type: string;
  claimed_at: string | null;
};

type Gate = "owned" | "lost" | "error";
type RemoteOutcome = "gone" | "failed" | "lost";

type RemotePayment = {
  id: string;
  status: string;
  billingType: string;
  deleted?: boolean;
};

// deno-lint-ignore no-explicit-any
type Admin = any;

export async function reconcilePayments(
  admin: Admin,
  pagbank: PagBankProvider,
): Promise<{ resolved: number; pending: number }> {
  const { data, error } = await admin.rpc("claim_payment_reconciliation");
  if (error) throw new Error("erro");
  const work = asWork(data);
  let resolved = 0;
  let pending = 0;
  for (const row of work.creating) {
    if (await reconcileCreating(admin, pagbank, row)) resolved += 1;
    else pending += 1;
  }
  for (const row of work.orphans) {
    if (await reconcileOrphan(admin, pagbank, row)) resolved += 1;
    else pending += 1;
  }
  return { resolved, pending };
}

async function reconcileCreating(
  admin: Admin,
  pagbank: PagBankProvider,
  row: CreatingRow,
): Promise<boolean> {
  const paymentId = creatingPaymentId(row);
  let remote: RemotePayment | null = null;
  if (paymentId) {
    try {
      remote = await pagbank.getPayment(paymentId);
    } catch (error) {
      if (!isMissing(error)) return false;
    }
  } else {
    const attemptForKey = attemptForReplay(row);
    if (attemptForKey === null || !row.external_reference) return false;
    try {
      // Mesma chave do POST. A doc devolve o pedido já criado; se a chave
      // nunca foi usada, o POST cria um pedido e o cancelamento abaixo
      // o apaga antes de soltar a vaga.
      remote = await pagbank.replayOrder({
        externalReference: row.external_reference,
        attemptId: attemptForKey,
        billingType: row.billing_type,
      });
    } catch (_error) {
      return false;
    }
  }
  if (!remote || remote.deleted === true || providerPaymentGone(remote)) {
    return await releaseClaim(admin, row);
  }
  const outcome = await releaseRemote(
    pagbank,
    remote.id,
    remote.status,
    remote.billingType || row.billing_type,
    () => confirmCreating(admin, row),
  );
  if (outcome === "lost") return true;
  if (outcome === "failed") {
    const action = lostAttemptCompensation(remote.status);
    await admin.rpc("record_orphan_payment", {
      p_provider_ref: remote.id,
      p_charge_id: row.charge_id,
      p_attempt_id: row.attempt_id,
      p_billing_type: remote.billingType || row.billing_type,
      p_reason: action === "refund" ? "refund_failed" : "cancel_failed",
    });
    return false;
  }
  return await releaseClaim(admin, row);
}

async function reconcileOrphan(
  admin: Admin,
  pagbank: PagBankProvider,
  row: OrphanRow,
): Promise<boolean> {
  if (!row.provider_ref) return false;
  let remote: RemotePayment | null = null;
  try {
    remote = await pagbank.getPayment(row.provider_ref);
  } catch (error) {
    if (!isMissing(error)) return false;
    return await finishOrphan(admin, row, "cancelled");
  }
  if (!remote || remote.id !== row.provider_ref) return false;
  if (remote.deleted === true || providerPaymentGone(remote)) {
    if (
      row.charge_id &&
      (row.billing_type === "PIX" || remote.billingType === "PIX") &&
      remote.status.trim().toUpperCase() !== "REFUNDED"
    ) {
      try {
        await detachGonePix(admin, row.charge_id, row.provider_ref);
      } catch (_error) {
        return false;
      }
    }
    const next = remote.status.trim().toUpperCase() === "REFUNDED"
      ? "refunded"
      : "cancelled";
    return await finishOrphan(admin, row, next);
  }
  const action = lostAttemptCompensation(remote.status);
  if (action === "none") {
    const next = remote.status.trim().toUpperCase() === "REFUNDED"
      ? "refunded"
      : "cancelled";
    return await finishOrphan(admin, row, next);
  }
  const outcome = await releaseRemote(
    pagbank,
    row.provider_ref,
    remote.status,
    remote.billingType || row.billing_type,
    () => confirmOrphan(admin, row),
  );
  if (outcome !== "gone") return false;
  return await finishOrphan(
    admin,
    row,
    action === "refund" ? "refunded" : "cancelled",
  );
}

async function releaseRemote(
  pagbank: PagBankProvider,
  paymentId: string,
  status: string,
  billingType: string,
  confirm: () => Promise<Gate>,
): Promise<RemoteOutcome> {
  const action = lostAttemptCompensation(status);
  if (action === "none") return "gone";
  const gate = await confirm();
  if (gate !== "owned") return gate === "lost" ? "lost" : "failed";
  try {
    if (billingType === "PIX" && action === "cancel") {
      const gone = await pagbank.cancelPaymentConfirmed(paymentId);
      return gone ? "gone" : "failed";
    }
    if (action === "refund") await pagbank.refund(paymentId);
    else await pagbank.cancelAuthorization(paymentId);
    return "gone";
  } catch (_error) {
    return "failed";
  }
}

async function confirmCreating(admin: Admin, row: CreatingRow): Promise<Gate> {
  if (!row.attempt_id) return "lost";
  const { data, error } = await admin.rpc("confirm_reconcile_claim", {
    p_charge_id: row.charge_id,
    p_attempt_id: row.attempt_id,
  });
  if (error) return "error";
  return data === true ? "owned" : "lost";
}

async function confirmOrphan(admin: Admin, row: OrphanRow): Promise<Gate> {
  if (!row.claimed_at) return "lost";
  const { data, error } = await admin.rpc("confirm_orphan_claim", {
    p_id: row.id,
    p_claimed_at: row.claimed_at,
  });
  if (error) return "error";
  return data === true ? "owned" : "lost";
}

/// A transição só vale para este attempt e este provider_ref. Erro ou
/// attempt divergente não marca o órfão. Cobrança de outro pagamento
/// (skipped) pode ser encerrada.
async function finishOrphan(
  admin: Admin,
  row: OrphanRow,
  nextStatus: "cancelled" | "refunded",
): Promise<boolean> {
  if (row.charge_id) {
    const settled = await settleStuckCharge(admin, row, nextStatus);
    if (settled !== "done") return false;
  }
  return await markResolved(admin, row.id);
}

async function settleStuckCharge(
  admin: Admin,
  row: OrphanRow,
  nextStatus: "cancelled" | "refunded",
): Promise<"done" | "blocked"> {
  const { data, error } = await admin.rpc("settle_orphan_charge", {
    p_charge_id: row.charge_id,
    p_attempt_id: row.attempt_id,
    p_provider_ref: row.provider_ref,
    p_next_status: nextStatus,
  });
  if (error) return "blocked";
  const record = data && typeof data === "object"
    ? data as { skipped?: unknown; status?: unknown }
    : {};
  if (record.skipped === true) return "done";
  return String(record.status ?? "") === nextStatus ? "done" : "blocked";
}

async function releaseClaim(admin: Admin, row: CreatingRow): Promise<boolean> {
  const { data, error } = await admin.rpc("release_pix_reservation", {
    p_charge_id: row.charge_id,
    p_attempt_id: row.attempt_id,
  });
  return !error && data === true;
}

async function markResolved(admin: Admin, id: string): Promise<boolean> {
  const { data, error } = await admin.rpc("mark_orphan_resolved", {
    p_id: id,
  });
  return !error && data === true;
}

function asWork(
  data: unknown,
): { creating: CreatingRow[]; orphans: OrphanRow[] } {
  const record = data && typeof data === "object"
    ? data as Record<string, unknown>
    : {};
  return {
    creating: Array.isArray(record.creating)
      ? record.creating as CreatingRow[]
      : [],
    orphans: Array.isArray(record.orphans) ? record.orphans as OrphanRow[] : [],
  };
}

/// O claim de creating não traz provider_ref (a linha ainda está nula).
/// reference_id não consulta pedido. Sem ORDE_ ou CHAR_, a recuperação
/// é o POST com a mesma x-idempotency-key.
function creatingPaymentId(row: CreatingRow): string {
  return pagbankOrderOrChargeId(row.provider_ref ?? "") ||
    pagbankOrderOrChargeId(row.external_reference);
}

/// Pix: a chave inclui o attempt que postou, não o fence novo do claim.
/// Sem posted_attempt_id não há prova: não solta. Cartão: o POST usa só
/// a idempotency_key do cliente.
function attemptForReplay(row: CreatingRow): string | null {
  if (row.billing_type !== "PIX") return "";
  if (typeof row.posted_attempt_id !== "string") return null;
  const posted = row.posted_attempt_id.trim();
  return posted || null;
}

function isMissing(error: unknown): boolean {
  const raw = error instanceof Error ? error.message : "";
  return raw.startsWith("PagBank 404");
}
