// Porta do parser em lib/features/calendar_sync/domain/ics_parser.dart.
// Os testes do Dart são a especificação. Este arquivo repete as mesmas regras
// para a Edge Function, que não roda Dart.

export type IcsEvent = {
  uid: string;
  startsAt: string;
  endsAt: string;
  allDay: boolean;
};

export type IcsParseOptions = {
  now: Date;
  horizonDays?: number;
  includeAllDay?: boolean;
  maxEvents?: number;
};

const ZONE_OFFSETS: Record<string, number> = {
  "AMERICA/SAO_PAULO": -3,
  "AMERICA/FORTALEZA": -3,
  "AMERICA/RECIFE": -3,
  "AMERICA/BAHIA": -3,
  "AMERICA/BELEM": -3,
  "AMERICA/MACEIO": -3,
  "AMERICA/ARAGUAINA": -3,
  "AMERICA/SANTAREM": -3,
  "AMERICA/MANAUS": -4,
  "AMERICA/CUIABA": -4,
  "AMERICA/CAMPO_GRANDE": -4,
  "AMERICA/PORTO_VELHO": -4,
  "AMERICA/BOA_VISTA": -4,
  "AMERICA/RIO_BRANCO": -5,
  "AMERICA/EIRUNEPE": -5,
  "AMERICA/NORONHA": -2,
  UTC: 0,
  "ETC/UTC": 0,
};

type Property = { name: string; params: Record<string, string>; value: string };
type Stamp = { wall: Date; offsetHours: number; allDay: boolean };
type Rule = {
  freq: "DAILY" | "WEEKLY" | "MONTHLY";
  interval: number;
  count: number | null;
  until: Date | null;
  byday: number[];
};
type Parsed = {
  baseUid: string;
  startWall: Date;
  endWall: Date;
  offsetHours: number;
  allDay: boolean;
  cancelled: boolean;
  transparent: boolean;
  rule: Rule | null;
  exdates: Set<number>;
  recurrenceId: number | null;
};
type Occurrence = {
  uid: string;
  start: number;
  end: number;
  allDay: boolean;
  replaces: number | null;
};

export function parseIcsEvents(
  source: string,
  options: IcsParseOptions,
): { events: IcsEvent[]; skippedUnknownZone: number } {
  const horizonDays = options.horizonDays ?? 90;
  const includeAllDay = options.includeAllDay ?? false;
  const maxEvents = options.maxEvents ?? 2000;
  const windowStart = options.now.getTime() - 86_400_000;
  const windowEnd = options.now.getTime() + horizonDays * 86_400_000;
  const unfolded = unfold(source);
  const parsed: Parsed[] = [];
  let buffer: string[] = [];
  let inside = false;
  let skippedUnknownZone = 0;

  for (const rawLine of unfolded.split("\n")) {
    const line = rawLine.replace(/\s+$/, "");
    if (line === "BEGIN:VEVENT") {
      inside = true;
      buffer = [];
      continue;
    }
    if (line === "END:VEVENT" && inside) {
      const event = parseEvent(buffer);
      inside = false;
      buffer = [];
      if (!event) {
        skippedUnknownZone++;
        continue;
      }
      if (event.cancelled || event.transparent) continue;
      // UID do feed de saída. Sem este corte, a casa que assina o próprio
      // link vê a reserva do EscapeMatch como horário ocupado.
      if (isOwnFeedUid(event.baseUid)) continue;
      parsed.push(event);
      continue;
    }
    if (inside && line.length > 0) buffer.push(line);
  }

  const overrides = new Map<string, Occurrence[]>();
  const occurrences: Occurrence[] = [];
  for (const event of parsed) {
    if (event.recurrenceId != null) {
      const list = overrides.get(event.baseUid) ?? [];
      list.push({
        uid: event.baseUid,
        start: toUtc(event.startWall, event.offsetHours),
        end: toUtc(event.endWall, event.offsetHours),
        allDay: event.allDay,
        replaces: event.recurrenceId,
      });
      overrides.set(event.baseUid, list);
      continue;
    }
    occurrences.push(...expand(event, windowStart, windowEnd));
  }

  const replaced = new Set<string>();
  for (const list of overrides.values()) {
    for (const item of list) {
      if (item.replaces != null) {
        replaced.add(`${item.uid}|${new Date(item.replaces).toISOString()}`);
      }
    }
  }

  const events: IcsEvent[] = [];
  const seen = new Set<string>();
  const add = (item: Occurrence) => {
    if (item.allDay && !includeAllDay) return;
    if (item.start >= windowEnd || item.end <= windowStart) return;
    if (item.end <= item.start) return;
    const key = `${item.uid}|${new Date(item.start).toISOString()}`;
    if (replaced.has(key) || seen.has(key)) return;
    seen.add(key);
    events.push({
      uid: key,
      startsAt: new Date(item.start).toISOString(),
      endsAt: new Date(item.end).toISOString(),
      allDay: item.allDay,
    });
  };
  for (const item of occurrences) add(item);
  for (const list of overrides.values()) for (const item of list) add(item);
  events.sort((a, b) => a.startsAt.localeCompare(b.startsAt));
  return {
    events: events.slice(0, maxEvents),
    skippedUnknownZone,
  };
}

