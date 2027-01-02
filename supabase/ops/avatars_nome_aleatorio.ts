// Migra as fotos de perfil de <uid>/avatar.jpg para <uid>/<32 hex>.jpg e
// varre o bucket avatars inteiro atrás do que ainda estiver no nome antigo.
//
// Fase 1 do bucket avatars (supabase/migrations/20270101160000_avatars_random_object_names.sql).
// Roda à mão, com a service role, só depois de a migration estar no remoto e
// com o ok do Nícolas. Sem --apply, só simula e lista; nada é gravado nem
// apagado.
//
//   SUPABASE_URL=https://eujlhicairvksvmssruz.supabase.co \
//   SUPABASE_SERVICE_ROLE_KEY=... \
//   deno run --allow-net --allow-env supabase/ops/avatars_nome_aleatorio.ts [--apply] [--so-varrer]
//
// Para cada perfil com avatar_url no formato legado:
// 1. baixa <uid>/avatar.jpg;
// 2. sobe em <uid>/<32 hex>.jpg (sem upsert);
// 3. grava o novo avatar_url (o guard aceita só a pasta do próprio perfil e
//    o trigger copia para group_members.profile_avatar_url);
// 4. apaga <uid>/avatar.jpg e confere a resposta.
// Cada passo confere a resposta. Se algo falhar, o perfil fica com a URL
// antiga (ou a nova, se só o DELETE falhou) e a falha entra no resumo.
//
// No fim, lista o bucket inteiro (todas as pastas, não só perfis com
// avatar_url antigo) e mostra cada */avatar.jpg que sobrou, inclusive de
// conta sem avatar_url ou excluída. A fase 2 usa essa lista.
//
// Fase 2: --apagar-sobras (só com --apply) apaga cada */avatar.jpg que
// sobrou e que nenhum perfil usa mais. A fila de limpeza (RPC
// avatar_cleanup_pending, criada pela
// supabase/migrations/20270102120000_avatar_cleanup_queue_group_creator.sql)
// é sempre listada; com --apply, a pasta <uid>/ de cada pedido pendente é
// esvaziada e o pedido marcado com avatar_cleanup_done. Antes dessa
// migration a RPC não existe e a fila é pulada.
// --so-varrer só lê: lista a fila e as sobras, nunca esvazia pastas da fila,
// e é recusado junto com --apply ou --apagar-sobras.

import { planAvatarRun } from "../functions/_shared/avatar_run_plan.ts";

const base = Deno.env.get("SUPABASE_URL") ?? "";
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const plan = planAvatarRun(Deno.args);
if (plan.error) {
  console.error(plan.error);
  Deno.exit(2);
}
const apply = plan.apply;
const onlyScan = !plan.migrate;
const dropLeftovers = plan.dropLeftovers;
if (!base || !key) {
  console.error("Defina SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY.");
  Deno.exit(2);
}

const headers = { apikey: key, Authorization: `Bearer ${key}` };
const legacy = /\/avatars\/([0-9a-f-]{36})\/avatar\.jpg(\?v=[0-9]{1,16})?$/;
const failures: string[] = [];

type Outcome = { ok: boolean; message: string };

function randomName(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("") +
    ".jpg";
}

async function deleteObject(path: string): Promise<Outcome> {
  const res = await fetch(`${base}/storage/v1/object/avatars/${path}`, {
    method: "DELETE",
    headers,
  });
  await res.body?.cancel();
  return res.ok
    ? { ok: true, message: "apagado" }
    : { ok: false, message: `DELETE ${res.status}` };
}

async function legacyProfiles(): Promise<{ id: string; avatar_url: string }[]> {
  const rows: { id: string; avatar_url: string }[] = [];
  for (let from = 0;; from += 1000) {
    const res = await fetch(
      `${base}/rest/v1/profiles?select=id,avatar_url&avatar_url=like.*%2Favatar.jpg*&order=id`,
      { headers: { ...headers, Range: `${from}-${from + 999}` } },
    );
    if (!res.ok) throw new Error(`profiles: ${res.status}`);
    const page = await res.json();
    rows.push(...page);
    if (page.length < 1000) return rows;
  }
}

async function migrate(id: string): Promise<Outcome> {
  const from = `${id}/avatar.jpg`;
  const name = randomName();
  const download = await fetch(
    `${base}/storage/v1/object/authenticated/avatars/${from}`,
    { headers },
  );
  if (!download.ok) {
    await download.body?.cancel();
    return { ok: false, message: `sem arquivo (${download.status})` };
  }
  const bytes = new Uint8Array(await download.arrayBuffer());
  if (!apply) {
    return { ok: true, message: `moveria para <novo nome> (${bytes.length} bytes)` };
  }
  const upload = await fetch(
    `${base}/storage/v1/object/avatars/${id}/${name}`,
    {
      method: "POST",
      headers: {
        ...headers,
        "Content-Type": "image/jpeg",
        "x-upsert": "false",
        "cache-control": "3600",
      },
      body: bytes,
    },
  );
  await upload.body?.cancel();
  if (!upload.ok) return { ok: false, message: `upload ${upload.status}` };
  const next = `${base}/storage/v1/object/public/avatars/${id}/${name}`;
  const patch = await fetch(`${base}/rest/v1/profiles?id=eq.${id}`, {
    method: "PATCH",
    headers: {
      ...headers,
      "Content-Type": "application/json",
      Prefer: "return=representation",
    },
    body: JSON.stringify({ avatar_url: next }),
  });
  const rows = patch.ok ? await patch.json() : (await patch.body?.cancel(), []);
  if (!patch.ok || rows[0]?.avatar_url !== next) {
    const undo = await deleteObject(`${id}/${name}`);
    return {
      ok: false,
      message: `perfil não aceitou (${patch.status}); objeto novo: ${undo.message}`,
    };
  }
  const removed = await deleteObject(from);
  if (!removed.ok) {
    return {
      ok: false,
      message: `perfil migrado, mas o antigo ficou (${removed.message})`,
    };
  }
  return { ok: true, message: "movida e antigo apagado" };
}

