import { assertEquals } from "jsr:@std/assert@1";
import { readSellerBalance } from "./pagbank_transfers.ts";
import {
  handleVenuePagbankBalance,
  reservationMoneyFromRpc,
  type VenuePagbankBalanceDeps,
} from "./venue_pagbank_balance.ts";

const venue = "b1111111-1111-4111-8111-111111111111";
const owner = "a1111111-1111-4111-8111-111111111111";

Deno.test("o saldo lê disponível, bloqueado e retido em reais", () => {
  const plain = readSellerBalance({ balance: 12.5 });
  assertEquals(plain.availableCents, 1250);
  assertEquals(plain.blockedCents, null);
  assertEquals(plain.heldCents, null);

  const parts = readSellerBalance({
    available: 10,
    blocked: 1.5,
    withheld: 2,
  });
  assertEquals(parts.availableCents, 1000);
  assertEquals(parts.blockedCents, 150);
  assertEquals(parts.heldCents, 200);

  const nested = readSellerBalance({
    available_amount: { value: 8 },
    blocked_amount: { amount: { value: 0 } },
    waiting_funds: 0.5,
  });
  assertEquals(nested.availableCents, 800);
  assertEquals(nested.blockedCents, 0);
  assertEquals(nested.heldCents, 50);

  const list = readSellerBalance({
    balances: [
      { type: "AVAILABLE", amount: 12.5 },
      { type: "BLOCKED", amount: 1 },
      { type: "HELD", amount: 0.25 },
    ],
  });
  assertEquals(list.availableCents, 1250);
  assertEquals(list.blockedCents, 100);
  assertEquals(list.heldCents, 25);
  assertEquals(readSellerBalance({ amount: { value: 10.5 } }).availableCents, 1050);
});

Deno.test("o saldo calculado aceita lista ou objeto e rejeita fração", () => {
  const row = { sold_cents: 10000, to_release_cents: 9000, released_cents: 8000 };
  assertEquals(reservationMoneyFromRpc([row]), {
    soldCents: 10000,
    toReleaseCents: 9000,
    releasedCents: 8000,
  });
  assertEquals(reservationMoneyFromRpc(row)?.soldCents, 10000);
  assertEquals(reservationMoneyFromRpc([{
    sold_cents: "32250",
    to_release_cents: "0",
    released_cents: "-1",
  }]), {
    soldCents: 32250,
    toReleaseCents: 0,
    releasedCents: -1,
  });
  assertEquals(reservationMoneyFromRpc([]), null);
  assertEquals(reservationMoneyFromRpc(null), null);
  assertEquals(reservationMoneyFromRpc([{
    sold_cents: 10.5,
    to_release_cents: 0,
    released_cents: 0,
  }]), null);
});

Deno.test("a casa lê o cálculo e não chama a PagBank", async () => {
  let reads = 0;
  const result = await call({
    reservationBalance: () => {
      reads += 1;
      return Promise.resolve({
        soldCents: 32250,
        toReleaseCents: 9000,
        releasedCents: 8000,
      });
    },
  });
  assertEquals(result.status, 200);
  assertEquals(reads, 1);
  const body = await result.json();
  assertEquals(body, {
    status: "calculated",
    sold_cents: 32250,
    to_release_cents: 9000,
    released_cents: 8000,
  });
  assertEquals(JSON.stringify(body).includes("pagbank"), false);
});

Deno.test("sem número o corpo não inventa centavo", async () => {
  const result = await call({
    reservationBalance: () => Promise.resolve(null),
  });
  const body = await result.json();
  assertEquals(body.status, "calculated");
  assertEquals("sold_cents" in body, false);
  assertEquals("to_release_cents" in body, false);
  assertEquals("released_cents" in body, false);
});

Deno.test("outra casa não lê o saldo", async () => {
  let reads = 0;
  const result = await call({
    userId: "c1111111-1111-4111-8111-111111111111",
    reservationBalance: () => {
      reads += 1;
      return Promise.resolve({
        soldCents: 1,
        toReleaseCents: 1,
        releasedCents: 1,
      });
    },
  });
  assertEquals(result.status, 403);
  assertEquals(reads, 0);
});

function call(input: {
  userId?: string;
  reservationBalance?: VenuePagbankBalanceDeps["reservationBalance"];
}): Promise<Response> {
  const deps: VenuePagbankBalanceDeps = {
    env: { get: () => "" },
    userFrom: () => Promise.resolve({ id: input.userId ?? owner }),
    isAdmin: () => Promise.resolve(false),
    ownerOf: () => Promise.resolve(owner),
    reservationBalance: input.reservationBalance ??
      (() => Promise.resolve(null)),
  };
  const req = new Request("https://example.test/venue-pagbank-balance", {
    method: "POST",
    headers: { Authorization: "Bearer sessao" },
    body: JSON.stringify({ venue_id: venue }),
  });
  return handleVenuePagbankBalance(req, deps);
}
