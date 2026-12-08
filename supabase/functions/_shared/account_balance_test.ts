import { assertEquals } from "jsr:@std/assert@1";
import { readAccountBalance } from "./pagbank_transfers.ts";

Deno.test("saldo da conta é sempre real decimal", () => {
  assertEquals(readAccountBalance({ balance: 12 }).cents, 1200);
  assertEquals(readAccountBalance({ balance: 12.5 }).cents, 1250);
  assertEquals(readAccountBalance({ balance: -1.5 }).cents, -150);
  assertEquals(readAccountBalance({ balance: 12.5 }).exact, true);
  const odd = readAccountBalance({ balance: 12.555 });
  assertEquals(odd.exact, false);
  assertEquals(odd.cents, 1256);
  const shaped = readAccountBalance({ amount: { value: 10.5 } });
  assertEquals(shaped.cents, 1050);
  assertEquals(shaped.field, "amount");
});
