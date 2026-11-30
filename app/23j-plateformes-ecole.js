/* =====================================================================
   PLATEFORMES DE L'ÉCOLE (01/12/2026)
   Demande de Vehi Zoh Junior : chaque école ajoute, depuis l'application
   principale (Paramètres), les liens de ses propres plateformes : groupe
   WhatsApp des parents, chaîne WhatsApp, page Facebook, site internet,
   YouTube, TikTok… Ils s'affichent sur la console parent, en gros boutons.
   Stockage : ecoles.liens_plateformes (schema.sql section 134) — liens
   https uniquement, 12 au plus ; modifiables par la direction / la fondation.
   ===================================================================== */
const PLATEFORMES = {
  whatsapp:         { lib: 'Groupe WhatsApp', ic: '💬', classe: 'pf-whatsapp' },
  whatsapp_chaine:  { lib: 'Chaîne WhatsApp', ic: '📣', classe: 'pf-whatsapp' },
  facebook:         { lib: 'Page Facebook', ic: '👍', classe: 'pf-facebook' },
  instagram:        { lib: 'Instagram', ic: '📸', classe: 'pf-instagram' },
  tiktok:           { lib: 'TikTok', ic: '🎵', classe: 'pf-tiktok' },
  youtube:          { lib: 'YouTube', ic: '▶️', classe: 'pf-youtube' },
  telegram:         { lib: 'Telegram', ic: '✈️', classe: 'pf-telegram' },
  site:             { lib: 'Site internet', ic: '🌐', classe: 'pf-site' },
  autre:            { lib: 'Autre lien', ic: '🔗', classe: 'pf-site' },
};
const PF_TITRES_DEFAUT = {
  whatsapp: 'Groupe WhatsApp des parents d’élèves', whatsapp_chaine: 'Chaîne WhatsApp de l’école', facebook: 'Page Facebook de l’école',
  instagram: 'Instagram de l’école', tiktok: 'TikTok de l’école', youtube: 'Chaîne YouTube de l’école', telegram: 'Telegram de l’école',
  site: 'Site internet de l’école', autre: 'Lien de l’école',
};
function pfTypeDepuisLien(url){
  let h = '', ch = '';
  try{ const u = new URL(url); h = u.hostname.replace(/^www\./, '').toLowerCase(); ch = u.pathname.toLowerCase(); }catch(_e){ return 'autre'; }
  if(h === 'chat.whatsapp.com') return 'whatsapp';
  if(/(^|\.)whatsapp\.com$/.test(h) && ch.startsWith('/channel')) return 'whatsapp_chaine';
  if(h === 'wa.me' || /(^|\.)whatsapp\.com$/.test(h)) return 'whatsapp';
  if(/(^|\.)(facebook\.com|fb\.com|fb\.me|fb\.watch)$/.test(h)) return 'facebook';
  if(/(^|\.)instagram\.com$/.test(h)) return 'instagram';
  if(/(^|\.)tiktok\.com$/.test(h)) return 'tiktok';
  if(/(^|\.)(youtube\.com|youtu\.be)$/.test(h)) return 'youtube';
  if(h === 't.me' || /(^|\.)telegram\.(me|org)$/.test(h)) return 'telegram';
  return 'site';
}
function pfLienValide(url){
  try{ const u = new URL(String(url || '').trim()); return u.protocol === 'https:' && !!u.hostname && u.hostname.includes('.'); }catch(_e){ return false; }
}
function pfListe(){ return ((DB && DB.meta && DB.meta.liensPlateformes) || []).filter(l => l && pfLienValide(l.url)); }

/* ----------------------------- Console parent ----------------------------- */
function renderPlateformesEcoleParent(){
  const liens = pfListe(); if(!liens.length) return '';
  return `<section class="pf-parent em-rise" style="--i:1" aria-label="Les plateformes de l’école">
    <div class="pf-parent-tete"><strong>Rejoignez ${escapeHtml(DB.meta.nomEcole || 'l’école')}</strong><span>Les groupes et pages officiels de l’école</span></div>
    <div class="pf-boutons">${liens.map(l => { const t = PLATEFORMES[l.type] || PLATEFORMES[pfTypeDepuisLien(l.url)] || PLATEFORMES.autre;
      return `<a class="pf-bouton ${t.classe}" href="${escapeHtml(l.url)}" target="_blank" rel="noopener noreferrer">
        <span class="pf-ic" aria-hidden="true">${t.ic}</span><span class="pf-txt"><strong>${escapeHtml(l.titre || t.lib)}</strong><small>${escapeHtml(t.lib)}</small></span><span class="pf-fleche" aria-hidden="true">›</span></a>`; }).join('')}</div>
  </section>`;
}

