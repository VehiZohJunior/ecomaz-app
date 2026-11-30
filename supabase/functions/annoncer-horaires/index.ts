// =====================================================================
// EcoMaZ — Fonction Edge : annonces horaires automatiques « intelligentes »
// =====================================================================
// Appelée CHAQUE MINUTE par un job pg_cron (voir schema.sql sections 35 et
// 50 — le job lui-même, avec son secret, est appliqué séparément, jamais
// commité sur GitHub). Abidjan = UTC+0, aucune conversion nécessaire.
//
// Les horaires enregistrés sont les HEURES RÉELLES (début des cours, pause
// de 10h, pause de midi, après-midi, fin, fin du renforcement). Chaque
// annonce part « avance_minutes » AVANT (15 min par défaut) :
// - uniquement les jours de classe (jours_cours, lundi = 1 … dimanche = 7)
//   et pas pendant une suspension (vacances : suspendu_jusquau) ;
// - rattrapage : si une minute a été manquée, l'annonce part à l'appel
//   suivant tant que le moment annoncé n'est pas atteint ;
// - jamais deux fois (contrainte unique école / annonce / cycle / jour) ;
// - renforcement : les parents des élèves cochés « renforcement » reçoivent
//   un message à part (enfant retenu de 16h à 17h, puis fin du renforcement),
//   et ne reçoivent pas l'invitation à venir chercher l'enfant à 16h.
//
// Sécurité : accès public (verify_jwt=false, comme un webhook), protégé
// par le secret partagé « x-cron-secret » (variable CRON_SECRET).
// =====================================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.119.0';
import { ORIGINE_APPLI, ENTETES_SECURITE, messagePublic, limiter, tropVolumineux } from '../_shared/securite.ts';
import { envoyerPush, parentsDesEleves } from '../_shared/push.ts';

const CORS_HEADERS = {
  ...ENTETES_SECURITE,
  'Access-Control-Allow-Origin': ORIGINE_APPLI,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cron-secret',
};

type Cycle = 'primaire' | 'maternelle';
const CYCLES_CLASSES: Record<Cycle, string[]> = { primaire: ['Primaire'], maternelle: ['Garderie', 'Maternelle'] };
const LIBELLE: Record<Cycle, string> = { primaire: 'le Primaire', maternelle: 'la Maternelle' };

const enMinutes = (hhmm: string) => { const [h, m] = hhmm.split(':').map(Number); return h * 60 + m; };
const lisible = (hhmm: string) => hhmm.slice(0, 5).replace(':', 'h');

const fcfa = (n: number) => Math.round(n).toLocaleString('fr-FR').replace(/ | /g, ' ') + ' F';
const jj = (iso: string) => iso.split('-').reverse().join('/');
const ecartJours = (a: string, b: string) => Math.round((Date.parse(a + 'T12:00:00Z') - Date.parse(b + 'T12:00:00Z')) / 86400000);

// Relance polie des tranches impayées : dès le 25 du mois pour la tranche du mois suivant,
// puis J-3, jour J, J+7. Envoyée par notification (avec son et vibration) et dans la
// messagerie du parent, une seule fois par étape.
// deno-lint-ignore no-explicit-any
async function relancesScolarite(admin: any, aujourdhui: string, minuteActuelle: number): Promise<number> {
  const { data: ecoles } = await admin.from('ecoles').select('id, nom_ecole, heure_relances')
    .eq('actif', true).eq('relances_scolarite', true).eq('scolarite_visible_parents', true);
  let n = 0;
  for (const ec of (ecoles || []) as { id: string; nom_ecole: string; heure_relances: string }[]) {
    const h = String(ec.heure_relances || '10:00').slice(0, 5);
    if (minuteActuelle < enMinutes(h) || minuteActuelle > enMinutes(h) + 30) continue;
    const [{ data: ech }, { data: eleves }, { data: paiements }] = await Promise.all([
      admin.from('echeances_scolarite').select('id, label, montant, date_echeance, classe_id').eq('ecole_id', ec.id).not('date_echeance', 'is', null),
      admin.from('eleves').select('id, nom, prenom, classe_id').eq('ecole_id', ec.id).eq('statut', 'Actif'),
      admin.from('paiements_scolarite').select('eleve_id, tranche, montant').eq('ecole_id', ec.id),
    ]);
    const toutes = (ech || []) as { id: string; label: string; montant: number; date_echeance: string; classe_id: string | null }[];
    if (!toutes.length) continue;
    // Sécurité : tant qu'aucun versement n'est saisi pour l'école, tout le monde paraîtrait
    // « en retard » à tort (cas du 02 et 05/11/2026 : 152 relances erronées) → aucune relance.
    if (!(paiements || []).length) continue;
    const paye: Record<string, number> = {};
    for (const p of (paiements || []) as { eleve_id: string; tranche: string; montant: number }[]) {
      paye[`${p.eleve_id}|${p.tranche}`] = (paye[`${p.eleve_id}|${p.tranche}`] || 0) + Number(p.montant || 0);
    }
    const jourDuMois = Number(aujourdhui.slice(8, 10));
    const moisSuivant = (([a, m]) => (m === 12 ? `${a + 1}-01` : `${a}-${String(m + 1).padStart(2, '0')}`))(aujourdhui.split('-').map(Number) as [number, number]);
    for (const e of (eleves || []) as { id: string; nom: string; prenom: string; classe_id: string }[]) {
      const propres = toutes.filter((t) => t.classe_id === e.classe_id);
      const grille = propres.length ? propres : toutes.filter((t) => !t.classe_id);
      for (const t of grille) {
        const reste = Number(t.montant || 0) - (paye[`${e.id}|${t.label}`] || 0);
        if (reste <= 0) continue;
        const d = ecartJours(t.date_echeance, aujourdhui);
        const etape = d === 3 ? 'J-3' : d === 0 ? 'J' : d === -7 ? 'J+7'
          : (jourDuMois >= 25 && t.date_echeance.slice(0, 7) === moisSuivant) ? 'M25' : null; // dès le 25 : tranche du mois suivant
        if (!etape) continue;
        const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: ec.id, type: `scol|${e.id}|${t.id}|${etape}`, date: aujourdhui });
        if (deja) continue;
        const enfant = `${e.prenom} ${e.nom}`;
        const nomMois = new Date(t.date_echeance + 'T12:00:00Z').toLocaleDateString('fr-FR', { month: 'long', timeZone: 'UTC' });
        const texte = etape === 'M25'
          ? `Scolarité de ${nomMois} : la tranche « ${t.label} » de ${enfant} (${fcfa(reste)}) est à régler avant le ${jj(t.date_echeance)}. Vous pouvez la payer dès maintenant au secrétariat. Merci !`
          : etape === 'J-3'
          ? `Petit rappel : la tranche « ${t.label} » de ${enfant} (reste ${fcfa(reste)}) est à régler avant le ${jj(t.date_echeance)}. Merci !`
          : etape === 'J'
            ? `La tranche « ${t.label} » de ${enfant} (reste ${fcfa(reste)}) arrive à échéance aujourd’hui. Merci de passer au secrétariat.`
            : `La tranche « ${t.label} » de ${enfant} (reste ${fcfa(reste)}) n’est pas encore réglée (échéance du ${jj(t.date_echeance)}). Merci de passer au secrétariat ou de nous contacter.`;
        await admin.from('messages_internes').insert({ ecole_id: ec.id, destinataire_type: 'parent', eleve_id: e.id, contenu: '🎓 ' + texte, auteur_nom: ec.nom_ecole, auteur_id: null });
        const parents = await parentsDesEleves(admin, ec.id, [e.id]);
        await envoyerPush(admin, parents, { title: `💰 ${ec.nom_ecole} — scolarité`, body: texte, url: './parent.html', tag: `scol-${e.id}-${t.id}`, insistant: true, type: 'scolarite' });
        n++;
      }
    }
  }
  return n;
}

