import { assertEquals } from "jsr:@std/assert@1";
import { parseIcsEvents } from "./ics_parse.ts";

Deno.test("reserva publicada pelo EscapeMatch não volta como horário ocupado", () => {
  const result = parseIcsEvents(
    `BEGIN:VCALENDAR
BEGIN:VEVENT
UID:grupo-1@escapematch.com.br
DTSTART:20261215T220000Z
DTEND:20261215T233000Z
END:VEVENT
BEGIN:VEVENT
UID:GRUPO-2@EscapeMatch.com.br
DTSTART:20261216T220000Z
DTEND:20261216T233000Z
END:VEVENT
BEGIN:VEVENT
UID:cliente-fora
DTSTART:20261217T220000Z
DTEND:20261217T233000Z
END:VEVENT
END:VCALENDAR`,
    { now: new Date("2026-12-15T12:00:00Z") },
  );
  assertEquals(result.skippedUnknownZone, 0);
  assertEquals(result.events.length, 1);
  assertEquals(result.events[0].uid.startsWith("cliente-fora|"), true);
  assertEquals(result.events[0].startsAt, "2026-12-17T22:00:00.000Z");
});
