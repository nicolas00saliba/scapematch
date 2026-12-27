import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";
import {
  financeBlockedMessage,
  paymentBlock,
} from "../_shared/venue_finance.ts";
import {
  providerStatus,
  cardDeclined,
  clientFailure,
  isCardDeclined,
  logProviderFailure,
} from "../_shared/pagbank_client_error.ts";
import {
  installmentParcelTooSmall,
  interestFreeInstallments,
  quoteAmountInRange,
  quotedTotalAccepted,
  type InstallmentCharge,
} from "../_shared/pagbank_rules.ts";
import {
  pagbankOrderOrChargeId,
  providerPaymentGone,
  PagBankProvider,
  commissionCents,
  fixedReaisFromCents,
  PixIdempotencyInUse,
  PixReservationLost,
  PixReuseRejected,
} from "../_shared/pagbank_provider.ts";
import { confirmedChargeStatus } from "../_shared/charge_patch.ts";
import {
  finishCapturedCard,
  releasePaidIfClosed,
} from "../_shared/custody_release.ts";
import { bandConfirmed } from "../_shared/group_band.ts";
import { detachGonePix } from "../_shared/detach_gone_pix.ts";
import { applyPaymentTransition } from "../_shared/ledger.ts";
import {
  DbRpcError,
  isSerializationConflict,
  retrySerialization,
} from "../_shared/serialization.ts";
import {
  cardSwitchBlock,
  cardSwitchDecision,
  localChargeStatus,
  lostAttemptCompensation,
  pixExpiresAtFrom,
  pixExternalReference,
  pixLeaseExpired,
  pixMatchesCharge,
  pixPostedIdempotencyKey,
  pixReleaseDue,
  pixReservationAction,
  releaseReservationOnError,
} from "../_shared/pix_charge.ts";
import { clientIp } from "../_shared/client_ip.ts";
import { chargeBindingBlocked } from "../_shared/pagbank_binding.ts";
import { commissionBpsForVenue } from "../_shared/commission_rate.ts";
import { syncPayerDocument } from "../_shared/payer_document.ts";
import { splitMatchesSubsidy } from "../_shared/scape_points.ts";
import {
  pointsReserveSplitLine,
  readEnv,
  settlePaidChargeReserve,
} from "../_shared/points_reserve.ts";
import {
  cardReregisterCode,
  chargeAsksNewCard,
  playerCpfDigits,
  resolveCustomerWithCpf,
  storeReplacedCustomer,
} from "../_shared/player_cpf.ts";
import {
  bindJson,
  corsHeadersFor,
  publicError,
  todayInSaoPaulo,
} from "../_shared/http.ts";
import { hasRawCardData } from "../_shared/raw_card.ts";
import {
  cardForCharge,
  isMissingCard,
  loadOwnedCard,
  requestedSavedCardId,
  type SavedCard,
  savedCardView,
} from "../_shared/saved_card.ts";

type ChargeBody = {
  action?: string;
  group_id?: string;
  member_id?: string;
  billing_type?: string;
  idempotency_key?: string;
  saved_card_id?: string;
  points?: number;
  installments?: number;
  amount_cents?: number;
  expected_amount_cents?: number;
};

type ChargeUser = { id: string; email?: string | null };

const accountChangedMessage =
  "A conta PagBank da casa mudou agora. Tente reservar de novo.";
const accountAmbiguousMessage =
  "A conta PagBank desta casa está em conferência. Tente de novo mais tarde.";

function thrownText(error: unknown): string {
  if (!(error instanceof Error)) return "";
  const { message } = error;
  return message;
}

async function resolveCardPlan(
  pagbank: PagBankProvider,
  principalCents: number,
  requested: number | undefined,
  expected: number | undefined,
  checkExpected: boolean,
): Promise<InstallmentCharge> {
  const count = typeof requested === "number" && Number.isFinite(requested)
    ? Math.trunc(requested)
    : 1;
  let plan: InstallmentCharge;
  try {
    plan = await pagbank.cardPlan(principalCents, count);
  } catch (error) {
    const message = thrownText(error);
    if (message === "parcelas" || message === "juros" || message === "valor") {
      throw new Error("parcelas");
    }
    throw error;
  }
  if (
    checkExpected &&
    !quotedTotalAccepted({
      installments: plan.installments,
      expectedCents: expected,
      chargedCents: plan.amountCents,
    })
  ) {
    throw new Error("valor_parcelas");
  }
  return plan;
}

export type ChargeRuntime = {
  user: ChargeUser;
  admin: ChargeDb;
  pagbank: PagBankProvider;
};

