// Prova no WebKit, com viewport de iPhone, que o guard de zoom:
// - sobe a fonte computada do input para 16px só no iOS;
// - não amplia a página ao focar (escala segue 1 neste WebKit);
// - se a escala já estiver acima de 1, trava em 1 e devolve o maximum-scale=5.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';

const { webkit, devices } = createRequire(import.meta.url)('playwright');

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const artifacts = '/opt/cursor/artifacts';
fs.mkdirSync(artifacts, { recursive: true });

const index = fs.readFileSync(path.join(root, 'web/index.html'), 'utf8');
const block = index.match(/<!-- scape-ios-zoom:start -->[\s\S]*?<!-- scape-ios-zoom:end -->/);
if (!block) throw new Error('bloco de zoom ausente');

const viewport = '<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=5.0, viewport-fit=cover">';
const fields = `
  <main style="font-family:sans-serif;padding:20px;background:#F5F1EA;color:#142421">
    <p id="titulo" style="font-size:22px;font-weight:700;margin:0 0 8px">EscapeMatch no iPhone</p>
    <p id="estado" style="font-size:18px;line-height:1.35;margin:0 0 16px"></p>
    <label style="display:block;font-size:14px">Campo com font-size 14px no style
      <input id="small" style="font-size:14px;display:block;width:100%;box-sizing:border-box;margin-top:6px;padding:10px" value="Texto do campo">
    </label>
    <label style="display:block;font-size:14px;margin-top:14px">Campo com font-size 22px no style
      <input id="large" style="font-size:22px;display:block;width:100%;box-sizing:border-box;margin-top:6px;padding:10px" value="Texto maior">
    </label>
    <div id="host"></div>
  </main>`;

function pageHtml(head) {
  return `<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8">${viewport}${head}</head><body>${fields}</body></html>`;
}

const iphone = devices['iPhone 13'];
const log = [];
function note(line) {
  log.push(line);
  console.log(line);
}

