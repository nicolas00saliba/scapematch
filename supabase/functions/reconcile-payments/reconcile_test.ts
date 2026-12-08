import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  orderIdempotencyKey,
  PagBankProvider,
} from "../_shared/pagbank_provider.ts";
import {
  reconcilePagBankTimeoutMs,
  reconcilePayments,
} from "../_shared/reconcile_payments.ts";
import { pixLeaseMs, pixReleaseMarginMs } from "../_shared/pix_charge.ts";
import { handleReconcile } from "./index.ts";

type Call = { name: string; args: Record<string, unknown> };
type SettleMode = "apply" | "skip" | "fail" | "attempt" | "lost";

function adminFor(
  work: unknown,
  calls: Call[],
  settle: SettleMode = "apply",
) {
  return {
    rpc(name: string, args: Record<string, unknown> = {}) {
      calls.push({ name, args });
      if (name === "claim_payment_reconciliation") {
        return Promise.resolve({ data: work, error: null });
      }
      if (
        name === "confirm_reconcile_claim" || name === "confirm_orphan_claim"
      ) {
        return Promise.resolve({ data: settle !== "lost", error: null });
      }
      if (name === "settle_orphan_charge") {
        if (settle === "fail") {
          return Promise.resolve({ data: null, error: { message: "erro" } });
        }
        if (settle === "attempt") {
          return Promise.resolve({
            data: { applied: false, skipped: false, status: "authorized" },
            error: null,
          });
        }
        if (settle === "skip") {
          return Promise.resolve({
            data: { applied: false, skipped: true },
            error: null,
          });
        }
        return Promise.resolve({
          data: {
            applied: true,
            skipped: false,
            status: args.p_next_status,
          },
          error: null,
        });
      }
      return Promise.resolve({ data: true, error: null });
    },
  };
}

function providerFor(
  calls: string[],
  payments: Record<string, unknown>[],
  options?: { refundStatus?: number; deleteStatus?: number },
) {
  const fetchFn = (url: string, init?: RequestInit) => {
    const method = init?.method ?? "GET";
    calls.push(`${method} ${url}`);
    if (method === "GET" && url.includes("charge_id=")) {
      const chargeId = new URL(url).searchParams.get("charge_id");
      const payment = payments.find((item) => item.id === chargeId);
      if (!payment) {
        return Promise.resolve(new Response("não", { status: 404 }));
      }
      const cents = typeof payment.value === "number"
        ? Math.round(payment.value * 100)
        : 10000;
      return Promise.resolve(
        new Response(JSON.stringify({
          ...payment,
          amount: payment.amount ?? { value: cents, currency: "BRL" },
        }), { status: 200 }),
      );
    }
    if (method === "GET" && (url.includes("externalReference=") || url.includes("reference_id="))) {
      const params = new URL(url).searchParams;
      const reference = params.get("reference_id") ?? params.get("externalReference");
      const rows = payments.filter((item) =>
        item.externalReference === reference
      );
      return Promise.resolve(
        new Response(JSON.stringify({ data: rows }), { status: 200 }),
      );
    }
    const match = url.match(/\/charges\/([^/?]+)(?:\/cancel)?$/);
    if (match && method === "GET") {
      const payment = payments.find((item) => item.id === match[1]);
      if (!payment) {
        return Promise.resolve(new Response("não", { status: 404 }));
      }
      const cents = typeof payment.value === "number"
        ? Math.round(payment.value * 100)
        : 10000;
      return Promise.resolve(
        new Response(JSON.stringify({
          ...payment,
          amount: payment.amount ?? { value: cents, currency: "BRL" },
        }), { status: 200 }),
      );
    }
    if (match && method === "DELETE") {
      const payment = payments.find((item) => item.id === match[1]);
      if (payment) payment.status = "DELETED";
      return Promise.resolve(
        new Response(JSON.stringify({ id: match[1], deleted: true }), {
          status: options?.deleteStatus ?? 200,
        }),
      );
    }
    if (method === "POST" && url.endsWith("/orders")) {
      const key = new Headers(init?.headers).get("x-idempotency-key") ?? "";
      const payment = payments.find((item) => item.idempotencyKey === key);
      if (!payment) {
        return Promise.resolve(new Response(JSON.stringify({
          error_messages: [{ code: "40002", description: "tax_id is required" }],
        }), { status: 400 }));
      }
      const cents = typeof payment.value === "number"
        ? Math.round(payment.value * 100)
        : 10000;
      return Promise.resolve(new Response(JSON.stringify({
        ...payment,
        amount: payment.amount ?? { value: cents, currency: "BRL" },
      }), { status: 200 }));
    }
    if (url.endsWith("/cancel") && method === "POST") {
      const id = match?.[1] ?? "pay";
      return Promise.resolve(
        new Response(JSON.stringify({ id, status: "REFUNDED" }), {
          status: options?.refundStatus ?? 200,
        }),
      );
    }
    return Promise.resolve(new Response("não", { status: 500 }));
  };
  return new PagBankProvider(
    "pagbank-secret-key",
    "https://sandbox.api.pagseguro.com",
    fetchFn,
    () => Promise.resolve(),
    "ACCO_PRIMARY",
  );
}

