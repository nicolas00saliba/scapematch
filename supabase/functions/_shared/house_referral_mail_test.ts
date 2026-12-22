import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  handleHouseReferralMail,
  publicReferralText,
  referralContactEmail,
  referralMailAttemptLimit,
  type ReferralMailRow,
  referralMailText,
  referralProgramUrl,
  sendQueuedReferralMail,
} from "./house_referral_mail.ts";

type Stored = ReferralMailRow & { status: string; error: string };

function queue(seed: Stored[]) {
  const rows = seed.map((row) => ({ ...row }));
  const calls: string[] = [];
  return {
    rows,
    calls,
    claim(limit: number): Promise<ReferralMailRow[]> {
      const ready = rows.filter((row) =>
        row.attempts < referralMailAttemptLimit &&
        (row.status === "pending" || row.status === "error")
      ).slice(0, limit);
      for (const row of ready) {
        row.status = "sending";
        row.attempts += 1;
      }
      return Promise.resolve(ready.map((row) => ({ ...row })));
    },
    finish(id: string, ok: boolean, error: string): Promise<void> {
      const row = rows.find((item) => item.id === id);
      if (!row || row.status !== "sending") return Promise.resolve();
      row.status = ok ? "sent" : "error";
      row.error = error;
      return Promise.resolve();
    },
    fetchFn(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
      calls.push(String(input));
      const body = JSON.parse(String(init?.body ?? "{}")) as { text?: string };
      if ((body.text ?? "").includes("12345678901")) {
        throw new Error("documento completo no e-mail");
      }
      if ((body.text ?? "").includes("123e4567-e89b-12d3-a456-426614174000")) {
        throw new Error("chave Pix completa no e-mail");
      }
      return Promise.resolve(new Response("ok", { status: 200 }));
    },
  };
}

const row = (over: Partial<Stored> = {}): Stored => ({
  id: "mail-1",
  kind: "joined",
  subject: "A casa que você indicou entrou na EscapeMatch",
  body:
    "A casa foi aprovada. Documento 12345678901. Chave 123e4567-e89b-12d3-a456-426614174000.",
  to_email: "ana@example.com",
  attempts: 0,
  status: "pending",
  error: "",
  ...over,
});

Deno.test("o texto público fica com o final e o link do programa", () => {
  const text = publicReferralText(row().body);
  assert(text.includes("final 8901"));
  assert(text.includes("final 4000"));
  assert(!text.includes("12345678901"));
  assert(!text.includes("123e4567-e89b-12d3-a456-426614174000"));
  assert(text.includes(referralProgramUrl));
});

Deno.test("o resumo mensal diz como parar de receber", () => {
  const text = referralMailText(
    "monthly",
    "Este é o resumo do período. Valores e prazos podem mudar.",
  );
  assert(text.includes("Para parar de receber este resumo mensal"));
  assert(text.includes(referralContactEmail));
  assert(text.includes("responda este e-mail"));
  assert(text.includes(referralProgramUrl));
  const joined = referralMailText("joined", "A casa foi aprovada.");
  assert(!joined.includes("parar de receber"));
  assert(!joined.includes(referralContactEmail));
});

Deno.test("o envio do resumo mensal leva a linha de saída", async () => {
  const store = queue([
    row({
      kind: "monthly",
      subject: "Resumo da sua indicação na EscapeMatch",
      body: "Este é o resumo do período. Valores e prazos podem mudar.",
    }),
  ]);
  let sent = "";
  const env = {
    get(name: string) {
      if (name === "RESEND_API_KEY") return "re_test";
      if (name === "CLAIM_MAIL_FROM") {
        return "EscapeMatch <oi@escapematch.com.br>";
      }
      return "";
    },
  };
  const result = await sendQueuedReferralMail({
    env,
    fetchFn: (_input, init) => {
      const body = JSON.parse(String(init?.body ?? "{}")) as { text?: string };
      sent = body.text ?? "";
      return Promise.resolve(new Response("ok", { status: 200 }));
    },
    claim: (limit) => store.claim(limit),
    finish: (id, ok, error) => store.finish(id, ok, error),
  });
  assertEquals(result, { claimed: 1, sent: 1, failed: 0 });
  assert(sent.includes(referralContactEmail));
  assert(sent.includes("Para parar de receber este resumo mensal"));
});

Deno.test("o claim em andamento não entrega a mesma linha de novo", async () => {
  const store = queue([row()]);
  const env = {
    get(name: string) {
      if (name === "RESEND_API_KEY") return "re_test";
      if (name === "CLAIM_MAIL_FROM") {
        return "EscapeMatch <oi@escapematch.com.br>";
      }
      return "";
    },
  };
  const first = await sendQueuedReferralMail({
    env,
    fetchFn: store.fetchFn,
    claim: (limit) => store.claim(limit),
    finish: (id, ok, error) => store.finish(id, ok, error),
  });
  const second = await sendQueuedReferralMail({
    env,
    fetchFn: store.fetchFn,
    claim: (limit) => store.claim(limit),
    finish: (id, ok, error) => store.finish(id, ok, error),
  });
  assertEquals(first, { claimed: 1, sent: 1, failed: 0 });
  assertEquals(second, { claimed: 0, sent: 0, failed: 0 });
  assertEquals(store.calls.length, 1);
  assertEquals(store.rows[0].status, "sent");
});

Deno.test("falha do provedor marca erro e não conta como enviado", async () => {
  const store = queue([row({ body: "A casa foi aprovada." })]);
  const env = {
    get(name: string) {
      if (name === "RESEND_API_KEY") return "re_test";
      if (name === "CLAIM_MAIL_FROM") {
        return "EscapeMatch <oi@escapematch.com.br>";
      }
      return "";
    },
  };
  const result = await sendQueuedReferralMail({
    env,
    fetchFn: () => Promise.resolve(new Response("no", { status: 500 })),
    claim: (limit) => store.claim(limit),
    finish: (id, ok, error) => store.finish(id, ok, error),
  });
  assertEquals(result, { claimed: 1, sent: 0, failed: 1 });
  assertEquals(store.rows[0].status, "error");
  assertEquals(store.rows[0].error, "failed");
  assertEquals(store.rows[0].attempts, 1);
});

Deno.test("depois do limite o claim não pede outro envio", async () => {
  const store = queue([
    row({ attempts: referralMailAttemptLimit, status: "error" }),
  ]);
  let fetches = 0;
  const result = await sendQueuedReferralMail({
    env: { get: () => "" },
    fetchFn: () => {
      fetches += 1;
      return Promise.resolve(new Response("ok", { status: 200 }));
    },
    claim: (limit) => store.claim(limit),
    finish: (id, ok, error) => store.finish(id, ok, error),
  });
  assertEquals(result.claimed, 0);
  assertEquals(fetches, 0);
});

Deno.test("sem o segredo a função não envia", async () => {
  const response = await handleHouseReferralMail(
    new Request("https://example.test/house-referral-mail", { method: "POST" }),
    { env: { get: () => "segredo" } },
  );
  assertEquals(response.status, 401);
});
