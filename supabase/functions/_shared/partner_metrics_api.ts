/// API REST + MCP somente leitura das métricas da casa.
/// A chave vai em Authorization: Bearer. Só o SHA-256 chega ao banco.

import { corsHeadersFor, type EnvLike } from "./http.ts";

export type MetricsQuery = {
  from: string;
  to: string;
  granularity: "day";
};

export type MetricsStore = {
  metricsForKeyHash(
    keyHash: string,
    from: string,
    to: string,
  ): Promise<Record<string, unknown>>;
};

export type MetricsDeps = {
  env: EnvLike;
  store: MetricsStore;
  today?: () => string;
};

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const PII_KEYS = [
  "email",
  "user_id",
  "display_name",
  "phone",
  "cpf",
  "document_number",
  "player_id",
];

const TOOLS = [
  {
    name: "get_venue_metrics_summary",
    description:
      "Resumo agregado da casa no período: visualizações, cliques, reservas, check-ins, conversão e receita.",
    inputSchema: periodSchema(),
  },
  {
    name: "get_venue_funnel",
    description:
      "Funil da parceria: visualizações, cliques em Novidades, cliques de reserva, grupos, confirmados e check-ins.",
    inputSchema: periodSchema(),
  },
  {
    name: "get_venue_rooms_performance",
    description:
      "Desempenho por sala: visualizações, cliques de reserva, grupos, check-ins e conversão.",
    inputSchema: periodSchema(),
  },
  {
    name: "get_venue_events_performance",
    description:
      "Conteúdos e eventos publicados no período, com cliques e conversão.",
    inputSchema: periodSchema(),
  },
] as const;

function periodSchema() {
  return {
    type: "object",
    properties: {
      from: { type: "string", description: "Início YYYY-MM-DD" },
      to: { type: "string", description: "Fim YYYY-MM-DD" },
    },
  };
}

export async function sha256Hex(raw: string): Promise<string> {
  const bytes = new TextEncoder().encode(raw);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export function bearerToken(req: Request): string | null {
  const header = req.headers.get("Authorization") ?? "";
  const match = /^Bearer\s+(\S+)$/i.exec(header.trim());
  return match?.[1] ?? null;
}

export function parsePeriod(
  fromRaw: string | null,
  toRaw: string | null,
  today: string,
): MetricsQuery | { error: string } {
  const to = (toRaw && toRaw.trim()) || today;
  const from = (fromRaw && fromRaw.trim()) || shiftDate(to, -29);
  if (!DATE.test(from) || !DATE.test(to)) {
    return { error: "periodo invalido" };
  }
  if (to < from) return { error: "periodo invalido" };
  return { from, to, granularity: "day" };
}

function shiftDate(iso: string, days: number): string {
  const [y, m, d] = iso.split("-").map(Number);
  const utc = Date.UTC(y, m - 1, d + days);
  return new Date(utc).toISOString().slice(0, 10);
}

export function stripPii(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(stripPii);
  if (value && typeof value === "object") {
    const out: Record<string, unknown> = {};
    for (const [key, item] of Object.entries(value as Record<string, unknown>)) {
      if (PII_KEYS.includes(key)) continue;
      out[key] = stripPii(item);
    }
    return out;
  }
  return value;
}

export function metricsHeaders(req: Request, env: EnvLike): Record<string, string> {
  return {
    ...corsHeadersFor(req, env),
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type, accept, mcp-session-id, mcp-protocol-version",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  };
}

function jsonResponse(
  body: unknown,
  status: number,
  req: Request,
  env: EnvLike,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...metricsHeaders(req, env),
      "Content-Type": "application/json",
    },
  });
}

function rpcError(
  id: unknown,
  code: number,
  message: string,
  req: Request,
  env: EnvLike,
  status = 200,
): Response {
  return jsonResponse(
    { jsonrpc: "2.0", id: id ?? null, error: { code, message } },
    status,
    req,
    env,
  );
}

function rpcResult(
  id: unknown,
  result: unknown,
  req: Request,
  env: EnvLike,
): Response {
  return jsonResponse({ jsonrpc: "2.0", id, result }, 200, req, env);
}

function pathOf(req: Request): string {
  const url = new URL(req.url);
  return url.pathname.replace(/\/+$/, "");
}

function isMcpPath(path: string): boolean {
  return path.endsWith("/mcp") || path.endsWith("/partner-metrics-api/mcp");
}

function isMetricsPath(path: string): boolean {
  return (
    path.endsWith("/metrics") ||
    path.endsWith("/partner-metrics-api") ||
    path.endsWith("/partner-metrics-api/metrics")
  );
}

async function loadMetrics(
  req: Request,
  deps: MetricsDeps,
  fromRaw: string | null,
  toRaw: string | null,
): Promise<
  | { ok: true; metrics: Record<string, unknown>; query: MetricsQuery }
  | { ok: false; status: number; error: string }
> {
  const token = bearerToken(req);
  if (!token) return { ok: false, status: 401, error: "chave ausente" };
  const today = (deps.today ?? defaultToday)();
  const period = parsePeriod(fromRaw, toRaw, today);
  if ("error" in period) return { ok: false, status: 400, error: period.error };
  try {
    const hash = await sha256Hex(token);
    const raw = await deps.store.metricsForKeyHash(hash, period.from, period.to);
    const metrics = stripPii(raw) as Record<string, unknown>;
    return { ok: true, metrics, query: period };
  } catch (error) {
    const message = error instanceof Error ? error.message : "falha";
    if (message.includes("limite")) {
      return { ok: false, status: 429, error: "limite da chave" };
    }
    return { ok: false, status: 401, error: "chave invalida" };
  }
}

