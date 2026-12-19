// Busca a ocupação da casa e publica o feed das reservas do EscapeMatch.
// O segredo (URL iCal ou chave do Firebase) não entra em log nem em erro.

import { createSecretCache, resolveCronSecret, type SecretCache } from "./cron_secret.ts";
import { bindJson, type EnvLike } from "./http.ts";
import {
  buildReservationFeed,
  elementarSlotIsBusy,
  elementarSlotStart,
  parseIcsEvents,
} from "./ics_parse.ts";
import {
  loadOffstation,
  offstationDue,
  offstationManualAllowed,
  type OffstationActivity,
} from "./offstation_adrena.ts";

export type BusyBlock = { uid: string; starts_at: string; ends_at: string };

type ConnectionRow = {
  id: string;
  venue_id?: string;
  room_id: string;
  provider: string;
  public_config: Record<string, unknown> | null;
  import_all_day: boolean;
  horizon_days: number;
  sync_interval_minutes: number;
  last_synced_at: string | null;
  enabled: boolean;
};

type QueryResult = { data: unknown; error: { message: string } | null };

export type CalendarDb = {
  from: (table: string) => CalendarQuery;
  rpc: (fn: string, args: Record<string, unknown>) => PromiseLike<QueryResult>;
};

type CalendarQuery = {
  select: (columns: string) => CalendarFilter;
};

type CalendarFilter = {
  eq: (column: string, value: unknown) => CalendarFilter;
  in: (column: string, values: unknown[]) => CalendarFilter;
  gte: (column: string, value: string) => CalendarFilter;
  lte: (column: string, value: string) => CalendarFilter;
  is: (column: string, value: null) => CalendarFilter;
  neq: (column: string, value: string) => CalendarFilter;
  order: (
    column: string,
    options: { ascending: boolean; nullsFirst: boolean },
  ) => CalendarFilter;
  range: (from: number, to: number) => CalendarFilter;
  limit: (count: number) => CalendarFilter;
  maybeSingle: () => PromiseLike<QueryResult>;
  then: PromiseLike<QueryResult>["then"];
};

const blockedMessage = "Esse horário está ocupado na agenda da casa";

export async function handleCalendarSync(
  req: Request,
  deps: {
    env: EnvLike;
    admin: CalendarDb;
    secretCache?: SecretCache;
    now?: Date;
    fetch?: typeof fetch;
    budgetMs?: number;
    offstationPaceMs?: number;
  },
): Promise<Response> {
  if (req.method !== "POST" && req.method !== "GET") {
    return Response.json({ error: "method" }, { status: 405 });
  }
  const secret = await resolveCronSecret({
    envValue: deps.env.get("CALENDAR_SYNC_SECRET"),
    vaultName: "calendar_sync_secret",
    cache: deps.secretCache ?? createSecretCache(),
    now: deps.now?.getTime(),
    readVault: () =>
      Promise.resolve(
        deps.admin.rpc("cron_vault_secret", { p_name: "calendar_sync_secret" }),
      ),
  });
  if (secret === "") return Response.json({ error: "config_ausente" }, { status: 503 });
  const header = req.headers.get("x-calendar-sync-secret") ?? "";
  if (!(await secretMatches(header, secret))) {
    return Response.json({ error: "not authenticated" }, { status: 401 });
  }
  const now = deps.now ?? new Date();
  const rows = await loadConnections(deps.admin);
  const deadline = Date.now() + (deps.budgetMs ?? cronBudgetMs);
  const paceMs = deps.offstationPaceMs ?? 750;
  const catalogCache = new Map<string, OffstationActivity[]>();
  const catalogFailed = new Set<string>();
  let synced = 0;
  let failed = 0;
  for (const row of rows) {
    if (!isDue(row, now)) continue;
    if (Date.now() >= deadline) break;
    const error = await syncOne(
      deps.admin,
      row,
      deps.fetch ?? fetch,
      now,
      paceMs,
      catalogCache,
      catalogFailed,
    );
    if (error) failed++;
    else synced++;
  }
  return Response.json({ synced, failed });
}

