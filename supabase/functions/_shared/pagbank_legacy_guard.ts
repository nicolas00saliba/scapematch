// Limite e deduplicação das consultas do aviso antigo da PagBank.
//
// O aviso antigo não tem assinatura. Qualquer pessoa pode mandar um POST com
// um código no formato certo e fazer a função consultar a PagBank com a
// credencial da conta. Este guarda põe um teto nessa consulta:
//   - o mesmo código dentro da janela não consulta de novo (devolve a mesma
//     resposta; PagBank repete o aviso só depois de horas);
//   - cada IP faz poucas consultas por janela;
//   - a instância toda faz poucas consultas por janela e poucas ao mesmo tempo.
//
// Escolha: memória da instância, sem tabela. O Supabase roda várias instâncias
// da função e cada uma tem o próprio contador, então o teto real é
// (instâncias x limite). Para este caminho isso basta: o tráfego legítimo é
// de um ou dois IPs da PagBank em ritmo de poucos avisos por hora, e o código
// só chega à consulta depois de passar no formato 6-12-12-6 em hexadecimal.
// Uma tabela daria um teto global, mas faria cada POST anônimo escrever no
// banco, o que é pior que o problema. Acima do limite a resposta é 429, e a
// PagBank repete o aviso mais tarde.

import type { LegacyResult } from "./pagbank_legacy_notice.ts";

export type GuardOptions = {
  codeWindowMs: number;
  windowMs: number;
  perIp: number;
  global: number;
  maxInFlight: number;
  maxEntries: number;
};

export const defaultGuardOptions: GuardOptions = {
  codeWindowMs: 5 * 60_000,
  windowMs: 60_000,
  perIp: 6,
  global: 30,
  maxInFlight: 3,
  maxEntries: 500,
};

export type LimitedBy = "ip" | "global" | "busy";

type Entry = {
  at: number;
  result?: LegacyResult;
  pending?: Promise<LegacyResult>;
};

export const rateLimited: LegacyResult = {
  status: 429,
  body: { error: "rate_limited" },
};

export class LegacyGuard {
  readonly #options: GuardOptions;
  readonly #now: () => number;
  readonly #codes = new Map<string, Entry>();
  readonly #ips = new Map<string, number[]>();
  #global: number[] = [];
  #inFlight = 0;

  constructor(
    options: Partial<GuardOptions> = {},
    now: () => number = Date.now,
  ) {
    this.#options = { ...defaultGuardOptions, ...options };
    this.#now = now;
  }

  /// `work` só roda se o código é novo na janela e os limites deixam.
  run(
    ip: string | null,
    code: string,
    work: () => Promise<LegacyResult>,
    onLimited: (by: LimitedBy) => void = () => {},
  ): Promise<LegacyResult> {
    const now = this.#now();
    const opt = this.#options;
    this.#prune(now);

    const known = this.#codes.get(code);
    if (known && now - known.at < opt.codeWindowMs) {
      if (known.pending) return known.pending;
      if (known.result) return Promise.resolve(known.result);
    }

    const key = ip ?? "unknown";
    const ipHits = this.#recent(this.#ips.get(key), now);
    if (ipHits.length >= opt.perIp) {
      onLimited("ip");
      return Promise.resolve(rateLimited);
    }
    this.#global = this.#recent(this.#global, now);
    if (this.#global.length >= opt.global) {
      onLimited("global");
      return Promise.resolve(rateLimited);
    }
    if (this.#inFlight >= opt.maxInFlight) {
      onLimited("busy");
      return Promise.resolve(rateLimited);
    }

    ipHits.push(now);
    this.#ips.set(key, ipHits);
    this.#global.push(now);
    this.#inFlight++;
    const entry: Entry = { at: now };
    const pending = work().then(
      (result) => {
        entry.result = result;
        entry.pending = undefined;
        return result;
      },
      (error) => {
        this.#codes.delete(code);
        throw error;
      },
    ).finally(() => {
      this.#inFlight--;
    });
    entry.pending = pending;
    this.#codes.set(code, entry);
    return pending;
  }

  #recent(hits: number[] | undefined, now: number): number[] {
    return (hits ?? []).filter((at) => now - at < this.#options.windowMs);
  }

  #prune(now: number): void {
    const opt = this.#options;
    for (const [code, entry] of this.#codes) {
      if (!entry.pending && now - entry.at >= opt.codeWindowMs) {
        this.#codes.delete(code);
      }
    }
    for (const [key, hits] of this.#ips) {
      const fresh = this.#recent(hits, now);
      if (fresh.length === 0) this.#ips.delete(key);
      else this.#ips.set(key, fresh);
    }
    while (this.#codes.size > opt.maxEntries) {
      const oldest = this.#codes.keys().next().value;
      if (oldest === undefined) break;
      this.#codes.delete(oldest);
    }
    while (this.#ips.size > opt.maxEntries) {
      const oldest = this.#ips.keys().next().value;
      if (oldest === undefined) break;
      this.#ips.delete(oldest);
    }
  }
}

/// Uma instância por isolate da função.
export const legacyGuard = new LegacyGuard();