function defaultToday(): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Sao_Paulo",
  }).format(new Date());
}

function sliceTool(
  name: string,
  metrics: Record<string, unknown>,
): unknown {
  switch (name) {
    case "get_venue_metrics_summary":
      return {
        venue_id: metrics.venue_id,
        from: metrics.from,
        to: metrics.to,
        summary: metrics.summary,
        daily: metrics.daily,
      };
    case "get_venue_funnel":
      return {
        venue_id: metrics.venue_id,
        from: metrics.from,
        to: metrics.to,
        funnel: metrics.funnel,
        summary: metrics.summary,
      };
    case "get_venue_rooms_performance":
      return {
        venue_id: metrics.venue_id,
        from: metrics.from,
        to: metrics.to,
        rooms: metrics.rooms,
      };
    case "get_venue_events_performance":
      return {
        venue_id: metrics.venue_id,
        from: metrics.from,
        to: metrics.to,
        events: metrics.events,
      };
    default:
      return null;
  }
}

async function handleMcp(
  req: Request,
  deps: MetricsDeps,
): Promise<Response> {
  let payload: Record<string, unknown>;
  try {
    payload = await req.json() as Record<string, unknown>;
  } catch {
    return rpcError(null, -32700, "JSON invalido", req, deps.env, 400);
  }
  const id = payload.id ?? null;
  const method = String(payload.method ?? "");

  if (method === "initialize") {
    return rpcResult(id, {
      protocolVersion: "2025-03-26",
      capabilities: { tools: { listChanged: false } },
      serverInfo: { name: "escapematch-partner-metrics", version: "1.0.0" },
      instructions:
        "Metricas agregadas da casa parceira. Sem dado pessoal de jogador.",
    }, req, deps.env);
  }

  if (method === "notifications/initialized" || method === "ping") {
    if (payload.id === undefined) {
      return new Response(null, {
        status: 202,
        headers: metricsHeaders(req, deps.env),
      });
    }
    return rpcResult(id, {}, req, deps.env);
  }

  if (method === "tools/list") {
    const auth = await loadMetrics(req, deps, null, null);
    if (!auth.ok) {
      return rpcError(id, -32001, auth.error, req, deps.env, auth.status);
    }
    return rpcResult(id, { tools: TOOLS }, req, deps.env);
  }

  if (method === "tools/call") {
    const params = (payload.params ?? {}) as Record<string, unknown>;
    const name = String(params.name ?? "");
    const args = (params.arguments ?? {}) as Record<string, unknown>;
    const loaded = await loadMetrics(
      req,
      deps,
      typeof args.from === "string" ? args.from : null,
      typeof args.to === "string" ? args.to : null,
    );
    if (!loaded.ok) {
      return rpcError(id, -32001, loaded.error, req, deps.env, loaded.status);
    }
    const slice = sliceTool(name, loaded.metrics);
    if (slice == null) {
      return rpcError(id, -32601, "ferramenta desconhecida", req, deps.env);
    }
    return rpcResult(id, {
      content: [{ type: "text", text: JSON.stringify(slice) }],
      structuredContent: slice,
      isError: false,
    }, req, deps.env);
  }

  return rpcError(id, -32601, "metodo desconhecido", req, deps.env);
}

export async function handlePartnerMetricsApi(
  req: Request,
  deps: MetricsDeps,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: metricsHeaders(req, deps.env) });
  }

  const path = pathOf(req);
  const url = new URL(req.url);

  if (req.method === "GET" && isMetricsPath(path)) {
    const loaded = await loadMetrics(
      req,
      deps,
      url.searchParams.get("from"),
      url.searchParams.get("to"),
    );
    if (!loaded.ok) {
      return jsonResponse({ error: loaded.error }, loaded.status, req, deps.env);
    }
    const granularity = url.searchParams.get("granularity") ?? "day";
    if (granularity !== "day") {
      return jsonResponse(
        { error: "granularity deve ser day" },
        400,
        req,
        deps.env,
      );
    }
    return jsonResponse(
      {
        ...loaded.metrics,
        granularity: loaded.query.granularity,
      },
      200,
      req,
      deps.env,
    );
  }

  if (req.method === "POST" && isMcpPath(path)) {
    return handleMcp(req, deps);
  }

  if (req.method === "GET" && isMcpPath(path)) {
    return jsonResponse(
      { error: "use POST JSON-RPC em /mcp" },
      405,
      req,
      deps.env,
    );
  }

  return jsonResponse({ error: "rota desconhecida" }, 404, req, deps.env);
}

export function metricsStoreFromSupabase(admin: {
  rpc: (
    fn: string,
    args: Record<string, unknown>,
  ) => Promise<{ data: unknown; error: { message: string } | null }>;
}): MetricsStore {
  return {
    async metricsForKeyHash(keyHash, from, to) {
      const { data, error } = await admin.rpc("venue_metrics_for_api_key", {
        p_key_hash: keyHash,
        p_from: from,
        p_to: to,
      });
      if (error) throw new Error(error.message);
      if (!data || typeof data !== "object") {
        throw new Error("chave invalida");
      }
      return data as Record<string, unknown>;
    },
  };
}
