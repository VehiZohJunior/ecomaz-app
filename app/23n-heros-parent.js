/* =====================================================================
   CONSOLE DES PARENTS : HÉROS ANIMÉ ET PERSONNES CONNECTÉES (01/12/2026)
   Demande de Vehi Zoh Junior : une page d'accueil parent belle et moderne
   (même univers que la page de présentation : l'école, le flamboyant, le
   portail, le parent qui accompagne son enfant), la photo de profil bien
   visible, et une icône 👥 « Personnes connectées » : l'école connectée
   (direction, secrétariat, enseignants de SES enfants), le nombre de parents
   connectés, leurs noms d'appel et photos (choix du fondateur ; ni enfants,
   ni téléphone, ni email). Serveur : schema.sql section 139.
   Les animations s'arrêtent si le téléphone demande moins de mouvement.
   ===================================================================== */
const SCENE_PARENT = `<svg class="ph-scene" viewBox="0 0 600 520" aria-hidden="true" focusable="false"> <defs> <radialGradient id="pe-soleil" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="#3DDC97" stop-opacity=".55"/><stop offset="1" stop-color="#3DDC97" stop-opacity="0"/></radialGradient> <linearGradient id="pe-mur" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#E6EBF7"/></linearGradient> <linearGradient id="pe-toit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D9643F"/><stop offset="1" stop-color="#B8472B"/></linearGradient> <linearGradient id="pe-sol" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1B2C6E"/><stop offset="1" stop-color="#111E50"/></linearGradient> </defs> <circle cx="470" cy="96" r="96" fill="url(#pe-soleil)"/> <circle class="sc-soleil" cx="470" cy="96" r="38" fill="#3DDC97"/> <g class="sc-craie" fill="none" stroke="#FFFFFF" stroke-opacity=".28" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"> <path d="M60 70 l10 -26 l10 26 M64 60 h12"/><path d="M96 44 v26 h9 a6 6 0 0 0 0 -13 h-9 m9 0 a6 6 0 0 0 0 -13 h-9"/><path d="M142 50 a11 11 0 1 0 0 16"/> <path d="M300 54 l5 11 l12 1 l-9 8 l3 12 l-11 -6 l-11 6 l3 -12 l-9 -8 l12 -1 z"/> <path d="M200 92 h16 m-8 -8 v16 M228 92 h16 M262 86 h14 m-14 10 h14"/> </g> <ellipse cx="300" cy="430" rx="300" ry="76" fill="url(#pe-sol)"/> <ellipse cx="300" cy="414" rx="268" ry="40" fill="#22326B" opacity=".55"/> <!-- École --> <g class="sc-ecole" transform="translate(-34 26) scale(.9)"> <rect x="96" y="246" width="300" height="160" rx="10" fill="url(#pe-mur)"/> <path d="M78 252 L246 168 L414 252 Z" fill="url(#pe-toit)"/> <path d="M78 252 L414 252" stroke="#8F351F" stroke-width="6" stroke-linecap="round"/> <circle cx="246" cy="214" r="18" fill="#FFFFFF"/><circle cx="246" cy="214" r="13" fill="#0B1640"/> <path d="M246 206 v8 l6 4" stroke="#3DDC97" stroke-width="3" stroke-linecap="round" fill="none"/> <rect x="186" y="262" width="120" height="26" rx="8" fill="#0B1640"/> <text x="246" y="281" text-anchor="middle" font-family="Nunito, sans-serif" font-weight="900" font-size="15" letter-spacing="3" fill="#3DDC97">ÉCOLE</text> <g fill="#0B1640"><rect x="118" y="300" width="44" height="40" rx="6"/><rect x="176" y="300" width="44" height="40" rx="6"/><rect x="272" y="300" width="44" height="40" rx="6"/><rect x="330" y="300" width="44" height="40" rx="6"/></g> <g stroke="#3DDC97" stroke-width="3" opacity=".9"><path d="M140 300 v40 M118 320 h44 M198 300 v40 M176 320 h44 M294 300 v40 M272 320 h44 M352 300 v40 M330 320 h44"/></g> <rect x="226" y="330" width="40" height="76" rx="6" fill="#1B2C6E"/><circle cx="258" cy="370" r="3" fill="#3DDC97"/> <path d="M412 252 V 150" stroke="#C6CEEA" stroke-width="4" stroke-linecap="round"/> <path class="sc-drapeau" d="M414 152 h34 l-8 10 l8 10 h-34 z" fill="#3DDC97"/> </g> <!-- Flamboyant --> <g class="sc-arbre"> <path d="M520 410 C 516 360 512 330 498 304 M512 350 C 530 330 548 322 566 318 M506 330 C 486 318 470 314 452 316" stroke="#6B3F2A" stroke-width="12" stroke-linecap="round" fill="none"/> <g class="sc-feuillage"> <ellipse cx="508" cy="294" rx="92" ry="40" fill="#C8432A"/> <ellipse cx="470" cy="300" rx="54" ry="28" fill="#E4572E"/> <ellipse cx="552" cy="300" rx="52" ry="26" fill="#E4572E"/> <ellipse cx="512" cy="276" rx="60" ry="26" fill="#F2774A"/> <g fill="#FFB38A"><circle cx="470" cy="286" r="4"/><circle cx="500" cy="270" r="3.5"/><circle cx="536" cy="282" r="4"/><circle cx="560" cy="296" r="3"/><circle cx="450" cy="302" r="3"/><circle cx="520" cy="300" r="3.5"/><circle cx="488" cy="306" r="3"/></g> <g fill="#2E8B57"><ellipse cx="438" cy="292" rx="12" ry="5" transform="rotate(-20 438 292)"/><ellipse cx="580" cy="286" rx="12" ry="5" transform="rotate(25 580 286)"/></g> </g> <g class="sc-petales" fill="#F2774A"><circle cx="470" cy="360" r="3"/><circle cx="540" cy="380" r="2.5"/><circle cx="500" cy="396" r="3"/></g> </g> <!-- Portail --> <g class="sc-portail" transform="translate(-6 14)"> <rect x="24" y="322" width="16" height="86" rx="4" fill="#C6CEEA"/><rect x="20" y="314" width="24" height="12" rx="4" fill="#E2E6F0"/> <g stroke="#C6CEEA" stroke-width="4" stroke-linecap="round"><path d="M40 340 H 86 M40 396 H 86 M52 340 v56 M64 340 v56 M76 340 v56"/></g> </g> <!-- Parent et enfant --> <g class="sc-famille" transform="translate(-14 14)"> <circle cx="92" cy="350" r="12" fill="#7A4A32"/> <path d="M74 412 c0 -30 8 -46 18 -46 s18 16 18 46 z" fill="#3DDC97"/> <path d="M106 384 l14 8" stroke="#7A4A32" stroke-width="6" stroke-linecap="round"/> <circle cx="128" cy="374" r="9" fill="#7A4A32"/> <path d="M116 412 c0 -20 5 -30 12 -30 s12 10 12 30 z" fill="#F2B84B"/> <rect x="134" y="386" width="12" height="16" rx="3" fill="#E4572E"/> </g> </svg>`;
const cnxParent = { data: null, minuterie: null };

