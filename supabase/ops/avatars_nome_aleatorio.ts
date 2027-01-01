// Migra as fotos de perfil de <uid>/avatar.jpg para <uid>/<32 hex>.jpg.
//
// Fase 1 do bucket avatars (supabase/migrations/20270101160000_avatars_random_object_names.sql).
// Roda à mão, com a service role, só depois de a migration estar no remoto e
// com o ok do Nícolas. Sem --apply, só lista o que faria.
//
//   SUPABASE_URL=https://eujlhicairvksvmssruz.supabase.co \
//   SUPABASE_SERVICE_ROLE_KEY=... \
//   deno run --allow-net --allow-env supabase/ops/avatars_nome_aleatorio.ts [--apply]
//
// Para cada perfil com avatar_url no formato legado:
// 1. baixa <uid>/avatar.jpg;
// 2. sobe em <uid>/<32 hex>.jpg (sem upsert);
// 3. grava o novo avatar_url (o guard aceita só a pasta do próprio perfil e
//    o trigger copia para group_members.profile_avatar_url);
// 4. apaga <uid>/avatar.jpg.
// Se um passo falhar, o perfil fica com a URL antiga e o script segue.

const base = Deno.env.get("SUPABASE_URL") ?? "";
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const apply = Deno.args.includes("--apply");
if (!base || !key) {
  console.error("Defina SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY.");
  Deno.exit(2);
}

const headers = { apikey: key, Authorization: `Bearer ${key}` };
const legacy = /\/avatars\/([0-9a-f-]{36})\/avatar\.jpg(\?v=[0-9]{1,16})?$/;

function randomName(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("") +
    ".jpg";
}

async function legacyProfiles(): Promise<{ id: string; avatar_url: string }[]> {
  const url =
    `${base}/rest/v1/profiles?select=id,avatar_url&avatar_url=like.*%2Favatar.jpg*`;
  const res = await fetch(url, { headers });
  if (!res.ok) throw new Error(`profiles: ${res.status}`);
  return await res.json();
}

async function migrate(id: string): Promise<string> {
  const from = `${id}/avatar.jpg`;
  const name = randomName();
  const download = await fetch(
    `${base}/storage/v1/object/authenticated/avatars/${from}`,
    { headers },
  );
  if (!download.ok) return `sem arquivo (${download.status})`;
  const bytes = new Uint8Array(await download.arrayBuffer());
  if (!apply) return `moveria para ${id}/${name} (${bytes.length} bytes)`;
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
  if (!upload.ok) return `upload falhou (${upload.status})`;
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
  const rows = patch.ok ? await patch.json() : [];
  if (!patch.ok || rows[0]?.avatar_url !== next) {
    await fetch(`${base}/storage/v1/object/avatars/${id}/${name}`, {
      method: "DELETE",
      headers,
    });
    return `perfil não aceitou (${patch.status})`;
  }
  await fetch(`${base}/storage/v1/object/avatars/${from}`, {
    method: "DELETE",
    headers,
  });
  return `movida para ${id}/${name}`;
}

const profiles = (await legacyProfiles()).filter((row) =>
  legacy.test(row.avatar_url)
);
console.log(
  `${profiles.length} perfis no formato legado. ${
    apply ? "Aplicando." : "Simulação (use --apply)."
  }`,
);
for (const row of profiles) {
  console.log(`${row.id}: ${await migrate(row.id)}`);
}