const creatingCard = {
  charge_id: "44444444-4444-4444-4444-444444444444",
  attempt_id: "55555555-5555-5555-5555-555555555555",
  billing_type: "CREDIT_CARD",
  external_reference: "idem-card-1",
};

const attemptId = "55555555-5555-5555-5555-555555555555";

const qrStillOpen = new Date(Date.now() + 60 * 60 * 1000).toISOString();
const qrAlreadyDead = new Date(
  Date.now() - pixReleaseMarginMs - 1000,
).toISOString();

Deno.test("external_reference ORDE_ ou CHAR_ não consulta a PagBank", async () => {
  for (const reference of ["CHAR_VITIMA", "ORDE_VITIMA"]) {
    for (const billing of ["CREDIT_CARD", "PIX"]) {
      const http: string[] = [];
      await reconcilePayments(
        adminFor({
          creating: [{
            ...creatingCard,
            billing_type: billing,
            external_reference: reference,
            provider_ref: null,
            pix_expires_at: billing === "PIX" ? qrStillOpen : null,
          }],
          orphans: [],
        }, []),
        providerFor(http, [{
          id: reference,
          status: "WAITING",
          billingType: billing,
          externalReference: reference,
        }]),
      );
      assertEquals(http.length, 0);
    }
  }
});

Deno.test("creating vencido sem id solta a vaga sem consultar a PagBank", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor({
      creating: [{ ...creatingCard }],
      orphans: [],
    }, rpc),
    providerFor(http, []),
  );
  assertEquals(result, { resolved: 1, pending: 0 });
  assertEquals(http.length, 0);
  assertEquals(
    rpc.some((call) =>
      call.name === "release_pix_reservation" &&
      call.args.p_attempt_id === attemptId
    ),
    true,
  );
});

Deno.test("creating sem provider_ref não consulta e não solta antes da validade", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor({
      creating: [{
        ...creatingCard,
        billing_type: "PIX",
        external_reference: "pix:g:u",
        posted_idempotency_key: "emchave",
        pix_expires_at: qrStillOpen,
      }],
      orphans: [],
    }, rpc),
    providerFor(http, []),
  );
  assertEquals(result, { resolved: 0, pending: 1 });
  assertEquals(http.length, 0);
  assertEquals(rpc.some((call) => call.name === "release_pix_reservation"), false);
});