// Vœux d'anniversaire (schema.sql section 65) : à 8h, le jour de
// l'anniversaire d'un élève, ses parents reçoivent les vœux de l'école
// (notification + message). Une seule fois par élève et par an.
// deno-lint-ignore no-explicit-any
async function voeuxAnniversaire(admin: any, aujourdhui: string, minuteActuelle: number): Promise<number> {
  if (minuteActuelle < 8 * 60 || minuteActuelle > 8 * 60 + 30) return 0;
  const [an, mois, jour] = aujourdhui.split('-').map(Number);
  // Le 28 février d'une année non bissextile, on fête aussi les élèves nés le 29
  const bissextile = (an % 4 === 0 && an % 100 !== 0) || an % 400 === 0;
  const jours = mois === 2 && jour === 28 && !bissextile ? [28, 29] : [jour];
  const { data: ecoles } = await admin.from('ecoles').select('id, nom_ecole').eq('actif', true).eq('voeux_anniversaire', true);
  let n = 0;
  for (const ec of (ecoles || []) as { id: string; nom_ecole: string }[]) {
    const { data: eleves } = await admin.from('eleves').select('id, prenom, nom, date_naissance').eq('ecole_id', ec.id).eq('statut', 'Actif').not('date_naissance', 'is', null);
    for (const e of (eleves || []) as { id: string; prenom: string; nom: string; date_naissance: string }[]) {
      const [a, m, j] = String(e.date_naissance).slice(0, 10).split('-').map(Number);
      if (m !== mois || !jours.includes(j)) continue;
      const age = an - a;
      if (age <= 0 || age >= 30) continue;                        // date manifestement fausse
      const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: ec.id, type: `anniv|${e.id}`, date: aujourdhui });
      if (deja) continue;
      const texte = `Joyeux anniversaire ${e.prenom} ! Toute l’équipe de ${ec.nom_ecole} lui souhaite une très belle journée pour ses ${age} ans. 🎉`;
      await admin.from('messages_internes').insert({ ecole_id: ec.id, destinataire_type: 'parent', eleve_id: e.id, contenu: '🎂 ' + texte, auteur_nom: ec.nom_ecole, auteur_id: null });
      const parents = await parentsDesEleves(admin, ec.id, [e.id]);
      await envoyerPush(admin, parents, { title: `🎂 ${ec.nom_ecole}`, body: texte, url: './parent.html', tag: `anniv-${e.id}` });
      n++;
    }
  }
  return n;
}

// Résumé de la semaine (schema.sql section 69) : le vendredi à 17h30,
// chaque parent reçoit le bilan de ses enfants — présences de la semaine
// (si l'appel est fait), devoirs pour la semaine suivante, dates à venir.
// Une seule fois par parent et par semaine ; rien n'est envoyé s'il n'y a
// rien à dire.
// deno-lint-ignore no-explicit-any
async function resumeHebdo(admin: any, aujourdhui: string, minuteActuelle: number): Promise<number> {
  if (minuteActuelle < 17 * 60 + 30 || minuteActuelle > 18 * 60) return 0;
  const decale = (n: number) => { const d = new Date(aujourdhui + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };
  const lundi = decale(-4), lundiProchain = decale(3), vendrediProchain = decale(7);
  const { data: ecoles } = await admin.from('ecoles').select('id, nom_ecole').eq('actif', true).eq('resume_hebdo', true);
  let n = 0;
  for (const ec of (ecoles || []) as { id: string; nom_ecole: string }[]) {
    const { data: liens } = await admin.from('parents_eleves').select('parent_profile_id, eleve_id').eq('ecole_id', ec.id);
    if (!liens || !liens.length) continue;
    const ids = [...new Set((liens as { eleve_id: string }[]).map((l) => l.eleve_id))];
    const [{ data: eleves }, { data: pres }, { data: devoirs }, { data: agenda }] = await Promise.all([
      admin.from('eleves').select('id, prenom, classe_id').eq('ecole_id', ec.id).eq('statut', 'Actif').in('id', ids),
      admin.from('presences_eleves').select('eleve_id, statut, date').eq('ecole_id', ec.id).in('eleve_id', ids).gte('date', lundi).lte('date', aujourdhui),
      admin.from('devoirs').select('classe_id').eq('ecole_id', ec.id).gte('pour_le', lundiProchain).lte('pour_le', vendrediProchain),
      admin.from('evenements_agenda').select('titre, date_debut, classe_ids').eq('ecole_id', ec.id).gte('date_debut', decale(1)).lte('date_debut', decale(10)).order('date_debut'),
    ]);
    const parParent: Record<string, string[]> = {};
    for (const l of liens as { parent_profile_id: string; eleve_id: string }[]) (parParent[l.parent_profile_id] ||= []).push(l.eleve_id);
    for (const [parentId, siens] of Object.entries(parParent)) {
      const enfants = ((eleves || []) as { id: string; prenom: string; classe_id: string }[]).filter((e) => siens.includes(e.id));
      if (!enfants.length) continue;
      const lignes: string[] = [];
      for (const e of enfants) {
        const p = ((pres || []) as { eleve_id: string; statut: string }[]).filter((x) => x.eleve_id === e.id);
        const morceaux: string[] = [];
        if (p.length) {
          const abs = p.filter((x) => x.statut === 'Absent').length, ret = p.filter((x) => x.statut === 'Retard').length;
          morceaux.push(abs || ret ? `${p.length - abs} jour(s) présent(e)${abs ? `, ${abs} absence(s)` : ''}${ret ? `, ${ret} retard(s)` : ''}` : `présent(e) tous les jours ✅`);
        }
        const nbDevoirs = ((devoirs || []) as { classe_id: string }[]).filter((d) => d.classe_id === e.classe_id).length;
        if (nbDevoirs) morceaux.push(`${nbDevoirs} devoir(s) noté(s) pour la semaine prochaine`);
        if (morceaux.length) lignes.push(`${e.prenom} : ${morceaux.join(' · ')}`);
      }
      const classes = enfants.map((e) => e.classe_id);
      const dates = ((agenda || []) as { titre: string; date_debut: string; classe_ids: string[] | null }[])
        .filter((a) => !a.classe_ids || a.classe_ids.some((c) => classes.includes(c))).slice(0, 2)
        .map((a) => `${a.titre} (${a.date_debut.split('-').reverse().slice(0, 2).join('/')})`);
      if (dates.length) lignes.push(`À venir : ${dates.join(', ')}`);
      if (!lignes.length) continue;
      const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: ec.id, type: `resume|${parentId}`, date: aujourdhui });
      if (deja) continue;
      await envoyerPush(admin, [parentId], { title: `📊 La semaine — ${ec.nom_ecole}`, body: lignes.join('\n').slice(0, 400), url: './parent.html', tag: 'resume-semaine' });
      n++;
    }
  }
  return n;
}

