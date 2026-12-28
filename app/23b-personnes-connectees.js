/* =====================================================================
   PERSONNES CONNECTÉES + MESSAGES ENTRE COLLÈGUES (26/11/2026)
   Demande de Vehi Zoh Junior : « comme sur Messenger ».
   - Barre du haut : bouton 👥 avec le nombre de personnes connectées
     et une pastille rouge s'il y a des messages non lus.
   - Liste dépliable : voyant VERT = connecté, voyant GRIS = pas connecté
     (« vu il y a 12 min »). Un clic sur un nom ouvre la discussion.
   - Personnel seulement (direction, fondation, secrétariat, enseignants) ;
     règles côté serveur : schema.sql section 129.
   Présence : un signal « je suis là » par minute tant que l'application
   est à l'écran ; connecté = signal de moins de 2 minutes.
   ===================================================================== */
const PC_ROLES = ['direction', 'fondation', 'secretariat', 'comptable', 'enseignant'];
const pc = { liste: [], parents: null, invitUtilisees: null, parentsOuvert: false, timer: null, signalTimer: null, convAvec: null, convTimer: null, ouvert: false, horsLigneOuvert: false, dernierNonLus: null, envoiEnCours: false };

function pcActif(){ return PC_ROLES.includes(ui.role) && !!session.userId; }

function demarrerPersonnesConnectees(){
  arreterPersonnesConnectees(true);
  if(!pcActif()) return;
  pcInstallerBouton();
  if(typeof installerMonAvatar === 'function') installerMonAvatar();
  pcBattement();
  pc.timer = setInterval(pcBattement, 45000);
}
function arreterPersonnesConnectees(silencieux){
  clearInterval(pc.timer); pc.timer = null;
  clearInterval(pc.signalTimer); pc.signalTimer = null;
  pc.parents = null; pc.invitUtilisees = null;
  clearInterval(pc.convTimer); pc.convTimer = null;
  pc.liste = []; pc.convAvec = null; pc.ouvert = false; pc.dernierNonLus = null;
  document.body.classList.remove('pc-ouvert');
  if(!silencieux){ try{ sb.rpc('quitter_presence'); }catch(_e){} }
  const w = document.getElementById('pcWrap'); if(w) w.remove();
  if(!silencieux && typeof retirerMonAvatar === 'function') retirerMonAvatar();
}
// Retour à l'écran : signal immédiat (le voyant repasse au vert sans attendre)
document.addEventListener('visibilitychange', () => { if(!document.hidden && pc.timer) pcBattement(); });

async function pcBattement(){
  if(!pcActif() || document.hidden) return;
  try{
    await sb.rpc('signaler_presence');
    const { data, error } = await sb.rpc('personnel_connecte');
    if(error) throw error;
    pc.liste = data || [];
    if(typeof chargerPhotos === 'function') chargerPhotos(pc.liste);
    const nonLus = pc.liste.reduce((s, p) => s + (p.non_lus || 0), 0);
    if(pc.dernierNonLus !== null && nonLus > pc.dernierNonLus){
      const de = pc.liste.find(p => p.non_lus > 0 && p.id !== pc.convAvec);
      if(de) toast(`💬 Nouveau message de ${de.nom}`);
    }
    pc.dernierNonLus = nonLus;
    if(pcAdmin()) await pcChargerParents();
    pcMajBouton();
    if(pc.ouvert) pcMajPanneau();
  }catch(_e){ /* réseau : on réessaiera au prochain battement */ }
}

function pcInstallerBouton(){
  if(document.getElementById('pcWrap')) return;
  const droite = document.querySelector('.topbar-right'); if(!droite) return;
  const w = document.createElement('div');
  w.className = 'pc-wrap'; w.id = 'pcWrap';
  w.innerHTML = `<button type="button" class="bulle-btn pc-btn" id="pcBtn" onclick="pcBasculer()" aria-haspopup="dialog" aria-expanded="false" title="Personnes connectées">
      <span aria-hidden="true">👥</span><span class="pc-compte" id="pcCompte" hidden></span><span class="bulle-badge" id="pcNonLus" hidden></span></button>
    <div class="pc-panneau" id="pcPanneau" role="dialog" aria-label="Personnes connectées" hidden></div>`;
  droite.insertBefore(w, droite.firstChild);
}

