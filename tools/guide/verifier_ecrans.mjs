// Vérification de tous les écrans de chaque interface (démo, port 5191) : erreurs JavaScript,
// erreurs de console, écran vide. Usage : node tools/guide/verifier_ecrans.mjs
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
const lancerNavigateur = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const attendre = ms => new Promise(r => setTimeout(r, ms));
const nav = await lancerNavigateur({});
let problemes = 0, ecrans = 0;
async function session(nom, u, page, largeur, actions){
  const ctx = await nav.newContext({ viewport: { width: largeur, height: 900 }, colorScheme: 'light', serviceWorkers: 'block' });
  await ctx.addInitScript(([id]) => { localStorage.setItem('ecomaz_demo_utilisateur', id); window.__GUIDE__ = true; }, [u]);
  const p = await ctx.newPage(); let courant = 'ouverture';
  p.on('pageerror', e => { problemes++; console.log(`  ✗ ${nom} / ${courant} : ${e.message}`); });
  p.on('console', m => { if (m.type() === 'error' && !/favicon|Failed to load resource|net::ERR/.test(m.text())) { problemes++; console.log(`  ✗ ${nom} / ${courant} (console) : ${m.text().slice(0, 160)}`); } });
  await p.goto('http://localhost:5191/' + page, { waitUntil: 'load', timeout: 90000 }); await attendre(4500);
  await p.evaluate(() => { if (typeof closeModal === 'function') closeModal(); });
  for (const [lib, js] of actions) {
    courant = lib; ecrans++;
    try { await p.evaluate(js); } catch (e) { problemes++; console.log(`  ✗ ${nom} / ${lib} : ${e.message.split('\n')[0]}`); }
    await attendre(900);
    const vide = await p.evaluate(() => { const v = document.getElementById('viewContainer'); return v && v.innerText.trim().length < 15 && !document.querySelector('.modal-backdrop.open'); });
    if (vide) { problemes++; console.log(`  ✗ ${nom} / ${lib} : écran vide`); }
    await p.evaluate(() => { if (typeof closeModal === 'function') closeModal(); });
  }
  console.log(`${nom} : ${actions.length} écran(s) vérifié(s)`);
  await ctx.close();
}
const vues = (liste) => liste.map(v => [v, `go('${v}')`]);
const PERSO = ['dashboard', 'services', 'eleves', 'liens-parents', 'notes', 'presences-eleves', 'emploi-temps', 'enseignants', 'presences-enseignants', 'comptabilite', 'rapports', 'messagerie', 'vie-ecole', 'agenda', 'devoirs', 'cahier-appel', 'permissions', 'registre-notes', 'appels-groupes', 'bandes-annonces', 'mes-taches'];
await session('Secrétariat', 'demo-secretariat', 'index.html', 1280, vues(PERSO));
await session('Direction', 'demo-direction', 'index.html', 1280, vues([...PERSO.filter(v => v !== 'mes-taches'), 'parametres', 'taches-personnel', 'tableau-affichage', 'programmes', 'rapport-activite', 'console-parent', 'console-portier']));
await session('Enseignant', 'demo-enseignant', 'enseignant.html', 390, vues(['dashboard', 'services', 'mes-taches', 'presences-eleves', 'devoirs', 'notes', 'camps-de-base', 'cahier-appel', 'emploi-temps', 'creer-evaluation', 'rapport-activite', 'agenda', 'vie-ecole', 'permissions', 'appels-groupes']));
await session('Parent', 'demo-parent', 'parent.html', 390, [
  ['accueil (fermé)', `ui.confidentielOuvert = false; navParent('accueil')`],
  ['information confidentielle', `basculerConfidentiel()`],
  ['bande annonce ouverte', `ouvrirBandeAnnonce()`],
  ['personnes connectées', `ouvrirConnectesParent()`],
  ['services', `navParent('services')`],
  ['vie de l’école', `navParent('vie')`],
  ['retour accueil', `navParent('accueil')`],
  ['profil', `navParent('profil')`],
  ['signaler une absence', `navParent('accueil'); ouvrirSignalerAbsence()`],
  ['ma photo', `ouvrirMaPhoto()`],
]);
await session('Portier', 'demo-portier', 'portier.html', 390, [
  ['accueil', `refreshPortierDashboard()`],
  ['recherche', `ui.filters.portierRecherche = 'ko'; refreshPortierDashboard()`],
  ['une classe', `ui.filters.portierRecherche = ''; ui.filters.portierClasse = DB.classes[0].id; refreshPortierDashboard()`],
  ['bande annonce', `ouvrirBandeAnnonce()`],
]);
await session('Direction → console parents', 'demo-direction', 'parent.html', 390, [
  ['accueil (tous les élèves)', `window.scrollTo(0,0)`],
  ['information confidentielle', `basculerConfidentiel()`],
  ['signaler une absence', `ouvrirSignalerAbsence()`],
  ['mon profil', `closeModal(); ouvrirProfilParent()`],
]);
await nav.close();
console.log(`\nTOTAL : ${ecrans} écrans vérifiés, ${problemes} problème(s).`);