// Bilan de la semaine pour la direction et la fondation : le vendredi à 17h30,
// une notification avec l'appel de la semaine (jours-classes faits, classes sans
// appel), les alertes des enseignants, les versements saisis et, dans le dernier
// mois d'un trimestre, les appréciations écrites. Une seule fois par école et par semaine.
// deno-lint-ignore no-explicit-any
async function resumeDirection(admin: any, aujourdhui: string, minuteActuelle: number): Promise<number> {
  if (minuteActuelle < 17 * 60 + 30 || minuteActuelle > 18 * 60) return 0;
  const decale = (n: number) => { const d = new Date(aujourdhui + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };
  const lundi = decale(-4);
  const { data: ecoles } = await admin.from('ecoles').select('id, nom_ecole').eq('actif', true);
  let n = 0;
  for (const ec of (ecoles || []) as { id: string; nom_ecole: string }[]) {
    const [{ data: classes }, { data: eleves }, { data: pres }, { data: horaires }, { data: agenda }, { data: comptes }, { data: paie }] = await Promise.all([
      admin.from('classes').select('id, nom').eq('ecole_id', ec.id),
      admin.from('eleves').select('id, classe_id').eq('ecole_id', ec.id).eq('statut', 'Actif'),
      admin.from('presences_eleves').select('classe_id, date').eq('ecole_id', ec.id).gte('date', lundi).lte('date', aujourdhui),
      admin.from('horaires_annonces').select('jours_cours').eq('ecole_id', ec.id).maybeSingle(),
      admin.from('evenements_agenda').select('titre, type, date_debut, date_fin, classe_ids').eq('ecole_id', ec.id),
      admin.from('profiles').select('id, role, enseignant_id').eq('ecole_id', ec.id).in('role', ['direction', 'fondation', 'enseignant']),
      admin.from('paiements_scolarite').select('montant, date').eq('ecole_id', ec.id).gte('date', lundi).lte('date', aujourdhui),
    ]);
    const dirigeants = ((comptes || []) as { id: string; role: string }[]).filter((c) => c.role !== 'enseignant').map((c) => c.id);
    if (!dirigeants.length || !(eleves || []).length) continue;
    // Jours de classe de la semaine (jours de cours, hors vacances de toute l'école)
    const jours = ((horaires as { jours_cours?: number[] } | null)?.jours_cours) || [1, 2, 3, 4, 5];
    const vac = ((agenda || []) as { type: string; date_debut: string; date_fin: string; classe_ids: string[] | null }[]).filter((a) => a.type === 'vacances' && (!a.classe_ids || !a.classe_ids.length));
    const joursClasse: string[] = [];
    for (let k = 0; k <= 4; k++) {
      const d = decale(-4 + k), iso = ((new Date(d + 'T12:00:00Z').getUTCDay() + 6) % 7) + 1;
      if (jours.includes(iso) && !vac.some((v) => v.date_debut <= d && v.date_fin >= d)) joursClasse.push(d);
    }
    if (!joursClasse.length) continue; // semaine de vacances : rien à dire
    const avecEleves = ((classes || []) as { id: string; nom: string }[]).filter((c) => (eleves as { classe_id: string }[]).some((e) => e.classe_id === c.id));
    const faits = new Set(((pres || []) as { classe_id: string; date: string }[]).map((p) => `${p.classe_id}|${p.date}`));
    const attendus = avecEleves.length * joursClasse.length;
    const realises = avecEleves.reduce((t, c) => t + joursClasse.filter((d) => faits.has(`${c.id}|${d}`)).length, 0);
    const jamais = avecEleves.filter((c) => !joursClasse.some((d) => faits.has(`${c.id}|${d}`))).map((c) => c.nom);
    const lignes: string[] = [];
    lignes.push(`Appel : ${realises}/${attendus} jours-classes${realises >= attendus ? ' ✅' : ''}${jamais.length ? ` — sans appel cette semaine : ${jamais.slice(0, 5).join(', ')}${jamais.length > 5 ? '…' : ''}` : ''}`);
    // Alertes des enseignants (téléphones abonnés)
    const profs = ((comptes || []) as { id: string; role: string; enseignant_id: string | null }[]).filter((c) => c.role === 'enseignant' && c.enseignant_id);
    if (profs.length) {
      const { data: abos } = await admin.from('push_abonnements').select('user_id').in('user_id', profs.map((p) => p.id));
      const avec = new Set(((abos || []) as { user_id: string }[]).map((a) => a.user_id));
      lignes.push(`Alertes activées : ${avec.size}/${profs.length} enseignant(s)`);
    }
    const vers = (paie || []) as { montant: number }[];
    lignes.push(vers.length ? `Versements saisis : ${vers.length} (${fcfa(vers.reduce((t, x) => t + Number(x.montant || 0), 0))})` : 'Aucun versement saisi cette semaine');
    // Dernier mois d'un trimestre : appréciations écrites
    const fins = ((agenda || []) as { titre: string; date_debut: string; date_fin: string }[])
      .map((a) => ({ n: /fin du\s*1/i.test(a.titre) ? 1 : /fin du\s*2/i.test(a.titre) ? 2 : /fin du\s*3/i.test(a.titre) ? 3 : 0, d: a.date_fin || a.date_debut }))
      .filter((x) => x.n && x.d >= aujourdhui).sort((a, b) => a.d.localeCompare(b.d));
    if (fins.length && fins[0].d <= decale(30)) {
      const trim = `Trimestre ${fins[0].n}`;
      const { count } = await admin.from('bulletins_commentaires').select('eleve_id', { count: 'exact', head: true }).eq('ecole_id', ec.id).eq('trimestre', trim);
      lignes.push(`Bulletins du ${fins[0].n === 1 ? '1er' : fins[0].n + 'e'} trimestre (fin le ${fins[0].d.split('-').reverse().slice(0, 2).join('/')}) : ${count || 0}/${(eleves || []).length} appréciation(s)`);
    }
    // Évaluations validées par les enseignants cette semaine (Boîte à évaluations, section 116)
    const { count: nbSujets } = await admin.from('sujets_evaluation').select('id', { count: 'exact', head: true }).eq('ecole_id', ec.id).eq('statut', 'validee').gte('valide_le', lundi + 'T00:00:00Z');
    if (nbSujets) lignes.push(`Évaluations à imprimer reçues : ${nbSujets}`);
    // Points encore à régler (mêmes contrôles que la « Mise en route » du tableau de bord)
    try { const a = await pointsARegler(admin, ec.id); if (a.length) lignes.push(`À régler : ${a.join(' · ')}`); } catch (_e) { /* le bilan part quand même */ }
    const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: ec.id, type: 'resume-direction', date: aujourdhui });
    if (deja) continue;
    await envoyerPush(admin, dirigeants, { title: `📊 Bilan de la semaine — ${ec.nom_ecole}`, body: lignes.join('\n').slice(0, 480), url: './index.html', tag: 'resume-direction' });
    n++;
  }
  return n;
}

