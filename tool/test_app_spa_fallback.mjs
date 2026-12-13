import assert from "node:assert/strict";
import { handle, rewriteSpaResponse, spaStatus } from "../cloudflare/app-spa/worker.mjs";

assert.equal(spaStatus(200, "/"), 200);
assert.equal(spaStatus(200, "/main.dart.js"), 200);
assert.equal(spaStatus(404, "/indicar"), 200);
assert.equal(spaStatus(404, "/indicar/"), 200);
assert.equal(spaStatus(404, "/convite/11111111-1111-4111-8111-111111111111"), 200);
assert.equal(spaStatus(404, "/amigos/c/CODIGO"), 200);
assert.equal(spaStatus(404, "/casa/abc"), 200);
assert.equal(spaStatus(404, "/missing.js"), 404);
assert.equal(spaStatus(404, "/assets/AssetManifest.bin"), 404);
assert.equal(spaStatus(404, "/flutter_bootstrap.js"), 404);
assert.equal(spaStatus(404, "/favicon.png"), 404);

const files = new Map([
  ["/", ["INDEX", "text/html; charset=utf-8"]],
  ["/index.html", ["INDEX", "text/html; charset=utf-8"]],
  ["/main.dart.js", ["JS", "application/javascript"]],
  ["/flutter_bootstrap.js", ["BOOT", "application/javascript"]],
  ["/assets/AssetManifest.bin", ["BIN", "application/octet-stream"]],
  ["/favicon.png", ["PNG", "image/png"]],
]);

function origin(request) {
  const path = new URL(request.url).pathname;
  const file = files.get(path);
  if (file) {
    return new Response(file[0], {
      status: 200,
      headers: { "content-type": file[1] },
    });
  }
  return new Response("INDEX", {
    status: 404,
    headers: { "content-type": "text/html; charset=utf-8" },
  });
}

const logs = [];
const previous = console.log;
console.log = (...args) => {
  logs.push(args.join(" "));
};

const host = "https://app.escapematch.com.br";

async function hit(path) {
  const response = await handle(new Request(host + path), origin);
  return {
    status: response.status,
    type: response.headers.get("content-type"),
    body: await response.text(),
  };
}

const root = await hit("/");
assert.deepEqual(root, {
  status: 200,
  type: "text/html; charset=utf-8",
  body: "INDEX",
});

const indicar = await hit("/indicar");
assert.deepEqual(indicar, {
  status: 200,
  type: "text/html; charset=utf-8",
  body: "INDEX",
});

const convite = await hit("/convite/11111111-1111-4111-8111-111111111111");
assert.equal(convite.status, 200);
assert.equal(convite.body, "INDEX");

const js = await hit("/main.dart.js");
assert.deepEqual(js, {
  status: 200,
  type: "application/javascript",
  body: "JS",
});

const boot = await hit("/flutter_bootstrap.js");
assert.equal(boot.status, 200);
assert.equal(boot.body, "BOOT");

const bin = await hit("/assets/AssetManifest.bin");
assert.deepEqual(bin, {
  status: 200,
  type: "application/octet-stream",
  body: "BIN",
});

const png = await hit("/favicon.png");
assert.equal(png.status, 200);
assert.equal(png.body, "PNG");
assert.equal(png.type, "image/png");

const missingJs = await hit("/missing.js");
assert.equal(missingJs.status, 404);
assert.equal(missingJs.body, "INDEX");

const staticResponse = new Response("JS", {
  status: 200,
  headers: { "content-type": "application/javascript" },
});
assert.equal(
  rewriteSpaResponse(staticResponse, "/main.dart.js"),
  staticResponse,
);

assert.ok(logs.length >= 2);
for (const line of logs) {
  const event = JSON.parse(line);
  assert.equal(event.message, "spa status");
  assert.equal(event.from, 404);
  assert.equal(event.to, 200);
  assert.equal(Object.hasOwn(event, "path"), false);
  assert.equal(line.includes("/indicar"), false);
  assert.equal(line.includes("/amigos"), false);
}

console.log = previous;
console.log("spa fallback ok");