export function buildReservationFeed(input: {
  roomName: string;
  reservations: {
    uid: string;
    startsAt: string;
    endsAt: string;
    occupiedSeats: number;
  }[];
  stampedAt?: Date;
}): string {
  const stamp = utcStamp(input.stampedAt ?? new Date("2026-12-15T12:00:00Z"));
  const lines = [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//EscapeMatch//Agenda da sala//PT",
    "CALSCALE:GREGORIAN",
    "METHOD:PUBLISH",
    `X-WR-CALNAME:${escapeText(`EscapeMatch · ${input.roomName}`)}`,
  ];
  for (const reservation of input.reservations) {
    const seats = reservation.occupiedSeats < 0 ? 0 : reservation.occupiedSeats;
    const description = seats === 1
      ? "Reserva no EscapeMatch. 1 vaga ocupada."
      : `Reserva no EscapeMatch. ${seats} vagas ocupadas.`;
    lines.push(
      "BEGIN:VEVENT",
      `UID:${escapeText(reservation.uid)}@escapematch.com.br`,
      `DTSTAMP:${stamp}`,
      `DTSTART:${utcStamp(new Date(reservation.startsAt))}`,
      `DTEND:${utcStamp(new Date(reservation.endsAt))}`,
      `SUMMARY:${escapeText(`EscapeMatch · ${input.roomName}`)}`,
      `DESCRIPTION:${escapeText(description)}`,
      "STATUS:CONFIRMED",
      "TRANSP:OPAQUE",
      "END:VEVENT",
    );
  }
  lines.push("END:VCALENDAR");
  return lines.map(fold).join("\r\n");
}

export function elementarSlotIsBusy(blocked: boolean, hasBooking: boolean): boolean {
  return blocked || hasBooking;
}

export function elementarSlotStart(date: string, time: string): string | null {
  const day = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date.trim());
  const clock = /^(\d{2}):(\d{2})$/.exec(time.trim());
  if (!day || !clock) return null;
  const year = Number(day[1]);
  const month = Number(day[2]);
  const dayNum = Number(day[3]);
  const hour = Number(clock[1]);
  const minute = Number(clock[2]);
  if (month < 1 || month > 12 || dayNum < 1 || dayNum > 31) return null;
  if (hour > 23 || minute > 59) return null;
  const wall = new Date(Date.UTC(year, month - 1, dayNum, hour, minute));
  return new Date(toUtc(wall, -3)).toISOString();
}

function isOwnFeedUid(uid: string): boolean {
  return uid.toLowerCase().endsWith("@escapematch.com.br");
}

function unfold(source: string): string {
  const normalized = source.replaceAll("\r\n", "\n").replaceAll("\r", "\n");
  let out = "";
  for (const line of normalized.split("\n")) {
    if ((line.startsWith(" ") || line.startsWith("\t")) && out.length > 0) {
      out += line.slice(1);
    } else {
      if (out.length > 0) out += "\n";
      out += line;
    }
  }
  return out;
}

