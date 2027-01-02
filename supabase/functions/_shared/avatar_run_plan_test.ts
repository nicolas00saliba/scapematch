import { assertEquals } from "jsr:@std/assert@1";
import { planAvatarRun } from "./avatar_run_plan.ts";

Deno.test("--so-varrer sozinho só lê e não limpa a fila", () => {
  const plan = planAvatarRun(["--so-varrer"]);
  assertEquals(plan.error, null);
  assertEquals(plan.migrate, false);
  assertEquals(plan.dropLeftovers, false);
  assertEquals(plan.cleanQueue, false);
  assertEquals(plan.apply, false);
});

Deno.test("--so-varrer com --apply é recusado e não limpa nada", () => {
  for (const args of [
    ["--so-varrer", "--apply"],
    ["--apply", "--so-varrer"],
    ["--so-varrer", "--apagar-sobras"],
    ["--so-varrer", "--apply", "--apagar-sobras"],
  ]) {
    const plan = planAvatarRun(args);
    assertEquals(typeof plan.error, "string");
    assertEquals(plan.cleanQueue, false);
    assertEquals(plan.dropLeftovers, false);
    assertEquals(plan.apply, false);
  }
});

Deno.test("sem --apply é simulação: não limpa a fila", () => {
  const plan = planAvatarRun(["--apagar-sobras"]);
  assertEquals(plan.error, null);
  assertEquals(plan.apply, false);
  assertEquals(plan.cleanQueue, false);
  assertEquals(plan.migrate, true);
});

Deno.test("--apply migra e limpa a fila", () => {
  const plan = planAvatarRun(["--apply", "--apagar-sobras"]);
  assertEquals(plan, {
    apply: true,
    migrate: true,
    dropLeftovers: true,
    cleanQueue: true,
    error: null,
  });
});
