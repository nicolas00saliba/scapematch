// Leitura da agenda Offstation (Adrena). Sem credencial: a API pública
// entrega a grade. Reserva paga do EscapeMatch não volta para lá.
//
// Horário ocupado: blocked ou GC_marked. GC_marked nulo não ocupa.
// O fuso da grade é America/Sao_Paulo, UTC−3, sem horário de verão.

export const offstationMinIntervalMinutes = 15;
export const offstationOrigin = "https://api.adrenalyze.com.br";

const saoPauloOffsetMs = 3 * 60 * 60 * 1000;
const maxSlots = 2000;

export type OffstationHour = {
  date: string;
  start: string;
  busy: boolean;
  uid: string;
};

export type OffstationActivity = {
  pk: string;
  title: string;
};

export type OffstationBlock = {
  uid: string;
  starts_at: string;
  ends_at: string;
};

export type OffstationSlot = {
  starts_at: string;
  open: boolean;
};

const fantasyNamePattern = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const pkPattern = /^[1-9][0-9]{0,9}$/;

export function offstationConfigError(
  fantasyName: string,
  pkAdventure: string,
): string | null {
  const name = fantasyName.trim();
  const pk = pkAdventure.trim();
  if (
    name.length < 3 ||
    name.length > 80 ||
    !fantasyNamePattern.test(name) ||
    !pkPattern.test(pk)
  ) {
    return "Informe o nome da casa na Offstation e o código da sala.";
  }
  return null;
}

export function offstationSlotIsBusy(blocked: unknown, gcMarked: unknown): boolean {
  return blocked === true || gcMarked === true;
}

export function offstationDue(
  provider: string,
  intervalMinutes: number,
  lastSyncedAt: string | null,
  now: Date,
): boolean {
  if (!lastSyncedAt) return true;
  const elapsed = now.getTime() - new Date(lastSyncedAt).getTime();
  if (Number.isNaN(elapsed)) return true;
  if (
    provider === "offstation_adrena" &&
    elapsed < offstationMinIntervalMinutes * 60_000
  ) {
    return false;
  }
  return elapsed >= intervalMinutes * 60_000;
}

export function offstationManualAllowed(
  lastSyncedAt: string | null,
  now: Date,
): boolean {
  if (!lastSyncedAt) return true;
  const elapsed = now.getTime() - new Date(lastSyncedAt).getTime();
  if (Number.isNaN(elapsed)) return true;
  return elapsed >= offstationMinIntervalMinutes * 60_000;
}

export function saoPauloCivil(instant: Date): {
  year: number;
  month: number;
  day: number;
} {
  const wall = new Date(instant.getTime() - saoPauloOffsetMs);
  return {
    year: wall.getUTCFullYear(),
    month: wall.getUTCMonth() + 1,
    day: wall.getUTCDate(),
  };
}

function civilStamp(parts: { year: number; month: number; day: number }): string {
  const month = String(parts.month).padStart(2, "0");
  const day = String(parts.day).padStart(2, "0");
  return `${parts.year}-${month}-${day}`;
}

export function offstationWindow(
  now: Date,
  horizonDays: number,
): { from: string; to: string } {
  const fromInstant = new Date(now.getTime() - 86_400_000);
  const toInstant = new Date(now.getTime() + horizonDays * 86_400_000);
  return {
    from: civilStamp(saoPauloCivil(fromInstant)),
    to: civilStamp(saoPauloCivil(toInstant)),
  };
}

function monthOf(stamp: string): { year: number; month: number } {
  const [year, month] = stamp.split("-").map(Number);
  return { year, month };
}

export function offstationMonths(
  now: Date,
  horizonDays: number,
): { year: number; month: number }[] {
  const window = offstationWindow(now, horizonDays);
  const start = monthOf(window.from);
  const end = monthOf(window.to);
  const out: { year: number; month: number }[] = [];
  let year = start.year;
  let month = start.month;
  for (let step = 0; step < 14; step++) {
    out.push({ year, month });
    if (year === end.year && month === end.month) break;
    month += 1;
    if (month === 13) {
      month = 1;
      year += 1;
    }
  }
  return out;
}

export function offstationSlotStart(date: string, time: string): string | null {
  const day = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date.trim());
  const clock = /^(\d{2}):(\d{2})$/.exec(time.trim());
  if (!day || !clock) return null;
  const year = Number(day[1]);
  const month = Number(day[2]);
  const dayNum = Number(day[3]);
  const hour = Number(clock[1]);
  const minute = Number(clock[2]);
  if (month < 1 || month > 12 || hour > 23 || minute > 59) return null;
  const probe = new Date(Date.UTC(year, month - 1, dayNum));
  if (
    probe.getUTCFullYear() !== year ||
    probe.getUTCMonth() !== month - 1 ||
    probe.getUTCDate() !== dayNum
  ) {
    return null;
  }
  const wall = new Date(Date.UTC(year, month - 1, dayNum, hour, minute));
  return new Date(wall.getTime() + saoPauloOffsetMs).toISOString();
}

