/* =====================================================================
   PHOTOS DE PROFIL (01/12/2026)
   Demande de Vehi Zoh Junior : chaque utilisateur ajoute sa photo de
   profil, « comme sur les réseaux sociaux ».
   - Rond en haut de l'écran (tous les rôles) : touchez-le pour prendre
     une photo ou en choisir une, la recadrer (zoom) et l'enregistrer.
   - Les photos remplacent les initiales dans « Personnes connectées »,
     la liste des parents et les discussions.
   - Image carrée 256 px (JPEG), chargée une seule fois puis gardée sur
     le téléphone (version = date de mise à jour) : peu de données mobiles.
   Règles côté serveur : schema.sql section 135.
   ===================================================================== */
const photosProfil = { cache: null, enCours: new Set(), moi: undefined, edition: null };

function phCle(){ return 'ecomaz_photos_' + (session.ecoleId || ''); }
function phCache(){
  if(photosProfil.cache) return photosProfil.cache;
  try{ photosProfil.cache = JSON.parse(localStorage.getItem(phCle()) || '{}') || {}; }catch(_e){ photosProfil.cache = {}; }
  return photosProfil.cache;
}
function phSauver(){
  const c = phCache(), cles = Object.keys(c);
  // 80 photos au plus sur le téléphone (les plus récentes)
  if(cles.length > 80) cles.sort((a, b) => String(c[a].v).localeCompare(String(c[b].v))).slice(0, cles.length - 80).forEach(k => delete c[k]);
  try{ localStorage.setItem(phCle(), JSON.stringify(c)); }catch(_e){ /* stockage plein : on garde en mémoire */ }
}
function photoDe(id){ const e = phCache()[id]; return e && e.d ? e.d : ''; }

// Avatar : la photo si elle existe, sinon les initiales (ou un symbole)
function photoOuInitiales(id, nom, symbole){
  const d = photoDe(id);
  if(d) return `<img class="ph-img" src="${d}" alt="" loading="lazy">`;
  return escapeHtml(symbole || pcInitiales(nom));
}

// Charge les photos manquantes ou changées (liste d'objets { id, photo_maj })
async function chargerPhotos(liste){
  const c = phCache();
  const aCharger = (liste || []).filter(p => p && p.id && !photosProfil.enCours.has(p.id) && (
    p.photo_maj ? (!c[p.id] || c[p.id].v !== p.photo_maj) : (c[p.id] && c[p.id].d)));
  // Photo retirée par la personne : on l'oublie aussi ici
  let change = false;
  aCharger.filter(p => !p.photo_maj).forEach(p => { delete c[p.id]; change = true; });
  const ids = aCharger.filter(p => p.photo_maj).map(p => p.id).slice(0, 200);
  if(ids.length){
    ids.forEach(id => photosProfil.enCours.add(id));
    try{
      const { data, error } = await sb.rpc('photos_profils_de', { p_ids: ids });
      if(!error){ (data || []).forEach(r => { c[r.user_id] = { v: r.maj, d: r.photo }; change = true; }); }
    }catch(_e){ /* réseau : prochain passage */ }
    ids.forEach(id => photosProfil.enCours.delete(id));
  }
  if(change){ phSauver(); if(typeof pc !== 'undefined' && pc.ouvert && typeof pcMajPanneau === 'function') pcMajPanneau(); }
  return change;
}