function expand(event: Parsed, windowStart: number, windowEnd: number): Occurrence[] {
  const duration = event.endWall.getTime() - event.startWall.getTime();
  const startUtc = toUtc(event.startWall, event.offsetHours);
  const endUtc = toUtc(event.endWall, event.offsetHours);
  if (duration > 0 && !event.rule) {
    if (event.exdates.has(startUtc)) return [];
    return [{
      uid: event.baseUid,
      start: startUtc,
      end: endUtc,
      allDay: event.allDay,
      replaces: null,
    }];
  }
  if (!event.rule) return [];
  const out: Occurrence[] = [];
  let produced = 0;
  let steps = 0;
  let cursor = event.startWall;
  const hardStop = windowEnd + 2 * 86_400_000;
  while (steps < 4000 && produced < 2000) {
    steps++;
    const utc = toUtc(cursor, event.offsetHours);
    if (utc >= hardStop && cursor.getTime() > event.startWall.getTime()) break;
    if (event.rule.until && utc > event.rule.until.getTime()) break;
    if (matches(event.rule, event.startWall, cursor)) {
      if (!event.exdates.has(utc)) {
        if (event.rule.count != null && produced >= event.rule.count) break;
        produced++;
        const end = toUtc(new Date(cursor.getTime() + duration), event.offsetHours);
        if (end > windowStart && utc < windowEnd) {
          out.push({
            uid: event.baseUid,
            start: utc,
            end,
            allDay: event.allDay,
            replaces: null,
          });
        }
      }
    }
    const next = advance(event.rule, cursor);
    if (next.getTime() <= cursor.getTime()) break;
    cursor = next;
  }
  return out;
}

function matches(rule: Rule, start: Date, cursor: Date): boolean {
  if (cursor.getTime() < start.getTime()) return false;
  if (rule.freq === "DAILY") {
    const days = Math.round((cursor.getTime() - start.getTime()) / 86_400_000);
    return days >= 0 && days % rule.interval === 0;
  }
  if (rule.freq === "WEEKLY") {
    const day = weekday(cursor);
    if (rule.byday.length > 0 && !rule.byday.includes(day)) return false;
    if (rule.byday.length === 0 && day !== weekday(start)) return false;
    const weeks = weekIndex(start, cursor);
    return weeks >= 0 && weeks % rule.interval === 0;
  }
  if (rule.freq === "MONTHLY") {
    if (cursor.getUTCDate() !== start.getUTCDate()) return false;
    const months = (cursor.getUTCFullYear() - start.getUTCFullYear()) * 12 +
      cursor.getUTCMonth() - start.getUTCMonth();
    return months >= 0 && months % rule.interval === 0;
  }
  return false;
}

function advance(rule: Rule, cursor: Date): Date {
  if (rule.freq === "WEEKLY" && rule.byday.length > 0) {
    return new Date(cursor.getTime() + 86_400_000);
  }
  if (rule.freq === "DAILY") {
    return new Date(cursor.getTime() + rule.interval * 86_400_000);
  }
  if (rule.freq === "WEEKLY") {
    return new Date(cursor.getTime() + 7 * rule.interval * 86_400_000);
  }
  if (rule.freq === "MONTHLY") return addMonths(cursor, rule.interval);
  return new Date(cursor.getTime() + 86_400_000);
}

function weekday(value: Date): number {
  const js = value.getUTCDay();
  return js === 0 ? 7 : js;
}

function weekIndex(start: Date, cursor: Date): number {
  const startMonday = start.getTime() - (weekday(start) - 1) * 86_400_000;
  const cursorMonday = cursor.getTime() - (weekday(cursor) - 1) * 86_400_000;
  return Math.round((cursorMonday - startMonday) / 86_400_000) / 7;
}

function addMonths(value: Date, months: number): Date {
  const monthIndex = value.getUTCMonth() + months;
  const year = value.getUTCFullYear() + Math.floor(monthIndex / 12);
  const month = ((monthIndex % 12) + 12) % 12;
  const last = new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
  const day = Math.min(value.getUTCDate(), last);
  return new Date(Date.UTC(
    year,
    month,
    day,
    value.getUTCHours(),
    value.getUTCMinutes(),
    value.getUTCSeconds(),
  ));
}