export async function createCharge(
  req: Request,
  deps?: ChargeRuntime,
): Promise<Response> {
  const json = bindJson(req);
  let holdOpen = false;
  let holdKey = "";
  let holdAdmin: ChargeDb | null = null;
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeadersFor(req, Deno.env) });
  }
  try {
    let user: ChargeUser;
    let admin: ChargeDb;
    if (deps) {
      user = deps.user;
      admin = deps.admin;
    } else {
      const authHeader = req.headers.get("Authorization") ?? "";
      const url = Deno.env.get("SUPABASE_URL") ?? "";
      const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
      const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
      const userClient = createClient(url, anon, {
        global: { headers: { Authorization: authHeader } },
      });
      const { data: userData, error: userError } = await userClient.auth
        .getUser();
      if (userError || !userData.user) {
        return json({ error: "not authenticated" }, 401);
      }
      user = userData.user;
      admin = createClient(url, service);
    }

    const body = await req.json() as ChargeBody;
    if (body.action === "quote_installments") {
      const cents = body.amount_cents;
      if (typeof cents !== "number" || !quoteAmountInRange(cents)) {
        return json({ error: "valor" }, 400);
      }
      const { data: allowed, error: limitError } = await admin.rpc(
        "claim_installment_quote",
        { p_user_id: user.id },
      );
      if (limitError || allowed !== true) {
        return json({ error: "cotacao_limite" }, 429);
      }
      const quoted = deps?.pagbank ?? PagBankProvider.fromEnv(Deno.env);
      const plans = await quoted.quoteCardPlans(cents);
      return json({
        plans: plans.map((plan) => ({
          installments: plan.installments,
          amount_cents: plan.amountCents,
          buyer_interest_cents: plan.buyerInterestCents,
          interest_free: plan.merchantAbsorbsInterest,
          enabled: plan.enabled,
          disabled_reason: plan.enabled
            ? null
            : plan.merchantAbsorbsInterest ||
                installmentParcelTooSmall(plan.amountCents, plan.installments)
            ? "parcela mínima de R$ 5"
            : "Cotação indisponível",
        })),
      });
    }
    if (hasRawCardData(body)) {
      return json({ error: "A cobrança não recebe dados do cartão." }, 400);
    }
    const groupId = body.group_id ?? "";
    const billingType = body.billing_type === "CREDIT_CARD"
      ? "CREDIT_CARD"
      : "PIX";
    const idempotencyKey = (body.idempotency_key ?? "").trim();
    if (!groupId || !clientIdempotencyKeyAllowed(idempotencyKey)) {
      return json(
        { error: "group_id e idempotency_key são obrigatórios" },
        400,
      );
    }

    const { data: group } = await admin
      .from("groups")
      .select(
        "id, venue_id, price_cents, cancelled_at, confirmed_at, closed_at, closes_at, starts_at, total_spots, minimum_spots",
      )
      .eq("id", groupId)
      .maybeSingle();
    if (!group || group.cancelled_at) {
      return json({ error: "group not found" }, 404);
    }
    if (new Date(group.starts_at).getTime() <= Date.now()) {
      return json({ error: "session started" }, 409);
    }

    const { data: member } = await admin
      .from("group_members")
      .select("id, attendance")
      .eq("group_id", groupId)
      .eq("user_id", user.id)
      .maybeSingle();
    if (!member || member.attendance === "cancelled") {
      return json({ error: "not member" }, 403);
    }
    // A entrada (join_group, convite, turma, fila e convidado) já passou
    // pelo filtro do grupo antes de existir cadeira. Sem cadeira não há
    // cobrança, então ninguém paga para depois ser recusado.

    let payingGuest = false;
    let seatMemberId = member.id as string;
    const requestedSeat = typeof body.member_id === "string"
      ? body.member_id.trim()
      : "";
    if (requestedSeat) {
      const { data: guest } = await admin
        .from("group_members")
        .select("id, attendance, user_id, invited_by")
        .eq("id", requestedSeat)
        .eq("group_id", groupId)
        .maybeSingle();
      if (
        !guest ||
        guest.user_id ||
        guest.invited_by !== user.id ||
        guest.attendance === "cancelled"
      ) {
        return json({ error: "not member" }, 403);
      }
      payingGuest = true;
      seatMemberId = guest.id as string;
    }

    const chargeLookup = admin
      .from("payment_charges")
      .select(
        "id, status, provider, qr_code, qr_code_base64, provider_ref, billing_type, amount_cents, subsidy_cents, split_percent, house_fixed_cents, points_redeemed, reserved_at, attempt_id, idempotency_key, created_at, pix_expires_at, posted_idempotency_key",
      )
      .eq("group_id", groupId);
    const { data: existing } = payingGuest
      ? await chargeLookup
        .eq("member_id", seatMemberId)
        .eq("guest_seat", true)
        .maybeSingle()
      : await chargeLookup.eq("user_id", user.id).eq("guest_seat", false)
        .maybeSingle();
    if (
      !payingGuest && existing?.provider === "points" &&
      existing.status === "paid"
    ) {
      return json({
        charge_id: existing.id,
        status: "paid",
        provider_ref: null,
        qr_code: "",
        qr_code_base64: null,
        billing_type: existing.billing_type,
        amount_cents: 0,
        points_only: true,
      });
    }
    if (
      existing &&
      existing.billing_type !== "PIX" &&
      !["failed", "cancelled", "refunded"].includes(existing.status) &&
      existing.provider_ref
    ) {
      return json({
        charge_id: existing.id,
        status: existing.status,
        provider_ref: existing.provider_ref,
        qr_code: existing.qr_code,
        qr_code_base64: existing.qr_code_base64,
        billing_type: existing.billing_type,
        amount_cents: existing.amount_cents,
      });
    }

    const { data: venue } = await admin
      .from("venues")
      .select("id, name, pagbank_account_id, status")
      .eq("id", group.venue_id)
      .maybeSingle();
    const blocked = paymentBlock({
      status: (venue?.status as string | null) ?? null,
      walletId: (venue?.pagbank_account_id as string | null) ?? null,
    });
    if (!venue || blocked) {
      return json({
        error: blocked ?? "A casa ainda não tem subconta PagBank.",
      }, 409);
    }
    // Pronta é aprovada, não suspensa e com pagbank_account_id.
    const { data: ready, error: readyError } = await admin.rpc(
      "venue_finance_ready",
      { p_venue_id: group.venue_id },
    );
    if (readyError || ready !== true) {
      return json({ error: financeBlockedMessage }, 409);
    }
    // Conta da casa e token de contas diferentes: não cria cobrança nova.
    // Falha fechada: erro na checagem ou resposta ilegível também param.
    const bindingBlocked = await chargeBindingBlocked(admin, group.venue_id);
    if (bindingBlocked) {
      return json({ error: accountAmbiguousMessage }, 409);
    }

    const pagbank = deps?.pagbank ?? PagBankProvider.fromEnv(Deno.env);
    const commissionBps = await commissionBpsForVenue(
      admin,
      venue.id as string,
    );
    const grossCents = group.price_cents as number;
    const openExisting = Boolean(
      existing &&
        !["failed", "cancelled", "refunded"].includes(existing.status),
    );
    let amountCents = grossCents;
    let subsidyCents = 0;
    let pointsRedeemed = 0;
    let grossForReserve: number | null = null;
    let splitPercent: number | null = null;
    let pointsOnly = false;
    // Convidado: preço cheio. Sem pontos, desconto, crédito ou subsídio.
    if (payingGuest) {
      amountCents = grossCents;
    } else {
      const requested = requestedPoints(body.points);
      const capped = await admin.rpc("cap_point_redemption", {
        p_group_id: groupId,
        p_user_id: user.id,
        p_points: requested,
      });
      if (capped.error) throw new Error("pontos");
      const points = typeof capped.data === "number" ? capped.data : 0;
      if (openExisting && typeof existing?.amount_cents === "number") {
        amountCents = existing.amount_cents;
        const storedSplit = numberOrNull(existing.split_percent);
        if (storedSplit != null) splitPercent = storedSplit;
      } else if (points > 0) {
        const held = await holdPointRedemption(admin, {
          userId: user.id,
          idempotencyKey,
          grossCents,
          commissionBps,
          points,
        });
        if (held.points > 0 && (held.chargedCents > 0 || held.pointsOnly)) {
          if (
            !held.pointsOnly &&
            held.houseNetCents != null &&
            held.splitPercent != null &&
            !splitMatchesSubsidy(
              held.splitPercent,
              held.houseNetCents,
              held.chargedCents,
            )
          ) {
            throw new Error("split");
          }
          holdOpen = true;
          holdKey = idempotencyKey;
          holdAdmin = admin;
          amountCents = held.chargedCents;
          subsidyCents = held.subsidyCents;
          pointsRedeemed = held.points;
          grossForReserve = held.grossCents;
          splitPercent = held.splitPercent;
          pointsOnly = held.pointsOnly;
        }
      }
    }
    const split = {
      walletId: venue.pagbank_account_id as string,
      fixedValue: 0,
    };
    const reserveSplitsFor = async (
      houseFixedCents: number,
      chargeId: string,
    ) => {
      if (!pagbank.official) return [];
      const wallet = readEnv(Deno.env, "PAGBANK_POINTS_RESERVE_ACCOUNT_ID").trim();
      if (!wallet) return [];
      const gross = grossForReserve ?? grossCents;
      const { data, error } = await admin.rpc("points_reserve_split_cents", {
        p_user_id: user.id,
        p_venue_id: venue.id,
        p_gross: gross,
        p_charged: amountCents,
        p_house_fixed: houseFixedCents,
        p_billing_type: billingType,
      });
      if (error || typeof data !== "number" || !Number.isInteger(data) || data <= 0) {
        return [];
      }
      const line = pointsReserveSplitLine({
        reserveWalletId: wallet,
        rootWalletId: readEnv(Deno.env, "PAGBANK_ROOT_WALLET_ID"),
        houseWalletId: venue.pagbank_account_id as string,
        referralCents: data,
      });
      if (!line || !chargeId) return line ? [line] : [];
      const cashback = await admin.rpc("cashback_reserve_split_cents", {
        p_gross: gross,
      });
      if (
        cashback.error ||
        typeof cashback.data !== "number" ||
        cashback.data <= 0
      ) {
        return [line];
      }
      const noted = await admin.rpc("note_cashback_reserve", {
        p_charge_id: chargeId,
        p_cents: cashback.data,
      });
      return noted.error ? [] : [line];
    };

    const { data: profile } = await admin
      .from("profiles")
      .select("display_name, pagbank_customer_id, cpf")
      .eq("id", user.id)
      .maybeSingle();
    const cpf = playerCpfDigits(profile?.cpf);
    if (!cpf) return json({ error: "cpf_required" }, 422);
    if (pointsOnly) {
      const confirmed = await admin.rpc("confirm_points_booking", {
        p_group_id: groupId,
        p_user_id: user.id,
        p_venue_id: venue.id,
        p_idempotency_key: idempotencyKey,
        p_wallet_id: venue.pagbank_account_id,
        p_commission_bps: commissionBps,
        p_billing_type: billingType,
      });
      if (confirmed.error || !confirmed.data) throw new Error("erro");
      holdOpen = false;
      const row = confirmed.data as Record<string, unknown>;
      await settlePaidChargeReserve(admin, Deno.env, String(row.id)).catch(
        () => undefined,
      );
      return json({
        charge_id: row.id,
        status: "paid",
        provider_ref: null,
        qr_code: "",
        qr_code_base64: null,
        billing_type: billingType,
        amount_cents: 0,
        points_only: true,
      });
    }
    // A PagBank exige customer.tax_id em todo POST /orders (Pix e cartão).
    const customerDetails = {
      name: profile?.display_name ?? "Jogador",
      email: user.email ?? "",
      taxId: cpf,
    };
    const previousCustomer = profile?.pagbank_customer_id as string | null;
    const resolvedCustomer = await resolveCustomerWithCpf(pagbank, {
      customerId: previousCustomer,
      name: profile?.display_name ?? "Jogador",
      email: user.email ?? "",
      externalReference: user.id,
      cpf,
    });
    const storedCustomer = await storeReplacedCustomer(
      admin,
      user.id,
      previousCustomer,
      resolvedCustomer.id,
      pagbank,
    );
    const customerId = storedCustomer.id;
    const replacedCustomer = storedCustomer.replacedId;

    const dueDate = todayInSaoPaulo();
    const description = `${venue.name}`;
    let providerRef = "";
    let status = "pending";
    let qrCode: string | null = null;
    let qrImage: string | null = null;
    let cardView: ReturnType<typeof savedCardView> | null = null;
    let savedId = "";

    const mayCredit = await groupClosedForCredit(admin, group);

    if (billingType === "PIX") {
      let reserved;
      try {
        reserved = await reservePixCharge(admin, {
        groupId,
        userId: user.id,
        venueId: venue.id as string,
        amountCents,
        idempotencyKey,
        walletId: venue.pagbank_account_id as string,
        commissionBps,
        grossCents: grossForReserve,
        subsidyCents,
        pointsRedeemed,
        splitPercent,
        memberId: payingGuest ? seatMemberId : undefined,
      });
      } catch (error) {
        if (isSerializationConflict(error)) {
          return json({ error: "pagamento em andamento" }, 409);
        }
        throw error;
      }
      amountCents = reservedAmountCents(reserved.amount_cents, amountCents);
      if (amountCents === 0 && pointsRedeemed > 0) {
        holdOpen = false;
        const settled = await settlePointsCovered(admin, reserved.id, billingType);
        return json(settled.body, settled.httpStatus);
      }
      if (reserved.house_fixed_cents >= 0) {
        split.fixedValue = fixedReaisFromCents(reserved.house_fixed_cents);
      } else {
        const gross = grossForReserve ?? amountCents;
        split.fixedValue = fixedReaisFromCents(
          Math.max(gross - commissionCents(gross, commissionBps), 0),
        );
      }
      holdOpen = false;
      const action = pixReservationAction({
        inserted: reserved.inserted,
        providerRef: reserved.provider_ref,
        billingType: reserved.billing_type,
        leaseExpired: reserved.lease_expired,
      });
      if (action === "refuse") {
        return json({ error: "pix_reuse_mismatch" }, 409);
      }
      if (action === "busy") {
        return json({ error: "pagamento em andamento" }, 409);
      }
      savedId = reserved.id;
      const expected = {
        customer: customerId,
        valueCents: amountCents,
        walletId: split.walletId,
        fixedValue: split.fixedValue,
      };
      let attemptId = reserved.attempt_id;
      if (action === "reclaim") {
        const hold = await readPixHold(admin, reserved.id);
        if (
          !pixReleaseDue({
            pixExpiresAt: hold.pix_expires_at,
            createdAt: hold.created_at,
            nowMs: Date.now(),
            billingType: "PIX",
          })
        ) {
          return json({ error: "pagamento em andamento" }, 409);
        }
        await releaseExpiredPixReservation(admin, reserved.id, attemptId);
        return json({ error: "pagamento em andamento" }, 409);
      }
      let createPix = action === "create";
      if (action === "reuse" && reserved.provider_ref) {
        const full = await paymentOrGone(pagbank, reserved.provider_ref);
        if (providerPaymentGone(full)) {
          const reopened = await detachGonePix(
            admin,
            reserved.id,
            reserved.provider_ref,
          );
          if (!reopened) return json({ error: "pix_em_aberto" }, 409);
          attemptId = reopened;
          createPix = true;
        } else if (!pixMatchesCharge(full, expected)) {
          return json({ error: "pix_reuse_mismatch" }, 409);
        } else {
          const confirmed = confirmedChargeStatus(String(full.status ?? ""));
          if (!confirmed) return json({ error: "pix_reuse_mismatch" }, 409);
          if (confirmed === "paid") {
            await syncPayerDocument(admin, pagbank, {
              id: reserved.id,
              user_id: user.id,
              billing_type: "PIX",
              provider_ref: reserved.provider_ref,
            }, full);
          }
          const transition = await applyPaymentTransition(
            admin,
            reserved.id,
            confirmed,
            mayCredit && confirmed === "paid",
          );
          status = transition.status;
          providerRef = reserved.provider_ref;
          if (status === "pending" && !existing?.qr_code) {
            const qr = await pagbank.getPixQrCode(providerRef);
            qrCode = qr.payload;
            qrImage = qr.encodedImage;
            const qrSaved = await admin.from("payment_charges").update({
              qr_code: qrCode,
              qr_code_base64: qrImage,
            }).eq("id", savedId);
            if (qrSaved.error) return json({ error: publicError("erro") }, 400);
          } else {
            qrCode = existing?.qr_code ?? null;
            qrImage = existing?.qr_code_base64 ?? null;
          }
        }
      }
      if (createPix) {
        const holdForPost = await readPixHold(admin, reserved.id);
        const expiresAt = pixExpiresAtFrom(Date.now());
        const stamped = await stampPixPost(
          admin,
          reserved.id,
          attemptId,
          pixPostedIdempotencyKey(
            reserved.id,
            holdForPost.pix_key_generation,
          ),
          expiresAt,
        );
        if (!stamped) {
          return json({ error: "pagamento em andamento" }, 409);
        }
        try {
          const pix = await pagbank.createPix({
            customer: customerId,
            customerDetails,
            value: amountCents / 100,
            dueDate: expiresAt.slice(0, 10),
            description,
            externalReference: pixExternalReference(groupId, user.id),
            idempotencyKey: stamped.posted_idempotency_key,
            split,
            extraSplits: await reserveSplitsFor(
              Math.round(split.fixedValue * 100),
              reserved.id,
            ),
            onCreated: async (payment) => {
              const stored = await attachPixProvider(
                admin,
                reserved.id,
                payment.id,
                attemptId,
              );
              if (stored && stored !== payment.id) {
                if (payment.created) throw new PixReservationLost(payment.id);
                return stored;
              }
              if (!stored || stored !== payment.id) {
                throw new PixReservationLost(payment.id);
              }
              const next = localChargeStatus(payment.status);
              if (mayCredit && next === "paid") {
                await syncPayerDocument(admin, pagbank, {
                  id: reserved.id,
                  user_id: user.id,
                  billing_type: "PIX",
                  provider_ref: payment.id,
                });
              }
              await applyPaymentTransition(
                admin,
                reserved.id,
                next,
                mayCredit && next === "paid",
              );
            },
            onCancelFailed: (paymentId) =>
              recordOrphanPayment(admin, {
                providerRef: paymentId,
                chargeId: reserved.id,
                attemptId,
                billingType: "PIX",
                reason: "cancel_failed",
              }),
          });
          const next = localChargeStatus(pix.status);
          if (mayCredit && next === "paid") {
            await syncPayerDocument(admin, pagbank, {
              id: reserved.id,
              user_id: user.id,
              billing_type: "PIX",
              provider_ref: pix.id,
            });
          }
          const transition = await applyPaymentTransition(
            admin,
            reserved.id,
            next,
            mayCredit && next === "paid",
          );
          providerRef = pix.id;
          status = transition.status;
          qrCode = pix.payload || null;
          qrImage = pix.encodedImage || null;
          const qrSaved = await admin.from("payment_charges").update({
            qr_code: qrCode,
            qr_code_base64: qrImage,
            provider_split_id: pix.splitId || null,
            pix_expires_at: laterPixExpiry(stamped.pix_expires_at, pix.expiresAt),
          }).eq("id", savedId);
          if (qrSaved.error) return json({ error: publicError("erro") }, 400);
          if (mayCredit && status === "paid") {
            await releasePaidIfClosed({
              admin,
              pagbank,
              charge: {
                id: savedId,
                provider_split_id: pix.splitId,
              },
              groupClosed: true,
            });
          }
        } catch (error) {
          if (error instanceof PixIdempotencyInUse) {
            return json({ error: "pagamento em andamento" }, 409);
          }
          if (releaseReservationOnError(error)) {
            await releasePixReservation(admin, reserved.id, attemptId);
          }
          if (error instanceof PixReservationLost) {
            return json({ error: "pagamento em andamento" }, 409);
          }
          if (error instanceof PixReuseRejected) {
            return json({ error: "pix_reuse_mismatch" }, 409);
          }
          throw error;
        }
      }
    } else {
      const savedCardId = requestedSavedCardId(body);
      if (!savedCardId) {
        return json({ error: "saved_card_id é obrigatório" }, 400);
      }
      if (chargeAsksNewCard(replacedCustomer, savedCardId)) {
        return json({ error: cardReregisterCode }, 409);
      }
      let owned;
      try {
        owned = await cardForCharge(
          {
            findOwned: (userId, customerIdForCard, cardId) =>
              findOwnedCard(admin, userId, customerIdForCard, cardId),
          },
          user.id,
          customerId,
          savedCardId,
        );
      } catch (error) {
        if (
          isMissingCard(error) &&
          /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
            .test(savedCardId)
        ) {
          const stale = await admin.rpc("saved_card_needs_reregister", {
            p_user_id: user.id,
            p_card_id: savedCardId,
          });
          if (!stale.error && stale.data === true) {
            return json({ error: cardReregisterCode }, 409);
          }
        }
        throw error;
      }
      let cardChargeId = existing?.id ?? "";
      let attemptId = "";
      const switchInput = existing
        ? {
          billingType: existing.billing_type,
          status: existing.status,
          providerRef: existing.provider_ref,
          leaseExpired: pixLeaseExpired(
            existing.reserved_at ?? null,
            Date.now(),
          ),
        }
        : null;
      const decision = cardSwitchDecision(switchInput);
      if (decision === "refuse") {
        return json({ error: cardSwitchBlock(switchInput) }, 409);
      }
      if (
        pointsRedeemed > 0 &&
        decision === "proceed" &&
        !existing?.provider_ref
      ) {
        const payable = await playerPayableCents(
          admin,
          groupId,
          user.id,
          pointsRedeemed,
        );
        if (payable === 0) {
          let reservedCovered;
          try {
            reservedCovered = await reserveCardCharge(admin, {
              groupId,
              userId: user.id,
              venueId: venue.id as string,
              amountCents,
              idempotencyKey,
              walletId: venue.pagbank_account_id as string,
              commissionBps,
              grossCents: grossForReserve,
              subsidyCents,
              pointsRedeemed,
              splitPercent,
              memberId: payingGuest ? seatMemberId : undefined,
            });
          } catch (error) {
            if (isSerializationConflict(error)) {
              return json({ error: "pagamento em andamento" }, 409);
            }
            throw error;
          }
          const coveredNow = reservedAmountCents(
            reservedCovered.amount_cents,
            amountCents,
          );
          if (coveredNow === 0) {
            holdOpen = false;
            const settled = await settlePointsCovered(
              admin,
              reservedCovered.id,
              billingType,
            );
            return json(settled.body, settled.httpStatus);
          }
          amountCents = coveredNow;
        }
      }
      const remoteIp = clientIp(req) ?? undefined;
      const storedFixed = numberOrNull(existing?.house_fixed_cents);
      const previewGross = grossForReserve ?? amountCents;
      split.fixedValue = fixedReaisFromCents(
        storedFixed ??
          Math.max(previewGross - commissionCents(previewGross, commissionBps), 0),
      );
      let authorized: { id: string; status: string; splitId: string };
      let plan: InstallmentCharge;
      try {
        // O desconto de primeira reserva só entra na reserva (mais abaixo),
        // então o total mostrado no app ainda não bate com o bruto aqui.
        // Linha já aberta tem o valor final e confere já; senão a conferência
        // roda depois do realinhamento, contra o valor que será cobrado.
        plan = await resolveCardPlan(
          pagbank,
          amountCents,
          body.installments,
          body.expected_amount_cents,
          openExisting,
        );
      } catch (error) {
        const message = thrownText(error);
        if (message === "parcelas") return json({ error: "parcelas" }, 400);
        if (message === "valor_parcelas") {
          return json({ error: "valor_parcelas" }, 409);
        }
        throw error;
      }
      try {
        authorized = await pagbank.authorizeCard({
          customer: customerId,
          customerDetails,
          value: amountCents / 100,
          dueDate,
          description,
          externalReference: idempotencyKey,
          split,
          extraSplits: await reserveSplitsFor(
            Math.round(split.fixedValue * 100),
            "",
          ),
          remoteIp,
          creditCardToken: owned.creditCardToken,
          installments: plan.installments,
          buyerInterestCents: plan.buyerInterestCents,
        });
      } catch (error) {
        if (isCardDeclined(error)) {
          logProviderFailure("create-charge", error);
          return json({ error: cardDeclined }, 422);
        }
        throw error;
      }
      const loseCard = (chargeId: string, attempt: string | null) =>
        compensateLostPayment(pagbank, admin, {
          providerRef: authorized.id,
          status: authorized.status,
          chargeId,
          attemptId: attempt,
          billingType: "CREDIT_CARD",
          chargedCents: plan.amountCents,
        });
      // O total do app tem de bater com o que o cartão vai cobrar de fato,
      // já com o desconto da reserva.
      const shownTotalAccepted = () =>
        quotedTotalAccepted({
          installments: plan.installments,
          expectedCents: body.expected_amount_cents,
          chargedCents: plan.amountCents,
        });
      let cardRepost = 0;
      const alignCardSplit = async (
        fixedCents: number,
        nextAmount: number,
        chargeId: string,
        attempt: string | null,
      ): Promise<"valor_parcelas" | undefined> => {
        if (fixedCents < 0) return;
        const nextFixed = fixedReaisFromCents(fixedCents);
        if (nextFixed === split.fixedValue && nextAmount === amountCents) return;
        await loseCard(chargeId, attempt);
        if (plan.installments > interestFreeInstallments) {
          return "valor_parcelas";
        }
        split.fixedValue = nextFixed;
        amountCents = nextAmount;
        const nextPlan = await resolveCardPlan(
          pagbank,
          amountCents,
          plan.installments,
          undefined,
          false,
        );
        plan = nextPlan;
        cardRepost += 1;
        authorized = await pagbank.authorizeCard({
          customer: customerId,
          customerDetails,
          value: amountCents / 100,
          dueDate,
          description,
          externalReference: idempotencyKey,
          attemptId: `r${cardRepost}`,
          split,
          extraSplits: await reserveSplitsFor(fixedCents, chargeId),
          remoteIp,
          creditCardToken: owned.creditCardToken,
          installments: plan.installments,
          buyerInterestCents: plan.buyerInterestCents,
        });
      };
      try {
      if (decision === "cancel_pix" && existing?.provider_ref) {
        const gone = await pagbank.cancelPaymentConfirmed(existing.provider_ref);
        if (!gone) {
          await loseCard(existing.id, existing.attempt_id ?? null);
          await recordOrphanPayment(admin, {
            providerRef: existing.provider_ref,
            chargeId: existing.id,
            attemptId: existing.attempt_id ?? null,
            billingType: "PIX",
            reason: "pix_cancel_unconfirmed",
          });
          return json({ error: "pix_em_aberto" }, 409);
        }
        const cleared = await clearPixProviderRef(
          admin,
          existing.id,
          existing.provider_ref,
        );
        if (!cleared) {
          await loseCard(existing.id, existing.attempt_id ?? null);
          return json({ error: "pix_em_aberto" }, 409);
        }
        attemptId = cleared;
        cardChargeId = existing.id;
      }
      if (decision === "drop_lease" && existing) {
        const dropped = await dropExpiredReservation(pagbank, admin, {
          chargeId: existing.id,
          attemptId: existing.attempt_id ?? null,
          billingType: existing.billing_type,
          providerRef: existing.provider_ref,
        });
        if (!dropped) {
          await loseCard(existing.id, existing.attempt_id ?? null);
          return json({ error: "pagamento em andamento" }, 409);
        }
        cardChargeId = "";
      }
      if (!attemptId) {
        let reservedCard;
        try {
          reservedCard = await reserveCardCharge(admin, {
          groupId,
          userId: user.id,
          venueId: venue.id as string,
          amountCents,
          idempotencyKey,
          walletId: venue.pagbank_account_id as string,
          commissionBps,
          grossCents: grossForReserve,
          subsidyCents,
          pointsRedeemed,
          splitPercent,
          memberId: payingGuest ? seatMemberId : undefined,
        });
        } catch (error) {
          if (isSerializationConflict(error)) {
            await loseCard(
              existing?.id ?? "00000000-0000-0000-0000-000000000000",
              null,
            );
            return json({ error: "pagamento em andamento" }, 409);
          }
          throw error;
        }
        const coveredCard = reservedAmountCents(
          reservedCard.amount_cents,
          amountCents,
        );
        if (coveredCard === 0 && pointsRedeemed > 0) {
          await loseCard(reservedCard.id, reservedCard.attempt_id);
          holdOpen = false;
          const settled = await settlePointsCovered(
            admin,
            reservedCard.id,
            billingType,
          );
          return json(settled.body, settled.httpStatus);
        }
        const aligned = await alignCardSplit(
          reservedCard.house_fixed_cents,
          coveredCard,
          reservedCard.id,
          reservedCard.attempt_id,
        );
        if (aligned === "valor_parcelas") {
          return json({ error: "valor_parcelas" }, 409);
        }
        if (!shownTotalAccepted()) {
          await loseCard(reservedCard.id, reservedCard.attempt_id);
          if (reservedCard.inserted) {
            await releasePixReservation(
              admin,
              reservedCard.id,
              reservedCard.attempt_id,
            );
          }
          return json({ error: "valor_parcelas" }, 409);
        }
        await reserveSplitsFor(
          reservedCard.house_fixed_cents,
          reservedCard.id,
        );
        amountCents = reservedAmountCents(reservedCard.amount_cents, amountCents);
        holdOpen = false;
        cardChargeId = reservedCard.id;
        await noteCardPayer(admin, user.id, savedCardId, cardChargeId);
        if (reservedCard.inserted && reservedCard.attempt_id) {
          attemptId = reservedCard.attempt_id;
        } else if (
          !reservedCard.provider_ref && reservedCard.lease_expired &&
          reservedCard.attempt_id
        ) {
          const dropped = await dropExpiredReservation(pagbank, admin, {
            chargeId: reservedCard.id,
            attemptId: reservedCard.attempt_id,
            billingType: reservedCard.billing_type,
            providerRef: reservedCard.provider_ref,
          });
          if (!dropped) {
            await loseCard(reservedCard.id, reservedCard.attempt_id);
            return json({ error: "pagamento em andamento" }, 409);
          }
          if (pointsRedeemed > 0) {
            const heldAgain = await holdPointRedemption(admin, {
              userId: user.id,
              idempotencyKey,
              grossCents,
              commissionBps,
              points: pointsRedeemed,
            });
            holdOpen = heldAgain.points > 0;
          }
          let again;
          try {
            again = await reserveCardCharge(admin, {
            groupId,
            userId: user.id,
            venueId: venue.id as string,
            amountCents,
            idempotencyKey,
            walletId: venue.pagbank_account_id as string,
            commissionBps,
            grossCents: grossForReserve,
            subsidyCents,
            pointsRedeemed,
            splitPercent,
            memberId: payingGuest ? seatMemberId : undefined,
          });
          } catch (error) {
            if (isSerializationConflict(error)) {
              await loseCard(reservedCard.id, reservedCard.attempt_id);
              return json({ error: "pagamento em andamento" }, 409);
            }
            throw error;
          }
          holdOpen = false;
          const coveredAgain = reservedAmountCents(again.amount_cents, amountCents);
          if (coveredAgain === 0 && pointsRedeemed > 0) {
            await loseCard(again.id, again.attempt_id);
            holdOpen = false;
            const settled = await settlePointsCovered(admin, again.id, billingType);
            return json(settled.body, settled.httpStatus);
          }
          const alignedAgain = await alignCardSplit(
            again.house_fixed_cents,
            coveredAgain,
            again.id,
            again.attempt_id,
          );
          if (alignedAgain === "valor_parcelas") {
            return json({ error: "valor_parcelas" }, 409);
          }
          if (!shownTotalAccepted()) {
            await loseCard(again.id, again.attempt_id);
            if (again.inserted) {
              await releasePixReservation(admin, again.id, again.attempt_id);
            }
            return json({ error: "valor_parcelas" }, 409);
          }
          amountCents = reservedAmountCents(again.amount_cents, amountCents);
          await noteCardPayer(admin, user.id, savedCardId, again.id);
          if (!again.inserted || !again.attempt_id) {
            await loseCard(again.id || reservedCard.id, again.attempt_id);
            return json({ error: "pagamento em andamento" }, 409);
          }
          attemptId = again.attempt_id;
          cardChargeId = again.id;
        } else {
          await loseCard(
            reservedCard.id,
            reservedCard.attempt_id,
          );
          return json({ error: "pagamento em andamento" }, 409);
        }
      }
      const capturedAlready = lostAttemptCompensation(authorized.status) ===
        "refund";
      status = authorized.status === "AUTHORIZED"
        ? "authorized"
        : capturedAlready
        ? "paid"
        : "pending";
      cardView = savedCardView(owned);
      const stored = await attachPixProvider(
        admin,
        cardChargeId,
        authorized.id,
        attemptId,
      );
      if (!stored || stored !== authorized.id) {
        await compensateLostPayment(pagbank, admin, {
          providerRef: authorized.id,
          status: authorized.status,
          chargeId: cardChargeId,
          attemptId,
          billingType: "CREDIT_CARD",
          chargedCents: plan.amountCents,
        });
        await releasePixReservation(admin, cardChargeId, attemptId);
        return json({ error: "pagamento em andamento" }, 409);
      }
      try {
        await rememberChargedTotal(admin, cardChargeId, plan);
      } catch (_error) {
        await loseCard(cardChargeId, attemptId);
        await releasePixReservation(admin, cardChargeId, attemptId);
        return json({ error: "pagamento em andamento" }, 409);
      }
      if (!capturedAlready && mayCredit && status === "authorized") {
        const held = await applyPaymentTransition(
          admin,
          cardChargeId,
          "authorized",
          false,
        );
        if (held.status !== "authorized") {
          await compensateLostPayment(pagbank, admin, {
            providerRef: stored,
            status: "AUTHORIZED",
            chargeId: cardChargeId,
            attemptId,
            billingType: "CREDIT_CARD",
            chargedCents: plan.amountCents,
          });
          return json({ error: "pagamento em andamento" }, 409);
        }
        try {
          const captured = await pagbank.capture(stored, plan.amountCents);
          status = captured.status === "CONFIRMED" ||
              captured.status === "RECEIVED"
            ? "paid"
            : "authorized";
        } catch (_captureError) {
          let refunded = false;
          try {
            await pagbank.refund(stored, plan.amountCents);
            refunded = true;
          } catch (_refundError) {
            await recordOrphanPayment(admin, {
              providerRef: stored,
              chargeId: cardChargeId,
              attemptId,
              billingType: "CREDIT_CARD",
              reason: "refund_failed",
            });
            status = "authorized";
          }
          if (refunded) {
            await applyPaymentTransition(
              admin,
              cardChargeId,
              "cancelled",
              false,
            );
            await deleteCompensatedCharge(admin, {
              chargeId: cardChargeId,
              attemptId,
              providerRef: stored,
            });
            return json({ error: "erro" }, 502);
          }
        }
      }
      const transition = await applyPaymentTransition(
        admin,
        cardChargeId,
        status,
        mayCredit && status === "paid",
      );
      status = transition.status;
      await finishCapturedCard({
        admin,
        pagbank,
        chargeId: cardChargeId,
        splitId: authorized.splitId,
        paid: mayCredit && status === "paid",
      });
      providerRef = stored;
      savedId = cardChargeId;
      } catch (error) {
        try {
          await loseCard(
            cardChargeId || existing?.id ||
              "00000000-0000-0000-0000-000000000000",
            attemptId || null,
          );
        } catch (_loseError) {
          // O erro original segue. A autorização órfã fica no registro do PagBank.
        }
        if (isSerializationConflict(error)) {
          return json({ error: "pagamento em andamento" }, 409);
        }
        throw error;
      }
    }

    return json({
      charge_id: savedId,
      status,
      provider_ref: providerRef,
      qr_code: qrCode,
      qr_code_base64: qrImage,
      billing_type: billingType,
      amount_cents: amountCents,
      ...(cardView ?? {}),
    });
  } catch (error) {
    if (error instanceof SplitExceedsNetError) {
      return json({ error: "split_excede_liquido" }, 422);
    }
    if (error instanceof DbRpcError && error.code === "PB409") {
      // A conta PagBank da casa mudou entre a leitura e a reserva.
      return json({ error: accountChangedMessage }, 409);
    }
    const failure = clientFailure(error, "create-charge");
    return json({
      ...failure.body,
      error: publicError(failure.body.error),
    }, failure.status);
  } finally {
    if (holdOpen && holdAdmin && holdKey) {
      try {
        await releasePointHold(holdAdmin, holdKey);
      } catch (_releaseError) {
        // O cron solta a reserva de pontos se esta chamada falhar.
      }
    }
  }
}

