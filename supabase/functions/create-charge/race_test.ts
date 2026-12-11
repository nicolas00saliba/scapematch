import { assert, assertEquals } from "jsr:@std/assert@1";
import { PagBankProvider } from "../_shared/pagbank_provider.ts";
import { pixPostedIdempotencyKey } from "../_shared/pix_charge.ts";
import { createCharge } from "./index.ts";

const groupId = "11111111-1111-1111-1111-111111111111";
const userId = "22222222-2222-2222-2222-222222222222";
const venueId = "33333333-3333-3333-3333-333333333333";
const cardId = "55555555-5555-5555-5555-555555555555";
const guestMemberId = "77777777-7777-4777-8777-777777777777";
const guestReserveKeys = [
  "p_amount_cents",
  "p_commission_bps",
  "p_group_id",
  "p_idempotency_key",
  "p_member_id",
  "p_user_id",
  "p_venue_id",
  "p_wallet_id",
];
const leaseMs = 2 * 60 * 1000;

type Charge = {
  id: string;
  group_id: string;
  user_id: string;
  venue_id: string;
  amount_cents: number;
  billing_type: string;
  status: string;
  provider_ref: string | null;
  idempotency_key: string;
  wallet_id: string;
  commission_bps: number;
  reserved_at: string;
  attempt_id: string | null;
  qr_code: string | null;
  qr_code_base64: string | null;
  guest_seat?: boolean;
  member_id?: string;
  posted_idempotency_key?: string | null;
  pix_expires_at?: string | null;
  created_at?: string | null;
  pix_key_generation?: number;
};

type Payment = {
  id: string;
  status: string;
  billingType: string;
  externalReference: string;
  customer: string;
  value: number;
  split: { walletId: string; fixedValue: number }[];
  deleted?: boolean;
  deleteAsPending?: boolean;
};

type Store = {
  charges: Charge[];
  orphans: { provider_ref: string; reason: string }[];
  payments: Payment[];
  calls: string[];
  rpcArgs: { name: string; args: Record<string, unknown> }[];
  money: number[];
  member: string;
  closed: boolean;
  quoteOk?: boolean;
  accountChanged?: boolean;
  binding?: "ok" | "ambiguous" | "error" | "garbage" | "throws";
  reserveAmountCents?: number;
  reserveHouseFixedCents?: number;
  heldChargedCents?: number;
  playerPayableCents?: number;
  settleStatus?: string;
  failChargedTotal?: boolean;
  detachMissing?: boolean;
  releaseExpiredError?: boolean;
};

function expiredAt(): string {
  return new Date(Date.now() - leaseMs - 1000).toISOString();
}

function freshAt(): string {
  return new Date().toISOString();
}

function leaseExpired(row: Charge): boolean {
  return Date.now() - Date.parse(row.reserved_at) >= leaseMs;
}

function makeStore(seed?: Partial<Charge>): Store {
  const store: Store = {
    charges: [],
    orphans: [],
    payments: [],
    calls: [],
    rpcArgs: [],
    money: [],
    member: "pending",
    closed: false,
  };
  if (seed) {
    store.charges.push({
      id: "44444444-4444-4444-4444-444444444444",
      group_id: groupId,
      user_id: userId,
      venue_id: venueId,
      amount_cents: 10000,
      billing_type: "PIX",
      status: "creating",
      provider_ref: null,
      idempotency_key: "idem-seed-1",
      wallet_id: "wal_house",
      commission_bps: 1000,
      reserved_at: expiredAt(),
      attempt_id: crypto.randomUUID(),
      qr_code: null,
      qr_code_base64: null,
      guest_seat: false,
      ...seed,
    });
  }
  return store;
}