export async function handleCalendarSyncNow(
  req: Request,
  deps: {
    env: EnvLike;
    admin: CalendarDb;
    user: CalendarDb;
    fetch?: typeof fetch;
    now?: Date;
    offstationPaceMs?: number;
  },
): Promise<Response> {
  const json = bindJson(req, deps.env);
  if (req.method === "OPTIONS") return json({ ok: true });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  let body: { connection_id?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "Informe a sala." }, 400);
  }
  const connectionId = (body.connection_id ?? "").trim();
  if (!/^[0-9a-f-]{36}$/i.test(connectionId)) {
    return json({ error: "Informe a sala." }, 400);
  }
  const allowed = await deps.user.rpc("calendar_connection_for_editor", {
    p_connection_id: connectionId,
  });
  if (allowed.error || allowed.data == null) {
    return json({ error: "Sem permissão para esta sala." }, 403);
  }
  const row = await loadConnectionById(deps.admin, connectionId);
  if (!row) return json({ error: "Conexão não encontrada." }, 404);
  const now = deps.now ?? new Date();
  if (
    row.provider === "offstation_adrena" &&
    !offstationManualAllowed(row.last_synced_at, now)
  ) {
    return json(
      { error: "A Offstation pede no mínimo 15 minutos entre buscas." },
      422,
    );
  }
  const error = await syncOne(
    deps.admin,
    row,
    deps.fetch ?? fetch,
    now,
    deps.offstationPaceMs ?? 750,
    new Map(),
    new Set(),
  );
  if (error) return json({ error }, 422);
  return json({ ok: true });
}

export async function handleCalendarFeed(
  req: Request,
  deps: { admin: CalendarDb; now?: Date },
): Promise<Response> {
  if (req.method !== "GET") {
    return new Response("not found", { status: 404 });
  }
  const token = new URL(req.url).searchParams.get("token")?.trim() ?? "";
  if (token.length < 32 || token.length > 128) {
    return new Response("not found", { status: 404 });
  }
  const hash = await sha256Hex(token);
  const connection = await deps.admin
    .from("calendar_connections")
    .select("id, room_id, horizon_days, export_token_hash")
    .eq("export_token_hash", hash)
    .limit(1)
    .maybeSingle();
  const row = connection.data as {
    room_id?: string;
    horizon_days?: number;
  } | null;
  if (connection.error || !row?.room_id) {
    return new Response("not found", { status: 404 });
  }
  const room = await deps.admin
    .from("rooms")
    .select("name, duration_minutes")
    .eq("id", row.room_id)
    .limit(1)
    .maybeSingle();
  if (room.error) return new Response("not found", { status: 404 });
  const roomRow = room.data as { name?: string; duration_minutes?: number } | null;
  if (!roomRow?.name || !roomRow.duration_minutes) {
    return new Response("not found", { status: 404 });
  }
  const now = deps.now ?? new Date();
  const horizon = row.horizon_days ?? 90;
  const from = new Date(now.getTime() - 86_400_000).toISOString();
  const to = new Date(now.getTime() + horizon * 86_400_000).toISOString();
  const groups = await deps.admin
    .from("groups")
    .select("id, starts_at")
    .eq("room_id", row.room_id)
    .is("cancelled_at", null)
    .gte("starts_at", from)
    .lte("starts_at", to)
    .limit(500);
  if (groups.error) return new Response("not found", { status: 404 });
  const list = (groups.data as { id: string; starts_at: string }[] | null) ?? [];
  const ids = list.map((group) => group.id);
  const counts = new Map<string, number>();
  if (ids.length > 0) {
    const members = await deps.admin
      .from("group_members")
      .select("group_id")
      .in("group_id", ids)
      .neq("attendance", "cancelled")
      .limit(5000);
    for (const member of (members.data as { group_id: string }[] | null) ?? []) {
      counts.set(member.group_id, (counts.get(member.group_id) ?? 0) + 1);
    }
  }
  const body = buildReservationFeed({
    roomName: roomRow.name,
    stampedAt: now,
    reservations: list.map((group) => ({
      uid: group.id,
      startsAt: group.starts_at,
      endsAt: new Date(
        new Date(group.starts_at).getTime() + roomRow.duration_minutes! * 60_000,
      ).toISOString(),
      occupiedSeats: counts.get(group.id) ?? 0,
    })),
  });
  return new Response(body, {
    status: 200,
    headers: {
      "Content-Type": "text/calendar; charset=utf-8",
      "Cache-Control": "max-age=300",
    },
  });
}