if (import.meta.main) {
  Deno.serve((req) => createCharge(req));
}

type ChargeDb = {
  from(...args: unknown[]): any;
  rpc(
    name: string,
    args: Record<string, unknown>,
  ): PromiseLike<{
    data: unknown;
    error: { code?: string; message?: string } | null;
  }>;
};

function findOwnedCard(
  admin: ChargeDb,
  userId: string,
  customerId: string,
  cardId: string,
): Promise<SavedCard | null> {
  return loadOwnedCard(admin, userId, customerId, cardId);
}

type ReservedPix = {
  id: string;
  status: string;
  provider_ref: string | null;
  billing_type: string;
  amount_cents: number;
  inserted: boolean;
  lease_expired: boolean;
  attempt_id: string | null;
  idempotency_key: string | null;
  split_percent: number | null;
  house_fixed_cents: number;
};

type SubsidyFields = {
  grossCents?: number | null;
  subsidyCents?: number;
  pointsRedeemed?: number;
  splitPercent?: number | null;
};

async function reservePixCharge(
  admin: ChargeDb,
  input: {
    groupId: string;
    userId: string;
    venueId: string;
    amountCents: number;
    idempotencyKey: string;
    walletId: string;
    commissionBps: number;
    memberId?: string;
  } & SubsidyFields,
): Promise<ReservedPix> {
  return retrySerialization(async () => {
    const guest = Boolean(input.memberId);
    const { data, error } = await admin.rpc(
      guest ? "reserve_guest_pix_charge" : "reserve_pix_charge",
      guest ? guestSeatReserveArgs(input) : {
        p_group_id: input.groupId,
        p_user_id: input.userId,
        p_venue_id: input.venueId,
        p_amount_cents: input.amountCents,
        p_idempotency_key: input.idempotencyKey,
        p_wallet_id: input.walletId,
        p_commission_bps: input.commissionBps,
        ...subsidyArgs(input),
      },
    );
    if (isSplitExceeded(error)) throw new SplitExceedsNetError();
    if (error) throw new DbRpcError(error.code ?? "");
    if (!data || typeof data !== "object") throw new Error("erro");
    return parseReserved(data as Record<string, unknown>);
  });
}