function adminFor(store: Store) {
  let chain = Promise.resolve();
  const lock = <T>(fn: () => T): Promise<T> => {
    const run = chain.then(fn, fn);
    chain = run.then(() => undefined, () => undefined);
    return run;
  };
  const byId = (id: string) => store.charges.find((row) => row.id === id);

  const reserved = (row: Charge, inserted: boolean) => ({
    id: row.id,
    status: row.status,
    provider_ref: row.provider_ref,
    billing_type: row.billing_type,
    amount_cents: row.amount_cents,
    inserted,
    reserved_at: row.reserved_at,
    attempt_id: row.attempt_id,
    idempotency_key: row.idempotency_key,
    lease_expired: !inserted && row.provider_ref === null &&
      row.status === "creating" && leaseExpired(row),
  });

  const reserve = (
    billing: string,
    args: Record<string, unknown>,
  ) => {
    const group = String(args.p_group_id);
    const user = String(args.p_user_id);
    const memberId = typeof args.p_member_id === "string"
      ? args.p_member_id
      : "";
    let row = store.charges.find((item) =>
      memberId
        ? item.member_id === memberId
        : item.group_id === group && item.user_id === user &&
          item.guest_seat !== true
    );
    let inserted = false;
    if (!row) {
      row = {
        id: crypto.randomUUID(),
        group_id: group,
        user_id: user,
        venue_id: String(args.p_venue_id),
        amount_cents: Number(args.p_amount_cents),
        billing_type: billing,
        status: "creating",
        provider_ref: null,
        idempotency_key: String(args.p_idempotency_key),
        guest_seat: Boolean(memberId),
        member_id: memberId || undefined,
        wallet_id: String(args.p_wallet_id),
        commission_bps: Number(args.p_commission_bps),
        reserved_at: freshAt(),
        attempt_id: crypto.randomUUID(),
        qr_code: null,
        qr_code_base64: null,
      };
      store.charges.push(row);
      inserted = true;
    }
    return reserved(row, inserted);
  };

  return {
    from(table: string) {
      const filters: { col: string; op: "eq" | "neq"; value: unknown }[] = [];
      let mode: "select" | "update" = "select";
      let patch: Record<string, unknown> = {};
      let head = false;
      let returning = false;
      const rows = () => {
        if (table === "groups") {
          return [{
            id: groupId,
            venue_id: venueId,
            price_cents: 10000,
            cancelled_at: null,
            closed_at: store.closed ? freshAt() : null,
            starts_at: new Date(Date.now() + 86_400_000).toISOString(),
            total_spots: 8,
            minimum_spots: store.closed ? 1 : 4,
          }];
        }
        if (table === "venues") {
          return [{
            id: venueId,
            name: "Casa",
            pagbank_account_id: "wal_house",
            status: "approved",
          }];
        }
        if (table === "profiles") {
          return [{
            id: userId,
            display_name: "Jogador",
            pagbank_customer_id: "PB_CUS_jogador",
            cpf: "52998224725",
          }];
        }
        if (table === "group_members") {
          return [{
            id: "66666666-6666-6666-6666-666666666666",
            group_id: groupId,
            user_id: userId,
            attendance: "confirmed",
            payment_status: store.member,
          }, {
            id: guestMemberId,
            group_id: groupId,
            user_id: null,
            invited_by: userId,
            attendance: "joined",
            payment_status: "pending",
          }];
        }
        return store.charges;
      };
      const matched = () =>
        rows().filter((row) =>
          filters.every((filter) => {
            const value = (row as Record<string, unknown>)[filter.col];
            return filter.op === "eq"
              ? value === filter.value
              : value !== filter.value;
          })
        );
      const self = {
        select(_cols: string, opts?: { head?: boolean }) {
          head = Boolean(opts?.head);
          if (mode === "update") returning = true;
          return self;
        },
        update(next: Record<string, unknown>) {
          mode = "update";
          patch = next;
          return self;
        },
        eq(col: string, value: unknown) {
          filters.push({ col, op: "eq", value });
          return self;
        },
        neq(col: string, value: unknown) {
          filters.push({ col, op: "neq", value });
          return self;
        },
        maybeSingle() {
          return Promise.resolve({ data: matched()[0] ?? null, error: null });
        },
        then(
          resolve: (value: unknown) => void,
          reject?: (error: unknown) => void,
        ) {
          try {
            if (mode === "update") {
              if (
                store.failChargedTotal &&
                Object.prototype.hasOwnProperty.call(
                  patch,
                  "charged_amount_cents",
                )
              ) {
                resolve({ data: null, error: { message: "check" } });
                return;
              }
              const hit = matched();
              for (const row of hit) Object.assign(row, patch);
              resolve({ data: returning ? hit : null, error: null });
              return;
            }
            resolve({
              data: head ? null : matched(),
              error: null,
              count: matched().length,
            });
          } catch (error) {
            reject?.(error);
          }
        },
      };
      return self;
    },
    rpc(name: string, args: Record<string, unknown>) {
      return lock(() => {
        store.rpcArgs.push({ name, args });
        if (name === "claim_installment_quote") {
          return { data: store.quoteOk !== false, error: null };
        }
        if (name === "venue_finance_ready") {
          return { data: true, error: null };
        }
        if (name === "venue_pagbank_binding") {
          switch (store.binding ?? "ok") {
            case "ambiguous":
              return { data: { state: "ambiguous" }, error: null };
            case "error":
              return { data: null, error: { code: "XX000", message: "erro" } };
            case "garbage":
              return { data: "?", error: null };
            case "throws":
              throw new Error("rede");
            default:
              return { data: { state: "ok" }, error: null };
          }
        }
        if (name === "commission_bps_for_venue") {
          return { data: 1000, error: null };
        }
        if (name === "cap_point_redemption") {
          // A corrida não resgata. A regra de verdade está em cap_point_redemption no SQL.
          return { data: Number(args.p_points ?? 0), error: null };
        }
        if (name === "hold_point_redemption") {
          const points = Number(args.p_points ?? 0);
          const gross = Number(args.p_gross ?? 0);
          const charged = store.heldChargedCents ?? Math.max(gross - points, 0);
          return {
            data: {
              points,
              charged_cents: charged,
              subsidy_cents: points,
              gross_cents: gross,
              house_net_cents: 7500,
              split_percent: null,
              points_only: false,
              held: points > 0,
            },
            error: null,
          };
        }
        if (name === "player_payable_cents") {
          if (typeof store.playerPayableCents !== "number") {
            return { data: null, error: { code: "42883" } };
          }
          return { data: store.playerPayableCents, error: null };
        }
        if (name === "settle_points_covered_charge") {
          const row = byId(String(args.p_charge_id));
          const status = store.settleStatus ??
            (row && ["creating", "pending", "authorized"].includes(row.status)
              ? "paid"
              : row?.status ?? "failed");
          if (row && status === "paid") row.status = "paid";
          return {
            data: {
              id: row?.id ?? args.p_charge_id,
              status,
              amount_cents: 0,
              points_only: status === "paid",
              applied: status === "paid",
            },
            error: null,
          };
        }
        if (name === "load_owned_card") {
          return {
            data: {
              id: cardId,
              token: "tok_test_1234",
              last4: "4242",
              brand: "VISA",
            },
            error: null,
          };
        }
        if (name === "reserve_pix_charge" && store.accountChanged) {
          return {
            data: null,
            error: { code: "PB409", message: "pagbank_account_changed" },
          };
        }
        if (name === "reserve_pix_charge") {
          return {
            data: {
              ...reserve("PIX", args),
              ...(typeof store.reserveAmountCents === "number"
                ? { amount_cents: store.reserveAmountCents }
                : {}),
            },
            error: null,
          };
        }
        if (
          name === "reserve_guest_pix_charge" ||
          name === "reserve_guest_card_charge"
        ) {
          const billing = name === "reserve_guest_pix_charge"
            ? "PIX"
            : "CREDIT_CARD";
          return {
            data: {
              ...reserve(billing, args),
              amount_cents: Number(args.p_amount_cents),
              house_fixed_cents: 9000,
            },
            error: null,
          };
        }
        if (name === "reserve_card_charge") {
          return {
            data: {
              ...reserve("CREDIT_CARD", args),
              ...(typeof store.reserveAmountCents === "number"
                ? { amount_cents: store.reserveAmountCents }
                : {}),
              ...(typeof store.reserveHouseFixedCents === "number"
                ? { house_fixed_cents: store.reserveHouseFixedCents }
                : {}),
            },
            error: null,
          };
        }
        if (name === "claim_expired_pix_reservation") {
          const row = byId(String(args.p_charge_id));
          if (
            row && row.status === "creating" && row.provider_ref === null &&
            leaseExpired(row)
          ) {
            row.attempt_id = crypto.randomUUID();
            row.reserved_at = freshAt();
            return { data: row.attempt_id, error: null };
          }
          return { data: null, error: null };
        }
        if (name === "stamp_pix_post") {
          const row = byId(String(args.p_charge_id));
          if (
            !row || row.status !== "creating" || row.provider_ref !== null ||
            row.attempt_id !== args.p_attempt_id
          ) {
            return { data: null, error: null };
          }
          if (!row.posted_idempotency_key) {
            const generation = Number(row.pix_key_generation ?? 0);
            row.posted_idempotency_key = pixPostedIdempotencyKey(
              row.id,
              Number.isInteger(generation) ? generation : 0,
            );
            row.pix_expires_at = String(args.p_expires_at);
          }
          return {
            data: {
              posted_idempotency_key: row.posted_idempotency_key,
              pix_expires_at: row.pix_expires_at,
            },
            error: null,
          };
        }
        if (name === "attach_pix_provider") {
          const row = byId(String(args.p_charge_id));
          const attempt = args.p_attempt_id;
          if (
            row && row.provider_ref === null && row.attempt_id === attempt
          ) {
            row.provider_ref = String(args.p_provider_ref);
            return { data: row.provider_ref, error: null };
          }
          return { data: row?.provider_ref ?? null, error: null };
        }
        if (name === "release_pix_reservation") {
          store.calls.push("release_pix_reservation");
          const row = byId(String(args.p_charge_id));
          if (
            row && row.status === "creating" && row.provider_ref === null &&
            row.attempt_id === args.p_attempt_id
          ) {
            store.charges = store.charges.filter((item) => item.id !== row.id);
            return { data: true, error: null };
          }
          return { data: false, error: null };
        }
        if (name === "release_expired_pix_reservation") {
          if (store.releaseExpiredError) {
            return {
              data: null,
              error: { code: "23503", message: "venue_credit_applications_payment_charge_id_fkey" },
            };
          }
          const row = byId(String(args.p_charge_id));
          if (
            row && row.status === "creating" && row.provider_ref === null &&
            row.attempt_id === args.p_attempt_id && leaseExpired(row)
          ) {
            store.charges = store.charges.filter((item) => item.id !== row.id);
            return { data: true, error: null };
          }
          return { data: false, error: null };
        }
        if (name === "clear_pix_provider_ref") {
          const row = byId(String(args.p_charge_id));
          if (
            row && row.provider_ref === args.p_provider_ref &&
            row.billing_type === "PIX"
          ) {
            row.provider_ref = null;
            row.billing_type = "CREDIT_CARD";
            row.status = "creating";
            row.qr_code = null;
            row.qr_code_base64 = null;
            row.posted_idempotency_key = null;
            row.pix_expires_at = null;
            row.pix_key_generation = Number(row.pix_key_generation ?? 0) + 1;
            row.attempt_id = crypto.randomUUID();
            row.reserved_at = freshAt();
            return { data: row.attempt_id, error: null };
          }
          return { data: null, error: null };
        }
        if (name === "detach_gone_pix") {
          if (store.detachMissing) {
            return { data: null, error: { code: "PGRST202" } };
          }
          const row = byId(String(args.p_charge_id));
          if (
            row && row.provider_ref === args.p_provider_ref &&
            row.billing_type === "PIX" &&
            (row.status === "pending" || row.status === "creating")
          ) {
            row.provider_ref = null;
            row.qr_code = null;
            row.qr_code_base64 = null;
            row.posted_idempotency_key = null;
            row.pix_expires_at = null;
            row.pix_key_generation = Number(row.pix_key_generation ?? 0) + 1;
            row.status = "creating";
            row.attempt_id = crypto.randomUUID();
            row.reserved_at = expiredAt();
            return { data: row.attempt_id, error: null };
          }
          return { data: null, error: null };
        }
        if (name === "apply_payment_transition") {
          const row = byId(String(args.p_charge_id));
          if (!row) return { data: null, error: { code: "P0002" } };
          row.status = String(args.p_next_status);
          store.calls.push(`transition ${row.status}`);
          store.member = row.status === "paid"
            ? "paid"
            : row.status === "authorized"
            ? "reserved"
            : row.status === "refunded" || row.status === "cancelled" ||
                row.status === "failed"
            ? "released"
            : "pending";
          return {
            data: {
              applied: true,
              status: row.status,
              paid_at: row.status === "paid" ? freshAt() : null,
              refunded_at: null,
            },
            error: null,
          };
        }
        if (name === "record_orphan_payment") {
          store.orphans.push({
            provider_ref: String(args.p_provider_ref),
            reason: String(args.p_reason),
          });
          return { data: crypto.randomUUID(), error: null };
        }
        if (name === "delete_compensated_charge") {
          const row = byId(String(args.p_charge_id));
          if (
            row && row.status === "cancelled" &&
            row.provider_ref === args.p_provider_ref &&
            row.attempt_id === args.p_attempt_id
          ) {
            store.charges = store.charges.filter((item) => item.id !== row.id);
            return { data: true, error: null };
          }
          return { data: false, error: null };
        }
        return { data: null, error: { code: "42883" } };
      });
    },
  };
}