Deno.test("Pix sem pix_expires_at usa o fim do dia de created_at", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const open = await reconcilePayments(
    adminFor({
      creating: [{
        ...creatingCard,
        billing_type: "PIX",
        created_at: new Date().toISOString(),
      }],
      orphans: [],
    }, rpc),
    providerFor(http, []),
  );
  assertEquals(open, { resolved: 0, pending: 1 });
  assertEquals(http.length, 0);
  const due = await reconcilePayments(
    adminFor({
      creating: [{
        ...creatingCard,
        billing_type: "PIX",
        created_at: "2020-01-02T15:00:00.000Z",
      }],
      orphans: [],
    }, rpc),
    providerFor(http, []),
  );
  assertEquals(due, { resolved: 1, pending: 0 });
  assertEquals(http.length, 0);
});

Deno.test("creating sem datas não solta a vaga", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor({
      creating: [{
        ...creatingCard,
        billing_type: "PIX",
        external_reference: "pix:g:u",
      }],
      orphans: [],
    }, rpc),
    providerFor(http, []),
  );
  assertEquals(result, { resolved: 0, pending: 1 });
  assertEquals(http.length, 0);
  assertEquals(rpc.some((call) => call.name === "release_pix_reservation"), false);
});

Deno.test("erro de rede no GET do provider_ref não solta a vaga", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const fetchFn = (url: string, init?: RequestInit) => {
    http.push(`${init?.method ?? "GET"} ${url}`);
    return Promise.resolve(new Response("fora", { status: 500 }));
  };
  const result = await reconcilePayments(
    adminFor({
      creating: [{
        ...creatingCard,
        provider_ref: "ORDE_PIX",
        billing_type: "PIX",
      }],
      orphans: [],
    }, rpc),
    new PagBankProvider(
      "pagbank-secret-key",
      "https://sandbox.api.pagseguro.com",
      fetchFn,
      () => Promise.resolve(),
      "ACCO_PRIMARY",
    ),
  );
  assertEquals(result, { resolved: 0, pending: 1 });
  assertEquals(http.some((call) => call.startsWith("POST ")), false);
  assert(http.some((call) => call.includes("/orders/ORDE_PIX")));
  assertEquals(rpc.some((call) => call.name === "release_pix_reservation"), false);
});

Deno.test("creating sem provider_ref e com QR vencido solta sem POST", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor({
      creating: [{
        charge_id: creatingCard.charge_id,
        attempt_id: attemptId,
        billing_type: "PIX",
        external_reference: "pix:g:u",
        posted_idempotency_key: "emchavegravada",
        pix_expires_at: qrAlreadyDead,
      }],
      orphans: [],
    }, rpc),
    providerFor(http, []),
  );
  assertEquals(result.resolved, 1);
  assertEquals(http.length, 0);
  assertEquals(
    rpc.some((call) => call.name === "release_pix_reservation"),
    true,
  );
});

Deno.test("pré-autorização vencida sai com refund, Pix pendente com DELETE", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const work = {
    creating: [
      { ...creatingCard, provider_ref: "CHAR_CARD" },
      {
        charge_id: "66666666-6666-6666-6666-666666666666",
        attempt_id: "77777777-7777-7777-7777-777777777777",
        provider_ref: "CHAR_PIX",
        billing_type: "PIX",
        external_reference: "pix:g:u",
      },
    ],
    orphans: [],
  };
  const result = await reconcilePayments(
    adminFor(work, rpc),
    providerFor(http, [
      {
        id: "CHAR_CARD",
        status: "AUTHORIZED",
        billingType: "CREDIT_CARD",
        externalReference: "idem-card-1",
        idempotencyKey: orderIdempotencyKey("idem-card-1"),
      },
      {
        id: "CHAR_PIX",
        status: "PENDING",
        billingType: "PIX",
        externalReference: "pix:g:u",
        idempotencyKey: orderIdempotencyKey(
          "pix:g:u",
          "77777777-7777-7777-7777-777777777777",
        ),
      },
    ]),
  );
  assertEquals(result.resolved, 2);
  assertEquals(http.some((call) => call.includes("reference_id=")), false);
  assert(http.some((call) => call.includes("charge_id=CHAR_CARD")));
  assert(http.some((call) => call.includes("charge_id=CHAR_PIX")));
  assert(rpc.some((call) =>
    call.name === "confirm_reconcile_claim" &&
    call.args.p_attempt_id === attemptId &&
    call.args.p_charge_id === creatingCard.charge_id
  ));
  assert(
    http.some((call) =>
      call === "POST https://sandbox.api.pagseguro.com/charges/CHAR_CARD/cancel"
    ),
  );
  assert(
    http.some((call) =>
      call.startsWith("POST ") && call.endsWith("/charges/CHAR_PIX/cancel")
    ),
  );
  assertEquals(
    http.some((call) => call.includes("DELETE") && call.includes("CHAR_CARD")),
    false,
  );
});

