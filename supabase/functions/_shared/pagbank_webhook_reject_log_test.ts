import { assert, assertEquals } from "jsr:@std/assert@1";
import { describeRejectedNotice } from "./pagbank_webhook_reject_log.ts";

const secret = "segredo-de-teste-com-mais-de-16";

// Exemplo da documentação antiga da PagBank (Content-Length: 85).
const legacyNewline =
  "notificationCode=766B9C-AD4B044B04DA-77742F5FA653-E1AB24\nnotificationType=transaction";
const legacyAmp =
  "notificationCode=093C100E7FA87FA8C0B664B79F8359773B96&notificationType=transaction";

Deno.test("formato antigo com quebra de linha: id, tipo e 85 bytes", () => {
  const log = describeRejectedNotice({
    raw: legacyNewline,
    headers: new Headers({
      "content-type": "application/x-www-form-urlencoded",
    }),
    secret,
  });
  assertEquals(log.notice_format, "legacy_notification");
  assertEquals(log.notice_id, "766B9C-AD4B044B04DA-77742F5FA653-E1AB24");
  assertEquals(log.notice_type, "transaction");
  assertEquals(log.body_bytes, 85);
  assertEquals(log.reason, "missing_signature_header");
  assertEquals(log.notice_environment, "unknown");
  assertEquals(log.content_type, "application/x-www-form-urlencoded");
});

Deno.test("formato antigo com &: id e tipo", () => {
  const log = describeRejectedNotice({
    raw: legacyAmp,
    headers: new Headers({ "x-authenticity-token": "abc" }),
    secret,
  });
  assertEquals(log.notice_format, "legacy_notification");
  assertEquals(log.notice_id, "093C100E7FA87FA8C0B664B79F8359773B96");
  assertEquals(log.notice_type, "transaction");
  assertEquals(log.reason, "signature_mismatch");
  assertEquals(log.signature_header_length, 3);
});

Deno.test("JSON do pedido em produção: id do pedido e status da cobrança", () => {
  const raw = JSON.stringify({
    id: "ORDE_F87334AC-BB8B-42E2-AA85-8579F70AA328",
    customer: {
      name: "Jose",
      email: "jose@example.com",
      tax_id: "12345678909",
    },
    charges: [{
      id: "CHAR_F1F10115-09F4-4560-85F5-A828D9F96300",
      status: "PAID",
      links: [{ href: "https://api.pagseguro.com/charges/CHAR_F1F10115" }],
    }],
  });
  const log = describeRejectedNotice({
    raw,
    headers: new Headers({
      "content-type": "application/json; charset=utf-8",
      "x-authenticity-token": "f".repeat(64),
      "x-product-origin": "ORDER",
    }),
    secret,
  });
  assertEquals(log.notice_format, "order_json");
  assertEquals(log.notice_id, "ORDE_F87334AC-BB8B-42E2-AA85-8579F70AA328");
  assertEquals(log.notice_type, "PAID");
  assertEquals(log.notice_environment, "production");
  assertEquals(log.product_origin, "ORDER");
  assertEquals(log.content_type, "application/json");
  const text = JSON.stringify(log);
  assert(!text.includes("jose@example.com"));
  assert(!text.includes("12345678909"));
  assert(!text.includes("Jose"));
  assert(!text.includes("f".repeat(64)));
  assert(!text.includes(secret));
});

Deno.test("JSON com link de sandbox indica sandbox", () => {
  const raw = JSON.stringify({
    id: "ORDE_11111111-2222-3333-4444-555555555555",
    links: [{ href: "https://sandbox.api.pagseguro.com/orders/ORDE_11111111" }],
  });
  const log = describeRejectedNotice({
    raw,
    headers: new Headers(),
    secret,
  });
  assertEquals(log.notice_environment, "sandbox");
});

Deno.test("ids e tipos fora do formato não entram no log", () => {
  const raw = JSON.stringify({
    id: "cliente jose@example.com",
    status: "pago <script>",
  });
  const log = describeRejectedNotice({ raw, headers: new Headers(), secret });
  assertEquals(log.notice_id, null);
  assertEquals(log.notice_type, null);
  const legacy = describeRejectedNotice({
    raw:
      "notificationCode=abc%40example.com&notificationType=a%20b&token_api=SEGREDO123",
    headers: new Headers(),
    secret,
  });
  assertEquals(legacy.notice_id, null);
  assertEquals(legacy.notice_type, null);
  assert(!JSON.stringify(legacy).includes("SEGREDO123"));
});

Deno.test("motivo: segredo ausente ou curto, corpo vazio", () => {
  const none = describeRejectedNotice({
    raw: "{}",
    headers: new Headers(),
    secret: "",
  });
  assertEquals(none.reason, "secret_missing");
  const short = describeRejectedNotice({
    raw: "{}",
    headers: new Headers(),
    secret: "curto",
  });
  assertEquals(short.reason, "secret_too_short");
  const empty = describeRejectedNotice({
    raw: "",
    headers: new Headers(),
    secret,
  });
  assertEquals(empty.notice_format, "empty");
  assertEquals(empty.body_bytes, 0);
});

Deno.test("o webhook registra a recusa antes de responder 401", async () => {
  const source = await Deno.readTextFile(
    new URL("../pagbank-webhook/index.ts", import.meta.url),
  );
  const at = source.indexOf(
    "if (!await pagbankSignatureMatches(header, expected, raw))",
  );
  assert(at > 0);
  const block = source.slice(at, at + 200);
  assert(block.includes("logSignatureRejected(raw, req.headers, expected)"));
  assert(block.indexOf("logSignatureRejected") < block.indexOf("401"));
});
