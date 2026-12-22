// Fila de e-mails da indicação. O Resend é o mesmo da reivindicação
// e do aviso de autenticador: RESEND_API_KEY e CLAIM_MAIL_FROM
// (ou PAYOUT_MAIL_FROM).

import { bindJson, type EnvLike } from "./http.ts";
import { sendClaimMail } from "./venue_claim.ts";

export const referralProgramUrl = "https://app.escapematch.com.br/indicar";

/// Mesmo endereço de apps/site/src/data/seo.ts (`emailContato`) e da página /contato.
export const referralContactEmail = "contato@escapematch.com.br";

export const referralMailAttemptLimit = 5;

/// Mesma comparação dos outros crons: o tamanho do header não encurta.
async function secretMatches(header: string, secret: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [left, right] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(header)),
    crypto.subtle.digest("SHA-256", encoder.encode(secret)),
  ]);
  const a = new Uint8Array(left);
  const b = new Uint8Array(right);
  let diff = a.length ^ b.length;
  const length = Math.max(a.length, b.length);
  for (let index = 0; index < length; index++) {
    diff |= (a[index] ?? 0) ^ (b[index] ?? 0);
  }
  return diff === 0 && secret.length > 0;
}

export type ReferralMailRow = {
  id: string;
  kind: string;
  subject: string;
  body: string;
  to_email: string;
  attempts: number;
};

export type ReferralMailDeps = {
  env: EnvLike;
  fetchFn?: typeof fetch;
  claim(limit: number): Promise<ReferralMailRow[]>;
  finish(id: string, ok: boolean, error: string): Promise<void>;
};

/// Tira documento e chave Pix do texto. Sobra no máximo o final de quatro.
export function publicReferralText(body: string): string {
  const cleaned = body
    .replace(
      /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi,
      (value) => `final ${value.slice(-4)}`,
    )
    .replace(/\d{8,}/g, (value) => `final ${value.slice(-4)}`);
  const trimmed = cleaned.trim();
  const text = trimmed.length > 0
    ? trimmed
    : "Há uma novidade na sua indicação na EscapeMatch.";
  return `${text}\n\nAcompanhe a sua indicação: ${referralProgramUrl}`;
}

/// O corpo mensal nasce em `enqueue_house_referral_monthly`. A linha de
/// saída fica aqui para não exigir migration.
export function referralMailText(kind: string, body: string): string {
  const text = publicReferralText(body);
  if (kind !== "monthly") return text;
  return `${text}\n\nPara parar de receber este resumo mensal, responda este e-mail ou escreva para ${referralContactEmail}.`;
}

export function referralMailSubject(kind: string, subject: string): string {
  const trimmed = subject.trim();
  if (trimmed.length > 0 && !/\d{8,}/.test(trimmed)) return trimmed;
  if (kind === "joined") {
    return "A casa que você indicou entrou na EscapeMatch";
  }
  if (kind === "monthly") return "Resumo da sua indicação na EscapeMatch";
  return "Há uma atualização na indicação da casa";
}

export async function sendQueuedReferralMail(
  deps: ReferralMailDeps,
  limit = 20,
): Promise<{ claimed: number; sent: number; failed: number }> {
  const rows = await deps.claim(limit);
  let sent = 0;
  let failed = 0;
  for (const row of rows) {
    if (
      row.attempts > referralMailAttemptLimit || !row.to_email.includes("@")
    ) {
      await deps.finish(row.id, false, "sem_email");
      failed += 1;
      continue;
    }
    const subject = referralMailSubject(row.kind, row.subject);
    const text = referralMailText(row.kind, row.body);
    let result: "sent" | "unconfigured" | "failed" = "failed";
    try {
      result = await sendClaimMail(
        deps.env,
        deps.fetchFn ?? fetch,
        { to: row.to_email, subject, text },
      );
    } catch (_error) {
      result = "failed";
    }
    if (result === "sent") {
      await deps.finish(row.id, true, "");
      sent += 1;
    } else {
      await deps.finish(row.id, false, result);
      failed += 1;
    }
  }
  return { claimed: rows.length, sent, failed };
}

type MailAdmin = {
  rpc(
    name: string,
    args: Record<string, unknown>,
  ): Promise<{ data: unknown; error: { message: string } | null }>;
};

export async function handleHouseReferralMail(
  req: Request,
  deps: { env: EnvLike; admin?: MailAdmin; fetchFn?: typeof fetch },
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200 });
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const secret = deps.env.get("HOUSE_REFERRAL_MAIL_SECRET") ?? "";
  const header = req.headers.get("x-house-referral-mail-secret") ?? "";
  if (!(await secretMatches(header, secret))) {
    return json({ error: "not authenticated" }, 401);
  }
  if (!deps.admin) return json({ error: "erro" }, 500);
  try {
    const result = await sendQueuedReferralMail({
      env: deps.env,
      fetchFn: deps.fetchFn,
      claim: async (limit) => {
        const response = await deps.admin!.rpc("claim_house_referral_emails", {
          p_limit: limit,
        });
        if (response.error) throw new Error("claim");
        return Array.isArray(response.data)
          ? response.data as ReferralMailRow[]
          : [];
      },
      finish: async (id, ok, error) => {
        const response = await deps.admin!.rpc("finish_house_referral_email", {
          p_id: id,
          p_ok: ok,
          p_error: error,
        });
        if (response.error) throw new Error("finish");
      },
    });
    return json(result);
  } catch (_error) {
    return json({ error: "erro" }, 500);
  }
}