function parseReserved(row: Record<string, unknown>): ReservedPix {
  const id = typeof row.id === "string" ? row.id : "";
  if (!id) throw new Error("erro");
  return {
    id,
    status: typeof row.status === "string" ? row.status : "",
    provider_ref: typeof row.provider_ref === "string"
      ? row.provider_ref
      : null,
    billing_type: typeof row.billing_type === "string" ? row.billing_type : "",
    amount_cents: typeof row.amount_cents === "number" ? row.amount_cents : 0,
    inserted: row.inserted === true,
    lease_expired: row.lease_expired === true,
    attempt_id: typeof row.attempt_id === "string" ? row.attempt_id : null,
    idempotency_key: typeof row.idempotency_key === "string"
      ? row.idempotency_key
      : null,
    split_percent: numberOrNull(row.split_percent),
    house_fixed_cents: numberOrNull(row.house_fixed_cents) ?? -1,
  };
}

async function reserveCardCharge(
  admin: ChargeDb,
  input: {
    groupId: string;
    userId: string;
    venueId: string;
    amountCents: number;
    idempotencyKey: string;
    walletId: string;
    commissionBps: number;
    memberId?: string;
  } & SubsidyFields,
): Promise<ReservedPix> {
  return retrySerialization(async () => {
    const guest = Boolean(input.memberId);
    const { data, error } = await admin.rpc(
      guest ? "reserve_guest_card_charge" : "reserve_card_charge",
      guest ? guestSeatReserveArgs(input) : {
        p_group_id: input.groupId,
        p_user_id: input.userId,
        p_venue_id: input.venueId,
        p_amount_cents: input.amountCents,
        p_idempotency_key: input.idempotencyKey,
        p_wallet_id: input.walletId,
        p_commission_bps: input.commissionBps,
        ...subsidyArgs(input),
      },
    );
    if (isSplitExceeded(error)) throw new SplitExceedsNetError();
    if (error) throw new DbRpcError(error.code ?? "");
    if (!data || typeof data !== "object") throw new Error("erro");
    return parseReserved(data as Record<string, unknown>);
  });
}