Deno.test("órfão usa só o provider_ref e ignora outro pagamento vivo", async () => {
  const orphan = {
    id: "88888888-8888-8888-8888-888888888888",
    provider_ref: "CHAR_ORFAO",
    charge_id: "44444444-4444-4444-4444-444444444444",
    attempt_id: attemptId,
    billing_type: "CREDIT_CARD",
    claimed_at: "2026-11-05T12:00:00.000Z",
  };
  const okCalls: Call[] = [];
  const okHttp: string[] = [];
  const ok = await reconcilePayments(
    adminFor({ creating: [], orphans: [orphan] }, okCalls),
    providerFor(okHttp, [
      {
        id: "CHAR_ORFAO",
        status: "CONFIRMED",
        billingType: "CREDIT_CARD",
        externalReference: "idem-card-1",
      },
      {
        id: "CHAR_VIVO",
        status: "CONFIRMED",
        billingType: "CREDIT_CARD",
        externalReference: "idem-card-1",
      },
    ]),
  );
  assertEquals(ok, { resolved: 1, pending: 0 });
  assertEquals(
    okHttp.some((call) => call.includes("externalReference=")),
    false,
  );
  assertEquals(
    okHttp.some((call) => call.includes("/charges/CHAR_VIVO")),
    false,
  );
  assert(
    okHttp.some((call) =>
      call === "POST https://sandbox.api.pagseguro.com/charges/CHAR_ORFAO/cancel"
    ),
  );
  const transition = okCalls.find((call) =>
    call.name === "settle_orphan_charge"
  );
  assertEquals(transition?.args.p_provider_ref, "CHAR_ORFAO");
  assertEquals(transition?.args.p_attempt_id, attemptId);
  assertEquals(transition?.args.p_next_status, "refunded");
  assert(okCalls.some((call) =>
    call.name === "confirm_orphan_claim" &&
    call.args.p_claimed_at === "2026-11-05T12:00:00.000Z"
  ));
  assert(okCalls.some((call) => call.name === "mark_orphan_resolved"));

  const failCalls: Call[] = [];
  const fail = await reconcilePayments(
    adminFor({ creating: [], orphans: [orphan] }, failCalls),
    providerFor([], [{
      id: "CHAR_ORFAO",
      status: "CONFIRMED",
      billingType: "CREDIT_CARD",
      externalReference: "idem-card-1",
    }], { refundStatus: 500 }),
  );
  assertEquals(fail, { resolved: 0, pending: 1 });
  assertEquals(
    failCalls.some((call) => call.name === "mark_orphan_resolved"),
    false,
  );
});

