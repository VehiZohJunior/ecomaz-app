/* =====================================================================
   FONDS D'ÉCRAN PHOTO ANIMÉS (05/12/2026)
   Demande de Vehi Zoh Junior : de belles photos en fond, qui donnent envie
   d'utiliser l'application, sur les écrans calmes ; JAMAIS sur les écrans où
   l'on lit ou saisit beaucoup (appel, notes, comptabilité, élèves, emploi du
   temps, rapports, paramètres, tableaux, impressions).
   Photos : paysages de Côte d'Ivoire, licences libres (Wikimedia Commons),
   aucun enfant reconnaissable — crédits : credits-photos.html.
   Animation lente (zoom et glissement ~1 min), arrêtée si l'appareil demande
   moins de mouvement ; contenu posé sur des panneaux nets (lisibilité).
   ===================================================================== */
const FONDS_ECRAN = {
  connexion: 'fond-lagune-flamboyant',
  parent: 'fond-flamboyants',
  vie: 'fond-lagune-palmiers',
  portier: 'fond-abidjan-lagune',
  enseignant: 'fond-lagune-cocotiers',
  secretariat: 'fond-yamoussoukro',
  direction: 'fond-plateau-nuit',
  fondation: 'fond-plateau-nuit',
  attente: 'fond-vague',
};
// Écrans du personnel qui reçoivent une photo (les autres restent sobres)
const VUES_AVEC_FOND = { dashboard: 'role', services: 'role', 'mes-taches': 'enseignant', agenda: 'vie', 'vie-ecole': 'vie' };

function choisirFondEcran(){
  const gate = document.getElementById('loginGate');
  if(gate && gate.classList.contains('open')) return /Demande envoyée|Demande refusée|Chargement/.test(gate.textContent || '') ? FONDS_ECRAN.attente : FONDS_ECRAN.connexion;
  if(!ui || !ui.role) return FONDS_ECRAN.connexion;
  if(ui.role === 'parent'){
    const v = ui.vueParent || 'accueil';
    if(v === 'vie') return FONDS_ECRAN.vie;
    return (v === 'accueil' || v === 'services') ? FONDS_ECRAN.parent : null;
  }
  if(ui.role === 'portier') return FONDS_ECRAN.portier;
  const regle = VUES_AVEC_FOND[ui.currentView || 'dashboard'];
  if(!regle) return null;
  if(regle === 'role') return FONDS_ECRAN[ui.role] || null;
  return FONDS_ECRAN[regle] || null;
}
const fondEcran = { actuel: null, minuterie: null };
function majFondEcran(){
  clearTimeout(fondEcran.minuterie);
  fondEcran.minuterie = setTimeout(appliquerFondEcran, 60);
}
function appliquerFondEcran(){
  let calque = document.getElementById('fondEcran');
  if(!calque){
    calque = document.createElement('div'); calque.id = 'fondEcran'; calque.setAttribute('aria-hidden', 'true');
    calque.innerHTML = '<div class="fe-photo"></div><div class="fe-voile"></div>';
    document.body.prepend(calque);
  }
  const nom = choisirFondEcran();
  document.body.classList.toggle('fond-actif', !!nom);
  if(!nom){ calque.classList.remove('visible'); fondEcran.actuel = null; return; }
  if(nom === fondEcran.actuel){ calque.classList.add('visible'); return; }
  fondEcran.actuel = nom;
  const url = `images/fonds/${nom}-${window.innerWidth <= 900 ? 900 : 1700}.webp`;
  const img = new Image();
  img.onload = () => {
    if(fondEcran.actuel !== nom) return;
    const photo = calque.querySelector('.fe-photo');
    calque.classList.remove('visible');
    setTimeout(() => { photo.style.backgroundImage = `url('${url}')`; photo.classList.remove('fe-anime'); void photo.offsetWidth; photo.classList.add('fe-anime'); calque.classList.add('visible'); }, calque.classList.contains('visible') ? 260 : 0);
  };
  img.src = url;
}
// Suit tout seul les changements d'écran (vues du personnel, accueil parent, portier, connexion)
(function surveillerEcrans(){
  const lancer = () => {
    const vc = document.getElementById('viewContainer'), gate = document.getElementById('loginGate');
    const obs = new MutationObserver(majFondEcran);
    if(vc) obs.observe(vc, { childList: true });
    if(gate) obs.observe(gate, { attributes: true, attributeFilter: ['class'], childList: true });
    majFondEcran();
  };
  if(document.readyState === 'loading') document.addEventListener('DOMContentLoaded', lancer); else lancer();
})();
