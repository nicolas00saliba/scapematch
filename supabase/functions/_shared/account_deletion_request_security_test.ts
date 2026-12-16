import { assertEquals } from "jsr:@std/assert";
import {
  clientIp,
  deletionAck,
  deletionConfirmUrl,
  deletionEmailHourLimit,
  deletionIpHourLimit,
  deletionRate,
  handleDeletionRequest,
  hashDeletionToken,
  type DeletionRequestDeps,
} from "./account_deletion_request.ts";

const env = { get: (_: string) => undefined };

function post(body: unknown, headers: Record<string, string> = {}): Request {
  return new Request("https://x.test/request-account-deletion", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      origin: "https://escapematch.com.br",
      ...headers,
    },
    body: JSON.stringify(body),
  });
}

Deno.test("o token guardado é o hash, não o segredo", async () => {
  const token = "abcDEF123";
  const hash = await hashDeletionToken(token);
  assertEquals(hash.length, 64);
  assertEquals(hash.includes(token), false);
  assertEquals(await hashDeletionToken(token), hash);
});

Deno.test("o limite olha e-mail e IP", () => {
  assertEquals(deletionRate({ email: 0, ip: 0 }), "ok");
  assertEquals(
    deletionRate({ email: deletionEmailHourLimit - 1, ip: deletionIpHourLimit - 1 }),
    "ok",
  );
  assertEquals(deletionRate({ email: deletionEmailHourLimit, ip: 0 }), "limited");
  assertEquals(deletionRate({ email: 0, ip: deletionIpHourLimit }), "limited");
});

Deno.test("o link leva o token no fragmento", () => {
  assertEquals(
    deletionConfirmUrl("https://escapematch.com.br/", "segredo"),
    "https://escapematch.com.br/excluir-conta/confirmar#segredo",
  );
});

Deno.test("o IP vem do cabeçalho da borda", () => {
  const req = new Request("https://x.test/", {
    headers: {
      "cf-connecting-ip": "203.0.113.8",
      "x-forwarded-for": "198.51.100.2, 203.0.113.8",
    },
  });
  assertEquals(clientIp(req), "203.0.113.8");
  const forwarded = new Request("https://x.test/", {
    headers: { "x-forwarded-for": " 198.51.100.2 , 203.0.113.8" },
  });
  assertEquals(clientIp(forwarded), "198.51.100.2");
});

Deno.test("acima do limite não grava e a resposta não muda com o e-mail", async () => {
  const recorded: string[] = [];
  const deps: DeletionRequestDeps = {
    env,
    record: (email) => {
      recorded.push(email);
      return Promise.resolve("created");
    },
    rateOf: () => Promise.resolve({ email: deletionEmailHourLimit, ip: 0 }),
  };
  const first = await handleDeletionRequest(
    post({ email: "ana@casa.com", confirm: "EXCLUIR" }),
    deps,
  );
  const second = await handleDeletionRequest(
    post({ email: "outro@casa.com", confirm: "EXCLUIR" }),
    deps,
  );
  assertEquals(first.status, 429);
  assertEquals(second.status, 429);
  const firstBody = await first.json();
  const secondBody = await second.json();
  assertEquals(firstBody, { error: "limite" });
  assertEquals(secondBody, firstBody);
  assertEquals(recorded, []);
});

Deno.test("dois e-mails válidos recebem o mesmo corpo", async () => {
  const deps: DeletionRequestDeps = {
    env,
    record: () => Promise.resolve("created"),
  };
  const ana = await handleDeletionRequest(
    post({ email: "ana@casa.com", confirm: "EXCLUIR" }),
    deps,
  );
  const outro = await handleDeletionRequest(
    post({ email: "outro@casa.com", confirm: "EXCLUIR" }),
    deps,
  );
  assertEquals(await ana.json(), deletionAck);
  assertEquals(await outro.json(), deletionAck);
});

Deno.test("o clique inválido, repetido ou vencido dá a mesma recusa", async () => {
  const deps: DeletionRequestDeps = {
    env,
    record: () => Promise.resolve("created"),
    consume: () => Promise.resolve(null),
  };
  const res = await handleDeletionRequest(post({ token: "usado" }), deps);
  assertEquals(res.status, 400);
  assertEquals(await res.json(), { error: "link_invalido" });
});

Deno.test("o clique confirma uma vez e avisa a equipe", async () => {
  const steps: string[] = [];
  const deps: DeletionRequestDeps = {
    env,
    record: () => Promise.resolve("created"),
    consume: () =>
      Promise.resolve({
        email: "ana@casa.com",
        finish: () => {
          steps.push("finish");
          return Promise.resolve();
        },
        rollback: () => {
          steps.push("rollback");
          return Promise.resolve();
        },
      }),
    notifyTeam: (email) => {
      steps.push(`mail:${email}`);
      return Promise.resolve("sent");
    },
  };
  const res = await handleDeletionRequest(post({ token: "novo" }), deps);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), deletionAck);
  assertEquals(steps, ["mail:ana@casa.com", "finish"]);
});

Deno.test("se o aviso à equipe falha, o link volta a valer", async () => {
  const steps: string[] = [];
  const deps: DeletionRequestDeps = {
    env,
    record: () => Promise.resolve("created"),
    consume: () =>
      Promise.resolve({
        email: "ana@casa.com",
        finish: () => {
          steps.push("finish");
          return Promise.resolve();
        },
        rollback: () => {
          steps.push("rollback");
          return Promise.resolve();
        },
      }),
    notifyTeam: () => Promise.resolve("failed"),
  };
  const res = await handleDeletionRequest(post({ token: "novo" }), deps);
  assertEquals(res.status, 500);
  assertEquals(steps, ["rollback"]);
});
