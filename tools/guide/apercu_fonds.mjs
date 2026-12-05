// Captures de relecture des fonds photo (démo, port 5191)
// Usage : node tools/guide/apercu_fonds.mjs DOSSIER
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
  // nom, utilisateur, page, vue, largeur, hauteur, mobile, sombre
  ['connexion-tel', null, 'index.html', null, 390, 844, true, false],
  ['parent-tel', 'demo-parent', 'parent.html', null, 390, 844, true, false],
  ['portier-tel', 'demo-portier', 'portier.html', null, 390, 844, true, true],
  ['enseignant-tel', 'demo-enseignant', 'enseignant.html', null, 390, 844, true, false],
  ['direction-ordi', 'demo-direction', 'index.html', null, 1280, 820, false, false],
  ['secretariat-ordi', 'demo-secretariat', 'index.html', null, 1280, 820, false, false],
  ['direction-sombre-ordi', 'demo-direction', 'index.html', null, 1280, 820, false, true],
  ['compta-sans-fond', 'demo-direction', 'index.html', 'comptabilite', 1280, 820, false, false],
];
for (const [nom, u, page, vue, w, h, mobile, sombre] of cas) {
  const ctx = await nav.newContext({ viewport: { width: w, height: h }, colorScheme: sombre ? 'dark' : 'light', locale: 'fr-FR', serviceWorkers: 'block',
    userAgent: mobile ? 'Mozilla/5.0 (Linux; Android 14; SM-A155F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36' : undefined });
  await ctx.addInitScript(([id]) => { if (id) localStorage.setItem('ecomaz_demo_utilisateur', id); else localStorage.removeItem('ecomaz_demo_utilisateur'); window.__GUIDE__ = true; }, [u]);
  const p = await ctx.newPage();
  p.on('pageerror', e => console.log(`  ⚠ ${nom} : ${e.message}`));
  await p.goto('http://localhost:5191/' + page, { waitUntil: 'networkidle' });
  await attendre(3500);
  await p.evaluate((v) => { document.querySelectorAll('.modal-backdrop.open,.modal.open,[role=dialog]').forEach(m => { if (m.id !== 'loginGate') m.classList.remove('open'); });
    document.querySelectorAll('.demo-choix, #demoChoix').forEach(m => m.remove()); if (v && typeof go === 'function') go(v); }, vue);
  await attendre(2200);
  await p.screenshot({ path: join(SORTIE, nom + '.png') });
  console.log(nom, 'ok');
  await ctx.close();
}
await nav.close();