function paymentBody(payment: Payment): Record<string, unknown> {
  return {
    id: payment.id,
    status: payment.status,
    billingType: payment.billingType,
    externalReference: payment.externalReference,
    customer: payment.customer,
    value: payment.value,
    split: payment.split,
    deleted: payment.deleted === true,
    payload: payment.billingType === "PIX" ? "qr" : "",
    encodedImage: payment.billingType === "PIX" ? "imgimgimgimg" : "",
  };
}

function providerFor(
  store: Store,
  hooks: {
    onPixPost?: (payment: Payment) => Promise<Payment | Response>;
    onCardPost?: (payment: Payment) => Promise<Payment | Response>;
    onCapture?: () => Promise<Response | null>;
    onRefund?: () => Promise<Response | null>;
  },
) {
  let seq = 0;
  const inflight = new Map<string, "pending" | Payment>();
  const fetchFn = async (url: string, init?: RequestInit) => {
    let method = init?.method ?? "GET";
    let idemKey = "";
    store.calls.push(`${method} ${url}`);
    if (method === "GET" && url.includes("/charges/fees/calculate")) {
      return new Response(JSON.stringify({
        payment_methods: {
          credit_card: {
            visa: {
              installment_plans: [{
                installments: 4,
                interest_free: false,
                amount: {
                  value: 10640,
                  fees: { buyer: { interest: { total: 640 } } },
                },
              }],
            },
          },
        },
      }), { status: 200 });
    }
    if (method === "POST" && url.includes("/custody/release")) {
      return new Response("{}", { status: 200 });
    }
    if (
      method === "POST" && /\/charges\/[^/]+\/(capture|cancel)$/.test(url)
    ) {
      const posted = JSON.parse(String(init?.body ?? "{}")) as {
        amount?: { value?: number };
      };
      store.money.push(Number(posted.amount?.value ?? 0));
    }
    if (method === "GET" && url.includes("/orders?")) {
      const chargeId = new URL(url).searchParams.get("charge_id");
      if (chargeId) {
        const payment = store.payments.find((item) => item.id === chargeId);
        if (!payment || payment.status === "DELETED") {
          return new Response("não", { status: 404 });
        }
        return new Response(JSON.stringify(paymentBody(payment)), { status: 200 });
      }
      const ref = new URL(url).searchParams.get("reference_id") ?? "";
      url = `${url.split("?")[0].replace("/orders", "/payments")}?externalReference=${
        encodeURIComponent(ref)
      }`;
    } else if (method === "POST" && url.endsWith("/orders")) {
      idemKey = new Headers(init?.headers).get("x-idempotency-key") ?? "";
      const parsedEarly = JSON.parse(String(init?.body ?? "{}")) as {
        charges?: { payment_method?: { type?: string } }[];
      };
      if (parsedEarly.charges?.[0]?.payment_method?.type === "PIX") {
        store.calls.push(`pix-key ${idemKey}`);
      }
      if (parsedEarly.charges?.[0]?.payment_method?.type === "CREDIT_CARD") {
        store.calls.push(`card-key ${idemKey}`);
      }
      if (idemKey && inflight.has(idemKey)) {
        const hit = inflight.get(idemKey);
        if (hit === "pending") {
          return new Response(JSON.stringify({
            error_messages: [{
              code: "40005",
              description: "idempotency_key_in_use",
            }],
          }), { status: 409 });
        }
        return new Response(JSON.stringify(paymentBody(hit as Payment)), {
          status: 200,
        });
      }
      if (idemKey) inflight.set(idemKey, "pending");
      const parsed = JSON.parse(String(init?.body ?? "{}")) as {
        reference_id?: string;
        customer?: { tax_id?: string };
        charges?: { reference_id?: string; payment_method?: { type?: string } }[];
      };
      // customer.tax_id é obrigatório no POST /orders (objeto-order). Sem ele a
      // PagBank responde 400 com um erro no campo.
      if (!/^\d{11}(\d{3})?$/.test(parsed.customer?.tax_id ?? "")) {
        inflight.delete(idemKey);
        return new Response(
          JSON.stringify({
            error_messages: [{
              code: "40002",
              description: "invalid_parameter",
              parameter_name: "customer.tax_id",
            }],
          }),
          { status: 400 },
        );
      }
      // A PagBank limita reference_id do pedido e da cobrança a 64 caracteres
      // (https://developer.pagbank.com.br/reference/objeto-order). Acima disso
      // responde 400 com um erro por campo.
      const tooLong = [parsed.reference_id, parsed.charges?.[0]?.reference_id]
        .filter((value) => (value ?? "").length > 64);
      if (tooLong.length > 0) {
        inflight.delete(idemKey);
        return new Response(
          JSON.stringify({
            error_messages: tooLong.map(() => ({
              code: "40002",
              description: "invalid_parameter",
              parameter_name: "reference_id",
            })),
          }),
          { status: 400 },
        );
      }
      const type = parsed.charges?.[0]?.payment_method?.type;
      url = url.replace(/\/orders$/, "/payments");
      init = {
        ...init,
        body: JSON.stringify({
          billingType: type === "CREDIT_CARD" ? "CREDIT_CARD" : "PIX",
          externalReference: parsed.reference_id,
        }),
      };
    } else if (method === "POST" && /\/charges\/[^/]+\/cancel$/.test(url)) {
      const id = url.match(/\/charges\/([^/]+)\/cancel$/)?.[1];
      const payment = store.payments.find((item) => item.id === id);
      const captured = payment &&
        (payment.status === "CONFIRMED" || payment.status === "RECEIVED" ||
          payment.status === "PAID" ||
          (Boolean(hooks.onRefund) && payment.billingType === "CREDIT_CARD"));
      if (captured) {
        url = url.replace(/\/charges\/([^/]+)\/cancel$/, "/payments/$1/refund");
      } else {
        method = "DELETE";
        url = url.replace(/\/charges\/([^/]+)\/cancel$/, "/payments/$1");
      }
    } else if (method === "POST" && /\/charges\/[^/]+\/capture$/.test(url)) {
      url = url.replace(
        /\/charges\/([^/]+)\/capture$/,
        "/payments/$1/captureAuthorizedPayment",
      );
    } else if (method === "GET" && /\/charges\/[^/?]+$/.test(url)) {
      url = url.replace(/\/charges\/([^/?]+)$/, "/payments/$1");
    }
    if (url.includes("/customers/")) {
      return new Response(
        JSON.stringify({ id: "cus_1", cpfCnpj: "52998224725" }),
        {
          status: 200,
        },
      );
    }
    if (
      method === "GET" && url.includes("/payments?") &&
      url.includes("externalReference=")
    ) {
      const reference = new URL(url).searchParams.get("externalReference");
      const rows = store.payments.filter((item) =>
        item.externalReference === reference
      );
      return new Response(JSON.stringify({ data: rows }), { status: 200 });
    }
    if (method === "GET" && url.includes("/pixQrCode")) {
      return new Response(
        JSON.stringify({ payload: "qr", encodedImage: "img" }),
        { status: 200 },
      );
    }
    const paymentMatch = url.match(
      /\/payments\/([^/?]+)(?:\/(refund|captureAuthorizedPayment))?$/,
    );
    if (paymentMatch && method === "GET") {
      const payment = store.payments.find((item) =>
        item.id === paymentMatch[1]
      );
      if (!payment || payment.status === "DELETED") {
        return new Response("não", { status: 404 });
      }
      return new Response(JSON.stringify(paymentBody(payment)), {
        status: 200,
      });
    }
    if (paymentMatch && method === "DELETE") {
      const payment = store.payments.find((item) =>
        item.id === paymentMatch[1]
      );
      if (!payment) return new Response("não", { status: 404 });
      if (payment.deleteAsPending) {
        payment.deleted = true;
        payment.status = "PENDING";
        return new Response(
          JSON.stringify({
            id: payment.id,
            status: "PENDING",
            deleted: true,
            billingType: payment.billingType,
          }),
          { status: 200 },
        );
      }
      payment.status = "DELETED";
      return new Response(
        JSON.stringify({ id: payment.id, status: "DELETED" }),
        {
          status: 200,
        },
      );
    }
    if (paymentMatch?.[2] === "refund" && method === "POST") {
      if (hooks.onRefund) {
        const custom = await hooks.onRefund();
        if (custom) return custom;
      }
      const payment = store.payments.find((item) =>
        item.id === paymentMatch[1]
      );
      if (!payment) return new Response("não", { status: 404 });
      payment.status = "REFUNDED";
      return new Response(JSON.stringify(paymentBody(payment)), {
        status: 200,
      });
    }
    if (paymentMatch?.[2] === "captureAuthorizedPayment" && method === "POST") {
      if (hooks.onCapture) {
        const custom = await hooks.onCapture();
        if (custom) return custom;
      }
      const payment = store.payments.find((item) =>
        item.id === paymentMatch[1]
      );
      if (!payment) return new Response("não", { status: 404 });
      payment.status = "CONFIRMED";
      return new Response(JSON.stringify(paymentBody(payment)), {
        status: 200,
      });
    }
    if (method === "POST" && url.endsWith("/payments")) {
      const body = JSON.parse(String(init?.body ?? "{}")) as {
        billingType?: string;
        externalReference?: string;
      };
      seq += 1;
      const payment: Payment = {
        id: `CHAR_${seq}`,
        status: body.billingType === "CREDIT_CARD" ? "AUTHORIZED" : "PENDING",
        billingType: body.billingType ?? "PIX",
        externalReference: body.externalReference ?? "",
        customer: "cus_1",
        value: 100,
        split: [{ walletId: "wal_house", fixedValue: 90 }],
      };
      const keep = (payment: Payment) => {
        if (idemKey) inflight.set(idemKey, payment);
        return new Response(JSON.stringify(paymentBody(payment)), {
          status: 200,
        });
      };
      const dropKey = (response: Response) => {
        if (idemKey) inflight.delete(idemKey);
        return response;
      };
      if (body.billingType === "PIX" && hooks.onPixPost) {
        const held = await hooks.onPixPost(payment);
        if (held instanceof Response) return dropKey(held);
        if (!store.payments.includes(held)) store.payments.push(held);
        return keep(held);
      }
      if (body.billingType === "CREDIT_CARD" && hooks.onCardPost) {
        const held = await hooks.onCardPost(payment);
        if (held instanceof Response) return dropKey(held);
        if (!store.payments.includes(held)) store.payments.push(held);
        return keep(held);
      }
      store.payments.push(payment);
      return keep(payment);
    }
    return new Response("não", { status: 500 });
  };
  return new PagBankProvider(
    "pagbank-secret-key",
    "https://sandbox.api.pagseguro.com",
    fetchFn,
    () => Promise.resolve(),
    "ACCO_PRIMARY",
  );
}

