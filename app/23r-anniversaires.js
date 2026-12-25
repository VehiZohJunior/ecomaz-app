/* ---------------------------------------------------------------------
   ANNIVERSAIRES DES ÉLÈVES — application des parents (schema.sql section 143)
   Demande du fondateur (18/12/2026) : annoncer à tous les parents, bien en
   évidence, l'anniversaire de chaque élève. Choix du fondateur : prénom +
   initiale et classe, jamais l'âge ; le jour même ; un parent peut refuser
   l'annonce pour son enfant (case dans « Mon profil »).
   --------------------------------------------------------------------- */
const ANNIV = { liste: [], jour: '', minuterie: null };

function annivJourCle(d){ d = d || new Date(); return String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); }

async function chargerAnniversaires(){
  if(!session || !session.userId) return;
  try{
    const { data, error } = await sb.rpc('anniversaires_du_jour');
    if(error) throw error;
    ANNIV.liste = data || [];
  }catch(_e){ ANNIV.liste = []; }
  ANNIV.jour = annivJourCle();
  const z = document.getElementById('annivParent');
  if(z) z.innerHTML = renderAnnivContenu();
  clearInterval(ANNIV.minuterie);
  ANNIV.minuterie = setInterval(() => { if(!document.hidden) chargerAnniversaires(); }, 30 * 60000);
}

/* Mes propres enfants qui fêtent leur anniversaire aujourd'hui (le parent connaît déjà leur date). */
function mesEnfantsAnniversaire(){
  if(typeof apercuParentDirection === 'function' && apercuParentDirection()) return [];
  return elevesNesAujourdhui(DB.eleves || []);
}
function elevesNesAujourdhui(liste){
  const auj = annivJourCle();
  const bissextile = new Date(new Date().getFullYear(), 1, 29).getDate() === 29;
  return liste.filter(e => {
    const d = String(e.dateNaissance || '').slice(5, 10);
    return d === auj || (!bissextile && d === '02-29' && auj === '02-28');
  });
}

function renderAnnivContenu(){
  const liste = (ANNIV.jour === annivJourCle() ? ANNIV.liste : []) || [];
  const miens = mesEnfantsAnniversaire();
  if(!liste.length && !miens.length) return '';
  const prenom = e => escapeHtml(String(e.prenom || '').trim().split(/\s+/)[0] || '');
  return `<section class="anniv-carte em-rise" aria-label="Anniversaires du jour">
    <div class="anniv-confettis" aria-hidden="true">${'<i></i>'.repeat(14)}</div>
    <div class="anniv-tete">
      <span class="anniv-gateau" aria-hidden="true">🎂</span>
      <div><p class="anniv-sur">Aujourd’hui à l’école</p><h2 class="anniv-titre">Joyeux anniversaire&nbsp;!</h2></div>
    </div>
    ${miens.length ? `<p class="anniv-moi">🎉 C’est aujourd’hui l’anniversaire de votre enfant ${miens.map(prenom).join(' et ')}&nbsp;!</p>` : ''}
    ${liste.length ? `<ul class="anniv-liste">${liste.map(a => `<li><strong>${escapeHtml(a.libelle)}</strong>${a.classe ? `<span>${escapeHtml(a.classe)}</span>` : ''}</li>`).join('')}</ul>
    <p class="anniv-voeu">Toute l’école leur souhaite une très belle journée&nbsp;🎈</p>` : ''}
  </section>`;
}

function renderAnniversairesParent(){ return `<div id="annivParent">${renderAnnivContenu()}</div>`; }

/* « Mon profil » : une case par enfant pour annoncer ou non son anniversaire. */
function renderReglageAnniversaire(){
  // Direction (accès total) : les élèves de l'école qui fêtent leur anniversaire aujourd'hui
  const direction = typeof apercuParentDirection === 'function' && apercuParentDirection();
  const enfants = direction ? elevesNesAujourdhui(DB.eleves || []) : (DB.eleves || []);
  if(!enfants.length) return '';
  return `<div class="profil-sous">${direction ? 'Anniversaires d’aujourd’hui' : 'Anniversaire'}</div>
    <div class="anniv-reglage" id="annivReglage">
      ${enfants.map(e => `<label class="anniv-case"><input type="checkbox" checked data-eleve="${escapeHtml(e.id)}" onchange="changerAnnonceAnniversaire(this)">
        <span>Annoncer l’anniversaire de ${escapeHtml(String(e.prenom || '').trim().split(/\s+/)[0] || eleveFullName(e))} aux autres parents</span></label>`).join('')}
      <p class="hint">Seuls le prénom, l’initiale du nom et la classe sont affichés, le jour même. Jamais l’âge.</p>
    </div>`;
}
async function chargerReglageAnniversaire(){
  const z = document.getElementById('annivReglage'); if(!z) return;
  try{
    const { data, error } = await sb.rpc('mes_anniversaires_refuses');
    if(error) throw error;
    const refus = new Set((data || []).map(x => typeof x === 'string' ? x : (x && (x.mes_anniversaires_refuses || x.eleve_id))));
    z.querySelectorAll('input[data-eleve]').forEach(c => { c.checked = !refus.has(c.dataset.eleve); });
  }catch(_e){}
}
async function changerAnnonceAnniversaire(c){
  c.disabled = true;
  try{
    const { error } = await sb.rpc('regler_anniversaire', { p_eleve: c.dataset.eleve, p_annoncer: c.checked });
    if(error) throw error;
    const qui = typeof apercuParentDirection === 'function' && apercuParentDirection() ? 'de cet élève' : 'de votre enfant';
    toast(c.checked ? `L’anniversaire ${qui} sera annoncé.` : `L’anniversaire ${qui} ne sera pas annoncé.`, 'success');
    chargerAnniversaires();
  }catch(_e){ c.checked = !c.checked; toast('Réglage impossible pour le moment. Réessayez.', 'error'); }
  c.disabled = false;
}
