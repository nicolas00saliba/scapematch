import { assert, assertEquals } from "jsr:@std/assert@1";
import { PagBankProvider } from "./pagbank_provider.ts";
import { releaseCancelledCharges } from "./release_charges.ts";
import { retryCancelledPaidCharges, settleGroup } from "./settle_group.ts";

const groupId = "11111111-1111-4111-8111-111111111111";
const userId = "22222222-2222-4222-8222-222222222222";
const venueId = "33333333-3333-4333-8333-333333333333";
const chargeId = "44444444-4444-4444-8444-444444444444";

type Charge = {
  id: string;
  group_id: string;
  user_id: string;
  venue_id: string;
  amount_cents: number;
  commission_bps: number;
  status: string;
  provider_ref: string | null;
  billing_type: string;
};

function paidCharge(): Charge {
  return {
    id: chargeId,
    group_id: groupId,
    user_id: userId,
    venue_id: venueId,
    amount_cents: 10000,
    commission_bps: 1000,
    status: "paid",
    provider_ref: "CHAR_PIX",
    billing_type: "PIX",
  };
}

function adminFor(charges: Charge[], cancelled: boolean) {
  const calls: string[] = [];
  return {
    calls,
    from(table: string) {
      let selected = "";
      const self = {
        select(cols: string) {
          selected = cols;
          return self;
        },
        eq() {
          return self;
        },
        neq() {
          return self;
        },
        not() {
          return self;
        },
        order() {
          return self;
        },
        limit() {
          return self;
        },
        update() {
          calls.push(`update:${table}`);
          return self;
        },
        is() {
          return self;
        },
        maybeSingle() {
          return Promise.resolve(row());
        },
        then(resolve: (value: unknown) => void) {
          resolve(row());
        },
      };
      const row = () => {
        if (table === "groups") {
          return {
            data: {
              id: groupId,
              cancelled_at: cancelled ? "2026-11-06T10:00:00Z" : null,
              confirmed_at: null,
              closed_at: null,
              closes_at: "2020-01-01T00:00:00Z",
              starts_at: "2099-01-01T00:00:00Z",
              total_spots: 4,
              minimum_spots: 3,
            },
            error: null,
            count: 1,
          };
        }
        if (table === "group_members") {
          return { data: [], error: null, count: 1 };
        }
        if (table === "payment_charges") {
          return {
            data: selected.includes("groups!inner")
              ? charges
                .filter(() => cancelled)
                .map((item) => ({
                  id: item.id,
                  group_id: item.group_id,
                  created_at: "2026-11-06T10:00:00Z",
                  groups: { cancelled_at: "2026-11-06T10:00:00Z" },
                }))
              : charges,
            error: null,
            count: charges.length,
          };
        }
        if (table === "fiscal_invoices") {
          return { data: [], error: null };
        }
        if (table === "venues") {
          return {
            data: { owner_id: "owner-1", pagbank_account_id: "ACCO_VENUE" },
            error: null,
          };
        }
        return { data: null, error: null, count: 0 };
      };
      return self;
    },
    rpc(name: string, args: Record<string, unknown>) {
      calls.push(name);
      if (name === "apply_payment_transition") {
        const charge = charges.find((item) => item.id === args.p_charge_id);
        if (charge) charge.status = String(args.p_next_status);
        return Promise.resolve({
          data: {
            applied: true,
            status: args.p_next_status,
            paid_at: null,
            refunded_at: "2026-11-06T10:05:00Z",
          },
          error: null,
        });
      }
      return Promise.resolve({ data: null, error: { code: "42883" } });
    },
  };
}