function gradeError(): Error {
  return new Error("A grade da Offstation não respondeu.");
}

export function parseOffstationSchedule(
  payload: unknown,
  pkAdventure: string,
): OffstationHour[] {
  if (!payload || typeof payload !== "object") throw gradeError();
  const body = payload as { success?: unknown; data?: unknown };
  if (body.success === false) throw gradeError();
  if (!Array.isArray(body.data)) throw gradeError();
  const merged = new Map<string, OffstationHour>();
  for (const day of body.data) {
    if (!day || typeof day !== "object") throw gradeError();
    const row = day as { date?: unknown; availableHours?: unknown };
    if (typeof row.date !== "string" || !Array.isArray(row.availableHours)) {
      throw gradeError();
    }
    for (const hour of row.availableHours) {
      if (!hour || typeof hour !== "object") throw gradeError();
      const slot = hour as { start?: unknown; blocked?: unknown; GC_marked?: unknown };
      if (typeof slot.start !== "string" || typeof slot.blocked !== "boolean") {
        throw gradeError();
      }
      if (slot.GC_marked != null && typeof slot.GC_marked !== "boolean") {
        throw gradeError();
      }
      const start = offstationSlotStart(row.date, slot.start);
      if (!start) continue;
      const uid = `offstation:${pkAdventure}:${row.date}:${slot.start}`;
      const busy = offstationSlotIsBusy(slot.blocked, slot.GC_marked);
      const previous = merged.get(uid);
      if (previous) {
        previous.busy = previous.busy || busy;
        continue;
      }
      merged.set(uid, { date: row.date, start: slot.start, busy, uid });
    }
  }
  return [...merged.values()];
}

export function parseOffstationActivities(payload: unknown): OffstationActivity[] {
  if (!payload || typeof payload !== "object") throw gradeError();
  const body = payload as { success?: unknown; data?: unknown };
  if (body.success === false || !body.data || typeof body.data !== "object") {
    throw gradeError();
  }
  const adventures = (body.data as { adventures?: unknown }).adventures;
  if (!Array.isArray(adventures)) throw gradeError();
  const seen = new Set<string>();
  const out: OffstationActivity[] = [];
  for (const item of adventures) {
    if (!item || typeof item !== "object") continue;
    const row = item as { pk_adventure?: unknown; title?: unknown };
    const pk = pkOf(row.pk_adventure);
    const title = cleanTitle(row.title);
    if (!pk || !title || seen.has(pk)) continue;
    seen.add(pk);
    out.push({ pk, title });
  }
  return out;
}

function pkOf(value: unknown): string | null {
  const text = typeof value === "number" && Number.isInteger(value)
    ? String(value)
    : typeof value === "string"
    ? value.trim()
    : "";
  return pkPattern.test(text) ? text : null;
}

function cleanTitle(value: unknown): string {
  if (typeof value !== "string") return "";
  return value.replace(/[\u0000-\u001f]/g, "").trim().slice(0, 80);
}

export function offstationUnmapped(
  activities: readonly OffstationActivity[],
  mappedPks: readonly string[],
): OffstationActivity[] {
  const mapped = new Set(mappedPks);
  return activities.filter((activity) => !mapped.has(activity.pk));
}

export function offstationInWindow(
  hours: readonly OffstationHour[],
  now: Date,
  horizonDays: number,
): OffstationHour[] {
  const window = offstationWindow(now, horizonDays);
  return hours.filter((hour) => hour.date >= window.from && hour.date <= window.to);
}

export function offstationBlocks(
  hours: readonly OffstationHour[],
  durationMinutes: number,
): OffstationBlock[] {
  const blocks: OffstationBlock[] = [];
  for (const hour of hours) {
    if (!hour.busy) continue;
    const starts = offstationSlotStart(hour.date, hour.start);
    if (!starts) continue;
    const ends = new Date(
      new Date(starts).getTime() + durationMinutes * 60_000,
    ).toISOString();
    blocks.push({ uid: hour.uid, starts_at: starts, ends_at: ends });
  }
  return blocks;
}

