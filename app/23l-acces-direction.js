/* =====================================================================
   LA DIRECTION SE CONNECTE À TOUTES LES INTERFACES (01/12/2026)
   Demande de Vehi Zoh Junior : le directeur / la directrice se connecte à
   l'application principale, à l'interface Portier et à la console Parent.
   - Portier : la direction l'utilise réellement (signaler une arrivée, voir
     les sorties autorisées) — règle serveur : schema.sql section 136.
   - Console Parent : ACCÈS TOTAL depuis le 25/12/2026 (tous les élèves, actions
     signées par la direction ; seul le paiement en ligne reste aux parents).
   Entrée : app/07 entrerSelonRole (window.__apercuDirection = 'parent' | 'portier').
   ===================================================================== */
const apercuDir = { eleves: null, base: null };

function lienInterface(page){
  const id = session.ecoleId || (DB && DB.meta && DB.meta.id) || '';
  return page + (id ? '?ecole=' + encodeURIComponent(id) : '');
}
function ouvrirInterface(qui){
  if(qui === 'parent') location.href = lienInterface('parent.html');
  else if(qui === 'portier') location.href = lienInterface('portier.html');
  else location.href = 'index.html';
}

/* ------------------- Accès total de la direction (25/12/2026) -------------------
   Demande du fondateur : « accès total à la console parent, pas un accès limité ».
   - La console s'ouvre directement avec TOUS les élèves de l'école (plus d'écran de choix).
   - La direction peut agir (absence, objet perdu, permission, document, message, applaudir…) :
     chaque action est enregistrée sous SON compte et signée « (direction) », jamais au nom
     d'un parent — règles serveur : schema.sql section 144.
   - Seul le paiement en ligne reste réservé aux parents (c'est leur argent). */
const MSG_PAIEMENT_PARENTS = 'Le paiement en ligne est réservé aux parents.';
function activerLimitesApercu(){
  if(sb.__apercuActif) return;
  sb.__apercuActif = true;
  // L'abonnement aux notifications des parents n'a pas de sens pour le compte de la direction
  const rpc = sb.rpc.bind(sb);
  sb.rpc = (nom, args, o) => nom === 'enregistrer_abonnement_push'
    ? Promise.resolve({ data: null, error: { message: 'Notifications réservées aux comptes parents.', code: 'apercu' } })
    : rpc(nom, args, o);
  if(sb.functions && sb.functions.invoke){
    const invoke = sb.functions.invoke.bind(sb.functions);
    sb.functions.invoke = async (nom, o) => {
      if(nom === 'initier-paiement-en-ligne'){ toast(MSG_PAIEMENT_PARENTS); return { data: null, error: { message: MSG_PAIEMENT_PARENTS, code: 'apercu' } }; }
      return invoke(nom, o);
    };
  }
}

// Données de la console : tous les élèves, sans les messages destinés au personnel enseignant
function filtrerDBApercu(){
  const base = apercuDir.base || {}, D = {};
  const garder = r => !(r && typeof r === 'object' && (r.destinataireType === 'enseignant' || r.destinataireRole === 'Enseignant'));
  Object.keys(base).forEach(k => {
    const v = base[k];
    if(k === 'eleves') D.eleves = apercuDir.eleves || [];
    else if(Array.isArray(v)) D[k] = v.filter(garder);
    else D[k] = v;
  });
  return D;
}
function preparerApercuParent(){
  activerLimitesApercu();
  // Déconnexion depuis la console : on recharge (les réglages de la direction ne doivent pas survivre à un autre compte)
  window.logoutRole = async () => { try{ await deconnexion(); }catch(_e){} location.href = 'index.html'; };
  apercuDir.base = DB;
  apercuDir.eleves = (DB.eleves || []).filter(e => e.statut === 'Actif' || !e.statut)
    .sort((a, b) => String(a.nom).localeCompare(String(b.nom)) || String(a.prenom).localeCompare(String(b.prenom)));
  try{ sessionStorage.removeItem('ecomaz_apercu_eleve'); }catch(_e){}
  DB = filtrerDBApercu();
}

/* ------------------------------ Bandeau de la direction ------------------------------ */
function afficherBandeauApercu(){
  const qui = window.__apercuDirection; if(!qui) return;
  let b = document.getElementById('bandeauApercu');
  if(!b){ b = document.createElement('div'); b.id = 'bandeauApercu'; b.className = 'bandeau-apercu'; b.setAttribute('role', 'region'); b.setAttribute('aria-label', 'Accès de la direction'); document.body.prepend(b); }
  const n = (apercuDir.eleves || []).length;
  b.innerHTML = qui === 'parent'
    ? `<span class="ba-titre">🎩 Console des parents <small>accès total de la direction · ${n} élève${n > 1 ? 's' : ''}</small></span>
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
    <h2>${parent ? 'Console des parents — accès total de la direction' : 'Interface Portier'}</h2>
    <p class="hint">${parent
      ? 'La console des parents s’ouvre avec <strong>tous les élèves</strong> de l’école. Vous pouvez tout voir et tout utiliser : signaler une absence ou un objet perdu, demander une permission ou un document, écrire, applaudir… Chaque action est enregistrée <strong>au nom de la direction</strong>, jamais au nom d’un parent. Seul le paiement en ligne reste réservé aux parents.'
      : 'Utilisez le portail comme le portier : signaler l’arrivée d’un parent (l’enseignant est prévenu), voir les sorties autorisées du jour.'}</p>
    <div class="form-actions" style="justify-content:flex-start;">
      <button type="button" class="btn" onclick="ouvrirInterface('${qui}')">${parent ? 'Ouvrir la console des parents' : 'Ouvrir l’interface Portier'}</button>
    </div>
    <p class="hint" style="margin-top:10px;">Vous restez connecté(e) avec votre compte de direction. Un bandeau en haut permet de revenir à l’application principale.</p>
  </div></div>`;
}