function request(billing: string, key: string): Request {
  return new Request("https://example.test/create-charge", {
    method: "POST",
    body: JSON.stringify({
      group_id: groupId,
      billing_type: billing,
      idempotency_key: key,
      saved_card_id: cardId,
    }),
  });
}

function chargeRuntime(store: Store, pagbank: PagBankProvider) {
  return {
    user: { id: userId, email: "jogador@example.com" },
    admin: adminFor(store),
    pagbank,
  };
}

Deno.test("Pix e Pix: tentativa em voo não abre outro pedido", async () => {
  const store = makeStore();
  let releaseFirst: () => void = () => undefined;
  const gate = new Promise<void>((resolve) => {
    releaseFirst = resolve;
  });
  let started: () => void = () => undefined;
  const startedGate = new Promise<void>((resolve) => {
    started = resolve;
  });
  let pixPosts = 0;
  const pagbank = providerFor(store, {
    onPixPost: async (payment) => {
      pixPosts += 1;
      if (pixPosts === 1) {
        const row = store.charges[0];
        if (row) row.reserved_at = expiredAt();
        started();
        await gate;
      }
      return payment;
    },
  });
  const runtime = chargeRuntime(store, pagbank);
  const first = createCharge(request("PIX", "idem-pix-a1"), runtime);
  await startedGate;
  const second = await createCharge(request("PIX", "idem-pix-b1"), runtime);
  assertEquals(second.status, 409);
  releaseFirst();
  const owner = await first;
  const body = await owner.json();
  assertEquals(owner.status, 200);
  assertEquals(body.status, "pending");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, body.provider_ref);
  const live = store.payments.filter((item) => item.status !== "DELETED");
  assertEquals(live.length, 1);
  assertEquals(live[0].id, body.provider_ref);
  assertEquals(store.orphans.length, 0);
  assertEquals(store.payments.some((item) => item.status === "DELETED"), false);
});

