import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import {
  fetchPublicText,
  handleCalendarSync,
  isPrivateIp,
  loadConnections,
  type CalendarDb,
  type PinnedRequest,
  type PinnedResponse,
} from "./calendar_sync.ts";

const blocked = "Esse endereço não é uma agenda pública.";

Deno.test("IPv6 entre colchetes, mapeado e não especificado são rede interna", () => {
  const privateHosts = [
    "[::1]",
    "::1",
    "::",
    "[::]",
    "::ffff:127.0.0.1",
    "[::ffff:127.0.0.1]",
    "::ffff:7f00:1",
    "::ffff:7f00:0001",
    "::ffff:10.1.2.3",
    "::ffff:a00:1",
    "fc00::1",
    "fd12:3456::1",
    "fe80::1",
    "febf::",
    "127.0.0.1",
    "10.0.0.1",
    "192.168.0.1",
    "172.16.0.1",
    "169.254.169.254",
    "0.0.0.0",
  ];
  for (const host of privateHosts) {
    assertEquals(isPrivateIp(host), true, host);
  }
  assertEquals(isPrivateIp("8.8.8.8"), false);
  assertEquals(isPrivateIp("1.1.1.1"), false);
  assertEquals(isPrivateIp("2001:db8::1"), false);
  assertEquals(isPrivateIp("::ffff:8.8.8.8"), false);
  assertEquals(isPrivateIp("::ffff:0808:0808"), false);
  assertEquals(isPrivateIp("calendar.google.com"), false);
});

Deno.test("o fetch recusa o literal IPv6 e não abre conexão", async () => {
  const urls = [
    "https://[::1]/agenda.ics",
    "https://[::ffff:127.0.0.1]/agenda.ics",
    "https://[::ffff:7f00:1]/agenda.ics",
    "https://[::]/agenda.ics",
  ];
  for (const url of urls) {
    let opened = false;
    await assertRejects(
      () =>
        fetchPublicText(url, {
          lookup: () => {
            opened = true;
            return Promise.resolve(["8.8.8.8"]);
          },
          request: () => {
            opened = true;
            return Promise.reject(new Error("nao conectar"));
          },
        }),
      Error,
      blocked,
    );
    assertEquals(opened, false, url);
  }
});

Deno.test("DNS que devolve IPv4 mapeado em IPv6 não é seguido", async () => {
  let opened = false;
  await assertRejects(
    () =>
      fetchPublicText("https://rebind.example/agenda.ics", {
        lookup: () => Promise.resolve(["::ffff:127.0.0.1", "8.8.8.8"]),
        request: () => {
          opened = true;
          return Promise.reject(new Error("nao conectar"));
        },
      }),
    Error,
    blocked,
  );
  assertEquals(opened, false);
});

Deno.test("a conexão usa o IP já conferido, não o nome", async () => {
  const seen: PinnedRequest[] = [];
  const text = await fetchPublicText(
    "https://calendar.google.com/calendar/ical/sala/basic.ics",
    {
      lookup: () => Promise.resolve(["8.8.8.8"]),
      request: (target) => {
        seen.push(target);
        return Promise.resolve(ok("BEGIN:VCALENDAR\r\nEND:VCALENDAR\r\n"));
      },
    },
  );
  assertEquals(text.includes("BEGIN:VCALENDAR"), true);
  assertEquals(seen, [{
    ip: "8.8.8.8",
    port: 443,
    serverName: "calendar.google.com",
    path: "/calendar/ical/sala/basic.ics",
  }]);
});

Deno.test("redirect manual para loopback IPv6 é recusado no salto", async () => {
  let calls = 0;
  await assertRejects(
    () =>
      fetchPublicText("https://agenda.example/feed.ics", {
        lookup: (host) => {
          if (host === "agenda.example") return Promise.resolve(["1.1.1.1"]);
          return Promise.resolve(["::1"]);
        },
        request: () => {
          calls++;
          return Promise.resolve({
            status: 302,
            headers: new Headers({ location: "https://[::1]/secreto" }),
            body: new Uint8Array(),
          });
        },
      }),
    Error,
    blocked,
  );
  assertEquals(calls, 1);
});

Deno.test("redirect para nome que resolve em rede interna não conecta de novo", async () => {
  const called: string[] = [];
  await assertRejects(
    () =>
      fetchPublicText("https://agenda.example/feed.ics", {
        lookup: (host) => {
          if (host === "agenda.example") return Promise.resolve(["1.1.1.1"]);
          return Promise.resolve(["10.1.2.3"]);
        },
        request: (target) => {
          called.push(target.ip);
          return Promise.resolve({
            status: 302,
            headers: new Headers({ location: "https://interno.example/feed.ics" }),
            body: new Uint8Array(),
          });
        },
      }),
    Error,
    blocked,
  );
  assertEquals(called, ["1.1.1.1"]);
});

Deno.test("a sincronização lê todas as salas, as nunca buscadas primeiro", async () => {
  const rows = Array.from({ length: 51 }, (_, index) => ({
    id: `conn-${index}`,
    room_id: `room-${index}`,
    provider: "desconhecido",
    public_config: {},
    import_all_day: false,
    horizon_days: 90,
    sync_interval_minutes: 15,
    last_synced_at: null,
    enabled: true,
  }));
  const ranges: Array<[number, number]> = [];
  let ordered = false;
  let marks = 0;
  const admin = {
    from(table: string) {
      if (table === "calendar_connections") {
        let start = 0;
        let end = 49;
        const builder = {
          select: () => builder,
          eq: () => builder,
          order: (_column: string, options: { ascending: boolean; nullsFirst: boolean }) => {
            ordered = options.ascending === true && options.nullsFirst === true;
            return builder;
          },
          range: (from: number, to: number) => {
            start = from;
            end = to;
            ranges.push([from, to]);
            return builder;
          },
          limit: () => builder,
          then: (
            resolve: (value: { data: unknown; error: null }) => unknown,
            reject?: (reason: unknown) => unknown,
          ) =>
            Promise.resolve({
              data: rows.slice(start, end + 1),
              error: null,
            }).then(resolve, reject),
        };
        return builder;
      }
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
        then: (
          resolve: (value: { data: unknown; error: null }) => unknown,
        ) => Promise.resolve({ data: null, error: null }).then(resolve),
      };
      return one;
    },
    rpc(name: string) {
      if (name === "mark_calendar_sync_error") marks++;
      return Promise.resolve({ data: null, error: null });
    },
  } as unknown as CalendarDb;

  const loaded = await loadConnections(admin);
  assertEquals(ordered, true);
  assertEquals(ranges, [[0, 49], [50, 99]]);
  assertEquals(loaded.length, 51);
  assertEquals(loaded[0].id, "conn-0");
  assertEquals(loaded[50].id, "conn-50");

  const response = await handleCalendarSync(
    new Request("https://example.test/calendar-sync", {
      method: "POST",
      headers: { "x-calendar-sync-secret": "segredo" },
    }),
    {
      env: {
        get: (name) => name === "CALENDAR_SYNC_SECRET" ? "segredo" : undefined,
      },
      admin,
      now: new Date("2026-12-15T12:00:00Z"),
    },
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { synced: 0, failed: 51 });
  assertEquals(marks, 51);
});

function ok(text: string): PinnedResponse {
  return {
    status: 200,
    headers: new Headers({ "content-length": String(new TextEncoder().encode(text).byteLength) }),
    body: new TextEncoder().encode(text),
  };
}