function pcMajBouton(){
  const enLigne = pc.liste.filter(p => p.en_ligne).length + (pc.parents || []).filter(p => p.en_ligne).length;
  const nonLus = pc.liste.reduce((s, p) => s + (p.non_lus || 0), 0);
  const c = document.getElementById('pcCompte'), b = document.getElementById('pcNonLus'), btn = document.getElementById('pcBtn');
  if(c){ c.hidden = !enLigne; c.textContent = enLigne; }
  if(b){ b.hidden = !nonLus; b.textContent = nonLus > 9 ? '9+' : nonLus; }
  if(btn) btn.setAttribute('aria-label', `Personnes connectées : ${enLigne}${nonLus ? `, ${nonLus} message${nonLus > 1 ? 's' : ''} non lu${nonLus > 1 ? 's' : ''}` : ''}`);
}

function pcBasculer(ouvrir){
  const p = document.getElementById('pcPanneau'); if(!p) return;
  pc.ouvert = ouvrir === undefined ? p.hidden : !!ouvrir;
  p.hidden = !pc.ouvert;
  document.body.classList.toggle('pc-ouvert', pc.ouvert);
  const btn = document.getElementById('pcBtn'); if(btn) btn.setAttribute('aria-expanded', String(pc.ouvert));
  if(pc.ouvert){ pcMajPanneau(); pcBattement(); }
}
document.addEventListener('click', e => {
  if(!pc.ouvert) return;
  const w = document.getElementById('pcWrap');
  if(w && !w.contains(e.target)) pcBasculer(false);
});

function pcVuIlYa(iso){
  if(!iso) return 'pas encore connecté(e)';
  const min = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
  if(min < 60) return `vu(e) il y a ${Math.max(min, 1)} min`;
  const h = Math.round(min / 60);
  if(h < 24) return `vu(e) il y a ${h} h`;
  const j = Math.round(h / 24);
  return j === 1 ? 'vu(e) hier' : `vu(e) il y a ${j} jours`;
}
function pcInitiales(nom){ return String(nom || '?').split(/\s+/).filter(Boolean).slice(0, 2).map(m => m[0].toUpperCase()).join(''); }
function pcFonction(role){ return (ROLES[role] && ROLES[role].label) || role; }

function pcLigne(p){
  if(p.role === 'portier') return `<li><div class="pc-personne pc-sans-clic">
      <span class="pc-avatar" aria-hidden="true">${photoOuInitiales(p.id, p.nom, '🚪')}<span class="pc-voyant ${p.en_ligne ? 'vert' : 'gris'}"></span></span>
      <span class="pc-txt"><strong>${escapeHtml(p.nom)}</strong><small>Portier · ${p.en_ligne ? '<span class="pc-en-ligne">en service</span>' : pcVuIlYa(p.vu_le)}</small></span></div></li>`;
  return `<li><button type="button" class="pc-personne" onclick="pcOuvrirDiscussion('${p.id}')">
      <span class="pc-avatar" aria-hidden="true">${photoOuInitiales(p.id, p.nom)}<span class="pc-voyant ${p.en_ligne ? 'vert' : 'gris'}"></span></span>
      <span class="pc-txt"><strong>${escapeHtml(p.nom)}</strong><small>${escapeHtml(pcFonction(p.role))} · ${p.en_ligne ? '<span class="pc-en-ligne">connecté(e)</span>' : pcVuIlYa(p.vu_le)}</small></span>
      ${p.non_lus ? `<span class="pc-nl" aria-label="${p.non_lus} non lu(s)">${p.non_lus}</span>` : ''}
    </button></li>`;
}

