/* =====================================================================
   TÂCHES OBLIGATOIRES DU PERSONNEL ET BILAN DU SOIR (01/12/2026)
   Demande de Vehi Zoh Junior : le personnel inscrit (secrétariat,
   enseignants, portier) doit utiliser l'application. Les tâches sont rangées
   par période (journalières, hebdomadaires, mensuelles, trimestrielles).
   Chaque soir, chacun reçoit la liste des tâches non faites, avec les preuves
   tirées de l'application ; la direction reçoit le résumé.
   AUCUNE retenue d'argent : le Code du travail ivoirien (art. 17.1)
   interdit les sanctions pécuniaires (choix du fondateur). La direction voit
   un relevé et décide elle-même des suites prévues par la loi.
   Serveur : schema.sql section 137 ; envoi du soir : fonction annoncer-horaires.
   ===================================================================== */
const PERIODES_TACHES = [
  ['jour', 'Tâches journalières', 'Chaque jour de classe'],
  ['semaine', 'Tâches hebdomadaires', 'Avant le dernier jour de classe de la semaine'],
  ['mois', 'Tâches mensuelles', 'Avant le dernier jour de classe du mois'],
  ['trimestre', 'Tâches trimestrielles', 'T1 : sept.–déc. · T2 : janv.–mars · T3 : avr.–juil.'],
];
const ROLES_TACHES = { enseignant: 'Enseignants', secretariat: 'Secrétariat', portier: 'Portier' };
// Tâches vérifiées automatiquement dans les données de l'application
const TACHES_AUTO = {
  ens_pointage: ['enseignant', 'jour', 'Pointer mon arrivée à l’école', 'Pointage d’arrivée enregistré (badge, lien ou secrétariat)'],
  ens_appel: ['enseignant', 'jour', 'Faire l’appel dans chacune de mes classes', 'Appel enregistré pour chaque classe qui a cours ce jour'],
  ens_cahier: ['enseignant', 'jour', 'Remplir le cahier de textes', 'Au moins un travail noté dans le cahier de textes ce jour'],
  ens_notes: ['enseignant', 'mois', 'Saisir des notes dans chacune de mes classes', 'Au moins une note par classe dans le mois (hors garderie et maternelle)'],
  sec_connexion: ['secretariat', 'jour', 'Ouvrir l’application EcoMaZ', 'Application ouverte ce jour'],
  sec_demandes: ['secretariat', 'jour', 'Traiter les demandes d’accès en attente (parents, portier)', 'Aucune demande d’accès en attente depuis la veille'],
  por_connexion: ['portier', 'jour', 'Ouvrir l’interface Portier (être en service)', 'Interface Portier ouverte ce jour'],
};
const tp = { mes: null, equipe: null, reglages: null, taches: null, bilans: null, onglet: 'jour', mois: null, detail: null };

