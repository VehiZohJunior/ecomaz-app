// =====================================================================
// EcoMaZ — Captures des vrais écrans pour la page de présentation (01/12/2026)
// Ouvre la DÉMO locale (http://localhost:5191, données fictives), école
// renommée « Votre école », format téléphone. Résultat : tools/landing/captures/*.png
// puis : python tools/landing/optimiser_images.py  (→ landing/images/*.webp)
// =====================================================================
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
// Edge d'abord ; s'il refuse de démarrer (mise à jour en attente), Chrome
const lancerNavigateur = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const BASE = 'http://localhost:5191/';
const attendre = ms => new Promise(r => setTimeout(r, ms));
const vue = v => `(() => { document.querySelector('#sidebar')?.classList.remove('open'); if (typeof closeModal === 'function') closeModal(); if (typeof pcBasculer === 'function') pcBasculer(false); go('${v}'); window.scrollTo(0, 0); })()`;
const PLANS = [
  { id: 'demo-parent', page: 'parent.html', ecrans: [ ['parent-accueil', 'window.scrollTo(0,0)', 1500] ] },
  { id: 'demo-enseignant', page: 'enseignant.html', ecrans: [ ['enseignant-accueil', vue('dashboard'), 1400], ['enseignant-appel', vue('presences-eleves'), 1600] ] },
  { id: 'demo-direction', page: 'index.html', ecrans: [ ['direction-tableau', vue('dashboard'), 1600], ['direction-personnes', `(() => { ${vue('dashboard')}; setTimeout(() => pcBasculer(true), 300); })()`, 2200] ] },
  { id: 'demo-secretariat', page: 'index.html', ecrans: [ ['secretariat-scolarite', `(() => { ui.filters.comptaTab = 'scolarite'; ${vue('comptabilite')}; })()`, 1800] ] },
  { id: 'demo-portier', page: 'portier.html', ecrans: [ ['portier', 'window.scrollTo(0,0)', 1500] ] },
];
mkdirSync(join(ICI, 'captures'), { recursive: true });
const nav = await lancerNavigateur({ });
for (const p of PLANS) {
  const ctx = await nav.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, bypassCSP: true, colorScheme: 'light', locale: 'fr-FR',
    userAgent: 'Mozilla/5.0 (Linux; Android 14; SM-A155F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36', serviceWorkers: 'block' });
  await ctx.route('**/demo-donnees.js', async route => {
    const r = await route.fetch(); let t = await r.text();
    t = t.replaceAll('École Les Flamboyants', 'Votre école').replaceAll('école fictive', 'adresse de l’école');
    await route.fulfill({ response: r, body: t });
  });
  await ctx.addInitScript(([id]) => {
    try { if (!sessionStorage.getItem('l_init')) { localStorage.clear(); sessionStorage.setItem('l_init', '1'); } localStorage.setItem('ecomaz_demo_utilisateur', id); } catch (_e) {}
    window.__GUIDE__ = true;
  }, [p.id]);
  const page = await ctx.newPage();
  page.on('pageerror', e => console.log(`  ⚠ ${p.id} : ${e.message}`));
  await page.goto(BASE + p.page, { waitUntil: 'load' });
  await attendre(3500);
  await page.evaluate(() => {
    try { (window.VERSIONS || []).forEach(v => localStorage.setItem(`ecomaz_nouveautes_${v.version}_${session.userId}`, '1')); } catch (_e) {}
    document.querySelectorAll('.nouveautes-overlay, #nouveautesModal').forEach(e => e.remove());
    const s = document.createElement('style');
    s.textContent = '#demo-pastille{display:none!important} #appelObligatoire{display:none!important} .toast,#toastStack{display:none!important} .btn-telecharger-parent{display:none!important}';
    document.head.appendChild(s);
    if (typeof closeModal === 'function') closeModal();
  });
  for (const [nom, js, ms] of p.ecrans) {
    try { await page.evaluate(js); await attendre(ms); await page.screenshot({ path: join(ICI, 'captures', nom + '.png') }); console.log('  ✓ ' + nom); }
    catch (e) { console.log('  ✗ ' + nom + ' : ' + e.message.split('\n')[0]); }
  }
  await ctx.close();
}
await nav.close();