function pcMajPanneau(){
  const el = document.getElementById('pcPanneau'); if(!el) return;
  const enLigne = pc.liste.filter(p => p.en_ligne);
  const horsLigne = pc.liste.filter(p => !p.en_ligne);
  el.innerHTML = `
    <div class="cn-tete"><strong>Personnes connectées</strong><button type="button" class="cn-fermer" onclick="pcBasculer(false)" aria-label="Fermer">✕</button></div>
    <button type="button" class="pc-personne pc-moi" onclick="pcBasculer(false); ouvrirMaPhoto()">
      <span class="pc-avatar" aria-hidden="true">${typeof photoOuInitiales === 'function' ? photoOuInitiales(session.userId, session.nomComplet) : ''}</span>
      <span class="pc-txt"><strong>Moi</strong><small>${typeof photoDe === 'function' && photoDe(session.userId) ? 'Changer ma photo de profil' : '📸 Ajouter ma photo de profil'}</small></span></button>
    <details class="pc-groupe" open>
      <summary><span class="pc-voyant vert"></span> Connectées maintenant (${enLigne.length})</summary>
      ${enLigne.length ? `<ul class="pc-liste">${enLigne.map(pcLigne).join('')}</ul>` : '<p class="pc-vide">Personne d’autre n’est connecté pour l’instant.</p>'}
    </details>
    <details class="pc-groupe"${pc.horsLigneOuvert ? ' open' : ''} ontoggle="pc.horsLigneOuvert = this.open">
      <summary><span class="pc-voyant gris"></span> Pas connectées (${horsLigne.length})</summary>
      ${horsLigne.length ? `<ul class="pc-liste">${horsLigne.map(pcLigne).join('')}</ul>` : '<p class="pc-vide">Tout le monde est connecté.</p>'}
    </details>
    ${pcAdmin() ? pcSectionParents() : ''}
    <p class="pc-aide">Touchez un nom pour lui écrire. Le message reste dans l’application, même si la personne n’est pas connectée.</p>`;
}

/* ----------------------------- Discussion ----------------------------- */
async function pcOuvrirDiscussion(id){
  const p = pc.liste.find(x => x.id === id); if(!p) return;
  pcBasculer(false);
  pc.convAvec = id;
  openModal(`💬 ${p.nom}`, `
    <div class="pc-conv-tete"><span class="pc-avatar pc-avatar-conv" aria-hidden="true">${photoOuInitiales(p.id, p.nom)}</span><span class="pc-voyant ${p.en_ligne ? 'vert' : 'gris'}" id="pcConvVoyant"></span>
      <span id="pcConvEtat">${escapeHtml(pcFonction(p.role))} · ${p.en_ligne ? 'connecté(e)' : pcVuIlYa(p.vu_le)}</span></div>
    <div class="pc-fil" id="pcFil" aria-live="polite"><p class="pc-vide">Chargement…</p></div>
    <form class="pc-saisie" onsubmit="event.preventDefault(); pcEnvoyer()">
      <textarea id="pcTexte" rows="2" maxlength="2000" placeholder="Écrire un message…" aria-label="Votre message"
        oninput="pcAjusterSaisie(this)" onkeydown="if(event.key==='Enter' && !event.shiftKey){ event.preventDefault(); pcEnvoyer(); }"></textarea>
      <button type="submit" class="btn" id="pcEnvoyerBtn">Envoyer</button>
    </form>`);
  setTimeout(() => { const t = document.getElementById('pcTexte'); if(t) t.focus(); }, 50);
  await pcChargerFil(true);
  clearInterval(pc.convTimer);
  pc.convTimer = setInterval(() => {
    if(!document.getElementById('pcFil')){ clearInterval(pc.convTimer); pc.convTimer = null; pc.convAvec = null; return; }
    if(!document.hidden) pcChargerFil(false);
  }, 5000);
}

async function pcChargerFil(defiler){
  const id = pc.convAvec, moi = session.userId; if(!id || !moi) return;
  const { data, error } = await sb.from('messages_personnel')
    .select('id,expediteur_id,destinataire_id,contenu,lu_at,created_at')
    .or(`and(expediteur_id.eq.${moi},destinataire_id.eq.${id}),and(expediteur_id.eq.${id},destinataire_id.eq.${moi})`)
    .order('created_at', { ascending: true }).limit(300);
  const fil = document.getElementById('pcFil'); if(!fil || pc.convAvec !== id) return;
  if(error){ fil.innerHTML = '<p class="pc-vide">Impossible de charger la discussion. Vérifiez la connexion.</p>'; return; }
  const enBas = fil.scrollHeight - fil.scrollTop - fil.clientHeight < 40;
  const msgs = data || [];
  let jour = '';
  fil.innerHTML = msgs.length ? msgs.map(m => {
    const d = new Date(m.created_at), j = d.toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
    const sep = j !== jour ? `<div class="pc-jour">${escapeHtml(j)}</div>` : ''; jour = j;
    const deMoi = m.expediteur_id === moi;
    const heure = d.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
    return `${sep}<div class="pc-msg ${deMoi ? 'moi' : 'lui'}"><div class="pc-bulle">${escapeHtml(m.contenu).replace(/\n/g, '<br>')}</div>
      <small>${heure}${deMoi ? (m.lu_at ? ' · ✓✓ lu' : ' · ✓ envoyé') : ''}</small></div>`;
  }).join('') : '<p class="pc-vide">Aucun message pour l’instant. Écrivez le premier !</p>';
  if(defiler || enBas) fil.scrollTop = fil.scrollHeight;
  // Les messages reçus sont marqués lus (le voyant rouge disparaît)
  if(msgs.some(m => m.destinataire_id === moi && !m.lu_at)){
    try{ await sb.rpc('marquer_messages_lus', { p_de: id }); }catch(_e){}
    const p = pc.liste.find(x => x.id === id); if(p){ p.non_lus = 0; pc.dernierNonLus = pc.liste.reduce((s, x) => s + (x.non_lus || 0), 0); pcMajBouton(); }
  }
}