async function syncOne(
  admin: CalendarDb,
  row: ConnectionRow,
  fetchImpl: typeof fetch,
  now: Date,
  paceMs: number,
  catalogCache: Map<string, OffstationActivity[]>,
  catalogFailed: Set<string>,
): Promise<string | null> {
  if (
    row.provider === "offstation_adrena" &&
    !offstationManualAllowed(row.last_synced_at, now)
  ) {
    return "A Offstation pede no mínimo 15 minutos entre buscas.";
  }
  try {
    const secretRow = await admin
      .from("calendar_connection_secrets")
      .select("secret")
      .eq("connection_id", row.id)
      .limit(1)
      .maybeSingle();
    const secret = ((secretRow.data as { secret?: string } | null)?.secret ?? "").trim();
    const duration = await roomDuration(admin, row.room_id);
    // Antes do fetch: se a função morrer no meio, esta sala não continua
    // na frente da fila (last_synced_at antigo) no próximo ciclo.
    const started = await admin.rpc("mark_calendar_sync_error", {
      p_connection_id: row.id,
      p_error: "Busca em andamento.",
    });
    if (started.error) return "Não foi possível registrar a busca.";
    const pulled = await pullConnection(
      admin,
      row,
      secret,
      duration,
      fetchImpl,
      now,
      paceMs,
      catalogCache,
      catalogFailed,
    );
    const replaced = await admin.rpc("replace_calendar_busy", {
      p_connection_id: row.id,
      p_blocks: pulled.blocks,
    });
    if (replaced.error) return "Não foi possível guardar os horários ocupados.";
    if (pulled.slots) {
      const sessions = await admin.rpc("sync_integrated_room_sessions", {
        p_connection_id: row.id,
        p_slots: pulled.slots,
      });
      if (sessions.error) {
        await admin.rpc("mark_calendar_sync_error", {
          p_connection_id: row.id,
          p_error: "Não foi possível atualizar os horários da sala.",
        });
        return "Não foi possível atualizar os horários da sala.";
      }
    }
    if (pulled.unmapped) {
      const noted = await admin.rpc("record_calendar_unmapped_activities", {
        p_connection_id: row.id,
        p_activities: pulled.unmapped,
      });
      if (noted.error) {
        await admin.rpc("mark_calendar_sync_error", {
          p_connection_id: row.id,
          p_error: "Não foi possível anotar a atividade nova.",
        });
        return "Não foi possível anotar a atividade nova.";
      }
    }
    return null;
  } catch (error) {
    const message = error instanceof Error ? safeSyncError(error.message) : "A agenda não respondeu.";
    await admin.rpc("mark_calendar_sync_error", {
      p_connection_id: row.id,
      p_error: message,
    });
    return message;
  }
}

async function pullConnection(
  admin: CalendarDb,
  row: ConnectionRow,
  secret: string,
  durationMinutes: number,
  fetchImpl: typeof fetch,
  now: Date,
  paceMs: number,
  catalogCache: Map<string, OffstationActivity[]>,
  catalogFailed: Set<string>,
): Promise<{
  blocks: BusyBlock[];
  slots: { starts_at: string; open: boolean }[] | null;
  unmapped: { external_id: string; title: string }[] | null;
}> {
  if (row.provider !== "offstation_adrena") {
    return {
      blocks: await pullBlocks(row, secret, durationMinutes, fetchImpl, now),
      slots: null,
      unmapped: null,
    };
  }
  const config = row.public_config ?? {};
  const fantasyName = typeof config.fantasyName === "string" ? config.fantasyName : "";
  const pkAdventure = typeof config.pkAdventure === "string"
    ? config.pkAdventure
    : typeof config.pkAdventure === "number"
    ? String(config.pkAdventure)
    : "";
  const mapped = await mappedOffstationPks(admin, row, fantasyName);
  const loaded = await loadOffstation({
    fantasyName,
    pkAdventure,
    horizonDays: row.horizon_days,
    durationMinutes,
    now,
    fetchImpl,
    paceMs,
    mappedPks: mapped.pks,
    skipCatalog: mapped.skipCatalog,
    catalogCache,
    catalogFailed,
  });
  return {
    blocks: loaded.blocks,
    slots: loaded.slots,
    unmapped: loaded.unmapped,
  };
}

async function mappedOffstationPks(
  admin: CalendarDb,
  row: ConnectionRow,
  fantasyName: string,
): Promise<{ pks: string[]; skipCatalog: boolean }> {
  const own = pkOf(row.public_config);
  if (!row.venue_id) return { pks: own ? [own] : [], skipCatalog: true };
  const listed = await admin
    .from("calendar_connections")
    .select("provider, public_config")
    .eq("venue_id", row.venue_id)
    .eq("provider", "offstation_adrena")
    .limit(200);
  if (listed.error) return { pks: own ? [own] : [], skipCatalog: true };
  const pks = new Set<string>();
  if (own) pks.add(own);
  for (const item of (listed.data as { public_config?: Record<string, unknown> }[] | null) ?? []) {
    const config = item.public_config ?? {};
    if (config.fantasyName !== fantasyName) continue;
    const pk = pkOf(config);
    if (pk) pks.add(pk);
  }
  return { pks: [...pks], skipCatalog: false };
}

