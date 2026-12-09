import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import { clientFailure, logCaught } from "../_shared/pagbank_client_error.ts";
import {
  PagBankProvider,
  pagbankSignatureMatches,
} from "../_shared/pagbank_provider.ts";
import {
  applyPagBankNotice,
  loadNoticeCharge,
  pagbankNoticeRefs,
} from "../_shared/charge_notice.ts";
import { bindJson } from "../_shared/http.ts";
import { clientIp } from "../_shared/client_ip.ts";
import { legacyGuard } from "../_shared/pagbank_legacy_guard.ts";
import {
  handleLegacyNotice,
  parseLegacyNotice,
} from "../_shared/pagbank_legacy_notice.ts";
import { describeRejectedNotice } from "../_shared/pagbank_webhook_reject_log.ts";

export async function handlePagBankWebhook(req: Request): Promise<Response> {
  // Servidor a servidor: a resposta segue mesmo sem o header de navegador.
  const json = bindJson(req);
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const raw = await req.text();
  // Evento pós-transação no formato antigo: sem assinatura e sem dados. A
  // consulta autenticada à PagBank é que o confirma, não o corpo.
  const legacy = parseLegacyNotice(raw);
  if (legacy) {
    try {
      const result = await handleLegacyNotice(legacy, {
        env: Deno.env,
        admin: createClient(
          Deno.env.get("SUPABASE_URL") ?? "",
          Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
        ),
        pagbank: PagBankProvider.fromEnv(Deno.env, 15000),
        note: noteWebhookError,
        guard: legacyGuard,
        ip: clientIp(req),
      });
      return json(result.body, result.status);
    } catch (error) {
      logCaught("pagbank-webhook", error);
      return json({ error: "retry" }, 503);
    }
  }
  const override = (Deno.env.get("PAGBANK_WEBHOOK_SECRET") ?? "").trim();
  const expected = override || (Deno.env.get("PAGBANK_TOKEN") ?? "").trim();
  const header = req.headers.get("x-authenticity-token");
  if (!await pagbankSignatureMatches(header, expected, raw)) {
    logSignatureRejected(raw, req.headers, expected);
    return json({ error: "unauthorized" }, 401);
  }

  let paymentId = "";
  try {
    const payload = JSON.parse(raw) as {
      id?: string;
      status?: string;
      charges?: { id?: string; status?: string }[];
    };
    const refs = pagbankNoticeRefs(payload);
    if (refs.length === 0) return json({ ok: true });
    const notice = payload.charges?.find((item) => item?.id);
    const paymentStatus = notice?.status ?? payload.status ?? "";

    const admin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );
    const charge = await loadNoticeCharge(admin, refs);
    if (!charge) return json({ ok: true });
    paymentId = (charge.provider_ref ?? "").trim();

    const pagbank = PagBankProvider.fromEnv(Deno.env);
    await applyPagBankNotice({
      admin,
      env: Deno.env,
      pagbank,
      charge,
      paymentStatus,
    });
    return json({ ok: true });
  } catch (error) {
    const failure = clientFailure(error, "pagbank-webhook");
    await noteWebhookError(failure.body.error, paymentId);
    return json(failure.body, failure.status);
  }
}

if (import.meta.main) {
  Deno.serve(handlePagBankWebhook);
}

/// Registra no log da função por que a assinatura foi recusada, sem o token,
/// sem a assinatura, sem o corpo completo e sem dados pessoais.
function logSignatureRejected(
  raw: string,
  headers: Headers,
  secret: string,
): void {
  try {
    console.warn(JSON.stringify(
      describeRejectedNotice({ raw, headers, secret }),
    ));
  } catch {
    console.warn(JSON.stringify({
      scope: "pagbank-webhook",
      event: "signature_rejected",
      reason: "log_failed",
    }));
  }
}

async function noteWebhookError(
  code: string,
  providerRef: string,
): Promise<void> {
  try {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );
    const { error } = await admin.rpc("note_webhook_error", {
      p_source: "pagbank-webhook",
      p_code: code,
      p_provider_ref: providerRef,
    });
    if (error) logCaught("pagbank-webhook", new Error("note_webhook_error"));
  } catch (error) {
    logCaught("pagbank-webhook", error);
  }
}
