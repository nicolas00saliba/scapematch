import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  handleLegacyNotice,
  legacyStatusKind,
  lookupLegacyTransaction,
  parseLegacyNotice,
  parseLegacyTransactionXml,
} from "./pagbank_legacy_notice.ts";
import {
  pagbankProductionBaseUrl,
  PagBankProvider,
} from "./pagbank_provider.ts";
import { paymentTransition } from "./charge_patch.ts";

const noticeCode = "766B9C-AD4B044B04DA-77742F5FA653-E1AB24";
const txCode = "F1F10115-09F4-4560-85F5-A828D9F96300";
const orderId = "ORDE_9ABB6904-B64E-4F70-8366-31E36AEB1DE1";
const chargeRef = `CHAR_${txCode}`;
const chargeUuid = "44444444-4444-4444-8444-444444444444";
const secretToken = "pb-token-secret-0123456789";
const secretEmail = "conta-secreta@example.com";

// Corpo do exemplo da PagBank: 85 bytes, campos separados por quebra de linha.
const body85 = `notificationCode=${noticeCode}\nnotificationType=transaction`;

const env = {
  get(name: string): string | undefined {
    if (name === "PAGBANK_TOKEN") return secretToken;
    if (name === "PAGBANK_NOTIFICATION_EMAIL") return secretEmail;
    return undefined;
  },
};

function xml(status: number, extra = ""): string {
  return `<?xml version="1.0" encoding="ISO-8859-1" standalone="yes"?>
<transaction>
  <date>2026-12-08T20:42:36.000-03:00</date>
  <code>${txCode}</code>
  ${extra}
  <type>1</type>
  <status>${status}</status>
  <paymentMethod><type>2</type><code>202</code></paymentMethod>
  <grossAmount>90.00</grossAmount>
  <sender><name>Jose Comprador</name><email>jose@example.com</email></sender>
</transaction>`;
}

type Remote = {
  legacy: () => Response;
  charge: { status: string; refunded?: number };
  ordersFail?: boolean;
};

function orderBody(remote: Remote) {
  return {
    id: orderId,
    charges: [{
      id: chargeRef,
      status: remote.charge.status,
      amount: {
        value: 9000,
        currency: "BRL",
        summary: {
          total: 9000,
          paid: 9000,
          refunded: remote.charge.refunded ?? 0,
        },
      },
      payment_method: { type: "PIX" },
      splits: { id: "SPLI_LEGADO" },
    }],
  };
}

function router(remote: Remote) {
  const urls: string[] = [];
  const fetchFn = (url: string | URL | Request, init?: RequestInit) => {
    const text = String(url);
    const shown = text.includes("ws.pagseguro.uol.com.br")
      ? text.split("?")[0]
      : text;
    urls.push(`${init?.method ?? "GET"} ${shown}`);
    if (text.includes("ws.pagseguro.uol.com.br")) {
      return Promise.resolve(remote.legacy());
    }
    if (remote.ordersFail) {
      return Promise.resolve(new Response("{}", { status: 500 }));
    }
    if (text.includes("/orders?charge_id=")) {
      return Promise.resolve(
        new Response(JSON.stringify({ orders: [orderBody(remote)] }), {
          status: 200,
        }),
      );
    }
    if (text.includes(`/orders/${orderId}`)) {
      return Promise.resolve(
        new Response(JSON.stringify(orderBody(remote)), { status: 200 }),
      );
    }
    return Promise.resolve(new Response("{}", { status: 200 }));
  };
  return { urls, fetchFn: fetchFn as typeof fetch };
}