function pkOf(config: Record<string, unknown> | null): string {
  const value = config?.pkAdventure;
  if (typeof value === "number" && Number.isInteger(value)) return String(value);
  return typeof value === "string" ? value.trim() : "";
}

async function pullBlocks(
  row: ConnectionRow,
  secret: string,
  durationMinutes: number,
  fetchImpl: typeof fetch,
  now: Date,
): Promise<BusyBlock[]> {
  if (row.provider === "ical" || row.provider === "google_calendar") {
    const text = await fetchPublicText(secret);
    const parsed = parseIcsEvents(text, {
      now,
      horizonDays: row.horizon_days,
      includeAllDay: row.import_all_day,
    });
    if (parsed.events.length === 0 && parsed.skippedUnknownZone > 0) {
      throw new Error("O fuso dessa agenda não é reconhecido.");
    }
    return parsed.events.map((event) => ({
      uid: event.uid,
      starts_at: event.startsAt,
      ends_at: event.endsAt,
    }));
  }
  if (row.provider === "elementar_firestore") {
    return pullElementar(row, secret, durationMinutes, fetchImpl, now);
  }
  throw new Error("Este tipo de agenda ainda não é lido automaticamente.");
}

async function pullElementar(
  row: ConnectionRow,
  secret: string,
  durationMinutes: number,
  fetchImpl: typeof fetch,
  now: Date,
): Promise<BusyBlock[]> {
  const config = row.public_config ?? {};
  const projectId = typeof config.projectId === "string" ? config.projectId : "";
  const roomKey = typeof config.roomKey === "string" ? config.roomKey : "";
  if (!/^[a-z][a-z0-9-]{4,58}[a-z0-9]$/.test(projectId)) {
    throw new Error("Informe o projeto do Firebase.");
  }
  if (!/^[a-z0-9][a-z0-9_-]{0,78}$/.test(roomKey)) {
    throw new Error("Informe a chave da sala.");
  }
  const blocks: BusyBlock[] = [];
  let pageToken = "";
  const horizon = new Date(now.getTime() + row.horizon_days * 86_400_000)
    .toISOString()
    .slice(0, 10);
  const floor = new Date(now.getTime() - 86_400_000).toISOString().slice(0, 10);
  for (let page = 0; page < 20 && blocks.length < 2000; page++) {
    const url = new URL(
      `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/slots`,
    );
    url.searchParams.set("pageSize", "300");
    if (secret) url.searchParams.set("key", secret);
    if (pageToken) url.searchParams.set("pageToken", pageToken);
    const response = await fetchImpl(url, { redirect: "manual" });
    if (!response.ok) throw new Error("A coleção slots não aceitou a leitura.");
    const payload = await response.json() as {
      documents?: {
        name?: string;
        fields?: Record<string, { stringValue?: string; booleanValue?: boolean }>;
      }[];
      nextPageToken?: string;
    };
    for (const document of payload.documents ?? []) {
      const fields = document.fields ?? {};
      const room = fields.room?.stringValue ?? "";
      const date = fields.date?.stringValue ?? "";
      const time = fields.time?.stringValue ?? "";
      if (room !== roomKey || date < floor || date > horizon) continue;
      const booking = fields.bookingId?.stringValue ?? "";
      if (!elementarSlotIsBusy(fields.blocked?.booleanValue === true, booking !== "")) {
        continue;
      }
      const start = elementarSlotStart(date, time);
      if (!start) continue;
      const end = new Date(new Date(start).getTime() + durationMinutes * 60_000).toISOString();
      const tail = (document.name ?? `${room}_${date}_${time}`).split("/").pop() ?? start;
      blocks.push({ uid: tail, starts_at: start, ends_at: end });
    }
    pageToken = payload.nextPageToken ?? "";
    if (!pageToken) break;
  }
  return blocks;
}

export type PinnedRequest = {
  ip: string;
  port: number;
  serverName: string;
  path: string;
};

export type PinnedResponse = {
  status: number;
  headers: Headers;
  body: Uint8Array;
};

const privateCalendar = "Esse endereço não é uma agenda pública.";