/* ------------------------------- Paramètres ------------------------------- */
function renderParametresPlateformes(){
  const liens = pfListe();
  return `<div class="panel" id="panneauPlateformes">
    <div class="panel-head"><div><h2>Nos plateformes (groupes, pages, site)</h2><div class="sub">Groupe WhatsApp des parents, chaîne WhatsApp, Facebook, site internet… Ces liens s’affichent en gros boutons sur la console des parents.</div></div></div>
    ${liens.length ? `<ul class="pf-admin-liste">${liens.map((l, i) => { const t = PLATEFORMES[l.type] || PLATEFORMES.autre;
      return `<li class="pf-admin-ligne"><span class="pf-ic ${t.classe}" aria-hidden="true">${t.ic}</span>
        <span class="pf-txt"><strong>${escapeHtml(l.titre || t.lib)}</strong><small><a href="${escapeHtml(l.url)}" target="_blank" rel="noopener noreferrer">${escapeHtml(l.url)}</a></small></span>
        <span class="pf-admin-actions">
          ${i > 0 ? `<button type="button" class="btn secondary sm" onclick="pfDeplacer(${i}, -1)" aria-label="Monter">↑</button>` : ''}
          <button type="button" class="btn secondary sm" onclick="pfModifier(${i})">Modifier</button>
          <button type="button" class="btn danger sm" onclick="pfRetirer(${i})">Retirer</button></span></li>`; }).join('')}</ul>`
      : '<div class="hint">Aucun lien pour l’instant. Ajoutez le lien du groupe WhatsApp des parents : il apparaîtra tout de suite sur la console parent.</div>'}
    ${liens.length < 12 ? `<form class="pf-ajout" onsubmit="return pfAjouter(event)">
      <div class="form-grid">
        <div class="field span2"><label for="pfUrl">Lien (copiez-collez l’adresse)</label><input id="pfUrl" type="url" inputmode="url" required placeholder="https://chat.whatsapp.com/…" oninput="pfApercuType(this.value)"></div>
        <div class="field span2"><label for="pfTitre">Nom affiché aux parents</label><input id="pfTitre" maxlength="60" placeholder="Ex : Groupe WhatsApp des parents d’élèves"><div class="hint" id="pfType" style="margin:4px 0 0;"></div></div>
      </div>
      <div class="form-actions"><button type="submit" class="btn">➕ Ajouter ce lien</button></div>
    </form>` : '<div class="hint">12 liens au maximum : retirez-en un pour en ajouter un autre.</div>'}
  </div>`;
}
function pfApercuType(url){
  const z = document.getElementById('pfType'), t = document.getElementById('pfTitre'); if(!z) return;
  if(!pfLienValide(url)){ z.textContent = url.trim() ? 'Le lien doit commencer par https://' : ''; return; }
  const type = pfTypeDepuisLien(url.trim());
  z.textContent = `${PLATEFORMES[type].ic} Reconnu : ${PLATEFORMES[type].lib}`;
  if(t && !t.value.trim()) t.placeholder = PF_TITRES_DEFAUT[type];
}
async function pfEnregistrer(liste, message){
  const propre = liste.slice(0, 12).map(l => ({ type: l.type, titre: String(l.titre || '').trim().slice(0, 60), url: String(l.url).trim() }));
  try{
    const { error } = await exigerEffet(sb.from('ecoles').update({ liens_plateformes: propre }).eq('id', session.ecoleId));
    if(error) throw error;
    DB.meta.liensPlateformes = propre;
    toast(message);
    renderView('parametres');
    setTimeout(() => document.getElementById('panneauPlateformes')?.scrollIntoView({ block: 'start' }), 50);
    return true;
  }catch(e){
    toast(typeof erreurReseau === 'function' && erreurReseau(e) ? 'Pas de connexion : lien non enregistré, réessayez.' : 'Enregistrement impossible : ' + (e.message || 'erreur'));
    return false;
  }
}
async function pfAjouter(ev){
  ev.preventDefault();
  const url = document.getElementById('pfUrl').value.trim();
  if(!pfLienValide(url)){ toast('Le lien doit commencer par https://'); return false; }
  const liste = pfListe();
  if(liste.some(l => l.url === url)){ toast('Ce lien est déjà dans la liste.'); return false; }
  const type = pfTypeDepuisLien(url);
  liste.push({ type, titre: document.getElementById('pfTitre').value.trim() || PF_TITRES_DEFAUT[type], url });
  await pfEnregistrer(liste, 'Lien ajouté : les parents le voient sur leur console');
  return false;
}
function pfModifier(i){
  const l = pfListe()[i]; if(!l) return;
  openModal('Modifier le lien', `<form onsubmit="return pfEnregistrerModif(event, ${i})">
    <div class="field"><label for="pfmTitre">Nom affiché aux parents</label><input id="pfmTitre" maxlength="60" value="${escapeHtml(l.titre || '')}"></div>
    <div class="field"><label for="pfmUrl">Lien</label><input id="pfmUrl" type="url" required value="${escapeHtml(l.url)}"></div>
    <div class="form-actions"><button type="button" class="btn secondary" onclick="closeModal()">Annuler</button><button type="submit" class="btn">Enregistrer</button></div>
  </form>`);
}
async function pfEnregistrerModif(ev, i){
  ev.preventDefault();
  const url = document.getElementById('pfmUrl').value.trim();
  if(!pfLienValide(url)){ toast('Le lien doit commencer par https://'); return false; }
  const liste = pfListe(); if(!liste[i]) return false;
  const type = pfTypeDepuisLien(url);
  liste[i] = { type, titre: document.getElementById('pfmTitre').value.trim() || PF_TITRES_DEFAUT[type], url };
  closeModal();
  await pfEnregistrer(liste, 'Lien modifié');
  return false;
}
async function pfRetirer(i){
  const liste = pfListe(); const l = liste[i]; if(!l) return;
  if(!confirm(`Retirer « ${l.titre || l.url} » de la console des parents ?`)) return;
  liste.splice(i, 1);
  await pfEnregistrer(liste, 'Lien retiré');
}
async function pfDeplacer(i, sens){
  const liste = pfListe(), j = i + sens; if(j < 0 || j >= liste.length) return;
  [liste[i], liste[j]] = [liste[j], liste[i]];
  await pfEnregistrer(liste, 'Ordre enregistré');
}
