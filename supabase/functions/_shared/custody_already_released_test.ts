// Split já RELEASED na PagBank (liberação manual, como a cobrança de R$ 90 de
// 09/12/2026, ou automática): a liberação não pode contar como falha.

import { assert, assertEquals } from "jsr:@std/assert@1";
import { releaseHeldSplit } from "./custody_release.ts";
import {
  pagbankProductionBaseUrl,
  PagBankProvider,
  splitCustodyAllReleased,
} from "./pagbank_provider.ts";

const chargeId = "44444444-4444-4444-8444-444444444444";

function admin() {
  const updates: Record<string, unknown>[] = [];
  return {
    updates,
    from(table: string) {
      const self = {
        select: () => self,
        update(values: Record<string, unknown>) {
          if (table === "payment_charges") updates.push(values);
          return self;
        },
        eq: () => self,
        neq: () => self,
        maybeSingle() {
          if (table === "venues") {
            return Promise.resolve({
              data: { pagbank_account_id: "ACCO_VENUE" },
              error: null,
            });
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
        },
        then(resolve: (value: unknown) => void) {
          resolve({ data: null, error: null, count: 4 });
        },
      };
      return self;
    },
  };
}

const charge = {
  id: chargeId,
  group_id: "11111111-1111-4111-8111-111111111111",
  provider_split_id: "SPLI_JA",
  status: "paid",
};

function released(updates: Record<string, unknown>[]): boolean {
  return updates.some((u) => typeof u.custody_released_at === "string");
}
function failed(updates: Record<string, unknown>[]): boolean {
  return updates.some((u) => "custody_release_attempts" in u);
}

Deno.test("split já RELEASED antes do POST: não chama release e grava a liberação", async () => {
  const posts: string[] = [];
  const db = admin();
  const ok = await releaseHeldSplit(db, {
    releaseCustody: (id) => {
      posts.push(id);
      return Promise.resolve();
    },
    accountId: () => "ACCO_PRIMARY",
    getSplitCustodyReleased: () => Promise.resolve(true),
  }, charge);
  assertEquals(ok, true);
  assertEquals(posts, []);
  assert(released(db.updates));
  assert(!failed(db.updates));
});

Deno.test("POST falha mas o split já está RELEASED: sucesso, sem contar falha", async () => {
  let checks = 0;
  const db = admin();
  const ok = await releaseHeldSplit(db, {
    releaseCustody: () => Promise.reject(new Error("PagBank 400: ja liberado")),
    accountId: () => "ACCO_PRIMARY",
    getSplitCustodyReleased: () => {
      checks += 1;
      return Promise.resolve(checks > 1);
    },
  }, charge);
  assertEquals(ok, true);
  assertEquals(checks, 2);
  assert(released(db.updates));
  assert(!failed(db.updates));
});

Deno.test("POST falha e o split continua HELD: conta a falha como antes", async () => {
  const db = admin();
  const ok = await releaseHeldSplit(db, {
    releaseCustody: () =>
      Promise.reject(new Error("PagBank 500: indisponivel")),
    accountId: () => "ACCO_PRIMARY",
    getSplitCustodyReleased: () => Promise.resolve(false),
  }, charge);
  assertEquals(ok, false);
  assert(!released(db.updates));
  assert(failed(db.updates));
});

Deno.test("consulta do split com erro não impede o POST normal", async () => {
  const posts: string[] = [];
  const db = admin();
  const ok = await releaseHeldSplit(db, {
    releaseCustody: (id) => {
      posts.push(id);
      return Promise.resolve();
    },
    accountId: () => "ACCO_PRIMARY",
    getSplitCustodyReleased: () => Promise.reject(new Error("PagBank 503")),
  }, charge);
  assertEquals(ok, true);
  assertEquals(posts, ["SPLI_JA"]);
  assert(released(db.updates));
});

Deno.test("cliente sem consulta de split segue o fluxo antigo", async () => {
  const posts: string[] = [];
  const db = admin();
  const ok = await releaseHeldSplit(db, {
    releaseCustody: (id) => {
      posts.push(id);
      return Promise.resolve();
    },
    accountId: () => "ACCO_PRIMARY",
  }, charge);
  assertEquals(ok, true);
  assertEquals(posts, ["SPLI_JA"]);
});

function splitBody(statuses: (string | null)[]) {
  return {
    id: "SPLI_X",
    receivers: statuses.map((status) => ({
      configurations: { custody: { apply: true, status } },
    })),
  };
}

Deno.test("splitCustodyAllReleased só afirma quando todos estão RELEASED", () => {
  assertEquals(
    splitCustodyAllReleased(splitBody(["RELEASED", "RELEASED"])),
    true,
  );
  assertEquals(splitCustodyAllReleased(splitBody(["RELEASED", "HELD"])), false);
  assertEquals(splitCustodyAllReleased(splitBody(["HELD"])), false);
  assertEquals(splitCustodyAllReleased(splitBody([null])), null);
  assertEquals(splitCustodyAllReleased({ receivers: [] }), null);
  assertEquals(splitCustodyAllReleased({}), null);
});

Deno.test("getSplitCustodyReleased faz GET em /splits/{id}", async () => {
  const calls: string[] = [];
  const client = new PagBankProvider(
    "pb-token-secret",
    pagbankProductionBaseUrl,
    (url, init) => {
      calls.push(`${init?.method ?? "GET"} ${url}`);
      return Promise.resolve(
        new Response(JSON.stringify(splitBody(["RELEASED", "RELEASED"])), {
          status: 200,
        }),
      );
    },
    () => Promise.resolve(),
  );
  assertEquals(await client.getSplitCustodyReleased("SPLI_X"), true);
  assertEquals(calls, [`GET ${pagbankProductionBaseUrl}/splits/SPLI_X`]);
});