const browser = await webkit.launch();
try {
  const ios = await browser.newContext({ ...iphone });
  const desktop = await browser.newContext({ viewport: { width: 390, height: 844 } });

  const fixed = await ios.newPage();
  await fixed.setContent(pageHtml(block[0]));
  await fixed.evaluate(() => {
    const host = document.getElementById('host');
    const shadow = host.attachShadow({ mode: 'open' });
    const input = document.createElement('input');
    input.id = 'shadow-field';
    input.value = 'shadow 8px';
    input.style.fontSize = '8px';
    shadow.appendChild(input);
  });
  const beforeFocus = await read(fixed);
  assertEqual(beforeFocus.ios, true, 'classe scape-ios');
  assertEqual(beforeFocus.small, '16px', 'campo de 14px');
  assertEqual(beforeFocus.large, '16px', 'campo de 22px no DOM');
  assertEqual(beforeFocus.shadow, '16px', 'campo no shadow');
  assertEqual(beforeFocus.scale <= 1.01, true, 'escala inicial');
  await paint(fixed, 'Piso ligado. O style pedia 14px e 22px; os dois medem 16px. Escala ' + beforeFocus.scale.toFixed(2) + '.');
  await fixed.screenshot({ path: path.join(artifacts, 'ios-zoom-iphone-com-piso.png') });

  await fixed.locator('#small').click();
  await fixed.waitForTimeout(150);
  const focused = await read(fixed);
  assertEqual(focused.scale <= 1.01, true, 'escala com o campo focado');
  assertEqual(focused.viewport.includes('maximum-scale=5.0'), true, 'maximum-scale durante o foco');
  assertEqual(focused.viewport.includes('viewport-fit=cover'), true, 'viewport-fit durante o foco');
  await paint(fixed, 'Campo focado. Escala ' + focused.scale.toFixed(2) + '. Este WebKit não amplia sozinho; no iPhone a fonte de 16px é o que evita o zoom. Viewport segue maximum-scale=5.');
  await fixed.screenshot({ path: path.join(artifacts, 'ios-zoom-iphone-foco.png') });
  await fixed.evaluate(() => document.activeElement.blur());
  await fixed.waitForTimeout(120);
  const blurred = await read(fixed);
  assertEqual(blurred.scale <= 1.01, true, 'escala depois de soltar o campo');
  assertEqual(blurred.viewport.includes('maximum-scale=5.0'), true, 'maximum-scale depois do foco');
  await paint(fixed, 'Campo solto. Escala ' + blurred.scale.toFixed(2) + '. maximum-scale continua 5, então o pinça de acessibilidade não fica travado.');
  await fixed.screenshot({ path: path.join(artifacts, 'ios-zoom-iphone-depois-do-foco.png') });
  note('foco iOS com piso: escala ' + focused.scale + ' -> ' + blurred.scale + ' fonte ' + focused.small);

  const plain = await ios.newPage();
  await plain.setContent(pageHtml(''));
  const open = await read(plain);
  assertEqual(open.ios, false, 'sem a classe fora do guard');
  assertEqual(open.small, '14px', '14px sem o piso');
  assertEqual(open.large, '22px', '22px sem o piso');
  await paint(plain, 'Sem o piso, o campo de 14px continua em 14px. Escala ' + open.scale.toFixed(2));
  await plain.locator('#small').click();
  await plain.waitForTimeout(150);
  const plainFocus = await read(plain);
  await paint(plain, 'Sem o piso, o campo segue em ' + plainFocus.small + '. Este WebKit não reproduz o zoom do iOS; a fonte abaixo de 16px é o gatilho no iPhone. Escala ' + plainFocus.scale.toFixed(2) + '.');
  await plain.screenshot({ path: path.join(artifacts, 'ios-zoom-iphone-sem-piso.png') });
  note('foco iOS sem piso: fonte ' + plainFocus.small + ' escala ' + plainFocus.scale);

  const desk = await desktop.newPage();
  await desk.setContent(pageHtml(block[0]));
  const deskRead = await read(desk);
  assertEqual(deskRead.ios, false, 'desktop não é iOS');
  assertEqual(deskRead.small, '14px', 'desktop preserva 14px');
  note('desktop com o guard: fonte ' + deskRead.small);

  const site = await ios.newPage();
  await site.setContent(`<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8">
    <style>
      input, textarea, select { font-size: max(16px, 1em); }
      .holerite-conta input { font-size: 1.25rem; }
    </style></head><body>
      <div style="font-size:13px"><input id="small"></div>
      <p class="holerite-conta"><input id="holerite" value="4"></p>
    </body></html>`);
  const siteRead = await site.evaluate(() => ({
    small: getComputedStyle(document.getElementById('small')).fontSize,
    holerite: getComputedStyle(document.getElementById('holerite')).fontSize,
  }));
  assertEqual(siteRead.small, '16px', 'site sobe campo herdado de 13px');
  assertEqual(siteRead.holerite, '20px', 'holerite continua em 20px');

  await snapCycle(ios);
  await ios.close();
  await desktop.close();
} finally {
  await browser.close();
  fs.writeFileSync(path.join(artifacts, 'ios-zoom-probe.log'), log.join('\n') + '\n');
}

function assertEqual(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(label + ': obtido ' + JSON.stringify(actual) + ', esperado ' + JSON.stringify(expected));
  }
  note('ok ' + label);
}

async function read(page) {
  return page.evaluate(() => {
    const px = (id) => getComputedStyle(document.getElementById(id)).fontSize;
    const host = document.getElementById('host');
    const shadowInput = host && host.shadowRoot ? host.shadowRoot.querySelector('input') : null;
    const vv = window.visualViewport;
    const meta = document.querySelector('meta[name="viewport"]');
    return {
      ios: document.documentElement.classList.contains('scape-ios'),
      small: px('small'),
      large: px('large'),
      shadow: shadowInput ? getComputedStyle(shadowInput).fontSize : '',
      scale: vv && typeof vv.scale === 'number' ? vv.scale : 1,
      viewport: meta ? meta.getAttribute('content') || '' : '',
    };
  });
}

async function paint(page, text) {
  await page.evaluate((value) => {
    document.getElementById('estado').textContent = value;
  }, text);
}

