// Vérification TÉLÉPHONE des panneaux : cloche (notifications / messages / suggestions), personnes connectées,
// discussion, messagerie, personnes connectées des parents — remplis avec des contenus LONGS (injectés dans la
// page de démo seulement, rien n'est enregistré). Mesure : débordement à droite, panneau hors écran,
// texte coupé sans « … », texte trop petit (< 11 px), contraste insuffisant (< 4,5:1).
// Usage : node tools/guide/verifier_panneaux.mjs <dossier> [largeurs=320,360] [themes=light,dark]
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
const LARGEURS = (process.argv[3] || '320,360').split(',').map(Number);
const THEMES = (process.argv[4] || 'light,dark').split(',');
const nav = await lancer({});
const rapport = [];

const REMPLIR = `(() => {
  const long = 'Bonjour, la réunion des parents d’élèves de la classe de CM2 est reportée au jeudi 8 janvier à 16 h 30 dans la grande salle, merci de prévenir les autres familles. Lien : https://exemple-ecole-tres-longue-adresse.ci/informations/reunion-parents-2027';
  const nom = 'KOUASSI-N’GUESSAN Marie-Laurence Adjoua Épse Konan';
  const auj = new Date().toISOString().slice(0, 10), t = new Date().toISOString();
  DB.messagesInternes = [
    { id: 'x1', destinataireType: 'ecole', eleveId: (DB.eleves[0] || {}).id, contenu: long, auteurNom: nom, createdAt: t, lu: false },
    { id: 'x2', destinataireType: 'parent', eleveId: (DB.eleves[0] || {}).id, contenu: 'Votre enfant a oublié son cahier de mathématiques.', auteurNom: 'Le secrétariat — ' + nom, createdAt: t, lu: false },
    { id: 'x3', destinataireType: 'enseignant', contenu: 'Motsansespacepourtesterledebordementdutextedanslepanneau' + 'x'.repeat(40), createdAt: t, lu: false },
  ];
  DB.annoncesHoraires = [{ date: auj, contenu: long, createdAt: t }];
  DB.notificationsPortier = [{ id: 'n1', eleveNom: nom, createdAt: t, vue: false }];
  DB.messages = [{ contenu: long, date: auj, heure: '08:15' }];
  DB.suggestions = [{ id: 's1', contenu: long, auteurNom: nom, auteurRole: 'parent', createdAt: t, lu: false }];
  if (typeof bdan !== 'undefined') bdan.liste = [{ titre: 'Fête de fin d’année : spectacle des enfants, chants et goûter partagé avec toutes les familles' }];
  if (typeof rafraichirBulles === 'function') rafraichirBulles();
})()`;