function dateLongueParent(){
  try{ const t = new Date().toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' }); return t.charAt(0).toUpperCase() + t.slice(1); }catch(_e){ return ''; }
}
function etatEnfantAujourdhui(e){
  const auj = todayISO();
  const p = (DB.presencesSemaine || DB.presencesEleves || []).find(x => x.eleveId === e.id && x.date === auj);
  if(!p) return ['attente', 'Appel pas encore fait'];
  if(p.statut === 'Absent') return ['absent', 'Absent(e) aujourd’hui'];
  if(p.statut === 'Retard') return ['retard', 'À l’école (en retard)'];
  return ['present', 'À l’école'];
}
// Le héros de la console des parents (remplace l'ancien bandeau bleu et le « Bonjour »)
function renderHerosParent(mesEnfants){
  const m = DB.meta || {}, apercu = apercuParentDirection();
  let reste = null;
  if(m.scolariteVisibleParents){ versementsSaisisParent(); if(DB.versementsSaisis === true) reste = mesEnfants.reduce((t, e) => { const i = scolariteEleveParEcheance(e.id); return t + (i.total ? i.reste : 0); }, 0); }
  const presents = mesEnfants.filter(e => ['present', 'retard'].includes(etatEnfantAujourdhui(e)[0])).length;
  const salut = salutation().replace(/^Bonjour,?\s*/, '');
  const masque = montantsMasques();
  const actions = [
    reste != null ? { lib: 'Payer', ic: 'wallet', action: "allerSectionParent('.enfant-scolarite')", principal: true } : null,
    { lib: 'Signaler une absence', ic: 'calendar', action: 'ouvrirSignalerAbsence()', principal: reste == null },
    { lib: 'Écrire à l’école', ic: 'mail', action: "navParent('msg')" },
  ].filter(Boolean);
  return `<section class="ph-heros" aria-labelledby="phTitre">
    <div class="ph-fond" aria-hidden="true"><span class="ph-bulle b1"></span><span class="ph-bulle b2"></span><span class="ph-bulle b3"></span><span class="ph-grain"></span></div>
    <div class="ph-haut em-rise" style="--i:0">
      <span class="ph-logo" aria-hidden="true">${m.logo ? `<img src="${escapeHtml(m.logo)}" alt="">` : escapeHtml((m.nomEcole || 'E').trim().charAt(0))}</span>
      <span class="ph-ecole"><small>Console des parents</small><strong>${escapeHtml(m.nomEcole || 'EcoMaZ')}</strong></span>
      ${apercu ? '' : `<button type="button" class="ph-connectes" onclick="ouvrirConnectesParent()" aria-label="Personnes connectées">
        <span class="ph-pouls" aria-hidden="true"></span><span id="phNbConnectes">${cnxParent.data ? nbConnectesParent() : '…'}</span><span class="ph-cnx-lib">en ligne</span></button>`}
    </div>
    <div class="ph-grille">
      <div class="ph-texte">
        <p class="ph-date em-rise" style="--i:1">${escapeHtml(dateLongueParent())}</p>
        <h1 id="phTitre" class="ph-titre em-rise" style="--i:2">Bonjour${salut ? ',' : ''} <span class="ph-nom"><span class="ph-surligne">${escapeHtml(salut || 'chers parents')}</span>&nbsp;<span class="ph-main" aria-hidden="true">👋</span></span></h1>
        <p class="ph-sous em-rise" style="--i:3">${mesEnfants.length > 1 ? 'Voici la journée de vos enfants.' : 'Voici la journée de votre enfant.'} L’école vous tient informé(e), en direct.</p>
        <ul class="ph-enfants em-rise" style="--i:4" aria-label="${mesEnfants.length > 1 ? 'Mes enfants' : 'Mon enfant'} aujourd’hui">
          ${mesEnfants.map(e => { const [cl, lib] = etatEnfantAujourdhui(e); return `<li class="ph-enfant ${cl}">
            <span class="ph-ini" aria-hidden="true">${escapeHtml(((e.prenom || '?')[0] || '?').toUpperCase())}</span>
            <span class="ph-enf-txt"><strong>${escapeHtml(e.prenom || e.nom)}</strong><small>${escapeHtml(classeName(e.classeId))}</small></span>
            <span class="ph-statut"><span class="ph-point" aria-hidden="true"></span>${lib}</span></li>`; }).join('')}
        </ul>
        <div class="ph-actions em-rise" style="--i:5">${actions.map(a => `<button type="button" class="ph-btn${a.principal ? ' principal' : ''}" onclick="${a.action}">${icone(a.ic)}<span>${escapeHtml(a.lib)}</span></button>`).join('')}</div>
      </div>
      <div class="ph-visuel" aria-hidden="true">
        ${SCENE_PARENT}
        <div class="ph-carte c-presence"><span class="ph-carte-ic">${icone('circle-check')}</span><span><small>À l’école aujourd’hui</small><strong>${presents} / ${mesEnfants.length}</strong></span></div>
        ${reste != null ? `<div class="ph-carte c-scol"><span class="ph-carte-ic">${icone('wallet')}</span><span><small>Reste à payer</small><strong data-montant="${escapeHtml(fmtFCFA(reste))}">${masque ? '•••••• F CFA' : escapeHtml(fmtFCFA(reste))}</strong></span></div>` : ''}
      </div>
    </div>
    ${reste != null ? `<button type="button" class="ph-oeil" aria-pressed="${masque}" onclick="basculerMontant(); rafraichirAccueil()">${icone('eye')}<span>${masque ? 'Afficher le reste à payer' : 'Masquer le reste à payer'}</span></button>` : ''}
    ${apercu ? '' : renderHerosMoi()}
  </section>`;
}
// « Ma photo » dans le héros : bien visible tant que le parent n'en a pas
function renderHerosMoi(){
  const d = photoDe(session.userId);
  return `<button type="button" class="ph-moi${d ? '' : ' sans'}" id="phHerosMoi" onclick="ouvrirMaPhoto()">
    <span class="ph-moi-av">${d ? `<img class="ph-img" src="${d}" alt="">` : escapeHtml(pcInitiales(session.nomComplet || '?'))}</span>
    <span>${d ? 'Changer ma photo' : '📸 Ajouter ma photo de profil'}</span></button>`;
}
function majHerosMoi(){ const b = document.getElementById('phHerosMoi'); if(b) b.outerHTML = renderHerosMoi(); }

/* ------------------------------ Personnes connectées ------------------------------ */
function nbConnectesParent(){
  const d = cnxParent.data; if(!d) return 0;
  return (d.ecole || []).filter(p => p.en_ligne).length + Number(d.nb_parents || 0);
}
async function majConnectesParent(){
  if(ui.role !== 'parent' || apercuParentDirection()) return;
  try{
    const { data, error } = await sb.rpc('connectes_pour_parent'); if(error) throw error;
    cnxParent.data = data || { ecole: [], parents: [], nb_parents: 0 };
    const n = document.getElementById('phNbConnectes'); if(n) n.textContent = nbConnectesParent();
    if(typeof chargerPhotos === 'function') await chargerPhotos([...(data.ecole || []), ...(data.parents || [])].map(p => ({ id: p.id, photo_maj: p.photo_maj })));
    if(document.getElementById('cnxParentListe')) document.getElementById('cnxParentListe').innerHTML = renderListeConnectesParent();
  }catch(_e){}
}
function demarrerConnectesParent(){
  if(ui.role !== 'parent' || apercuParentDirection()) return;
  majConnectesParent();
  clearInterval(cnxParent.minuterie);
  cnxParent.minuterie = setInterval(() => { if(!document.hidden) majConnectesParent(); }, 60000);
}
function depuisQuand(iso){
  if(!iso) return 'pas encore connecté(e)';
  const min = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
  if(min < 60) return `vu(e) il y a ${Math.max(1, min)} min`;
  if(min < 1440) return `vu(e) il y a ${Math.round(min / 60)} h`;
  return `vu(e) le ${fmtDate(String(iso).slice(0, 10))}`;
}
function renderListeConnectesParent(){
  const d = cnxParent.data;
  if(!d) return '<p class="hint">Chargement…</p>';
  const av = (p, nom, voyant) => `<span class="cp-av">${photoOuInitiales(p.id, nom)}${voyant ? '<span class="cp-voyant" aria-hidden="true"></span>' : ''}</span>`;
  const ecole = d.ecole || [], parents = d.parents || [];
  return `<section class="cp-groupe"><h3>L’école <span class="badge green">${ecole.filter(p => p.en_ligne).length} en ligne</span></h3>
      ${ecole.length ? `<ul class="cp-liste">${ecole.map(p => `<li class="cp-ligne${p.en_ligne ? '' : ' hors'}">${av(p, p.nom, p.en_ligne)}
        <span class="cp-txt"><strong>${escapeHtml(p.nom)}</strong><small>${escapeHtml(p.libelle || '')}</small></span>
        <span class="cp-etat">${p.en_ligne ? 'En ligne' : escapeHtml(depuisQuand(p.vu_le))}</span></li>`).join('')}</ul>` : '<p class="hint">Personne pour l’instant.</p>'}
    </section>
    <section class="cp-groupe"><h3>Parents d’élèves <span class="badge blue">${Number(d.nb_parents || 0)} connecté(s)</span></h3>
      ${parents.length ? `<ul class="cp-grille">${parents.map(p => `<li class="cp-parent">${av(p, p.nom, true)}<span>${escapeHtml(p.moi ? 'Moi' : p.nom)}</span></li>`).join('')}</ul>` : '<p class="hint">Aucun autre parent connecté en ce moment.</p>'}
      <p class="hint cp-note">On ne voit d’un parent que son nom d’appel et sa photo : jamais ses enfants, son téléphone ni son email.</p>
    </section>`;
}
function ouvrirConnectesParent(){
  openModal('👥 Personnes connectées', `<div id="cnxParentListe" class="cp-zone">${renderListeConnectesParent()}</div>`);
  majConnectesParent();
}