/// Busca o ICS no IP que o DNS acabou de devolver. O nome só entra no TLS
/// (SNI e certificado). Um rebind entre a consulta e a conexão não alcança
/// a rede interna. Cada redirect é um salto novo, conferido de novo.
export async function fetchPublicText(
  raw: string,
  deps: {
    lookup?: (host: string) => Promise<string[]>;
    request?: (target: PinnedRequest) => Promise<PinnedResponse>;
    requestTimeoutMs?: number;
  } = {},
): Promise<string> {
  let current = assertPublicHttps(raw);
  const lookup = deps.lookup ?? defaultLookup;
  const request = deps.request ?? requestPinned;
  const timeoutMs = deps.requestTimeoutMs ?? requestBudgetMs;
  for (let hop = 0; hop < 3; hop++) {
    const hopDeadline = Date.now() + timeoutMs;
    const ip = await withDeadline(
      resolvePublicIp(current.hostname, lookup),
      hopDeadline,
      () => {},
    );
    const port = current.port === "" ? 443 : Number(current.port);
    const path = `${current.pathname || "/"}${current.search}`;
    const response = await withDeadline(
      request({
        ip,
        port,
        serverName: stripIpBrackets(current.hostname),
        path,
      }),
      hopDeadline,
      () => {},
    );
    if (response.status >= 300 && response.status < 400) {
      const location = response.headers.get("location");
      if (!location) throw new Error("A agenda redirecionou sem destino.");
      current = assertPublicHttps(new URL(location, current).toString());
      continue;
    }
    if (response.status < 200 || response.status >= 300) {
      throw new Error("A agenda não respondeu.");
    }
    if (response.body.byteLength > 1_000_000) {
      throw new Error("A agenda é grande demais.");
    }
    return new TextDecoder().decode(response.body);
  }
  throw new Error("A agenda redirecionou demais.");
}

async function resolvePublicIp(
  host: string,
  lookup: (host: string) => Promise<string[]>,
): Promise<string> {
  const bare = stripIpBrackets(host);
  if (isIpLiteral(bare)) {
    if (isPrivateIp(bare)) throw new Error(privateCalendar);
    return bare;
  }
  const addresses = await lookup(bare);
  if (addresses.length === 0) throw new Error("A agenda não respondeu.");
  for (const address of addresses) {
    if (isPrivateIp(address)) throw new Error(privateCalendar);
  }
  return stripIpBrackets(addresses[0]);
}

// O edge-runtime (supabase/edge-runtime, ext/runtime) registra deno_net e
// deno_tls, então Deno.connect, Deno.startTls e Deno.resolveDns existem no
// fonte atual. O Deno Deploy clássico, cuja fatia de API o runtime segue,
// proíbe Deno.connect na porta 443. Se essa conexão for recusada, a busca
// cai no fetch com redirect manual, depois do DNS já validado. Falha de DNS
// vira erro da sala, não uma lista vazia.
const requestBudgetMs = 15_000;
const cronBudgetMs = 100_000;

async function defaultLookup(host: string): Promise<string[]> {
  const resolve = Deno.resolveDns;
  if (typeof resolve === "function") {
    try {
      const [v4, v6] = await Promise.all([
        resolve(host, "A").catch((error: unknown) => {
          if (isMissingDnsApi(error)) throw error;
          return [] as string[];
        }),
        resolve(host, "AAAA").catch((error: unknown) => {
          if (isMissingDnsApi(error)) throw error;
          return [] as string[];
        }),
      ]);
      const ips = [...v4, ...v6].filter((item) => isIpLiteral(item));
      if (ips.length === 0) {
        throw new Error("Não foi possível resolver o endereço da agenda.");
      }
      return ips;
    } catch (error) {
      if (!isMissingDnsApi(error)) {
        if (error instanceof Error && error.message.startsWith("Não foi possível resolver")) {
          throw error;
        }
        throw new Error("Não foi possível resolver o endereço da agenda.");
      }
    }
  }
  return lookupViaDnsOverHttps(host);
}

function isMissingDnsApi(error: unknown): boolean {
  const message = error instanceof Error ? error.message : String(error);
  return /not implemented|not supported|not a function|op_dns|resolveDns/i.test(message);
}

async function lookupViaDnsOverHttps(host: string): Promise<string[]> {
  const ips: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const url =
      `https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(host)}&type=${type}`;
    const response = await fetch(url, {
      headers: { accept: "application/dns-json" },
      redirect: "manual",
      signal: AbortSignal.timeout(5_000),
    });
    if (response.status !== 200) {
      throw new Error("Não foi possível resolver o endereço da agenda.");
    }
    const payload = await response.json() as { Answer?: { data?: string }[] };
    for (const answer of payload.Answer ?? []) {
      if (answer.data && isIpLiteral(answer.data)) ips.push(answer.data);
    }
  }
  if (ips.length === 0) {
    throw new Error("Não foi possível resolver o endereço da agenda.");
  }
  return ips;
}