// Nouvelles pré-inscriptions en ligne (schema.sql section 71) : notification
// au secrétariat et à la direction, une seule fois par demande.
// deno-lint-ignore no-explicit-any
async function notifierPreinscriptions(admin: any, aujourdhui: string): Promise<number> {
  const depuis = new Date(Date.now() - 15 * 60 * 1000).toISOString();
  const { data: nouvelles } = await admin.from('preinscriptions').select('id, ecole_id, enfant_prenom, enfant_nom, classe_souhaitee')
    .eq('statut', 'nouvelle').gte('created_at', depuis);
  let n = 0;
  for (const p of (nouvelles || []) as { id: string; ecole_id: string; enfant_prenom: string; enfant_nom: string; classe_souhaitee: string }[]) {
    const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: p.ecole_id, type: `preinsc|${p.id}`, date: aujourdhui });
    if (deja) continue;
    const { data: comptes } = await admin.from('profiles').select('id').eq('ecole_id', p.ecole_id).in('role', ['secretariat', 'direction']);
    await envoyerPush(admin, (comptes || []).map((c: { id: string }) => c.id), {
      title: '📥 Nouvelle pré-inscription', url: './index.html', tag: `preinsc-${p.id}`,
      body: `${p.enfant_prenom} ${p.enfant_nom}${p.classe_souhaitee ? ' (' + p.classe_souhaitee + ')' : ''} — à rappeler. Voir Élèves & Inscriptions.`,
    });
    n++;
  }
  return n;
}

// Rappel de l'agenda (schema.sql sections 61 et 67) : à 18h, la veille
// d'une date de l'agenda, les parents concernés sont prévenus ; ceux qui
// n'ont pas encore répondu à une autorisation reçoivent « pensez à répondre ».
// Une seule fois par événement.
const ICONES_AGENDA: Record<string, string> = { vacances: '🏖️', examen: '📝', reunion: '👪', fete: '🎉', sortie: '🚌', autre: '📌' };
// deno-lint-ignore no-explicit-any
async function rappelAgenda(admin: any, aujourdhui: string, minuteActuelle: number): Promise<number> {
  if (minuteActuelle < 18 * 60 || minuteActuelle > 18 * 60 + 30) return 0;
  const d = new Date(aujourdhui + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + 1);
  const demain = d.toISOString().slice(0, 10);
  const { data: evs } = await admin.from('evenements_agenda').select('id, ecole_id, titre, type, date_fin, classe_ids, demande_reponse').eq('date_debut', demain);
  let n = 0;
  for (const ev of (evs || []) as { id: string; ecole_id: string; titre: string; type: string; date_fin: string; classe_ids: string[] | null; demande_reponse: string | null }[]) {
    const { data: ec } = await admin.from('ecoles').select('nom_ecole, actif').eq('id', ev.ecole_id).single();
    if (!ec || ec.actif === false) continue;
    const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: ev.ecole_id, type: `agenda|${ev.id}`, date: aujourdhui });
    if (deja) continue;
    let requete = admin.from('eleves').select('id').eq('ecole_id', ev.ecole_id).eq('statut', 'Actif');
    if (ev.classe_ids && ev.classe_ids.length) requete = requete.in('classe_id', ev.classe_ids);
    const { data: eleves } = await requete;
    const ids = (eleves || []).map((e: { id: string }) => e.id);
    if (!ids.length) continue;
    const ic = ICONES_AGENDA[ev.type] || '📌';
    const fin = ev.date_fin !== demain ? ` (jusqu’au ${ev.date_fin.split('-').reverse().slice(0, 2).join('/')})` : '';
    const base = ev.type === 'vacances' ? `${ic} Demain : ${ev.titre}${fin} — pas de cours.` : `${ic} Demain : ${ev.titre}${fin}.`;
    let sansReponse: string[] = [];
    if (ev.demande_reponse) {
      const { data: reps } = await admin.from('reponses_agenda').select('eleve_id').eq('evenement_id', ev.id);
      const repondu = new Set((reps || []).map((r: { eleve_id: string }) => r.eleve_id));
      sansReponse = ids.filter((id: string) => !repondu.has(id));
    }
    const parentsRelance = await parentsDesEleves(admin, ev.ecole_id, sansReponse);
    const tous = await parentsDesEleves(admin, ev.ecole_id, ids);
    const autres = tous.filter((p) => !parentsRelance.includes(p));
    if (autres.length) await envoyerPush(admin, autres, { title: ec.nom_ecole, body: base, url: './parent.html', tag: `agenda-${ev.id}` });
    if (parentsRelance.length) await envoyerPush(admin, parentsRelance, { title: ec.nom_ecole, url: './parent.html', tag: `agenda-${ev.id}`,
      body: `${base} ✍️ Pensez à répondre dans l’application (${ev.demande_reponse === 'autorisation' ? 'autorisation parentale' : 'présence'}).` });
    n++;
  }
  return n;
}