function tpLibPeriode(p){ const x = PERIODES_TACHES.find(y => y[0] === p); return x ? x[1] : p; }
function tpEtat(t, apresBilan){
  if(t.faite) return ['green', '✅ Faite'];
  if(t.excuse) return ['gray', 'Excusée (absence)'];
  if(!t.echeance) return ['blue', `⏳ À faire avant le ${fmtDate(t.fin)}`];
  return apresBilan ? ['red', '❌ Non faite'] : ['amber', '⏳ À faire aujourd’hui'];
}
function tpHeureBilanPassee(h){
  const m = /^(\d{2})h(\d{2})$/.exec(h || ''); if(!m) return false;
  const d = new Date(); return d.getHours() * 60 + d.getMinutes() >= Number(m[1]) * 60 + Number(m[2]);
}
// Une tâche (personnel ou direction)
function tpLigneTache(t, opts){
  const [cl, lib] = tpEtat(t, opts.apresBilan);
  const cochable = opts.cocher && t.type === 'coche';
  return `<li class="tp-tache ${t.faite ? 'faite' : cl === 'red' ? 'manquee' : ''}">
    <div class="tp-tache-tete"><strong>${escapeHtml(t.libelle)}</strong><span class="badge ${cl}">${lib}</span></div>
    ${t.consigne ? `<div class="hint">${escapeHtml(t.consigne)}</div>` : ''}
    <div class="tp-preuve"><span aria-hidden="true">🔎</span> ${escapeHtml(t.preuve || '')}${t.type === 'auto' ? ' <small>(vérifié par l’application)</small>' : ''}</div>
    ${cochable ? (t.faite
      ? `<button type="button" class="btn secondary sm" onclick="tpDecocher('${t.tache_id}')">Annuler « Fait »</button>`
      : `<div class="tp-cocher"><input type="text" maxlength="300" id="tpNote-${t.tache_id}" placeholder="Petit commentaire (facultatif)" aria-label="Commentaire">
         <button type="button" class="btn sm" onclick="tpCocher('${t.tache_id}')">✔ C’est fait</button></div>`) : ''}
  </li>`;
}
function tpGroupes(taches, opts){
  return PERIODES_TACHES.map(([p, titre, aide]) => {
    const l = (taches || []).filter(t => t.periode === p); if(!l.length) return '';
    const faites = l.filter(t => t.faite).length;
    return `<section class="tp-groupe"><div class="tp-groupe-tete"><h3>${titre}</h3><span class="hint">${aide} · ${faites}/${l.length} faite(s)</span></div>
      <ul class="tp-liste">${l.map(t => tpLigneTache(t, opts)).join('')}</ul></section>`;
  }).join('');
}

/* ------------------------------ « Mes tâches » ------------------------------ */
function renderMesTaches(){
  setTimeout(() => tpChargerMes('mesTachesZone'), 0);
  return `<div class="view active"><div class="panel">
    <div class="panel-head"><div><h2>📋 Mes tâches</h2><div class="sub">Ce que je dois faire dans l’application, rangé par période</div></div></div>
    <div id="mesTachesZone"><div class="hint">Chargement…</div></div>
  </div></div>`;
}
async function tpChargerMes(zoneId){
  const z = document.getElementById(zoneId); if(!z) return;
  try{
    const [{ data, error }, { data: bilans }] = await Promise.all([
      sb.rpc('mes_taches'),
      sb.from('bilans_taches').select('date, total, faites, manquees').eq('user_id', session.userId).order('date', { ascending: false }).limit(20),
    ]);
    if(error) throw error;
    tp.mes = data; tp.bilans = bilans || [];
    const zz = document.getElementById(zoneId); if(zz) zz.innerHTML = tpRenderMes(data, tp.bilans);
  }catch(e){ z.innerHTML = `<div class="hint">Impossible de charger vos tâches : ${escapeHtml(e.message || String(e))}</div>`; }
}
function tpRenderMes(d, bilans){
  if(!d || !d.actif) return `<div class="etat-vide"><span class="etat-vide-ic" aria-hidden="true">${icone('book-open-check')}</span><span>Le suivi des tâches n’est pas encore activé par la direction.</span></div>`;
  const taches = d.taches || [];
  if(!taches.length) return `<div class="etat-vide"><span class="etat-vide-ic" aria-hidden="true">${icone('book-open-check')}</span><span>Aucune tâche pour vous pour l’instant.</span></div>`;
  const apres = tpHeureBilanPassee(d.heure_bilan);
  const dues = taches.filter(t => t.echeance && !t.excuse), faites = dues.filter(t => t.faite).length;
  return `<div class="tp-resume ${dues.length && faites === dues.length ? 'ok' : ''}">
      <strong>${d.jour_classe ? `Aujourd’hui : ${faites} tâche(s) faite(s) sur ${dues.length}` : 'Pas de classe aujourd’hui'}</strong>
      <span>Chaque soir à ${escapeHtml(d.heure_bilan)}, vous recevez la liste des tâches non faites, avec les preuves. La direction reçoit le même bilan.</span>
    </div>
    ${tpGroupes(taches, { cocher: true, apresBilan: apres })}
    ${tpHistorique(bilans)}`;
}
function tpHistorique(bilans){
  if(!(bilans || []).length) return '';
  return `<section class="tp-groupe"><div class="tp-groupe-tete"><h3>Mes bilans du soir</h3><span class="hint">Les derniers jours</span></div>
    <ul class="tp-liste">${bilans.map(b => {
      const m = b.manquees || [];
      return `<li class="tp-tache ${m.length ? 'manquee' : 'faite'}"><div class="tp-tache-tete"><strong>${fmtDate(b.date)}</strong>
        <span class="badge ${m.length ? 'red' : 'green'}">${b.faites}/${b.total} faite(s)</span></div>
        ${m.map(x => `<div class="tp-preuve">❌ ${escapeHtml(x.libelle)} — ${escapeHtml(x.preuve)}</div>`).join('')}</li>`;
    }).join('')}</ul></section>`;
}
async function tpCocher(id){
  const champ = document.getElementById('tpNote-' + id);
  const { error } = await sb.rpc('cocher_tache', { p_tache: id, p_commentaire: champ ? champ.value : '' });
  if(error){ toast('Erreur : ' + error.message); return; }
  toast('Tâche marquée « Fait »'); tpRafraichirMes();
}
async function tpDecocher(id){
  const { error } = await sb.rpc('decocher_tache', { p_tache: id });
  if(error){ toast('Erreur : ' + error.message); return; }
  tpRafraichirMes();
}
function tpRafraichirMes(){
  if(document.getElementById('mesTachesZone')) tpChargerMes('mesTachesZone');
  if(document.getElementById('mesTachesPortier')) tpChargerMes('mesTachesPortier');
}
// Portier : ses tâches sous l'accueil
function renderTachesPortier(){
  setTimeout(() => tpChargerMes('mesTachesPortier'), 0);
  return `<details class="panel tp-portier"><summary><strong>📋 Mes tâches</strong> <span class="hint">ce que je dois faire chaque jour</span></summary><div id="mesTachesPortier"><div class="hint">Chargement…</div></div></details>`;
}

