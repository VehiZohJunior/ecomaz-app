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
const apercuDir = { eleves: null, choisi: null };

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

/* ------------------------------ Bandeau de l'aperçu ------------------------------ */
function preparerApercuParent(){
  activerLectureSeuleApercu();
  // Déconnexion depuis l'aperçu : on recharge (la lecture seule ne doit pas survivre à un autre compte)
  window.logoutRole = async () => { try{ await deconnexion(); }catch(_e){} location.href = 'index.html'; };
  apercuDir.eleves = (DB.eleves || []).filter(e => e.statut === 'Actif' || !e.statut)
    .sort((a, b) => String(a.nom).localeCompare(String(b.nom)) || String(a.prenom).localeCompare(String(b.prenom)));
  let choisi = null; try{ choisi = sessionStorage.getItem('ecomaz_apercu_eleve'); }catch(_e){}
  if(!apercuDir.eleves.some(e => e.id === choisi)) choisi = apercuDir.eleves[0] ? apercuDir.eleves[0].id : null;
  apercuDir.choisi = choisi;
  DB.eleves = apercuDir.eleves.filter(e => e.id === choisi);
}
function choisirEleveApercu(id){
  apercuDir.choisi = id;
  try{ sessionStorage.setItem('ecomaz_apercu_eleve', id); }catch(_e){}
  DB.eleves = (apercuDir.eleves || []).filter(e => e.id === id);
  $('#viewContainer').innerHTML = renderParentDashboard();
  afficherBandeauApercu();
  window.scrollTo(0, 0);
}
function afficherBandeauApercu(){
  const qui = window.__apercuDirection; if(!qui) return;
  let b = document.getElementById('bandeauApercu');
  if(!b){ b = document.createElement('div'); b.id = 'bandeauApercu'; b.className = 'bandeau-apercu'; b.setAttribute('role', 'region'); b.setAttribute('aria-label', 'Accès de la direction'); document.body.prepend(b); }
  const classe = id => { const c = (DB.classes || []).find(x => x.id === id); return c ? c.nom : ''; };
  b.innerHTML = qui === 'parent'
    ? `<span class="ba-titre">👁 Aperçu de la direction <small>lecture seule</small></span>
       <label class="ba-choix"><span>Console des parents de</span>
         <select onchange="choisirEleveApercu(this.value)" aria-label="Élève dont vous voyez la console parent">
           ${(apercuDir.eleves || []).map(e => `<option value="${e.id}" ${e.id === apercuDir.choisi ? 'selected' : ''}>${escapeHtml(e.nom + ' ' + e.prenom)}${classe(e.classeId) ? ' — ' + escapeHtml(classe(e.classeId)) : ''}</option>`).join('')}
         </select></label>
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
      ? 'Voyez exactement ce que voient les parents : choisissez un élève en haut de la console. C’est un aperçu en <strong>lecture seule</strong> : aucun paiement, aucune absence ni permission n’est envoyé à la place d’un parent.'
      : 'Utilisez le portail comme le portier : signaler l’arrivée d’un parent (l’enseignant est prévenu), voir les sorties autorisées du jour.'}</p>
    <div class="form-actions" style="justify-content:flex-start;">
      <button type="button" class="btn" onclick="ouvrirInterface('${qui}')">${parent ? 'Ouvrir la console des parents' : 'Ouvrir l’interface Portier'}</button>
    </div>
    <p class="hint" style="margin-top:10px;">Vous restez connecté(e) avec votre compte de direction. Un bandeau en haut permet de revenir à l’application principale.</p>
  </div></div>`;
}
