// A PagBank devolve o split só no link SPLIT do pedido (logs de homologação
// 02, 03, 07 e 08). Sem ler o link, provider_split_id fica vazio e a custódia
// nunca entra na fila de liberação.

import { assertEquals } from "jsr:@std/assert@1";
import {
  PagBankProvider,
  pagbankProductionBaseUrl,
  splitIdOf,
} from "./pagbank_provider.ts";
import { backfillMissingSplitIds } from "./custody_release.ts";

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

Deno.test("o cron grava o split das cobranças pagas que ficaram sem id", async () => {
  const updates: Record<string, unknown>[] = [];
  const asked: string[] = [];
  const rows = [
    { id: "c1", provider_ref: "ORDE_1", provider_split_id: null },
    { id: "c2", provider_ref: "ORDE_2", provider_split_id: null },
    { id: "c3", provider_ref: "ORDE_3", provider_split_id: "SPLI_JA_TEM" },
  ];
  const admin = {
    from(_table: string) {
      const self = {
        select: () => self,
        eq: () => self,
        is: () => self,
        not: () => self,
        order: () => self,
        limit: () => Promise.resolve({ data: rows, error: null }),
        update(values: Record<string, unknown>) {
          updates.push(values);
          return { eq: () => Promise.resolve({ error: null }) };
        },
      };
      return self;
    },
  };
  const found = await backfillMissingSplitIds(admin, {
    releaseCustody: () => Promise.reject(new Error("não pode soltar")),
    accountId: () => "ACCO_PRIMARY",
    getPayment: (ref) => {
      asked.push(ref);
      if (ref === "ORDE_2") return Promise.reject(new Error("PagBank 500"));
      return Promise.resolve({ splitId: "SPLI_NOVO" });
    },
  });
  assertEquals(found, 1);
  assertEquals(asked, ["ORDE_1", "ORDE_2"]);
  assertEquals(updates, [{ provider_split_id: "SPLI_NOVO" }]);
});
