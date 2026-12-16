import { assertEquals } from "jsr:@std/assert";
import {
  handleDeletionRequest,
  normalizeDeletionEmail,
  type DeletionRequestDeps,
} from "./account_deletion_request.ts";

const env = { get: (_: string) => undefined };

function request(body: unknown, method = "POST"): Request {
  return new Request("https://x.test/request-account-deletion", {
    method,
    headers: {
      "content-type": "application/json",
      origin: "https://escapematch.com.br",
    },
    body: method === "GET" || method === "OPTIONS"
      ? undefined
      : JSON.stringify(body),
  });
}

function deps(over: Partial<DeletionRequestDeps> = {}) {
  const calls: string[] = [];
  const base: DeletionRequestDeps = {
    env,
    record: (email) => {
      calls.push(email);
      return Promise.resolve("created");
    },
    ...over,
  };
  return { base, calls };
}

Deno.test("e-mail normalizado", () => {
  assertEquals(normalizeDeletionEmail("  Ana@Casa.com "), "ana@casa.com");
  assertEquals(normalizeDeletionEmail("sem-arroba"), null);
  assertEquals(normalizeDeletionEmail(""), null);
});

Deno.test("exige EXCLUIR e não grava isca", async () => {
  const { base, calls } = deps();
  const ruim = await handleDeletionRequest(
    request({ email: "ana@casa.com", confirm: "apagar" }),
    base,
  );
  assertEquals(ruim.status, 400);
  const isca = await handleDeletionRequest(
    request({ email: "ana@casa.com", confirm: "EXCLUIR", company: "bot" }),
    base,
  );
  assertEquals(isca.status, 400);
  assertEquals(calls, []);
});

Deno.test("grava o e-mail e responde ok", async () => {
  const { base, calls } = deps();
  const res = await handleDeletionRequest(
    request({ email: "Ana@Casa.com", confirm: "EXCLUIR", company: "" }),
    base,
  );
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true });
  assertEquals(calls, ["ana@casa.com"]);
});

Deno.test("falha ao gravar não confirma o pedido", async () => {
  const { base } = deps({
    record: () => Promise.reject(new Error("banco")),
  });
  const res = await handleDeletionRequest(
    request({ email: "ana@casa.com", confirm: "EXCLUIR" }),
    base,
  );
  assertEquals(res.status, 500);
});