class SplitExceedsNetError extends Error {
  constructor() {
    super("split_excede_liquido");
    this.name = "SplitExceedsNetError";
  }
}

function isSplitExceeded(
  error: { code?: string; message?: string } | null,
): boolean {
  return Boolean(error?.message?.includes("split_excede_liquido"));
}

async function attachPixProvider(
  admin: ChargeDb,
  chargeId: string,
  providerRef: string,
  attemptId: string | null,
): Promise<string | null> {
  const { data, error } = await admin.rpc("attach_pix_provider", {
    p_charge_id: chargeId,
    p_provider_ref: providerRef,
    p_attempt_id: attemptId,
  });
  if (error) throw new Error("erro");
  return typeof data === "string" && data.length > 0 ? data : null;
}

type PixHold = {
  posted_idempotency_key: string | null;
  pix_expires_at: string | null;
  created_at: string | null;
  pix_key_generation: number;
};

async function readPixHold(admin: ChargeDb, chargeId: string): Promise<PixHold> {
  const { data, error } = await admin
    .from("payment_charges")
    .select(
      "posted_idempotency_key, pix_expires_at, created_at, pix_key_generation",
    )
    .eq("id", chargeId)
    .maybeSingle();
  if (error || !data) {
    return {
      posted_idempotency_key: null,
      pix_expires_at: null,
      created_at: null,
      pix_key_generation: 0,
    };
  }
  const row = data as Record<string, unknown>;
  const generation = Number(row.pix_key_generation);
  return {
    posted_idempotency_key: typeof row.posted_idempotency_key === "string"
      ? row.posted_idempotency_key
      : null,
    pix_expires_at: typeof row.pix_expires_at === "string"
      ? row.pix_expires_at
      : null,
    pix_key_generation: Number.isInteger(generation) && generation >= 0
      ? generation
      : 0,
    created_at: typeof row.created_at === "string" ? row.created_at : null,
  };
}