// La zone d'écriture grandit avec le texte (jusqu'à 5 lignes environ), puis défile
function pcAjusterSaisie(t){ if(!t) return; t.style.height = 'auto'; t.style.height = Math.min(t.scrollHeight + 2, 140) + 'px'; }
async function pcEnvoyer(){
  const t = document.getElementById('pcTexte'); if(!t || pc.envoiEnCours) return;
  const texte = t.value.trim(); if(!texte) return;
  pc.envoiEnCours = true;
  const btn = document.getElementById('pcEnvoyerBtn'); if(btn) btn.disabled = true;
  try{
    const { error } = await sb.from('messages_personnel').insert({ ecole_id: session.ecoleId, expediteur_id: session.userId, destinataire_id: pc.convAvec, contenu: texte });
    if(error) throw error;
    t.value = ''; pcAjusterSaisie(t);
    await pcChargerFil(true);
  }catch(e){
    toast(typeof erreurReseau === 'function' && erreurReseau(e) ? 'Pas de connexion : message non envoyé, réessayez.' : 'Message non envoyé.');
  }finally{
    pc.envoiEnCours = false; if(btn) btn.disabled = false; t.focus();
  }
}


/* =====================================================================
   SIGNAL DES PARENTS ET DU PORTIER + SUIVI DES LIENS D'INVITATION (30/11/2026)
   - Les applications Parent et Portier envoient le même signal « je suis là ».
   - L'administration (secrétariat, direction, fondation) voit les parents :
     combien sont connectés, voyant vert / gris, dernière connexion.
   - « Suivi des liens envoyés » : pour chaque lien d'invitation, le parent
     a-t-il pu se connecter ? Qui (Papa / Maman), quand, connecté maintenant ?
   - Dès qu'un parent entre avec son lien : notification + message à l'écran.
   Règles côté serveur : schema.sql section 133.
   ===================================================================== */
function pcAdmin(){ return ['secretariat', 'direction', 'fondation'].includes(ui.role); }

// Parent et portier : signal « je suis là » toutes les 45 s tant que l'appli est à l'écran
function pcSignalSimple(){ if(!document.hidden) sb.rpc('signaler_presence').then(() => {}, () => {}); }
function demarrerSignalPresence(){
  clearInterval(pc.signalTimer); pc.signalTimer = null;
  if(!['parent', 'portier'].includes(ui.role) || !session.userId) return;
  pcSignalSimple();
  pc.signalTimer = setInterval(pcSignalSimple, 45000);
  if(typeof installerMonAvatar === 'function') installerMonAvatar();
}
document.addEventListener('visibilitychange', () => { if(!document.hidden && pc.signalTimer) pcSignalSimple(); });

async function pcChargerParents(){
  try{
    const [rp, ri] = await Promise.all([sb.rpc('parents_connectes'), sb.rpc('suivi_invitations_parents')]);
    if(rp.error) throw rp.error;
    pc.parents = rp.data || [];
    if(typeof chargerPhotos === 'function') chargerPhotos(pc.parents);
    // Parent entré avec son lien depuis le dernier passage : on le dit tout de suite
    const utilisees = new Map();
    (ri.data || []).forEach(i => { if(i.utilise_le1) utilisees.set(i.id + ':1', i.parent1); if(i.utilise_le2) utilisees.set(i.id + ':2', i.parent2); });
    if(pc.invitUtilisees){
      const nouveaux = [...utilisees.entries()].filter(([k]) => !pc.invitUtilisees.has(k));
      if(nouveaux.length === 1) toast(`✅ ${nouveaux[0][1] || 'Un parent'} vient de se connecter avec son lien d’invitation`);
      else if(nouveaux.length > 1) toast(`✅ ${nouveaux.length} parents viennent de se connecter avec leur lien d’invitation`);
    }
    if(!ri.error) pc.invitUtilisees = new Set(utilisees.keys());
  }catch(_e){ /* réseau : prochain passage */ }
}