Deno.test("lease vencido depois da retomada não cancela no PagBank", async () => {
  const rpc: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor(
      {
        creating: [creatingCard],
        orphans: [{
          id: "88888888-8888-8888-8888-888888888888",
          provider_ref: "CHAR_ORFAO",
          charge_id: creatingCard.charge_id,
          attempt_id: attemptId,
          billing_type: "CREDIT_CARD",
          claimed_at: "2026-11-05T12:00:00.000Z",
        }],
      },
      rpc,
      "lost",
    ),
    providerFor(http, [
      {
        id: "CHAR_CARD",
        status: "AUTHORIZED",
        billingType: "CREDIT_CARD",
        externalReference: "idem-card-1",
        idempotencyKey: orderIdempotencyKey("idem-card-1"),
      },
      {
        id: "CHAR_ORFAO",
        status: "CONFIRMED",
        billingType: "CREDIT_CARD",
      },
    ]),
  );
  assertEquals(result, { resolved: 1, pending: 1 });
  assertEquals(http.some((call) => call.includes("/cancel")), false);
  assertEquals(http.some((call) => call.includes("DELETE")), false);
  assertEquals(http.some((call) => call.endsWith("/orders")), false);
  assertEquals(
    rpc.some((call) => call.name === "confirm_reconcile_claim"),
    false,
  );
  assert(rpc.some((call) => call.name === "confirm_orphan_claim"));
  assertEquals(
    rpc.some((call) => call.name === "record_orphan_payment"),
    false,
  );
  assertEquals(rpc.some((call) => call.name === "mark_orphan_resolved"), false);
  assert(rpc.some((call) => call.name === "release_pix_reservation"));
});

Deno.test("erro ou attempt divergente não marca o órfão como resolvido", async () => {
  const orphan = {
    id: "88888888-8888-8888-8888-888888888888",
    provider_ref: "CHAR_ORFAO",
    charge_id: "44444444-4444-4444-4444-444444444444",
    attempt_id: attemptId,
    billing_type: "CREDIT_CARD",
  };
  const payment = [{
    id: "CHAR_ORFAO",
    status: "REFUNDED",
    billingType: "CREDIT_CARD",
  }];
  const errorCalls: Call[] = [];
  const errorResult = await reconcilePayments(
    adminFor({ creating: [], orphans: [orphan] }, errorCalls, "fail"),
    providerFor([], payment),
  );
  assertEquals(errorResult, { resolved: 0, pending: 1 });
  assertEquals(
    errorCalls.some((call) => call.name === "mark_orphan_resolved"),
    false,
  );

  const attemptCalls: Call[] = [];
  const attemptResult = await reconcilePayments(
    adminFor({ creating: [], orphans: [orphan] }, attemptCalls, "attempt"),
    providerFor([], payment),
  );
  assertEquals(attemptResult, { resolved: 0, pending: 1 });
  assertEquals(
    attemptCalls.some((call) => call.name === "mark_orphan_resolved"),
    false,
  );
});

Deno.test("órfão já estornado no PagBank só marca resolvido", async () => {
  const calls: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor({
      creating: [],
      orphans: [{
        id: "99999999-9999-9999-9999-999999999999",
        provider_ref: "CHAR_GONE",
        charge_id: null,
        attempt_id: null,
        billing_type: "CREDIT_CARD",
      }],
    }, calls),
    providerFor(http, []),
  );
  assertEquals(result.resolved, 1);
  assert(http.some((call) => call.includes("charge_id=CHAR_GONE")));
  assertEquals(http.some((call) => call.includes("externalReference=")), false);
  assertEquals(http.some((call) => call.includes("/cancel")), false);
  assert(calls.some((call) => call.name === "mark_orphan_resolved"));
});

