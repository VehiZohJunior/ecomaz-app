/* =====================================================================
   BANDES ANNONCES (05/12/2026)
   Demande de Vehi Zoh Junior : une bande annonce défilante en haut de chaque
   interface (application principale, enseignants, parents, portier).
   GÉNÉRALE = toutes les interfaces ; SPÉCIFIQUE = seulement les interfaces
   cochées. Une affiche facultative (ex. l'affiche de Noël) s'ouvre en grand
   quand on touche la bande. Publiée depuis « 📣 Bandes annonces »
   (secrétariat, direction, fondation). Serveur : schema.sql section 142.
   ===================================================================== */
const ESPACES_ANNONCE = [
  ['parents', 'Parents', 'La console des parents'],
  ['enseignants', 'Enseignants', 'L’application des enseignants'],
  ['administration', 'Administration', 'Direction, secrétariat, fondation'],
  ['portier', 'Portier', 'L’interface du portier'],
];
const STYLES_ANNONCE = { info: '📣 Information', fete: '🎉 Fête', important: '⚠️ Important' };
const bdan = { liste: [], minuterie: null, gestion: [], affiche: undefined, edition: null, charge: false };

function espaceAnnonceCourant(){
  if(window.__apercuDirection === 'parent' || ui.role === 'parent') return 'parents';
  if(window.__apercuDirection === 'portier' || ui.role === 'portier') return 'portier';
  if(ui.role === 'enseignant') return 'enseignants';
  return 'administration';
}
// 25/12/2026 — demande du fondateur : dans la console des parents, les annonces s'actualisent
// toutes seules (nouvelle annonce, annonce modifiée ou retirée) : vérification toutes les 30 s
// quand l'écran est allumé, et tout de suite au retour sur l'application. Les autres interfaces
// gardent 5 min. La bande n'est redessinée que si une annonce a changé (le défilement ne saute pas).
function delaiBandeAnnonce(){ return espaceAnnonceCourant() === 'parents' ? 30000 : 5 * 60000; }
async function chargerBandeAnnonce(){
  if(!session || !session.userId) return;
  const avant = JSON.stringify(bdan.liste);
  let ok = true;
  try{
    const { data, error } = await sb.rpc('mes_bandes_annonces', { p_espace: espaceAnnonceCourant() });
    if(error) throw error;
    bdan.liste = data || [];
  }catch(_e){ ok = false; }   // réseau coupé : on garde les annonces déjà affichées
  if(!ok && bdan.charge) { programmerBandeAnnonce(); return; }
  if(!ok) bdan.liste = [];
  const premier = !bdan.charge;
  const change = premier || JSON.stringify(bdan.liste) !== avant;
  bdan.charge = true;
  if(change){
    afficherBandeAnnonce();
    if(typeof rafraichirBulles === 'function') rafraichirBulles();
    // Nouvelle annonce pendant que le parent regarde l'écran : petit message discret
    if(!premier && espaceAnnonceCourant() === 'parents'){
      const anciens = new Set((JSON.parse(avant) || []).map(a => a.id + '|' + a.titre + '|' + (a.message || '')));
      const nouvelle = bdan.liste.find(a => !anciens.has(a.id + '|' + a.titre + '|' + (a.message || '')));
      if(nouvelle && typeof toast === 'function') toast('📣 ' + nouvelle.titre);
    }
  }
  programmerBandeAnnonce();
}
function programmerBandeAnnonce(){
  clearInterval(bdan.minuterie);
  bdan.minuterie = setInterval(() => { if(!document.hidden) chargerBandeAnnonce(); }, delaiBandeAnnonce());
}
document.addEventListener('visibilitychange', () => { if(!document.hidden && bdan.minuterie) chargerBandeAnnonce(); });
function cleFermeture(){ return 'ecomaz_bande_fermee_' + bdan.liste.map(a => a.id).join('_'); }
function afficherBandeAnnonce(){
  let b = document.getElementById('bandeAnnonce');
  let ferme = false; try{ ferme = sessionStorage.getItem(cleFermeture()) === '1'; }catch(_e){}
  if(!bdan.liste.length || ferme){ if(b) b.remove(); return; }
  // Tout en haut de la page, avant tout le reste (après le seul bandeau « Aperçu de la direction » s'il existe)
  if(!b){ b = document.createElement('div'); b.id = 'bandeAnnonce';
    const apercu = document.getElementById('bandeauApercu'); if(apercu) apercu.after(b); else document.body.prepend(b); }
  const principal = bdan.liste[0];
  const texte = bdan.liste.map(a => `<span class="bdan-item"><strong>${escapeHtml(a.titre)}</strong>${a.message ? ' — ' + escapeHtml(a.message) : ''}</span>`).join('<span class="bdan-sep" aria-hidden="true">✦</span>');
  const longueur = bdan.liste.reduce((t, a) => t + a.titre.length + (a.message || '').length, 0);
  b.className = 'bdan-bande style-' + principal.style;
  b.setAttribute('role', 'region'); b.setAttribute('aria-label', 'Annonce de l’école');
  b.innerHTML = `<button type="button" class="bdan-zone" onclick="ouvrirBandeAnnonce()" aria-label="Lire l’annonce : ${escapeHtml(principal.titre)}">
      ${principal.affiche ? `<img class="bdan-vignette" src="${principal.affiche}" alt="">` : `<span class="bdan-ic" aria-hidden="true">${principal.style === 'fete' ? '🎉' : principal.style === 'important' ? '⚠️' : '📣'}</span>`}
      <span class="bdan-defile"><span class="bdan-piste" style="--duree:${Math.max(14, Math.round(longueur / 5))}s">${texte}<span class="bdan-sep" aria-hidden="true">✦</span>${texte}</span></span>
      <span class="bdan-voir">Voir</span>
    </button>
    <button type="button" class="bdan-fermer" onclick="fermerBandeAnnonce()" aria-label="Masquer l’annonce">✕</button>`;
}
function fermerBandeAnnonce(){
  try{ sessionStorage.setItem(cleFermeture(), '1'); }catch(_e){}
  const b = document.getElementById('bandeAnnonce'); if(b) b.remove();
}
function ouvrirBandeAnnonce(){
  if(!bdan.liste.length) return;
  openModal('📣 Annonce de l’école', `<div class="bdan-lecture">${bdan.liste.map(a => `<article class="bdan-annonce style-${a.style}">
      <h3>${escapeHtml(a.titre)}</h3>
      ${a.message ? `<p>${escapeHtml(a.message).replace(/\n/g, '<br>')}</p>` : ''}
      ${a.affiche ? `<img class="bdan-affiche" src="${a.affiche}" alt="Affiche : ${escapeHtml(a.titre)}">` : ''}
      <small class="hint">Jusqu’au ${fmtDate(a.date_fin)}</small></article>`).join('')}</div>
    <div class="form-actions"><button type="button" class="btn" onclick="closeModal()">Fermer</button></div>`);
}

