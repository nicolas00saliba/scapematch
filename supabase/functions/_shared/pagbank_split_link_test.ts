// A PagBank devolve o split só no link SPLIT do pedido (logs de homologação
// 02, 03, 07 e 08). Sem ler o link, provider_split_id fica vazio e a custódia
// nunca entra na fila de liberação.

import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  PagBankProvider,
  pagbankProductionBaseUrl,
  splitIdOf,
} from "./pagbank_provider.ts";
import {
  backfillMissingSplitIds,
  retryPendingCustodyReleases,
  splitBackfillWindowDays,
} from "./custody_release.ts";

const splitLink = {
  rel: "SPLIT",
  href: "https://sandbox.api.pagseguro.com/splits/SPLI_6646D750-D92A-45D0-9283-AC22724BF8B2",
  media: "application/json",
  type: "GET",
};

function realPixOrder(): Record<string, unknown> {
  return {
    id: "ORDE_1",
    charges: [{
      id: "CHAR_80F989F9-7D7B-48EA-A0F9-E2D56B4D4900",
      status: "WAITING",
      amount: { value: 500, currency: "BRL" },
      payment_method: { type: "PIX" },
      links: [
        { rel: "SELF", href: "https://sandbox.api.pagseguro.com/charges/CHAR_1" },
        splitLink,
      ],
    }],
  };
}

Deno.test("splitIdOf lê o link SPLIT e ignora os outros links", () => {
  assertEquals(
    splitIdOf({ links: [{ rel: "SELF", href: "https://x/charges/CHAR_1" }, splitLink] }),
    "SPLI_6646D750-D92A-45D0-9283-AC22724BF8B2",
  );
  assertEquals(
    splitIdOf({ links: [{ rel: "split", href: `${splitLink.href}/` }] }),
    "SPLI_6646D750-D92A-45D0-9283-AC22724BF8B2",
  );
});

Deno.test("splitIdOf mantém splits.id e split_id e devolve vazio sem split", () => {
  assertEquals(splitIdOf({ splits: { id: "SPLI_A" } }), "SPLI_A");
  assertEquals(splitIdOf({ split_id: "SPLI_B" }), "SPLI_B");
  assertEquals(splitIdOf({ links: [{ rel: "SELF", href: "https://x/charges/CHAR_1" }] }), "");
  assertEquals(
    splitIdOf({ links: [{ rel: "SPLIT", href: "https://x/outra/SPLI_ERRADO" }] }),
    "",
  );
  assertEquals(splitIdOf({ links: "nada" }), "");
  assertEquals(splitIdOf({}), "");
});

Deno.test("consultar o pedido devolve o split vindo do link", async () => {
  const fetchFn = () =>
    Promise.resolve(new Response(JSON.stringify(realPixOrder()), { status: 200 }));
  const client = new PagBankProvider(
    "pb-token-secret",
    pagbankProductionBaseUrl,
    fetchFn,
    () => Promise.resolve(),
  );
  const view = await client.getPayment("ORDE_1");
  assertEquals(view.splitId, "SPLI_6646D750-D92A-45D0-9283-AC22724BF8B2");
});

type Call = { method: string; args: unknown[] };

function backfillAdmin(
  rows: Record<string, unknown>[],
  due: Record<string, unknown>[] = [],
) {
  const updates: Record<string, unknown>[] = [];
  const calls: Call[] = [];
  const admin = {
    updates,
    calls,
    rpc(name: string) {
      if (name === "list_due_custody_releases") {
        return Promise.resolve({ data: due, error: null });
      }
      return Promise.resolve({ data: null, error: null });
    },
    from(table: string) {
      let isUpdate = false;
      const self: Record<string, unknown> = {};
      for (const method of ["select", "eq", "is", "not", "gte", "order", "lt", "neq", "lte"]) {
        self[method] = (...args: unknown[]) => {
          calls.push({ method, args });
          return self;
        };
      }
      self.update = (values: Record<string, unknown>) => {
        isUpdate = true;
        if (table === "payment_charges") updates.push(values);
        return self;
      };
      self.limit = () => Promise.resolve({ data: rows, error: null });
      self.maybeSingle = () => {
        if (table === "venues") {
          return Promise.resolve({ data: { pagbank_account_id: "ACCO_VENUE" }, error: null });
        }
        return Promise.resolve({
          data: {
            cancelled_at: null,
            confirmed_at: "2026-11-06T10:00:00Z",
            closed_at: null,
            closes_at: "2099-01-01T00:00:00Z",
            starts_at: "2020-01-01T00:00:00Z",
            session_id: null,
            total_spots: 4,
            minimum_spots: 2,
          },
          error: null,
        });
      };
      self.then = (resolve: (value: unknown) => void) => {
        resolve({ data: isUpdate ? null : rows, error: null, count: 4 });
      };
      return self;
    },
  };
  return admin;
}