Deno.test("órfão já liquidado solta a cobrança presa antes de resolver", async () => {
  const chargeId = "44444444-4444-4444-4444-444444444444";
  const refundedCalls: Call[] = [];
  const refunded = await reconcilePayments(
    adminFor(
      {
        creating: [],
        orphans: [{
          id: "99999999-9999-9999-9999-999999999999",
          provider_ref: "CHAR_REFUNDED",
          charge_id: chargeId,
          attempt_id: attemptId,
          billing_type: "CREDIT_CARD",
        }],
      },
      refundedCalls,
    ),
    providerFor([], [{
      id: "CHAR_REFUNDED",
      status: "REFUNDED",
      billingType: "CREDIT_CARD",
      externalReference: "idem-card-1",
    }, {
      id: "CHAR_VIVO",
      status: "CONFIRMED",
      billingType: "CREDIT_CARD",
      externalReference: "idem-card-1",
    }]),
  );
  assertEquals(refunded, { resolved: 1, pending: 0 });
  const refundedTransition = refundedCalls.findIndex((call) =>
    call.name === "settle_orphan_charge" &&
    call.args.p_next_status === "refunded" &&
    call.args.p_attempt_id === attemptId &&
    call.args.p_provider_ref === "CHAR_REFUNDED"
  );
  const refundedMark = refundedCalls.findIndex((call) =>
    call.name === "mark_orphan_resolved"
  );
  assert(refundedTransition >= 0 && refundedTransition < refundedMark);

  const missingCalls: Call[] = [];
  const missingHttp: string[] = [];
  const missing = await reconcilePayments(
    adminFor(
      {
        creating: [],
        orphans: [{
          id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
          provider_ref: "CHAR_DELETED",
          charge_id: chargeId,
          attempt_id: attemptId,
          billing_type: "CREDIT_CARD",
        }],
      },
      missingCalls,
    ),
    providerFor(missingHttp, []),
  );
  assertEquals(missing, { resolved: 1, pending: 0 });
  assertEquals(
    missingHttp.some((call) => call.includes("externalReference=")),
    false,
  );
  const missingTransition = missingCalls.findIndex((call) =>
    call.name === "settle_orphan_charge" &&
    call.args.p_next_status === "cancelled" &&
    call.args.p_provider_ref === "CHAR_DELETED"
  );
  const missingMark = missingCalls.findIndex((call) =>
    call.name === "mark_orphan_resolved"
  );
  assert(missingTransition >= 0 && missingTransition < missingMark);

  const otherCalls: Call[] = [];
  const other = await reconcilePayments(
    adminFor(
      {
        creating: [],
        orphans: [{
          id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
          provider_ref: "CHAR_REFUNDED",
          charge_id: chargeId,
          attempt_id: attemptId,
          billing_type: "CREDIT_CARD",
        }],
      },
      otherCalls,
      "skip",
    ),
    providerFor([], [{
      id: "CHAR_REFUNDED",
      status: "REFUNDED",
      billingType: "CREDIT_CARD",
    }]),
  );
  assertEquals(other, { resolved: 1, pending: 0 });
  assertEquals(
    otherCalls.some((call) => call.name === "settle_orphan_charge"),
    true,
  );
  assert(otherCalls.some((call) => call.name === "mark_orphan_resolved"));
});

Deno.test("órfão Pix deleted:true e PENDING solta o QR", async () => {
  const calls: Call[] = [];
  const http: string[] = [];
  const result = await reconcilePayments(
    adminFor(
      {
        creating: [],
        orphans: [{
          id: "99999999-9999-4999-8999-999999999999",
          provider_ref: "CHAR_PIX",
          charge_id: "44444444-4444-4444-8444-444444444444",
          attempt_id: attemptId,
          billing_type: "PIX",
          claimed_at: "2026-11-06T10:00:00.000Z",
        }],
      },
      calls,
    ),
    providerFor(http, [{
      id: "CHAR_PIX",
      status: "PENDING",
      billingType: "PIX",
      deleted: true,
    }]),
  );
  assertEquals(result, { resolved: 1, pending: 0 });
  assert(calls.some((call) => call.name === "detach_gone_pix"));
  assertEquals(http.some((call) => call.startsWith("DELETE ")), false);
  assert(calls.some((call) => call.name === "mark_orphan_resolved"));
});

