// Captures TÉLÉPHONE des panneaux de la barre du haut (cloche : notifications / messages / suggestions,
// personnes connectées, discussion) pour chaque rôle de la démo (port 5191).
// Usage : node tools/guide/verifier_panneaux.mjs <dossier> [largeur]
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { mkdirSync, writeFileSync } from 'node:fs';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
const lancer = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const attendre = ms => new Promise(r => setTimeout(r, ms));
const DOSSIER = process.argv[2]; mkdirSync(DOSSIER, { recursive: true });
const L = Number(process.argv[3] || 360);
const nav = await lancer({});
const rapport = [];
for (const [u, page] of [['demo-direction', ''], ['demo-secretariat', ''], ['demo-enseignant', 'enseignant.html'], ['demo-parent', 'parent.html'], ['demo-portier', 'portier.html']]) {
  const ctx = await nav.newContext({ viewport: { width: L, height: 740 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true, serviceWorkers: 'block' });
  await ctx.addInitScript(([id]) => { localStorage.setItem('ecomaz_demo_utilisateur', id); window.__GUIDE__ = true; }, [u]);
  const p = await ctx.newPage();
  const erreurs = []; p.on('pageerror', e => erreurs.push(String(e)));
  await p.goto('http://localhost:5191/' + page, { waitUntil: 'load', timeout: 90000 }); await attendre(4500);
  const role = u.replace('demo-', ''); await p.evaluate(() => { if (typeof closeModal === 'function') closeModal(); }); await attendre(300);
  const mesure = async (nom) => {
    const m = await p.evaluate(() => {
      const W = innerWidth, H = innerHeight, out = [];
      for (const sel of ['#centreNotif', '#pcPanneau', '.modal', '#bandeAnnonce', '.topbar', '.bottom-nav']) {
        const el = document.querySelector(sel); if (!el) continue;
        const s = getComputedStyle(el); if (s.display === 'none' || el.hidden) continue;
        const r = el.getBoundingClientRect();
        out.push({ sel, top: Math.round(r.top), bottom: Math.round(r.bottom), left: Math.round(r.left), right: Math.round(r.right), z: s.zIndex });
      }
      // éléments qui dépassent à droite dans les panneaux
      const deb = [];
      document.querySelectorAll('#centreNotif *, #pcPanneau *, .modal *').forEach(e => { const r = e.getBoundingClientRect(); if (r.width && r.right > W + 1) deb.push((e.className || e.tagName) + ' ' + Math.round(r.right)); });
      return { W, H, out, deb: deb.slice(0, 8) };
    });
    rapport.push({ role, nom, ...m });
    await p.screenshot({ path: join(DOSSIER, `${role}-${nom}.png`) });
  };
  await mesure('0-accueil');
  // Cloche : chaque onglet
  if (await p.$('#centreNotif')) {
    for (const o of ['notif', 'msg', 'sugg']) {
      await p.evaluate((o) => { if (typeof toggleBulle === 'function') toggleBulle(o); }, o); await attendre(700);
      await mesure('cloche-' + o);
      await p.evaluate(() => { if (typeof toggleCentre === 'function') toggleCentre(false); }); await attendre(300);
    }
  }
  if (await p.$('#pcBtn')) {
    await p.evaluate(() => pcBasculer(true)); await attendre(1500); await mesure('connectes');
    const premier = await p.$('#pcPanneau .pc-liste button.pc-personne');
    if (premier) { await premier.evaluate(b => b.click()); await attendre(1800); await mesure('discussion'); }
  }
  if (await p.$('.ph-connectes')) { await p.evaluate(() => document.querySelector('.ph-connectes').click()); await attendre(1500); await mesure('connectes-parent'); }
  rapport.push({ role, erreurs });
  await ctx.close();
}
writeFileSync(join(DOSSIER, 'rapport.json'), JSON.stringify(rapport, null, 1));
await nav.close();
console.log('ok', rapport.length);
