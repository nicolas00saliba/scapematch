/// Descreve, sem dados sensíveis, um aviso da PagBank recusado por assinatura.
///
/// A PagBank manda para a mesma URL dois formatos:
/// - o JSON do pedido (API de Pedidos), assinado com `x-authenticity-token`;
/// - o formato antigo de pós-transação (disponibilização de saldo,
///   chargebacks e cancelamentos): `notificationCode=...&notificationType=...`,
///   com Content-Length 85 no exemplo da documentação.
///   https://developer.pagbank.com.br/reference/webhooks
///
/// O registro leva só o id da notificação ou do pedido, o formato, o tipo,
/// o ambiente quando aparece nos links do corpo e o motivo da recusa.
/// Nunca leva o token, a assinatura recebida, o corpo completo nem dados
/// pessoais (nome, e-mail, CPF, cartão).

export type RejectReason =
  | "missing_signature_header"
  | "signature_mismatch"
  | "secret_missing"
  | "secret_too_short";

export type NoticeFormat =
  | "order_json"
  | "legacy_notification"
  | "empty"
  | "unknown";

export type NoticeEnvironment = "sandbox" | "production" | "unknown";

export type WebhookRejectLog = {
  scope: "pagbank-webhook";
  event: "signature_rejected";
  reason: RejectReason;
  notice_format: NoticeFormat;
  notice_id: string | null;
  notice_type: string | null;
  notice_environment: NoticeEnvironment;
  body_bytes: number;
  content_type: string | null;
  product_origin: string | null;
  signature_header_length: number;
};

/// Ids da PagBank: ORDE_, CHAR_, CHEC_, NTF_ seguidos de hex e hífens.
const providerId = /^(ORDE|CHAR|CHEC|NTF)_[A-Fa-f0-9-]{8,64}$/;

/// notificationCode antigo: 32 hex, ou grupos separados por hífen (39).
const legacyNotificationCode = /^[A-Fa-f0-9-]{16,48}$/;

/// Tipo curto em maiúsculas/minúsculas, sem espaço.
const shortToken = /^[A-Za-z_]{1,40}$/;

const knownContentTypes = new Set([
  "application/json",
  "application/x-www-form-urlencoded",
  "text/plain",
]);

function safeId(value: unknown, pattern: RegExp): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return pattern.test(trimmed) ? trimmed : null;
}

function safeToken(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return shortToken.test(trimmed) ? trimmed : null;
}

function environmentFromText(raw: string): NoticeEnvironment {
  if (/https?:\/\/sandbox\.api\.pagseguro\.com/i.test(raw)) return "sandbox";
  if (/https?:\/\/api\.pagseguro\.com/i.test(raw)) return "production";
  return "unknown";
}

function contentTypeOf(header: string | null): string | null {
  const base = (header ?? "").split(";")[0].trim().toLowerCase();
  if (!base) return null;
  return knownContentTypes.has(base) ? base : "other";
}

function legacyFields(raw: string): URLSearchParams | null {
  if (!/(^|[&\r\n])\s*notificationCode\s*=/i.test(raw)) return null;
  // O exemplo da documentação separa os campos por quebra de linha.
  return new URLSearchParams(raw.replace(/\r?\n/g, "&"));
}

export function describeRejectedNotice(input: {
  raw: string;
  headers: Headers;
  secret: string | undefined;
}): WebhookRejectLog {
  const raw = input.raw;
  const signature = input.headers.get("x-authenticity-token");
  const secret = (input.secret ?? "").trim();

  let reason: RejectReason;
  if (!secret) reason = "secret_missing";
  else if (secret.length < 16) reason = "secret_too_short";
  else if (!signature || !signature.trim()) reason = "missing_signature_header";
  else reason = "signature_mismatch";

  let format: NoticeFormat = raw.trim() ? "unknown" : "empty";
  let noticeId: string | null = null;
  let noticeType: string | null = null;

  const legacy = legacyFields(raw);
  if (legacy) {
    format = "legacy_notification";
    noticeId = safeId(legacy.get("notificationCode"), legacyNotificationCode);
    noticeType = safeToken(legacy.get("notificationType"));
  } else if (raw.trim().startsWith("{")) {
    try {
      const payload = JSON.parse(raw) as Record<string, unknown>;
      if (payload && typeof payload === "object") {
        format = "order_json";
        const charges = Array.isArray(payload.charges)
          ? payload.charges as Record<string, unknown>[]
          : [];
        const orderId = safeId(payload.id, providerId);
        const chargeId = charges
          .map((item) => safeId(item?.id, providerId))
          .find((item) => item !== null) ?? null;
        noticeId = orderId ?? chargeId ??
          safeId(payload.notificationCode, legacyNotificationCode);
        const chargeStatus = charges
          .map((item) => safeToken(item?.status))
          .find((item) => item !== null) ?? null;
        noticeType = chargeStatus ?? safeToken(payload.status);
      }
    } catch {
      format = "unknown";
    }
  }

  return {
    scope: "pagbank-webhook",
    event: "signature_rejected",
    reason,
    notice_format: format,
    notice_id: noticeId,
    notice_type: noticeType,
    notice_environment: environmentFromText(raw),
    body_bytes: new TextEncoder().encode(raw).length,
    content_type: contentTypeOf(input.headers.get("content-type")),
    product_origin: safeToken(input.headers.get("x-product-origin")),
    // Só o tamanho: o valor da assinatura nunca vai para o log.
    signature_header_length: signature ? signature.trim().length : 0,
  };
}
