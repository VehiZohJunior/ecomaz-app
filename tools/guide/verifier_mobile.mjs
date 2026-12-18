// Vérification de l'affichage TÉLÉPHONE de tous les écrans (démo, port 5191).
// Mesure : débordements à droite, page plus large que l'écran, textes coupés, boutons trop petits,
// texte minuscule. Enregistre une capture par écran dans tools/guide/mobile/.
// Usage : node tools/guide/verifier_mobile.mjs [largeur]   (360 par défaut)
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { mkdirSync, writeFileSync } from 'node:fs';
const ICI = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(ICI, '..', 'captures', 'package.json'));
const { chromium } = require('playwright-core');
const lancerNavigateur = async (o) => { try { return await chromium.launch({ ...o, channel: 'msedge' }); } catch (_e) { return chromium.launch({ ...o, channel: 'chrome' }); } };
const attendre = ms => new Promise(r => setTimeout(r, ms));
const LARGEUR = Number(process.argv[2] || 360);
const DOSSIER = join(ICI, 'mobile'); mkdirSync(DOSSIER, { recursive: true });
const nav = await lancerNavigateur({});
const rapport = [];
let numero = 0;

function mesurer(){
  const W = document.documentElement.clientWidth;
  const desc = el => {
    let s = el.tagName.toLowerCase();
    if (el.id) s += '#' + el.id;
    const c = (typeof el.className === 'string' ? el.className : '').trim().split(/\s+/).filter(Boolean).slice(0, 3);
    if (c.length) s += '.' + c.join('.');
    const t = (el.innerText || el.value || '').trim().replace(/\s+/g, ' ').slice(0, 40);
    return t ? `${s} « ${t} »` : s;
  };
  const visible = el => {
    for (let a = el; a && a !== document.documentElement; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === 'none' || s.visibility === 'hidden' || Number(s.opacity) === 0) return false;
    }
    return true;
  };
  const coupeParParent = el => {
    for (let a = el.parentElement; a && a !== document.body; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (/(auto|scroll|hidden|clip)/.test(s.overflowX)) {
        const r = a.getBoundingClientRect();
        if (r.right <= W + 2) return true;
      }
    }
    return false;
  };
  const res = { W, pageLarge: document.documentElement.scrollWidth - W, debord: [], coupes: [], petits: [], minuscules: [] };
  const vus = new Set();
  for (const el of document.querySelectorAll('body *')) {
    if (el.closest('#sidebar:not(.open), #fondEcran, script, style, svg, .demo-badge, #demoBandeau')) continue;
    const r = el.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) continue;
    if (r.bottom < 0) continue;
    if (!visible(el)) continue;
    const s = getComputedStyle(el);
    // 1. dépasse à droite de l'écran
    if (r.right > W + 2 && !coupeParParent(el)) {
      let parentAussi = false;
      for (let a = el.parentElement; a && a !== document.body; a = a.parentElement) if (vus.has(a)) { parentAussi = true; break; }
      vus.add(el);
      if (!parentAussi) res.debord.push(`${desc(el)} (dépasse de ${Math.round(r.right - W)} px)`);
    }
    // 2. texte coupé sans points de suspension
    if (el.children.length === 0 && (el.innerText || '').trim() && /(hidden|clip)/.test(s.overflowX) && s.textOverflow !== 'ellipsis' && el.scrollWidth > el.clientWidth + 2) {
      res.coupes.push(desc(el));
    }
    // 3. bouton trop petit pour un doigt
    if (el.matches('button, a[href], a[onclick], [role="button"], .btn, input[type="checkbox"], input[type="radio"], select') && r.width < 30 && r.height < 30 && r.top < 4000) {
      res.petits.push(`${desc(el)} (${Math.round(r.width)}×${Math.round(r.height)})`);
    }
    // 4. texte minuscule
    if (el.children.length === 0 && (el.innerText || '').trim().length > 2 && parseFloat(s.fontSize) < 11) {
      res.minuscules.push(`${desc(el)} (${s.fontSize})`);
    }
  }
  res.coupes = [...new Set(res.coupes)].slice(0, 12);
  res.petits = [...new Set(res.petits)].slice(0, 12);
  res.minuscules = [...new Set(res.minuscules)].slice(0, 12);
  res.debord = res.debord.slice(0, 12);
  return res;
}