Deno.test("Pix em voo não solta a vaga para o cartão", async () => {
  const store = makeStore();
  let releaseFirst: () => void = () => undefined;
  const gate = new Promise<void>((resolve) => {
    releaseFirst = resolve;
  });
  let started: () => void = () => undefined;
  const startedGate = new Promise<void>((resolve) => {
    started = resolve;
  });
  const pagbank = providerFor(store, {
    onPixPost: async (payment) => {
      store.payments.push(payment);
      const row = store.charges[0];
      if (row) row.reserved_at = expiredAt();
      started();
      await gate;
      return payment;
    },
  });
  const runtime = chargeRuntime(store, pagbank);
  const pix = createCharge(request("PIX", "idem-pix-card"), runtime);
  await startedGate;
  const card = await createCharge(
    request("CREDIT_CARD", "idem-card-px"),
    runtime,
  );
  const cardBody = await card.json();
  assertEquals(card.status, 409);
  assertEquals(cardBody.error, "pagamento em andamento");
  releaseFirst();
  const pixResult = await pix;
  const pixBody = await pixResult.json();
  assertEquals(pixResult.status, 200);
  assertEquals(pixBody.billing_type, "PIX");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].billing_type, "PIX");
  assertEquals(store.charges[0].provider_ref, pixBody.provider_ref);
  const pixPayment = store.payments.find((item) => item.billingType === "PIX");
  assertEquals(pixPayment?.status, "PENDING");
  const cardPayment = store.payments.find((item) =>
    item.billingType === "CREDIT_CARD"
  );
  assert(
    cardPayment?.status === "DELETED" || cardPayment?.status === "REFUNDED",
  );
  assertEquals(
    store.calls.some((call) => call.includes("reference_id=")),
    false,
  );
  assertEquals(store.orphans.length, 0);
});

Deno.test("cartão e cartão: captura já feita vira estorno, não cancelAuthorization", async () => {
  const store = makeStore({
    billing_type: "CREDIT_CARD",
    idempotency_key: "idem-card-seed",
    created_at: new Date(Date.now() - 30 * 60 * 1000).toISOString(),
  });
  let releaseFirst: () => void = () => undefined;
  const gate = new Promise<void>((resolve) => {
    releaseFirst = resolve;
  });
  let started: () => void = () => undefined;
  const startedGate = new Promise<void>((resolve) => {
    started = resolve;
  });
  let cardPosts = 0;
  const pagbank = providerFor(store, {
    onCardPost: async (payment) => {
      cardPosts += 1;
      if (cardPosts === 1) {
        const row = store.charges.find((item) => item.provider_ref === null);
        if (row) row.reserved_at = expiredAt();
        started();
        await gate;
        return { ...payment, status: "CONFIRMED" };
      }
      return payment;
    },
  });
  const runtime = chargeRuntime(store, pagbank);
  const first = createCharge(request("CREDIT_CARD", "idem-card-a"), runtime);
  await startedGate;
  const second = await createCharge(
    request("CREDIT_CARD", "idem-card-b"),
    runtime,
  );
  releaseFirst();
  const loser = await first;
  const winner = await second.json();
  assertEquals(loser.status, 409);
  assertEquals(second.status, 200);
  assertEquals(winner.status, "authorized");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, winner.provider_ref);
  const captured = store.payments.find((item) => item.status === "REFUNDED");
  assert(captured);
  assert(store.calls.some((call) => call.includes("/cancel")));
  assertEquals(store.orphans.length, 0);
  assertEquals(
    store.calls.some((call) => call.includes("/capture")),
    false,
  );
});

Deno.test("Pix em voo bloqueia o retry e o 400 solta só essa tentativa", async () => {
  const store = makeStore();
  let releaseLoser: () => void = () => undefined;
  const loserGate = new Promise<void>((resolve) => {
    releaseLoser = resolve;
  });
  let loserInside: () => void = () => undefined;
  const loserInsideGate = new Promise<void>((resolve) => {
    loserInside = resolve;
  });
  let pixPosts = 0;
  const pagbank = providerFor(store, {
    onPixPost: async (payment) => {
      pixPosts += 1;
      if (pixPosts === 1) {
        const row = store.charges[0];
        if (row) row.reserved_at = expiredAt();
        loserInside();
        await loserGate;
        return new Response(
          JSON.stringify({ errors: [{ code: "invalid_value" }] }),
          { status: 400 },
        );
      }
      return payment;
    },
  });
  const runtime = chargeRuntime(store, pagbank);
  const loser = createCharge(request("PIX", "idem-release-a"), runtime);
  await loserInsideGate;
  const blocked = await createCharge(request("PIX", "idem-release-b"), runtime);
  assertEquals(blocked.status, 409);
  releaseLoser();
  const failed = await loser;
  assertEquals(failed.status, 502);
  assertEquals(store.charges.length, 0);
  assertEquals(store.payments.length, 0);
  const again = await createCharge(
    request("PIX", "idem-release-c"),
    runtime,
  );
  const body = await again.json();
  assertEquals(again.status, 200);
  assertEquals(body.status, "pending");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, body.provider_ref);
});

Deno.test("captura com erro estorna e não deixa a cobrança em creating", async () => {
  const store = makeStore();
  store.closed = true;
  const pagbank = providerFor(store, {
    onCapture: () => Promise.resolve(new Response("falhou", { status: 500 })),
  });
  const response = await createCharge(
    request("CREDIT_CARD", "idem-capture-fail"),
    chargeRuntime(store, pagbank),
  );
  const authorizedAt = store.calls.indexOf("transition authorized");
  const captureAt = store.calls.findIndex((call) =>
    call.includes("/capture")
  );
  const refundAt = store.calls.findIndex((call) => call.includes("/cancel"));
  assert(authorizedAt >= 0 && authorizedAt < captureAt);
  assert(captureAt < refundAt);
  assertEquals(response.status, 502);
  assertEquals(store.charges.length, 0);
  assertEquals(store.orphans.length, 0);
  assertEquals(store.member, "released");
  assert(store.calls.includes("transition cancelled"));
});

Deno.test("estorno da captura que falha registra o órfão e fica authorized", async () => {
  const store = makeStore();
  store.closed = true;
  const pagbank = providerFor(store, {
    onCapture: () => Promise.resolve(new Response("falhou", { status: 500 })),
    onRefund: () => Promise.resolve(new Response("falhou", { status: 500 })),
  });
  const response = await createCharge(
    request("CREDIT_CARD", "idem-refund-fail"),
    chargeRuntime(store, pagbank),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.status, "authorized");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].status, "authorized");
  assertEquals(store.orphans.length, 1);
  assertEquals(store.orphans[0].reason, "refund_failed");
  assertEquals(store.member, "reserved");
});

function openPix(store: Store, id = "CHAR_PIX") {
  store.charges[0].billing_type = "PIX";
  store.charges[0].status = "pending";
  store.charges[0].provider_ref = id;
  store.charges[0].qr_code = "qr-antigo";
  store.charges[0].reserved_at = freshAt();
  store.payments.push({
    id,
    status: "PENDING",
    billingType: "PIX",
    externalReference: `pix:${groupId}:${userId}`,
    customer: "cus_1",
    value: 100,
    split: [{ walletId: "wal_house", fixedValue: 90 }],
    deleteAsPending: true,
  });
}

Deno.test("troca Pix para cartão com deleted:true e PENDING", async () => {
  const store = makeStore({});
  openPix(store);
  const response = await createCharge(
    request("CREDIT_CARD", "idem-switch-1"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  const cardPost = store.calls.findIndex((call) =>
    call.startsWith("POST ") && call.endsWith("/orders")
  );
  const deleted = store.calls.findIndex((call) => call.includes("/cancel"));
  assert(cardPost >= 0 && cardPost < deleted);
  assertEquals(response.status, 200);
  assertEquals(body.billing_type, "CREDIT_CARD");
  assertEquals(body.status, "authorized");
  assertEquals(body.qr_code, null);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].billing_type, "CREDIT_CARD");
  assertEquals(store.charges[0].qr_code, null);
  assertEquals(store.charges[0].provider_ref, body.provider_ref);
  assertEquals(store.orphans.length, 0);
  assertEquals(store.payments[0].deleted, true);
  assertEquals(store.payments[0].status, "PENDING");
});