async function snapCycle(context) {
  const page = await context.newPage();
  await page.setContent(`<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8">${viewport}
    <script>
      (function () {
        var current = 2;
        var listeners = [];
        var fake = {
          get scale() { return current; },
          addEventListener: function (_type, fn) { listeners.push(fn); },
          removeEventListener: function () {},
        };
        try {
          Object.defineProperty(window, 'visualViewport', {
            configurable: true,
            get: function () { return fake; },
          });
        } catch (err) {
          window.__zoomFake = false;
          return;
        }
        window.__zoomFake = true;
        window.__setZoomScale = function (value) {
          current = value;
          listeners.forEach(function (fn) { fn(); });
        };
      })();
    </script>
    <script>
      (function () {
        function cover() {
          var meta = document.querySelector('meta[name="viewport"]');
          if (!meta) return;
          var content = meta.getAttribute('content') || '';
          if (content.indexOf('viewport-fit=cover') !== -1) return;
          var next = content.replace(/,?\\s*viewport-fit=[^,]+/gi, '').replace(/,\\s*$/, '');
          meta.setAttribute('content', next + ', viewport-fit=cover');
        }
        cover();
        new MutationObserver(cover).observe(document.head, {
          childList: true,
          subtree: true,
          attributes: true,
          attributeFilter: ['content']
        });
      })();
    </script>
    ${block[0]}
    </head><body style="font-family:sans-serif;background:#F5F1EA;color:#142421;padding:20px">
      <p id="estado" style="font-size:20px;line-height:1.35"></p>
      <input id="small" style="font-size:14px;width:100%;padding:10px" value="Campo">
    </body></html>`);
  const installed = await page.evaluate(() => window.__zoomFake === true);
  assertEqual(installed, true, 'viewport falso para simular escala 2');
  await page.locator('#small').focus();
  await page.evaluate(() => document.activeElement.blur());
  await page.waitForTimeout(120);
  const mid = await page.evaluate(() => ({
    viewport: document.querySelector('meta[name="viewport"]').content,
    touch: document.body.style.getPropertyValue('touch-action'),
    priority: document.body.style.getPropertyPriority('touch-action'),
    font: getComputedStyle(document.getElementById('small')).fontSize,
  }));
  if (!mid.viewport.includes('maximum-scale=1') || mid.viewport.includes('maximum-scale=5')) {
    throw new Error('a escala 2 não travou o viewport: ' + mid.viewport);
  }
  if (!mid.viewport.includes('viewport-fit=cover')) {
    throw new Error('a trava removeu o viewport-fit: ' + mid.viewport);
  }
  assertEqual(mid.touch, 'manipulation', 'pinça enquanto ampliado');
  assertEqual(mid.priority, 'important', 'pinça acima do touch-action do Flutter');
  assertEqual(mid.font, '16px', 'fonte durante a escala 2');
  await page.evaluate((value) => {
    document.getElementById('estado').textContent = value;
  }, 'Escala presa em 2. Viewport temporário: ' + mid.viewport + '. Pinça: ' + mid.touch);
  await page.screenshot({ path: path.join(artifacts, 'ios-zoom-iphone-escala-presa.png') });
  note('escala presa: ' + mid.viewport);

  await page.waitForTimeout(800);
  const back = await page.evaluate(() => document.querySelector('meta[name="viewport"]').content);
  if (!back.includes('maximum-scale=5.0') || !back.includes('viewport-fit=cover')) {
    throw new Error('o viewport não voltou: ' + back);
  }
  if (back.includes('maximum-scale=1,') || back.endsWith('maximum-scale=1')) {
    throw new Error('maximum-scale=1 ficou preso: ' + back);
  }
  await page.evaluate(() => window.__setZoomScale(1));
  const touch = await page.evaluate(() => ({
    value: document.body.style.getPropertyValue('touch-action'),
    priority: document.body.style.getPropertyPriority('touch-action'),
  }));
  assertEqual(touch.value, 'none', 'touch-action de volta');
  assertEqual(touch.priority, '', 'sem important depois de voltar');
  await page.evaluate((value) => {
    document.getElementById('estado').textContent = value;
  }, 'Escala de volta a 1. Viewport: ' + back);
  await page.screenshot({ path: path.join(artifacts, 'ios-zoom-iphone-escala-voltou.png') });
  note('escala devolvida: ' + back);
}