function stateful(startStatus: string) {
  const state = {
    status: startStatus,
    changes: [] as string[],
    transitionCalls: 0,
  };
  const row = () => ({
    id: chargeUuid,
    group_id: "11111111-1111-4111-8111-111111111111",
    user_id: "22222222-2222-4222-8222-222222222222",
    venue_id: "33333333-3333-4333-8333-333333333333",
    amount_cents: 9000,
    commission_bps: 1000,
    status: state.status,
    billing_type: "PIX",
    provider_ref: orderId,
    provider_split_id: "SPLI_LEGADO",
    custody_released_at: null,
    refund_requested_at: null,
  });
  const chain = (table: string) => {
    let ref = "";
    const self = {
      select() {
        return self;
      },
      eq(_col: string, value: unknown) {
        ref = String(value);
        return self;
      },
      not() {
        return self;
      },
      neq() {
        return self;
      },
      order() {
        return self;
      },
      limit() {
        return self;
      },
      update() {
        return self;
      },
      maybeSingle() {
        if (table === "payment_charges") {
          return Promise.resolve({
            data: ref === orderId ? row() : null,
            error: null,
          });
        }
        if (table === "venues") {
          return Promise.resolve({
            data: { pagbank_account_id: "ACCO_VENUE" },
            error: null,
          });
        }
        if (table === "groups") {
          return Promise.resolve({
            data: {
              cancelled_at: null,
              confirmed_at: "2026-11-06T10:00:00Z",
              closed_at: null,
              closes_at: "2099-01-01T00:00:00Z",
              starts_at: "2099-01-01T00:00:00Z",
              total_spots: 4,
              minimum_spots: 2,
            },
            error: null,
          });
        }
        return Promise.resolve({
          data: { payer_document_status: "matched" },
          error: null,
        });
      },
      then(resolve: (value: unknown) => void) {
        resolve({ data: null, error: null, count: 4 });
      },
    };
    return self;
  };
  const rpcs: string[] = [];
  const admin = {
    from(table: string) {
      return chain(table);
    },
    rpc(fn: string, args: Record<string, unknown>) {
      rpcs.push(fn);
      if (fn === "apply_payment_transition") {
        state.transitionCalls++;
        const next = paymentTransition(
          state.status,
          String(args.p_next_status),
        );
        if (next !== state.status) {
          state.changes.push(`${state.status}->${next}`);
          state.status = next;
        }
        return Promise.resolve({ data: { status: state.status }, error: null });
      }
      if (fn === "venue_pagbank_binding") {
        return Promise.resolve({ data: { state: "ok" }, error: null });
      }
      return Promise.resolve({ data: [], error: null });
    },
  };
  return { state, admin, rpcs };
}

function run(
  remote: Remote,
  db: ReturnType<typeof stateful>,
  notes: string[] = [],
  logs: Record<string, unknown>[] = [],
) {
  const net = router(remote);
  const pagbank = new PagBankProvider(
    secretToken,
    pagbankProductionBaseUrl,
    net.fetchFn as never,
    () => Promise.resolve(),
    "ACCO_PRIMARY",
  );
  const notice = parseLegacyNotice(body85);
  assert(notice);
  return {
    net,
    result: handleLegacyNotice(notice, {
      env,
      admin: db.admin,
      pagbank,
      fetchFn: net.fetchFn,
      note: (code, ref) => {
        notes.push(`${code}:${ref}`);
        return Promise.resolve();
      },
      log: (line) => logs.push(line),
    }),
  };
}

const ok200 = (status: number) => () =>
  new Response(xml(status), { status: 200 });

Deno.test("corpo de 85 bytes do formato antigo é reconhecido", () => {
  assertEquals(new TextEncoder().encode(body85).length, 85);
  assertEquals(parseLegacyNotice(body85), {
    code: noticeCode,
    type: "transaction",
  });
  assertEquals(
    parseLegacyNotice(
      `notificationType=transaction&notificationCode=${noticeCode}&token_api=SEGREDO`,
    )?.code,
    noticeCode,
  );
});

Deno.test("corpo que não é aviso antigo não entra no caminho novo", () => {
  assertEquals(parseLegacyNotice(""), null);
  assertEquals(parseLegacyNotice('{"id":"ORDE_X","charges":[]}'), null);
  assertEquals(
    parseLegacyNotice(`notificationCode=${noticeCode}&notificationType=other`),
    null,
  );
  assertEquals(
    parseLegacyNotice("notificationCode=../../x&notificationType=transaction"),
    null,
  );
  assertEquals(parseLegacyNotice("notificationType=transaction"), null);
  assertEquals(
    parseLegacyNotice(
      `notificationCode=${"A".repeat(2000)}&notificationType=transaction`,
    ),
    null,
  );
});