type Listed = { name: string; id: string | null };

async function list(prefix: string): Promise<Listed[]> {
  const out: Listed[] = [];
  for (let offset = 0;; offset += 1000) {
    const res = await fetch(`${base}/storage/v1/object/list/avatars`, {
      method: "POST",
      headers: { ...headers, "Content-Type": "application/json" },
      body: JSON.stringify({ prefix, limit: 1000, offset }),
    });
    if (!res.ok) throw new Error(`list ${prefix || "/"}: ${res.status}`);
    const page: Listed[] = await res.json();
    out.push(...page);
    if (page.length < 1000) return out;
  }
}

/// Varre todas as pastas do bucket. Pasta aparece com id nulo.
async function leftovers(): Promise<string[]> {
  const found: string[] = [];
  for (const folder of await list("")) {
    if (folder.id !== null) continue;
    for (const file of await list(`${folder.name}/`)) {
      if (file.id !== null && file.name === "avatar.jpg") {
        found.push(`${folder.name}/avatar.jpg`);
      }
    }
  }
  return found;
}

if (!onlyScan) {
  const profiles = (await legacyProfiles()).filter((row) =>
    legacy.test(row.avatar_url)
  );
  console.log(
    `${profiles.length} perfis no formato legado. ${
      apply ? "Aplicando." : "Simulação (use --apply)."
    }`,
  );
  for (const row of profiles) {
    const outcome = await migrate(row.id);
    console.log(`${outcome.ok ? "ok   " : "FALHA"} ${row.id}: ${outcome.message}`);
    if (!outcome.ok) failures.push(`${row.id}: ${outcome.message}`);
  }
}

const rest = await leftovers();
console.log(`\nVarredura do bucket: ${rest.length} objeto(s) */avatar.jpg restante(s).`);
for (const path of rest) console.log(`  ${path}`);

/// Perfil que ainda aponta para <uid>/avatar.jpg não perde o arquivo aqui.
async function stillReferenced(path: string): Promise<boolean> {
  const id = path.split("/")[0];
  const res = await fetch(
    `${base}/rest/v1/profiles?select=id&id=eq.${id}&avatar_url=like.*%2Favatar.jpg*`,
    { headers },
  );
  if (!res.ok) throw new Error(`profiles ${id}: ${res.status}`);
  return (await res.json()).length > 0;
}

if (dropLeftovers && rest.length > 0) {
  if (!apply) {
    console.log("--apagar-sobras só apaga com --apply. Simulação:");
  }
  for (const path of rest) {
    if (await stillReferenced(path)) {
      console.log(`  mantido (perfil ainda usa) ${path}`);
      failures.push(`${path}: perfil ainda usa avatar.jpg`);
      continue;
    }
    if (!apply) {
      console.log(`  apagaria ${path}`);
      continue;
    }
    const outcome = await deleteObject(path);
    console.log(`${outcome.ok ? "ok   " : "FALHA"} ${path}: ${outcome.message}`);
    if (!outcome.ok) failures.push(`${path}: ${outcome.message}`);
  }
}

type Pending = { user_id: string; queued_at: string };

async function pendingCleanups(): Promise<Pending[] | null> {
  const res = await fetch(`${base}/rest/v1/rpc/avatar_cleanup_pending`, {
    method: "POST",
    headers: { ...headers, "Content-Type": "application/json" },
    body: JSON.stringify({ p_limit: 1000 }),
  });
  if (res.status === 404) {
    await res.body?.cancel();
    return null;
  }
  if (!res.ok) throw new Error(`avatar_cleanup_pending: ${res.status}`);
  return await res.json();
}

async function cleanFolder(userId: string): Promise<Outcome> {
  const files = (await list(`${userId}/`)).filter((file) => file.id !== null);
  for (const file of files) {
    const removed = await deleteObject(`${userId}/${file.name}`);
    if (!removed.ok) return removed;
  }
  const done = await fetch(`${base}/rest/v1/rpc/avatar_cleanup_done`, {
    method: "POST",
    headers: { ...headers, "Content-Type": "application/json" },
    body: JSON.stringify({ p_user_id: userId }),
  });
  await done.body?.cancel();
  if (!done.ok) return { ok: false, message: `avatar_cleanup_done ${done.status}` };
  return { ok: true, message: `${files.length} arquivo(s) apagado(s), fila marcada` };
}

const queue = await pendingCleanups();
if (queue === null) {
  console.log("\nFila de limpeza: RPC ausente (fase 2 ainda não aplicada).");
} else {
  console.log(`\nFila de limpeza: ${queue.length} pasta(s) pendente(s).`);
  for (const row of queue) {
    if (!plan.cleanQueue) {
      console.log(`  limparia ${row.user_id} (pedido em ${row.queued_at})`);
      continue;
    }
    const outcome = await cleanFolder(row.user_id);
    console.log(`${outcome.ok ? "ok   " : "FALHA"} ${row.user_id}: ${outcome.message}`);
    if (!outcome.ok) failures.push(`${row.user_id}: ${outcome.message}`);
  }
}
if (failures.length > 0) {
  console.log(`\n${failures.length} falha(s):`);
  for (const line of failures) console.log(`  ${line}`);
}
Deno.exit(failures.length > 0 ? 1 : 0);
