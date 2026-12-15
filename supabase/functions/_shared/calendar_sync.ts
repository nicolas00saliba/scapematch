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

export type BusyBlock = { uid: string; starts_at: string; ends_at: string };

type ConnectionRow = {
  id: string;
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
      deps.admin.rpc("cron_vault_secret", { p_name: "calendar_sync_secret" }),
  });
  if (secret === "") return Response.json({ error: "config_ausente" }, { status: 503 });
  const header = req.headers.get("x-calendar-sync-secret") ?? "";
  if (!(await secretMatches(header, secret))) {
    return Response.json({ error: "not authenticated" }, { status: 401 });
  }
  const now = deps.now ?? new Date();
  const rows = await loadConnections(deps.admin);
  let synced = 0;
  let failed = 0;
  for (const row of rows) {
    if (!isDue(row, now)) continue;
    const error = await syncOne(deps.admin, row, deps.fetch ?? fetch, now);
    if (error) failed++;
    else synced++;
    if (synced + failed >= 20) break;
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
  const rows = await loadConnections(deps.admin);
  const row = rows.find((item) => item.id === connectionId);
  if (!row) return json({ error: "Conexão não encontrada." }, 404);
  const error = await syncOne(deps.admin, row, deps.fetch ?? fetch, deps.now ?? new Date());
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
): Promise<string | null> {
  try {
    const secretRow = await admin
      .from("calendar_connection_secrets")
      .select("secret")
      .eq("connection_id", row.id)
      .limit(1)
      .maybeSingle();
    const secret = ((secretRow.data as { secret?: string } | null)?.secret ?? "").trim();
    const duration = await roomDuration(admin, row.room_id);
    const blocks = await pullBlocks(row, secret, duration, fetchImpl, now);
    const replaced = await admin.rpc("replace_calendar_busy", {
      p_connection_id: row.id,
      p_blocks: blocks,
    });
    if (replaced.error) return "Não foi possível guardar os horários ocupados.";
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

async function pullBlocks(
  row: ConnectionRow,
  secret: string,
  durationMinutes: number,
  fetchImpl: typeof fetch,
  now: Date,
): Promise<BusyBlock[]> {
  if (row.provider === "ical" || row.provider === "google_calendar") {
    const text = await fetchPublicText(secret, fetchImpl);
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

async function fetchPublicText(raw: string, fetchImpl: typeof fetch): Promise<string> {
  let current = assertPublicHttps(raw);
  for (let hop = 0; hop < 3; hop++) {
    await rejectPrivateDns(current.hostname);
    const response = await fetchImpl(current, {
      redirect: "manual",
      signal: AbortSignal.timeout(15_000),
      headers: { "Accept": "text/calendar, text/plain, */*" },
    });
    if (response.status >= 300 && response.status < 400) {
      const location = response.headers.get("location");
      if (!location) throw new Error("A agenda redirecionou sem destino.");
      current = assertPublicHttps(new URL(location, current).toString());
      continue;
    }
    if (!response.ok) throw new Error("A agenda não respondeu.");
    const reader = response.body?.getReader();
    if (!reader) throw new Error("A agenda veio vazia.");
    const chunks: Uint8Array[] = [];
    let total = 0;
    while (true) {
      const step = await reader.read();
      if (step.done) break;
      total += step.value.byteLength;
      if (total > 1_000_000) throw new Error("A agenda é grande demais.");
      chunks.push(step.value);
    }
    const bytes = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
    return new TextDecoder().decode(bytes);
  }
  throw new Error("A agenda redirecionou demais.");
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
    host.endsWith(".local") ||
    host.endsWith(".internal") ||
    host === "metadata.google.internal" ||
    isPrivateIp(host)
  ) {
    throw new Error("Esse endereço não é uma agenda pública.");
  }
  return url;
}

async function rejectPrivateDns(host: string): Promise<void> {
  if (isPrivateIp(host)) throw new Error("Esse endereço não é uma agenda pública.");
  const lookup = (Deno as unknown as {
    resolveDns?: (name: string, type: "A" | "AAAA") => Promise<string[]>;
  }).resolveDns;
  if (!lookup) return;
  try {
    const [v4, v6] = await Promise.all([
      lookup(host, "A").catch(() => [] as string[]),
      lookup(host, "AAAA").catch(() => [] as string[]),
    ]);
    for (const ip of [...v4, ...v6]) {
      if (isPrivateIp(ip)) throw new Error("Esse endereço não é uma agenda pública.");
    }
  } catch (error) {
    if (error instanceof Error && error.message.includes("agenda pública")) throw error;
  }
}

function isPrivateIp(host: string): boolean {
  const lower = host.toLowerCase();
  if (lower === "::1" || lower.startsWith("fc") || lower.startsWith("fd") || lower.startsWith("fe80")) {
    return true;
  }
  const match = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (!match) return false;
  const parts = match.slice(1).map(Number);
  if (parts.some((part) => part > 255)) return true;
  const [a, b] = parts;
  if (a === 10 || a === 127 || a === 0) return true;
  if (a === 169 && b === 254) return true;
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 168) return true;
  if (a === 100 && b >= 64 && b <= 127) return true;
  return false;
}

function isDue(row: ConnectionRow, now: Date): boolean {
  if (!row.enabled) return false;
  if (!row.last_synced_at) return true;
  const elapsed = now.getTime() - new Date(row.last_synced_at).getTime();
  return elapsed >= row.sync_interval_minutes * 60_000;
}

async function loadConnections(admin: CalendarDb): Promise<ConnectionRow[]> {
  const result = await admin
    .from("calendar_connections")
    .select(
      "id, room_id, provider, public_config, import_all_day, horizon_days, sync_interval_minutes, last_synced_at, enabled",
    )
    .eq("enabled", true)
    .limit(50);
  return (result.data as ConnectionRow[] | null) ?? [];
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
  if (message.includes("http") || message.includes("key=") || message.length > 180) {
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