Deno.test("o XML da consulta só entrega code, status e reference", () => {
  const parsed = parseLegacyTransactionXml(
    xml(3, "<reference>REF1</reference>"),
  );
  assertEquals(parsed, {
    transactionCode: txCode,
    status: 3,
    reference: "REF1",
  });
  assertEquals(parseLegacyTransactionXml("<html>erro</html>"), null);
  assertEquals(legacyStatusKind(9), "dispute");
  assertEquals(legacyStatusKind(5), "dispute");
  assertEquals(legacyStatusKind(6), "refunded");
  assertEquals(legacyStatusKind(3), "paid");
  assertEquals(legacyStatusKind(42), "unknown");
});

Deno.test("a consulta usa o endpoint de notificação e não vaza credencial", async () => {
  let seen = "";
  const lookup = await lookupLegacyTransaction(env, noticeCode, (url) => {
    seen = String(url);
    return Promise.resolve(new Response(xml(3), { status: 200 }));
  });
  assertEquals(lookup.kind, "ok");
  assert(
    seen.startsWith(
      `https://ws.pagseguro.uol.com.br/v3/transactions/notifications/${noticeCode}?`,
    ),
  );
  const sandbox = await lookupLegacyTransaction(
    { get: (n) => n === "PAGBANK_ENV" ? "sandbox" : env.get(n) },
    noticeCode,
    (url) => {
      seen = String(url);
      return Promise.resolve(new Response(xml(3), { status: 200 }));
    },
  );
  assertEquals(sandbox.kind, "ok");
  assert(seen.startsWith("https://ws.sandbox.pagseguro.uol.com.br/v3/"));
  const none = await lookupLegacyTransaction(
    { get: () => undefined },
    noticeCode,
    () => {
      throw new Error("não devia chamar");
    },
  );
  assertEquals(none.kind, "no_credentials");
});

Deno.test("pago: consulta confirma, estado vem da API de Pedidos e vira paid", async () => {
  const db = stateful("pending");
  const logs: Record<string, unknown>[] = [];
  const { net, result } = run(
    { legacy: ok200(3), charge: { status: "PAID" } },
    db,
    [],
    logs,
  );
  const out = await result;
  assertEquals(out.status, 200);
  assertEquals(db.state.changes, ["pending->paid"]);
  assert(net.urls.some((u) => u.includes("/v3/transactions/notifications/")));
  assert(net.urls.some((u) => u.includes("/orders?charge_id=")));
  assert(net.urls.some((u) => u.endsWith(`/orders/${orderId}`)));
  const text = JSON.stringify(logs) + JSON.stringify(out);
  for (const secret of [secretToken, secretEmail, "jose@example.com", "Jose"]) {
    assertEquals(text.includes(secret), false);
  }
  assertEquals(logs.at(-1)?.result, "applied");
});

Deno.test("estornado: devolvida (6) vira refunded pela API de Pedidos", async () => {
  const db = stateful("paid");
  const { result } = run(
    { legacy: ok200(6), charge: { status: "CANCELED", refunded: 9000 } },
    db,
  );
  const out = await result;
  assertEquals(out.status, 200);
  assertEquals(db.state.changes, ["paid->refunded"]);
  assertEquals(db.state.status, "refunded");
});

Deno.test("chargeback (9) e disputa (5): registra e não muda a cobrança", async () => {
  for (const legacy of [9, 5]) {
    const db = stateful("paid");
    const notes: string[] = [];
    const logs: Record<string, unknown>[] = [];
    const { result } = run(
      { legacy: ok200(legacy), charge: { status: "PAID" } },
      db,
      notes,
      logs,
    );
    const out = await result;
    assertEquals(out.status, 200);
    assertEquals(db.state.changes, []);
    assertEquals(db.state.transitionCalls, 0);
    assertEquals(notes, [`legacy_dispute:${orderId}`]);
    assertEquals(logs.at(-1)?.result, "dispute_noted");
  }
});

