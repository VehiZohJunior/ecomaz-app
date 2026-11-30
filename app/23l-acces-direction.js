/* =====================================================================
   LA DIRECTION SE CONNECTE À TOUTES LES INTERFACES (01/12/2026)
   Demande de Vehi Zoh Junior : le directeur / la directrice se connecte à
   l'application principale, à l'interface Portier et à la console Parent.
   - Portier : la direction l'utilise réellement (signaler une arrivée, voir
     les sorties autorisées) — règle serveur : schema.sql section 136.
   - Console Parent : APERÇU en lecture seule. La direction choisit un élève
     et voit la console comme ses parents ; aucune action n'est envoyée à la
     place d'un parent (paiement, absence, permission…).
   Entrée : app/07 entrerSelonRole (window.__apercuDirection = 'parent' | 'portier').
   ===================================================================== */
const apercuDir = { eleves: null, choisi: null, base: null, recherche: '', classe: null };

function lienInterface(page){
  const id = session.ecoleId || (DB && DB.meta && DB.meta.id) || '';
  return page + (id ? '?ecole=' + encodeURIComponent(id) : '');
}
function ouvrirInterface(qui){
  if(qui === 'parent') location.href = lienInterface('parent.html');
  else if(qui === 'portier') location.href = lienInterface('portier.html');
  else location.href = 'index.html';
}

/* ------------------------- Lecture seule (aperçu parent) ------------------------- */
const MSG_APERCU = 'Aperçu de la direction : cette action est réservée aux parents.';
function erreurApercu(){ return { message: MSG_APERCU, code: 'apercu' }; }
// Objet « requête » qui accepte tous les enchaînements (.select().eq()…) et finit en erreur
function requeteBloquee(){
  const resultat = { data: null, error: erreurApercu(), count: null, status: 403 };
  const p = new Proxy(function(){}, {
    get(_t, prop){
      if(prop === 'then') return (ok, ko) => { toast(MSG_APERCU); return Promise.resolve(resultat).then(ok, ko); };
      return () => p;
    },
    apply(){ return p; },
  });
  return p;
}
function activerLectureSeuleApercu(){
  if(sb.__apercuActif) return;
  sb.__apercuActif = true;
  const from = sb.from.bind(sb);
  sb.from = (table) => {
    const b = from(table);
    ['insert', 'update', 'upsert', 'delete'].forEach(m => { b[m] = () => requeteBloquee(); });
    return b;
  };
  const rpc = sb.rpc.bind(sb);
  const ECRITURE = /^(applaudir|enregistrer|creer|definir|marquer|repondre|signaler_(?!presence)|utiliser|payer|annuler|valider|envoyer|supprimer|modifier|demander|lier|relier|ajouter)/;
  sb.rpc = (nom, args, o) => ECRITURE.test(nom) ? requeteBloquee() : rpc(nom, args, o);
  if(sb.functions && sb.functions.invoke){
    sb.functions.invoke = async () => { toast(MSG_APERCU); return { data: null, error: erreurApercu() }; };
  }
}

/* ------------------------- Aperçu confidentiel (01/12/2026) -------------------------
   Demande du fondateur : les informations d'un enfant (scolarité, santé, vie, conduite,
   notes…) ne doivent jamais s'afficher d'office. L'aperçu s'ouvre sur un écran neutre ;
   la direction choisit un élève par une recherche ou par classe, et SEULES les données de
   cet élève sont alors montrées. Rien n'est retenu d'une ouverture à l'autre.
   Les données chargées pour l'aperçu restent dans apercuDir.base (jamais affichées
   telles quelles) : la console ne reçoit qu'une copie filtrée sur l'élève choisi. */
