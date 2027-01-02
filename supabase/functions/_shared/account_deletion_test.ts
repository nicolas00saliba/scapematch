import { assertEquals } from "jsr:@std/assert";
import {
  blockersFromMessage,
  type DeleteAccountDeps,
  handleDeleteAccount,
} from "./account_deletion.ts";

const env = { get: (_: string) => undefined };

function request(body: unknown, auth = "Bearer token"): Request {
  return new Request("https://x.test/delete-account", {
    method: "POST",
    headers: { authorization: auth, "content-type": "application/json" },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

function deps(over: Partial<DeleteAccountDeps> = {}) {
  const calls: string[] = [];
  const base: DeleteAccountDeps = {
    env,
    anonymize: (c) => {
      calls.push(`anonymize:${c}`);
      return Promise.resolve({ userId: "u1" });
    },
    removeLogin: (id) => {
      calls.push(`remove:${id}`);
      return Promise.resolve();
    },
    ...over,
  };
  return { base, calls };
}

Deno.test("sem token não chama nada", async () => {
  const { base, calls } = deps();
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }, ""), base);
  assertEquals(res.status, 401);
  assertEquals(calls, []);
});

Deno.test("só POST", async () => {
  const { base } = deps();
  const res = await handleDeleteAccount(
    new Request("https://x.test/", { method: "GET" }),
    base,
  );
  assertEquals(res.status, 405);
});

Deno.test("sem a palavra EXCLUIR não apaga", async () => {
  const { base, calls } = deps();
  for (const body of [{}, { confirm: "excluir" }, { confirm: 1 }, "x{"]) {
    const res = await handleDeleteAccount(request(body), base);
    assertEquals(res.status, 400);
  }
  assertEquals(calls, []);
});

Deno.test("anonimiza primeiro e depois tira o login", async () => {
  const { base, calls } = deps();
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), base);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true });
  assertEquals(calls, ["anonymize:EXCLUIR", "remove:u1"]);
});

Deno.test("impeditivo volta 409 com os motivos e não tira o login", async () => {
  const { base, calls } = deps({
    anonymize: () =>
      Promise.reject(new Error("account_blocked: upcoming_session,open_payment")),
  });
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), base);
  assertEquals(res.status, 409);
  assertEquals(await res.json(), {
    error: "account_blocked",
    blockers: ["upcoming_session", "open_payment"],
  });
  assertEquals(calls, []);
});

Deno.test("motivo desconhecido na mensagem é descartado", () => {
  assertEquals(blockersFromMessage("account_blocked: owns_venue,drop_table"), [
    "owns_venue",
  ]);
  assertEquals(blockersFromMessage("outra coisa"), null);
});

Deno.test("falha ao tirar o login devolve 500 sem vazar a mensagem", async () => {
  const { base } = deps({
    removeLogin: () => Promise.reject(new Error("segredo-interno-123")),
  });
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), base);
  assertEquals(res.status, 500);
  const text = await res.text();
  assertEquals(text.includes("segredo-interno"), false);
});

Deno.test("JWT inválido volta 401", async () => {
  const { base } = deps({
    anonymize: () => Promise.reject(new Error("not authenticated")),
  });
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), base);
  assertEquals(res.status, 401);
});

Deno.test("apaga as fotos antes de tirar o login", async () => {
  const { base, calls } = deps({});
  const withAvatars: DeleteAccountDeps = {
    ...base,
    removeAvatars: (id) => {
      calls.push(`avatars:${id}`);
      return Promise.resolve();
    },
  };
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), withAvatars);
  assertEquals(res.status, 200);
  assertEquals(calls, ["anonymize:EXCLUIR", "avatars:u1", "remove:u1"]);
});

Deno.test("falha ao apagar as fotos não tira o login e pede repetição", async () => {
  const { base, calls } = deps({});
  const withAvatars: DeleteAccountDeps = {
    ...base,
    removeAvatars: () => Promise.reject(new Error("storage-fora")),
  };
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), withAvatars);
  assertEquals(res.status, 500);
  assertEquals(await res.json(), { error: "indisponivel" });
  assertEquals(calls, ["anonymize:EXCLUIR"]);
});

Deno.test("marca a fila de limpeza depois de apagar as fotos", async () => {
  const { base, calls } = deps({});
  const full: DeleteAccountDeps = {
    ...base,
    removeAvatars: (id) => {
      calls.push(`avatars:${id}`);
      return Promise.resolve();
    },
    markAvatarsCleaned: (id) => {
      calls.push(`clean:${id}`);
      return Promise.resolve();
    },
  };
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), full);
  assertEquals(res.status, 200);
  assertEquals(calls, ["anonymize:EXCLUIR", "avatars:u1", "clean:u1", "remove:u1"]);
});

Deno.test("falha ao marcar a fila não impede a exclusão", async () => {
  const { base, calls } = deps({});
  const full: DeleteAccountDeps = {
    ...base,
    removeAvatars: (id) => {
      calls.push(`avatars:${id}`);
      return Promise.resolve();
    },
    markAvatarsCleaned: () => Promise.reject(new Error("rpc ausente")),
  };
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), full);
  assertEquals(res.status, 200);
  assertEquals(calls, ["anonymize:EXCLUIR", "avatars:u1", "remove:u1"]);
});

Deno.test("fotos que falham não chegam a marcar a fila", async () => {
  const { base, calls } = deps({});
  const full: DeleteAccountDeps = {
    ...base,
    removeAvatars: () => Promise.reject(new Error("storage-fora")),
    markAvatarsCleaned: (id) => {
      calls.push(`clean:${id}`);
      return Promise.resolve();
    },
  };
  const res = await handleDeleteAccount(request({ confirm: "EXCLUIR" }), full);
  assertEquals(res.status, 500);
  assertEquals(calls, ["anonymize:EXCLUIR"]);
});
