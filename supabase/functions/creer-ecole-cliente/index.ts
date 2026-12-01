// =====================================================================
// EcoMaZ — Fonction Edge : création d'une école cliente (Console Développeur)
// =====================================================================
// À déployer via Supabase Dashboard → Edge Functions → "Deploy a new
// function" (copier-coller ce code, nommer la fonction "creer-ecole-cliente").
//
// Aucun secret à configurer manuellement : SUPABASE_URL, SUPABASE_ANON_KEY
// et SUPABASE_SERVICE_ROLE_KEY sont fournis automatiquement par Supabase à
// chaque fonction Edge.
//
// Sécurité : seul un compte dont le profil a le rôle "developpeur" peut
// utiliser cette fonction (vérifié ci-dessous avec le jeton de l'appelant,
// AVANT toute opération avec la clé service_role). C'est la SEULE voie qui
// crée une école — il n'existe aucune policy RLS d'insertion sur "ecoles"
// ou "profiles" pour les autres rôles, donc aucun autre compte ne peut en
// créer une, même en contournant l'interface.
// =====================================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.119.0';
import { ORIGINE_APPLI, ENTETES_SECURITE, messagePublic, limiter, tropVolumineux } from '../_shared/securite.ts';

const CORS_HEADERS = {
  ...ENTETES_SECURITE,
  'Access-Control-Allow-Origin': ORIGINE_APPLI,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS_HEADERS });
  { const refus = tropVolumineux(req, 200000); if (refus) return refus; }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) throw new Error('Non authentifié');

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

    // 1) Vérifie l'identité de l'appelant avec SON PROPRE jeton — aucun
    // privilège élevé à ce stade.
    const supabaseCaller = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user } } = await supabaseCaller.auth.getUser();
    if (!user) throw new Error('Non authentifié');

    const { data: profil } = await supabaseCaller
      .from('profiles').select('role, nom_complet').eq('id', user.id).single();
    if (!profil || profil.role !== 'developpeur') {
      throw new Error("Réservé au rôle développeur");
    }

    const corps = await req.json();
    // 01/12/2026 — Console « tour de contrôle » : ajouter un compte (direction, fondation,
    // secrétariat) à une école qui existe déjà. Mêmes garanties que la création d'école.
    if (corps && corps.mode === 'ajouter_compte') {
      const { ecoleId, nom, email, motDePasse, role } = corps;
      if (!ecoleId || !nom || !email || !motDePasse) throw new Error('Paramètres manquants (école, nom, email, mot de passe)');
      if (!['direction', 'fondation', 'secretariat'].includes(role)) throw new Error('Rôle non autorisé');
      if (String(motDePasse).length < 8) throw new Error('Le mot de passe doit contenir au moins 8 caractères');
      const admin = createClient(supabaseUrl, serviceKey);
      const { data: ec } = await admin.from('ecoles').select('id, nom_ecole').eq('id', ecoleId).maybeSingle();
      if (!ec) throw new Error('École introuvable');
      const { data: cree, error: errCree } = await admin.auth.admin.createUser({ email: String(email).trim().toLowerCase(), password: motDePasse, email_confirm: true });
      if (errCree) throw errCree;
      const { error: errP } = await admin.from('profiles').insert({ id: cree.user.id, ecole_id: ecoleId, role, nom_complet: String(nom).trim() });
      if (errP) { await admin.auth.admin.deleteUser(cree.user.id); throw errP; }
      await admin.from('journal_console_dev').insert({ action: 'ajout_compte_ecole', ecole_id: ecoleId, ecole_nom: ec.nom_ecole,
        details: { email: String(email).trim().toLowerCase(), nom, role }, auteur_id: user.id, auteur_nom: profil.nom_complet || '' });
      return new Response(JSON.stringify({ ok: true }), { headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' } });
    }
    const { nomEcole, adresse, telephone, directeurNom, directeurEmail, directeurMotDePasse } = corps;
    if (!nomEcole || !directeurNom || !directeurEmail || !directeurMotDePasse) {
      throw new Error('Paramètres manquants (nom école, nom/email/mot de passe du directeur)');
    }
    if (directeurMotDePasse.length < 8) {
      throw new Error('Le mot de passe doit contenir au moins 8 caractères');
    }

    // 2) À partir d'ici seulement : clé service_role, jamais transmise au
    // navigateur, utilisée uniquement dans ce code serveur.
    const supabaseAdmin = createClient(supabaseUrl, serviceKey);

    const { data: ecole, error: errEcole } = await supabaseAdmin
      .from('ecoles')
      .insert({ nom_ecole: nomEcole, adresse: adresse || '', telephone: telephone || '' })
      .select()
      .single();
    if (errEcole) throw errEcole;

    const { data: authUser, error: errAuth } = await supabaseAdmin.auth.admin.createUser({
      email: directeurEmail,
      password: directeurMotDePasse,
      email_confirm: true,
    });
    if (errAuth) {
      // Annule la création de l'école si le compte n'a pas pu être créé,
      // pour ne jamais laisser une école "orpheline" sans accès.
      await supabaseAdmin.from('ecoles').delete().eq('id', ecole.id);
      throw errAuth;
    }

    const { error: errProfil } = await supabaseAdmin.from('profiles').insert({
      id: authUser.user.id,
      ecole_id: ecole.id,
      role: 'direction',
      nom_complet: directeurNom,
    });
    if (errProfil) {
      await supabaseAdmin.auth.admin.deleteUser(authUser.user.id);
      await supabaseAdmin.from('ecoles').delete().eq('id', ecole.id);
      throw errProfil;
    }

    await supabaseAdmin.from('journal_console_dev').insert({
      action: 'creation_ecole',
      ecole_id: ecole.id,
      ecole_nom: nomEcole,
      details: { directeurEmail, directeurNom },
      auteur_id: user.id,
      auteur_nom: profil.nom_complet || '',
    });

    return new Response(JSON.stringify({ ok: true, ecoleId: ecole.id }), {
      headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: messagePublic(e) }), {
      status: 400,
      headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
    });
  }
});