export function offstationSessionSlots(
  hours: readonly OffstationHour[],
): OffstationSlot[] {
  const slots: OffstationSlot[] = [];
  for (const hour of hours) {
    const starts = offstationSlotStart(hour.date, hour.start);
    if (!starts) continue;
    slots.push({ starts_at: starts, open: !hour.busy });
  }
  return slots;
}

export function offstationCompanyUrl(fantasyName: string): string {
  const url = new URL("/v1/company/get-by-fantasy-name", offstationOrigin);
  url.searchParams.set("name", fantasyName);
  return url.toString();
}

export function offstationScheduleUrl(
  pkAdventure: string,
  year: number,
  month: number,
): string {
  const url = new URL("/v1/schedule-rule/get-all-schedule", offstationOrigin);
  url.searchParams.set("month", String(month));
  url.searchParams.set("year", String(year));
  url.searchParams.set("pkAdventure", pkAdventure);
  return url.toString();
}

async function readJson(fetchImpl: typeof fetch, url: string): Promise<unknown> {
  let response: Response;
  try {
    response = await fetchImpl(url, {
      redirect: "manual",
      headers: { accept: "application/json" },
    });
  } catch {
    throw gradeError();
  }
  if (response.status === 429 || response.status >= 500) {
    throw new Error("A Offstation pediu para esperar.");
  }
  if (response.status < 200 || response.status >= 300) throw gradeError();
  try {
    return await response.json();
  } catch {
    throw gradeError();
  }
}

function pause(ms: number): Promise<void> {
  if (ms <= 0) return Promise.resolve();
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export async function loadOffstation(input: {
  fantasyName: string;
  pkAdventure: string;
  horizonDays: number;
  durationMinutes: number;
  now: Date;
  fetchImpl: typeof fetch;
  paceMs?: number;
  mappedPks: readonly string[];
  skipCatalog?: boolean;
  catalogCache?: Map<string, OffstationActivity[]>;
  catalogFailed?: Set<string>;
}): Promise<{
  blocks: OffstationBlock[];
  slots: OffstationSlot[];
  unmapped: { external_id: string; title: string }[] | null;
  requests: string[];
}> {
  const problem = offstationConfigError(input.fantasyName, input.pkAdventure);
  if (problem) throw new Error(problem);
  const pace = input.paceMs ?? 750;
  const requests: string[] = [];
  const merged = new Map<string, OffstationHour>();
  const months = offstationMonths(input.now, input.horizonDays);
  for (const month of months) {
    if (requests.length > 0) await pause(pace);
    const url = offstationScheduleUrl(input.pkAdventure, month.year, month.month);
    requests.push(url);
    const payload = await readJson(input.fetchImpl, url);
    for (const hour of parseOffstationSchedule(payload, input.pkAdventure)) {
      const previous = merged.get(hour.uid);
      if (previous) previous.busy = previous.busy || hour.busy;
      else merged.set(hour.uid, { ...hour });
    }
  }
  const visible = offstationInWindow([...merged.values()], input.now, input.horizonDays);
  if (visible.length > maxSlots) {
    throw new Error("A grade passou do limite desta busca.");
  }
  const blocks = offstationBlocks(visible, input.durationMinutes);
  const slots = offstationSessionSlots(visible);
  const unmapped = await loadUnmapped(input, requests, pace);
  return { blocks, slots, unmapped, requests };
}

async function loadUnmapped(
  input: {
    fantasyName: string;
    fetchImpl: typeof fetch;
    skipCatalog?: boolean;
    mappedPks: readonly string[];
    catalogCache?: Map<string, OffstationActivity[]>;
    catalogFailed?: Set<string>;
  },
  requests: string[],
  pace: number,
): Promise<{ external_id: string; title: string }[] | null> {
  if (input.skipCatalog || input.catalogFailed?.has(input.fantasyName)) return null;
  const cached = input.catalogCache?.get(input.fantasyName);
  if (cached) {
    return offstationUnmapped(cached, input.mappedPks).map(activityRow);
  }
  try {
    if (requests.length > 0) await pause(pace);
    const url = offstationCompanyUrl(input.fantasyName);
    requests.push(url);
    const activities = parseOffstationActivities(await readJson(input.fetchImpl, url));
    input.catalogCache?.set(input.fantasyName, activities);
    return offstationUnmapped(activities, input.mappedPks).map(activityRow);
  } catch (error) {
    input.catalogFailed?.add(input.fantasyName);
    if (error instanceof Error && error.message === "A Offstation pediu para esperar.") {
      throw error;
    }
    return null;
  }
}

function activityRow(activity: OffstationActivity): { external_id: string; title: string } {
  return { external_id: activity.pk, title: activity.title };
}