const COLLECTIONS_COMMUNES = new Set(['classes', 'tableauHonneur', 'actualitesAffichage', 'menusCantine', 'applaudissements', 'annoncesHoraires', 'horairesAnnonces', 'meta']);
function filtrerDBApercu(id){
  const base = apercuDir.base || {}, e = id ? (base.eleves || []).find(x => x.id === id) : null, cl = e ? e.classeId : null;
  const D = {};
  const garder = r => {
    if(!r || typeof r !== 'object') return !!e;
    if(r.destinataireType === 'enseignant' || r.destinataireRole === 'Enseignant') return false;   // messages destinés au personnel
    if('eleveId' in r) return !!e && r.eleveId === id;
    if(Array.isArray(r.eleveIds)) return !!e && r.eleveIds.includes(id);
    if(Array.isArray(r.classeIds)) return !r.classeIds.length || (!!cl && r.classeIds.includes(cl));
    if('classeId' in r) return !r.classeId || (!!cl && r.classeId === cl);
    return !!e;
  };
  Object.keys(base).forEach(k => {
    const v = base[k];
    if(k === 'eleves') D.eleves = e ? [e] : [];
    else if(COLLECTIONS_COMMUNES.has(k) || !v || typeof v !== 'object') D[k] = v;
    else if(Array.isArray(v)) D[k] = v.filter(garder);
    else if(k === 'bulletinsComments'){ D[k] = {}; if(e) Object.keys(v).forEach(c => { if(c.startsWith(id + '_')) D[k][c] = v[c]; }); }
    else D[k] = e ? v : (Array.isArray(v) ? [] : {});
  });
  return D;
}
function preparerApercuParent(){
  activerLectureSeuleApercu();
  // Déconnexion depuis l'aperçu : on recharge (la lecture seule ne doit pas survivre à un autre compte)
  window.logoutRole = async () => { try{ await deconnexion(); }catch(_e){} location.href = 'index.html'; };
  apercuDir.base = DB;
  apercuDir.eleves = (DB.eleves || []).filter(e => e.statut === 'Actif' || !e.statut)
    .sort((a, b) => String(a.nom).localeCompare(String(b.nom)) || String(a.prenom).localeCompare(String(b.prenom)));
  apercuDir.choisi = null; apercuDir.recherche = ''; apercuDir.classe = null;
  try{ sessionStorage.removeItem('ecomaz_apercu_eleve'); }catch(_e){}
  DB = filtrerDBApercu(null);
}
function majConsoleApercu(){
  $('#viewContainer').innerHTML = renderParentDashboard();
  const nav = document.getElementById('parentNav'); if(nav && typeof renderNavParent === 'function') nav.innerHTML = renderNavParent('accueil');
  afficherBandeauApercu();
  window.scrollTo(0, 0);
}
function choisirEleveApercu(id){
  if(!(apercuDir.eleves || []).some(e => e.id === id)) return;
  apercuDir.choisi = id;
  DB = filtrerDBApercu(id);
  majConsoleApercu();
}
function fermerEleveApercu(){
  apercuDir.choisi = null;
  DB = filtrerDBApercu(null);
  majConsoleApercu();
}
// Écran neutre de l'aperçu : aucun élève affiché tant que la direction n'en a pas choisi un
function renderChoixEleveApercu(){
  const q = (apercuDir.recherche || '').trim().toLowerCase();
  const classes = (apercuDir.base && apercuDir.base.classes || []).filter(c => (apercuDir.eleves || []).some(e => e.classeId === c.id));
  const nomClasse = id => { const c = classes.find(x => x.id === id); return c ? c.nom : ''; };
  let liste = [];
  if(q.length >= 2) liste = (apercuDir.eleves || []).filter(e => `${e.nom} ${e.prenom} ${e.prenom} ${e.nom}`.toLowerCase().includes(q)).slice(0, 20);
  else if(apercuDir.classe) liste = (apercuDir.eleves || []).filter(e => e.classeId === apercuDir.classe);
  const ligne = e => `<li><button type="button" class="ap-eleve" onclick="choisirEleveApercu('${e.id}')">
      <span class="ap-ini" aria-hidden="true">${escapeHtml(((e.prenom || '?')[0] || '?').toUpperCase())}</span>
      <span class="ap-id"><strong>${escapeHtml(e.nom + ' ' + e.prenom)}</strong><small>${escapeHtml(nomClasse(e.classeId))}</small></span>
      <span class="ap-ouvrir">Ouvrir ›</span></button></li>`;
  const m = (apercuDir.base && apercuDir.base.meta) || {};
  return `<div class="view active">
  <section class="ph-heros ph-heros-dir" aria-labelledby="apTitre">
    <div class="ph-fond" aria-hidden="true"><span class="ph-bulle b1"></span><span class="ph-bulle b2"></span><span class="ph-bulle b3"></span><span class="ph-grain"></span></div>
    <div class="ph-haut em-rise" style="--i:0">
      <span class="ph-logo" aria-hidden="true">${m.logo ? `<img src="${escapeHtml(m.logo)}" alt="">` : escapeHtml((m.nomEcole || 'E').trim().charAt(0))}</span>
      <span class="ph-ecole"><small>Accès de la direction</small><strong>${escapeHtml(m.nomEcole || 'EcoMaZ')}</strong></span>
      <span class="ph-connectes ph-cadenas-pill">${window.EmIcones ? EmIcones.svg('lock-keyhole') : '🔒'}<span>Confidentiel</span></span>
    </div>
    <div class="ph-grille">
      <div class="ph-texte">
        <p class="ph-date em-rise" style="--i:1">${escapeHtml(typeof dateLongueParent === 'function' ? dateLongueParent() : '')}</p>
        <h1 id="apTitre" class="ph-titre em-rise" style="--i:2">Console des parents, <span class="ph-surligne">aperçu confidentiel</span></h1>
        <p class="ph-sous em-rise" style="--i:3">Voyez la console exactement comme les parents d’un élève la voient. Tout reste fermé tant que vous n’avez pas choisi un élève.</p>
        <ul class="ph-garanties em-rise" style="--i:4">
          <li>${icone('shield')}Réservé à la direction</li><li>${icone('eye')}Lecture seule</li><li>${icone('lock')}Rien ne reste affiché</li>
        </ul>
      </div>
      <div class="ph-visuel" aria-hidden="true">
        ${typeof SCENE_PARENT === 'string' ? SCENE_PARENT : ''}
        <div class="ph-carte c-presence"><span class="ph-carte-ic">${icone('users')}</span><span><small>Élèves</small><strong>${(apercuDir.eleves || []).length}</strong></span></div>
        <div class="ph-carte c-scol"><span class="ph-carte-ic">${icone('school')}</span><span><small>Classes</small><strong>${classes.length}</strong></span></div>
      </div>
    </div>
  </section>
  <section class="ap-choix em-rise" style="--i:5" aria-label="Choisir un élève">
    <h2 class="ap-titre-choix">Choisir un élève</h2>
    <label class="ap-recherche"><span class="sr-only">Rechercher un élève</span>
      <input type="search" id="apRecherche" value="${escapeHtml(apercuDir.recherche || '')}" placeholder="Tapez le nom de l’élève…" autocomplete="off"
        oninput="apercuDir.recherche=this.value; apercuDir.classe=null; majChoixApercu()"></label>
    ${q.length >= 2 ? '' : `<div class="ap-classes" role="group" aria-label="Choisir une classe">${classes.map(c => `<button type="button" class="ap-classe${apercuDir.classe === c.id ? ' actif' : ''}" aria-pressed="${apercuDir.classe === c.id}" onclick="apercuDir.classe=${apercuDir.classe === c.id ? 'null' : `'${c.id}'`}; majChoixApercu()">${escapeHtml(c.nom)}</button>`).join('')}</div>`}
    <div id="apResultats">${liste.length ? `<ul class="ap-liste">${liste.map(ligne).join('')}</ul>`
      : `<p class="ap-vide">${q.length >= 2 ? 'Aucun élève à ce nom.' : 'Tapez au moins 2 lettres du nom, ou choisissez une classe.'}</p>`}</div>
  </section></div>`;
}
function majChoixApercu(){
  const champ = document.getElementById('apRecherche'), pos = champ ? champ.selectionStart : null;
  $('#viewContainer').innerHTML = renderChoixEleveApercu();
  const c = document.getElementById('apRecherche'); if(c && pos !== null){ c.focus(); c.setSelectionRange(pos, pos); }
}

