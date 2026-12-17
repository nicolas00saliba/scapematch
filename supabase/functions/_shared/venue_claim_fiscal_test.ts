import { assertEquals } from "jsr:@std/assert@1";
import { claimFiscalFromBody, claimFiscalRpc } from "./venue_claim.ts";

Deno.test("o pedido manual normaliza os dados fiscais da ficha", () => {
  const fiscal = claimFiscalFromBody({
    document_number: "19.000.000/0001-91",
    phone: "(41) 98888-1001",
    postal_code: "80010-000",
    income_value: "8000",
    address_number: " 120 ",
  });
  assertEquals(fiscal, {
    document: "19000000000191",
    phone: "41988881001",
    postalCode: "80010000",
    income: 8000,
    addressNumber: "120",
  });
  assertEquals(claimFiscalRpc(fiscal), {
    p_document: "19000000000191",
    p_phone: "41988881001",
    p_postal_code: "80010000",
    p_income: 8000,
    p_address_number: "120",
  });
});

Deno.test("dado fiscal inválido não entra no pedido", () => {
  assertEquals(
    claimFiscalFromBody({
      document_number: "123",
      phone: "999",
      postal_code: "123",
      income_value: 0,
      address_number: "   ",
    }),
    {
      document: null,
      phone: null,
      postalCode: null,
      income: null,
      addressNumber: null,
    },
  );
});