function parseEvent(lines: string[]): Parsed | null {
  const props = new Map<string, Property[]>();
  for (const line of lines) {
    const property = readProperty(line);
    if (!property) continue;
    const list = props.get(property.name) ?? [];
    list.push(property);
    props.set(property.name, list);
  }
  const uid = props.get("UID")?.[0]?.value.trim() ?? "";
  if (!uid) return null;
  const status = (props.get("STATUS")?.[0]?.value ?? "").toUpperCase();
  const transp = (props.get("TRANSP")?.[0]?.value ?? "").toUpperCase();
  const start = readStamp(props.get("DTSTART")?.[0]);
  if (!start) return null;
  const endProp = props.get("DTEND")?.[0];
  const duration = readDuration(props.get("DURATION")?.[0]?.value);
  let end: Stamp;
  if (endProp) {
    const parsed = readStamp(endProp);
    if (!parsed || parsed.offsetHours !== start.offsetHours) return null;
    end = parsed;
  } else if (duration != null) {
    end = {
      wall: new Date(start.wall.getTime() + duration),
      offsetHours: start.offsetHours,
      allDay: start.allDay,
    };
  } else if (start.allDay) {
    end = {
      wall: new Date(start.wall.getTime() + 86_400_000),
      offsetHours: start.offsetHours,
      allDay: true,
    };
  } else {
    return null;
  }
  if (end.wall.getTime() <= start.wall.getTime()) return null;
  const exdates = new Set<number>();
  for (const property of props.get("EXDATE") ?? []) {
    for (const piece of property.value.split(",")) {
      const stamp = readStamp({
        name: "EXDATE",
        params: property.params,
        value: piece.trim(),
      });
      if (stamp) exdates.add(toUtc(stamp.wall, stamp.offsetHours));
    }
  }
  let recurrenceId: number | null = null;
  const recurrence = props.get("RECURRENCE-ID")?.[0];
  if (recurrence) {
    const stamp = readStamp(recurrence);
    if (!stamp) return null;
    recurrenceId = toUtc(stamp.wall, stamp.offsetHours);
  }
  return {
    baseUid: uid,
    startWall: start.wall,
    endWall: end.wall,
    offsetHours: start.offsetHours,
    allDay: start.allDay,
    cancelled: status === "CANCELLED",
    transparent: transp === "TRANSPARENT",
    rule: readRule(props.get("RRULE")?.[0]?.value),
    exdates,
    recurrenceId,
  };
}

function readProperty(line: string): Property | null {
  let quoted = false;
  let colon = -1;
  for (let i = 0; i < line.length; i++) {
    if (line[i] === '"') quoted = !quoted;
    if (line[i] === ":" && !quoted) {
      colon = i;
      break;
    }
  }
  if (colon <= 0) return null;
  const left = line.slice(0, colon);
  const value = unescapeText(line.slice(colon + 1));
  const bits: string[] = [];
  let current = "";
  quoted = false;
  for (const char of left) {
    if (char === '"') quoted = !quoted;
    if (char === ";" && !quoted) {
      bits.push(current);
      current = "";
    } else {
      current += char;
    }
  }
  bits.push(current);
  if (!bits[0]) return null;
  const params: Record<string, string> = {};
  for (const bit of bits.slice(1)) {
    const eq = bit.indexOf("=");
    if (eq <= 0) continue;
    let param = bit.slice(eq + 1).trim();
    if (param.length >= 2 && param.startsWith('"') && param.endsWith('"')) {
      param = param.slice(1, -1);
    }
    params[bit.slice(0, eq).toUpperCase()] = param;
  }
  return { name: bits[0].toUpperCase(), params, value };
}

function unescapeText(value: string): string {
  let out = "";
  for (let i = 0; i < value.length; i++) {
    if (value[i] === "\\" && i + 1 < value.length) {
      const next = value[i + 1];
      out += next === "n" || next === "N" ? "\n" : next;
      i++;
    } else {
      out += value[i];
    }
  }
  return out;
}