async function requestPinned(target: PinnedRequest): Promise<PinnedResponse> {
  const connect = Deno.connect;
  const startTls = Deno.startTls;
  if (typeof connect !== "function" || typeof startTls !== "function") {
    return requestViaFetch(target);
  }
  try {
    return await requestPinnedSocket(target, connect, startTls);
  } catch (error) {
    const message = error instanceof Error ? error.message : "";
    if (/443|prohibit|not supported|not implemented/i.test(message) &&
      !message.includes("não respondeu a tempo")
    ) {
      return requestViaFetch(target);
    }
    throw error;
  }
}

async function requestPinnedSocket(
  target: PinnedRequest,
  connect: typeof Deno.connect,
  startTls: typeof Deno.startTls,
): Promise<PinnedResponse> {
  const deadline = Date.now() + requestBudgetMs;
  let tcp: Deno.TcpConn | undefined;
  let tls: Deno.TlsConn | undefined;
  const closeAll = () => {
    try {
      tls?.close();
    } catch {
      // Já fechada.
    }
    try {
      tcp?.close();
    } catch {
      // Já fechada.
    }
  };
  try {
    tcp = await withDeadline(
      connect({ hostname: target.ip, port: target.port, transport: "tcp" }) as Promise<Deno.TcpConn>,
      deadline,
      closeAll,
    );
    tls = await withDeadline(
      startTls(tcp, { hostname: target.serverName }),
      deadline,
      closeAll,
    );
    const writer = tls.writable.getWriter();
    const head =
      `GET ${target.path} HTTP/1.1\r\nHost: ${target.serverName}\r\nAccept: text/calendar, text/plain, */*\r\nConnection: close\r\n\r\n`;
    await withDeadline(
      writer.write(new TextEncoder().encode(head)).then(() => writer.close()),
      deadline,
      closeAll,
    );
    const reader = tls.readable.getReader();
    const chunks: Uint8Array[] = [];
    let total = 0;
    while (true) {
      const step = await withDeadline(reader.read(), deadline, closeAll);
      if (step.done) break;
      total += step.value.byteLength;
      if (total > 1_100_000) throw new Error("A agenda é grande demais.");
      chunks.push(step.value);
    }
    const bytes = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
    return parseHttpMessage(bytes);
  } finally {
    closeAll();
  }
}

async function requestViaFetch(target: PinnedRequest): Promise<PinnedResponse> {
  const response = await fetch(`https://${target.serverName}${target.path}`, {
    redirect: "manual",
    signal: AbortSignal.timeout(requestBudgetMs),
    headers: { accept: "text/calendar, text/plain, */*" },
  });
  const bytes = new Uint8Array(await response.arrayBuffer());
  return { status: response.status, headers: response.headers, body: bytes };
}

function withDeadline<T>(
  work: Promise<T>,
  deadline: number,
  onTimeout: () => void,
): Promise<T> {
  const left = deadline - Date.now();
  if (left <= 0) {
    onTimeout();
    return Promise.reject(new Error("A agenda não respondeu a tempo."));
  }
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      onTimeout();
      reject(new Error("A agenda não respondeu a tempo."));
    }, left);
    work.then(
      (value) => {
        clearTimeout(timer);
        resolve(value);
      },
      (error) => {
        clearTimeout(timer);
        reject(error);
      },
    );
  });
}

function parseHttpMessage(bytes: Uint8Array): PinnedResponse {
  let sep = -1;
  for (let i = 0; i + 3 < bytes.length; i++) {
    if (
      bytes[i] === 13 && bytes[i + 1] === 10 && bytes[i + 2] === 13 &&
      bytes[i + 3] === 10
    ) {
      sep = i;
      break;
    }
  }
  if (sep < 0) throw new Error("A agenda não respondeu.");
  const head = new TextDecoder().decode(bytes.subarray(0, sep));
  const lines = head.split("\r\n");
  const status = Number(lines[0]?.split(" ")[1]);
  if (!Number.isInteger(status)) throw new Error("A agenda não respondeu.");
  const headers = new Headers();
  for (const line of lines.slice(1)) {
    const colon = line.indexOf(":");
    if (colon <= 0) continue;
    headers.append(line.slice(0, colon).trim(), line.slice(colon + 1).trim());
  }
  let body = bytes.subarray(sep + 4);
  const encoding = (headers.get("transfer-encoding") ?? "").toLowerCase();
  if (encoding.includes("chunked")) body = decodeChunked(body);
  const length = headers.get("content-length");
  if (length && /^\d+$/.test(length)) {
    body = body.subarray(0, Number(length));
  }
  return { status, headers, body };
}