function pcSectionParents(){
  const parents = pc.parents || [];
  const enLigne = parents.filter(p => p.en_ligne);
  const ligne = p => `<li><div class="pc-personne pc-sans-clic">
      <span class="pc-avatar" aria-hidden="true">${photoOuInitiales(p.id, p.nom)}<span class="pc-voyant ${p.en_ligne ? 'vert' : 'gris'}"></span></span>
      <span class="pc-txt"><strong>${p.civilite === 'M' ? 'Papa · ' : p.civilite === 'F' ? 'Maman · ' : ''}${escapeHtml(p.nom)}</strong>
        <small>${escapeHtml(p.enfants || 'aucun enfant relié')} · ${p.en_ligne ? '<span class="pc-en-ligne">connecté(e)</span>' : pcVuIlYa(p.derniere_connexion)}</small></span></div></li>`;
  return `<details class="pc-groupe pc-parents"${pc.parentsOuvert ? ' open' : ''} ontoggle="pc.parentsOuvert = this.open">
      <summary><span class="pc-voyant ${enLigne.length ? 'vert' : 'gris'}"></span> Parents : ${enLigne.length} connecté${enLigne.length > 1 ? 's' : ''} sur ${parents.length}</summary>
      ${parents.length ? `<ul class="pc-liste">${parents.map(ligne).join('')}</ul>` : '<p class="pc-vide">Aucun compte parent pour l’instant.</p>'}
    </details>
    <button type="button" class="btn secondary sm pc-suivi-btn" onclick="pcBasculer(false); ouvrirSuiviInvitations()">📨 Suivi des liens envoyés aux parents</button>`;
}

