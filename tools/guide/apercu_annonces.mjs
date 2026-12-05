// Captures de relecture des bandes annonces (démo, port 5191)
// Usage : node tools/guide/apercu_annonces.mjs DOSSIER
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
const lancerNavigateur = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const SORTIE = process.argv[2] || '.';
const attendre = ms => new Promise(r => setTimeout(r, ms));
const nav = await lancerNavigateur({});
const cas = [
  ['annonce-parent', 'demo-parent', 'parent.html', null, 390, 844, true],
  ['annonce-portier', 'demo-portier', 'portier.html', null, 390, 844, true],
  ['annonce-enseignant', 'demo-enseignant', 'enseignant.html', null, 390, 844, true],
  ['annonce-affiche', 'demo-parent', 'parent.html', 'ouvrir', 390, 844, true],
  ['annonce-gestion', 'demo-direction', 'index.html', 'bandes-annonces', 1280, 1100, false],
];
for (const [nom, u, page, vue, w, h, mobile] of cas) {
  const ctx = await nav.newContext({ viewport: { width: w, height: h }, colorScheme: 'light', locale: 'fr-FR', serviceWorkers: 'block',
    userAgent: mobile ? 'Mozilla/5.0 (Linux; Android 14; SM-A155F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36' : undefined });
  await ctx.addInitScript(([id]) => { localStorage.setItem('ecomaz_demo_utilisateur', id); window.__GUIDE__ = true; }, [u]);
  const p = await ctx.newPage();
  p.on('pageerror', e => console.log(`  ⚠ ${nom} : ${e.message}`));
  await p.goto('http://localhost:5191/' + page, { waitUntil: 'networkidle' });
  await attendre(4000);
  await p.evaluate(async (v) => { if (typeof closeModal === 'function') closeModal(); document.querySelectorAll('.demo-choix, #demoChoix').forEach(m => m.remove());
    if (v === 'ouvrir') ouvrirBandeAnnonce(); else if (v) { go(v); await new Promise(r => setTimeout(r, 1200)); } }, vue);
  await attendre(1500);
  await p.screenshot({ path: join(SORTIE, nom + '.png') });
  console.log(nom, 'ok', await p.evaluate(() => !!document.getElementById('bandeAnnonce')));
  await ctx.close();
}
await nav.close();