function readStamp(property: Property | undefined): Stamp | null {
  if (!property) return null;
  const raw = property.value.trim();
  const match = /^(\d{8})(T(\d{6})Z?)?$/.exec(raw);
  if (!match) return null;
  const day = match[1];
  const year = Number(day.slice(0, 4));
  const month = Number(day.slice(4, 6));
  const date = Number(day.slice(6, 8));
  const clock = match[3];
  const hour = clock ? Number(clock.slice(0, 2)) : 0;
  const minute = clock ? Number(clock.slice(2, 4)) : 0;
  const second = clock ? Number(clock.slice(4, 6)) : 0;
  if (month < 1 || month > 12 || date < 1 || date > 31 || hour > 23) return null;
  const wall = new Date(Date.UTC(year, month - 1, date, hour, minute, second));
  const dateOnly = clock == null;
  if (raw.endsWith("Z") && clock) {
    return { wall, offsetHours: 0, allDay: false };
  }
  const zone = property.params.TZID?.toUpperCase();
  if (!zone) {
    return { wall, offsetHours: -3, allDay: dateOnly };
  }
  const offset = ZONE_OFFSETS[zone];
  if (offset == null) return null;
  return { wall, offsetHours: offset, allDay: dateOnly };
}

function readDuration(raw: string | undefined): number | null {
  if (!raw) return null;
  const match = /^([+-])?P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/.exec(
    raw.trim().toUpperCase(),
  );
  if (!match) return null;
  let ms = (Number(match[2] ?? 0) * 86_400 +
    Number(match[3] ?? 0) * 3600 +
    Number(match[4] ?? 0) * 60 +
    Number(match[5] ?? 0)) * 1000;
  if (match[1] === "-") ms = -ms;
  return ms === 0 ? null : ms;
}

function readRule(raw: string | undefined): Rule | null {
  if (!raw) return null;
  const parts: Record<string, string> = {};
  for (const bit of raw.split(";")) {
    const eq = bit.indexOf("=");
    if (eq <= 0) continue;
    parts[bit.slice(0, eq).toUpperCase()] = bit.slice(eq + 1);
  }
  const freq = (parts.FREQ ?? "").toUpperCase();
  if (freq !== "DAILY" && freq !== "WEEKLY" && freq !== "MONTHLY") return null;
  const interval = Number(parts.INTERVAL ?? "1");
  if (!Number.isInteger(interval) || interval < 1) return null;
  const count = parts.COUNT == null ? null : Number(parts.COUNT);
  let until: Date | null = null;
  if (parts.UNTIL) {
    const stamp = readStamp({ name: "UNTIL", params: {}, value: parts.UNTIL });
    if (!stamp) return null;
    until = new Date(toUtc(stamp.wall, stamp.offsetHours));
  }
  const byday: number[] = [];
  const names: Record<string, number> = {
    MO: 1,
    TU: 2,
    WE: 3,
    TH: 4,
    FR: 5,
    SA: 6,
    SU: 7,
  };
  if (parts.BYDAY) {
    for (const token of parts.BYDAY.split(",")) {
      const name = token.trim().toUpperCase();
      if (/\d/.test(name) || names[name] == null) return null;
      byday.push(names[name]);
    }
  }
  return { freq, interval, count: Number.isInteger(count) ? count : null, until, byday };
}

function toUtc(wall: Date, offsetHours: number): number {
  return wall.getTime() - offsetHours * 3_600_000;
}

function utcStamp(instant: Date): string {
  const utc = new Date(instant);
  const two = (value: number) => value.toString().padStart(2, "0");
  return `${utc.getUTCFullYear()}${two(utc.getUTCMonth() + 1)}${two(utc.getUTCDate())}` +
    `T${two(utc.getUTCHours())}${two(utc.getUTCMinutes())}${two(utc.getUTCSeconds())}Z`;
}

function escapeText(value: string): string {
  return value.replaceAll("\\", "\\\\").replaceAll("\n", "\\n").replaceAll(",", "\\,").replaceAll(";", "\\;");
}

function fold(line: string): string {
  const bytes = new TextEncoder().encode(line);
  if (bytes.length <= 75) return line;
  let out = "";
  let start = 0;
  let budget = 75;
  const decode = new TextDecoder();
  while (start < bytes.length) {
    let end = Math.min(start + budget, bytes.length);
    while (end > start && end < bytes.length && (bytes[end] & 0xc0) === 0x80) end--;
    if (end === start) end = Math.min(start + budget, bytes.length);
    if (start > 0) out += "\r\n ";
    out += decode.decode(bytes.subarray(start, end));
    start = end;
    budget = 74;
  }
  return out;
}