async function stampPixPost(
  admin: ChargeDb,
  chargeId: string,
  attemptId: string | null,
  key: string,
  expiresAt: string,
): Promise<{ posted_idempotency_key: string; pix_expires_at: string } | null> {
  const { data, error } = await admin.rpc("stamp_pix_post", {
    p_charge_id: chargeId,
    p_attempt_id: attemptId,
    p_key: key,
    p_expires_at: expiresAt,
  });
  if (error || !data || typeof data !== "object") return null;
  const row = data as Record<string, unknown>;
  const stored = typeof row.posted_idempotency_key === "string"
    ? row.posted_idempotency_key
    : "";
  const expires = typeof row.pix_expires_at === "string" ? row.pix_expires_at : "";
  if (!stored || !expires) return null;
  return { posted_idempotency_key: stored, pix_expires_at: expires };
}

function laterPixExpiry(stamped: string, returned: string): string {
  const left = Date.parse(stamped);
  const right = Date.parse(returned);
  if (!Number.isFinite(right)) return stamped;
  if (!Number.isFinite(left)) return returned;
  return right > left ? returned : stamped;
}

async function releasePixReservation(
  admin: ChargeDb,
  chargeId: string,
  attemptId: string | null,
): Promise<void> {
  const { error } = await admin.rpc("release_pix_reservation", {
    p_charge_id: chargeId,
    p_attempt_id: attemptId,
  });
  if (error) throw new Error("erro");
}