function provider(options: { failRefunds: number; refunds: string[] }) {
  let failsLeft = options.failRefunds;
  const fetchFn = (url: string, init?: RequestInit) => {
    const method = init?.method ?? "GET";
    if (method === "GET" && url.includes("CHAR_PIX")) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            id: "ORDE_PIX",
            charges: [{
              id: "CHAR_PIX",
              status: "PAID",
              billingType: "PIX",
              amount: { value: 10000, currency: "BRL" },
            }],
          }),
          { status: 200 },
        ),
      );
    }
    if (method === "POST" && url.includes("/cancel")) {
      if (failsLeft > 0) {
        failsLeft -= 1;
        return Promise.resolve(new Response("falhou", { status: 500 }));
      }
      options.refunds.push(url);
      return Promise.resolve(
        new Response(
          JSON.stringify({ id: "CHAR_PIX", status: "REFUNDED" }),
          { status: 200 },
        ),
      );
    }
    return Promise.resolve(new Response("não", { status: 500 }));
  };
  return new PagBankProvider(
    "pagbank-secret-key",
    "https://sandbox.api.pagseguro.com",
    fetchFn,
    () => Promise.resolve(),
    "ACCO_PRIMARY",
  );
}

Deno.test("estorno que falha registra group_id e charge_id", async () => {
  const charges = [paidCharge()];
  const admin = adminFor(charges, true);
  const refunds: string[] = [];
  const logs: unknown[][] = [];
  const original = console.error;
  console.error = (...args: unknown[]) => {
    logs.push(args);
  };
  try {
    const pending = await releaseCancelledCharges(
      admin as never,
      provider({ failRefunds: 1, refunds }),
      groupId,
    );
    assertEquals(pending, [chargeId]);
    assertEquals(charges[0].status, "paid");
    assertEquals(refunds.length, 0);
    const logged = logs.some((entry) => {
      const payload = entry[1];
      return entry[0] === "release-charges" &&
        payload !== null &&
        typeof payload === "object" &&
        (payload as { group_id?: string }).group_id === groupId &&
        (payload as { charge_id?: string }).charge_id === chargeId;
    });
    assert(logged, JSON.stringify(logs));
  } finally {
    console.error = original;
  }
});

Deno.test("cron retenta estorno de cobrança paga em grupo já cancelado", async () => {
  const charges = [paidCharge()];
  const admin = adminFor(charges, true);
  const refunds: string[] = [];
  const pagbank = provider({ failRefunds: 1, refunds });
  await settleGroup(admin as never, pagbank, groupId);
  assertEquals(charges[0].status, "paid");
  assertEquals(refunds.length, 0);

  await retryCancelledPaidCharges(admin as never, pagbank);
  assertEquals(refunds.length, 1);
  assertEquals(charges[0].status, "refunded");
});

