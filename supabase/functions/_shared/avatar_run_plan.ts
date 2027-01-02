// Modo do script supabase/ops/avatars_nome_aleatorio.ts, separado para teste.
//
// --so-varrer só lê: lista o bucket e a fila de limpeza, não migra, não
// apaga sobras e nunca esvazia pastas da fila. Combinar com --apply ou
// --apagar-sobras é recusado, para ninguém esvaziar a fila achando que
// estava só conferindo.

export type AvatarRunPlan = {
  apply: boolean;
  migrate: boolean;
  dropLeftovers: boolean;
  cleanQueue: boolean;
  error: string | null;
};

export function planAvatarRun(args: readonly string[]): AvatarRunPlan {
  const apply = args.includes("--apply");
  const onlyScan = args.includes("--so-varrer");
  const dropLeftovers = args.includes("--apagar-sobras");
  if (onlyScan && (apply || dropLeftovers)) {
    return {
      apply: false,
      migrate: false,
      dropLeftovers: false,
      cleanQueue: false,
      error: "--so-varrer só lê: não combine com --apply nem --apagar-sobras.",
    };
  }
  return {
    apply,
    migrate: !onlyScan,
    dropLeftovers,
    cleanQueue: apply && !onlyScan,
    error: null,
  };
}
