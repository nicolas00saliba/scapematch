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

/// Depois do expiration_date o Pix não pode mais ser pago. A margem
/// cobre o atraso do relógio antes de soltar a vaga.
export const pixReleaseMarginMs = 2 * 60 * 1000;

/// O QR vale até 23:59 do dia em São Paulo. A linha grava esse instante.
export function pixExpiresAtFrom(nowMs: number): string {
  const day = new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Sao_Paulo",
  }).format(new Date(nowMs));
  return `${day}T23:59:00-03:00`;
}

function endOfSaoPauloDay(iso: string): number | null {
  const at = Date.parse(iso);
  if (!Number.isFinite(at)) return null;
  const day = new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Sao_Paulo",
  }).format(new Date(at));
  const end = Date.parse(`${day}T23:59:00-03:00`);
  return Number.isFinite(end) ? end : null;
}

/// Chave alfanumérica da linha. A geração sobe no detach e no clear,
/// porque unique(group_id, user_id) reaproveita a mesma linha.
export function pixPostedIdempotencyKey(
  chargeId: string,
  generation = 0,
): string {
  const hex = chargeId.replace(/[^A-Za-z0-9]/g, "");
  const n = Number.isInteger(generation) && generation >= 0 ? generation : 0;
  return `em${hex}g${n}`.slice(0, 200);
}

/// Pix com validade: solta depois de pix_expires_at + margem.
/// Pix sem validade: fim do dia de created_at em São Paulo + margem.
/// Sem as duas datas, não solta. Cartão não espera o prazo do Pix:
/// o chamador já filtrou o lease de 2 minutos.
export function pixReleaseDue(input: {
  pixExpiresAt: string | null;
  createdAt: string | null;
  nowMs: number;
  billingType?: string | null;
}): boolean {
  const billing = (input.billingType ?? "PIX").trim().toUpperCase();
  if (billing !== "PIX") return true;
  const expires = Date.parse(input.pixExpiresAt ?? "");
  if (Number.isFinite(expires)) {
    return input.nowMs >= expires + pixReleaseMarginMs;
  }
  if (!input.createdAt) return false;
  const end = endOfSaoPauloDay(input.createdAt);
  if (end === null) return false;
  return input.nowMs >= end + pixReleaseMarginMs;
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

/// 4xx do PagBank: a cobrança não foi criada. 408 é timeout local
/// (`PagBank 408: timeout`) e 5xx ficam no lease: o POST pode ter criado.
export function releaseReservationOnError(error: unknown): boolean {
  const raw = error instanceof Error ? error.message : "";
  const match = /^PagBank (\d+)/.exec(raw);
  if (!match) return false;
  const status = Number(match[1]);
  if (status === 408) return false;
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
