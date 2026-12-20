import { assertEquals } from "jsr:@std/assert@1";
import { handleCalendarSync, handleCalendarSyncNow, type CalendarDb } from "./calendar_sync.ts";
import {
  loadOffstation,
  offstationDue,
  offstationManualAllowed,
  offstationMonths,
  offstationSlotIsBusy,
  offstationSlotStart,
  parseOffstationActivities,
  parseOffstationSchedule,
} from "./offstation_adrena.ts";

const secret = "segredo-de-teste";

Deno.test("GC_marked ocupa mesmo com blocked falso", () => {
  assertEquals(offstationSlotIsBusy(false, true), true);
  assertEquals(offstationSlotIsBusy(true, false), true);
  assertEquals(offstationSlotIsBusy(true, null), true);
  assertEquals(offstationSlotIsBusy(false, null), false);
  assertEquals(offstationSlotIsBusy(false, false), false);
  const hours = parseOffstationSchedule({
    success: true,
    data: [{
      date: "2026-12-16",
      availableHours: [
        { start: "14:00", blocked: false, GC_marked: true },
        { start: "18:00", blocked: false, GC_marked: null },
        { start: "21:30", blocked: true, GC_marked: null },
      ],
    }],
  }, "9");
  assertEquals(hours.map((hour) => [hour.start, hour.busy]), [
    ["14:00", true],
    ["18:00", false],
    ["21:30", true],
  ]);
  assertEquals(
    offstationSlotStart("2026-12-16", "14:00"),
    "2026-12-16T17:00:00.000Z",
  );
});

Deno.test("a virada de ano pede dezembro e janeiro", () => {
  const now = new Date("2026-12-31T23:30:00.000Z");
  assertEquals(offstationMonths(now, 7), [
    { year: 2026, month: 12 },
    { year: 2027, month: 1 },
  ]);
  const stillDecember = new Date("2026-12-31T02:00:00.000Z");
  assertEquals(offstationMonths(stillDecember, 1), [
    { year: 2026, month: 12 },
  ]);
  const newYearEve = new Date("2027-01-01T02:30:00.000Z");
  assertEquals(offstationMonths(newYearEve, 1), [
    { year: 2026, month: 12 },
    { year: 2027, month: 1 },
  ]);
});

Deno.test("atividade nova não entra na lista do que já tem sala", () => {
  const activities = parseOffstationActivities({
    success: true,
    data: {
      cpf: "00000000000",
      cnpj: "00000000000000",
      adventures: [
        { pk_adventure: 9, title: "Sala Operação Rússia" },
        { pk_adventure: 388, title: "Desafio Puzzle Room" },
        { pk_adventure: "388", title: "repetida" },
      ],
    },
  });
  assertEquals(activities, [
    { pk: "9", title: "Sala Operação Rússia" },
    { pk: "388", title: "Desafio Puzzle Room" },
  ]);
  assertEquals(JSON.stringify(activities).includes("00000000000"), false);
});

Deno.test("livre vira ocupado e a grade de janeiro não duplica o dia", async () => {
  const now = new Date("2026-12-31T15:00:00.000Z");
  const december = {
    success: true,
    data: [{
      date: "2027-01-01",
      availableHours: [{ start: "14:00", blocked: false, GC_marked: null }],
    }],
  };
  const januaryBusy = {
    success: true,
    data: [{
      date: "2027-01-01",
      availableHours: [{ start: "14:00", blocked: false, GC_marked: true }],
    }],
  };
  const company = {
    success: true,
    data: {
      cpf: "52998224725",
      adventures: [
        { pk_adventure: 9, title: "Sala Operação Rússia" },
        { pk_adventure: 388, title: "Desafio Puzzle Room" },
      ],
    },
  };
  let january = false;
  const seen: string[] = [];
  const first = await loadOffstation({
    fantasyName: "puzzle-room-curitiba",
    pkAdventure: "9",
    horizonDays: 2,
    durationMinutes: 60,
    now,
    paceMs: 0,
    mappedPks: ["9"],
    fetchImpl: (input) => {
      const url = String(input);
      seen.push(url);
      if (url.includes("get-by-fantasy-name")) {
        return Promise.resolve(Response.json(company));
      }
      if (url.includes("month=1")) {
        january = true;
        return Promise.resolve(Response.json({
          success: true,
          data: [{
            date: "2027-01-01",
            availableHours: [{ start: "14:00", blocked: false, GC_marked: null }],
          }],
        }));
      }
      return Promise.resolve(Response.json(december));
    },
  });
  assertEquals(january, true);
  assertEquals(first.blocks, []);
  assertEquals(first.slots, [{
    starts_at: "2027-01-01T17:00:00.000Z",
    open: true,
  }]);
  assertEquals(first.unmapped, [{
    external_id: "388",
    title: "Desafio Puzzle Room",
  }]);
  assertEquals(JSON.stringify(first).includes("52998224725"), false);

  const second = await loadOffstation({
    fantasyName: "puzzle-room-curitiba",
    pkAdventure: "9",
    horizonDays: 2,
    durationMinutes: 60,
    now,
    paceMs: 0,
    mappedPks: ["9"],
    skipCatalog: true,
    fetchImpl: (input) => {
      const url = String(input);
      if (url.includes("month=1")) return Promise.resolve(Response.json(januaryBusy));
      return Promise.resolve(Response.json(december));
    },
  });
  assertEquals(second.blocks, [{
    uid: "offstation:9:2027-01-01:14:00",
    starts_at: "2027-01-01T17:00:00.000Z",
    ends_at: "2027-01-01T18:00:00.000Z",
  }]);
  assertEquals(second.slots[0].open, false);
  assertEquals(second.unmapped, null);
  assertEquals(seen[0].includes("month=12"), true);
  assertEquals(seen[1].includes("month=1"), true);
  assertEquals(seen[2].includes("name=puzzle-room-curitiba"), true);
});

