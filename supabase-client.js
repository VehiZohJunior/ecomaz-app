/* =========================================================================
   EcoMaZ — Couche de connexion à la base de données Supabase
   Remplace le stockage local (localStorage) par une vraie base distante,
   partagée entre les postes, avec authentification réelle et sécurité
   appliquée au niveau de la base (RLS), pas seulement dans l'interface.
   ========================================================================= */

// SUPABASE_URL et SUPABASE_KEY viennent maintenant de config.js (chargé
// avant ce fichier) — c'est ce qui permet à la même application de
// tourner contre le cloud ou contre un serveur local, sans dupliquer
// aucun fichier.
const sb = supabase.createClient(SUPABASE_URL, SUPABASE_KEY);

/* ---------------------------------------------------------------------
   Conversion générique camelCase (JS) <-> snake_case (PostgreSQL)
   --------------------------------------------------------------------- */
function camelToSnake(s){ return s.replace(/[A-Z]/g, m => '_' + m.toLowerCase()); }
function snakeToCamel(s){ return s.replace(/_([a-z0-9])/g, (_, c) => c.toUpperCase()); }
function rowToCamel(row){
  if(!row) return row;
  const out = {};
  for(const k in row) out[snakeToCamel(k)] = row[k];
  return out;
}
function rowsToCamel(rows){ return (rows||[]).map(rowToCamel); }
function objToSnake(obj){
  const out = {};
  for(const k in obj) out[camelToSnake(k)] = obj[k];
  return out;
}

/* ---------------------------------------------------------------------
   Session courante (utilisateur connecté)
   --------------------------------------------------------------------- */
const session = { userId:null, ecoleId:null, role:null, nomComplet:'', enseignantId:null, civilite:null, nomAppel:null };

// "getSession()" lit la session déjà en mémoire/localStorage, sans appel
// réseau (sauf si le jeton doit être rafraîchi) — contrairement à
// "getUser()", qui revalide toujours côté serveur. Nécessaire pour que
// l'appli puisse s'ouvrir hors ligne avec une session déjà active.
async function chargerProfilCourant(){
  const { data: { session: authSession } } = await sb.auth.getSession();
  const user = authSession?.user;
  if(!user) return null;
  try{
    const { data, error } = await sb.from('profiles').select('*').eq('id', user.id).single();
    if(error) throw error;
    if(!data) return null;
    session.userId = user.id;
    session.ecoleId = data.ecole_id;
    session.role = data.role;
    session.nomComplet = data.nom_complet || '';
    session.civilite = data.civilite || null;
    session.nomAppel = data.nom_appel || null;
    session.enseignantId = data.enseignant_id || null;
    session.mdpAChanger = data.mdp_a_changer === true;   // schema.sql section 128
    try{ localStorage.setItem('ecomaz_profil_cache', JSON.stringify(data)); }catch(_e){}
    return data;
  }catch(e){
    if(!erreurReseau(e)) return null;
    // Hors ligne : on retombe sur le dernier profil connu (mis en cache
    // localement à la dernière connexion réussie), pour permettre à
    // l'appli de s'ouvrir quand même.
    try{
      const cache = JSON.parse(localStorage.getItem('ecomaz_profil_cache') || 'null');
      if(cache && cache.id === user.id){
        session.userId = user.id;
        session.ecoleId = cache.ecole_id;
        session.role = cache.role;
        session.nomComplet = cache.nom_complet || '';
        session.civilite = cache.civilite || null;
        session.nomAppel = cache.nom_appel || null;
        session.enseignantId = cache.enseignant_id || null;
        session.mdpAChanger = cache.mdp_a_changer === true;
        return cache;
      }
    }catch(_e2){ /* pas de cache exploitable */ }
    return null;
  }
}

async function connexion(email, motDePasse){
  const { data, error } = await sb.auth.signInWithPassword({ email, password: motDePasse });
  if(error) return { ok:false, message: traduireErreurAuth(error) };
  try{ localStorage.setItem('ecomaz_derniere_activite', String(Date.now())); }catch(_e){}
  const profil = await chargerProfilCourant();
  if(!profil) return { ok:false, message: "Ce compte n'est associé à aucune école. Contactez votre administrateur." };
  return { ok:true, profil };
}
// Connexion par réseau social (Google). Le compte créé n'a AUCUN accès tant
// que l'école n'a pas approuvé sa demande (voir demandes_acces).
async function connexionGoogle(){
  try{ localStorage.setItem('ecomaz_derniere_activite', String(Date.now())); }catch(_e){}
  const { error } = await sb.auth.signInWithOAuth({
    provider: 'google',
    // prompt=select_account : Google demande toujours quelle adresse Gmail utiliser (téléphones avec plusieurs comptes)
    options: { redirectTo: window.location.origin + window.location.pathname + window.location.search, queryParams: { prompt: 'select_account' } },
  });
  if(error) return { ok:false, message: error.message || 'Connexion Google impossible.' };
  return { ok:true };
}
async function utilisateurAuthCourant(){
  const { data: { session: s } } = await sb.auth.getSession();
  return s?.user || null;
}
async function deconnexion(){
  await sb.auth.signOut();
  // Téléphone partagé : rien de la personne ne reste sur l'appareil (la file d'envois hors ligne est conservée)
  try{ const copies = await idbGetAll('snapshot'); for(const c of copies) await idbDelete('snapshot', c.ecoleId); }catch(_e){}
  try{ ['ecomaz_profil_cache', 'ecomaz_derniere_activite'].forEach(k => localStorage.removeItem(k)); sessionStorage.removeItem('ecomaz_fonction_choisie'); }catch(_e){}
  try{ Object.keys(localStorage).filter(k => k.startsWith('ecomaz_photos_')).forEach(k => localStorage.removeItem(k)); }catch(_e){}
  window.__fonctions = [];
  session.userId = null; session.ecoleId = null; session.role = null; session.nomComplet = '';
}
function traduireErreurAuth(error){
  if(error.message && error.message.includes('Invalid login credentials')) return 'Email ou mot de passe incorrect.';
  if(error.message && error.message.includes('rate limit')) return 'Trop de tentatives. Réessayez dans quelques minutes.';
  return error.message || 'Erreur de connexion.';
}