async function session(nom, u, page, actions){
  const ctx = await nav.newContext({ viewport: { width: LARGEUR, height: 780 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true, colorScheme: 'light', serviceWorkers: 'block' });
  await ctx.addInitScript(([id]) => { localStorage.setItem('ecomaz_demo_utilisateur', id); window.__GUIDE__ = true; }, [u]);
  const p = await ctx.newPage(); let courant = 'ouverture';
  p.on('pageerror', e => { rapport.push({ nom, ecran: courant, erreur: e.message }); });
  await p.goto('http://localhost:5191/' + page, { waitUntil: 'load', timeout: 90000 }); await attendre(4500);
  await p.evaluate(() => { if (typeof closeModal === 'function') closeModal(); });
  for (const [lib, js] of actions) {
    courant = lib; numero++;
    try { await p.evaluate(js); } catch (e) { rapport.push({ nom, ecran: lib, erreur: e.message.split('\n')[0] }); }
    await attendre(1000);
    const m = await p.evaluate(mesurer);
    const fichier = `${String(numero).padStart(3, '0')}-${nom}-${lib}`.replace(/[^\w\-àâçéèêëîïôûùüÿœ]+/gi, '_') + '.png';
    await p.screenshot({ path: join(DOSSIER, fichier) });
    const defauts = m.pageLarge > 2 || m.debord.length || m.coupes.length || m.petits.length || m.minuscules.length;
    rapport.push({ nom, ecran: lib, fichier, ...m });
    console.log(`${defauts ? '✗' : '✓'} ${nom} / ${lib}${m.pageLarge > 2 ? ` — PAGE TROP LARGE de ${m.pageLarge} px` : ''}`);
    for (const [k, l] of [['débord', m.debord], ['coupé', m.coupes], ['petit', m.petits], ['minuscule', m.minuscules]]) for (const x of l) console.log(`     ${k} : ${x}`);
    await p.evaluate(() => { if (typeof closeModal === 'function') closeModal(); document.getElementById('sidebar')?.classList.remove('open'); document.getElementById('sidebarBackdrop')?.classList.remove('open'); window.scrollTo(0, 0); });
  }
  await ctx.close();
}
const vues = (liste) => liste.map(v => [v, `go('${v}')`]);
const PERSO = ['dashboard', 'services', 'eleves', 'liens-parents', 'notes', 'presences-eleves', 'emploi-temps', 'enseignants', 'presences-enseignants', 'comptabilite', 'rapports', 'messagerie', 'vie-ecole', 'agenda', 'devoirs', 'cahier-appel', 'permissions', 'registre-notes', 'appels-groupes', 'bandes-annonces', 'mes-taches'];
const MENU = ['menu ouvert', `document.getElementById('burger').click()`];
const FORMS = [['fiche nouvel élève', `openEleveForm()`], ['fiche nouvel enseignant', `openEnseignantForm()`]];
await session('Direction', 'demo-direction', 'index.html', [MENU, ...vues([...PERSO.filter(v => v !== 'mes-taches'), 'parametres', 'taches-personnel', 'tableau-affichage', 'programmes', 'rapport-activite']), ...FORMS]);
await session('Secretariat', 'demo-secretariat', 'index.html', [MENU, ...vues(PERSO)]);
await session('Enseignant', 'demo-enseignant', 'enseignant.html', [MENU, ...vues(['dashboard', 'services', 'mes-taches', 'presences-eleves', 'devoirs', 'notes', 'camps-de-base', 'cahier-appel', 'emploi-temps', 'creer-evaluation', 'rapport-activite', 'agenda', 'vie-ecole', 'permissions', 'appels-groupes'])]);
await session('Parent', 'demo-parent', 'parent.html', [
  ['accueil', `ui.confidentielOuvert = false; navParent('accueil')`],
  ['confidentiel', `basculerConfidentiel()`],
  ['bande annonce', `ouvrirBandeAnnonce()`],
  ['connectes', `ouvrirConnectesParent()`],
  ['services', `navParent('services')`],
  ['vie', `navParent('vie')`],
  ['profil', `navParent('profil')`],
  ['signaler absence', `navParent('accueil'); ouvrirSignalerAbsence()`],
  ['ma photo', `ouvrirMaPhoto()`],
]);
await session('Portier', 'demo-portier', 'portier.html', [
  ['accueil', `refreshPortierDashboard()`],
  ['recherche', `ui.filters.portierRecherche = 'ko'; refreshPortierDashboard()`],
  ['classe', `ui.filters.portierRecherche = ''; ui.filters.portierClasse = DB.classes[0].id; refreshPortierDashboard()`],
]);
await session('Apercu-parents', 'demo-direction', 'parent.html', [
  ['ferme', `window.scrollTo(0,0)`],
  ['eleve choisi', `choisirEleveApercu(apercuDir.eleves[3].id)`],
]);
await nav.close();
writeFileSync(join(DOSSIER, 'rapport.json'), JSON.stringify(rapport, null, 1));
const n = rapport.filter(r => r.erreur || r.pageLarge > 2 || r.debord?.length || r.coupes?.length || r.petits?.length || r.minuscules?.length).length;
console.log(`\nTOTAL : ${numero} écrans à ${LARGEUR} px, ${n} avec au moins un défaut.`);