/* --------------------------- « Tâches du personnel » (direction) --------------------------- */
function renderTachesPersonnel(){
  setTimeout(tpChargerDirection, 0);
  const o = tp.onglet === 'jour' || tp.onglet === 'releve' || tp.onglet === 'liste' ? tp.onglet : 'jour';
  const ong = (k, t) => `<button type="button" role="tab" class="seg${o === k ? ' actif' : ''}" aria-selected="${o === k}" onclick="tp.onglet='${k}'; renderView('taches-personnel')">${t}</button>`;
  return `<div class="view active"><div class="panel">
    <div class="panel-head"><div><h2>📋 Tâches du personnel</h2><div class="sub">Secrétariat, enseignants, portier : ce qui est fait, ce qui ne l’est pas, avec les preuves</div></div></div>
    <div class="segmente" role="tablist" aria-label="Affichage" style="margin-bottom:12px;">${ong('jour', 'Aujourd’hui')}${ong('releve', 'Relevé du mois')}${ong('liste', 'Les tâches et réglages')}</div>
    <div id="tpZone"><div class="hint">Chargement…</div></div>
    <p class="hint tp-loi">⚖️ Le Code du travail ivoirien (article 17.1) interdit de retirer de l’argent du salaire comme sanction : EcoMaZ ne calcule aucune retenue. Ce relevé vous aide à décider des suites prévues par la loi (rappel à l’ordre, avertissement…).</p>
  </div></div>`;
}
async function tpChargerDirection(){
  const z = document.getElementById('tpZone'); if(!z) return;
  try{
    const { data: reg } = await sb.from('reglages_taches').select('*').maybeSingle();
    tp.reglages = reg || { actif: false, heure_bilan: '18:30:00', actif_depuis: null, auto_desactivees: [] };
    let html = '';
    if(tp.onglet === 'liste'){
      const { data, error } = await sb.from('taches_personnel').select('*').order('created_at'); if(error) throw error;
      tp.taches = data || []; html = tpRenderListe();
    }else if(tp.onglet === 'releve'){
      const mois = tp.mois || todayISO().slice(0, 7); tp.mois = mois;
      const fin = new Date(Number(mois.slice(0, 4)), Number(mois.slice(5, 7)), 0).getDate();
      const { data, error } = await sb.from('bilans_taches').select('user_id, nom, role, date, total, faites, manquees')
        .gte('date', mois + '-01').lte('date', mois + '-' + String(fin).padStart(2, '0')).order('date', { ascending: false });
      if(error) throw error;
      html = tpRenderReleve(data || []);
    }else{
      if(!tp.reglages.actif) html = tpBandeauInactif();
      const { data, error } = await sb.rpc('etat_taches_equipe'); if(error) throw error;
      tp.equipe = data || []; html += tpRenderEquipe(tp.equipe);
    }
    const zz = document.getElementById('tpZone'); if(zz) zz.innerHTML = html;
  }catch(e){ z.innerHTML = `<div class="hint">Impossible de charger : ${escapeHtml(e.message || String(e))}</div>`; }
}
function tpBandeauInactif(){
  return `<div class="tp-resume"><strong>Le suivi n’est pas encore activé.</strong><span>Prévenez d’abord l’équipe, puis activez-le dans « Les tâches et réglages ». Voici déjà ce que donnerait la journée :</span>
    <button type="button" class="btn sm" onclick="tp.onglet='liste'; renderView('taches-personnel')">Ouvrir les réglages</button></div>`;
}
function tpRenderEquipe(equipe){
  if(!equipe.length) return `<div class="empty">Aucun compte de secrétariat, d’enseignant ou de portier dans l’école.</div>`;
  return `<div class="tp-equipe">${equipe.map(p => {
    const dues = (p.taches || []).filter(t => t.echeance && !t.excuse), faites = dues.filter(t => t.faite).length;
    const ouvert = tp.detail === p.user_id;
    return `<article class="tp-carte ${dues.length && faites === dues.length ? 'ok' : dues.length ? 'retard' : ''}">
      <button type="button" class="tp-carte-tete" aria-expanded="${ouvert}" onclick="tp.detail=${ouvert ? 'null' : `'${p.user_id}'`}; tpRafraichirEquipe()">
        <span class="tp-av" aria-hidden="true">${typeof photoOuInitiales === 'function' ? photoOuInitiales(p.user_id, p.nom) : escapeHtml(String(p.nom || '?').slice(0, 1))}</span>
        <span class="tp-qui"><strong>${escapeHtml(p.nom || 'Sans nom')}</strong><small>${escapeHtml(ROLES_TACHES[p.role] ? ROLES[p.role].label : p.role)}</small></span>
        <span class="badge ${!dues.length ? 'gray' : faites === dues.length ? 'green' : 'amber'}">${dues.length ? `${faites}/${dues.length}` : '—'}</span>
      </button>
      ${ouvert ? tpGroupes(p.taches, { cocher: false, apresBilan: tpHeureBilanPassee(String((tp.reglages || {}).heure_bilan || '18:30').slice(0, 5).replace(':', 'h')) }) : ''}
    </article>`;
  }).join('')}</div>`;
}
function tpRafraichirEquipe(){ const z = document.getElementById('tpZone'); if(z && tp.equipe) z.innerHTML = (tp.reglages && !tp.reglages.actif ? tpBandeauInactif() : '') + tpRenderEquipe(tp.equipe); }
function tpRenderReleve(lignes){
  const parPers = {};
  lignes.forEach(l => { const p = parPers[l.user_id] = parPers[l.user_id] || { nom: l.nom, role: l.role, jours: 0, dues: 0, faites: 0, manq: [] };
    p.jours++; p.dues += l.total; p.faites += l.faites; (l.manquees || []).forEach(m => p.manq.push({ date: l.date, ...m })); });
  const liste = Object.entries(parPers).sort((a, b) => b[1].manq.length - a[1].manq.length || String(a[1].nom).localeCompare(String(b[1].nom)));
  const moisDispo = []; const d = new Date(); for(let i = 0; i < 12; i++){ const x = new Date(d.getFullYear(), d.getMonth() - i, 1); moisDispo.push(`${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}`); }
  return `<div class="tp-outils">
      <select class="puce-select" aria-label="Mois" onchange="tp.mois=this.value; renderView('taches-personnel')">${moisDispo.map(m => `<option value="${m}"${m === tp.mois ? ' selected' : ''}>${moisLabel(m)}</option>`).join('')}</select>
      ${liste.length ? `<button type="button" class="btn secondary sm" onclick="window.print()">🖨️ Imprimer le relevé</button>` : ''}
    </div>
    ${!liste.length ? `<div class="empty">Aucun bilan du soir pour ce mois${tp.reglages && tp.reglages.actif ? '' : ' (le suivi n’est pas activé)'}.</div>` :
    `<div class="table-wrap"><table class="table tp-table"><thead><tr><th>Personne</th><th>Jours suivis</th><th>Tâches faites</th><th>Tâches non faites</th></tr></thead><tbody>
      ${liste.map(([id, p]) => `<tr><td><strong>${escapeHtml(p.nom || 'Sans nom')}</strong><br><small>${escapeHtml(ROLES[p.role] ? ROLES[p.role].label : p.role)}</small></td>
        <td>${p.jours}</td><td>${p.faites} / ${p.dues}</td>
        <td>${p.manq.length ? `<details><summary><span class="badge red">${p.manq.length}</span> voir les preuves</summary>
          <ul class="tp-preuves">${p.manq.map(m => `<li><strong>${fmtDate(m.date)}</strong> — ${escapeHtml(m.libelle)} : ${escapeHtml(m.preuve)}</li>`).join('')}</ul></details>` : '<span class="badge green">0</span>'}</td></tr>`).join('')}
    </tbody></table></div>`}`;
}
function tpRenderListe(){
  const r = tp.reglages, off = new Set(r.auto_desactivees || []);
  return `<section class="tp-groupe"><div class="tp-groupe-tete"><h3>Réglages</h3></div>
      <div class="form-grid">
        <div class="field"><label><input type="checkbox" id="tpActif" ${r.actif ? 'checked' : ''}> Suivi des tâches activé</label><div class="hint">Prévenez l’équipe avant d’activer.</div></div>
        <div class="field"><label for="tpHeure">Heure du bilan du soir</label><input type="time" id="tpHeure" value="${String(r.heure_bilan || '18:30').slice(0, 5)}"></div>
        <div class="field"><label for="tpDepuis">Premier jour suivi</label><input type="date" id="tpDepuis" value="${r.actif_depuis || todayISO()}"></div>
      </div>
      <div class="form-actions" style="justify-content:flex-start;"><button type="button" class="btn" onclick="tpEnregistrerReglages()">Enregistrer les réglages</button></div>
    </section>
    ${Object.entries(ROLES_TACHES).map(([role, titreRole]) => `<section class="tp-groupe"><div class="tp-groupe-tete"><h3>${titreRole}</h3></div>
      ${PERIODES_TACHES.map(([p, titre]) => {
        const auto = Object.entries(TACHES_AUTO).filter(([, x]) => x[0] === role && x[1] === p);
        const perso = (tp.taches || []).filter(t => t.role_cible === role && t.periode === p);
        if(!auto.length && !perso.length) return '';
        return `<div class="tp-sous">${titre}</div><ul class="tp-liste">
          ${auto.map(([code, x]) => `<li class="tp-tache ${off.has(code) ? 'eteinte' : ''}"><div class="tp-tache-tete"><strong>${escapeHtml(x[2])}</strong>
              <label class="tp-inter"><input type="checkbox" ${off.has(code) ? '' : 'checked'} onchange="tpBasculerAuto('${code}', this.checked)"> obligatoire</label></div>
              <div class="tp-preuve">🔎 Vérifié automatiquement : ${escapeHtml(x[3])}</div></li>`).join('')}
          ${perso.map(t => `<li class="tp-tache ${t.actif ? '' : 'eteinte'}"><div class="tp-tache-tete"><strong>${escapeHtml(t.libelle)}</strong>
              <span><label class="tp-inter"><input type="checkbox" ${t.actif ? 'checked' : ''} onchange="tpBasculerPerso('${t.id}', this.checked)"> obligatoire</label>
              <button type="button" class="btn secondary sm" onclick="tpSupprimer('${t.id}')" aria-label="Supprimer la tâche">🗑️</button></span></div>
              ${t.consigne ? `<div class="hint">${escapeHtml(t.consigne)}</div>` : ''}<div class="tp-preuve">✔ La personne coche « C’est fait » (date et heure gardées comme preuve)</div></li>`).join('')}
        </ul>`;
      }).join('')}</section>`).join('')}
    <section class="tp-groupe"><div class="tp-groupe-tete"><h3>Ajouter une tâche</h3><span class="hint">Pour une tâche que l’application ne peut pas vérifier seule : la personne la coche</span></div>
      <div class="form-grid">
        <div class="field" style="grid-column:1/-1;"><label for="tpLib">Tâche</label><input type="text" id="tpLib" maxlength="160" placeholder="Ex. : Vérifier les cahiers d’appel de la semaine"></div>
        <div class="field" style="grid-column:1/-1;"><label for="tpConsigne">Consigne (facultatif)</label><input type="text" id="tpConsigne" maxlength="500"></div>
        <div class="field"><label for="tpRole">Pour</label><select id="tpRole">${Object.entries(ROLES_TACHES).map(([k, v]) => `<option value="${k}">${v}</option>`).join('')}</select></div>
        <div class="field"><label for="tpPeriode">Période</label><select id="tpPeriode">${PERIODES_TACHES.map(([k, v]) => `<option value="${k}">${v}</option>`).join('')}</select></div>
      </div>
      <div class="form-actions" style="justify-content:flex-start;"><button type="button" class="btn" onclick="tpAjouter()">Ajouter la tâche</button></div>
    </section>`;
}
async function tpEnregistrerReglages(){
  const actif = $('#tpActif').checked, heure = $('#tpHeure').value || '18:30', depuis = $('#tpDepuis').value || todayISO();
  const { error } = await sb.from('reglages_taches').upsert({ ecole_id: session.ecoleId, actif, heure_bilan: heure, actif_depuis: depuis,
    auto_desactivees: tp.reglages.auto_desactivees || [], updated_at: new Date().toISOString() }, { onConflict: 'ecole_id' });
  if(error){ toast('Erreur : ' + error.message); return; }
  toast(actif ? `Suivi activé : bilan chaque soir à ${heure.replace(':', 'h')}` : 'Suivi des tâches désactivé'); renderView('taches-personnel');
}
async function tpBasculerAuto(code, oblig){
  const off = new Set(tp.reglages.auto_desactivees || []); if(oblig) off.delete(code); else off.add(code);
  const { error } = await sb.from('reglages_taches').upsert({ ecole_id: session.ecoleId, actif: !!tp.reglages.actif, heure_bilan: String(tp.reglages.heure_bilan || '18:30').slice(0, 5),
    actif_depuis: tp.reglages.actif_depuis, auto_desactivees: [...off], updated_at: new Date().toISOString() }, { onConflict: 'ecole_id' });
  if(error){ toast('Erreur : ' + error.message); return; }
  toast(oblig ? 'Tâche obligatoire' : 'Tâche retirée du suivi'); renderView('taches-personnel');
}
async function tpBasculerPerso(id, oblig){
  const { error } = await sb.from('taches_personnel').update({ actif: oblig }).eq('id', id);
  if(error){ toast('Erreur : ' + error.message); return; }
  renderView('taches-personnel');
}
async function tpSupprimer(id){
  if(!confirm('Supprimer cette tâche ? Ses coches passées seront effacées ; les bilans du soir déjà envoyés restent.')) return;
  const { error } = await sb.from('taches_personnel').delete().eq('id', id);
  if(error){ toast('Erreur : ' + error.message); return; }
  toast('Tâche supprimée'); renderView('taches-personnel');
}
async function tpAjouter(){
  const libelle = ($('#tpLib').value || '').trim();
  if(libelle.length < 3){ toast('Écrivez la tâche (3 caractères au moins).'); return; }
  const { error } = await sb.from('taches_personnel').insert({ ecole_id: session.ecoleId, libelle, consigne: ($('#tpConsigne').value || '').trim(), role_cible: $('#tpRole').value, periode: $('#tpPeriode').value });
  if(error){ toast('Erreur : ' + error.message); return; }
  toast('Tâche ajoutée'); renderView('taches-personnel');
}