// Points à régler (bilan du vendredi) : horaires des enseignants, élèves en double, échéancier dans le désordre.
// deno-lint-ignore no-explicit-any
async function pointsARegler(admin: any, ecoleId: string): Promise<string[]> {
  const [{ data: ens }, { data: el }, { data: ech }] = await Promise.all([
    admin.from('enseignants').select('classes_assignees, creneaux').eq('ecole_id', ecoleId).eq('statut', 'Actif'),
    admin.from('eleves').select('nom, prenom, classe_id, date_naissance').eq('ecole_id', ecoleId).eq('statut', 'Actif'),
    admin.from('echeances_scolarite').select('classe_id, label, ordre, date_echeance').eq('ecole_id', ecoleId).not('classe_id', 'is', null),
  ]);
  const sortie: string[] = [];
  const avec = ((ens || []) as { classes_assignees: string[] | null; creneaux: unknown[] | null }[]).filter((t) => (t.classes_assignees || []).length);
  const sansH = avec.filter((t) => !Array.isArray(t.creneaux) || !t.creneaux.length).length;
  if (sansH) sortie.push(`horaires ${avec.length - sansH}/${avec.length} enseignant(s)`);
  const cle = (e: { nom: string; prenom: string }) => `${e.nom || ''} ${e.prenom || ''}`.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
  const parNom = new Map<string, { classe_id: string; date_naissance: string | null }[]>();
  ((el || []) as { nom: string; prenom: string; classe_id: string; date_naissance: string | null }[]).forEach((e) => { const k = cle(e); if (!k) return; if (!parNom.has(k)) parNom.set(k, []); parNom.get(k)!.push(e); });
  let paires = 0;
  parNom.forEach((l) => { for (let i = 0; i < l.length; i++) for (let j = i + 1; j < l.length; j++) if (l[i].classe_id === l[j].classe_id || (l[i].date_naissance && l[i].date_naissance === l[j].date_naissance)) paires++; });
  if (paires) sortie.push(`${paires} élève(s) en double probable`);
  const parClasse = new Map<string, { label: string; ordre: number; date_echeance: string | null }[]>();
  ((ech || []) as { classe_id: string; label: string; ordre: number; date_echeance: string | null }[]).forEach((x) => { if (!parClasse.has(x.classe_id)) parClasse.set(x.classe_id, []); parClasse.get(x.classe_id)!.push(x); });
  const desordre = new Set<string>();
  parClasse.forEach((l) => { const t = l.slice().sort((a, b) => a.ordre - b.ordre); t.forEach((x, i) => { if (x.date_echeance && t.slice(i + 1).some((y) => y.date_echeance && y.date_echeance < x.date_echeance!)) desordre.add(x.label); }); });
  if (desordre.size) sortie.push(`échéancier à vérifier (${[...desordre].slice(0, 2).join(', ')})`);
  return sortie;
}

// Rappel d'appel personnel (schema.sql section 115). Fenêtre : 10 minutes après le début du
// créneau, puis toutes les 5 minutes (6 rappels au plus), jamais après la fin du créneau.
type Creneau = { classe: string; jour: number; debut: string; fin: string };
// deno-lint-ignore no-explicit-any
async function rappelsAppelEnseignants(admin: any, ecoleId: string, dateDuJour: string, jourIso: number, minute: number): Promise<number> {
  const { data: fiches } = await admin.from('enseignants').select('id, nom, prenom, sexe, classes_assignees, creneaux').eq('ecole_id', ecoleId).eq('statut', 'Actif');
  const aVerifier: { ens: string; classe: string; etape: number; fin: string }[] = [];
  for (const f of (fiches || []) as { id: string; nom: string; prenom: string; sexe: string; classes_assignees: string[] | null; creneaux: Creneau[] | null }[]) {
    for (const c of Array.isArray(f.creneaux) ? f.creneaux : []) {
      if (Number(c.jour) !== jourIso || !(f.classes_assignees || []).includes(c.classe)) continue;
      const depart = enMinutes(c.debut) + 10, fin = enMinutes(c.fin);
      if (minute < depart || minute > fin) continue;
      aVerifier.push({ ens: f.id, classe: c.classe, etape: Math.min(6, Math.floor((minute - depart) / 5) + 1), fin: c.fin });
    }
  }
  if (!aVerifier.length) return 0;
  const ids = [...new Set(aVerifier.map((x) => x.classe))];
  const [{ data: classes }, { data: inscrits }, { data: faits }, { data: comptes }] = await Promise.all([
    admin.from('classes').select('id, nom').in('id', ids),
    admin.from('eleves').select('classe_id').eq('ecole_id', ecoleId).eq('statut', 'Actif').in('classe_id', ids),
    admin.from('presences_eleves').select('classe_id').eq('ecole_id', ecoleId).eq('date', dateDuJour).in('classe_id', ids),
    admin.from('profiles').select('id, role, enseignant_id').eq('ecole_id', ecoleId).in('role', ['enseignant', 'direction', 'fondation']),
  ]);
  const direction = (comptes || []).filter((c: { role: string }) => c.role !== 'enseignant').map((c: { id: string }) => c.id);
  const avecEleves = new Set((inscrits || []).map((e: { classe_id: string }) => e.classe_id));
  const appelFait = new Set((faits || []).map((p: { classe_id: string }) => p.classe_id));
  const titres = ['', '📋 Pensez à l’appel', '⚠️ 2e rappel : l’appel n’est pas fait', '⚠️ 3e rappel : l’appel n’est pas fait', '🚨 4e rappel : faites l’appel', '🚨 5e rappel : la direction est informée', '⛔ Dernier rappel : faites l’appel maintenant'];
  let n = 0;
  for (const x of aVerifier) {
    if (!avecEleves.has(x.classe) || appelFait.has(x.classe)) continue;
    const destinataires = (comptes || []).filter((c: { role: string; enseignant_id: string | null }) => c.role === 'enseignant' && c.enseignant_id === x.ens).map((c: { id: string }) => c.id);
    if (!destinataires.length) continue;
    const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: ecoleId, type: `appel-ens|${x.ens}|${x.classe}|${x.etape}`, date: dateDuJour });
    if (deja) continue;
    const nom = (classes || []).find((c: { id: string }) => c.id === x.classe)?.nom || 'votre classe';
    await envoyerPush(admin, destinataires, { title: titres[x.etape], url: './enseignant.html', tag: 'rappel-appel', insistant: true,
      body: `Votre cours en ${nom} a commencé : l'appel n'est pas encore enregistré. Touchez ici pour le faire (cours jusqu'à ${lisible(x.fin)})${x.etape >= 5 ? ' — la direction est informée' : ''}.` });
    n++;
    // Au 5e rappel (30 minutes après le début du cours), la direction est prévenue : qui, quelle classe
    if (x.etape === 5 && direction.length) {
      const f = (fiches || []).find((y: { id: string }) => y.id === x.ens) as { nom: string; prenom: string; sexe: string } | undefined;
      const qui = f ? `${f.sexe === 'F' ? 'Mme' : 'M.'} ${f.prenom} ${f.nom}` : 'Un enseignant';
      await envoyerPush(admin, direction, { title: '⏰ Appel toujours pas fait', url: './index.html', tag: 'rappel-appel', insistant: true,
        body: `${qui} n'a pas enregistré l'appel en ${nom}, 30 minutes après le début du cours, malgré 5 rappels.` });
    }
  }
  return n;
}

