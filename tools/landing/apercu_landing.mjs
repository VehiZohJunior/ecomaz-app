// Aperçu de la page de présentation (ordinateur et téléphone) : node tools/landing/apercu_landing.mjs <dossier-sortie>
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
// Edge d'abord ; s'il refuse de démarrer (mise à jour en attente), Chrome
const lancerNavigateur = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const sortie = process.argv[2] || ICI;
const url = pathToFileURL(join(ICI, '..', '..', 'landing', 'index.html')).href;
const nav = await lancerNavigateur({ });
for (const [nom, w, h] of [['ordi', 1440, 900], ['tel', 390, 844]]) {
  const ctx = await nav.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1, colorScheme: 'light' });
  const page = await ctx.newPage();
  const erreurs = []; page.on('pageerror', e => erreurs.push(e.message)); page.on('console', m => { if (m.type() === 'error') erreurs.push(m.text()); });
  await page.goto(url, { waitUntil: 'networkidle' });
  await page.waitForTimeout(1800);
  await page.screenshot({ path: join(sortie, `landing-${nom}-hero.png`) });
  // tout révéler pour la capture pleine page
  await page.evaluate(() => document.querySelectorAll('.revele').forEach(e => e.classList.add('vu')));
  await page.waitForTimeout(900);
  await page.screenshot({ path: join(sortie, `landing-${nom}-complet.png`), fullPage: true });
  const debord = await page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
  console.log(nom, 'débordement horizontal :', debord, 'px', erreurs.length ? 'ERREURS: ' + erreurs.join(' | ') : 'aucune erreur');
  await ctx.close();
}
await nav.close();