function decodeChunked(bytes: Uint8Array): Uint8Array {
  const out: number[] = [];
  let index = 0;
  while (index < bytes.length) {
    let lineEnd = index;
    while (
      lineEnd + 1 < bytes.length &&
      !(bytes[lineEnd] === 13 && bytes[lineEnd + 1] === 10)
    ) {
      lineEnd++;
    }
    const size = parseInt(
      new TextDecoder().decode(bytes.subarray(index, lineEnd)).split(";")[0].trim(),
      16,
    );
    if (!Number.isFinite(size) || size < 0) throw new Error("A agenda não respondeu.");
    index = lineEnd + 2;
    if (size === 0) break;
    if (index + size > bytes.length) throw new Error("A agenda não respondeu.");
    for (let cursor = 0; cursor < size; cursor++) out.push(bytes[index + cursor]);
    index += size + 2;
    if (out.length > 1_000_000) throw new Error("A agenda é grande demais.");
  }
  return Uint8Array.from(out);
}

function assertPublicHttps(raw: string): URL {
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    throw new Error("O endereço da agenda não é um link https.");
  }
  if (url.protocol !== "https:" || url.username || url.password) {
    throw new Error("O endereço da agenda não é um link https.");
  }
  const host = url.hostname.toLowerCase();
  if (
    host === "localhost" ||
    host.endsWith(".localhost") ||
    host.endsWith(".local") ||
    host.endsWith(".internal") ||
    host === "metadata.google.internal" ||
    isPrivateIp(host)
  ) {
    throw new Error(privateCalendar);
  }
  return url;
}

function stripIpBrackets(host: string): string {
  const value = host.trim().toLowerCase();
  if (value.startsWith("[") && value.endsWith("]")) return value.slice(1, -1);
  return value;
}

function isIpLiteral(host: string): boolean {
  const bare = stripIpBrackets(host);
  return isIpv4(bare) || bare.includes(":");
}

/// Rede interna, loopback e link-local, em IPv4 e IPv6.
/// `new URL('https://[::1]/').hostname` devolve `[::1]`: os colchetes saem
/// antes da conta. `::ffff:127.0.0.1` e `::ffff:7f00:1` caem nas regras de IPv4.
export function isPrivateIp(host: string): boolean {
  const bare = stripIpBrackets(host).split("%")[0];
  if (isIpv4(bare)) return isPrivateIpv4(bare);
  if (!bare.includes(":")) return false;
  const v6 = parseIpv6(bare);
  if (!v6) return true;
  if (v6.every((byte) => byte === 0)) return true;
  if (v6.slice(0, 15).every((byte) => byte === 0) && v6[15] === 1) return true;
  if ((v6[0] & 0xfe) === 0xfc) return true;
  if (v6[0] === 0xfe && (v6[1] & 0xc0) === 0x80) return true;
  if (v6[0] === 0xfe && (v6[1] & 0xc0) === 0xc0) return true;
  if (v6[0] === 0xff) return true;
  if (v6[0] === 0x00 && v6[1] === 0x64 && v6[2] === 0xff && v6[3] === 0x9b &&
    v6.slice(4, 12).every((byte) => byte === 0)
  ) {
    return true;
  }
  if (v6[0] === 0x20 && v6[1] === 0x02) return true;
  if (v6.slice(0, 10).every((byte) => byte === 0) && v6[10] === 0xff && v6[11] === 0xff) {
    return isPrivateIpv4(`${v6[12]}.${v6[13]}.${v6[14]}.${v6[15]}`);
  }
  if (v6.slice(0, 12).every((byte) => byte === 0)) return true;
  return false;
}

function isIpv4(host: string): boolean {
  return /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.test(host);
}

function isPrivateIpv4(host: string): boolean {
  const match = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (!match) return true;
  const parts = match.slice(1).map(Number);
  if (parts.some((part) => part > 255)) return true;
  const [a, b] = parts;
  if (a === 10 || a === 127 || a === 0) return true;
  if (a === 169 && b === 254) return true;
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 168) return true;
  if (a === 192 && b === 0 && parts[2] === 0) return true;
  if (a === 198 && (b === 18 || b === 19)) return true;
  if (a === 100 && b >= 64 && b <= 127) return true;
  if (a >= 224) return true;
  return false;
}

