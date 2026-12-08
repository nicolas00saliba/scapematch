import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  providerUnavailable,
  clientFailure,
  logProviderFailure,
} from "./pagbank_client_error.ts";

Deno.test("falha do PagBank vira código estável e o log não leva o corpo", () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  const secret = "4111111111111111";
  const body = `cartão ${secret} cpf 04252011000110 token tok_segredo`;
  try {
    const error = new Error(`PagBank 400: ${body}`);
    const failure = clientFailure(error, "provision-venue-wallet");
    assertEquals(failure.status, 502);
    assertEquals(failure.body, { error: providerUnavailable });
    logProviderFailure("settle-charges", error);
  } finally {
    console.error = original;
  }
  const joined = logs.join("\n");
  assert(joined.includes(providerUnavailable));
  assert(joined.includes("provision-venue-wallet"));
  assertEquals(joined.includes(secret), false);
  assertEquals(joined.includes("04252011000110"), false);
  assertEquals(joined.includes("tok_segredo"), false);
  assertEquals(joined.includes("cartão"), false);
  assert(joined.includes('"status":"400"'));
});

Deno.test("o log do PagBank leva só status e código da allowlist", () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  const email = "dono@casa.com";
  const key = "aact_secreto_de_teste";
  const body = JSON.stringify({
    errors: [{
      code: "invalid_object",
      description: `Já existe uma conta com o e-mail ${email} chave ${key}`,
    }],
  });
  try {
    logProviderFailure("provision-venue-wallet", new Error(`PagBank 400: ${body}`));
  } finally {
    console.error = original;
  }
  const parsed = JSON.parse(logs[0]);
  assertEquals(parsed.errors, [{ code: "invalid_object" }]);
  assertEquals("description" in parsed.errors[0], false);
  assertEquals(logs[0].includes("Já existe"), false);
  assertEquals(logs[0].includes(email), false);
  assertEquals(logs[0].includes(key), false);
});

Deno.test("código fora da allowlist não entra no log", () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  const leaked = "dono@casa.com";
  try {
    logProviderFailure(
      "provision-venue-wallet",
      new Error(`PagBank 400: ${
        JSON.stringify({
          errors: [{ code: leaked, description: "segredo livre" }],
        })
      }`),
    );
  } finally {
    console.error = original;
  }
  assertEquals(JSON.parse(logs[0]).errors, [{ code: "unlisted" }]);
  assertEquals(logs[0].includes(leaked), false);
  assertEquals(logs[0].includes("segredo"), false);
});

Deno.test("as funções não devolvem error.message do PagBank", async () => {
  const files = [
    "./pagbank_provision_http.ts",
    "./pagbank_disconnect_http.ts",
    "./pagbank_connect_http.ts",
    "../create-charge/index.ts",
    "../settle-charges/index.ts",
    "../cancel-house-group/index.ts",
    "../configure-venue-fiscal/index.ts",
    "../tokenize-card/index.ts",
    "../invoice-document/index.ts",
    "../pagbank-webhook/index.ts",
  ];
  for (const file of files) {
    const source = await Deno.readTextFile(new URL(file, import.meta.url));
    assert(source.includes("clientFailure"), file);
    assertEquals(source.includes("error.message"), false, file);
    assertEquals(
      /console\s*\.\s*(log|error|info|debug)\s*\(\s*error\s*\)/.test(source),
      false,
      file,
    );
  }
});

Deno.test("erro inesperado devolve internal_error e o log só tem tipo e ref", () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  const secret = "4111111111111111";
  const email = "ana@example.com";
  const raw =
    `cpf 04252011000110 ${email} token tok_segredo Authorization Bearer abc ${secret}`;
  try {
    const error = new TypeError(raw);
    const failure = clientFailure(error, "create-charge");
    assertEquals(failure.status, 500);
    assertEquals(failure.body.error, "internal_error");
    const ref = failure.body.ref ?? "";
    assert(/^[0-9a-f-]{36}$/.test(ref));
    assertEquals(logs.length, 1);
    const parsed = JSON.parse(logs[0]);
    assertEquals(Object.keys(parsed).sort(), ["code", "ref", "scope"]);
    assertEquals(parsed, { scope: "create-charge", code: "TypeError", ref });

    const named = new Error("segredo");
    named.name = email;
    const hidden = clientFailure(named, "tokenize-card");
    assertEquals(JSON.parse(logs[1]), {
      scope: "tokenize-card",
      code: "unknown",
      ref: hidden.body.ref,
    });
  } finally {
    console.error = original;
  }
  const joined = logs.join("\n");
  assertEquals(joined.includes(secret), false);
  assertEquals(joined.includes("04252011000110"), false);
  assertEquals(joined.includes(email), false);
  assertEquals(joined.includes("tok_segredo"), false);
  assertEquals(joined.includes("Bearer"), false);
  assertEquals(joined.includes("Authorization"), false);
});

Deno.test("o log do PagBank leva o código numérico e o campo recusado", () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  const body = JSON.stringify({
    error_messages: [
      {
        code: "40002",
        description: "invalid_parameter",
        parameter_name: "charges[0].splits.receivers[1].account.id",
      },
      {
        code: "40002",
        description: "invalid_parameter",
        parameter_name: "customer.tax_id",
      },
    ],
  });
  try {
    logProviderFailure("create-charge", new Error(`PagBank 400: ${body}`));
  } finally {
    console.error = original;
  }
  const parsed = JSON.parse(logs[0]);
  assertEquals(parsed.status, "400");
  assertEquals(parsed.errors, [
    {
      code: "40002",
      parameter: "charges[0].splits.receivers[1].account.id",
    },
    { code: "40002", parameter: "customer.tax_id" },
  ]);
  assertEquals(logs[0].includes("invalid_parameter"), false);
});

Deno.test("campo e código fora do formato seguro não entram no log", () => {
  const logs: string[] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args.map(String).join(" "));
  };
  const body = JSON.stringify({
    error_messages: [
      {
        code: "4000299999",
        description: "x",
        parameter_name: "dono@casa.com",
      },
      {
        code: "40002",
        description: "x",
        parameter_name: "customer.tax_id.04252011000110",
      },
      {
        code: "40001",
        description: "x",
        parameter_name: "Authorization: Bearer tok_segredo",
      },
    ],
  });
  try {
    logProviderFailure("create-charge", new Error(`PagBank 400: ${body}`));
  } finally {
    console.error = original;
  }
  const parsed = JSON.parse(logs[0]);
  assertEquals(parsed.errors, [
    { code: "unlisted" },
    { code: "40002" },
    { code: "40001" },
  ]);
  assertEquals(logs[0].includes("dono@casa.com"), false);
  assertEquals(logs[0].includes("04252011000110"), false);
  assertEquals(logs[0].includes("tok_segredo"), false);
});