async function releaseExpiredPixReservation(
  admin: ChargeDb,
  chargeId: string,
  attemptId: string | null,
): Promise<boolean> {
  const { data, error } = await admin.rpc("release_expired_pix_reservation", {
    p_charge_id: chargeId,
    p_attempt_id: attemptId,
  });
  if (error) throw new Error("erro");
  return data === true;
}

async function clearPixProviderRef(
  admin: ChargeDb,
  chargeId: string,
  providerRef: string,
): Promise<string | null> {
  const { data, error } = await admin.rpc("clear_pix_provider_ref", {
    p_charge_id: chargeId,
    p_provider_ref: providerRef,
  });
  if (error) throw new Error("erro");
  return typeof data === "string" && data.length > 0 ? data : null;
}

async function deleteCompensatedCharge(
  admin: ChargeDb,
  input: { chargeId: string; attemptId: string | null; providerRef: string },
): Promise<void> {
  const { error } = await admin.rpc("delete_compensated_charge", {
    p_charge_id: input.chargeId,
    p_attempt_id: input.attemptId,
    p_provider_ref: input.providerRef,
  });
  if (error) throw new Error("erro");
}

async function recordOrphanPayment(
  admin: ChargeDb,
  input: {
    providerRef: string;
    chargeId: string;
    attemptId: string | null;
    billingType: string;
    reason: string;
  },
): Promise<void> {
  const { error } = await admin.rpc("record_orphan_payment", {
    p_provider_ref: input.providerRef,
    p_charge_id: input.chargeId,
    p_attempt_id: input.attemptId,
    p_billing_type: input.billingType,
    p_reason: input.reason,
  });
  if (error) throw new Error("erro");
}

async function paymentOrGone(
  pagbank: PagBankProvider,
  paymentId: string,
): Promise<Record<string, unknown>> {
  try {
    return await pagbank.readPayment(paymentId);
  } catch (error) {
    if (providerStatus(error) === 404) {
      return { id: paymentId, deleted: true, status: "DELETED" };
    }
    throw error;
  }
}

async function dropExpiredReservation(
  pagbank: PagBankProvider,
  admin: ChargeDb,
  input: {
    chargeId: string;
    attemptId: string | null;
    billingType: string;
    providerRef?: string | null;
  },
): Promise<boolean> {
  const stored = pagbankOrderOrChargeId(input.providerRef ?? "");
  let remote: Awaited<ReturnType<PagBankProvider["findByExternalReference"]>> =
    null;
  if (stored) {
    try {
      remote = await pagbank.findByExternalReference(stored);
    } catch (_error) {
      return false;
    }
  } else {
    const hold = await readPixHold(admin, input.chargeId);
    if (
      !pixReleaseDue({
        pixExpiresAt: hold.pix_expires_at,
        createdAt: hold.created_at,
        nowMs: Date.now(),
        billingType: input.billingType,
      })
    ) {
      return false;
    }
  }
  if (remote && !providerPaymentGone(remote)) {
    if (lostAttemptCompensation(remote.status) === "refund") return false;
    const gone = await pagbank.cancelPaymentConfirmed(remote.id);
    if (!gone) {
      await recordOrphanPayment(admin, {
        providerRef: remote.id,
        chargeId: input.chargeId,
        attemptId: input.attemptId,
        billingType: remote.billingType || input.billingType,
        reason: "cancel_failed",
      });
      return false;
    }
  }
  return await releaseExpiredPixReservation(
    admin,
    input.chargeId,
    input.attemptId,
  );
}