Deno.test("retry acha cobrança paga de grupo cancelado mesmo com mais de 40 pagas ativas", async () => {
  const cancelledCharge = paidCharge();
  const activeCharges: Charge[] = [];
  for (let index = 0; index < 41; index++) {
    const suffix = String(index + 1).padStart(12, "0");
    activeCharges.push({
      id: `55555555-5555-4555-8555-${suffix}`,
      group_id: `66666666-6666-4666-8666-${suffix}`,
      user_id: userId,
      venue_id: venueId,
      amount_cents: 10000,
      commission_bps: 1000,
      status: "paid",
      provider_ref: `CHAR_ACTIVE_${index}`,
      billing_type: "PIX",
    });
  }
  const charges = [...activeCharges, cancelledCharge];
  const cancelledGroups = new Set([groupId]);
  const admin = {
    from(table: string) {
      let selected = "";
      let groupFilter = "";
      let paidOnly = false;
      let cancelledOnly = false;
      let ascending = true;
      let limitCount = 0;
      const self = {
        select(cols: string) {
          selected = cols;
          return self;
        },
        eq(column: string, value: unknown) {
          if (column === "status" && value === "paid") paidOnly = true;
          if (column === "group_id" && typeof value === "string") {
            groupFilter = value;
          }
          if (column === "id" && typeof value === "string") {
            groupFilter = charges.find((item) => item.id === value)?.group_id ??
              groupFilter;
          }
          return self;
        },
        neq() {
          return self;
        },
        not(column: string, operator: string, value: unknown) {
          if (
            column === "groups.cancelled_at" && operator === "is" &&
            value === null
          ) {
            cancelledOnly = true;
          }
          return self;
        },
        order(_column: string, options?: { ascending?: boolean }) {
          ascending = options?.ascending !== false;
          return self;
        },
        limit(count: number) {
          limitCount = count;
          return self;
        },
        update() {
          return self;
        },
        is() {
          return self;
        },
        maybeSingle() {
          return Promise.resolve(row());
        },
        then(resolve: (value: unknown) => void) {
          resolve(row());
        },
      };
      const row = () => {
        if (table === "groups") {
          const id = groupFilter || groupId;
          return {
            data: {
              id,
              cancelled_at: cancelledGroups.has(id)
                ? "2026-12-01T10:00:00Z"
                : null,
              confirmed_at: cancelledGroups.has(id)
                ? null
                : "2026-11-01T10:00:00Z",
              closed_at: null,
              closes_at: "2020-01-01T00:00:00Z",
              starts_at: "2099-01-01T00:00:00Z",
              total_spots: 4,
              minimum_spots: 2,
            },
            error: null,
            count: 1,
          };
        }
        if (table === "group_members") {
          return { data: [], error: null, count: 2 };
        }
        if (table === "payment_charges") {
          let rows = charges.filter((item) =>
            (!paidOnly || item.status === "paid") &&
            (!groupFilter || item.group_id === groupFilter) &&
            (!cancelledOnly || cancelledGroups.has(item.group_id))
          );
          rows = [...rows].sort((left, right) => {
            const leftAt = left.group_id === groupId
              ? "2026-12-01T10:00:00Z"
              : "2026-01-01T10:00:00Z";
            const rightAt = right.group_id === groupId
              ? "2026-12-01T10:00:00Z"
              : "2026-01-01T10:00:00Z";
            return ascending
              ? leftAt.localeCompare(rightAt)
              : rightAt.localeCompare(leftAt);
          });
          if (limitCount > 0) rows = rows.slice(0, limitCount);
          if (selected.includes("groups!inner")) {
            return {
              data: rows.map((item) => ({
                id: item.id,
                group_id: item.group_id,
                created_at: item.group_id === groupId
                  ? "2026-12-01T10:00:00Z"
                  : "2026-01-01T10:00:00Z",
                groups: {
                  cancelled_at: cancelledGroups.has(item.group_id)
                    ? "2026-12-01T10:00:00Z"
                    : null,
                },
              })),
              error: null,
            };
          }
          return { data: rows, error: null, count: rows.length };
        }
        if (table === "fiscal_invoices") {
          return { data: [], error: null };
        }
        if (table === "venues") {
          return {
            data: { owner_id: "owner-1", pagbank_account_id: "ACCO_VENUE" },
            error: null,
          };
        }
        return { data: null, error: null, count: 0 };
      };
      return self;
    },
    rpc(name: string, args: Record<string, unknown>) {
      if (name === "apply_payment_transition") {
        const charge = charges.find((item) => item.id === args.p_charge_id);
        if (charge) charge.status = String(args.p_next_status);
        return Promise.resolve({
          data: {
            applied: true,
            status: args.p_next_status,
            paid_at: null,
            refunded_at: "2026-12-01T10:05:00Z",
          },
          error: null,
        });
      }
      return Promise.resolve({ data: null, error: { code: "42883" } });
    },
  };
  const refunds: string[] = [];
  await retryCancelledPaidCharges(
    admin as never,
    provider({ failRefunds: 0, refunds }),
  );
  assertEquals(cancelledCharge.status, "refunded");
  assertEquals(refunds.length, 1);
  assertEquals(
    activeCharges.every((item) => item.status === "paid"),
    true,
  );
});

Deno.test("migration do prazo usa o horário de início da sessão", async () => {
  const sql = await Deno.readTextFile(
    new URL(
      "../../migrations/20261219120000_close_deadline_at_session_start.sql",
      import.meta.url,
    ),
  );
  assert(sql.includes("v_closes := v_session.starts_at"));
  assert(sql.includes("set closes_at = starts_at"));
  assertEquals(sql.includes("interval '1 hour'"), false);
  assertEquals(sql.includes("interval '24 hours'"), false);
  assert(sql.includes("create or replace function public.create_group"));
});
