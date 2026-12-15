import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import {
  fetchPublicText,
  handleCalendarSync,
  handleCalendarSyncNow,
  isPrivateIp,
  type CalendarDb,
} from "./calendar_sync.ts";

Deno.test("um request que nunca resolve estoura o tempo da busca", async () => {
  const started = Date.now();
  await assertRejects(
    () =>
      fetchPublicText("https://agenda.example/feed.ics", {
        lookup: () => Promise.resolve(["1.1.1.1"]),
        request: () => new Promise(() => {}),
        requestTimeoutMs: 40,
      }),
    Error,
    "não respondeu a tempo",
  );
  assertEquals(Date.now() - started < 2_000, true);
});

Deno.test("o cron para no orçamento e deixa o resto para o próximo ciclo", async () => {
  const rows = [0, 1].map((index) => ({
    id: `conn-${index}`,
    room_id: `room-${index}`,
    provider: "ical",
    public_config: {},
    import_all_day: false,
    horizon_days: 90,
    sync_interval_minutes: 15,
    last_synced_at: null,
    enabled: true,
  }));
  let marks = 0;
  const admin = pagingAdmin(rows, () => {
    marks++;
  });
  const response = await handleCalendarSync(
    new Request("https://example.test/calendar-sync", {
      method: "POST",
      headers: { "x-calendar-sync-secret": "segredo" },
    }),
    {
      env: { get: (name) => name === "CALENDAR_SYNC_SECRET" ? "segredo" : undefined },
      admin,
      now: new Date("2026-12-15T12:00:00Z"),
      budgetMs: 0,
    },
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { synced: 0, failed: 0 });
  assertEquals(marks, 0);
});

Deno.test("buscar agora lê só a conexão pedida", async () => {
  const queries: string[] = [];
  let ranged = false;
  const row = {
    id: "11111111-1111-4111-8111-111111111111",
    room_id: "room-1",
    provider: "desconhecido",
    public_config: {},
    import_all_day: false,
    horizon_days: 90,
    sync_interval_minutes: 15,
    last_synced_at: null,
    enabled: true,
  };
  const admin = {
    from(table: string) {
      queries.push(table);
      const builder = {
        select: () => builder,
        eq: () => builder,
        in: () => builder,
        gte: () => builder,
        lte: () => builder,
        is: () => builder,
        neq: () => builder,
        order: () => builder,
        range: () => {
          ranged = true;
          return builder;
        },
        limit: () => builder,
        maybeSingle: () =>
          Promise.resolve({
            data: table === "calendar_connections" ? row : null,
            error: null,
          }),
        then: (resolve: (value: { data: unknown; error: null }) => unknown) =>
          Promise.resolve({ data: null, error: null }).then(resolve),
      };
      return builder;
    },
    rpc() {
      return Promise.resolve({ data: null, error: null });
    },
  } as unknown as CalendarDb;
  const response = await handleCalendarSyncNow(
    new Request("https://example.test/calendar-sync-now", {
      method: "POST",
      headers: { authorization: "Bearer teste" },
      body: JSON.stringify({ connection_id: row.id }),
    }),
    {
      env: { get: () => undefined },
      admin,
      user: {
        from: () => {
          throw new Error("o usuário não lista as salas");
        },
        rpc: () => Promise.resolve({ data: { id: row.id }, error: null }),
      } as unknown as CalendarDb,
      now: new Date("2026-12-15T12:00:00Z"),
    },
  );
  assertEquals(response.status, 422);
  assertEquals(ranged, false);
  assertEquals(queries.includes("calendar_connections"), true);
  assertEquals(queries.filter((table) => table === "calendar_connections").length, 1);
});

Deno.test("prefixos de tradução, multicast e IPv6 ilegível são internos", () => {
  const blocked = [
    "64:ff9b::8.8.8.8",
    "2002:0808:0808::",
    "::8.8.8.8",
    "::10.0.0.1",
    "fec0::1",
    "ff02::1",
    "gggg::1",
    "192.0.0.8",
    "198.18.0.1",
    "198.19.1.1",
    "224.0.0.1",
    "255.255.255.255",
  ];
  for (const host of blocked) {
    assertEquals(isPrivateIp(host), true, host);
  }
  assertEquals(isPrivateIp("192.0.2.1"), false);
  assertEquals(isPrivateIp("8.8.8.8"), false);
});

function pagingAdmin(
  rows: Array<Record<string, unknown>>,
  onMark: () => void,
): CalendarDb {
  return {
    from(table: string) {
      if (table !== "calendar_connections") {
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
          maybeSingle: () => Promise.resolve({ data: null, error: null }),
          then: (resolve: (value: { data: unknown; error: null }) => unknown) =>
            Promise.resolve({ data: null, error: null }).then(resolve),
        };
        return one;
      }
      let start = 0;
      let end = 49;
      const builder = {
        select: () => builder,
        eq: () => builder,
        in: () => builder,
        gte: () => builder,
        lte: () => builder,
        is: () => builder,
        neq: () => builder,
        order: () => builder,
        range: (from: number, to: number) => {
          start = from;
          end = to;
          return builder;
        },
        limit: () => builder,
        maybeSingle: () => Promise.resolve({ data: null, error: null }),
        then: (resolve: (value: { data: unknown; error: null }) => unknown) =>
          Promise.resolve({
            data: rows.slice(start, end + 1),
            error: null,
          }).then(resolve),
      };
      return builder;
    },
    rpc(name: string) {
      if (name === "mark_calendar_sync_error") onMark();
      return Promise.resolve({ data: null, error: null });
    },
  } as unknown as CalendarDb;
}