/* ------------------------------ Mon avatar ------------------------------ */
async function installerMonAvatar(){
  if(window.__apercuDirection === 'parent') return; // aperçu : la direction n'est pas le parent affiché
  if(!session.userId) return;
  const droite = document.querySelector('.topbar-right'); if(!droite) return;
  let b = document.getElementById('monAvatarBtn');
  if(!b){
    b = document.createElement('button');
    b.type = 'button'; b.id = 'monAvatarBtn'; b.className = 'mon-avatar-btn';
    b.setAttribute('onclick', 'ouvrirMaPhoto()');
    // Portier : à côté du titre (sa barre du haut est déjà pleine sur téléphone)
    const titre = document.getElementById('viewTitle');
    if(ui.role === 'portier' && titre) titre.after(b); else droite.insertBefore(b, droite.firstChild);
  }
  majMonAvatar();
  // Ma propre photo (une seule demande, puis gardée sur le téléphone)
  if(photosProfil.moi === undefined){
    photosProfil.moi = null;
    try{
      const { data } = await sb.rpc('photos_profils_de', { p_ids: [session.userId] });
      const r = (data || [])[0], c = phCache();
      if(r){ c[session.userId] = { v: r.maj, d: r.photo }; } else { delete c[session.userId]; }
      phSauver(); majMonAvatar();
    }catch(_e){}
  }
}
function retirerMonAvatar(){ const b = document.getElementById('monAvatarBtn'); if(b) b.remove(); photosProfil.moi = undefined; photosProfil.cache = null; }
function majMonAvatar(){
  const b = document.getElementById('monAvatarBtn'); if(!b) return;
  const d = photoDe(session.userId);
  b.innerHTML = d ? `<img class="ph-img" src="${d}" alt="">` : `<span class="mon-avatar-ini">${escapeHtml(pcInitiales(session.nomComplet || '?'))}</span><span class="mon-avatar-plus" aria-hidden="true">+</span>`;
  b.title = d ? 'Ma photo de profil' : 'Ajouter ma photo de profil';
  b.setAttribute('aria-label', b.title);
  b.classList.toggle('sans-photo', !d);
  if(typeof majHerosMoi === 'function') majHerosMoi();
}

