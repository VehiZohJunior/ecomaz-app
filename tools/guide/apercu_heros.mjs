// Captures de relecture du héros de la console des parents (démo, port 5191)
// Usage : node tools/guide/apercu_heros.mjs DOSSIER
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
// Edge d'abord ; s'il refuse de démarrer (mise à jour en attente), Chrome
const lancerNavigateur = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const SORTIE = process.argv[2] || '.';
const attendre = ms => new Promise(r => setTimeout(r, ms));
const nav = await lancerNavigateur({ });
const cas = [
  ['parent-ordi', 'demo-parent', 1280, 860, false],
  ['parent-tel', 'demo-parent', 390, 844, true],
  ['direction-ordi', 'demo-direction', 1280, 860, false],
  ['direction-tel', 'demo-direction', 390, 844, true],
];
for (const [nom, id, w, h, mobile] of cas) {
  const ctx = await nav.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1, colorScheme: 'light', locale: 'fr-FR', serviceWorkers: 'block',
    userAgent: mobile ? 'Mozilla/5.0 (Linux; Android 14; SM-A155F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36' : undefined });
  await ctx.addInitScript(([u]) => { localStorage.setItem('ecomaz_demo_utilisateur', u); window.__GUIDE__ = true; }, [id]);
  const page = await ctx.newPage();
  page.on('pageerror', e => console.log(`  ⚠ ${nom} : ${e.message}`));
  await page.goto('http://localhost:5191/parent.html', { waitUntil: 'networkidle' });
  await attendre(3500);
  await page.evaluate(() => { document.querySelectorAll('.modal.open').forEach(m => m.classList.remove('open')); document.querySelectorAll('.modal-backdrop, .modal-overlay').forEach(m => m.remove()); });
  await attendre(400);
  await page.screenshot({ path: join(SORTIE, nom + '.png') });
  console.log(nom, 'ok');
  await ctx.close();
}
await nav.close();