Deno.test("falha de uma sala não impede a outra e o intervalo mínimo segura", async () => {
  const now = new Date("2026-06-15T15:00:00.000Z");
  const calls: string[] = [];
  const rpc: { name: string; args: Record<string, unknown> }[] = [];
  const rows = [
    connection("sala-a", "2026-06-15T14:00:00.000Z"),
    connection("sala-b", null),
  ];
  const admin = fakeAdmin(rows, rpc);
  const response = await handleCalendarSync(request(), {
    env: env(),
    admin,
    now,
    offstationPaceMs: 0,
    fetch: (input) => {
      const url = String(input);
      calls.push(url);
      if (url.includes("pkAdventure=9")) {
        return Promise.resolve(new Response("no", { status: 500 }));
      }
      if (url.includes("get-all-schedule")) {
        return Promise.resolve(Response.json({
          success: true,
          data: [{
            date: "2026-06-16",
            availableHours: [
              { start: "14:00", blocked: false, GC_marked: true },
              { start: "18:00", blocked: false, GC_marked: null },
            ],
          }],
        }));
      }
      return Promise.resolve(Response.json({
        success: true,
        data: { adventures: [{ pk_adventure: 61, title: "Sala Hacker" }] },
      }));
    },
  });
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { synced: 1, failed: 1 });
  const replaced = rpc.filter((call) => call.name === "replace_calendar_busy");
  assertEquals(replaced.length, 1);
  assertEquals(replaced[0].args.p_connection_id, "sala-b");
  const blocks = replaced[0].args.p_blocks as { uid: string }[];
  assertEquals(blocks.map((block) => block.uid), ["offstation:61:2026-06-16:14:00"]);
  const sessions = rpc.find((call) => call.name === "sync_integrated_room_sessions");
  const slots = sessions?.args.p_slots as { open: boolean; starts_at: string }[];
  assertEquals(slots.find((slot) => slot.starts_at.endsWith("17:00:00.000Z"))?.open, false);
  assertEquals(slots.find((slot) => slot.starts_at.endsWith("21:00:00.000Z"))?.open, true);
  assertEquals(
    rpc.some((call) => call.name === "record_calendar_unmapped_activities"),
    true,
  );
  assertEquals(calls.some((url) => url.includes("pkAdventure=9")), true);
  assertEquals(calls.some((url) => url.includes("pkAdventure=61")), true);

  calls.length = 0;
  const held = await handleCalendarSync(request(), {
    env: env(),
    admin: fakeAdmin([connection("sala-b", "2026-06-15T15:00:00.000Z")], []),
    now: new Date("2026-06-15T15:10:00.000Z"),
    offstationPaceMs: 0,
    fetch: () => {
      calls.push("nao");
      return Promise.resolve(new Response("no", { status: 500 }));
    },
  });
  assertEquals(await held.json(), { synced: 0, failed: 0 });
  assertEquals(calls, []);
  assertEquals(
    offstationDue("offstation_adrena", 10, "2026-06-15T15:00:00.000Z", new Date("2026-06-15T15:14:00.000Z")),
    false,
  );
  assertEquals(
    offstationDue("offstation_adrena", 60, "2026-06-15T14:30:00.000Z", new Date("2026-06-15T15:00:00.000Z")),
    false,
  );
  assertEquals(
    offstationManualAllowed("2026-06-15T15:00:00.000Z", new Date("2026-06-15T15:10:00.000Z")),
    false,
  );
});

