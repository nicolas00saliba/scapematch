// Código de posse da casa. O destino é o contato já gravado no perfil.
// O que a pessoa digitou no cadastro não entra aqui.

export type OfficialContacts = {
  email: string | null;
  phone: string | null;
};

export type ClaimDispatch = {
  status: "otp" | "manual" | "rate" | "already_owner" | "already_claimed" | "not_found";
  channels: Array<"email" | "phone">;
  hint: string;
};

const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function officialContacts(
  venue: Record<string, unknown> | null,
): OfficialContacts {
  const email = text(venue?.official_email).toLowerCase();
  const phone = text(venue?.official_phone).replace(/\D/g, "");
  return {
    email: emailPattern.test(email) ? email : null,
    phone: /^[0-9]{10,13}$/.test(phone) ? phone : null,
  };
}

export function maskEmail(email: string): string {
  const [local, domain] = email.split("@");
  return `${local.slice(0, 1)}***@${domain}`;
}

export function maskPhone(phone: string): string {
  return `final ${phone.slice(-2)}`;
}

/// A resposta HTTP não leva o código, o e-mail inteiro nem o telefone.
export function publicClaimResult(input: {
  status: string;
  email?: string | null;
  phone?: string | null;
}): ClaimDispatch {
  const channels: Array<"email" | "phone"> = [];
  const hints: string[] = [];
  if (input.status === "otp") {
    if (input.email) {
      channels.push("email");
      hints.push(maskEmail(input.email));
    }
    if (input.phone) {
      channels.push("phone");
      hints.push(maskPhone(input.phone));
    }
  }
  return {
    status: normalizeStatus(input.status),
    channels,
    hint: hints.join(" e "),
  };
}

function normalizeStatus(status: string): ClaimDispatch["status"] {
  if (
    status === "otp" ||
    status === "manual" ||
    status === "rate" ||
    status === "already_owner" ||
    status === "already_claimed" ||
    status === "not_found"
  ) {
    return status;
  }
  return "not_found";
}

export type ClaimFiscal = {
  document: string | null;
  phone: string | null;
  postalCode: string | null;
  income: number | null;
  addressNumber: string | null;
};

function digitsOf(value: unknown): string {
  return text(value).replace(/\D/g, "");
}

/// O que o Parceiro digitou na ficha. Só segue o que o banco aceita.
export function claimFiscalFromBody(body: {
  document_number?: unknown;
  phone?: unknown;
  postal_code?: unknown;
  income_value?: unknown;
  address_number?: unknown;
}): ClaimFiscal {
  const document = digitsOf(body.document_number);
  const phone = digitsOf(body.phone);
  const postalCode = digitsOf(body.postal_code);
  const rawIncome = body.income_value;
  const income = typeof rawIncome === "number"
    ? rawIncome
    : typeof rawIncome === "string" && rawIncome.trim() !== ""
    ? Number(rawIncome.trim().replace(",", "."))
    : Number.NaN;
  const addressNumber = typeof body.address_number === "string"
    ? body.address_number.trim()
    : "";
  return {
    document: document.length === 11 || document.length === 14 ? document : null,
    phone: /^[0-9]{10,13}$/.test(phone) ? phone : null,
    postalCode: postalCode.length === 8 ? postalCode : null,
    income: Number.isFinite(income) && income > 0 ? income : null,
    addressNumber: addressNumber === ""
      ? null
      : addressNumber.slice(0, 30),
  };
}

export function claimFiscalRpc(fiscal: ClaimFiscal): {
  p_document: string | null;
  p_phone: string | null;
  p_postal_code: string | null;
  p_income: number | null;
  p_address_number: string | null;
} {
  return {
    p_document: fiscal.document,
    p_phone: fiscal.phone,
    p_postal_code: fiscal.postalCode,
    p_income: fiscal.income,
    p_address_number: fiscal.addressNumber,
  };
}

export function claimMessage(code: string, venueName: string): string {
  return `Código para reivindicar ${venueName} no EscapeMatch: ${code}. Ele vale por 10 minutos.`;
}

export type MailSender = (input: {
  to: string;
  subject: string;
  text: string;
}) => Promise<"sent" | "unconfigured" | "failed">;

export type SmsSender = (input: {
  to: string;
  text: string;
}) => Promise<"sent" | "unconfigured" | "failed">;

export async function deliverClaimCode(
  input: { code: string; venueName: string; email: string | null; phone: string | null },
  senders: { mail: MailSender; sms: SmsSender },
): Promise<"sent" | "unconfigured"> {
  let sent = false;
  let tried = false;
  if (input.email) {
    tried = true;
    const result = await senders.mail({
      to: input.email,
      subject: "Código para reivindicar sua casa no EscapeMatch",
      text: claimMessage(input.code, input.venueName),
    });
    if (result === "sent") sent = true;
  }
  if (input.phone) {
    tried = true;
    const result = await senders.sms({
      to: input.phone,
      text: claimMessage(input.code, input.venueName),
    });
    if (result === "sent") sent = true;
  }
  if (!tried) return "unconfigured";
  return sent ? "sent" : "unconfigured";
}

export async function sendClaimMail(
  env: { get(name: string): string | undefined },
  fetchFn: typeof fetch,
  input: { to: string; subject: string; text: string },
): Promise<"sent" | "unconfigured" | "failed"> {
  const key = env.get("RESEND_API_KEY") ?? "";
  const from = env.get("CLAIM_MAIL_FROM") ?? env.get("PAYOUT_MAIL_FROM") ?? "";
  if (!key || !from || !input.to.includes("@")) return "unconfigured";
  const response = await fetchFn("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      authorization: `Bearer ${key}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      from,
      to: [input.to],
      subject: input.subject,
      text: input.text,
    }),
  });
  return response.ok ? "sent" : "failed";
}

export async function sendClaimSms(
  env: { get(name: string): string | undefined },
  fetchFn: typeof fetch,
  input: { to: string; text: string },
): Promise<"sent" | "unconfigured" | "failed"> {
  const url = env.get("VENUE_CLAIM_SMS_URL") ?? "";
  const token = env.get("VENUE_CLAIM_SMS_TOKEN") ?? "";
  if (!url.startsWith("https://") || !token || !input.to) return "unconfigured";
  const response = await fetchFn(url, {
    method: "POST",
    headers: {
      authorization: `Bearer ${token}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ to: input.to, text: input.text }),
  });
  return response.ok ? "sent" : "failed";
}

function text(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}