async function demanderReinitialisationMotDePasse(email){
  const { error } = await sb.auth.resetPasswordForEmail(email, {
    redirectTo: window.location.origin + window.location.pathname,
  });
  if(error) return { ok:false, message: traduireErreurAuth(error) };
  return { ok:true };
}
async function definirNouveauMotDePasse(nouveauMotDePasse){
  const { error } = await sb.auth.updateUser({ password: nouveauMotDePasse });
  if(error) return { ok:false, message: traduireErreurAuth(error) };
  return { ok:true };
}

/* ---------------------------------------------------------------------
   MODE HORS LIGNE — cache local (IndexedDB) + file d'attente
   ---------------------------------------------------------------------
   L'application doit pouvoir s'ouvrir ET être utilisée (lecture ET
   écriture) sans connexion : les données affichées sont alors les
   dernières connues, et toute modification est mise en file d'attente
   puis rejouée automatiquement dès que la connexion revient.

   Limite assumée, en toute transparence : en cas de modification
   CONFLICTUELLE (la même fiche modifiée sur deux appareils différents
   pendant qu'ils étaient tous les deux hors ligne), c'est la dernière
   synchronisation reçue par le serveur qui l'emporte — pas de fusion
   intelligente. Pour l'usage réel de cette appli (peu de comptes par
   école, actions rarement simultanées sur exactement la même fiche),
   ce compromis est raisonnable ; ce n'est pas une garantie absolue
   d'intégrité en cas d'usage multi-appareils vraiment simultané.
   --------------------------------------------------------------------- */
