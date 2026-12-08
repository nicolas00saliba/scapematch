/// Referência estável por jogador e grupo. A chave do cliente leva timestamp
/// e muda a cada toque; esta não, então o retry acha a mesma cobrança.
export function pixExternalReference(groupId: string, userId: string): string {
  const group = groupId.trim();
  const user = userId.trim();
  if (!group || !user || /\s/.test(group) || /\s/.test(user)) {
    throw new Error("referência do Pix inválida");
  }
  return `pix:${group}:${user}`;
}

/// RECEIVED e CONFIRMED já foram pagos. O resto do Pix nasce pendente.
export function localChargeStatus(providerStatus: string): "pending" | "paid" {
  const status = providerStatus.trim().toUpperCase();
  if (status === "RECEIVED" || status === "CONFIRMED") return "paid";
  return "pending";
}

export type PixReservationAction =
  | "create"
  | "reuse"
  | "reclaim"
  | "busy"
  | "refuse";

export const pixLeaseMs = 2 * 60 * 1000;

/// Validade que o POST manda em `payment_method.pix.expiration_date`.
/// Curta e fixa: sem `provider_ref` a vaga espera este prazo, mais a margem.
export const pixQrLifetimeMs = 15 * 60 * 1000;

/// Depois do expiration_date o Pix não pode mais ser pago. A margem
/// cobre o atraso do relógio antes de soltar a vaga.
export const pixReleaseMarginMs = 2 * 60 * 1000;

export function pixExpiresAtFrom(nowMs: number): string {
  return new Date(nowMs + pixQrLifetimeMs).toISOString();
}

/// Chave alfanumérica da linha. Não usa attempt_id: o claim renova o fence.
export function pixPostedIdempotencyKey(chargeId: string): string {
  const hex = chargeId.replace(/[^A-Za-z0-9]/g, "");
  return `em${hex}`.slice(0, 200);
}

/// Sem a data gravada, o máximo é a vida do QR a partir de created_at.
/// Sem as duas datas, não há prova de que o Pix venceu: não solta.
export function pixReleaseDue(input: {
  pixExpiresAt: string | null;
  createdAt: string | null;
  nowMs: number;
}): boolean {
  const expires = Date.parse(input.pixExpiresAt ?? "");
  if (Number.isFinite(expires)) {
    return input.nowMs >= expires + pixReleaseMarginMs;
  }
  const created = Date.parse(input.createdAt ?? "");
  if (!Number.isFinite(created)) return false;
  return input.nowMs >= created + pixQrLifetimeMs + pixReleaseMarginMs;
}

/// Sem data, ou com mais de 2 minutos, a reserva pode ser assumida.
export function pixLeaseExpired(
  reservedAt: string | null,
  nowMs: number,
): boolean {
  if (!reservedAt) return true;
  const at = Date.parse(reservedAt);
  if (!Number.isFinite(at)) return true;
  return nowMs - at >= pixLeaseMs;
}

/// Quem inseriu cria o Pix. provider_ref existente não é trocado.
/// Reserva vencida pede busca no PagBank; reserva fresca fica busy.
export function pixReservationAction(input: {
  inserted: boolean;
  providerRef: string | null;
  billingType: string;
  leaseExpired?: boolean;
}): PixReservationAction {
  if (input.billingType !== "PIX") return "refuse";
  if (input.providerRef) return "reuse";
  if (input.inserted) return "create";
  if (input.leaseExpired) return "reclaim";
  return "busy";
}

export type CardSwitchDecision =
  | "proceed"
  | "cancel_pix"
  | "drop_lease"
  | "refuse";