Deno.test("o backfill grava o split e limita a janela de 90 dias, das mais novas", async () => {
  const updates: Record<string, unknown>[] = [];
  const asked: string[] = [];
  const rows = [
    { id: "c1", provider_ref: "ORDE_1", provider_split_id: null },
    { id: "c2", provider_ref: "ORDE_2", provider_split_id: null },
    { id: "c3", provider_ref: "ORDE_3", provider_split_id: "SPLI_JA_TEM" },
  ];
  const admin = backfillAdmin(rows);
  const found = await backfillMissingSplitIds(admin, {
    releaseCustody: () => Promise.reject(new Error("não pode soltar")),
    accountId: () => "ACCO_PRIMARY",
    getPayment: (ref) => {
      asked.push(ref);
      if (ref === "ORDE_2") return Promise.reject(new Error("PagBank 500: indisponivel"));
      return Promise.resolve({ splitId: "SPLI_NOVO" });
    },
  }, Date.parse("2026-12-09T18:00:00Z"));
  assertEquals(found, 1);
  assertEquals(asked, ["ORDE_1", "ORDE_2"]);
  assertEquals(admin.updates, [{ provider_split_id: "SPLI_NOVO" }]);
  const gte = admin.calls.find((c) => c.method === "gte");
  assertEquals(gte?.args, ["paid_at", "2026-09-10T18:00:00.000Z"]);
  const orders = admin.calls.filter((c) => c.method === "order").map((c) => c.args);
  assertEquals(orders, [
    ["paid_at", { ascending: false, nullsFirst: false }],
    ["created_at", { ascending: false, nullsFirst: false }],
  ]);
  assertEquals(splitBackfillWindowDays, 90);
  assertEquals(updates.length, 0);
});

Deno.test("consulta recusada (401/403/404) registra no log para conferir o token do pedido", async () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  try {
    const admin = backfillAdmin([
      { id: "c1", provider_ref: "ORDE_1", provider_split_id: null },
      { id: "c2", provider_ref: "ORDE_2", provider_split_id: null },
    ]);
    const found = await backfillMissingSplitIds(admin, {
      releaseCustody: () => Promise.reject(new Error("não pode soltar")),
      accountId: () => "ACCO_PRIMARY",
      getPayment: (ref) =>
        Promise.reject(new Error(ref === "ORDE_1" ? "PagBank 403: negado" : "PagBank 404: ausente")),
    });
    assertEquals(found, 0);
    assertEquals(admin.updates, []);
    const refused = logs.filter((l) =>
      l.includes("consulta_recusada_ou_pedido_nao_encontrado_confira_token_do_pedido")
    );
    assertEquals(refused.length, 2);
    assert(refused[0].includes('"provider_status":403'));
    assert(refused[1].includes('"charge_id":"c2"'));
    assert(!logs.some((l) => l.includes("ORDE_")));
  } finally {
    console.error = original;
  }
});

Deno.test("na mesma execução do cron, a cobrança que recebe o split e já está apta é liberada", async () => {
  const released: string[] = [];
  const stored = { id: "c1", group_id: "g1", provider_ref: "ORDE_1", provider_split_id: null as string | null };
  const admin = backfillAdmin([stored]);
  // A consulta de vencidas (list_due_custody_releases) enxerga o id depois do backfill.
  const originalRpc = admin.rpc;
  admin.rpc = (name: string) => {
    if (name === "list_due_custody_releases") {
      return Promise.resolve({
        data: stored.provider_split_id
          ? [{ ...stored, status: "paid", custody_release_attempts: 0 }]
          : [],
        error: null,
      });
    }
    return originalRpc(name);
  };
  const updateOriginal = admin.from;
  admin.from = (table: string) => {
    const self = updateOriginal(table);
    const update = self.update as (v: Record<string, unknown>) => unknown;
    self.update = (values: Record<string, unknown>) => {
      if (typeof values.provider_split_id === "string") {
        stored.provider_split_id = values.provider_split_id;
      }
      return update(values);
    };
    return self;
  };
  const count = await retryPendingCustodyReleases(admin, {
    releaseCustody: (splitId) => {
      released.push(splitId);
      return Promise.resolve();
    },
    accountId: () => "ACCO_PRIMARY",
    getPayment: () => Promise.resolve({ splitId: "SPLI_NOVO" }),
  });
  assertEquals(stored.provider_split_id, "SPLI_NOVO");
  assertEquals(released, ["SPLI_NOVO"]);
  assertEquals(count, 1);
});
