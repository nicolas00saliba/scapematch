import {
  handlePartnerMetricsApi,
  sha256Hex,
  stripPii,
  type MetricsStore,
} from "./partner_metrics_api.ts";

const env = {
  get(name: string) {
    if (name === "SUPABASE_URL") return "https://example.supabase.co";
    return undefined;
  },
};

const sample = {
  venue_id: "c1a00000-0000-4000-8000-000000000001",
  from: "2026-12-01",
  to: "2026-12-28",
  summary: {
    venue_views: 10,
    booking_clicks: 3,
    groups_created: 2,
    email: "jogador@example.com",
    user_id: "should-not-leak",
  },
  funnel: [{ step: "venue_views", count: 10 }],
  daily: [],
  rooms: [{ room_id: "r1", name: "Sala A", conversion: 0.2 }],
  events: [{ news_id: "n1", title: "Evento", clicks: 4 }],
  display_name: "Jogador",
};

function storeFor(validHash: string, revoked = false): MetricsStore {
  return {
    async metricsForKeyHash(keyHash) {
      if (revoked || keyHash !== validHash) {
        throw new Error("chave invalida");
      }
      return structuredClone(sample);
    },
  };
}

function req(
  path: string,
  init: RequestInit & { key?: string } = {},
): Request {
  const headers = new Headers(init.headers);
  if (init.key) headers.set("Authorization", `Bearer ${init.key}`);
  headers.set("Origin", "https://parceiro.escapematch.com.br");
  return new Request(`https://example.supabase.co/functions/v1/${path}`, {
    ...init,
    headers,
  });
}

Deno.test("REST recusa chave ausente, inválida e revogada", async () => {
  const key = "emk_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
  const hash = await sha256Hex(key);
  const missing = await handlePartnerMetricsApi(
    req("partner-metrics-api/metrics?from=2026-12-01&to=2026-12-28"),
    { env, store: storeFor(hash), today: () => "2026-12-28" },
  );
  if (missing.status !== 401) {
    throw new Error(`ausente deveria 401, veio ${missing.status}`);
  }

  const invalid = await handlePartnerMetricsApi(
    req("partner-metrics-api/metrics?from=2026-12-01&to=2026-12-28", {
      key: "emk_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    }),
    { env, store: storeFor(hash), today: () => "2026-12-28" },
  );
  if (invalid.status !== 401) {
    throw new Error(`inválida deveria 401, veio ${invalid.status}`);
  }

  const revoked = await handlePartnerMetricsApi(
    req("partner-metrics-api/metrics?from=2026-12-01&to=2026-12-28", { key }),
    { env, store: storeFor(hash, true), today: () => "2026-12-28" },
  );
  if (revoked.status !== 401) {
    throw new Error(`revogada deveria 401, veio ${revoked.status}`);
  }
});

Deno.test("REST devolve métricas agregadas sem PII e aceita período vazio", async () => {
  const key = "emk_cccccccccccccccccccccccccccccccccccccccccccccccc";
  const hash = await sha256Hex(key);
  const emptyStore: MetricsStore = {
    async metricsForKeyHash() {
      return {
        venue_id: sample.venue_id,
        from: "2020-01-01",
        to: "2020-01-02",
        summary: { venue_views: 0, groups_created: 0 },
        funnel: [],
        daily: [],
        rooms: [],
        events: [],
      };
    },
  };
  const empty = await handlePartnerMetricsApi(
    req("partner-metrics-api/metrics?from=2020-01-01&to=2020-01-02&granularity=day", {
      key,
    }),
    { env, store: emptyStore, today: () => "2026-12-28" },
  );
  const emptyBody = await empty.json();
  if (empty.status !== 200 || emptyBody.summary.venue_views !== 0) {
    throw new Error("período vazio deveria zerar");
  }

  const ok = await handlePartnerMetricsApi(
    req("partner-metrics-api/metrics?from=2026-12-01&to=2026-12-28&granularity=day", {
      key,
    }),
    { env, store: storeFor(hash), today: () => "2026-12-28" },
  );
  const body = await ok.json();
  const text = JSON.stringify(body);
  if (ok.status !== 200) throw new Error("REST válido falhou");
  if (text.includes("email") || text.includes("user_id") || text.includes("display_name")) {
    throw new Error(`PII vazou: ${text}`);
  }
  if (body.summary.venue_views !== 10) throw new Error("resumo incompleto");
});

Deno.test("MCP initialize, tools/list e tools/call no formato JSON-RPC", async () => {
  const key = "emk_dddddddddddddddddddddddddddddddddddddddddddddddd";
  const hash = await sha256Hex(key);
  const deps = { env, store: storeFor(hash), today: () => "2026-12-28" };

  const init = await handlePartnerMetricsApi(
    req("partner-metrics-api/mcp", {
      method: "POST",
      key,
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 1,
        method: "initialize",
        params: {
          protocolVersion: "2025-03-26",
          capabilities: {},
          clientInfo: { name: "claude", version: "1" },
        },
      }),
    }),
    deps,
  );
  const initBody = await init.json();
  if (initBody.result?.serverInfo?.name !== "escapematch-partner-metrics") {
    throw new Error("initialize fora do formato MCP");
  }

  const listed = await handlePartnerMetricsApi(
    req("partner-metrics-api/mcp", {
      method: "POST",
      key,
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ jsonrpc: "2.0", id: 2, method: "tools/list" }),
    }),
    deps,
  );
  const listBody = await listed.json();
  const names = (listBody.result?.tools ?? []).map((tool: { name: string }) => tool.name);
  for (const needed of [
    "get_venue_metrics_summary",
    "get_venue_funnel",
    "get_venue_rooms_performance",
    "get_venue_events_performance",
  ]) {
    if (!names.includes(needed)) throw new Error(`faltou ferramenta ${needed}`);
  }

  const called = await handlePartnerMetricsApi(
    req("partner-metrics-api/mcp", {
      method: "POST",
      key,
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 3,
        method: "tools/call",
        params: {
          name: "get_venue_funnel",
          arguments: { from: "2026-12-01", to: "2026-12-28" },
        },
      }),
    }),
    deps,
  );
  const callBody = await called.json();
  const text = callBody.result?.content?.[0]?.text ?? "";
  if (!text.includes("funnel")) throw new Error("tools/call sem funil");
  if (text.includes("email") || JSON.stringify(callBody).includes("user_id")) {
    throw new Error("MCP vazou PII");
  }
});

Deno.test("stripPii tira campos pessoais em qualquer nível", () => {
  const cleaned = stripPii({
    summary: { venue_views: 1, email: "a@b.c" },
    nested: [{ user_id: "x", count: 2 }],
  }) as { summary: Record<string, unknown>; nested: Array<Record<string, unknown>> };
  if ("email" in cleaned.summary || "user_id" in cleaned.nested[0]) {
    throw new Error("stripPii falhou");
  }
});