// Rappel des devoirs (schema.sql section 64) : à 18h, la veille d'un jour
// de classe, les parents de chaque classe reçoivent la liste des devoirs
// prévus pour le lendemain. Une seule fois par classe et par jour.
// deno-lint-ignore no-explicit-any
async function rappelDevoirs(admin: any, aujourdhui: string, minuteActuelle: number): Promise<number> {
  if (minuteActuelle < 18 * 60 || minuteActuelle > 18 * 60 + 30) return 0;
  const d = new Date(aujourdhui + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + 1);
  const demain = d.toISOString().slice(0, 10);
  const { data: devoirs } = await admin.from('devoirs').select('ecole_id, classe_id, matiere, travail').eq('pour_le', demain);
  const parClasse: Record<string, { ecole: string; classe: string; lignes: string[] }> = {};
  for (const dv of (devoirs || []) as { ecole_id: string; classe_id: string; matiere: string; travail: string }[]) {
    const k = `${dv.ecole_id}|${dv.classe_id}`;
    (parClasse[k] ||= { ecole: dv.ecole_id, classe: dv.classe_id, lignes: [] }).lignes.push(dv.matiere ? `${dv.matiere} : ${dv.travail}` : dv.travail);
  }
  let n = 0;
  for (const g of Object.values(parClasse)) {
    const { data: ec } = await admin.from('ecoles').select('nom_ecole, actif').eq('id', g.ecole).single();
    if (!ec || ec.actif === false) continue;
    const { error: deja } = await admin.from('rappels_envoyes').insert({ ecole_id: g.ecole, type: `devoirs|${g.classe}`, date: aujourdhui });
    if (deja) continue;
    const [{ data: classe }, { data: eleves }] = await Promise.all([
      admin.from('classes').select('nom').eq('id', g.classe).single(),
      admin.from('eleves').select('id').eq('ecole_id', g.ecole).eq('classe_id', g.classe).eq('statut', 'Actif'),
    ]);
    const parents = await parentsDesEleves(admin, g.ecole, (eleves || []).map((e: { id: string }) => e.id));
    if (!parents.length) continue;
    await envoyerPush(admin, parents, {
      title: `📒 Devoirs pour demain — ${classe?.nom || ''}`.trim(),
      body: g.lignes.join(' · ').slice(0, 300), url: './parent.html', tag: `devoirs-${g.classe}`,
    });
    n++;
  }
  return n;
}