/* --------------------------- Choisir / recadrer --------------------------- */
function ouvrirMaPhoto(){
  const d = photoDe(session.userId);
  photosProfil.edition = null;
  openModal('Ma photo de profil', `
    <div class="ph-editeur">
      <div class="ph-cadre" id="phCadre">${d ? `<img class="ph-img" src="${d}" alt="Ma photo">` : `<span class="ph-vide">${escapeHtml(pcInitiales(session.nomComplet || '?'))}</span>`}</div>
      <p class="hint" style="text-align:center;margin:8px 0 12px;">${ui.role === 'parent'
        ? (d ? 'Votre photo est visible uniquement par l’administration de l’école.' : 'Ajoutez une photo : l’école vous reconnaît tout de suite. Seule l’administration de l’école la voit.')
        : (d ? 'Votre photo est visible par vos collègues de l’école.' : 'Ajoutez une photo : vos collègues vous reconnaissent tout de suite.')}</p>
      <div class="ph-zoom" id="phZoomZone" hidden><label for="phZoom">🔍 Agrandir / recadrer</label>
        <input type="range" id="phZoom" min="1" max="3" step="0.05" value="1" oninput="phDessiner()">
        <div class="ph-deplacer">
          <button type="button" class="btn secondary sm" onclick="phDecaler(0,-1)" aria-label="Monter">↑</button>
          <button type="button" class="btn secondary sm" onclick="phDecaler(-1,0)" aria-label="Gauche">←</button>
          <button type="button" class="btn secondary sm" onclick="phDecaler(1,0)" aria-label="Droite">→</button>
          <button type="button" class="btn secondary sm" onclick="phDecaler(0,1)" aria-label="Descendre">↓</button>
        </div></div>
      <div class="ph-choix">
        <label class="btn">📷 Prendre une photo<input type="file" accept="image/*" capture="user" hidden onchange="phFichier(this)"></label>
        <label class="btn secondary">🖼️ Choisir une photo<input type="file" accept="image/*" hidden onchange="phFichier(this)"></label>
      </div>
      <div class="pin-error" id="phErr"></div>
      <div class="form-actions">
        ${d ? '<button type="button" class="btn danger" onclick="phRetirer()">Retirer ma photo</button>' : ''}
        <button type="button" class="btn secondary" onclick="closeModal()">Fermer</button>
        <button type="button" class="btn" id="phEnregistrer" onclick="phEnregistrer()" hidden>✓ Enregistrer ma photo</button>
      </div>
    </div>`);
}
function phFichier(input){
  const f = input.files && input.files[0]; input.value = '';
  const err = document.getElementById('phErr'); if(err) err.textContent = '';
  if(!f) return;
  if(!/^image\//.test(f.type)){ if(err) err.textContent = 'Choisissez une image (photo).'; return; }
  if(f.size > 15 * 1024 * 1024){ if(err) err.textContent = 'Image trop lourde : choisissez-en une autre.'; return; }
  const url = URL.createObjectURL(f), img = new Image();
  img.onload = () => {
    photosProfil.edition = { img, dx: 0, dy: 0 };
    const cadre = document.getElementById('phCadre');
    if(cadre) cadre.innerHTML = '<canvas id="phCanvas" width="256" height="256" aria-label="Aperçu de la photo"></canvas>';
    document.getElementById('phZoomZone').hidden = false;
    document.getElementById('phEnregistrer').hidden = false;
    document.getElementById('phZoom').value = 1;
    phDessiner();
  };
  img.onerror = () => { URL.revokeObjectURL(url); if(err) err.textContent = 'Cette image ne peut pas être lue. Essayez une autre photo.'; };
  img.src = url;
}
function phDecaler(x, y){ const e = photosProfil.edition; if(!e) return; e.dx += x * 0.06; e.dy += y * 0.06; phDessiner(); }
function phDessiner(){
  const e = photosProfil.edition, cv = document.getElementById('phCanvas'); if(!e || !cv) return;
  const z = parseFloat(document.getElementById('phZoom').value) || 1;
  const w = e.img.naturalWidth, h = e.img.naturalHeight, cote = Math.min(w, h) / z;
  // Décalage borné : le carré reste dans l'image
  const maxX = (w - cote) / 2, maxY = (h - cote) / 2;
  e.dx = Math.max(-1, Math.min(1, e.dx)); e.dy = Math.max(-1, Math.min(1, e.dy));
  const sx = (w - cote) / 2 + e.dx * maxX, sy = (h - cote) / 2 + e.dy * maxY;
  const ctx = cv.getContext('2d');
  ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, 256, 256);
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(e.img, sx, sy, cote, cote, 0, 0, 256, 256);
}
async function phEnregistrer(){
  const cv = document.getElementById('phCanvas'), b = document.getElementById('phEnregistrer'), err = document.getElementById('phErr');
  if(!cv) return;
  let data = cv.toDataURL('image/jpeg', 0.82);
  if(data.length > 68000) data = cv.toDataURL('image/jpeg', 0.6);
  b.disabled = true; b.textContent = 'Enregistrement…';
  try{
    const { data: maj, error } = await sb.rpc('definir_photo_profil', { p_photo: data });
    if(error) throw error;
    phCache()[session.userId] = { v: maj, d: data }; phSauver();
    majMonAvatar(); closeModal(); toast('📸 Photo de profil enregistrée');
  }catch(e){
    b.disabled = false; b.textContent = '✓ Enregistrer ma photo';
    if(err) err.textContent = typeof erreurReseau === 'function' && erreurReseau(e) ? 'Pas de connexion : réessayez dans un instant.' : (e.message || 'Enregistrement impossible.');
  }
}
async function phRetirer(){
  if(!confirm('Retirer votre photo de profil ?')) return;
  try{
    const { error } = await sb.rpc('definir_photo_profil', { p_photo: null });
    if(error) throw error;
    delete phCache()[session.userId]; phSauver();
    majMonAvatar(); closeModal(); toast('Photo retirée');
  }catch(e){ toast('Impossible pour le moment : vérifiez la connexion.'); }
}