function parseIpv6(input: string): Uint8Array | null {
  let value = stripIpBrackets(input).split("%")[0];
  if (!value.includes(":")) return null;
  const dotted = /^(.*:)(\d{1,3}(?:\.\d{1,3}){3})$/.exec(value);
  if (dotted) {
    if (!isIpv4(dotted[2]) || dotted[2].split(".").some((part) => Number(part) > 255)) {
      return null;
    }
    const parts = dotted[2].split(".").map(Number);
    const hi = ((parts[0] << 8) | parts[1]).toString(16);
    const lo = ((parts[2] << 8) | parts[3]).toString(16);
    value = `${dotted[1]}${hi}:${lo}`;
  }
  const halves = value.split("::");
  if (halves.length > 2) return null;
  const parseSide = (side: string): number[] | null => {
    if (side === "") return [];
    const groups = side.split(":");
    if (groups.some((group) => group.length === 0 || group.length > 4 || !/^[0-9a-f]+$/.test(group))) {
      return null;
    }
    return groups.map((group) => parseInt(group, 16));
  };
  const left = parseSide(halves[0]);
  if (!left) return null;
  const right = halves.length === 2 ? parseSide(halves[1]) : [];
  if (!right) return null;
  if (halves.length === 1 && left.length !== 8) return null;
  if (halves.length === 2 && left.length + right.length >= 8) return null;
  const missing = 8 - left.length - right.length;
  const groups = [...left, ...Array(missing).fill(0), ...right];
  if (groups.length !== 8 || groups.some((group) => group > 0xffff)) return null;
  const bytes = new Uint8Array(16);
  groups.forEach((group, index) => {
    bytes[index * 2] = (group >> 8) & 255;
    bytes[index * 2 + 1] = group & 255;
  });
  return bytes;
}

function isDue(row: ConnectionRow, now: Date): boolean {
  if (!row.enabled) return false;
  return offstationDue(
    row.provider,
    row.sync_interval_minutes,
    row.last_synced_at,
    now,
  );
}

const connectionPageSize = 50;

async function loadConnectionById(
  admin: CalendarDb,
  connectionId: string,
): Promise<ConnectionRow | null> {
  const result = await admin
    .from("calendar_connections")
    .select(
      "id, venue_id, room_id, provider, public_config, import_all_day, horizon_days, sync_interval_minutes, last_synced_at, enabled",
    )
    .eq("id", connectionId)
    .limit(1)
    .maybeSingle();
  if (result.error) throw new Error("Não foi possível ler a agenda.");
  const row = result.data as ConnectionRow | null;
  if (!row?.id || row.enabled === false) return null;
  return row;
}

export async function loadConnections(admin: CalendarDb): Promise<ConnectionRow[]> {
  const rows: ConnectionRow[] = [];
  const seen = new Set<string>();
  for (let page = 0; page < 40; page++) {
    const from = page * connectionPageSize;
    const result = await admin
      .from("calendar_connections")
      .select(
        "id, venue_id, room_id, provider, public_config, import_all_day, horizon_days, sync_interval_minutes, last_synced_at, enabled",
      )
      .eq("enabled", true)
      .order("last_synced_at", { ascending: true, nullsFirst: true })
      .range(from, from + connectionPageSize - 1);
    if (result.error) throw new Error("Não foi possível ler as agendas.");
    const batch = (result.data as ConnectionRow[] | null) ?? [];
    const fresh = batch.filter((row) => !seen.has(row.id));
    if (fresh.length === 0) break;
    for (const row of fresh) seen.add(row.id);
    rows.push(...fresh);
    if (batch.length < connectionPageSize) break;
  }
  return rows;
}

async function roomDuration(admin: CalendarDb, roomId: string): Promise<number> {
  const result = await admin
    .from("rooms")
    .select("duration_minutes")
    .eq("id", roomId)
    .limit(1)
    .maybeSingle();
  const minutes = (result.data as { duration_minutes?: number } | null)?.duration_minutes;
  if (!minutes || minutes < 15) throw new Error("A sala não tem duração.");
  return minutes;
}

function safeSyncError(message: string): string {
  if (
    message.includes("http") ||
    message.includes("adrenalyze") ||
    message.includes("key=") ||
    message.length > 180
  ) {
    return "A agenda não respondeu.";
  }
  return message;
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function secretMatches(header: string, secret: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [left, right] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(header)),
    crypto.subtle.digest("SHA-256", encoder.encode(secret)),
  ]);
  const a = new Uint8Array(left);
  const b = new Uint8Array(right);
  let diff = a.length ^ b.length;
  const length = Math.max(a.length, b.length);
  for (let index = 0; index < length; index++) {
    diff |= (a[index] ?? 0) ^ (b[index] ?? 0);
  }
  return diff === 0;
}

export { blockedMessage };