// Bilan des tâches du personnel (schema.sql section 137) : à l'heure choisie par la direction
// (18h30 par défaut), jours de classe seulement. Chaque personne reçoit ses tâches non faites,
// avec la preuve tirée de l'application ; la direction reçoit le résumé. Aucune retenue d'argent.
// Rattrapage pendant 2 heures ; jamais deux fois (une ligne par personne et par jour en base).
const LIB_PERIODE: Record<string, string> = { jour: '', semaine: ' (semaine)', mois: ' (mois)', trimestre: ' (trimestre)' };
// deno-lint-ignore no-explicit-any
async function bilanTaches(admin: any, ecoleId: string, nomEcole: string, aujourdhui: string, minuteActuelle: number): Promise<number> {
  const { data: reg } = await admin.from('reglages_taches').select('actif, heure_bilan').eq('ecole_id', ecoleId).maybeSingle();
  if (!reg || !reg.actif) return 0;
  const heure = enMinutes(String(reg.heure_bilan || '18:30').slice(0, 5));
  if (minuteActuelle < heure || minuteActuelle > heure + 120) return 0;
  const { data: bilans, error } = await admin.rpc('generer_bilans_taches', { p_ecole: ecoleId, p_date: aujourdhui });
  if (error) throw error;
  const lignes = (bilans || []) as { user_id: string; nom: string; role: string; total: number; faites: number; manquees: { libelle: string; periode: string; preuve: string }[] }[];
  let n = 0;
  for (const b of lignes) {
    if (!b.total) continue;
    const url = b.role === 'enseignant' ? './enseignant.html' : b.role === 'portier' ? './portier.html' : './index.html';
    const manq = b.manquees || [];
    await envoyerPush(admin, [b.user_id], manq.length
      ? { title: `⚠️ ${manq.length} tâche${manq.length > 1 ? 's' : ''} non faite${manq.length > 1 ? 's' : ''} aujourd’hui`, url, tag: 'bilan-taches', insistant: true,
          body: manq.map((m) => `• ${m.libelle}${LIB_PERIODE[m.periode] || ''} — ${m.preuve}`).join('\n').slice(0, 480) + '\nDétails : Mes tâches.' }
      : { title: `✅ Toutes vos tâches sont faites — ${nomEcole}`, url, tag: 'bilan-taches',
          body: `Bravo ! ${b.total} tâche${b.total > 1 ? 's' : ''} sur ${b.total} faite${b.total > 1 ? 's' : ''} aujourd’hui. Merci pour votre travail.` });
    n++;
  }
  const concernes = lignes.filter((b) => b.total > 0);
  if (concernes.length) {
    const { data: dir } = await admin.from('profiles').select('id').eq('ecole_id', ecoleId).in('role', ['direction', 'fondation']);
    const enRetard = concernes.filter((b) => (b.manquees || []).length).sort((a, b) => b.manquees.length - a.manquees.length);
    const corps = enRetard.length
      ? `${concernes.length - enRetard.length} personne(s) à jour, ${enRetard.length} avec des tâches non faites : ` + enRetard.slice(0, 8).map((b) => `${b.nom || 'sans nom'} (${b.manquees.length})`).join(', ') + (enRetard.length > 8 ? '…' : '') + '. Détails : Tâches du personnel.'
      : `Tout le monde a fait ses tâches aujourd’hui (${concernes.length} personne(s)).`;
    if ((dir || []).length) await envoyerPush(admin, (dir || []).map((d: { id: string }) => d.id), { title: `📋 Tâches du personnel — ${nomEcole}`, body: corps, url: './index.html', tag: 'bilan-taches-direction' });
    n++;
  }
  return n;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS_HEADERS });
  { const refus = tropVolumineux(req, 200000); if (refus) return refus; }

  try {
    const secretAttendu = Deno.env.get('CRON_SECRET');
    if (!secretAttendu || req.headers.get('x-cron-secret') !== secretAttendu) {
      return new Response(JSON.stringify({ ok: false, error: 'Non autorisé' }), {
        status: 401, headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
      });
    }

    const supabaseAdmin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const maintenant = new Date();
    const dateDuJour = maintenant.toISOString().slice(0, 10);
    const minuteActuelle = maintenant.getUTCHours() * 60 + maintenant.getUTCMinutes();
    const jourIso = ((maintenant.getUTCDay() + 6) % 7) + 1; // lundi = 1 … dimanche = 7

    const { data: horaires, error: errHoraires } = await supabaseAdmin
      .from('horaires_annonces')
      .select('*, ecoles!inner(id, actif, nom_ecole)')
      .eq('actif', true)
      .eq('ecoles.actif', true);
    if (errHoraires) throw errHoraires;

    let nbEnvoyees = 0;
    const erreurs: string[] = [];

    for (const h of (horaires || []) as Record<string, any>[]) {
      if (!(h.jours_cours || [1, 2, 3, 4, 5]).includes(jourIso)) continue;          // pas de classe aujourd'hui
      if (h.suspendu_jusquau && h.suspendu_jusquau >= dateDuJour) continue;         // vacances
      // Vacances inscrites à l'agenda de l'école (toute l'école) : pas d'annonces ni de rappel
      const { data: vacances } = await supabaseAdmin.from('evenements_agenda').select('id').eq('ecole_id', h.ecole_id)
        .eq('type', 'vacances').is('classe_ids', null).lte('date_debut', dateDuJour).gte('date_fin', dateDuJour).limit(1);
      if (vacances && vacances.length) continue;
      const avance = Number.isFinite(h.avance_minutes) ? h.avance_minutes : 15;
      const dans = avance > 0 ? `dans ${avance} minutes` : 'maintenant';

      // Élèves actifs par cycle (pour les notifications push) et inscrits au renforcement
      const { data: elevesActifs } = await supabaseAdmin
        .from('eleves').select('id, renforcement, classes!inner(cycle)')
        .eq('ecole_id', h.ecole_id).eq('statut', 'Actif');
      const parCycle: Record<Cycle, string[]> = { primaire: [], maternelle: [] };
      const renforcement: Record<Cycle, string[]> = { primaire: [], maternelle: [] };
      for (const e of (elevesActifs || []) as any[]) {
        for (const c of ['primaire', 'maternelle'] as Cycle[]) {
          if (!CYCLES_CLASSES[c].includes(e.classes?.cycle)) continue;
          parCycle[c].push(e.id);
          if (e.renforcement) renforcement[c].push(e.id);
        }
      }
      const nomEcole = (h.ecoles as any)?.nom_ecole || 'EcoMaZ';

      for (const cycle of ['primaire', 'maternelle'] as Cycle[]) {
        const heure = (champ: string) => String(h[`${champ}_${cycle}`] || '').slice(0, 5);
        const fin = heure('apresmidi_fin');
        const finRenf = String(h.renforcement_fin || '').slice(0, 5);
        // Jours sans renforcement : personne n'est retenu, tout le monde reçoit la fin des cours
        const renfAujourdhui = (h.jours_renforcement || [1, 2, 3, 4, 5]).includes(jourIso);
        const retenus = renfAujourdhui ? renforcement[cycle] : [];

        const annonces: { fonction: string; moment: string; contenu: string; eleve_ids?: string[]; eleve_ids_exclus?: string[] }[] = [
          { fonction: 'matin_debut', moment: heure('matin_debut'),
            contenu: `🔔 Les cours du matin commencent ${dans} (à ${lisible(heure('matin_debut'))}) pour ${LIBELLE[cycle]}.` },
          { fonction: 'pause_matin', moment: heure('pause_matin'),
            contenu: `☕ La pause de ${lisible(heure('pause_matin'))} commence ${dans} pour ${LIBELLE[cycle]}.` },
          { fonction: 'midi_pause', moment: heure('midi_pause'),
            contenu: `🍽️ La pause de midi commence ${dans} (à ${lisible(heure('midi_pause'))}) pour ${LIBELLE[cycle]}.` },
          { fonction: 'apresmidi_debut', moment: heure('apresmidi_debut'),
            contenu: `📚 Les cours de l'après-midi commencent ${dans} (à ${lisible(heure('apresmidi_debut'))}) pour ${LIBELLE[cycle]}.` },
          { fonction: 'apresmidi_fin', moment: fin,
            contenu: `🏁 Les cours se terminent ${dans} (à ${lisible(fin)}) pour ${LIBELLE[cycle]} : vous pouvez venir chercher votre enfant.`,
            eleve_ids_exclus: retenus.length ? retenus : undefined },
        ];
        if (retenus.length && finRenf) {
          annonces.push(
            { fonction: 'renforcement_debut', moment: fin, eleve_ids: retenus,
              contenu: `📘 Les cours habituels se terminent ${dans} (à ${lisible(fin)}), mais votre enfant est retenu pour le cours de renforcement, de ${lisible(fin)} à ${lisible(finRenf)}.` },
            { fonction: 'renforcement_fin', moment: finRenf, eleve_ids: retenus,
              contenu: `🏁 Le cours de renforcement se termine ${dans} (à ${lisible(finRenf)}) : vous pouvez venir chercher votre enfant.` },
          );
        }

        for (const a of annonces) {
          if (!/^\d{2}:\d{2}$/.test(a.moment)) continue;
          const momentMin = enMinutes(a.moment);
          // Fenêtre d'envoi : de (moment - avance) jusqu'au moment lui-même (rattrapage)
          if (minuteActuelle < momentMin - avance || minuteActuelle > momentMin) continue;
          const { error: errInsert } = await supabaseAdmin.from('annonces_horaires_envoyees').insert({
            ecole_id: h.ecole_id, fonction: a.fonction, cycle, date: dateDuJour, contenu: a.contenu,
            eleve_ids: a.eleve_ids ?? null, eleve_ids_exclus: a.eleve_ids_exclus ?? null,
          });
          if (errInsert) {
            if (!String(errInsert.message || '').toLowerCase().includes('duplicate')) {
              erreurs.push(`${h.ecole_id}/${a.fonction}/${cycle}: ${errInsert.message}`);
            }
            continue;
          }
          nbEnvoyees++;
          // Notification push sur le téléphone des parents concernés (même application fermée)
          try {
            const exclus = new Set(a.eleve_ids_exclus || []);
            const cibles = (a.eleve_ids || parCycle[cycle]).filter((id) => !exclus.has(id));
            const parents = await parentsDesEleves(supabaseAdmin, h.ecole_id, cibles);
            await envoyerPush(supabaseAdmin, parents, { title: nomEcole, body: a.contenu, url: './parent.html', tag: `${a.fonction}-${cycle}` });
          } catch (e) { erreurs.push(`push ${a.fonction}/${cycle}: ${(e as Error).message}`); }
        }
      }

      // Rappel « appel non fait » (schema.sql section 57) : jusqu'à 3 fois par jour (heure du rappel,
      // +10 min, +20 min), dans la demi-heure qui suit, tant que l'appel n'est pas fait.
      const rappel = String(h.rappel_appel || '').slice(0, 5);
      if (/^\d{2}:\d{2}$/.test(rappel) && minuteActuelle >= enMinutes(rappel) && minuteActuelle <= enMinutes(rappel) + 30) {
        try {
          const { data: classes } = await supabaseAdmin.from('classes').select('id, nom').eq('ecole_id', h.ecole_id);
          const { data: inscrits } = await supabaseAdmin.from('eleves').select('classe_id').eq('ecole_id', h.ecole_id).eq('statut', 'Actif');
          const { data: faits } = await supabaseAdmin.from('presences_eleves').select('classe_id').eq('ecole_id', h.ecole_id).eq('date', dateDuJour);
          const avecEleves = new Set((inscrits || []).map((e: { classe_id: string }) => e.classe_id));
          const appelFait = new Set((faits || []).map((p: { classe_id: string }) => p.classe_id));
          const manquantes = (classes || []).filter((c: { id: string }) => avecEleves.has(c.id) && !appelFait.has(c.id));
          // Rappel insistant toutes les 5 minutes (6 fois) tant que l'appel n'est pas fait ;
          // direction prévenue à l'heure du rappel puis à +20 min (classes encore sans appel).
          const ecart = minuteActuelle - enMinutes(rappel);
          const etape = Math.min(6, Math.floor(ecart / 5) + 1); // 1 à 6 : un rappel toutes les 5 minutes
          if (manquantes.length) {
            const { error: dejaEnvoye } = await supabaseAdmin.from('rappels_envoyes')
              .insert({ ecole_id: h.ecole_id, type: etape === 1 ? 'appel' : `appel-${etape}`, date: dateDuJour, details: { classes: manquantes.map((c: { nom: string }) => c.nom) } });
            if (!dejaEnvoye) {
              const noms = manquantes.map((c: { nom: string }) => c.nom);
              const liste = `${noms.slice(0, 6).join(', ')}${noms.length > 6 ? '…' : ''}`;
              const { data: comptes } = await supabaseAdmin.from('profiles').select('id, role, enseignant_id').eq('ecole_id', h.ecole_id)
                .in('role', ['secretariat', 'direction', 'fondation']);
              const admins = (comptes || []).map((c: { id: string }) => c.id);
              if (etape === 1) await envoyerPush(supabaseAdmin, admins, {
                title: '📋 Appel non fait', url: './index.html', tag: 'rappel-appel',
                body: `À ${lisible(rappel)}, l'appel n'est pas enregistré pour ${noms.length} classe(s) : ${liste}.`,
              });
              if (etape === 5) await envoyerPush(supabaseAdmin, admins, {
                title: '⏰ Appel toujours pas fait', url: './index.html', tag: 'rappel-appel', insistant: true,
                body: `20 minutes après le rappel, toujours pas d'appel pour ${noms.length} classe(s) : ${liste}.`,
              });
            }
          }
        } catch (e) { erreurs.push(`rappel appel: ${(e as Error).message}`); }
      }

      // Rappel d'appel de CHAQUE ENSEIGNANT (schema.sql section 115) : seulement pendant les créneaux
      // de cours qu'il a déclarés (classe + jour + heures). Sans horaire déclaré : aucun rappel.
      if (jourIso <= 6) {
        try { nbEnvoyees += await rappelsAppelEnseignants(supabaseAdmin, h.ecole_id, dateDuJour, jourIso, minuteActuelle); }
        catch (e) { erreurs.push(`rappel appel enseignants: ${(e as Error).message}`); }
      }

      // Bilan du soir des tâches du personnel (schema.sql section 137)
      try { nbEnvoyees += await bilanTaches(supabaseAdmin, h.ecole_id, h.ecoles?.nom_ecole || 'Votre école', dateDuJour, minuteActuelle); }
      catch (e) { erreurs.push(`bilan taches: ${(e as Error).message}`); }
    }

    // Relances de scolarité (schema.sql section 58) — en semaine, une fois par jour
    if (jourIso <= 5) {
      try { nbEnvoyees += await relancesScolarite(supabaseAdmin, dateDuJour, minuteActuelle); }
      catch (e) { erreurs.push(`relances: ${(e as Error).message}`); }
    }

    // Pré-inscriptions en ligne — à chaque passage
    try { nbEnvoyees += await notifierPreinscriptions(supabaseAdmin, dateDuJour); }
    catch (e) { erreurs.push(`preinscriptions: ${(e as Error).message}`); }

    // Vœux d'anniversaire — tous les jours à 8h
    try { nbEnvoyees += await voeuxAnniversaire(supabaseAdmin, dateDuJour, minuteActuelle); }
    catch (e) { erreurs.push(`anniversaires: ${(e as Error).message}`); }

    // Résumé de la semaine — le vendredi
    if (jourIso === 5) {
      try { nbEnvoyees += await resumeHebdo(supabaseAdmin, dateDuJour, minuteActuelle); }
      catch (e) { erreurs.push(`resume: ${(e as Error).message}`); }
      try { nbEnvoyees += await resumeDirection(supabaseAdmin, dateDuJour, minuteActuelle); }
      catch (e) { erreurs.push(`resume direction: ${(e as Error).message}`); }
    }

    // Rappel de l'agenda — la veille, tous les jours à 18h
    try { nbEnvoyees += await rappelAgenda(supabaseAdmin, dateDuJour, minuteActuelle); }
    catch (e) { erreurs.push(`agenda: ${(e as Error).message}`); }

    // Rappel des devoirs du lendemain — dimanche à jeudi soir
    if (jourIso === 7 || jourIso <= 4) {
      try { nbEnvoyees += await rappelDevoirs(supabaseAdmin, dateDuJour, minuteActuelle); }
      catch (e) { erreurs.push(`devoirs: ${(e as Error).message}`); }
    }

    return new Response(JSON.stringify({ ok: true, nbEnvoyees, erreurs }), {
      headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: messagePublic(e) }), {
      status: 400, headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
    });
  }
});