/* ------------------------------ Bandeau de l'aperçu ------------------------------ */
function afficherBandeauApercu(){
  const qui = window.__apercuDirection; if(!qui) return;
  let b = document.getElementById('bandeauApercu');
  if(!b){ b = document.createElement('div'); b.id = 'bandeauApercu'; b.className = 'bandeau-apercu'; b.setAttribute('role', 'region'); b.setAttribute('aria-label', 'Accès de la direction'); document.body.prepend(b); }
  const e = qui === 'parent' && apercuDir.choisi ? (apercuDir.eleves || []).find(x => x.id === apercuDir.choisi) : null;
  const classe = e ? ((apercuDir.base && apercuDir.base.classes || []).find(c => c.id === e.classeId) || {}).nom || '' : '';
  b.innerHTML = qui === 'parent'
    ? `<span class="ba-titre">👁 Aperçu de la direction <small>lecture seule · confidentiel</small></span>
       ${e ? `<span class="ba-eleve" title="Élève affiché">${escapeHtml(e.prenom)} ${escapeHtml(String(e.nom || '').slice(0, 1))}.${classe ? ' · ' + escapeHtml(classe) : ''}</span>
         <button type="button" class="ba-fermer" onclick="fermerEleveApercu()">✕ Fermer cet élève</button>` : ''}
       <button type="button" class="ba-retour" onclick="ouvrirInterface('principale')">↩ Application principale</button>`
    : `<span class="ba-titre">🚪 Interface Portier <small>connecté(e) en tant que direction</small></span>
       <button type="button" class="ba-retour" onclick="ouvrirInterface('principale')">↩ Application principale</button>`;
  document.body.classList.add('avec-bandeau-apercu');
}

/* ---------------- Écran d'ouverture dans l'application principale ---------------- */
function renderOuvrirInterface(qui){
  const parent = qui === 'parent';
  return `<div class="view active"><div class="panel ouvrir-interface">
    <div class="oi-ic" aria-hidden="true">${parent ? '👪' : '🚪'}</div>
    <h2>${parent ? 'Console des parents — aperçu de la direction' : 'Interface Portier'}</h2>
    <p class="hint">${parent
      ? 'Voyez exactement ce que voient les parents d’un élève. L’aperçu s’ouvre fermé : aucune information d’élève ne s’affiche tant que vous n’en avez pas choisi un (recherche par nom ou par classe). C’est un aperçu en <strong>lecture seule</strong> : aucun paiement, aucune absence ni permission n’est envoyé à la place d’un parent.'
      : 'Utilisez le portail comme le portier : signaler l’arrivée d’un parent (l’enseignant est prévenu), voir les sorties autorisées du jour.'}</p>
    <div class="form-actions" style="justify-content:flex-start;">
      <button type="button" class="btn" onclick="ouvrirInterface('${qui}')">${parent ? 'Ouvrir la console des parents' : 'Ouvrir l’interface Portier'}</button>
    </div>
    <p class="hint" style="margin-top:10px;">Vous restez connecté(e) avec votre compte de direction. Un bandeau en haut permet de revenir à l’application principale.</p>
  </div></div>`;
}
