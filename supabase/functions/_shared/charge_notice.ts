// Aplica o status que o webhook ou a consulta periódica viram no PagBank.

import { logCaught, providerStatus } from "./pagbank_client_error.ts";
import { PagBankProvider } from "./pagbank_provider.ts";
import { releasePaidIfClosed } from "./custody_release.ts";
import { bandConfirmed } from "./group_band.ts";
import {
  cancelInvoicesForCharge,
  issuePaidInvoices,
} from "./issue_invoices.ts";
import {
  confirmedChargeStatus,
  movesMoney,
  paymentRefForRead,
  requestedChargeStatus,
} from "./charge_patch.ts";
import { applyPaymentTransition } from "./ledger.ts";
import { rememberSplitId } from "./custody_release.ts";
import { syncPayerDocument } from "./payer_document.ts";
import { settlePaidChargeReserve } from "./points_reserve.ts";

// deno-lint-ignore no-explicit-any
type Admin = any;

type EnvLike = { get(name: string): string | undefined };

export type NoticeCharge = {
  id: string;
  group_id: string;
  user_id: string;
  venue_id: string;
  amount_cents: number;
  commission_bps: number;
  status: string;
  billing_type: string;
  provider_ref: string | null;
  provider_split_id?: string | null;
  custody_released_at?: string | null;
  refund_requested_at?: string | null;
};

/// null = o status não move a cobrança.
export async function applyPagBankNotice(input: {
  admin: Admin;
  env: EnvLike;
  pagbank: PagBankProvider;
  charge: NoticeCharge;
  paymentStatus: string;
}): Promise<string | null> {
  const requested = requestedChargeStatus("", input.paymentStatus);
  if (!requested) return null;

  let next = requested;
  let remoteSplit = "";
  const confirmRemote = movesMoney(requested) || requested === "cancelled" ||
    requested === "failed";
  if (confirmRemote) {
    const providerRef = paymentRefForRead(input.charge.provider_ref, "");
    if (!providerRef) throw new Error("ledger_write_failed");
    const remote = await input.pagbank.getPayment(providerRef);
    remoteSplit = remote.splitId;
    const confirmed = confirmedChargeStatus(remote.status);
    if (!confirmed) throw new Error("ledger_write_failed");
    next = confirmed;
  }

  const credit = next === "paid" &&
    await groupIsClosed(input.admin, input.charge.group_id);
  if (next === "paid") {
    await syncPayerDocument(input.admin, input.pagbank, {
      id: input.charge.id,
      user_id: input.charge.user_id,
      billing_type: input.charge.billing_type,
      provider_ref: input.charge.provider_ref,
    });
  }
  const result = await applyPaymentTransition(
    input.admin,
    input.charge.id,
    next,
    credit,
  );
  const status = result.status;
  const sandbox = input.pagbank.sandbox;
  const pagbank = sandbox ? undefined : input.pagbank;
  if (status === "paid") {
    const live = pagbank ?? input.pagbank;
    if (remoteSplit && remoteSplit !== (input.charge.provider_split_id ?? "")) {
      input.charge.provider_split_id = remoteSplit;
      await rememberSplitId(input.admin, input.charge.id, remoteSplit);
    }
    await releasePaidIfClosed({
      admin: input.admin,
      pagbank: live,
      charge: input.charge,
      groupClosed: credit,
    }).catch((error) => {
      logCaught("custody_release_failed", error);
    });
    await settlePaidChargeReserve(input.admin, input.env, input.charge.id)
      .catch((error) => {
        logCaught("pagbank-webhook", error);
      });
    await issuePaidInvoices(input.admin, input.charge, { sandbox, pagbank })
      .catch((error) => {
        logCaught("pagbank-webhook", error);
      });
  }
  if (status === "refunded") {
    await cancelInvoicesForCharge(input.admin, input.charge.id, {
      sandbox,
      pagbank,
    }).catch((error) => {
      logCaught("pagbank-webhook", error);
    });
  }
  return status;
}

/// A linha solta (apagada) não aparece. O webhook então responde ok
/// sem criar outra cobrança. A linha que ainda tem provider_ref segue
/// applyPagBankNotice, mesmo que o membro já esteja released.
export async function loadNoticeCharge(
  admin: Admin,
  refs: string[],
): Promise<NoticeCharge | null> {
  for (const ref of refs) {
    const { data } = await admin
      .from("payment_charges")
      .select(
        "id, group_id, user_id, venue_id, amount_cents, commission_bps, status, billing_type, provider_ref, provider_split_id, custody_released_at, refund_requested_at",
      )
      .eq("provider_ref", ref)
      .maybeSingle();
    if (data) return data as NoticeCharge;
  }
  return null;
}