const IDB_NOM = 'ecomaz-offline';
const IDB_VERSION = 1;
let __idbPromise = null;
function ouvrirIDB(){
  if(__idbPromise) return __idbPromise;
  __idbPromise = new Promise((resolve, reject) => {
    if(!window.indexedDB){ reject(new Error('IndexedDB indisponible')); return; }
    const req = indexedDB.open(IDB_NOM, IDB_VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if(!db.objectStoreNames.contains('snapshot')) db.createObjectStore('snapshot', { keyPath: 'ecoleId' });
      if(!db.objectStoreNames.contains('file_attente')) db.createObjectStore('file_attente', { keyPath: 'id', autoIncrement: true });
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
  return __idbPromise;
}
async function idbGet(store, cle){
  const db = await ouvrirIDB();
  return new Promise((resolve, reject) => {
    const req = db.transaction(store, 'readonly').objectStore(store).get(cle);
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function idbPut(store, valeur){
  const db = await ouvrirIDB();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, 'readwrite');
    tx.objectStore(store).put(valeur);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
}
async function idbAdd(store, valeur){
  const db = await ouvrirIDB();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, 'readwrite');
    tx.objectStore(store).add(valeur);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
}
async function idbGetAll(store){
  const db = await ouvrirIDB();
  return new Promise((resolve, reject) => {
    const req = db.transaction(store, 'readonly').objectStore(store).getAll();
    req.onsuccess = () => resolve(req.result || []);
    req.onerror = () => reject(req.error);
  });
}
async function idbDelete(store, cle){
  const db = await ouvrirIDB();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, 'readwrite');
    tx.objectStore(store).delete(cle);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
}

// Distingue une vraie coupure réseau d'une erreur applicative (refus RLS,
// donnée invalide...) — seule une coupure réseau doit mettre l'opération
// en file d'attente ; une vraie erreur doit continuer à remonter normalement.
function erreurReseau(e){
  if(typeof navigator !== 'undefined' && navigator.onLine === false) return true;
  const msg = ((e && e.message) || '').toLowerCase();
  return msg.includes('failed to fetch') || msg.includes('networkerror') || msg.includes('load failed') || msg.includes('network request failed') || e instanceof TypeError;
}

let compteurFileAttente = 0, compteurFileErreurs = 0;
async function majCompteurFileAttente(){
  try{ const l = await idbGetAll('file_attente'); compteurFileAttente = l.length; compteurFileErreurs = l.filter(x => x.erreur).length; }
  catch(_e){ compteurFileAttente = 0; compteurFileErreurs = 0; }
  if(typeof onFileAttenteChange === 'function') onFileAttenteChange(compteurFileAttente, compteurFileErreurs);
}
// Éléments refusés par le serveur : visibles et traités par l'utilisateur (21/11/2026)
async function listerFileAttente(){ try{ return (await idbGetAll('file_attente')).sort((a, b) => a.id - b.id); }catch(_e){ return []; } }
async function abandonnerElementFile(id){
  const item = (await listerFileAttente()).find(x => x.id === id); if(!item) return;
  try{ await sb.from('erreurs_client').insert({ ecole_id: session.ecoleId, role: session.role, message: 'Abandonné par l’utilisateur après refus du serveur : ' + (item.erreur || ''), pile: JSON.stringify(item).slice(0, 4000) }); }catch(_e){}
  await idbDelete('file_attente', id);
  await majCompteurFileAttente();
}
async function mettreEnFileAttente(type, table, payload){
  await idbAdd('file_attente', { type, table, payload, ecoleId: session.ecoleId, horodatage: Date.now() });
  await majCompteurFileAttente();
}

let __synchroEnCours = false;
// force = true : réessaie aussi tout de suite les éléments déjà refusés une fois
async function synchroniserFileAttente(force){
  if(__synchroEnCours || typeof navigator === 'undefined' || navigator.onLine === false) return;
  __synchroEnCours = true;
  try{
    let items;
    try{ items = await idbGetAll('file_attente'); }catch(_e){ return; }
    items.sort((a,b) => a.id - b.id);
    for(const item of items){
      // Déjà refusé : nouvel essai au plus toutes les 10 minutes (ou à la demande)
      if(item.erreur && !force && Date.now() - (item.dernierEssai || 0) < 10 * 60000) continue;
      try{
        let error = null;
        if(item.type === 'insert'){
          ({ error } = await sb.from(item.table).insert(item.payload));
        } else if(item.type === 'update'){
          const { id, ecole_id, ...patch } = item.payload;
          ({ error } = await sb.from(item.table).update(patch).eq('id', id).eq('ecole_id', ecole_id));
        } else if(item.type === 'delete'){
          ({ error } = await sb.from(item.table).delete().eq('id', item.payload.id).eq('ecole_id', item.payload.ecole_id));
        } else if(item.type === 'deleteWhere'){
          let q = sb.from(item.table).delete().eq('ecole_id', item.payload.ecole_id);
          for(const k in item.payload.match) q = q.eq(k, item.payload.match[k]);
          ({ error } = await q);
        }
        if(error){
          if(erreurReseau(error)) break; // coupure pendant la synchro : on réessaiera plus tard
          throw error; // vraie erreur applicative
        }
        await idbDelete('file_attente', item.id);
      }catch(e){
        if(erreurReseau(e)) break;
        // Refus du serveur (règle de sécurité, donnée invalide, appel hors de
        // l'école…) : l'élément est GARDÉ dans le téléphone, marqué en erreur et
        // montré à l'utilisateur, qui choisit de réessayer ou d'abandonner.
        // Avant le 21/11/2026 il était supprimé : 2 dépenses perdues le 22/09.
        if(!item.erreur){ try{ await sb.from('erreurs_client').insert({ ecole_id: session.ecoleId, role: session.role, message: 'Refus à la synchro hors-ligne (élément gardé) : ' + e.message, pile: JSON.stringify(item).slice(0,4000) }); }catch(_e2){} }
        item.erreur = String((e && e.message) || e || 'Refus du serveur'); item.essais = (item.essais || 0) + 1; item.dernierEssai = Date.now();
        try{ await idbPut('file_attente', item); }catch(_e3){}
      }
    }
    await majCompteurFileAttente();
  } finally { __synchroEnCours = false; }
}
if(typeof window !== 'undefined'){
  window.addEventListener('online', () => { synchroniserFileAttente(); });
  setInterval(() => synchroniserFileAttente(), 30000);
}

/* ---------------------------------------------------------------------
   CRUD génériques — chaque appel passe par les policies RLS du projet.
   En cas de coupure réseau, insert/update/delete sont mis en file
   d'attente au lieu d'échouer : la fonction se comporte comme si
   l'opération avait réussi (elle sera rejouée automatiquement plus
   tard), pour que tout le code appelant existant continue de fonctionner
   sans changement.
   --------------------------------------------------------------------- */
// Date du jour (heure locale) et horodatage « il y a n jours » pour limiter les historiques chargés
function aujourdhuiLocal(){ const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`; }
function depuisJours(n){ return new Date(Date.now() - n * 86400000).toISOString(); }
/* Lecture COMPLÈTE par pages (correctif du 21/11/2026).
   Le serveur ne renvoie qu'un nombre limité de lignes par demande (1 000 par
   défaut chez Supabase) : sans pagination, au-delà de cette limite, les lignes
   suivantes disparaissaient SANS AUCUNE ERREUR (notes, appels, paiements…).
   On lit donc par paquets jusqu'au dernier, dans un ordre stable (tri
   secondaire sur id) pour qu'aucune ligne ne soit sautée ni lue deux fois.
   Renvoie { data, error } comme une requête Supabase normale. */
const PAGE_LIGNES = 1000;
async function pagine(fabrique, triId = true){
  const tout = [];
  for(let debut = 0; debut < 500000; debut += PAGE_LIGNES){
    let q = fabrique();
    if(triId) q = q.order('id', { ascending: true });
    let { data, error } = await q.range(debut, debut + PAGE_LIGNES - 1);
    // Vue sans colonne id : même lecture, sans le tri secondaire
    if(error && triId && /\bid\b/.test(String(error.message || '')) && /column|colonne/i.test(String(error.message || ''))){ return pagine(fabrique, false); }
    if(error) return { data: debut ? tout : null, error };
    tout.push(...(data || []));
    if(!data || data.length < PAGE_LIGNES) break;
  }
  return { data: tout, error: null };
}
async function dbSelectAll(table, orderBy){
  const { data, error } = await pagine(() => { let q = sb.from(table).select('*').eq('ecole_id', session.ecoleId); if(orderBy) q = q.order(orderBy); return q; });
  if(error) throw error;
  return rowsToCamel(data);
}
async function dbSelectUne(table){
  const { data, error } = await sb.from(table).select('*').eq('ecole_id', session.ecoleId).maybeSingle();
  if(error) throw error;
  return data ? rowToCamel(data) : null;
}
// Pour une vue qui filtre déjà par école dans sa propre définition SQL
// (pas de colonne ecole_id exposée) — voir tva_categories_lecture.
async function dbSelectVue(vue){
  const { data, error } = await pagine(() => sb.from(vue).select('*'), false);
  if(error) throw error;
  return rowsToCamel(data);
}
// NOTE : l'id est désormais TOUJOURS généré côté client (crypto.randomUUID),
// y compris en ligne — nécessaire pour pouvoir rendre immédiatement une
// ligne "optimiste" avec un vrai id quand l'insertion est mise en file
// d'attente hors ligne. Un éventuel id déjà présent dans l'objet (ex. id
// temporaire généré par buildSeed) est toujours ignoré/remplacé.
async function dbInsert(table, objCamel){
  const { id, ...rest } = objCamel;
  const row = objToSnake({ ...rest, id: crypto.randomUUID(), ecoleId: session.ecoleId });
  try{
    const { data, error } = await sb.from(table).insert(row).select().single();
    if(error) throw error;
    return rowToCamel(data);
  }catch(e){
    if(!erreurReseau(e)) throw erreurLisible(e);
    await mettreEnFileAttente('insert', table, row);
    return rowToCamel(row);
  }
}
async function dbInsertMany(table, objsCamel){
  if(!objsCamel.length) return [];
  const rows = objsCamel.map(o => { const { id, ...rest } = o; return objToSnake({ ...rest, id: crypto.randomUUID(), ecoleId: session.ecoleId }); });
  try{
    const { data, error } = await sb.from(table).insert(rows).select();
    if(error) throw error;
    return rowsToCamel(data);
  }catch(e){
    if(!erreurReseau(e)) throw e;
    for(const row of rows) await mettreEnFileAttente('insert', table, row);
    return rowsToCamel(rows);
  }
}
/* Erreurs de la base traduites en français clair (au lieu des messages
   techniques) — utilisé par toutes les modifications et suppressions. */
function erreurLisible(e){
  if(!e) return new Error('Action impossible.');
  const code = e.code || '', msg = String(e.message || '');
  if(code === '23503' || /foreign key/i.test(msg)) return new Error('Impossible : cet élément est encore utilisé ailleurs (par exemple des élèves sont encore inscrits dans cette classe, ou des paiements y sont liés). Déplacez ou supprimez d’abord ce qui en dépend.');
  if(code === '23505' || /duplicate key|unique/i.test(msg)) return new Error('Cet élément existe déjà (doublon refusé).');
  if(code === '42501' || /row-level security|permission denied/i.test(msg)) return new Error('Action refusée : votre profil n’a pas le droit de faire cette opération.');
  if(code === '23514' || /check constraint/i.test(msg)) return new Error('Valeur refusée : vérifiez les champs saisis (texte trop long, date ou montant impossible).');
  return e instanceof Error ? e : new Error(msg || 'Action impossible.');
}
const MESSAGE_SANS_EFFET = 'Action refusée : rien n’a été modifié (élément déjà supprimé, ou votre profil n’a pas le droit de le faire). Actualisez la page.';
/* Exige qu'une modification / suppression ait réellement touché une ligne.
   Sans cela, une règle de sécurité qui refuse en silence donnait « Supprimé »
   à l'écran alors que rien n'avait changé (l'élément réapparaissait). */
async function exigerEffet(requete){
  const r = await requete.select();
  if(r.error) return { data: null, error: erreurLisible(r.error) };
  if(!r.data || !r.data.length) return { data: null, error: new Error(MESSAGE_SANS_EFFET) };
  return { data: r.data, error: null };
}
async function dbUpdate(table, id, patchCamel){
  const patch = objToSnake(patchCamel);
  try{
    const { error } = await exigerEffet(sb.from(table).update(patch).eq('id', id).eq('ecole_id', session.ecoleId));
    if(error) throw error;
  }catch(e){
    if(!erreurReseau(e)) throw erreurLisible(e);
    await mettreEnFileAttente('update', table, { id, ecole_id: session.ecoleId, ...patch });
  }
}
async function dbDelete(table, id){
  try{
    const { error } = await exigerEffet(sb.from(table).delete().eq('id', id).eq('ecole_id', session.ecoleId));
    if(error) throw error;
  }catch(e){
    if(!erreurReseau(e)) throw erreurLisible(e);
    await mettreEnFileAttente('delete', table, { id, ecole_id: session.ecoleId });
  }
}
async function dbDeleteWhere(table, matchCamel){
  try{
    let q = sb.from(table).delete().eq('ecole_id', session.ecoleId);
    for(const k in matchCamel) q = q.eq(camelToSnake(k), matchCamel[k]);
    const { error } = await q;
    if(error) throw error;
  }catch(e){
    if(!erreurReseau(e)) throw e;
    const matchSnake = {}; for(const k in matchCamel) matchSnake[camelToSnake(k)] = matchCamel[k];
    await mettreEnFileAttente('deleteWhere', table, { ecole_id: session.ecoleId, match: matchSnake });
  }
}

/* ---------------------------------------------------------------------
   Chargement complet des données de l'école courante
   Reconstruit un objet DB de la même forme que l'ancien modèle
   localStorage, pour que toutes les fonctions d'affichage existantes
   continuent de fonctionner sans changement.
   --------------------------------------------------------------------- */
async function loadAllFromSupabase(){
  const [ecoleRow, classesRows, eleves, enseignants, notes, presencesEleves,
    presencesEnseignants, emploiTemps, programmes, bulletinsRows,
    paiementsScolarite, activites, inscriptionsActivites, paiementsCotisations,
    gadgets, ventesGadgets, personnelAutre, paiementsSalaires, depenses, messages,
    alertesPointage, echeancesScolarite, profiles, fneConfigRow, tvaCategories, paiementEnLigneRow,
    parentsEleves, tableauHonneur, actualitesAffichage, horairesAnnoncesRow, annoncesHoraires,
    notificationsPortier, messagesInternes, suggestions, pointagesGps, coefficientsMatieres, bulletinsResultats, certificationsFne, recus, fonctionsCompte
  ] = await Promise.all([
    sb.from('ecoles').select('*').eq('id', session.ecoleId).single(),
    dbSelectAll('classes'),
    dbSelectAll('eleves'),
    // "enseignants_lecture" (pas "enseignants" directement) : une vue qui
    // masque automatiquement téléphone/email/salaire/jeton QR pour tout
    // le monde sauf le personnel administratif — voir schema.sql section 21.
    dbSelectAll('enseignants_lecture'),
    dbSelectAll('notes'),
    dbSelectAll('presences_eleves'),
    dbSelectAll('presences_enseignants'),
    dbSelectAll('emploi_temps'),
    dbSelectAll('programmes'),
    dbSelectAll('bulletins_commentaires'),
    dbSelectAll('paiements_scolarite'),
    dbSelectAll('activites'),
    dbSelectAll('inscriptions_activites'),
    dbSelectAll('paiements_cotisations'),
    dbSelectAll('gadgets'),
    dbSelectAll('ventes_gadgets'),
    dbSelectAll('personnel_autre'),
    dbSelectAll('paiements_salaires'),
    dbSelectAll('depenses'),
    dbSelectAll('messages'),
    // Tolérant à l'absence de la table (migration pas encore appliquée) :
    // ne doit jamais empêcher le reste de l'application de charger.
    dbSelectAll('alertes_pointage').catch(()=>[]),
    dbSelectAll('echeances_scolarite').catch(()=>[]),
    dbSelectAll('profiles').catch(()=>[]),
    // fne_config_lecture : vue SANS la clé API (voir schema.sql section 27) —
    // 0 ou 1 ligne par école, tolérant à l'absence de la vue (migration pas
    // encore appliquée).
    dbSelectUne('fne_config_lecture').catch(()=>null),
    // tva_categories_lecture : vue école-filtrée sans besoin d'ecole_id côté
    // client (voir schema.sql section 28), tolérante à son absence.
    dbSelectVue('tva_categories_lecture').catch(()=>[]),
    // paiement_en_ligne_config_lecture : vue SANS les identifiants (voir
    // schema.sql section 29), tolérante à son absence.
    dbSelectUne('paiement_en_ligne_config_lecture').catch(()=>null),
    // Liens parent↔élève : tolérant à l'absence de la table (migration pas
    // encore appliquée).
    dbSelectAll('parents_eleves').catch(()=>[]),
    // Tableau d'affichage (tableaux d'honneur + actualités) : lu via les
    // vues publiques (mêmes que l'écran du hall et l'espace Parent), pour
    // que secrétariat/enseignant les voient aussi — seule Direction/
    // Fondation peut écrire sur les tables de base (RLS, schema.sql
    // section 34). Tolérant à l'absence des vues (migration pas encore
    // appliquée).
    dbSelectAll('tableau_honneur_public').catch(()=>[]),
    dbSelectAll('actualites_affichage_public', 'created_at').catch(()=>[]),
    dbSelectUne('horaires_annonces').catch(()=>null),
    // Seules les annonces du jour servent (annonce du moment, cloche) : pas tout l'historique
    sb.from('annonces_horaires_envoyees').select('*').eq('ecole_id', session.ecoleId).eq('date', aujourdhuiLocal()).then(r => rowsToCamel(r.data || []), () => []),
    // Notifications "portier" (parent arrivé) — RLS restreint déjà un
    // compte enseignant à celles de SES classes (schema.sql section 36).
    // Arrivées des parents au portail : les 7 derniers jours suffisent (cloche, « Parents arrivés »)
    sb.from('notifications_portier').select('*').eq('ecole_id', session.ecoleId).gte('created_at', depuisJours(7)).order('created_at').then(r => rowsToCamel(r.data || []), () => []),
    // Bulles Messages / Suggestions (schema.sql section 38).
    dbSelectAll('messages_internes', 'created_at').catch(()=>[]),
    dbSelectAll('suggestions', 'created_at').catch(()=>[]),
    // Pointage GPS (schema.sql section 39).
    dbSelectAll('pointages_gps', 'created_at').catch(()=>[]),
    // Bulletin officiel : coefficients et résultats figés (schema.sql section 79)
    dbSelectAll('coefficients_matieres').catch(()=>[]),
    dbSelectAll('bulletins_resultats').catch(()=>[]),
    // FNE en mode assisté : numéros obtenus sur la plateforme de la DGI (schema.sql section 107)
    dbSelectAll('certifications_fne').catch(()=>[]),
    // Souches des reçus (schema.sql section 113)
    dbSelectAll('recus', 'emis_le').catch(()=>[]),
    // Fonctions multiples d'une même personne (schema.sql section 125)
    dbSelectAll('fonctions_compte').catch(()=>[]),
  ]);

  if(ecoleRow.error) throw ecoleRow.error;
  const ecole = rowToCamel(ecoleRow.data);

  // La table "classes" porte la colonne frais_scolarite : on la reconstruit
  // ici sous la forme { classeId: montant } attendue par le reste de l'appli.
  const fraisScolarite = {};
  classesRows.forEach(c => { fraisScolarite[c.id] = c.fraisScolarite || 0; });

  // bulletins_commentaires : clé composite (eleveId_trimestre) -> texte,
  // comme l'ancien objet DB.bulletinsComments.
  const bulletinsComments = {};
  bulletinsRows.forEach(b => { bulletinsComments[`${b.eleveId}_${b.trimestre}`] = b.commentaire; });

  return {
    meta: {
      nomEcole: ecole.nomEcole, adresse: ecole.adresse, telephone: ecole.telephone,
      anneeScolaire: ecole.anneeScolaire, directeurNom: ecole.directeurNom,
      fondateurNom: ecole.fondateurNom, logo: ecole.logoUrl || '',
      liensPlateformes: Array.isArray(ecole.liensPlateformes) ? ecole.liensPlateformes : [],
      loyerMensuel: ecole.loyerMensuel || 0,
      niveaux: ecole.niveaux != null ? ecole.niveaux : ['prescolaire','primaire'], // [] explicite (nouvelle école vidée) ≠ null (colonne jamais définie)
      heureArriveeAttendue: (ecole.heureArriveeAttendue || '07:30:00').slice(0,5),
      geofenceLatitude: ecole.geofenceLatitude ?? null,
      scolariteVisibleParents: ecole.scolariteVisibleParents === true,
      relancesScolarite: ecole.relancesScolarite === true, heureRelances: (ecole.heureRelances || '10:00').slice(0, 5),
      voeuxAnniversaire: ecole.voeuxAnniversaire !== false, resumeHebdo: ecole.resumeHebdo !== false, estDemo: ecole.estDemo === true, notesContinuesParents: ecole.notesContinuesParents === true,
      bulletinsPublies: ecole.bulletinsPublies || [],
      geofenceLongitude: ecole.geofenceLongitude ?? null,
      geofenceRayonMetres: ecole.geofenceRayonMetres ?? 100,
      actif: ecole.actif !== false,
      accesSupportDeveloppeur: ecole.accesSupportDeveloppeur === true,
      assujettiTva: ecole.assujettiTva === true,
      tauxTva: ecole.tauxTva != null ? ecole.tauxTva : 18,
    },
    tvaCategories,
    paiementEnLigne: paiementEnLigneRow || {actif:false, prestataire:''},
    classes: classesRows,
    eleves, enseignants, notes, presencesEleves, presencesEnseignants,
    emploiTemps, programmes, bulletinsComments,
    fraisScolarite, paiementsScolarite, activites, inscriptionsActivites,
    paiementsCotisations, gadgets, ventesGadgets, personnelAutre,
    paiementsSalaires, depenses, messages, alertesPointage,
    echeancesScolarite: echeancesScolarite.slice().sort((a,b)=> (a.ordre-b.ordre) || (a.dateEcheance||'').localeCompare(b.dateEcheance||'')),
    profiles, parentsEleves, tableauHonneur, actualitesAffichage,
    horairesAnnonces: horairesAnnoncesRow, annoncesHoraires, notificationsPortier,
    messagesInternes, suggestions, pointagesGps, coefficientsMatieres, bulletinsResultats, certificationsFne, recus, fonctionsCompte,
    fneConfig: fneConfigRow || {regime:'recus', prestataire:'', cleConfiguree:false},
  };
}

/* ---------------------------------------------------------------------
   Chargement dédié pour un compte PARENT — volontairement séparé de
   loadAllFromSupabase() ci-dessus : un parent n'a besoin (et n'a le
   droit via RLS) de voir que son/ses propre(s) enfant(s), jamais les
   ~20 tables opérationnelles du personnel. Réutiliser le chargeur
   générique risquerait soit de casser (tables sans policy "parent",
   donc résultats vides) soit, pire, d'exposer trop de données si une
   policy existante s'avérait trop permissive pour ce rôle qui n'existait
   pas quand elle a été écrite.
   --------------------------------------------------------------------- */
function debutSemaine(d){
  const x = new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const j = (x.getDay() + 6) % 7; // lundi = 0
  x.setDate(x.getDate() - j);
  return x;
}
async function chargerDBParent(){
  // Tout est demandé EN MÊME TEMPS (3 vagues au lieu d'une dizaine d'allers-
  // retours successifs) : ouverture bien plus rapide sur un téléphone en 3G.
  // Les blocs facultatifs passent par sur() : en cas d'échec, la console
  // s'affiche quand même, sans ce bloc.
  const sur = (requete, defaut) => Promise.resolve(requete).then(r => (r && !r.error ? r.data : defaut), () => defaut);
  const d = new Date();
  const isoJ = x => `${x.getFullYear()}-${String(x.getMonth()+1).padStart(2,'0')}-${String(x.getDate()).padStart(2,'0')}`;
  const aujourdhui = isoJ(d);
  const lundi = debutSemaine(new Date());
  const vendredi = new Date(lundi); vendredi.setDate(lundi.getDate() + 4);
  const E = session.ecoleId;
  const [ecoleRow, eleves, classesRows, messages, annoncesHoraires, messagesInternes, tableauHonneur, actualitesAffichage,
    presences, applaudis, agendaRows, correctionsRows, persRows, santeRows, menusRows, demandesDocsRows, devoirsRows, horairesRow, edtRows] = await Promise.all([
    sb.from('ecoles').select('*').eq('id', E).single(),
    // RLS restreint déjà aux enfants liés à ce parent (voir policy
    // "lecture eleves par parent", schema.sql section 31) — pas besoin de
    // filtrer côté client.
    sb.from('eleves').select('*').eq('ecole_id', E),
    sb.from('classes').select('*').eq('ecole_id', E),
    // Notifications concernant son/ses enfant(s) uniquement (RLS — voir
    // policy "lecture messages par parent", schema.sql section 33).
    pagine(() => sb.from('messages').select('*').eq('ecole_id', E).order('date', {ascending:false}).order('heure', {ascending:false})),
    // Annonces horaires (RLS restreint déjà au cycle de son/ses enfant(s) —
    // voir policy "lecture annonces_horaires parent", schema.sql section 35).
    sb.from('annonces_horaires_envoyees').select('*').eq('ecole_id', E).eq('date', aujourdhuiLocal()).order('created_at', {ascending:false}),
    // Messages écrits par le personnel (RLS — schema.sql section 38).
    pagine(() => sb.from('messages_internes').select('*').eq('ecole_id', E).order('created_at', {ascending:false})),
    // Tableaux d'honneur / actualités : mêmes vues publiques que l'écran
    // du hall (affichage.html, schema.sql section 34) — déjà accessibles
    // à "authenticated", aucune donnée sensible (noms déjà destinés à un
    // affichage public).
    sb.from('tableau_honneur_public').select('*').eq('ecole_id', E),
    sb.from('actualites_affichage_public').select('*').eq('ecole_id', E).order('created_at', {ascending:false}),
    // Présences de la semaine (lundi → vendredi) de SES enfants uniquement
    // (RLS : policy "lecture presences_eleves parent", schema.sql section 43).
    sur(sb.from('presences_eleves').select('eleve_id,date,statut').eq('ecole_id', E).gte('date', isoJ(lundi)).lte('date', isoJ(vendredi)), null),
    // Applaudissements du tableau d'honneur (totaux + « déjà applaudi par moi »)
    sur(sb.rpc('compter_applaudissements'), []),
    // Agenda : événements à venir (toute l'école ou la classe de ses enfants — RLS)
    sur(sb.from('evenements_agenda').select('*').eq('ecole_id', E).gte('date_fin', aujourdhui).order('date_debut').limit(10), []),
    // Corrections de fiche en attente envoyées par ce parent
    sur(sb.from('corrections_fiches').select('*').eq('ecole_id', E).eq('statut', 'en_attente'), []),
    // Sécurité et santé de ses enfants (RLS : ses enfants seulement)
    sur(sb.from('personnes_autorisees').select('*').eq('ecole_id', E).order('created_at'), []),
    sur(sb.from('sante_eleves').select('*').eq('ecole_id', E), []),
    // Menu de la cantine des prochains jours
    sur(sb.from('menus_cantine').select('date, repas, gouter').eq('ecole_id', E).gte('date', aujourdhui).order('date').limit(7), []),
    // Demandes de documents de ce parent (RLS : ses enfants)
    sur(sb.from('demandes_documents').select('*').eq('ecole_id', E).order('created_at', { ascending:false }).limit(10), []),
    // Cahier de textes : devoirs à venir de la classe de ses enfants (RLS)
    sur(sb.from('devoirs').select('*').eq('ecole_id', E).gte('pour_le', aujourdhui).order('pour_le').limit(40), []),
    // Jours de classe de l'école (la semaine de présence n'affiche pas les jours sans classe)
    sur(sb.from('horaires_annonces').select('jours_cours').eq('ecole_id', E), []),
    // Emploi du temps des classes de ses enfants (RLS : schema.sql section 105)
    sur(sb.from('emploi_temps').select('id, classe_id, jour, slot_index, matiere, heure_debut, heure_fin, valable_du, valable_au').eq('ecole_id', E), []),
  ]);
  if(ecoleRow.error) throw ecoleRow.error;
  if(eleves.error) throw eleves.error;
  if(classesRows.error) throw classesRows.error;
  if(messages.error) throw messages.error;
  if(annoncesHoraires.error) throw annoncesHoraires.error;
  if(messagesInternes.error) throw messagesInternes.error;
  if(tableauHonneur.error) throw tableauHonneur.error;
  if(actualitesAffichage.error) throw actualitesAffichage.error;
  const ecole = rowToCamel(ecoleRow.data);
  const presencesSemaine = presences ? rowsToCamel(presences) : null;
  const applaudissements = rowsToCamel(applaudis || []);
  const agenda = rowsToCamel(agendaRows);
  const correctionsFiches = rowsToCamel(correctionsRows);
  const personnesAutorisees = rowsToCamel(persRows), santeEleves = rowsToCamel(santeRows);
  const menusCantine = menusRows || [];
  const devoirs = rowsToCamel(devoirsRows);
  const demandesDocuments = rowsToCamel(demandesDocsRows);
  // 2e vague, selon les réglages de l'école et l'agenda
  const avecReponse = agenda.filter(a => a.demandeReponse).map(a => a.id);
  const notesContinues = ecole.notesContinuesParents === true;
  const bulletins = (ecole.bulletinsPublies || []).length > 0 || notesContinues;
  const scolarite = ecole.scolariteVisibleParents === true;
  const [reponsesRows, resultatsRows, notesRows, evaluationsRows, commentairesRows, echeancesRows, paiementsRows] = await Promise.all([
    // Réponses déjà données aux dates de l'agenda (RLS : ses enfants)
    avecReponse.length ? sur(sb.from('reponses_agenda').select('*').in('evenement_id', avecReponse), []) : [],
    // Bulletins : résultats figés (rang, moyenne de classe…) des trimestres publiés
    bulletins ? sur(pagine(() => sb.from('bulletins_resultats').select('*').eq('ecole_id', E)), []) : [],
    // Bulletins : notes des trimestres publiés par l'école (RLS : ses enfants seulement)
    bulletins ? sur(pagine(() => sb.from('notes').select('eleve_id, matiere, note, note_sur, trimestre, type, date, evaluation_id').eq('ecole_id', E)), []) : [],
    // Titres des évaluations (si l'école montre les notes au fil de l'eau)
    notesContinues ? sur(sb.from('evaluations').select('id, titre, type, date, note_sur, matiere, trimestre').eq('ecole_id', E), []) : [],
    bulletins ? sur(sb.from('bulletins_commentaires').select('eleve_id, trimestre, commentaire').eq('ecole_id', E), []) : [],
    // Scolarité (reste à payer, reçus) : seulement si l'école l'a rendue visible
    scolarite ? sur(sb.from('echeances_scolarite').select('*').eq('ecole_id', E).order('ordre'), []) : [],
    scolarite ? sur(pagine(() => sb.from('paiements_scolarite').select('*').eq('ecole_id', E).order('date', { ascending:false })), []) : [],
  ]);
  const reponsesAgenda = rowsToCamel(reponsesRows);
  const notesParent = rowsToCamel(notesRows);
  const bulletinsResultats = rowsToCamel(resultatsRows);
  const evaluations = rowsToCamel(evaluationsRows);
  const appreciations = {};
  (commentairesRows || []).forEach(r => { appreciations[`${r.eleve_id}_${r.trimestre}`] = r.commentaire; });
  const echeancesScolarite = rowsToCamel(echeancesRows), paiementsScolarite = rowsToCamel(paiementsRows);
  return {
    meta: {
      nomEcole: ecole.nomEcole, adresse: ecole.adresse, telephone: ecole.telephone,
      anneeScolaire: ecole.anneeScolaire, logo: ecole.logoUrl || '',
      actif: ecole.actif !== false,
      scolariteVisibleParents: ecole.scolariteVisibleParents === true,
      bulletinsPublies: ecole.bulletinsPublies || [],
      geofenceLatitude: ecole.geofenceLatitude ?? null, geofenceLongitude: ecole.geofenceLongitude ?? null,
      estDemo: ecole.estDemo === true, notesContinuesParents: notesContinues,
      liensPlateformes: Array.isArray(ecole.liensPlateformes) ? ecole.liensPlateformes : [],
    },
    echeancesScolarite, paiementsScolarite, notes: notesParent, bulletinsComments: appreciations, agenda, reponsesAgenda, devoirs, correctionsFiches, menusCantine, demandesDocuments, bulletinsResultats, evaluations, personnesAutorisees, santeEleves,
    eleves: rowsToCamel(eleves.data),
    classes: rowsToCamel(classesRows.data),
    horairesAnnonces: (horairesRow || [])[0] ? { joursCours: horairesRow[0].jours_cours } : null,
    emploiTemps: rowsToCamel(edtRows || []),
    presencesSemaine,
    applaudissements,
    messages: rowsToCamel(messages.data),
    annoncesHoraires: rowsToCamel(annoncesHoraires.data),
    messagesInternes: rowsToCamel(messagesInternes.data),
    tableauHonneur: rowsToCamel(tableauHonneur.data),
    actualitesAffichage: rowsToCamel(actualitesAffichage.data),
  };
}

/* ---------------------------------------------------------------------
   Chargement dédié pour un compte PORTIER — le minimum absolu : la liste
   des élèves actifs (nom/prénom/classe uniquement, via la vue
   "eleves_portier_lecture", schema.sql section 36). Jamais les
   coordonnées des parents, jamais les notes/présences/comptabilité.
   --------------------------------------------------------------------- */
async function chargerDBPortier(){
  const [ecoleRow, eleves, classesRows] = await Promise.all([
    sb.from('ecoles').select('*').eq('id', session.ecoleId).single(),
    sb.from('eleves_portier_lecture').select('*'),
    sb.from('classes').select('id, nom, cycle').eq('ecole_id', session.ecoleId),
  ]);
  if(ecoleRow.error) throw ecoleRow.error;
  if(eleves.error) throw eleves.error;
  if(classesRows.error) throw classesRows.error;
  const ecole = rowToCamel(ecoleRow.data);
  return {
    meta: {
      nomEcole: ecole.nomEcole, adresse: ecole.adresse, telephone: ecole.telephone,
      anneeScolaire: ecole.anneeScolaire, logo: ecole.logoUrl || '',
      actif: ecole.actif !== false,
    },
    eleves: rowsToCamel(eleves.data),
    classes: rowsToCamel(classesRows.data),
  };
}