Deno.test("troca para cartão trata Pix 404 como já cancelado", async () => {
  const store = makeStore({});
  openPix(store, "CHAR_SUMIU");
  store.payments.length = 0;
  const response = await createCharge(
    request("CREDIT_CARD", "idem-switch-404"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.billing_type, "CREDIT_CARD");
  assertEquals(body.status, "authorized");
  assertEquals(store.orphans.length, 0);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].billing_type, "CREDIT_CARD");
  assertEquals(store.charges[0].provider_ref, body.provider_ref);
  assert(store.calls.some((call) => call.includes("charge_id=CHAR_SUMIU")));
});

Deno.test("Pix pendente 404 abre outra cobrança sem órfão", async () => {
  const store = makeStore({});
  openPix(store, "CHAR_SUMIU");
  store.charges[0].pix_key_generation = 0;
  store.charges[0].posted_idempotency_key = pixPostedIdempotencyKey(
    store.charges[0].id,
    0,
  );
  store.payments.length = 0;
  const response = await createCharge(
    request("PIX", "idem-pix-404"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.billing_type, "PIX");
  assertEquals(body.status, "pending");
  assertEquals(store.orphans.length, 0);
  assert(body.provider_ref !== "CHAR_SUMIU");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, body.provider_ref);
  const posted = store.calls.filter((call) => call.startsWith("pix-key "));
  assertEquals(posted, [
    `pix-key ${pixPostedIdempotencyKey(store.charges[0].id, 1)}`,
  ]);
});

Deno.test("cartão recusado não cancela o Pix nem reserva a vaga", async () => {
  const store = makeStore({});
  openPix(store);
  const response = await createCharge(
    request("CREDIT_CARD", "idem-declined-1"),
    chargeRuntime(
      store,
      providerFor(store, {
        onCardPost: () =>
          Promise.resolve(
            new Response(
              JSON.stringify({
                errors: [{
                  code: "invalid_creditCard",
                  description: "Transação não autorizada.",
                }],
              }),
              { status: 400 },
            ),
          ),
      }),
    ),
  );
  const body = await response.json();
  assertEquals(response.status, 422);
  assertEquals(body.error, "card_declined");
  assertEquals(store.calls.some((call) => call.includes("/cancel")), false);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].billing_type, "PIX");
  assertEquals(store.charges[0].status, "pending");
  assertEquals(store.charges[0].provider_ref, "CHAR_PIX");
  assertEquals(store.charges[0].qr_code, "qr-antigo");
  assertEquals(store.orphans.length, 0);
  assertEquals(store.payments[0].deleted, undefined);
});

Deno.test("cartão ausente não reserva vaga nem mexe no Pix", async () => {
  const store = makeStore({});
  openPix(store);
  const missing = new Request("https://example.test/create-charge", {
    method: "POST",
    body: JSON.stringify({
      group_id: groupId,
      billing_type: "CREDIT_CARD",
      idempotency_key: "idem-sem-cartao",
    }),
  });
  const absentId = await createCharge(
    missing,
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(absentId.status, 400);
  const unknown = new Request("https://example.test/create-charge", {
    method: "POST",
    body: JSON.stringify({
      group_id: groupId,
      billing_type: "CREDIT_CARD",
      idempotency_key: "idem-cartao-alheio",
      saved_card_id: "99999999-9999-4999-8999-999999999999",
    }),
  });
  const notOwned = await createCharge(
    unknown,
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(notOwned.status, 403);
  assertEquals(store.calls.some((call) => call.includes("/orders")), false);
  assertEquals(store.charges[0].billing_type, "PIX");
  assertEquals(store.charges[0].qr_code, "qr-antigo");
  assertEquals(store.charges.length, 1);
});

Deno.test("Pix apagado com PENDING não devolve o QR antigo", async () => {
  const store = makeStore({});
  openPix(store);
  store.payments[0].deleted = true;
  const response = await createCharge(
    request("PIX", "idem-pix-de-novo"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.billing_type, "PIX");
  assertEquals(body.qr_code, "qr");
  assertEquals(body.qr_code === "qr-antigo", false);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, body.provider_ref);
  assertEquals(store.charges[0].provider_ref === "CHAR_PIX", false);
});

Deno.test("Pix apagado sem detach_gone_pix ainda solta o QR", async () => {
  const store = makeStore({});
  openPix(store);
  store.payments[0].deleted = true;
  store.detachMissing = true;
  const response = await createCharge(
    request("PIX", "idem-pix-sem-funcao"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.qr_code, "qr");
  assertEquals(body.qr_code === "qr-antigo", false);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].billing_type, "PIX");
  assertEquals(store.charges[0].provider_ref === "CHAR_PIX", false);
  assertEquals(store.charges[0].qr_code === "qr-antigo", false);
});

Deno.test("reserva vencida que não apaga ainda cancela a autorização", async () => {
  const store = makeStore({
    billing_type: "CREDIT_CARD",
    status: "creating",
    provider_ref: null,
    idempotency_key: "idem-card-velho",
  });
  store.charges[0].reserved_at = expiredAt();
  store.charges[0].created_at = new Date(Date.now() - 30 * 60 * 1000).toISOString();
  store.releaseExpiredError = true;
  const response = await createCharge(
    request("CREDIT_CARD", "idem-card-novo"),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 500);
  const authorized = store.payments.find((item) =>
    item.billingType === "CREDIT_CARD"
  );
  assert(authorized?.status === "DELETED" || authorized?.status === "REFUNDED");
  assertEquals(store.charges[0].provider_ref, null);
});

Deno.test("4x é recusado antes de autorizar", async () => {
  const store = makeStore();
  store.reserveAmountCents = 8000;
  store.reserveHouseFixedCents = 7200;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-4x-valor-mudou",
        saved_card_id: cardId,
        installments: 4,
        expected_amount_cents: 10640,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 400);
  assertEquals((await response.json()).error, "parcelas");
  assertEquals(store.calls.some((call) => call.includes("/orders")), false);
  assertEquals(store.money, []);
});

Deno.test("falha ao gravar o total solta a reserva do cartão", async () => {
  const store = makeStore();
  store.failChargedTotal = true;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-4x-total-falhou",
        saved_card_id: cardId,
        installments: 1,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 409);
  assertEquals((await response.json()).error, "pagamento em andamento");
  assertEquals(store.money, [10000]);
  assert(
    store.calls.some((call) => call === "release_pix_reservation"),
  );
});

Deno.test("4x sem o total confirmado não cobra", async () => {
  const store = makeStore();
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-4x-sem-total",
        saved_card_id: cardId,
        installments: 4,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 400);
  assertEquals((await response.json()).error, "parcelas");
  assertEquals(store.calls.some((call) => call.includes("/orders")), false);
});

Deno.test("3x com falha na captura cancela o principal", async () => {
  const store = makeStore();
  store.closed = true;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-3x-captura-falhou",
        saved_card_id: cardId,
        installments: 3,
      }),
    }),
    chargeRuntime(store, providerFor(store, {
      onCapture: () => Promise.resolve(new Response("falhou", { status: 500 })),
    })),
  );
  assertEquals(response.status, 502);
  assertEquals(store.money, [10000, 10000]);
});