/* ------------------------------ Gestion : « 📣 Bandes annonces » ------------------------------ */
function renderBandesAnnonces(){
  setTimeout(chargerGestionAnnonces, 0);
  return `<div class="view active">
    <div class="panel">
      <div class="panel-head"><div><h2>📣 Bandes annonces</h2><div class="sub">Une bande qui défile en haut des applications : générale (partout) ou spécifique (les interfaces choisies), avec une affiche si vous voulez</div></div></div>
      <div id="bdanFormulaire">${renderFormAnnonce()}</div>
    </div>
    <div class="panel"><div class="panel-head"><div><h2>Annonces publiées</h2></div></div><div id="bdanListe"><div class="hint">Chargement…</div></div></div>
  </div>`;
}
function renderFormAnnonce(){
  const a = bdan.edition || {}, auj = todayISO();
  const cibles = a.cibles || ESPACES_ANNONCE.map(x => x[0]);
  const generale = !a.cibles || cibles.length === 4;
  const fin = new Date(); fin.setDate(fin.getDate() + 7);
  return `<form onsubmit="return enregistrerAnnonce(event)" class="bdan-form">
    ${bdan.edition ? `<div class="section-note">✏️ Vous modifiez l’annonce « ${escapeHtml(a.titre)} ». <button type="button" class="btn secondary sm" onclick="annulerEditionAnnonce()">Annuler</button></div>` : ''}
    <div class="form-grid">
      <div class="field" style="grid-column:1/-1;"><label for="bdanTitre">Titre de l’annonce</label><input id="bdanTitre" name="titre" required minlength="2" maxlength="80" placeholder="Ex. : Joyeux Noël ! Fête de l’école vendredi 19 décembre" value="${escapeHtml(a.titre || '')}"></div>
      <div class="field" style="grid-column:1/-1;"><label for="bdanMessage">Message (facultatif)</label><textarea id="bdanMessage" name="message" maxlength="600" rows="3" placeholder="Ex. : Les enfants sont attendus à 9 h en tenue de fête. Les parents sont les bienvenus.">${escapeHtml(a.message || '')}</textarea></div>
    </div>
    <fieldset class="bdan-portee"><legend>Où afficher cette annonce ?</legend>
      <label class="bdan-choix"><input type="radio" name="portee" value="generale" ${generale ? 'checked' : ''} onchange="basculerPorteeAnnonce()"> <span><strong>Générale</strong><small>Dans toutes les interfaces : application principale, enseignants, parents, portier</small></span></label>
      <label class="bdan-choix"><input type="radio" name="portee" value="specifique" ${generale ? '' : 'checked'} onchange="basculerPorteeAnnonce()"> <span><strong>Spécifique</strong><small>Seulement dans les interfaces que vous cochez</small></span></label>
      <div class="bdan-cibles" id="bdanCibles" ${generale ? 'hidden' : ''}>${ESPACES_ANNONCE.map(([k, l, d]) => `<label class="bdan-cible"><input type="checkbox" name="cible" value="${k}" ${cibles.includes(k) && !generale ? 'checked' : ''}> <span><strong>${l}</strong><small>${d}</small></span></label>`).join('')}</div>
    </fieldset>
    <div class="form-grid">
      <div class="field"><label for="bdanStyle">Style</label><select id="bdanStyle" name="style">${Object.entries(STYLES_ANNONCE).map(([k, l]) => `<option value="${k}" ${(a.style || 'info') === k ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
      <div class="field"><label for="bdanDebut">Du</label><input type="date" id="bdanDebut" name="debut" required value="${a.date_debut || auj}"></div>
      <div class="field"><label for="bdanFin">Au (inclus)</label><input type="date" id="bdanFin" name="fin" required value="${a.date_fin || toISO(fin)}"></div>
    </div>
    <div class="field"><label>Affiche (facultatif)</label>
      <div class="bdan-affiche-zone" id="bdanAfficheZone">${renderApercuAffiche()}</div>
      <input type="file" id="bdanFichier" accept="image/*" onchange="choisirAfficheAnnonce(this)" hidden>
      <div class="hint">Une image (photo ou affiche) : elle est réduite automatiquement. Les parents la voient en grand en touchant la bande.</div>
    </div>
    <div class="form-actions" style="justify-content:flex-start;"><button class="btn" type="submit">${bdan.edition ? 'Enregistrer les modifications' : '📣 Publier l’annonce'}</button></div>
  </form>`;
}
function renderApercuAffiche(){
  const img = bdan.affiche !== undefined ? bdan.affiche : (bdan.edition && bdan.edition.affiche) || null;
  return img
    ? `<img src="${img}" alt="Affiche choisie" class="bdan-affiche-apercu"><div class="bdan-affiche-btns"><button type="button" class="btn secondary sm" onclick="document.getElementById('bdanFichier').click()">Changer l’affiche</button> <button type="button" class="btn secondary sm" onclick="bdan.affiche = null; document.getElementById('bdanAfficheZone').innerHTML = renderApercuAffiche()">Retirer</button></div>`
    : `<button type="button" class="btn secondary" onclick="document.getElementById('bdanFichier').click()">🖼️ Ajouter une affiche</button>`;
}
function basculerPorteeAnnonce(){
  const specifique = document.querySelector('input[name=portee]:checked')?.value === 'specifique';
  const z = document.getElementById('bdanCibles'); if(z) z.hidden = !specifique;
}
function choisirAfficheAnnonce(input){
  const f = input.files && input.files[0]; if(!f) return;
  if(!/^image\//.test(f.type)){ toast('Choisissez une image.'); return; }
  const lecteur = new FileReader();
  lecteur.onload = () => {
    const img = new Image();
    img.onload = () => {
      const max = 1080, r = Math.min(1, max / Math.max(img.width, img.height));
      const c = document.createElement('canvas'); c.width = Math.round(img.width * r); c.height = Math.round(img.height * r);
      c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
      let d = c.toDataURL('image/webp', 0.8); if(!/^data:image\/webp/.test(d)) d = c.toDataURL('image/jpeg', 0.8);
      if(d.length > 690000) d = c.toDataURL('image/jpeg', 0.6);
      bdan.affiche = d;
      document.getElementById('bdanAfficheZone').innerHTML = renderApercuAffiche();
    };
    img.src = lecteur.result;
  };
  lecteur.readAsDataURL(f);
  input.value = '';
}
async function enregistrerAnnonce(ev){
  ev.preventDefault();
  const form = ev.target, f = form.elements, generale = f.portee.value === 'generale';
  const cibles = generale ? ESPACES_ANNONCE.map(x => x[0]) : [...form.querySelectorAll('input[name=cible]:checked')].map(x => x.value);
  if(!cibles.length){ toast('Cochez au moins une interface.'); return false; }
  if(f.fin.value < f.debut.value){ toast('La date de fin doit être après la date de début.'); return false; }
  const ligne = { titre: f.titre.value.trim(), message: f.message.value.trim(), cibles, style: f.style.value, date_debut: f.debut.value, date_fin: f.fin.value,
    affiche: bdan.affiche !== undefined ? bdan.affiche : (bdan.edition ? bdan.edition.affiche : null), auteur_nom: signatureAuteur() };
  const req = bdan.edition ? sb.from('bandes_annonces').update(ligne).eq('id', bdan.edition.id) : sb.from('bandes_annonces').insert(Object.assign({ ecole_id: session.ecoleId, actif: true }, ligne));
  const { error } = await req;
  if(error){ toast('Erreur : ' + error.message); return false; }
  toast(bdan.edition ? 'Annonce modifiée ✅' : `Annonce publiée ✅ ${generale ? 'dans toutes les interfaces' : 'pour : ' + cibles.map(c => ESPACES_ANNONCE.find(x => x[0] === c)[1]).join(', ')}`);
  bdan.edition = null; bdan.affiche = undefined;
  try{ Object.keys(sessionStorage).filter(k => k.startsWith('ecomaz_bande_fermee_')).forEach(k => sessionStorage.removeItem(k)); }catch(_e){}
  renderView('bandes-annonces'); chargerBandeAnnonce();
  return false;
}
async function chargerGestionAnnonces(){
  const z = document.getElementById('bdanListe'); if(!z) return;
  const { data, error } = await sb.from('bandes_annonces').select('*').order('date_debut', { ascending: false }).limit(60);
  if(error){ z.innerHTML = `<div class="hint">Impossible de charger : ${escapeHtml(error.message)}</div>`; return; }
  bdan.gestion = data || [];
  const auj = todayISO();
  const etat = a => !a.actif ? ['gray', 'Désactivée'] : a.date_fin < auj ? ['gray', 'Terminée'] : a.date_debut > auj ? ['blue', 'Programmée'] : ['green', 'En cours'];
  z.innerHTML = bdan.gestion.length ? `<ul class="bdan-gestion">${bdan.gestion.map(a => { const [cl, lib] = etat(a);
    return `<li class="bdan-ligne">
      ${a.affiche ? `<img class="bdan-mini" src="${a.affiche}" alt="">` : `<span class="bdan-mini bdan-mini-vide" aria-hidden="true">${a.style === 'fete' ? '🎉' : a.style === 'important' ? '⚠️' : '📣'}</span>`}
      <div class="bdan-ligne-txt"><strong>${escapeHtml(a.titre)}</strong>
        <small>${a.cibles.length === 4 ? 'Générale (toutes les interfaces)' : 'Pour : ' + a.cibles.map(c => (ESPACES_ANNONCE.find(x => x[0] === c) || [c, c])[1]).join(', ')} · du ${fmtDate(a.date_debut)} au ${fmtDate(a.date_fin)}${a.auteur_nom ? ' · ' + escapeHtml(a.auteur_nom) : ''}</small></div>
      <span class="badge ${cl}">${lib}</span>
      <span class="bdan-actions"><button type="button" class="btn secondary sm" onclick="modifierAnnonce('${a.id}')">✏️ Modifier</button>
        <button type="button" class="btn secondary sm" onclick="basculerAnnonce('${a.id}', ${!a.actif})">${a.actif ? '⏸️ Désactiver' : '▶️ Réactiver'}</button>
        <button type="button" class="btn secondary sm" onclick="supprimerAnnonce('${a.id}')" aria-label="Supprimer l’annonce">🗑️</button></span></li>`; }).join('')}</ul>`
    : '<div class="hint">Aucune annonce pour l’instant. Écrivez la première ci-dessus (par exemple pour Noël).</div>';
}
function modifierAnnonce(id){
  bdan.edition = bdan.gestion.find(a => a.id === id) || null; bdan.affiche = undefined;
  document.getElementById('bdanFormulaire').innerHTML = renderFormAnnonce();
  document.getElementById('bdanFormulaire').scrollIntoView({ behavior: 'smooth', block: 'start' });
}
function annulerEditionAnnonce(){ bdan.edition = null; bdan.affiche = undefined; document.getElementById('bdanFormulaire').innerHTML = renderFormAnnonce(); }
async function basculerAnnonce(id, actif){
  const { error } = await sb.from('bandes_annonces').update({ actif }).eq('id', id);
  if(error){ toast('Erreur : ' + error.message); return; }
  toast(actif ? 'Annonce réactivée' : 'Annonce désactivée'); chargerGestionAnnonces(); chargerBandeAnnonce();
}
async function supprimerAnnonce(id){
  if(!confirm('Supprimer définitivement cette annonce ?')) return;
  const { error } = await sb.from('bandes_annonces').delete().eq('id', id);
  if(error){ toast('Erreur : ' + error.message); return; }
  toast('Annonce supprimée'); chargerGestionAnnonces(); chargerBandeAnnonce();
}
