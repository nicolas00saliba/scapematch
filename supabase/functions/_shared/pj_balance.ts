// Alerta diário da comissão já liberada da custódia.
// O número vem de platform_released_commission_cents, não da PagBank.
// Não liga PAGBANK_CAC_TRANSFERS e não pede transferência.

import { captureOpsAlert, type OpsEnv, type OpsFetch } from "./sentry_ops.ts";

/// Chave do alerta diário pagbank-balance low_balance. Só o valor `on` liga.
/// Qualquer outra coisa, inclusive vazio ou ausente, deixa o alerta desligado.
/// Em 09/12 o Nícolas pediu para desligar: o número comparado é a comissão já
/// liberada da custódia (R$ 0), não o saldo bancário, e o alerta disparava todo
/// dia contra o limite de R$ 1.000. Para religar, basta criar o segredo
/// PJ_BALANCE_ALERT=on nas Edge Functions; o código continua no lugar.
export const pjBalanceAlertSetting = "PJ_BALANCE_ALERT";

export function pjBalanceAlertEnabled(
  env: { get(name: string): string | undefined },
): boolean {
  try {
    return (env.get(pjBalanceAlertSetting) ?? "").trim().toLowerCase() === "on";
  } catch {
    return false;
  }
}

export const defaultLowBalanceAlertCents = 100_000;

/// Abaixo do limite alerta. No limite e acima, não.
export function shouldAlertLowBalance(
  availableCents: number,
  limitCents: number,
): boolean {
  if (!Number.isInteger(availableCents)) return false;
  if (!Number.isInteger(limitCents) || limitCents < 0) return false;
  return availableCents < limitCents;
}

export function lowBalanceLimit(value: unknown): number {
  const parsed = typeof value === "number" ? value : Number(value);
  if (!Number.isInteger(parsed) || parsed < 0 || parsed > 1_000_000_000) {
    return defaultLowBalanceAlertCents;
  }
  return parsed;
}

/// O corpo do alerta é só escopo e código. O saldo não entra no log.
export async function alertLowPjBalance(input: {
  env: OpsEnv;
  fetchFn: OpsFetch;
  availableCents: number;
  limitCents: number;
}): Promise<boolean> {
  if (!shouldAlertLowBalance(input.availableCents, input.limitCents)) {
    return false;
  }
  await captureOpsAlert(input.env, input.fetchFn, {
    scope: "pagbank-balance",
    code: "low_balance",
  });
  return true;
}
