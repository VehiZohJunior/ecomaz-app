/* =====================================================================
   EcoMaZ — VERSION DE DÉMONSTRATION pour les prospects (25/11/2026)
   ---------------------------------------------------------------------
   Remplace le serveur Supabase par une base FICTIVE qui vit uniquement
   dans le navigateur du visiteur (enregistrée sur son appareil).
   Aucune connexion à la vraie base : aucune donnée de SUCCESS KIDS,
   aucun compte. Chargé AVANT supabase-client.min.js par les pages de
   la démo (voir tools/demo/construire_demo.py).
   ===================================================================== */
(function(){
  'use strict';
  const CLE_BASE = 'ecomaz_demo_base_v1', CLE_USER = 'ecomaz_demo_utilisateur';
  const SOURCE = window.ECOMAZ_DEMO_DONNEES;
  const ECOLE = SOURCE.ecoles[0].id;

  // ---- Les dates fictives suivent le calendrier : décalées de semaines entières
  //      (les jours de la semaine restent justes) pour finir la semaine passée.
  function decalerDates(D){
    const ancre = new Date(SOURCE._ancre + 'T12:00:00'), auj = new Date();
    auj.setHours(12, 0, 0, 0);
    const semaines = Math.max(0, Math.floor((auj - ancre) / (7 * 86400000)));
    if(!semaines) return D;
    const ms = semaines * 7 * 86400000;
    const re = /^(\d{4}-\d{2}-\d{2})/;
    const decale = v => v.replace(re, d => { const x = new Date(new Date(d + 'T12:00:00').getTime() + ms); return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`; });
    for(const t in D){ if(!Array.isArray(D[t])) continue;
      for(const l of D[t]) for(const c in l){ if(typeof l[c] === 'string' && re.test(l[c]) && c !== 'annee_scolaire' && c !== 'date_naissance') l[c] = decale(l[c]); } }
    return D;
  }
  function neuve(){ const D = JSON.parse(JSON.stringify(SOURCE)); delete D._ancre; return decalerDates(D); }
  let T;
  try{ T = JSON.parse(localStorage.getItem(CLE_BASE) || 'null'); }catch(_e){ T = null; }
  if(!T || T._version !== SOURCE._version) T = Object.assign(neuve(), { _version: SOURCE._version });
  // Plateformes de l'école de démonstration (liens neutres, rien de réel)
  if(T.ecoles && T.ecoles[0] && !(T.ecoles[0].liens_plateformes || []).length) T.ecoles[0].liens_plateformes = [
    { type: 'whatsapp', titre: 'Groupe WhatsApp des parents d’élèves', url: 'https://www.whatsapp.com/' },
    { type: 'facebook', titre: 'Page Facebook de l’école', url: 'https://www.facebook.com/' } ];
  let minuterie = null;
  function enregistrer(){ clearTimeout(minuterie); minuterie = setTimeout(() => { try{ localStorage.setItem(CLE_BASE, JSON.stringify(T)); }catch(_e){} }, 150); }
  // Un anniversaire « aujourd'hui » (pour montrer l'assistant), recalculé à chaque ouverture
  try{ const ann = (T.eleves || []).find(e => e.date_naissance && e.statut === 'Actif'); if(ann){ const d = new Date(); ann.date_naissance = ann.date_naissance.slice(0, 5) + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); } }catch(_e){}
  enregistrer();

  // ---- Utilisateur fictif courant
  const ROLES = {
    direction:  { id: 'demo-direction',  email: 'direction@demo.ecomaz',  page: 'index.html',      libelle: 'Direction',  icone: '🏫', aide: 'Tableau de bord, élèves, comptabilité (lecture)' },
    secretariat: { id: 'demo-secretariat', email: 'secretariat@demo.ecomaz', page: 'index.html', libelle: 'Secrétariat', icone: '🗂️', aide: 'Inscriptions, élèves, vie de l’école, rapports' },
    comptable:  { id: 'demo-comptable',  email: 'comptable@demo.ecomaz',  page: 'comptable.html',  libelle: 'Comptabilité', icone: '🧮', aide: 'Encaissements, dépenses, salaires, reçus' },
    enseignant: { id: 'demo-enseignant', email: 'enseignant@demo.ecomaz', page: 'enseignant.html', libelle: 'Enseignant', icone: '👩🏾‍🏫', aide: 'Appel, notes, devoirs, pointage' },
    parent:     { id: 'demo-parent',     email: 'parent@demo.ecomaz',     page: 'parent.html',     libelle: 'Parent',     icone: '👨🏾‍👧🏾', aide: 'Suivi de ses enfants, absences, paiements' },
    portier:    { id: 'demo-portier',    email: 'portier@demo.ecomaz',    page: 'portier.html',    libelle: 'Portier',    icone: '🚪', aide: 'Sorties des élèves, personnes autorisées' },
  };
  function utilisateur(){ let id = null; try{ id = localStorage.getItem(CLE_USER); }catch(_e){} const p = id && (T.profiles || []).find(x => x.id === id); return p ? { id: p.id, email: (Object.values(ROLES).find(r => r.id === p.id) || {}).email || 'demo@demo.ecomaz', role: 'authenticated' } : null; }
  function profilCourant(){ const u = utilisateur(); return u ? (T.profiles || []).find(p => p.id === u.id) : null; }

  // ---- Un parent ne voit que SES enfants (comme la règle de sécurité du vrai serveur)
  function enfantsDuParent(){ const p = profilCourant(); if(!p || p.role !== 'parent') return null; return new Set((T.parents_eleves || []).filter(l => l.parent_profile_id === p.id).map(l => l.eleve_id)); }

  const VUES = { enseignants_lecture: 'enseignants', eleves_portier_lecture: 'eleves', fne_config_lecture: 'fne_config', paiement_en_ligne_config_lecture: 'paiement_en_ligne_config' };
  const nomTable = t => VUES[t] || t;
  const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : 'd-' + Date.now().toString(36) + Math.random().toString(36).slice(2));
  const egal = (a, b) => a === b || (a != null && b != null && String(a) === String(b));
  const comparer = (a, b) => (a == null ? (b == null ? 0 : -1) : b == null ? 1 : a > b ? 1 : a < b ? -1 : 0);

  // Filtre « or » de Supabase (forme simple : col.eq.val et and(...) imbriqués)
  function decouper(x){
    const parts = []; let prof = 0, cour = '';
    for(const ch of x){ if(ch === '(') prof++; if(ch === ')') prof--; if(ch === ',' && !prof){ parts.push(cour); cour = ''; } else cour += ch; }
    if(cour) parts.push(cour);
    return parts.map(t => t.trim()).filter(Boolean).map(t => {
      const m = /^and\((.*)\)$/.exec(t);
      if(m){ const sous = decouper(m[1]); return l => sous.every(f => f(l)); }
      const [c, o, ...v] = t.split('.'); const val = v.join('.');
      if(o === 'eq') return l => egal(l[c], val);
      if(o === 'is') return l => val === 'null' ? l[c] == null : String(l[c]) === val;
      return () => true;
    });
  }
  function requete(table){
    const t = nomTable(table);
    let op = 'select', donnees = null, filtres = [], tris = [], debut = 0, fin = null, une = false, peutEtre = false, tete = false, retour = false, conflit = 'id', colonnes = null;
    const q = {
      select(c, o){ if(op !== 'select') retour = true; if(o && o.head) tete = true; if(typeof c === 'string' && c.trim() !== '*' && !c.includes('(')) colonnes = c.split(',').map(s => s.trim()).filter(Boolean); return q; },
      eq(c, v){ filtres.push(l => egal(l[c], v)); return q; },
      neq(c, v){ filtres.push(l => !egal(l[c], v)); return q; },
      in(c, vs){ const s = (vs || []).map(String); filtres.push(l => s.includes(String(l[c]))); return q; },
      gte(c, v){ filtres.push(l => l[c] != null && l[c] >= v); return q; }, lte(c, v){ filtres.push(l => l[c] != null && l[c] <= v); return q; },
      gt(c, v){ filtres.push(l => l[c] != null && l[c] > v); return q; }, lt(c, v){ filtres.push(l => l[c] != null && l[c] < v); return q; },
      is(c, v){ filtres.push(l => v === null ? l[c] == null : l[c] === v); return q; },
      not(c, o, v){ if(o === 'is' && (v === null || v === 'null')) filtres.push(l => l[c] != null); return q; },
      like(c, m){ return q.ilike(c, m); },
      ilike(c, m){ const re = new RegExp('^' + String(m).replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/%/g, '.*') + '$', 'i'); filtres.push(l => re.test(String(l[c] ?? ''))); return q; },
      contains(c, v){ const vs = Array.isArray(v) ? v : [v]; filtres.push(l => Array.isArray(l[c]) && vs.every(x => l[c].includes(x))); return q; },
      overlaps(c, v){ filtres.push(l => Array.isArray(l[c]) && (v || []).some(x => l[c].includes(x))); return q; },
      match(o){ for(const k in o) q.eq(k, o[k]); return q; },
      or(expr){ const termes = decouper(String(expr || '')); if(termes.length) filtres.push(l => termes.some(tm => tm(l))); return q; },
      filter(){ return q; }, textSearch(){ return q; },
      order(c, o){ tris.push([c, !o || o.ascending !== false]); return q; },
      limit(n){ fin = debut + n - 1; return q; }, range(a, b){ debut = a; fin = b; return q; },
      single(){ une = true; return q; }, maybeSingle(){ peutEtre = true; return q; },
      csv(){ return q; }, abortSignal(){ return q; },
      insert(x){ op = 'insert'; donnees = Array.isArray(x) ? x : [x]; return q; },
      upsert(x, o){ op = 'upsert'; donnees = Array.isArray(x) ? x : [x]; if(o && o.onConflict) conflit = o.onConflict; return q; },
      update(x){ op = 'update'; donnees = x; return q; },
      delete(){ op = 'delete'; return q; },
      then(ok, ko){ return new Promise(r => setTimeout(r, 40)).then(executer).then(ok, ko); },
    };
    function lignes(){ return (T[t] = T[t] || []); }
    function visibles(){
      let r = lignes();
      const enfants = enfantsDuParent();
      // Comme le vrai serveur (schema.sql section 146) : la comptabilité n'est lue que par le comptable, la direction et la fondation
      const COMPTA = ['paiements_scolarite','paiements_cotisations','ventes_gadgets','gadgets','depenses','paiements_salaires','budgets_comptables','comptes_syscohada','certifications_fne','recus','journal_compta','personnel_autre'];
      const pr = profilCourant();
      if(COMPTA.includes(t) && pr && !['comptable','direction','fondation'].includes(pr.role) && !(pr.role === 'parent' && ['paiements_scolarite','recus'].includes(t))) return [];
      if(t === 'messages_personnel'){ const u = utilisateur(); r = r.filter(l => u && (l.expediteur_id === u.id || l.destinataire_id === u.id)); }
      if(enfants){ if(t === 'eleves') r = r.filter(l => enfants.has(l.id)); else if(r[0] && 'eleve_id' in r[0]) r = r.filter(l => !l.eleve_id || enfants.has(l.eleve_id)); }
      return r;
    }
    function resultat(rows){
      rows = rows.map(l => { if(!colonnes) return { ...l }; const o = {}; colonnes.forEach(c => { const [n] = c.split(':'); o[n] = l[n]; }); return o; });
      if(tete) return { data: null, count: rows.length, error: null };
      if(une) return rows.length === 1 ? { data: rows[0], error: null } : { data: null, error: { message: rows.length ? 'Plusieurs lignes' : 'Aucune ligne', code: 'PGRST116' } };
      if(peutEtre) return { data: rows[0] || null, error: null };
      return { data: rows, count: rows.length, error: null };
    }
    function executer(){
      const passe = l => filtres.every(f => f(l));
      if(op !== 'select'){ window.__demoEcritures = (window.__demoEcritures || 0) + 1; (window.__demoTables = window.__demoTables || []).push(op + ' ' + t); }
      if(op === 'select'){
        let r = visibles().filter(passe);
        if(tris.length) r = r.slice().sort((a, b) => { for(const [c, asc] of tris){ const k = comparer(a[c], b[c]); if(k) return asc ? k : -k; } return 0; });
        const total = r.length;
        r = r.slice(debut, fin == null ? undefined : fin + 1);
        const res = resultat(r); if(!tete && !une && !peutEtre) res.count = total; return res;
      }
      if(op === 'insert' || op === 'upsert'){
        const cles = conflit.split(',').map(s => s.trim());
        const faits = donnees.map(d => {
          const l = { ...d }; if(!l.id && t !== 'bulletins_commentaires' && t !== 'coefficients_matieres') l.id = uuid();
          if(!l.ecole_id && t !== 'ecoles') l.ecole_id = ECOLE; if(!l.created_at) l.created_at = new Date().toISOString();
          if(['paiements_scolarite','paiements_cotisations','ventes_gadgets','depenses','paiements_salaires','gadgets','inscriptions_activites','personnel_autre','activites','echeances_scolarite'].includes(t)) l.saisi_le = new Date().toISOString();
          if(op === 'upsert'){ const ex = lignes().find(x => cles.every(k => egal(x[k], l[k]))); if(ex){ Object.assign(ex, d); return ex; } }
          lignes().push(l); return l;
        });
        enregistrer(); actionsInternes(t, faits);
        return retour ? resultat(faits) : { data: null, error: null };
      }
      if(op === 'update'){
        const cibles = visibles().filter(passe); cibles.forEach(l => Object.assign(l, donnees)); enregistrer();
        return retour ? resultat(cibles) : { data: null, error: null };
      }
      if(op === 'delete'){
        const cibles = visibles().filter(passe); T[t] = lignes().filter(l => !cibles.includes(l)); enregistrer();
        return retour ? resultat(cibles) : { data: null, error: null };
      }
    }
    return q;
  }
  // Petits automatismes du vrai serveur (reçu numéroté après un paiement)
  const REPONSES = ['Bien reçu, merci !', 'D’accord, je m’en occupe.', 'Merci pour l’information 👍', 'Je passe vous voir à la pause.'];
  function actionsInternes(t, faits){
    if(t === 'messages_personnel'){
      for(const m of faits){ const dest = (T.profiles || []).find(p => p.id === m.destinataire_id);
        if(dest && enLigneDemo(dest.id)) setTimeout(() => { T.messages_personnel.push({ id: uuid(), ecole_id: ECOLE, expediteur_id: dest.id, destinataire_id: m.expediteur_id, contenu: REPONSES[Math.floor(Math.random() * REPONSES.length)], lu_at: null, created_at: new Date().toISOString() }); m.lu_at = new Date().toISOString(); enregistrer(); }, 3500); }
    }
    if(t === 'paiements_scolarite' || t === 'paiements_cotisations'){
      T.recus = T.recus || [];
      for(const p of faits){ const n = T.recus.length + 1;
        T.recus.push({ id: uuid(), ecole_id: ECOLE, numero: `R-${new Date().getFullYear()}-${String(n).padStart(5, '0')}`, table_cible: t, enregistrement_id: p.id, eleve_id: p.eleve_id, montant: p.montant, objet: p.tranche || 'Paiement', mode_paiement: p.mode_paiement, date_paiement: p.date, emis_le: new Date().toISOString(), emis_par: (utilisateur() || {}).id, en_ligne: false }); }
    }
  }

  const ok = data => Promise.resolve({ data, error: null });
  const heure = () => new Date().toTimeString().slice(0, 5);
  const aujourdhui = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };
  const PERSONNEL = ['direction', 'fondation', 'secretariat', 'enseignant'];
  // Présence fictive : environ la moitié du personnel « connecté », le reste vu récemment
  function enLigneDemo(id){ let h = 0; for(const c of String(id)) h = (h * 31 + c.charCodeAt(0)) >>> 0; return h % 2 === 0; }
  function vuDemo(id){ let h = 7; for(const c of String(id)) h = (h * 17 + c.charCodeAt(0)) >>> 0; return new Date(Date.now() - (enLigneDemo(id) ? 20 : 600 + (h % 3000)) * 60000 / 60).toISOString(); }
  // ---- Tâches du personnel (démonstration) : même logique que le serveur, simplifiée
  const iso = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  function debutPeriodeDemo(p){ const d = new Date(); if(p === 'semaine'){ d.setDate(d.getDate() - ((d.getDay() + 6) % 7)); return iso(d); }
    if(p === 'mois') return aujourdhui().slice(0, 8) + '01';
    if(p === 'trimestre'){ const m = d.getMonth() + 1; return d.getFullYear() + (m >= 9 ? '-09-01' : m <= 3 ? '-01-01' : '-04-01'); } return aujourdhui(); }
  function finPeriodeDemo(p){ const d = new Date(); if(p === 'semaine'){ d.setDate(d.getDate() + (7 - ((d.getDay() + 6) % 7) - 1)); return iso(d); }
    if(p === 'mois') return iso(new Date(d.getFullYear(), d.getMonth() + 1, 0));
    if(p === 'trimestre'){ const m = d.getMonth() + 1; return d.getFullYear() + (m >= 9 ? '-12-31' : m <= 3 ? '-03-31' : '-07-31'); } return aujourdhui(); }
  function tachesDemo(p){
    const auj = aujourdhui(), r = [], cl = c => ((T.classes || []).find(x => x.id === c) || {}).nom || c;
    const reg = (T.reglages_taches || [])[0] || {}, off = new Set(reg.auto_desactivees || []);
    const j = { periode: 'jour', type: 'auto', excuse: false, echeance: true, fin: auj };
    if(p.role === 'enseignant'){
      const t = (T.enseignants || []).find(x => x.id === p.enseignant_id) || {}, classes = t.classes_assignees || [];
      const pe = (T.presences_enseignants || []).find(x => x.enseignant_id === t.id && x.date === auj && x.statut !== 'Absent');
      if(!off.has('ens_pointage')) r.push({ ...j, code: 'ens_pointage', libelle: 'Pointer mon arrivée à l’école', faite: !!pe, preuve: pe ? 'Arrivée enregistrée' + (pe.heure_arrivee ? ' à ' + pe.heure_arrivee.slice(0, 5).replace(':', 'h') : '') : 'Aucun pointage d’arrivée enregistré ce jour' });
      const faits = classes.filter(c => (T.presences_eleves || []).some(x => x.classe_id === c && x.date === auj)), manq = classes.filter(c => !faits.includes(c));
      if(!off.has('ens_appel') && classes.length) r.push({ ...j, code: 'ens_appel', libelle: 'Faire l’appel dans chacune de mes classes', faite: !manq.length,
        preuve: [faits.length ? 'Appel enregistré : ' + faits.map(cl).join(', ') : '', manq.length ? 'Appel non fait : ' + manq.map(cl).join(', ') : ''].filter(Boolean).join(' · ') });
      const dv = (T.devoirs || []).filter(x => classes.includes(x.classe_id) && String(x.created_at || '').slice(0, 10) === auj).length;
      if(!off.has('ens_cahier') && classes.length) r.push({ ...j, code: 'ens_cahier', libelle: 'Remplir le cahier de textes', faite: dv > 0, preuve: dv ? dv + ' travail(s) noté(s) dans le cahier de textes ce jour' : 'Rien noté dans le cahier de textes ce jour' });
      if(!off.has('ens_notes') && classes.length) r.push({ code: 'ens_notes', periode: 'mois', type: 'auto', excuse: false, echeance: false, fin: finPeriodeDemo('mois'), libelle: 'Saisir des notes dans chacune de mes classes', faite: true, preuve: 'Notes saisies ce mois-ci dans toutes vos classes' });
    }
    if(p.role === 'secretariat' || p.role === 'portier'){
      const code = p.role === 'portier' ? 'por_connexion' : 'sec_connexion';
      if(!off.has(code)) r.push({ ...j, code, libelle: p.role === 'portier' ? 'Ouvrir l’interface Portier (être en service)' : 'Ouvrir l’application EcoMaZ', faite: enLigneDemo(p.id) || p.id === (profilCourant() || {}).id, preuve: 'Application ouverte ce jour' });
    }
    if(p.role === 'secretariat' && !off.has('sec_demandes')) r.push({ ...j, code: 'sec_demandes', libelle: 'Traiter les demandes d’accès en attente (parents, portier)', faite: true, preuve: 'Aucune demande d’accès en attente depuis la veille' });
    (T.taches_personnel || []).filter(t => t.actif !== false && t.role_cible === p.role).forEach(t => {
      const c = (T.taches_cochees || []).find(x => x.tache_id === t.id && x.user_id === p.id && x.periode_debut === debutPeriodeDemo(t.periode));
      r.push({ code: 'perso', tache_id: t.id, periode: t.periode, type: 'coche', libelle: t.libelle, consigne: t.consigne || '', faite: !!c, excuse: false,
        echeance: t.periode === 'jour', fin: finPeriodeDemo(t.periode), preuve: c ? 'Cochée « Fait » le ' + c.coche_le.slice(8, 10) + '/' + c.coche_le.slice(5, 7) + ' à ' + c.coche_le.slice(11, 16).replace(':', 'h') + (c.commentaire ? ' — ' + c.commentaire : '') : 'Pas cochée « Fait »' });
    });
    return r;
  }
  // Bande annonce de démonstration : la fête de Noël, avec une affiche dessinée
  if(!T.bandes_annonces){
    const fin = new Date(); fin.setDate(fin.getDate() + 20);
    const affiche = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 800"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6E1023"/><stop offset="1" stop-color="#2A0710"/></linearGradient></defs><rect width="600" height="800" fill="url(#g)"/><g fill="#F2C14E" opacity=".9"><circle cx="80" cy="90" r="4"/><circle cx="520" cy="140" r="5"/><circle cx="460" cy="60" r="3"/><circle cx="130" cy="220" r="3"/><circle cx="540" cy="300" r="4"/></g><path d="M300 170 L420 420 H180 Z" fill="#1E7A4E"/><path d="M300 260 L450 540 H150 Z" fill="#23905C"/><rect x="280" y="540" width="40" height="60" fill="#6B3F2A"/><path d="M300 120 l14 30 32 4 -24 22 7 32 -29 -16 -29 16 7 -32 -24 -22 32 -4z" fill="#F2C14E"/><g fill="#F2C14E"><circle cx="250" cy="350" r="9"/><circle cx="345" cy="410" r="9"/><circle cx="270" cy="470" r="9"/><circle cx="360" cy="500" r="9"/></g><text x="300" y="665" text-anchor="middle" font-family="Georgia,serif" font-size="58" font-weight="700" fill="#FFF4D6">Joyeux Noël !</text><text x="300" y="720" text-anchor="middle" font-family="Arial,sans-serif" font-size="26" fill="#F2C14E">Fête de l’école · vendredi 19 décembre</text></svg>');
    T.bandes_annonces = [{ id: 'demo-annonce-noel', ecole_id: ECOLE, titre: 'Joyeux Noël ! Fête de l’école vendredi 19 décembre', message: 'Les enfants sont attendus à 9 h en tenue de fête. Spectacle, chants et goûter : les parents sont les bienvenus !',
      cibles: ['parents','enseignants','administration','portier'], style: 'fete', affiche, date_debut: aujourdhui(), date_fin: iso(fin), actif: true, auteur_nom: 'La direction', created_at: new Date().toISOString() }];
    enregistrer();
  }
  // Suivi activé dans la démonstration, avec deux tâches ajoutées et quelques bilans des jours passés
  if(!T.reglages_taches){
    T.reglages_taches = [{ ecole_id: ECOLE, actif: true, heure_bilan: '18:30:00', actif_depuis: aujourdhui(), auto_desactivees: [] }];
    T.taches_personnel = [
      { id: 'demo-tache-1', ecole_id: ECOLE, libelle: 'Afficher le menu de la cantine de la semaine', consigne: 'Dans « Menu de la cantine », avant lundi 8h.', role_cible: 'secretariat', periode: 'semaine', actif: true, created_at: new Date().toISOString() },
      { id: 'demo-tache-2', ecole_id: ECOLE, libelle: 'Fermer le portail à 7h45 et noter les retards', consigne: '', role_cible: 'portier', periode: 'jour', actif: true, created_at: new Date().toISOString() },
    ];
    T.bilans_taches = [];
    const perso = (T.profiles || []).filter(p => ['enseignant', 'secretariat', 'portier'].includes(p.role));
    for(let k = 1, n = 0; n < 4 && k < 10; k++){ const d = new Date(); d.setDate(d.getDate() - k); if(d.getDay() === 0 || d.getDay() === 6) continue; n++;
      perso.forEach((p, i) => { const rate = (i + n) % 3 === 0; T.bilans_taches.push({ id: uuid(), ecole_id: ECOLE, user_id: p.id, nom: p.nom_appel || p.nom_complet || '', role: p.role, date: iso(d), total: 3, faites: rate ? 2 : 3,
        manquees: rate ? [{ libelle: p.role === 'enseignant' ? 'Remplir le cahier de textes' : 'Ouvrir l’application EcoMaZ', periode: 'jour', preuve: p.role === 'enseignant' ? 'Rien noté dans le cahier de textes ce jour' : 'Application pas ouverte ce jour' }] : [] }); }); }
    enregistrer();
  }
  const RPC = {
    signaler_presence: () => null, quitter_presence: () => null,
    // Comptabilité (schema.sql section 146)
    fixer_frais_scolarite: a => { const c = (T.classes || []).find(x => x.id === a.p_classe); if(c){ c.frais_scolarite = a.p_montant; enregistrer(); } return null; },
    fixer_loyer_mensuel: a => { if(T.ecoles[0]){ T.ecoles[0].loyer_mensuel = a.p_montant; enregistrer(); } return null; },
    // Pages publiques de la démo
    ecole_preinscription: () => [{ nom_ecole: (T.ecoles[0] || {}).nom_ecole, logo_url: '', classes: (T.classes || []).map(c => c.nom) }],
    preinscrire: (a) => { T.preinscriptions = T.preinscriptions || []; T.preinscriptions.push({ id: uuid(), ecole_id: ECOLE, enfant_prenom: a.p_enfant_prenom, enfant_nom: a.p_enfant_nom, date_naissance: a.p_date_naissance, sexe: a.p_sexe, classe_souhaitee: a.p_classe, parent_nom: a.p_parent_nom, parent_tel: a.p_parent_tel, message: a.p_message, statut: 'nouvelle', created_at: new Date().toISOString() }); enregistrer(); return true; },
    affichage_ecole: () => ({ ecole: { id: ECOLE, nom_ecole: (T.ecoles[0] || {}).nom_ecole, logo_url: '' }, honneurs: T.tableau_honneur || [], actualites: (T.actualites_affichage || []).filter(a => { const f = a.date_fin || (d => (d.setDate(d.getDate() + 14), d.toISOString().slice(0, 10)))(new Date(a.created_at || Date.now())); return f >= aujourdhui(); }).slice().sort((x, y) => String(y.created_at).localeCompare(String(x.created_at))) }),
    // Rapport d'activité d'un enseignant (calculé ici comme le ferait le serveur, sur la base fictive)
    rapport_activite_enseignant: (a) => {
      const t = (T.enseignants || []).find(x => x.id === (a && a.p_enseignant)); if(!t) return null;
      const auj = aujourdhui(), debut = a.p_debut, fin = a.p_fin < auj ? a.p_fin : auj;
      const jours = []; for(let d = new Date(debut + 'T12:00:00'); ; d.setDate(d.getDate() + 1)){ const iso = d.toISOString().slice(0, 10); if(iso > fin) break; if(d.getDay() >= 1 && d.getDay() <= 5) jours.push(iso); }
      const classes = t.classes_assignees || [];
      const pres = (T.presences_eleves || []).filter(p => classes.includes(p.classe_id) && p.date >= debut && p.date <= fin);
      const faits = new Set(pres.map(p => p.classe_id + '|' + p.date));
      const attendus = jours.length * classes.length;
      const manques = []; jours.slice().reverse().forEach(j => classes.forEach(c => { if(!faits.has(c + '|' + j) && manques.length < 12) manques.push({ date: j, classe: ((T.classes || []).find(x => x.id === c) || {}).nom }); }));
      const pe = (T.presences_enseignants || []).filter(p => p.enseignant_id === t.id && p.date >= debut && p.date <= fin);
      const dans = (x, champ) => String(x[champ] || '').slice(0, 10) >= debut && String(x[champ] || '').slice(0, 10) <= fin;
      const devoirs = (T.devoirs || []).filter(d => classes.includes(d.classe_id) && dans(d, 'created_at')).length;
      const notes = (T.notes || []).filter(n => { const e = (T.eleves || []).find(x => x.id === n.eleve_id); return e && classes.includes(e.classe_id); }).length;
      const progs = (T.programmes || []).filter(p => p.enseignant_id === t.id);
      const chrono = pe.map(p => ({ quand: p.date + 'T' + (p.heure_arrivee || '07:30:00'), type: 'pointage', texte: 'Pointage : ' + p.statut + (p.heure_arrivee ? ' à ' + p.heure_arrivee.slice(0, 5) : '') }))
        .concat([...new Set(pres.map(p => p.date))].map(d => ({ quand: d + 'T08:05:00', type: 'appel', texte: 'Appel — ' + classes.map(c => ((T.classes || []).find(x => x.id === c) || {}).nom).join(', ') + ' (' + d.slice(8, 10) + '/' + d.slice(5, 7) + ')' })))
        .sort((x, y) => y.quand.localeCompare(x.quand)).slice(0, 30);
      return {
        enseignant: { nom: t.nom, prenom: t.prenom, sexe: t.sexe, matricule: t.matricule, classes: classes.map(c => ((T.classes || []).find(x => x.id === c) || {}).nom), matieres: t.matieres || [], a_un_compte: (T.profiles || []).some(p => p.enseignant_id === t.id) },
        periode: { debut, fin, jours_classe: jours.length },
        pointage: { presents: pe.filter(p => p.statut === 'Présent').length, retards: pe.filter(p => p.statut === 'Retard').length, minutes_retard: pe.reduce((s, p) => s + (p.statut === 'Retard' ? (p.minutes_retard || 0) : 0), 0), absences: pe.filter(p => p.statut === 'Absent').length, jours_pointes: pe.length },
        appels: { attendus, faits: faits.size, par_lui: faits.size, par_autre: 0, sans_auteur: 0, manquants: Math.max(0, attendus - faits.size), manques },
        devoirs, evaluations: 0, notes, appreciations: 0, messages: 0, publications: 0,
        programmes: { nb: progs.length, progression: progs.length ? Math.round(progs.reduce((s, p) => s + (p.progression || 0), 0) / progs.length) : 0 },
        chronologie: chrono };
    },
    personnel_connecte: () => { const moi = profilCourant(); if(!moi || !PERSONNEL.includes(moi.role)) return [];
      return (T.profiles || []).filter(p => p.id !== moi.id && (PERSONNEL.includes(p.role) || p.role === 'portier')).map(p => ({ id: p.id, nom: p.nom_complet, role: p.role, civilite: p.civilite,
        en_ligne: enLigneDemo(p.id), vu_le: vuDemo(p.id), photo_maj: ((T.photos_profils || []).find(x => x.user_id === p.id) || {}).maj || null, non_lus: (T.messages_personnel || []).filter(m => m.destinataire_id === moi.id && m.expediteur_id === p.id && !m.lu_at).length }))
        .sort((a, b) => (b.en_ligne - a.en_ligne) || a.nom.localeCompare(b.nom)); },
    parents_connectes: () => { const moi = profilCourant(); if(!moi || !['secretariat','direction','fondation'].includes(moi.role)) return [];
      const nomEleve = id => { const e = (T.eleves || []).find(x => x.id === id); return e ? e.prenom + ' ' + e.nom : ''; };
      return (T.profiles || []).filter(p => p.role === 'parent').map(p => ({ id: p.id, nom: p.nom_complet, civilite: p.civilite,
        enfants: (T.parents_eleves || []).filter(l => l.parent_profile_id === p.id).map(l => nomEleve(l.eleve_id)).filter(Boolean).join(', '),
        en_ligne: enLigneDemo(p.id), vu_le: vuDemo(p.id), derniere_connexion: vuDemo(p.id) })).sort((a, b) => (b.en_ligne - a.en_ligne) || a.nom.localeCompare(b.nom)); },
    suivi_invitations_parents: () => { const moi = profilCourant(); if(!moi || !['secretariat','direction','fondation'].includes(moi.role)) return [];
      const el = (T.eleves || []).filter(e => e.statut === 'Actif').slice(0, 12), parents = (T.profiles || []).filter(p => p.role === 'parent'), j = n => new Date(Date.now() - n * 86400000).toISOString();
      return el.map((e, k) => { const utilise = k % 3 !== 2, p = parents[k % Math.max(parents.length, 1)];
        return { id: 'inv-demo-' + k, enfants: e.prenom + ' ' + e.nom, eleve_ids: [e.id], telephone: '07' + String(10000000 + k * 7919).slice(0, 8), cree_le: j(10 - k % 5), expire_le: j(-20 + (k === 11 ? 40 : 0)),
          parent1: utilise ? ((p && p.civilite === 'F') ? 'Maman — ' : 'Papa — ') + (p ? p.nom_complet : 'Parent') : null, utilise_le1: utilise ? j(k % 4) : null,
          parent2: k % 4 === 0 ? 'Maman — ' + e.nom : null, utilise_le2: k % 4 === 0 ? j(1) : null,
          en_ligne: utilise && k % 5 === 0, vu_le: utilise ? j(k % 3) : null }; }); },
    definir_photo_profil: (a) => { const moi = profilCourant(); if(!moi) return null; T.photos_profils = (T.photos_profils || []).filter(x => x.user_id !== moi.id);
      if(!a || !a.p_photo) return null; const maj = new Date().toISOString(); T.photos_profils.push({ user_id: moi.id, photo: a.p_photo, maj }); enregistrer(); return maj; },
    photos_profils_de: (a) => (T.photos_profils || []).filter(x => (a && a.p_ids || []).includes(x.user_id)),
    marquer_messages_lus: (a) => { const moi = profilCourant(); let n = 0; (T.messages_personnel || []).forEach(m => { if(moi && m.destinataire_id === moi.id && m.expediteur_id === (a && a.p_de) && !m.lu_at){ m.lu_at = new Date().toISOString(); n++; } }); enregistrer(); return n; },
    mes_fonctions: () => { const p = profilCourant(); return p ? [{ role: p.role, principale: true }] : []; },
    compteur_portier_jour: () => (T.notifications_portier || []).filter(n => String(n.created_at || '').startsWith(aujourdhui())).length,
    jeton_qr_pointage: () => 'demo-jeton-qr', renouveler_jeton_qr_pointage: () => 'demo-jeton-qr',
    ecole_a_des_versements: () => true, usage_remplissage_mois: () => 0,
    compter_applaudissements: () => 0, apercu_invitation_parent: () => null,
    creer_invitation_parent: () => 'DEMO-' + Math.random().toString(36).slice(2, 8).toUpperCase(),
    // Bandes annonces (schema.sql section 142)
    mes_bandes_annonces: (a) => { const moi = profilCourant(); if(!moi) return [];
      const esp = moi.role === 'parent' ? 'parents' : moi.role === 'portier' ? 'portier' : moi.role === 'enseignant' ? 'enseignants' : (['parents','enseignants','administration','portier'].includes(a && a.p_espace) ? a.p_espace : 'administration');
      const auj = aujourdhui();
      return (T.bandes_annonces || []).filter(b => b.actif !== false && (b.cibles || []).includes(esp) && b.date_debut <= auj && b.date_fin >= auj)
        .map(b => ({ id: b.id, titre: b.titre, message: b.message, style: b.style, affiche: b.affiche, date_fin: b.date_fin })); },
    // Anniversaires des élèves (schema.sql section 143)
    anniversaires_du_jour: () => { const d = new Date(); const md = String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); const refus = T.anniversaires_refus || [];
      return (T.eleves || []).filter(e => e.statut === 'Actif' && e.date_naissance && e.date_naissance.slice(5, 10) === md && !refus.includes(e.id))
        .map(e => ({ libelle: String(e.prenom || '').split(' ')[0] + ' ' + String(e.nom || '?').charAt(0).toUpperCase() + '.', classe: ((T.classes || []).find(c => c.id === e.classe_id) || {}).nom || '' })); },
    mes_anniversaires_refuses: () => { const moi = profilCourant(); const miens = (T.parents_eleves || []).filter(l => moi && l.parent_profile_id === moi.id).map(l => l.eleve_id); return (T.anniversaires_refus || []).filter(id => miens.includes(id)); },
    regler_anniversaire: (a) => { T.anniversaires_refus = (T.anniversaires_refus || []).filter(id => id !== a.p_eleve); if(!a.p_annoncer) T.anniversaires_refus.push(a.p_eleve); enregistrer(); return null; },
    // Inscription parent : classes, puis élèves en prénom + initiale (schema.sql section 141)
    classes_demande: () => (T.classes || []).map(c => ({ id: c.id, nom: c.nom })),
    eleves_classe_demande: (a) => (T.eleves || []).filter(e => e.classe_id === (a && a.p_classe) && e.statut === 'Actif')
      .map(e => ({ id: e.id, libelle: String(e.prenom || '').split(' ')[0] + ' ' + String(e.nom || '?').charAt(0).toUpperCase() + '.' }))
      .sort((x, y) => x.libelle.localeCompare(y.libelle)),
    // Personnes connectées vues par un parent (schema.sql section 139)
    connectes_pour_parent: () => { const moi = profilCourant(); if(!moi || !['parent', 'direction'].includes(moi.role)) return null;
      const classes = moi.role === 'direction' ? (T.classes || []).map(c => c.id)   // direction : accès total (section 144)
        : (T.parents_eleves || []).filter(l => l.parent_profile_id === moi.id).map(l => ((T.eleves || []).find(e => e.id === l.eleve_id) || {}).classe_id).filter(Boolean);
      const nomC = c => ((T.classes || []).find(x => x.id === c) || {}).nom || '';
      const ecole = (T.profiles || []).filter(p => ['direction', 'secretariat'].includes(p.role) || (p.role === 'enseignant' && (((T.enseignants || []).find(t => t.id === p.enseignant_id) || {}).classes_assignees || []).some(c => classes.includes(c))))
        .map(p => { const t = (T.enseignants || []).find(x => x.id === p.enseignant_id) || {};
          return { id: p.id, nom: p.nom_appel || p.nom_complet || 'Sans nom', role: p.role, libelle: p.role === 'direction' ? 'Direction' : p.role === 'secretariat' ? 'Secrétariat' : 'Enseignant(e) — ' + (t.classes_assignees || []).filter(c => classes.includes(c)).map(nomC).join(', '),
            en_ligne: enLigneDemo(p.id), vu_le: vuDemo(p.id), photo_maj: ((T.photos_profils || []).find(x => x.user_id === p.id) || {}).maj || null }; })
        .sort((x, y) => ['direction', 'secretariat', 'enseignant'].indexOf(x.role) - ['direction', 'secretariat', 'enseignant'].indexOf(y.role));
      const parents = (T.profiles || []).filter(p => p.role === 'parent' && (p.id === moi.id || enLigneDemo(p.id)))
        .map(p => ({ id: p.id, moi: p.id === moi.id, nom: (p.civilite === 'F' ? 'Maman ' : p.civilite === 'M' ? 'Papa ' : '') + (p.nom_appel || String(p.nom_complet || 'Parent').split(' ')[0].toUpperCase()), photo_maj: ((T.photos_profils || []).find(x => x.user_id === p.id) || {}).maj || null }))
        .sort((x, y) => (y.moi ? 1 : 0) - (x.moi ? 1 : 0));
      return { ecole, nb_parents: parents.length, parents }; },
    // Tâches obligatoires du personnel (schema.sql section 137), calculées sur la base fictive
    mes_taches: () => { const moi = profilCourant(); const reg = (T.reglages_taches || [])[0] || {};
      return { actif: !!reg.actif, heure_bilan: String(reg.heure_bilan || '18:30').slice(0, 5).replace(':', 'h'), jour_classe: new Date().getDay() >= 1 && new Date().getDay() <= 5, date: aujourdhui(), taches: moi && reg.actif ? tachesDemo(moi) : [] }; },
    etat_taches_equipe: () => (T.profiles || []).filter(p => ['enseignant', 'secretariat', 'portier'].includes(p.role))
      .map(p => ({ user_id: p.id, nom: p.nom_appel || p.nom_complet || '', role: p.role, taches: tachesDemo(p) })),
    cocher_tache: (a) => { const moi = profilCourant(); const t = (T.taches_personnel || []).find(x => x.id === (a && a.p_tache)); if(!moi || !t) return null;
      T.taches_cochees = (T.taches_cochees || []).filter(x => !(x.tache_id === t.id && x.user_id === moi.id && x.periode_debut === debutPeriodeDemo(t.periode)));
      T.taches_cochees.push({ id: uuid(), tache_id: t.id, user_id: moi.id, periode_debut: debutPeriodeDemo(t.periode), coche_le: new Date().toISOString(), commentaire: String(a.p_commentaire || '').slice(0, 300) }); enregistrer(); return null; },
    decocher_tache: (a) => { const moi = profilCourant(); const t = (T.taches_personnel || []).find(x => x.id === (a && a.p_tache)); if(!moi || !t) return null;
      T.taches_cochees = (T.taches_cochees || []).filter(x => !(x.tache_id === t.id && x.user_id === moi.id && x.periode_debut === debutPeriodeDemo(t.periode))); enregistrer(); return null; },
  };
  // Remplissage intelligent de la démo : pas de serveur, des valeurs fictives plausibles pour chaque champ
  const PRENOMS = ['Awa', 'Koffi', 'Aya', 'Junior', 'Fatou', 'Ange', 'Prisca', 'Moussa'], NOMS = ['KOUASSI', 'KONÉ', 'YAO', 'BAMBA', 'TRAORÉ', 'AKA'];
  function valeurFictive(c, i){
    const n = (c.name + ' ' + (c.label || '') + ' ' + (c.format || '')).toLowerCase();
    const choix = /une valeur parmi : (.*)$/.exec(c.format || ''); if(choix){ const o = choix[1].split(' | ').filter(Boolean); return o[Math.min(1, o.length - 1)] || o[0]; }
    if(/^note_|note obtenue/.test(n)) return String(8 + ((i * 7) % 12));
    if(/frais|montant|prix|salaire|total|vers|tarif|nombre entier/.test(n)) return String(25000 + (i % 6) * 5000);
    if(/date|aaaa-mm-jj/.test(n)){ if(/naissance|né/.test(n)) return '2019-0' + (1 + i % 9) + '-1' + (i % 9); const d = new Date(Date.now() + (2 + i) * 86400000); return d.toISOString().slice(0, 10); }
    if(/heure|hh:mm/.test(n)) return ['07:30', '10:00', '12:00', '15:30', '16:30'][i % 5];
    if(/sexe|m ou f/.test(n)) return i % 2 ? 'M' : 'F';
    if(/t[ée]l[ée]phone|tel\b|chiffres/.test(n)) return '07000000' + String(10 + i).slice(-2);
    if(/mail/.test(n)) return 'parent' + (i + 1) + '@exemple.ci';
    if(/pr[ée]nom/.test(n)) return PRENOMS[i % PRENOMS.length];
    if(/parent|tuteur/.test(n)) return 'Mme ' + NOMS[(i + 2) % NOMS.length] + ' ' + PRENOMS[(i + 3) % PRENOMS.length];
    if(/nom/.test(n)) return NOMS[i % NOMS.length];
    if(/adresse|quartier/.test(n)) return 'Cocody, Abidjan';
    if(/mati[eè]re/.test(n)) return 'Mathématiques';
    return 'Exemple ' + (i + 1);
  }
  const FONCTIONS = {
    'smart-fill': (corps) => {
      const resultat = {};
      ((corps && corps.schema) || []).forEach((c, i) => { resultat[c.name] = { valeur: valeurFictive(c, i), confiance: i % 5 === 4 ? 'moyen' : 'élevé' }; });
      return { ok: true, resultat, moteur: 'demo' };
    },
    'valider-pointage-gps': () => ({ ok: true, action: 'arrivee', heure: heure(), statut: 'Présent', distanceMetres: 18, enseignant: 'Enseignant (démonstration)', minutesRetard: 0 }),
    'pointer-presence': (corps) => {
      const p = profilCourant(); const ens = p && p.enseignant_id;
      const action = (corps && corps.action) || 'arrivee';
      if(corps && corps.methode === 'appel') return { ok: true, distanceMetres: 18 };
      if(ens){ T.presences_enseignants = T.presences_enseignants || [];
        let l = T.presences_enseignants.find(x => x.enseignant_id === ens && x.date === aujourdhui());
        if(!l){ l = { id: uuid(), ecole_id: ECOLE, enseignant_id: ens, date: aujourdhui(), statut: 'Présent', methode: (corps && corps.methode) || 'GPS', minutes_retard: 0 }; T.presences_enseignants.push(l); }
        if(action === 'depart') l.heure_depart = heure(); else l.heure_arrivee = heure();
        enregistrer(); }
      return { ok: true, action, heure: heure(), distanceMetres: 18 };
    },
  };
  const client = {
    from: requete,
    rpc: (nom, args) => { if(!/^(mes_|personnel_connecte|parents_connectes|photos_profils_de|suivi_invitations|compteur|jeton|usage|ecole_a|compter|apercu|signaler_presence|quitter_presence|etat_|rapport_|affichage_|ecole_preinscription|rechercher|liste_|lire_|stat)/.test(nom)){ window.__demoEcritures = (window.__demoEcritures || 0) + 1; (window.__demoTables = window.__demoTables || []).push('rpc ' + nom); } return ok(RPC[nom] ? RPC[nom](args) : []); },
    functions: { invoke: async (nom, o) => { window.__demoEcritures = (window.__demoEcritures || 0) + 1; (window.__demoTables = window.__demoTables || []).push('fonction ' + nom); await new Promise(r => setTimeout(r, 300)); return { data: FONCTIONS[nom] ? FONCTIONS[nom](o && o.body) : { ok: true, demo: true, message: 'Action simulée (démonstration)' }, error: null }; } },
    channel(){ const c = { on(){ return c; }, subscribe(){ return c; }, unsubscribe(){}, send(){ return Promise.resolve('ok'); } }; return c; },
    removeChannel(){}, removeAllChannels(){},
    storage: { from: () => ({
      upload: async (chemin) => ({ data: { path: chemin }, error: null }),
      remove: async () => ({ data: [], error: null }), list: async () => ({ data: [], error: null }),
      getPublicUrl: () => ({ data: { publicUrl: 'icon-192.png' } }),
      createSignedUrl: async () => ({ data: { signedUrl: 'icon-192.png' }, error: null }),
      createSignedUrls: async (cs) => ({ data: (cs || []).map(c => ({ path: c, signedUrl: 'icon-192.png' })), error: null }),
      download: async () => ({ data: new Blob([]), error: null }) }) },
    auth: {
      getSession: async () => { const u = utilisateur(); return { data: { session: u ? { user: u, access_token: 'demo' } : null }, error: null }; },
      getUser: async () => ({ data: { user: utilisateur() }, error: null }),
      refreshSession: async () => { const u = utilisateur(); return { data: { session: u ? { user: u } : null, user: u }, error: null }; },
      signInWithPassword: async ({ email }) => {
        const r = Object.values(ROLES).find(x => x.email === String(email || '').toLowerCase());
        if(!r) return { data: {}, error: { message: 'Invalid login credentials' } };
        try{ localStorage.setItem(CLE_USER, r.id); }catch(_e){}
        const u = utilisateur(); return { data: { user: u, session: { user: u } }, error: null };
      },
      signInWithOAuth: async () => ({ data: {}, error: { message: 'Connexion Google indisponible dans la démonstration.' } }),
      signOut: async () => { try{ localStorage.removeItem(CLE_USER); }catch(_e){} setTimeout(afficherChoix, 50); return { error: null }; },
      onAuthStateChange: () => ({ data: { subscription: { unsubscribe(){} } } }),
      updateUser: async () => ({ data: { user: utilisateur() }, error: null }),
      resetPasswordForEmail: async () => ({ data: {}, error: null }),
      mfa: {
        getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: 'aal1', nextLevel: 'aal1' }, error: null }),
        listFactors: async () => ({ data: { all: [], totp: [] }, error: null }),
        enroll: async () => ({ data: null, error: { message: 'Indisponible dans la démonstration.' } }),
        challengeAndVerify: async () => ({ data: null, error: { message: 'Indisponible dans la démonstration.' } }),
        unenroll: async () => ({ data: null, error: null }),
      },
    },
  };
  window.supabase = { createClient: () => client };

  // ---- Position GPS simulée : le visiteur est « dans » l'école fictive
  //      (le contrôle de position du pointage et de l'appel se voit en action)
  try{
    const e = T.ecoles[0];
    const pos = () => ({ coords: { latitude: e.geofence_latitude + 0.0001, longitude: e.geofence_longitude + 0.0001, accuracy: 14, altitude: null, altitudeAccuracy: null, heading: null, speed: null }, timestamp: Date.now() });
    const geo = { getCurrentPosition(ok){ setTimeout(() => ok(pos()), 600); }, watchPosition(ok){ setTimeout(() => ok(pos()), 600); return 1; }, clearWatch(){} };
    Object.defineProperty(navigator, 'geolocation', { value: geo, configurable: true });
  }catch(_e){}

  // ---- Pas de service worker dans la démo (toujours la dernière version publiée)
  try{ if(navigator.serviceWorker){ navigator.serviceWorker.register = () => Promise.reject(new Error('démo')); navigator.serviceWorker.getRegistrations().then(rs => rs.forEach(r => r.unregister())).catch(() => {}); } }catch(_e){}

  // ---- Interface de la démo : choix du rôle + pastille « DÉMO »
  const STYLE = `
  #demo-choix{position:fixed;inset:0;z-index:2147483000;background:rgba(20,30,25,.72);display:flex;align-items:center;justify-content:center;padding:16px;font-family:Nunito,system-ui,sans-serif}
  #demo-choix .boite{background:#FFFDF8;color:#1E2A24;border-radius:18px;max-width:460px;width:100%;padding:22px 18px;box-shadow:0 18px 50px rgba(0,0,0,.35);max-height:92vh;overflow:auto}
  #demo-choix h2{margin:0 0 4px;font-size:1.3rem} #demo-choix p{margin:0 0 14px;color:#4A5A52;font-size:.95rem;line-height:1.4}
  #demo-choix button.role{display:flex;gap:12px;align-items:center;width:100%;text-align:left;border:1.5px solid #D9D2C3;background:#fff;border-radius:14px;padding:12px 14px;margin:0 0 10px;cursor:pointer;font:inherit;color:inherit}
  #demo-choix button.role:hover,#demo-choix button.role:focus{border-color:#2E7D62;outline:none;background:#F1F8F4}
  #demo-choix .ic{font-size:1.7rem} #demo-choix b{display:block;font-size:1.05rem} #demo-choix small{color:#5B6A62}
  #demo-choix .pied{font-size:.8rem;color:#6B776F;margin:6px 0 0}
  #demo-pastille{position:fixed;left:10px;bottom:calc(74px + env(safe-area-inset-bottom));z-index:2147482000;font-family:Nunito,system-ui,sans-serif}
  #demo-pastille>button{background:#B5492F;color:#fff;border:0;border-radius:999px;padding:7px 12px;font:700 .8rem Nunito,system-ui,sans-serif;box-shadow:0 4px 14px rgba(0,0,0,.25);cursor:pointer}
  #demo-pastille .menu{display:none;position:absolute;bottom:40px;left:0;background:#FFFDF8;color:#1E2A24;border-radius:12px;box-shadow:0 10px 30px rgba(0,0,0,.3);padding:8px;min-width:230px}
  #demo-pastille.ouvert .menu{display:block}
  #demo-pastille .menu p{margin:4px 8px 8px;font-size:.8rem;color:#5B6A62}
  #demo-pastille .menu button{display:block;width:100%;text-align:left;background:none;border:0;padding:9px 8px;border-radius:8px;font:600 .9rem Nunito,system-ui,sans-serif;color:inherit;cursor:pointer}
  #demo-pastille .menu button:hover{background:#F1F0EA}`;
  function style(){ if(document.getElementById('demo-style')) return; const s = document.createElement('style'); s.id = 'demo-style'; s.textContent = STYLE; document.head.appendChild(s); }
  function marquerNouveautesVues(id){ try{ (window.VERSIONS || (typeof VERSIONS !== 'undefined' ? VERSIONS : [])).forEach(v => localStorage.setItem(`ecomaz_nouveautes_${v.version}_${id}`, '1')); }catch(_e){} }
  function entrer(role){
    const r = ROLES[role];
    try{ localStorage.setItem(CLE_USER, r.id); sessionStorage.removeItem('ecomaz_fonction_choisie'); }catch(_e){}
    marquerNouveautesVues(r.id);
    const page = location.pathname.split('/').pop() || 'index.html';
    if(page === r.page) location.reload(); else location.href = r.page;
  }
  function afficherChoix(){
    style(); if(document.getElementById('demo-choix')) return;
    const nom = (T.ecoles[0] || {}).nom_ecole || 'École de démonstration';
    const d = document.createElement('div'); d.id = 'demo-choix'; d.setAttribute('role', 'dialog'); d.setAttribute('aria-label', 'Choisir un rôle');
    d.innerHTML = `<div class="boite"><h2>Bienvenue dans la démonstration d’EcoMaZ</h2>
      <p><b style="display:inline">${nom}</b> est une école <b style="display:inline">fictive</b>. Choisissez qui vous voulez être : vous pourrez tout essayer, rien n’est envoyé à une vraie école.</p>
      ${Object.entries(ROLES).map(([k, r]) => `<button class="role" data-role="${k}"><span class="ic">${r.icone}</span><span><b>${r.libelle}</b><small>${r.aide}</small></span></button>`).join('')}
      <p class="pied">Vos essais restent sur cet appareil. Le bouton rouge « DÉMO », en bas de l’écran, permet de changer de rôle ou de tout remettre à zéro.</p></div>`;
    d.addEventListener('click', e => { const b = e.target.closest('button.role'); if(b) entrer(b.dataset.role); });
    document.body.appendChild(d);
  }
  function afficherPastille(){
    style(); if(document.getElementById('demo-pastille')) return;
    const p = profilCourant();
    const d = document.createElement('div'); d.id = 'demo-pastille';
    d.innerHTML = `<button type="button" aria-haspopup="true">DÉMO · ${p ? (ROLES[p.role] || {}).libelle || p.role : ''} ▾</button>
      <div class="menu"><p>École fictive : vos essais restent sur cet appareil.</p>
      <button type="button" data-a="role">🔄 Changer de rôle</button>
      <button type="button" data-a="zero">🧹 Remettre la démo à zéro</button></div>`;
    d.addEventListener('click', e => {
      const a = e.target.closest('[data-a]');
      if(!a){ d.classList.toggle('ouvert'); return; }
      if(a.dataset.a === 'role'){ try{ localStorage.removeItem(CLE_USER); }catch(_e){} d.classList.remove('ouvert'); afficherChoix(); }
      if(a.dataset.a === 'zero' && confirm('Effacer tous vos essais et revenir à l’école de démonstration d’origine ?')){ clearTimeout(minuterie); try{ localStorage.removeItem(CLE_BASE); localStorage.removeItem(CLE_USER); }catch(_e){} location.href = 'index.html'; }
    });
    document.addEventListener('click', e => { if(!d.contains(e.target)) d.classList.remove('ouvert'); });
    document.body.appendChild(d);
  }
  // Pages publiques (pré-inscription, pointage GPS, écran d'affichage) : pas de choix de rôle
  function pagePublique(){ return /(preinscription|pointage-gps|affichage|404)\.html$/.test(location.pathname); }
  function demarrerInterface(){ if(pagePublique()) return; if(utilisateur()) afficherPastille(); else afficherChoix(); }
  if(document.readyState === 'loading') document.addEventListener('DOMContentLoaded', demarrerInterface); else demarrerInterface();
  window.ECOMAZ_DEMO = { entrer, remettreAZero(){ try{ localStorage.removeItem(CLE_BASE); }catch(_e){} } };
})();