Deno.test("3x autorizado grava o principal e captura esse valor", async () => {
  const store = makeStore();
  store.closed = true;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-3x-captura",
        saved_card_id: cardId,
        installments: 3,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  assertEquals(store.money, [10000]);
  const row = store.charges[0] as Charge & {
    charged_amount_cents?: number;
    buyer_interest_cents?: number;
  };
  assertEquals(row.charged_amount_cents, 10000);
  assertEquals(row.buyer_interest_cents, 0);
  assertEquals(row.amount_cents, 10000);
});

Deno.test("cotação fora da faixa não chama a PagBank", async () => {
  const store = makeStore();
  const low = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        action: "quote_installments",
        amount_cents: 50,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(low.status, 400);
  const high = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        action: "quote_installments",
        amount_cents: 500_001,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(high.status, 400);
  assertEquals(
    store.calls.some((call) => call.includes("fees/calculate")),
    false,
  );
});

Deno.test("cotação acima do teto do usuário responde 429", async () => {
  const store = makeStore();
  store.quoteOk = false;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        action: "quote_installments",
        amount_cents: 11000,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 429);
  assertEquals((await response.json()).error, "cotacao_limite");
  assertEquals(
    store.calls.some((call) => call.includes("fees/calculate")),
    false,
  );
});

function pointsRequest(billing: string, key: string): Request {
  return new Request("https://example.test/create-charge", {
    method: "POST",
    body: JSON.stringify({
      group_id: groupId,
      billing_type: billing,
      idempotency_key: key,
      saved_card_id: cardId,
      points: 8000,
    }),
  });
}

Deno.test("pontos que cobrem a reserva não autorizam o cartão", async () => {
  const store = makeStore();
  store.heldChargedCents = 2000;
  store.playerPayableCents = 0;
  store.reserveAmountCents = 0;
  const response = await createCharge(
    pointsRequest("CREDIT_CARD", "idem-pontos-cheios"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.status, "paid");
  assertEquals(body.points_only, true);
  assertEquals(store.payments, []);
  assertEquals(store.money, []);
});

Deno.test("corrida que zera depois da autorização ainda estorna o cartão", async () => {
  const store = makeStore();
  store.heldChargedCents = 10000;
  store.playerPayableCents = 10000;
  store.reserveAmountCents = 0;
  const response = await createCharge(
    pointsRequest("CREDIT_CARD", "idem-pontos-corrida"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 200);
  assertEquals(body.status, "paid");
  assert(store.payments.length > 0);
  assert(
    store.payments.some((item) =>
      item.status === "DELETED" || item.status === "REFUNDED"
    ),
  );
});

Deno.test("liquidação recusada devolve o status da cobrança cancelada", async () => {
  const store = makeStore();
  store.heldChargedCents = 2000;
  store.reserveAmountCents = 0;
  store.settleStatus = "cancelled";
  const response = await createCharge(
    pointsRequest("PIX", "idem-pontos-cancelada"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 409);
  assertEquals(body.status, "cancelled");
  assertEquals(body.points_only, false);
});

Deno.test("liquidação recusada devolve o status da cobrança expirada", async () => {
  const store = makeStore();
  store.heldChargedCents = 2000;
  store.reserveAmountCents = 0;
  store.settleStatus = "failed";
  const response = await createCharge(
    pointsRequest("PIX", "idem-pontos-expirada"),
    chargeRuntime(store, providerFor(store, {})),
  );
  const body = await response.json();
  assertEquals(response.status, 409);
  assertEquals(body.status, "failed");
  assertEquals(body.points_only, false);
});

for (const mode of ["ambiguous", "error", "garbage", "throws"] as const) {
  Deno.test(`conta da casa não conferida (${mode}): 409 e nenhuma cobrança`, async () => {
    const store = makeStore();
    store.binding = mode;
    const runtime = chargeRuntime(store, providerFor(store, {}));
    const response = await createCharge(request("PIX", `idem-bind-${mode}`), runtime);
    assertEquals(response.status, 409);
    assertEquals(store.charges.length, 0);
    assertEquals(store.payments.length, 0);
  });
}

Deno.test("a conta mudou entre a leitura e a reserva: 409 e nada é cobrado", async () => {
  const store = makeStore();
  store.accountChanged = true;
  const runtime = chargeRuntime(store, providerFor(store, {}));
  const response = await createCharge(request("PIX", "idem-conta-mudou"), runtime);
  assertEquals(response.status, 409);
  const body = await response.json();
  assert(String(body.error).includes("conta PagBank"));
  assertEquals(store.charges.length, 0);
  assertEquals(store.payments.length, 0);
});

Deno.test("retry depois do timeout do POST não abre outro Pix", async () => {
  const store = makeStore();
  let posts = 0;
  const pagbank = providerFor(store, {
    onPixPost: async (payment) => {
      posts += 1;
      if (posts === 1) {
        return new Response("timeout", { status: 504 });
      }
      return payment;
    },
  });
  const runtime = chargeRuntime(store, pagbank);
  const first = await createCharge(request("PIX", "idem-timeout-1"), runtime);
  assertEquals(first.status, 502);
  assertEquals(posts, 1);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, null);
  const key = store.charges[0].posted_idempotency_key;
  assert(typeof key === "string" && key.startsWith("em"));
  store.charges[0].reserved_at = expiredAt();
  const second = await createCharge(request("PIX", "idem-timeout-2"), runtime);
  assertEquals(second.status, 409);
  const body = await second.json();
  assertEquals(body.error, "pagamento em andamento");
  assertEquals(posts, 1);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].posted_idempotency_key, key);
  assertEquals(store.calls.includes("release_pix_reservation"), false);
});

Deno.test("chave CHAR_ ou ORDE_ não chega na PagBank", async () => {
  for (const key of ["CHAR_VITIMA", "ORDE_VITIMA", "chave ruim", "curta"]) {
    const store = makeStore();
    const response = await createCharge(
      request("CREDIT_CARD", key),
      chargeRuntime(store, providerFor(store, {})),
    );
    assertEquals(response.status, 400);
    assertEquals(store.calls.some((call) => call.includes("/orders")), false);
    assertEquals(store.charges.length, 0);
  }
});