Deno.test("buscar agora dentro de 15 minutos não chama a Offstation", async () => {
  const calls: string[] = [];
  const row = connection("sala-b", "2026-06-15T15:00:00.000Z");
  const response = await handleCalendarSyncNow(
    new Request("https://example.test/calendar-sync-now", {
      method: "POST",
      body: JSON.stringify({ connection_id: "11111111-1111-4111-8111-111111111111" }),
    }),
    {
      env: env(),
      now: new Date("2026-06-15T15:10:00.000Z"),
      offstationPaceMs: 0,
      fetch: () => {
        calls.push("nao");
        return Promise.resolve(new Response("no", { status: 500 }));
      },
      user: {
        from: () => {
          throw new Error("nao lê tabela");
        },
        rpc: () => Promise.resolve({ data: { id: row.id }, error: null }),
      },
      admin: {
        from: () => {
          const one = {
            select: () => one,
            eq: () => one,
            in: () => one,
            gte: () => one,
            lte: () => one,
            is: () => one,
            neq: () => one,
            order: () => one,
            range: () => one,
            limit: () => one,
            maybeSingle: () => Promise.resolve({
              data: {
                ...row,
                id: "11111111-1111-4111-8111-111111111111",
              },
              error: null,
            }),
            then: (
              resolve: (value: { data: unknown; error: null }) => unknown,
            ) => Promise.resolve({ data: null, error: null }).then(resolve),
          };
          return one;
        },
        rpc: () => Promise.resolve({ data: null, error: null }),
      } as unknown as CalendarDb,
    },
  );
  assertEquals(response.status, 422);
  assertEquals(await response.json(), {
    error: "A Offstation pede no mínimo 15 minutos entre buscas.",
  });
  assertEquals(calls, []);
});

function request(): Request {
  return new Request("https://example.test/calendar-sync", {
    method: "POST",
    headers: { "x-calendar-sync-secret": secret },
  });
}

function env() {
  return {
    get: (name: string) => name === "CALENDAR_SYNC_SECRET" ? secret : undefined,
  };
}

function connection(id: string, lastSyncedAt: string | null) {
  const pk = id === "sala-a" ? "9" : "61";
  return {
    id,
    venue_id: "casa",
    room_id: `room-${id}`,
    provider: "offstation_adrena",
    public_config: { fantasyName: "puzzle-room-curitiba", pkAdventure: pk },
    import_all_day: false,
    horizon_days: 7,
    sync_interval_minutes: 15,
    last_synced_at: lastSyncedAt,
    enabled: true,
  };
}

function fakeAdmin(
  rows: ReturnType<typeof connection>[],
  rpc: { name: string; args: Record<string, unknown> }[],
): CalendarDb {
  return {
    from(table: string) {
      let start = 0;
      let end = 49;
      let ranged = false;
      const self = {
        select: () => self,
        eq: () => self,
        in: () => self,
        gte: () => self,
        lte: () => self,
        is: () => self,
        neq: () => self,
        order: () => self,
        range: (from: number, to: number) => {
          ranged = true;
          start = from;
          end = to;
          return self;
        },
        limit: () => self,
        maybeSingle: () => {
          if (table === "calendar_connection_secrets") {
            return Promise.resolve({ data: { secret: "" }, error: null });
          }
          if (table === "rooms") {
            return Promise.resolve({ data: { duration_minutes: 60 }, error: null });
          }
          return Promise.resolve({ data: null, error: null });
        },
        then: (
          resolve: (value: { data: unknown; error: null }) => unknown,
          reject?: (reason: unknown) => unknown,
        ) => {
          const data = table === "calendar_connections"
            ? (ranged ? rows.slice(start, end + 1) : rows)
            : [];
          return Promise.resolve({ data, error: null }).then(resolve, reject);
        },
      };
      return self;
    },
    rpc(name: string, args: Record<string, unknown>) {
      rpc.push({ name, args });
      return Promise.resolve({ data: null, error: null });
    },
  } as unknown as CalendarDb;
}
