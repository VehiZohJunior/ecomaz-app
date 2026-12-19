// Assemble les captures de tools/guide/mobile/ en planches de 8 (pour relecture rapide).
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { readdirSync, mkdirSync, readFileSync } from "node:fs";
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
const D = process.argv[2] || join(ICI, 'mobile'); const P = join(D, 'planches'); mkdirSync(P, { recursive: true });
const imgs = readdirSync(D).filter(f => f.endsWith('.png')).sort();
let nav; try { nav = await chromium.launch({ channel: 'msedge' }); } catch { nav = await chromium.launch({ channel: 'chrome' }); }
const p = await nav.newPage({ viewport: { width: 1480, height: 1640 } });
for (let i = 0; i < imgs.length; i += 8) {
  const lot = imgs.slice(i, i + 8);
  const html = `<body style="margin:0;background:#222;display:grid;grid-template-columns:repeat(4,360px);gap:8px;padding:8px;font:12px sans-serif;color:#fff">${lot.map(f => `<div><div style="height:18px;overflow:hidden">${f}</div><img src="data:image/png;base64,${readFileSync(join(D, f)).toString("base64")}" width="360"></div>`).join('')}</body>`;
  await p.setContent(html); await p.waitForTimeout(300);
  await p.screenshot({ path: join(P, `planche-${String(i / 8 + 1).padStart(2, '0')}.png`), fullPage: true });
}
await nav.close(); console.log('ok', Math.ceil(imgs.length / 8));