/// Pix pendente com id deve ser cancelado, mas só depois que o cartão
/// for aceito. Pix pago ou reserva fresca sem id recusa.
/// Nunca troca o provider_ref no escuro.
export function cardSwitchDecision(
  input: {
    billingType: string;
    status: string;
    providerRef: string | null;
    leaseExpired?: boolean;
  } | null,
): CardSwitchDecision {
  if (!input) return "proceed";
  if (input.billingType !== "PIX") {
    if (input.providerRef) return "refuse";
    if (input.status === "creating") {
      return input.leaseExpired ? "drop_lease" : "refuse";
    }
    return "proceed";
  }
  if (input.status === "pending" || input.status === "creating") {
    if (input.providerRef) return "cancel_pix";
    if (input.leaseExpired) return "drop_lease";
    return "refuse";
  }
  return "refuse";
}

/// pix_em_aberto só quando o Pix pago (ou ainda vinculado) impede a troca.
/// Reserva de cartão ou lease fresco não usa esse código.
export function cardSwitchBlock(
  input: {
    billingType: string;
    status: string;
    providerRef: string | null;
  } | null,
): "pix_em_aberto" | "pagamento em andamento" {
  if (!input || input.billingType !== "PIX") {
    return "pagamento em andamento";
  }
  if (input.status === "paid" || input.status === "refunded") {
    return "pix_em_aberto";
  }
  if (
    input.providerRef &&
    (input.status === "pending" || input.status === "creating")
  ) {
    return "pix_em_aberto";
  }
  return "pagamento em andamento";
}

/// CONFIRMED e RECEIVED já capturaram. A compensação é estorno.
/// AUTHORIZED ainda é pré-autorização e também sai com refund.
export function lostAttemptCompensation(
  status: string,
): "refund" | "cancel" | "none" {
  const upper = status.trim().toUpperCase();
  if (upper === "CONFIRMED" || upper === "RECEIVED") return "refund";
  if (
    upper === "REFUNDED" || upper === "DELETED" || upper === "CANCELED" ||
    upper === "CANCELLED"
  ) {
    return "none";
  }
  return "cancel";
}

/// 4xx do PagBank: a cobrança não foi criada. Timeout e 5xx ficam no lease.
export function releaseReservationOnError(error: unknown): boolean {
  const raw = error instanceof Error ? error.message : "";
  const match = /^PagBank (\d+)/.exec(raw);
  if (!match) return false;
  const status = Number(match[1]);
  return status >= 400 && status < 500;
}

export type PixExpectation = {
  customer: string;
  valueCents: number;
  walletId: string;
  fixedValue: number;
};

/// Customer, valor, split e status precisam bater antes de reaproveitar.
export function pixMatchesCharge(
  remote: {
    customer?: unknown;
    value?: unknown;
    status?: unknown;
    billingType?: unknown;
    split?: unknown;
    deleted?: unknown;
  },
  expected: PixExpectation,
): boolean {
  if (remote.deleted === true) return false;
  if (remote.billingType !== "PIX") return false;
  if (remote.customer !== expected.customer) return false;
  const cents = Math.round(Number(remote.value) * 100);
  if (!Number.isFinite(cents) || cents !== expected.valueCents) return false;
  const status = String(remote.status ?? "").toUpperCase();
  if (
    !["PENDING", "OVERDUE", "CONFIRMED", "RECEIVED", "AUTHORIZED"].includes(
      status,
    )
  ) {
    return false;
  }
  if (!Array.isArray(remote.split)) return false;
  const house = remote.split.find((item) => {
    if (!item || typeof item !== "object") return false;
    return (item as { walletId?: unknown }).walletId === expected.walletId;
  }) as { fixedValue?: unknown } | undefined;
  if (!house) return false;
  const fixed = Number(house.fixedValue);
  return Number.isFinite(fixed) &&
    Math.abs(fixed - expected.fixedValue) <= 0.001;
}

/// Pix pendente já criado no provedor, ainda sem o copia-e-cola.
/// Cobrança paga não fica presa à busca do QR.
export function pixNeedsQr(charge: {
  status: string;
  billing_type: string;
  provider_ref: string | null;
  qr_code: string | null;
}): boolean {
  return charge.status === "pending" &&
    charge.billing_type === "PIX" &&
    Boolean(charge.provider_ref) &&
    !charge.qr_code;
}