/* ----------------------- Suivi des liens envoyés ----------------------- */
const suiviInv = { liste: [], filtre: 'tous' };
function etatInvitation(i){
  if(i.en_ligne) return 'enligne';
  if(i.utilise_le1 || i.utilise_le2) return 'connecte';
  return new Date(i.expire_le) < new Date() ? 'expire' : 'attente';
}
function siDateHeure(iso){
  const d = new Date(iso);
  return d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) + ' à ' + d.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
}
function siCorps(html){ const b = document.getElementById('modalBody'); if(b) b.innerHTML = html; }
async function ouvrirSuiviInvitations(){
  openModal('Suivi des liens envoyés aux parents', '<div class="hint">Chargement…</div>');
  const { data, error } = await sb.rpc('suivi_invitations_parents');
  if(error){ siCorps('<div class="etat-vide"><span>Impossible de charger le suivi. Vérifiez la connexion internet, puis réessayez.</span></div>'); return; }
  suiviInv.liste = data || [];
  afficherSuiviInvitations();
}
function afficherSuiviInvitations(){
  const l = suiviInv.liste, compte = k => l.filter(i => etatInvitation(i) === k).length;
  const connectes = compte('enligne') + compte('connecte'), deux = l.filter(i => i.utilise_le1 && i.utilise_le2).length;
  const filtres = [['tous', `Tous (${l.length})`], ['ok', `✅ Connectés (${connectes})`], ['attente', `⏳ Pas encore (${compte('attente')})`], ['expire', `⌛ Expirés (${compte('expire')})`]];
  const visibles = l.filter(i => { const e = etatInvitation(i); return suiviInv.filtre === 'tous' || (suiviInv.filtre === 'ok' ? (e === 'enligne' || e === 'connecte') : e === suiviInv.filtre); });
  const ligne = i => {
    const e = etatInvitation(i);
    const qui = [i.utilise_le1 && `${escapeHtml(i.parent1 || 'Parent')} — le ${siDateHeure(i.utilise_le1)}`, i.utilise_le2 && `${escapeHtml(i.parent2 || 'Parent')} — le ${siDateHeure(i.utilise_le2)}`].filter(Boolean);
    const badge = e === 'enligne' ? '<span class="si-badge vert"><span class="pc-voyant vert"></span> Connecté maintenant</span>'
      : e === 'connecte' ? '<span class="si-badge ok">✅ A pu se connecter</span>'
      : e === 'expire' ? '<span class="si-badge gris">⌛ Expiré sans être utilisé</span>'
      : '<span class="si-badge attente">⏳ Pas encore utilisé</span>';
    const detail = qui.length ? qui.join('<br>') + (i.vu_le && e !== 'enligne' ? `<br><span class="hint">${pcVuIlYa(i.vu_le)}</span>` : '')
      : `Lien créé le ${siDateHeure(i.cree_le)} · ${e === 'expire' ? 'a expiré' : 'expire'} le ${new Date(i.expire_le).toLocaleDateString('fr-FR')}`;
    const peutRenvoyer = !qui.length && i.telephone && (i.eleve_ids || []).some(id => eleveById(id));
    return `<li class="si-ligne si-${e}">
      <div class="si-txt"><strong>${escapeHtml(i.enfants || '—')}</strong>${i.telephone ? `<small>${escapeHtml(telLisible(String(i.telephone)))}</small>` : ''}
        <div class="si-detail">${detail}</div></div>
      <div class="si-actions">${badge}${peutRenvoyer ? `<button type="button" class="btn secondary sm" id="siRenv_${i.id}" onclick="renvoyerInvitation('${i.id}')">Renvoyer sur WhatsApp</button>` : ''}</div>
    </li>`;
  };
  siCorps(`
    <div class="si-resume">
      <div><strong>${l.length}</strong><span>liens envoyés</span></div>
      <div class="ok"><strong>${connectes}</strong><span>ont pu se connecter</span></div>
      <div><strong>${deux}</strong><span>familles : Papa et Maman</span></div>
      <div class="attente"><strong>${compte('attente') + compte('expire')}</strong><span>pas encore connectés</span></div>
    </div>
    <div class="segmente si-filtres" role="group" aria-label="Filtrer les liens">${filtres.map(([k, t]) => `<button type="button" class="seg${suiviInv.filtre === k ? ' actif' : ''}" onclick="suiviInv.filtre='${k}'; afficherSuiviInvitations()">${t}</button>`).join('')}</div>
    <p class="hint">« A pu se connecter » : le parent a ouvert son lien, s’est connecté avec Google et est entré dans son espace. Vous recevez aussi une notification à chaque nouvelle connexion.</p>
    ${visibles.length ? `<ul class="si-liste">${visibles.map(ligne).join('')}</ul>` : '<div class="etat-vide"><span>Aucun lien dans cette catégorie.</span></div>'}
    <div class="form-actions"><button type="button" class="btn secondary" onclick="ouvrirSuiviInvitations()">🔄 Actualiser</button><button type="button" class="btn secondary" onclick="closeModal()">Fermer</button></div>`);
}
// Renvoyer : même lien s'il est encore valable, sinon un nouveau ; puis bouton WhatsApp prêt
async function renvoyerInvitation(id){
  const i = suiviInv.liste.find(x => x.id === id); if(!i) return;
  const b = document.getElementById('siRenv_' + id); if(b){ b.disabled = true; b.textContent = 'Un instant…'; }
  const tel = String(i.telephone || '').replace(/\D/g, '').slice(-10);
  const f = { tel, enfants: (i.eleve_ids || []).map(eleveById).filter(Boolean) };
  const { data: code, error } = await sb.rpc('creer_invitation_parent', { p_eleve_ids: f.enfants.map(e => e.id), p_tel: tel });
  if(error || !code){ if(b){ b.disabled = false; b.textContent = 'Renvoyer sur WhatsApp'; } toast('Lien impossible à préparer : vérifiez la connexion.'); return; }
  window.__codesInvitation = window.__codesInvitation || {}; window.__codesInvitation[tel] = code;
  if(b) b.outerHTML = `<a class="btn sm" href="https://wa.me/225${tel}?text=${encodeURIComponent(messageInvitationFamille(f, code))}" target="_blank" rel="noopener" onclick="marquerRelanceParent('${tel}')">📲 Envoyer sur WhatsApp</a>`;
}