async function compensateLostPayment(
  pagbank: PagBankProvider,
  admin: ChargeDb,
  input: {
    providerRef: string;
    status: string;
    chargeId: string;
    attemptId: string | null;
    billingType: string;
    chargedCents?: number;
  },
): Promise<void> {
  const action = lostAttemptCompensation(input.status);
  if (action === "none") return;
  const cents = input.chargedCents ?? 0;
  try {
    if (action === "refund") await pagbank.refund(input.providerRef, cents);
    else await pagbank.cancelAuthorization(input.providerRef, cents);
  } catch (error) {
    if (providerStatus(error) === 404) return;
    await recordOrphanPayment(admin, {
      providerRef: input.providerRef,
      chargeId: input.chargeId,
      attemptId: input.attemptId,
      billingType: input.billingType,
      reason: action === "refund" ? "refund_failed" : "cancel_failed",
    });
  }
}

async function rememberChargedTotal(
  admin: ChargeDb,
  chargeId: string,
  plan: InstallmentCharge,
): Promise<void> {
  const { error } = await admin.from("payment_charges").update({
    charged_amount_cents: plan.amountCents,
    buyer_interest_cents: plan.buyerInterestCents,
  }).eq("id", chargeId);
  if (error) throw new Error("erro");
}

async function groupClosedForCredit(
  admin: ChargeDb,
  group: {
    id: string;
    cancelled_at: string | null;
    confirmed_at?: string | null;
    closed_at: string | null;
    closes_at?: string | null;
    total_spots: number;
    minimum_spots: number;
  },
): Promise<boolean> {
  const filled = await filledSpots(admin, group.id);
  return bandConfirmed(group, filled);
}

async function filledSpots(
  admin: ChargeDb,
  groupId: string,
): Promise<number> {
  const { count } = await admin
    .from("group_members")
    .select("id", { count: "exact", head: true })
    .eq("group_id", groupId)
    .neq("attendance", "cancelled");
  return count ?? 0;
}

function reservedAmountCents(value: unknown, fallback: number): number {
  if (typeof value === "number" && Number.isInteger(value) && value >= 0) {
    return value;
  }
  return fallback;
}

async function playerPayableCents(
  admin: ChargeDb,
  groupId: string,
  userId: string,
  points: number,
): Promise<number | null> {
  const quoted = await admin.rpc("player_payable_cents", {
    p_group_id: groupId,
    p_user_id: userId,
    p_points: points,
  });
  if (quoted.error || typeof quoted.data !== "number") return null;
  return quoted.data;
}

async function settlePointsCovered(
  admin: ChargeDb,
  chargeId: string,
  billingType: string,
): Promise<{ body: Record<string, unknown>; httpStatus: number }> {
  const settled = await admin.rpc("settle_points_covered_charge", {
    p_charge_id: chargeId,
  });
  if (settled.error || !settled.data || typeof settled.data !== "object") {
    throw new Error("erro");
  }
  const row = settled.data as Record<string, unknown>;
  const status = typeof row.status === "string" ? row.status : "";
  if (!status) throw new Error("erro");
  const paid = status === "paid";
  return {
    httpStatus: paid ? 200 : 409,
    body: {
      charge_id: chargeId,
      status,
      provider_ref: null,
      qr_code: "",
      qr_code_base64: null,
      billing_type: billingType,
      amount_cents: numberOrNull(row.amount_cents) ?? 0,
      points_only: paid && row.points_only === true,
    },
  };
}

function requestedPoints(value: unknown): number {
  if (typeof value !== "number" || !Number.isInteger(value) || value < 0) {
    return 0;
  }
  return value;
}

function numberOrNull(value: unknown): number | null {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string" && value.trim() !== "") {
    const parsed = Number(value);
    return Number.isFinite(parsed) ? parsed : null;
  }
  return null;
}

function guestSeatReserveArgs(input: {
  groupId: string;
  userId: string;
  memberId?: string;
  venueId: string;
  amountCents: number;
  idempotencyKey: string;
  walletId: string;
  commissionBps: number;
}): Record<string, unknown> {
  return {
    p_group_id: input.groupId,
    p_user_id: input.userId,
    p_member_id: input.memberId,
    p_venue_id: input.venueId,
    p_amount_cents: input.amountCents,
    p_idempotency_key: input.idempotencyKey,
    p_wallet_id: input.walletId,
    p_commission_bps: input.commissionBps,
  };
}

function subsidyArgs(input: SubsidyFields): Record<string, unknown> {
  if (!input.subsidyCents) return {};
  return {
    p_gross_amount_cents: input.grossCents,
    p_subsidy_cents: input.subsidyCents,
    p_points_redeemed: input.pointsRedeemed ?? 0,
    p_split_percent: input.splitPercent,
  };
}

type HeldPoints = {
  points: number;
  chargedCents: number;
  subsidyCents: number;
  grossCents: number;
  houseNetCents: number | null;
  splitPercent: number | null;
  pointsOnly: boolean;
};

async function holdPointRedemption(
  admin: ChargeDb,
  input: {
    userId: string;
    idempotencyKey: string;
    grossCents: number;
    commissionBps: number;
    points: number;
  },
): Promise<HeldPoints> {
  const { data, error } = await admin.rpc("hold_point_redemption", {
    p_user_id: input.userId,
    p_idempotency_key: input.idempotencyKey,
    p_gross: input.grossCents,
    p_commission_bps: input.commissionBps,
    p_points: input.points,
  });
  if (error || !data || typeof data !== "object") throw new Error("erro");
  const row = data as Record<string, unknown>;
  return {
    points: numberOrNull(row.points) ?? 0,
    chargedCents: numberOrNull(row.charged_cents) ?? 0,
    subsidyCents: numberOrNull(row.subsidy_cents) ?? 0,
    grossCents: numberOrNull(row.gross_cents) ?? 0,
    houseNetCents: numberOrNull(row.house_net_cents),
    splitPercent: numberOrNull(row.split_percent),
    pointsOnly: row.points_only === true,
  };
}

async function releasePointHold(
  admin: ChargeDb,
  idempotencyKey: string,
): Promise<void> {
  const { error } = await admin.rpc("release_point_hold", {
    p_idempotency_key: idempotencyKey,
  });
  if (error) throw new Error("erro");
}

async function noteCardPayer(
  admin: ChargeDb,
  userId: string,
  cardId: string,
  chargeId: string,
): Promise<void> {
  const { data } = await admin.rpc("saved_card_holder_status", {
    p_user_id: userId,
    p_card_id: cardId,
  });
  const status = data === "matched" || data === "mismatch" ? data : "unverified";
  await admin.rpc("record_payer_document_status", {
    p_charge_id: chargeId,
    p_status: status,
  });
  await admin.rpc("copy_saved_card_payer", {
    p_charge_id: chargeId,
    p_user_id: userId,
    p_card_id: cardId,
  });
}

/// Chave do cliente. Não pode parecer um id da PagBank: a conciliação
/// antiga lia esse texto como charge_id.
function clientIdempotencyKeyAllowed(key: string): boolean {
  if (!/^[A-Za-z0-9][A-Za-z0-9_-]{7,199}$/.test(key)) return false;
  return !key.startsWith("ORDE_") && !key.startsWith("CHAR_");
}