Deno.test("consulta que falha devolve 503 para a PagBank repetir, sem mexer na cobrança", async () => {
  const cases: [string, () => Response][] = [
    ["lookup_unauthorized", () => new Response("", { status: 401 })],
    ["lookup_not_found", () => new Response("", { status: 400 })],
    ["lookup_unavailable", () => new Response("", { status: 500 })],
    ["lookup_unavailable", () => new Response("<html/>", { status: 200 })],
  ];
  for (const [expected, legacy] of cases) {
    const db = stateful("pending");
    const logs: Record<string, unknown>[] = [];
    const { result } = run(
      { legacy, charge: { status: "PAID" } },
      db,
      [],
      logs,
    );
    const out = await result;
    assertEquals(out.status, 503, expected);
    assertEquals(logs.at(-1)?.result, expected);
    assertEquals(db.state.transitionCalls, 0);
  }
});

Deno.test("falha de rede e falha da API de Pedidos também pedem nova tentativa", async () => {
  const dbA = stateful("pending");
  const logsA: Record<string, unknown>[] = [];
  const a = run(
    {
      legacy: () => {
        throw new Error("rede");
      },
      charge: { status: "PAID" },
    },
    dbA,
    [],
    logsA,
  );
  assertEquals((await a.result).status, 503);
  assertEquals(logsA.at(-1)?.result, "lookup_unavailable");

  const dbB = stateful("pending");
  const logsB: Record<string, unknown>[] = [];
  const b = run(
    { legacy: ok200(3), charge: { status: "PAID" }, ordersFail: true },
    dbB,
    [],
    logsB,
  );
  const out = await b.result;
  assertEquals(out.status, 503);
  assertEquals(dbB.state.transitionCalls, 0);
});

Deno.test("aviso repetido não gera efeito duplo", async () => {
  const db = stateful("pending");
  const remote: Remote = { legacy: ok200(3), charge: { status: "PAID" } };
  const first = await run(remote, db).result;
  const second = await run(remote, db).result;
  const third = await run(remote, db).result;
  assertEquals([first.status, second.status, third.status], [200, 200, 200]);
  assertEquals(db.state.changes, ["pending->paid"]);
  assertEquals(db.state.status, "paid");

  // Estorno repetido depois do pago: um só paid->refunded.
  const refund: Remote = {
    legacy: ok200(6),
    charge: { status: "CANCELED", refunded: 9000 },
  };
  await run(refund, db).result;
  await run(refund, db).result;
  assertEquals(db.state.changes, ["pending->paid", "paid->refunded"]);
  // Aviso velho de pago depois do estorno não reabre a cobrança.
  await run(remote, db).result;
  assertEquals(db.state.status, "refunded");
});

Deno.test("transação que não é nossa responde 200 sem mexer em nada", async () => {
  const db = stateful("pending");
  const logs: Record<string, unknown>[] = [];
  const net = router({ legacy: ok200(3), charge: { status: "PAID" } });
  const ghost = (url: string | URL | Request, init?: RequestInit) =>
    String(url).includes("/orders?charge_id=")
      ? Promise.resolve(
        new Response('{"error_messages":[{"code":"40002"}]}', { status: 404 }),
      )
      : net.fetchFn(url, init);
  const pagbank = new PagBankProvider(
    secretToken,
    pagbankProductionBaseUrl,
    ghost as never,
    () => Promise.resolve(),
    "ACCO_PRIMARY",
  );
  const out = await handleLegacyNotice(parseLegacyNotice(body85)!, {
    env,
    admin: db.admin,
    pagbank,
    fetchFn: ghost as never,
    note: () => Promise.resolve(),
    log: (line) => logs.push(line),
  });
  assertEquals(out.status, 200);
  assertEquals(logs.at(-1)?.result, "unmatched");
  assertEquals(db.state.transitionCalls, 0);
});

Deno.test("o webhook trata o formato antigo antes de recusar por assinatura", async () => {
  const source = await Deno.readTextFile(
    new URL("../pagbank-webhook/index.ts", import.meta.url),
  );
  const legacyAt = source.indexOf("parseLegacyNotice(raw)");
  const gateAt = source.indexOf(
    "if (!await pagbankSignatureMatches(header, expected, raw))",
  );
  assert(legacyAt > 0 && gateAt > legacyAt);
  // O JSON do pedido continua exigindo a assinatura.
  assert(source.slice(gateAt, gateAt + 200).includes("401"));
  assert(source.includes('json({ error: "retry" }, 503)'));
});