function mesurer(){
  const W = innerWidth, H = innerHeight;
  const lum = c => { const m = c.match(/\\d+(\\.\\d+)?/g); if (!m) return null; const [r, g, b] = m.slice(0, 3).map(x => { x = x / 255; return x <= .03928 ? x / 12.92 : ((x + .055) / 1.055) ** 2.4; }); return { L: .2126 * r + .7152 * g + .0722 * b, a: m[3] === undefined ? 1 : +m[3] }; };
  const fond = el => { for (let a = el; a; a = a.parentElement) { const s = getComputedStyle(a); const l = lum(s.backgroundColor); if (l && l.a > .9) return l.L; if (s.backgroundImage !== 'none') return null; } return 1; };
  const zones = [...document.querySelectorAll('#centreNotif, #pcPanneau, #modalBackdrop.open .modal, .view.active')].filter(z => { const s = getComputedStyle(z); return s.display !== 'none' && !z.hidden && z.getBoundingClientRect().height > 0; });
  const res = { horsEcran: [], debord: [], coupes: [], petits: [], contraste: [] };
  const desc = e => (e.tagName.toLowerCase() + (e.id ? '#' + e.id : '') + (typeof e.className === 'string' && e.className ? '.' + e.className.trim().split(/\\s+/).slice(0, 2).join('.') : '')) + ' « ' + (e.innerText || '').trim().replace(/\\s+/g, ' ').slice(0, 40) + ' »';
  for (const z of zones) {
    if (z.matches('.view.active') && zones.length > 1) continue;   // on juge le panneau ouvert, pas la page dessous
    const rz = z.getBoundingClientRect();
    if (!z.matches('.view.active') && (rz.left < -1 || rz.right > W + 1 || rz.top < -1 || rz.bottom > H + 1)) res.horsEcran.push(desc(z) + ` [${Math.round(rz.top)},${Math.round(rz.bottom)}]`);
    for (const e of z.querySelectorAll('*')) {
      const r = e.getBoundingClientRect(); if (r.width < 1 || r.height < 1) continue;
      const s = getComputedStyle(e); if (s.visibility === 'hidden' || s.display === 'none' || e.closest('.sr-only, svg')) continue;
      let defilant = false; for (let a = e.parentElement; a && a !== z.parentElement; a = a.parentElement) { const sa = getComputedStyle(a); if (/auto|scroll/.test(sa.overflowX)) { defilant = true; break; } }
      if ((r.right > W + 1 || r.left < -1) && !defilant && r.right > 0) res.debord.push(desc(e) + ' →' + Math.round(r.right));
      const texte = [...e.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
      if (!texte) continue;
      if (e.scrollWidth > e.clientWidth + 2 && /hidden|clip/.test(s.overflowX) && s.textOverflow !== 'ellipsis') res.coupes.push(desc(e));
      if (parseFloat(s.fontSize) < 11) res.petits.push(desc(e) + ' ' + s.fontSize);
      const lt = lum(s.color), lf = fond(e);
      if (lt && lf !== null) { const c = (Math.max(lt.L, lf) + .05) / (Math.min(lt.L, lf) + .05); if (c < 4.5 && lt.a > .5) res.contraste.push(desc(e) + ' ' + c.toFixed(2)); }
    }
  }
  for (const k of Object.keys(res)) res[k] = [...new Set(res[k])].slice(0, 6);
  return res;
}

const ROLES = [['demo-direction', ''], ['demo-secretariat', ''], ['demo-enseignant', 'enseignant.html'], ['demo-parent', 'parent.html'], ['demo-portier', 'portier.html']];
for (const L of LARGEURS) for (const theme of THEMES) for (const [u, page] of ROLES) {
  const ctx = await nav.newContext({ viewport: { width: L, height: 720 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true, colorScheme: theme, serviceWorkers: 'block' });
  await ctx.addInitScript(([id, th]) => { localStorage.setItem('ecomaz_demo_utilisateur', id); window.__GUIDE__ = true; try { localStorage.setItem('ecomaz_theme', th); } catch (_e) {} }, [u, theme]);
  const p = await ctx.newPage();
  const erreurs = []; p.on('pageerror', e => erreurs.push(String(e)));
  await p.goto('http://localhost:5191/' + page, { waitUntil: 'load', timeout: 90000 }); await attendre(4500);
  const role = u.replace('demo-', '');
  await p.evaluate(() => { if (typeof closeModal === 'function') closeModal(); });
  await p.evaluate(REMPLIR); await attendre(400);
  const etape = async (nom, action, delai = 900) => {
    try { await p.evaluate(action); } catch (e) { rapport.push({ L, theme, role, nom, erreur: String(e).slice(0, 120) }); return; }
    await attendre(delai);
    const m = await p.evaluate(mesurer);
    rapport.push({ L, theme, role, nom, ...m });
    await p.screenshot({ path: join(DOSSIER, `${L}-${theme}-${role}-${nom}.png`) });
  };
  if (await p.$('#centreNotif')) {
    for (const o of ['notif', 'msg', 'sugg']) {
      await etape('cloche-' + o, `toggleBulle('${o}')`);
      await p.evaluate(() => toggleCentre(false)); await attendre(250);
    }
  }
  if (await p.$('#pcBtn')) {
    await etape('connectes', `pcBasculer(true)`, 1500);
    const id = await p.evaluate(() => (pc.liste.find(x => x.role !== 'portier') || {}).id);
    if (id) {
      await etape('discussion', `(async () => { pcOuvrirDiscussion('${id}'); await new Promise(r => setTimeout(r, 900)); const t = document.getElementById('pcTexte'); t.value = 'Bonjour, pouvez-vous me rappeler les horaires de la réunion de jeudi ? Motsansespacepourtesterledebordementdutexte' + 'x'.repeat(30); await pcEnvoyer(); t.value = 'Un message un peu plus long pour voir le retour à la ligne dans la zone de saisie du téléphone.'; })()`, 2200);
      await p.evaluate(() => closeModal()); await attendre(300);
    }
  }
  if (role === 'secretariat') await etape('messagerie', `go('messagerie')`, 1500);
  if (role === 'parent') {
    await etape('connectes-parent', `ouvrirConnectesParent()`, 1500);
    await p.evaluate(() => closeModal()); await attendre(300);
    await etape('messages-parent', `navParent('msg')`, 1500);
  }
  if (erreurs.length) rapport.push({ L, theme, role, erreurs });
  await ctx.close();
}
writeFileSync(join(DOSSIER, 'rapport.json'), JSON.stringify(rapport, null, 1));
await nav.close();
const pb = rapport.filter(r => r.erreur || r.erreurs || ['horsEcran', 'debord', 'coupes', 'petits', 'contraste'].some(k => r[k] && r[k].length));
console.log(`${rapport.length} écrans, ${pb.length} avec une remarque`);