Deno.test("o realinhamento do cartão usa outra chave", async () => {
  const store = makeStore();
  store.reserveHouseFixedCents = 1;
  const response = await createCharge(
    request("CREDIT_CARD", "idem-realinha"),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  const keys = store.calls.filter((call) => call.startsWith("card-key "));
  assertEquals(keys.length, 2);
  assert(keys[0].startsWith("card-key em"));
  assert(keys[1].startsWith("card-key em"));
  assert(keys[0] !== keys[1]);
  assert(keys[1].includes("r1"));
});

Deno.test("cartão com desconto de primeira reserva aceita o total mostrado no app", async () => {
  // Teste de 08/12: o app mostra R$ 90,00 (R$ 100,00 menos R$ 10,00). O
  // desconto só entra na reserva, depois da prévia. A prévia comparava o
  // total do app (9000) com o bruto (10000) e respondia 409 valor_parcelas.
  const store = makeStore();
  store.reserveAmountCents = 9000;
  store.reserveHouseFixedCents = 7500;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-card-desconto",
        saved_card_id: cardId,
        installments: 1,
        expected_amount_cents: 9000,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  assertEquals((await response.json()).amount_cents, 9000);
  // A prévia autoriza o bruto; o realinhamento cancela essa autorização
  // (10000) e autoriza o valor com desconto, que fica vivo.
  assertEquals(store.money, [10000]);
  const live = store.payments.filter((item) => item.status !== "DELETED");
  assertEquals(live.length, 1);
  assertEquals(store.charges.length, 1);
});

Deno.test("cartão com total diferente do final não cobra e solta a vaga", async () => {
  const store = makeStore();
  store.reserveAmountCents = 9000;
  store.reserveHouseFixedCents = 7500;
  const response = await createCharge(
    new Request("https://example.test/create-charge", {
      method: "POST",
      body: JSON.stringify({
        group_id: groupId,
        billing_type: "CREDIT_CARD",
        idempotency_key: "idem-card-total-errado",
        saved_card_id: cardId,
        installments: 1,
        expected_amount_cents: 8000,
      }),
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 409);
  assertEquals((await response.json()).error, "valor_parcelas");
  // Cancela a prévia (10000) e a autorização realinhada (9000).
  assertEquals(store.money, [10000, 9000]);
  const live = store.payments.filter((item) => item.status !== "DELETED");
  assertEquals(live, []);
  assertEquals(store.charges.length, 0);
});

Deno.test("timeout 408 não solta a vaga", async () => {
  const store = makeStore();
  const pagbank = providerFor(store, {
    onPixPost: () => Promise.resolve(new Response("timeout", { status: 408 })),
  });
  const response = await createCharge(
    request("PIX", "idem-408"),
    chargeRuntime(store, pagbank),
  );
  assertEquals(response.status, 502);
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, null);
  assertEquals(store.calls.includes("release_pix_reservation"), false);
  assertEquals(
    store.charges[0].posted_idempotency_key,
    pixPostedIdempotencyKey(store.charges[0].id, 0),
  );
});

Deno.test("40005 responde pagamento em andamento e não solta a vaga", async () => {
  const store = makeStore();
  const pagbank = providerFor(store, {
    onPixPost: async () =>
      new Response(JSON.stringify({
        error_messages: [{
          code: "40005",
          description: "idempotency_key_in_use",
        }],
      }), { status: 409 }),
  });
  const response = await createCharge(
    request("PIX", "idem-40005"),
    chargeRuntime(store, pagbank),
  );
  assertEquals(response.status, 409);
  const body = await response.json();
  assertEquals(body.error, "pagamento em andamento");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].provider_ref, null);
  assertEquals(store.calls.includes("release_pix_reservation"), false);
});

Deno.test("troca para cartão sem provider_ref espera o QR vencer", async () => {
  const store = makeStore({
    billing_type: "PIX",
    status: "creating",
    provider_ref: null,
    pix_expires_at: new Date(Date.now() + 10 * 60 * 1000).toISOString(),
  });
  store.charges[0].reserved_at = expiredAt();
  const response = await createCharge(
    request("CREDIT_CARD", "idem-espera-qr"),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 409);
  const body = await response.json();
  assertEquals(body.error, "pagamento em andamento");
  assertEquals(store.charges.length, 1);
  assertEquals(store.charges[0].billing_type, "PIX");
  const card = store.payments.find((item) => item.billingType === "CREDIT_CARD");
  assert(card?.status === "DELETED" || card?.status === "REFUNDED");
  assertEquals(
    store.calls.some((call) => call.includes("reference_id=")),
    false,
  );
  assertEquals(store.calls.includes("release_pix_reservation"), false);
});

const discountRpcs = [
  "cap_point_redemption",
  "hold_point_redemption",
  "player_payable_cents",
  "points_reserve_split_cents",
  "cashback_reserve_split_cents",
];

function guestRequest(
  billing: string,
  key: string,
  extra: Record<string, unknown> = {},
): Request {
  return new Request("https://example.test/create-charge", {
    method: "POST",
    body: JSON.stringify({
      group_id: groupId,
      member_id: guestMemberId,
      billing_type: billing,
      idempotency_key: key,
      saved_card_id: cardId,
      points: 10000,
      ...extra,
    }),
  });
}

function assertFullGuestReserve(
  call: { name: string; args: Record<string, unknown> },
  name: string,
) {
  assertEquals(call.name, name);
  assertEquals(Object.keys(call.args).sort(), guestReserveKeys);
  assertEquals(call.args.p_amount_cents, 10000);
  assertEquals(call.args.p_member_id, guestMemberId);
  assertEquals(call.args.p_user_id, userId);
}

Deno.test("vaga de convidado ignora o desconto orgânico de 10%", async () => {
  const store = makeStore();
  store.playerPayableCents = 9000;
  const response = await createCharge(
    guestRequest("PIX", "guest-pix-organico"),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  const body = await response.json();
  assertEquals(body.amount_cents, 10000);
  const reserves = store.rpcArgs.filter((call) =>
    call.name === "reserve_guest_pix_charge"
  );
  assertEquals(reserves.length, 1);
  assertFullGuestReserve(reserves[0], "reserve_guest_pix_charge");
  assertEquals(
    store.rpcArgs.some((call) => discountRpcs.includes(call.name)),
    false,
  );
});

Deno.test("vaga de convidado ignora a primeira reserva elegível", async () => {
  const store = makeStore();
  store.playerPayableCents = 8000;
  const response = await createCharge(
    guestRequest("PIX", "guest-pix-primeira", {
      expected_amount_cents: 8000,
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  const body = await response.json();
  assertEquals(body.amount_cents, 10000);
  const reserves = store.rpcArgs.filter((call) =>
    call.name === "reserve_guest_pix_charge"
  );
  assertEquals(reserves.length, 1);
  assertFullGuestReserve(reserves[0], "reserve_guest_pix_charge");
  assertEquals(
    store.rpcArgs.some((call) => discountRpcs.includes(call.name)),
    false,
  );
});

Deno.test("cartão salvo do convidado também vai sem subsídio", async () => {
  const store = makeStore();
  store.playerPayableCents = 9000;
  const response = await createCharge(
    guestRequest("CREDIT_CARD", "guest-card-organico", {
      expected_amount_cents: 10000,
      installments: 1,
    }),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  const body = await response.json();
  assertEquals(body.amount_cents, 10000);
  const reserves = store.rpcArgs.filter((call) =>
    call.name === "reserve_guest_card_charge"
  );
  assertEquals(reserves.length, 1);
  assertFullGuestReserve(reserves[0], "reserve_guest_card_charge");
  assertEquals(
    store.rpcArgs.some((call) => discountRpcs.includes(call.name)),
    false,
  );
});

Deno.test("repetir o Pix do convidado continua com os 8 parâmetros e o preço cheio", async () => {
  const store = makeStore();
  store.playerPayableCents = 9000;
  const runtime = chargeRuntime(store, providerFor(store, {}));
  const first = await createCharge(
    guestRequest("PIX", "guest-pix-idem"),
    runtime,
  );
  assertEquals(first.status, 200);
  const second = await createCharge(
    guestRequest("PIX", "guest-pix-idem-2"),
    runtime,
  );
  assert(second.status === 200 || second.status === 409);
  const reserves = store.rpcArgs.filter((call) =>
    call.name === "reserve_guest_pix_charge"
  );
  assert(reserves.length >= 1);
  for (const call of reserves) {
    assertFullGuestReserve(call, "reserve_guest_pix_charge");
  }
});

Deno.test("cobrança de cartão do convidado já aberta não manda subsídio", async () => {
  const store = makeStore({
    billing_type: "CREDIT_CARD",
    status: "authorized",
    provider_ref: "CHAR_GUEST",
    guest_seat: true,
    member_id: guestMemberId,
    amount_cents: 10000,
  });
  store.playerPayableCents = 9000;
  const response = await createCharge(
    guestRequest("CREDIT_CARD", "guest-card-existente"),
    chargeRuntime(store, providerFor(store, {})),
  );
  assertEquals(response.status, 200);
  const body = await response.json();
  assertEquals(body.amount_cents, 10000);
  assertEquals(
    store.rpcArgs.some((call) => call.name === "reserve_guest_card_charge"),
    false,
  );
  assertEquals(
    store.rpcArgs.some((call) => discountRpcs.includes(call.name)),
    false,
  );
});