/// Ordem de busca: id do pedido (ORDE_), depois o id de cada charge.
export function pagbankNoticeRefs(payload: {
  id?: string;
  charges?: { id?: string; status?: string }[];
}): string[] {
  const ids: string[] = [];
  const push = (value: string | undefined) => {
    const id = (value ?? "").trim();
    if (id && !ids.includes(id)) ids.push(id);
  };
  if ((payload.id ?? "").startsWith("ORDE_")) push(payload.id);
  for (const charge of payload.charges ?? []) push(charge?.id);
  push(payload.id);
  return ids;
}

function pixPastExpiration(
  charge: NoticeCharge,
  remote: { status: string; expiresAt?: string },
  now: number,
): boolean {
  if ((charge.billing_type ?? "").toUpperCase() !== "PIX") return false;
  const status = remote.status.toUpperCase();
  if (status !== "PENDING" && status !== "WAITING") return false;
  const raw = (remote.expiresAt ?? "").trim();
  if (!raw) return false;
  const at = Date.parse(raw);
  return Number.isFinite(at) && at <= now;
}

const pendingChargePageSize = 20;
const pendingChargeMaxPages = 5;

/// Pix e pedidos ainda pendentes. O webhook é o caminho normal.
/// Isto cobre o aviso que não chegou. Páginas de 20, da mais antiga,
/// pelo par (created_at, id). Offset em status=pending pula a cobrança
/// que entra no lugar de outra que saiu de pendente durante a rodada.
export async function pollPendingPagBankCharges(
  admin: Admin,
  pagbank: PagBankProvider,
  env: EnvLike,
): Promise<number> {
  if (typeof admin?.from !== "function") return 0;
  let applied = 0;
  let cursor: { createdAt: string; id: string } | null = null;
  for (let page = 0; page < pendingChargeMaxPages; page++) {
    let query = admin
      .from("payment_charges")
      .select(
        "id, group_id, user_id, venue_id, amount_cents, commission_bps, status, billing_type, provider_ref, provider_split_id, custody_released_at, refund_requested_at, created_at",
      )
      .eq("status", "pending")
      .not("provider_ref", "is", null)
      .order("created_at", { ascending: true })
      .order("id", { ascending: true })
      .limit(pendingChargePageSize);
    if (cursor) query = query.or(pendingCursorFilter(cursor));
    const { data, error } = await query;
    if (error || !Array.isArray(data) || data.length === 0) break;
    for (const row of data) {
      const charge = row as NoticeCharge;
      const ref = (charge.provider_ref ?? "").trim();
      if (!ref) continue;
      if (!ref.startsWith("ORDE_") && !ref.startsWith("CHAR_")) {
        console.error(JSON.stringify({
          scope: "pending_charge_poll",
          code: "ref_invalida",
          prefix: ref.slice(0, 4),
        }));
        continue;
      }
      try {
        const remote = await pagbank.getPayment(ref);
        if (pixPastExpiration(charge, remote, Date.now())) {
          const expired = await applyPaymentTransition(
            admin,
            charge.id,
            "cancelled",
            false,
          );
          if (expired.status !== charge.status) applied += 1;
          continue;
        }
        const before = charge.status;
        const status = await applyPagBankNotice({
          admin,
          env,
          pagbank,
          charge,
          paymentStatus: remote.status,
        });
        if (status && status !== before) applied += 1;
      } catch (error) {
        if (providerStatus(error) === 404) continue;
        logCaught("pending_charge_poll", error);
      }
    }
    if (data.length < pendingChargePageSize) break;
    const last = data[data.length - 1] as { created_at?: unknown; id?: unknown };
    const createdAt = typeof last?.created_at === "string" ? last.created_at : "";
    const id = typeof last?.id === "string" ? last.id : "";
    if (createdAt === "" || id === "") break;
    cursor = { createdAt, id };
    if (page === pendingChargeMaxPages - 1) {
      console.error(JSON.stringify({
        scope: "pending_charge_poll",
        code: "pagina_cheia",
      }));
    }
  }
  return applied;
}

function pendingCursorFilter(cursor: { createdAt: string; id: string }): string {
  const createdAt = postgrestLiteral(cursor.createdAt);
  const id = postgrestLiteral(cursor.id);
  return `created_at.gt.${createdAt},and(created_at.eq.${createdAt},id.gt.${id})`;
}

function postgrestLiteral(value: string): string {
  if (/^[A-Za-z0-9_-]+$/.test(value)) return value;
  return `"${value.replaceAll("\\", "\\\\").replaceAll('"', '\\"')}"`;
}

async function groupIsClosed(admin: Admin, groupId: string): Promise<boolean> {
  const { data: group } = await admin
    .from("groups")
    .select(
      "cancelled_at, confirmed_at, closed_at, closes_at, total_spots, minimum_spots",
    )
    .eq("id", groupId)
    .maybeSingle();
  if (!group) return false;
  const { count } = await admin
    .from("group_members")
    .select("id", { count: "exact", head: true })
    .eq("group_id", groupId)
    .neq("attendance", "cancelled");
  return bandConfirmed(group, count ?? 0);
}