Deno.test("reconcile-payments só aceita o segredo do cron", async () => {
  const secret = "segredo-reconcile-teste";
  const missing = await handleReconcile(
    new Request("https://example.test/reconcile-payments", { method: "POST" }),
    { reconcileSecret: secret },
  );
  assertEquals(missing.status, 401);
  const bearer = await handleReconcile(
    new Request("https://example.test/reconcile-payments", {
      method: "POST",
      headers: { Authorization: "Bearer service-role-test" },
    }),
    { reconcileSecret: secret },
  );
  assertEquals(bearer.status, 401);
  const wrong = await handleReconcile(
    new Request("https://example.test/reconcile-payments", {
      method: "POST",
      headers: { "x-reconcile-secret": "outro" },
    }),
    { reconcileSecret: secret },
  );
  assertEquals(wrong.status, 401);
  const empty = await handleReconcile(
    new Request("https://example.test/reconcile-payments", {
      method: "POST",
      headers: { "x-reconcile-secret": secret },
    }),
    { reconcileSecret: "" },
  );
  assertEquals(empty.status, 401);
  const accepted = await handleReconcile(
    new Request("https://example.test/reconcile-payments", {
      method: "POST",
      headers: { "x-reconcile-secret": secret },
    }),
    {
      reconcileSecret: secret,
      admin: adminFor({ creating: [], orphans: [] }, []),
      pagbank: providerFor([], []),
    },
  );
  assertEquals(accepted.status, 200);
  assertEquals(await accepted.json(), { resolved: 0, pending: 0 });
});

Deno.test("migrações cercam a chave, o lote e o cron sem service role", async () => {
  const wallet = await Deno.readTextFile(
    new URL(
      "../../migrations/20261105220000_subaccount_key_wallet.sql",
      import.meta.url,
    ),
  );
  const claim = await Deno.readTextFile(
    new URL(
      "../../migrations/20261105221000_payment_reconcile.sql",
      import.meta.url,
    ),
  );
  const postedAttempt = await Deno.readTextFile(
    new URL(
      "../../migrations/20261208160000_pix_posted_key.sql",
      import.meta.url,
    ),
  );
  const schedule = await Deno.readTextFile(
    new URL(
      "../../migrations/20261105222000_payment_reconcile_schedule.sql",
      import.meta.url,
    ),
  );
  const config = await Deno.readTextFile(
    new URL("../../config.toml", import.meta.url),
  );
  assert(wallet.includes("ausente no vault"));
  assertEquals(wallet.includes("vault.create_secret"), false);
  assert(claim.includes("for update skip locked"));
  assert(claim.includes("limit 10"));
  assertEquals(claim.includes("limit 50"), false);
  assert(claim.includes("confirm_reconcile_claim"));
  assert(claim.includes("confirm_orphan_claim"));
  assert(reconcilePagBankTimeoutMs * 4 < pixLeaseMs);
  assert(claim.includes("order by"));
  assertEquals(claim.includes("left join"), false);
  assert(postedAttempt.includes("posted_idempotency_key"));
  assert(postedAttempt.includes("pix_key_generation"));
  assert(postedAttempt.includes(
    "grant execute on function private.stamp_pix_post(uuid, uuid, text, timestamptz)",
  ));
  assert(postedAttempt.includes("to service_role"));
  assertEquals(postedAttempt.includes("posted_attempt_id"), false);
  assert(postedAttempt.includes("20261208144247"));
  assert(postedAttempt.includes("for update skip locked"));
  assert(postedAttempt.includes("limit 10"));
  assertEquals(postedAttempt.includes("limit 50"), false);
  assert(schedule.includes("x-reconcile-secret"));
  assert(schedule.includes("reconcile_secret"));
  assertEquals(schedule.includes("reconcile_payments_authorization"), false);
  assertEquals(schedule.includes("Authorization"), false);
  const section = config.split("[functions.reconcile-payments]")[1] ?? "";
  assert(section.split("\n")[1]?.includes("verify_jwt = false"));
});
