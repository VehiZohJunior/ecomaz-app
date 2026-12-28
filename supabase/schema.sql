-- =====================================================================
-- ECOLEMANAGER — SCHÉMA MULTI-ÉCOLES (SUPABASE / POSTGRESQL)
-- =====================================================================
-- À exécuter une seule fois dans : Supabase → SQL Editor → New query
-- Ce script crée toutes les tables, active la sécurité au niveau des
-- lignes (RLS) et isole totalement les données de chaque école cliente.
-- =====================================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------
-- 1. ÉCOLES (tenants) & PROFILS UTILISATEURS
-- ---------------------------------------------------------------------
create table ecoles (
  id uuid primary key default gen_random_uuid(),
  nom_ecole text not null default 'Nouvelle École',
  adresse text default '',
  telephone text default '',
  annee_scolaire text default '2025-2026',
  directeur_nom text default '',
  fondateur_nom text default '',
  logo_url text default '',
  loyer_mensuel numeric default 0,
  created_at timestamptz default now()
);

create type role_utilisateur as enum ('enseignant','secretariat','direction','fondation');

-- Un profil = un compte Supabase Auth rattaché à UNE école avec UN rôle.
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  role role_utilisateur not null,
  nom_complet text default '',
  created_at timestamptz default now()
);

-- ---------------------------------------------------------------------
-- 2. FONCTIONS UTILITAIRES (pour les règles de sécurité ci-dessous)
-- ---------------------------------------------------------------------
-- IMPORTANT : "security definer" est indispensable ici. Ces fonctions lisent
-- la table "profiles", qui est elle-même protégée par RLS (voir plus bas).
-- Sans "security definer", chaque lecture de profiles redéclencherait sa
-- propre policy RLS (laquelle rappelle ces fonctions) → récursion infinie.
-- "security definer" fait tourner la fonction avec les droits de son
-- propriétaire (qui contourne RLS), donc pas de boucle. "set search_path"
-- est une bonne pratique de sécurité standard pour ce type de fonction.
create or replace function mon_ecole_id() returns uuid
language sql stable security definer set search_path = public as
$$ select ecole_id from profiles where id = auth.uid() $$;

create or replace function mon_role() returns role_utilisateur
language sql stable security definer set search_path = public as
$$ select role from profiles where id = auth.uid() $$;

-- Personnel "administratif" = peut gérer élèves/enseignants/comptabilité
create or replace function est_perso_admin() returns boolean
language sql stable security definer set search_path = public as
$$ select mon_role() in ('secretariat','direction','fondation') $$;

-- Direction/Fondation uniquement = accès complet + paramètres
create or replace function est_admin() returns boolean
language sql stable security definer set search_path = public as
$$ select mon_role() in ('direction','fondation') $$;

-- ---------------------------------------------------------------------
-- 3. STRUCTURE PÉDAGOGIQUE
-- ---------------------------------------------------------------------
create table classes (
  id text primary key,
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  nom text not null,
  cycle text not null,
  titulaire_id uuid,
  frais_scolarite numeric default 0
);

create table enseignants (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  matricule text, nom text not null, prenom text not null, sexe text,
  telephone text, email text,
  classes_assignees text[] default '{}', matieres text[] default '{}',
  date_embauche date, statut text default 'Actif', salaire_mensuel numeric default 0
);
alter table classes add constraint fk_titulaire foreign key (titulaire_id) references enseignants(id) on delete set null;

create table eleves (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  matricule text, nom text not null, prenom text not null, sexe text,
  date_naissance date, classe_id text references classes(id),
  parent_nom text, parent_tel text, parent_adresse text,
  date_inscription date, statut text default 'Actif'
);

create table notes (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid references eleves(id) on delete cascade,
  matiere text not null, note numeric, note_sur numeric default 20,
  trimestre text, type text, date date
);

create table presences_eleves (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  date date not null, classe_id text references classes(id),
  eleve_id uuid references eleves(id) on delete cascade,
  statut text not null, motif text
);

create table presences_enseignants (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  date date not null, enseignant_id uuid references enseignants(id) on delete cascade,
  statut text not null, motif text
);

create table emploi_temps (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  classe_id text references classes(id),
  jour text not null, slot_index int not null,
  matiere text, enseignant_id uuid references enseignants(id)
);

create table programmes (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  enseignant_id uuid references enseignants(id), classe_id text references classes(id),
  matiere text, trimestre text, contenu text, progression int default 0, date_maj date
);

create table bulletins_commentaires (
  eleve_id uuid references eleves(id) on delete cascade,
  trimestre text,
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  commentaire text,
  primary key (eleve_id, trimestre)
);

-- ---------------------------------------------------------------------
-- 4. COMPTABILITÉ
-- ---------------------------------------------------------------------
create table paiements_scolarite (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid references eleves(id) on delete cascade,
  montant numeric not null, tranche text, date date, mode_paiement text
);

create table activites (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  nom text not null, montant_cotisation numeric, periode text
);

create table inscriptions_activites (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid references eleves(id) on delete cascade,
  activite_id uuid references activites(id) on delete cascade,
  date_inscription date
);

create table paiements_cotisations (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid references eleves(id) on delete cascade,
  activite_id uuid references activites(id) on delete cascade,
  montant numeric, date date, mode_paiement text
);

create table gadgets (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  nom text not null, prix_unitaire numeric, stock int default 0
);

create table ventes_gadgets (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  gadget_id uuid references gadgets(id), eleve_id uuid references eleves(id),
  quantite int, montant_total numeric, date date, mode_paiement text
);

create table personnel_autre (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  nom text not null, prenom text not null, sexe text,
  poste text, telephone text, salaire_mensuel numeric,
  date_embauche date, statut text default 'Actif'
);

create table paiements_salaires (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  personnel_id uuid not null, personnel_type text not null,
  mois text not null, montant numeric, date_paiement date, mode_paiement text
);

create table depenses (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  categorie text not null, libelle text, montant numeric, date date, mode_paiement text
);

-- ---------------------------------------------------------------------
-- 5. MESSAGERIE (notifications d'absence/retard)
-- ---------------------------------------------------------------------
create table messages (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  date date, heure text,
  destinataire_nom text, destinataire_role text, destinataire_tel text,
  canal text default 'SMS', type text, contenu text,
  eleve_id uuid references eleves(id), enseignant_id uuid references enseignants(id),
  statut text default 'Envoyé'
);

-- ---------------------------------------------------------------------
-- 6. ACTIVATION DE LA SÉCURITÉ AU NIVEAU DES LIGNES (RLS)
--    → Sans policy, une table RLS activée est INACCESSIBLE par défaut.
-- ---------------------------------------------------------------------
alter table ecoles enable row level security;
alter table profiles enable row level security;
alter table classes enable row level security;
alter table enseignants enable row level security;
alter table eleves enable row level security;
alter table notes enable row level security;
alter table presences_eleves enable row level security;
alter table presences_enseignants enable row level security;
alter table emploi_temps enable row level security;
alter table programmes enable row level security;
alter table bulletins_commentaires enable row level security;
alter table paiements_scolarite enable row level security;
alter table activites enable row level security;
alter table inscriptions_activites enable row level security;
alter table paiements_cotisations enable row level security;
alter table gadgets enable row level security;
alter table ventes_gadgets enable row level security;
alter table personnel_autre enable row level security;
alter table paiements_salaires enable row level security;
alter table depenses enable row level security;
alter table messages enable row level security;

-- ---------------------------------------------------------------------
-- 7. RÈGLES D'ACCÈS (policies) — reflètent les 4 interfaces de l'appli
-- ---------------------------------------------------------------------

-- École & profils
create policy "lecture ecole" on ecoles for select using (id = mon_ecole_id());
create policy "modif ecole par admin" on ecoles for update using (id = mon_ecole_id() and est_admin());
create policy "lecture profils" on profiles for select using (ecole_id = mon_ecole_id());
create policy "gestion profils par admin" on profiles for all using (ecole_id = mon_ecole_id() and est_admin());

-- Pédagogie : lecture ET écriture pour TOUT le personnel de l'école (y compris enseignant)
create policy "acces notes" on notes for all using (ecole_id = mon_ecole_id());
create policy "acces presences_eleves" on presences_eleves for all using (ecole_id = mon_ecole_id());
create policy "acces programmes" on programmes for all using (ecole_id = mon_ecole_id());
create policy "acces bulletins" on bulletins_commentaires for all using (ecole_id = mon_ecole_id());

-- Emploi du temps : lecture pour tous, écriture réservée au personnel admin
create policy "lecture emploi_temps" on emploi_temps for select using (ecole_id = mon_ecole_id());
create policy "ecriture emploi_temps" on emploi_temps for insert with check (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "maj emploi_temps" on emploi_temps for update using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "suppr emploi_temps" on emploi_temps for delete using (ecole_id = mon_ecole_id() and est_perso_admin());

-- Élèves : lecture pour tous (nécessaire pour saisir les notes), écriture réservée au personnel admin
create policy "lecture eleves" on eleves for select using (ecole_id = mon_ecole_id());
create policy "ecriture eleves" on eleves for insert with check (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "maj eleves" on eleves for update using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "suppr eleves" on eleves for delete using (ecole_id = mon_ecole_id() and est_perso_admin());

-- Classes, enseignants, présences enseignants : réservés au personnel admin
create policy "acces classes" on classes for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "lecture classes tous" on classes for select using (ecole_id = mon_ecole_id());
create policy "acces enseignants" on enseignants for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "lecture enseignants tous" on enseignants for select using (ecole_id = mon_ecole_id());
create policy "acces presences_enseignants" on presences_enseignants for all using (ecole_id = mon_ecole_id() and est_perso_admin());

-- Comptabilité : réservée au personnel admin
-- (le masquage des totaux pour le Secrétariat reste géré côté interface, comme aujourd'hui)
create policy "acces paiements_scolarite" on paiements_scolarite for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces activites" on activites for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces inscriptions_activites" on inscriptions_activites for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces paiements_cotisations" on paiements_cotisations for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces gadgets" on gadgets for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces ventes_gadgets" on ventes_gadgets for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces personnel_autre" on personnel_autre for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces paiements_salaires" on paiements_salaires for all using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "acces depenses" on depenses for all using (ecole_id = mon_ecole_id() and est_perso_admin());

-- Messagerie : consultation réservée au personnel admin,
-- mais un enseignant doit pouvoir DÉCLENCHER un message d'absence
create policy "lecture messages" on messages for select using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "creation messages" on messages for insert with check (ecole_id = mon_ecole_id());

-- =====================================================================
-- FIN DU SCRIPT — la base est prête, isolée par école, et sécurisée.
-- =====================================================================

-- =====================================================================
-- 8. ONBOARDING D'UNE NOUVELLE ÉCOLE CLIENTE (à faire pour chaque client)
-- =====================================================================
-- Ce logiciel est vendu par abonnement école par école, pas en libre-
-- service : il n'y a volontairement PAS de page d'inscription publique
-- (ça éviterait des créations de comptes non désirées). L'onboarding
-- d'une nouvelle école se fait donc en 3 étapes, à la main, à chaque
-- nouvelle vente :
--
-- 1) Créer l'école :
--    insert into ecoles (nom_ecole) values ('Success Kids') returning id;
--    → note le uuid retourné, il servira ci-dessous.
--
-- 2) Créer un compte pour chaque membre du personnel :
--    Dashboard Supabase → Authentication → Add user (email + mot de passe).
--    → note le uuid de chaque utilisateur créé.
--
-- 3) Rattacher chaque compte à l'école avec son rôle :
--    insert into profiles (id, ecole_id, role, nom_complet) values
--    ('<uuid-utilisateur>', '<uuid-ecole>', 'direction', 'Kouassi Jean-Baptiste');
--
-- (Cette étape utilise la clé service_role dans le SQL Editor, qui
-- contourne volontairement RLS pour cette opération d'administration —
-- jamais cette clé ne doit être utilisée ailleurs que dans le SQL Editor
-- ou un script serveur de confiance.)
-- =====================================================================

-- =====================================================================
-- 9. CORRECTIF — messages ne doit pas bloquer la suppression d'un élève
--    ou d'un enseignant (détecté lors des tests, 19/08/2026)
-- =====================================================================
-- À exécuter UNE FOIS dans le SQL Editor si ce n'est pas déjà fait.
-- Sans ce correctif, supprimer un élève (ou un enseignant) qui a reçu
-- au moins une notification d'absence échoue avec une erreur de
-- contrainte de clé étrangère. On choisit de CONSERVER l'historique des
-- messages (utile en cas de litige/audit) plutôt que de les supprimer :
-- la référence est juste mise à NULL si l'élève/enseignant est supprimé.

alter table messages drop constraint if exists messages_eleve_id_fkey;
alter table messages add constraint messages_eleve_id_fkey
  foreign key (eleve_id) references eleves(id) on delete set null;

alter table messages drop constraint if exists messages_enseignant_id_fkey;
alter table messages add constraint messages_enseignant_id_fkey
  foreign key (enseignant_id) references enseignants(id) on delete set null;

-- =====================================================================
-- 10. CORRECTIF — aucune policy de suppression n'existait sur "messages"
--     (détecté lors des tests, 19/08/2026). Sans elle, personne — pas
--     même Direction/Fondation — ne peut supprimer un message, même
--     pour corriger une erreur.
-- =====================================================================
create policy "suppression messages" on messages for delete
  using (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 11. NIVEAUX SCOLAIRES CONFIGURABLES (Préscolaire → Lycée)
-- =====================================================================
-- Permet à chaque école cliente de choisir les niveaux qu'elle couvre.
alter table ecoles add column if not exists niveaux text[] default '{prescolaire,primaire}';

-- =====================================================================
-- 12. MODULE POINTAGE — badges QR enseignants + horodatage arrivée/départ
-- =====================================================================
-- Chaque enseignant reçoit un jeton QR unique et permanent (imprimé sur
-- papier). Le scan au bureau du secrétariat horodate son arrivée/départ
-- et calcule automatiquement le retard par rapport à l'heure attendue.

alter table enseignants add column if not exists qr_token uuid default gen_random_uuid();
update enseignants set qr_token = gen_random_uuid() where qr_token is null;
create unique index if not exists enseignants_qr_token_idx on enseignants(qr_token);

alter table presences_enseignants add column if not exists heure_arrivee time;
alter table presences_enseignants add column if not exists heure_depart time;
alter table presences_enseignants add column if not exists methode text default 'Manuel';
alter table presences_enseignants add column if not exists minutes_retard int default 0;

alter table ecoles add column if not exists heure_arrivee_attendue time default '07:30';

-- Journal des tentatives de pointage rejetées (ex : capture d'écran
-- présentée au lieu du QR imprimé) — utile à Direction/Fondation pour
-- repérer les tentatives de fraude répétées.
create table if not exists alertes_pointage (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  enseignant_id uuid references enseignants(id) on delete set null,
  date date not null default current_date,
  heure time not null default current_time,
  raison text not null,
  score numeric,
  created_at timestamptz default now()
);
alter table alertes_pointage enable row level security;
create policy "lecture alertes_pointage" on alertes_pointage for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "creation alertes_pointage" on alertes_pointage for insert
  with check (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "suppression alertes_pointage" on alertes_pointage for delete
  using (ecole_id = mon_ecole_id() and est_admin());

-- =====================================================================
-- 13. ACCÈS PERSONNELS ENSEIGNANTS + ÉCHÉANCES DE SCOLARITÉ CONFIGURABLES
-- =====================================================================

-- --- 13a. Accès personnels : un compte enseignant PEUT être relié à une
-- fiche enseignant précise, auquel cas il ne voit/modifie plus que SES
-- classes assignées (notes, présences élèves, programmes, emploi du
-- temps). Un compte non relié (enseignant_id = null) garde l'accès à
-- toute l'école comme avant — aucune rupture pour les comptes existants.
alter table profiles add column if not exists enseignant_id uuid references enseignants(id) on delete set null;

create or replace function mon_enseignant_id() returns uuid
language sql stable security definer set search_path = public as
$$ select enseignant_id from profiles where id = auth.uid() $$;

create or replace function mes_classes() returns text[]
language sql stable security definer set search_path = public as
$$ select classes_assignees from enseignants where id = mon_enseignant_id() $$;

drop policy if exists "acces notes" on notes;
create policy "acces notes" on notes for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or mon_enseignant_id() is null or
    exists (select 1 from eleves e where e.id = notes.eleve_id and e.classe_id = any(mes_classes()))
  )
);

drop policy if exists "acces presences_eleves" on presences_eleves;
create policy "acces presences_eleves" on presences_eleves for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or mon_enseignant_id() is null or
    presences_eleves.classe_id = any(mes_classes())
  )
);

drop policy if exists "acces programmes" on programmes;
create policy "acces programmes" on programmes for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or mon_enseignant_id() is null or
    programmes.classe_id = any(mes_classes())
  )
);

drop policy if exists "lecture emploi_temps" on emploi_temps;
create policy "lecture emploi_temps" on emploi_temps for select using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or mon_enseignant_id() is null or
    emploi_temps.classe_id = any(mes_classes())
  )
);

-- --- 13b. Échéances de scolarité configurables par école (remplace la
-- liste fixe de tranches codée en dur) : chaque école définit ses
-- propres versements (ex : "1er versement — Novembre — 50 000 F").
create table if not exists echeances_scolarite (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  label text not null,
  montant numeric not null default 0,
  date_echeance date,
  ordre int default 0
);
alter table echeances_scolarite enable row level security;
create policy "lecture echeances_scolarite" on echeances_scolarite for select using (ecole_id = mon_ecole_id());
create policy "acces echeances_scolarite" on echeances_scolarite for all using (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 14. CONSOLE DÉVELOPPEUR — création des écoles clientes réservée à un
-- rôle "développeur" global (non rattaché à une école), pour empêcher
-- toute création non maîtrisée d'établissement et fiabiliser l'onboarding.
-- =====================================================================
-- Un compte "développeur" n'a PAS d'ecole_id (il gère toutes les écoles,
-- pas une en particulier) — on doit donc autoriser cette colonne à être
-- vide sur "profiles".
alter table profiles alter column ecole_id drop not null;

-- Permet de suspendre une école (impayé, litige...) sans supprimer ses
-- données : son personnel ne peut alors plus se connecter (vérifié côté
-- application au chargement des données).
alter table ecoles add column if not exists actif boolean not null default true;

alter type role_utilisateur add value if not exists 'developpeur';

create or replace function est_developpeur() returns boolean
language sql stable security definer set search_path = public as
$$ select role = 'developpeur' from profiles where id = auth.uid() $$;

-- Le développeur voit la liste de toutes les écoles (pas leurs données
-- opérationnelles — élèves, notes, comptabilité restent isolées comme
-- avant, aucune policy ne lui donne accès à ces tables-là).
drop policy if exists "lecture ecole" on ecoles;
create policy "lecture ecole" on ecoles for select using (id = mon_ecole_id() or est_developpeur());

-- Autorise uniquement à activer/suspendre une école existante. La CRÉATION
-- d'une école ne passe jamais par cette policy : elle se fait uniquement
-- via la fonction Edge "creer-ecole-cliente" (clé service_role côté
-- serveur), qui crée l'école ET le premier compte Direction ensemble —
-- volontairement, pour qu'aucune école ne puisse exister sans un compte
-- pour s'y connecter, et qu'aucune voie détournée ne permette d'en créer.
create policy "activation ecole par developpeur" on ecoles for update using (est_developpeur());

-- =====================================================================
-- 15. CRÉER VOTRE PROPRE COMPTE DÉVELOPPEUR (à faire une seule fois)
-- =====================================================================
-- 1) Supabase Dashboard → Authentication → Users → Add user (email +
--    mot de passe de VOTRE choix, cochez "Auto Confirm User"). Notez l'UID.
-- 2) Dans SQL Editor, exécutez (en remplaçant <UID>) :
--
--    insert into profiles (id, ecole_id, role, nom_complet)
--    values ('<UID>', null, 'developpeur', 'Votre nom');
--
-- Ensuite, connectez-vous sur le site avec cet email/mot de passe (n'importe
-- quel espace du menu de connexion, le rôle réel décide de la redirection)
-- pour accéder à la Console Développeur.

-- =====================================================================
-- 16. CORRECTIF — un compte développeur ne pouvait pas lire son PROPRE
-- profil : la policy comparait "ecole_id du profil" à "ecole_id du
-- profil" (via mon_ecole_id()), et en SQL, null = null n'est jamais vrai.
-- Un compte développeur (ecole_id toujours null) échouait donc à se
-- connecter avec le message trompeur "Ce compte n'est associé à aucune
-- école." On ajoute simplement : on peut toujours lire SA PROPRE ligne.
-- =====================================================================
drop policy if exists "lecture profils" on profiles;
create policy "lecture profils" on profiles for select using (ecole_id = mon_ecole_id() or id = auth.uid());

-- =====================================================================
-- 17. ACCÈS TECHNIQUE DU DÉVELOPPEUR, OCTROYÉ PAR LE CLIENT (lecture seule)
-- Par défaut, un compte développeur n'a accès à AUCUNE donnée opération-
-- nelle d'une école (élèves, notes, comptabilité...), seulement à la liste
-- des écoles elles-mêmes. Chaque école cliente peut, depuis Paramètres,
-- activer un interrupteur "Autoriser l'accès technique du développeur"
-- pour permettre un dépannage ponctuel — en LECTURE SEULE uniquement
-- (aucune policy "for all"/"for update"/"for insert" n'est créée ici),
-- et seulement pour SA propre école. Décocher l'interrupteur retire
-- l'accès immédiatement.
-- =====================================================================
alter table ecoles add column if not exists acces_support_developpeur boolean not null default false;

create or replace function developpeur_a_acces(p_ecole_id uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select est_developpeur() and exists(
     select 1 from ecoles where id = p_ecole_id and acces_support_developpeur
   ) $$;

create policy "acces support developpeur" on classes for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on eleves for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on enseignants for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on notes for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on presences_eleves for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on presences_enseignants for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on emploi_temps for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on programmes for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on bulletins_commentaires for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on paiements_scolarite for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on activites for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on inscriptions_activites for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on paiements_cotisations for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on gadgets for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on ventes_gadgets for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on personnel_autre for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on paiements_salaires for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on depenses for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on messages for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on alertes_pointage for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on echeances_scolarite for select using (developpeur_a_acces(ecole_id));
create policy "acces support developpeur" on profiles for select using (developpeur_a_acces(ecole_id));

-- =====================================================================
-- 18. SUPPRESSION D'UNE ÉCOLE CLIENTE — voir supabase/functions/
-- supprimer-ecole-cliente/index.ts. Comme pour la création, la suppression
-- passe uniquement par cette fonction Edge (clé service_role), jamais par
-- une policy RLS directe : elle doit aussi supprimer les comptes Auth liés
-- (sinon leurs emails restent bloqués indéfiniment), ce qu'une simple
-- policy "delete" ne peut pas faire. La suppression de la ligne "ecoles"
-- déclenche par cascade la suppression de toutes les tables opération-
-- nelles de cette école (toutes leurs contraintes ecole_id sont "on delete
-- cascade") et des lignes "profiles" — mais PAS des comptes auth.users
-- eux-mêmes, d'où l'étape supplémentaire dans la fonction Edge.

-- =====================================================================
-- 19. CORRECTIF AUDIT SÉCURITÉ — "lecture eleves" n'était pas limitée
-- par classe, contrairement aux tables notes/presences_eleves/programmes/
-- emploi_temps mises à jour en section 13. Un compte enseignant relié à
-- une seule classe pouvait donc lire la fiche de TOUS les élèves de
-- l'école (toutes classes confondues) via un appel direct à l'API,
-- même si l'interface ne le lui montrait jamais. Corrigé en appliquant
-- la même logique que les autres tables scoped par classe.
-- =====================================================================
drop policy if exists "lecture eleves" on eleves;
create policy "lecture eleves" on eleves for select using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or mon_enseignant_id() is null or classe_id = any(mes_classes())
  )
);

-- "acces bulletins" avait été oubliée lors de la mise à jour de la section
-- 13 : contrairement à notes/presences_eleves/programmes, elle n'était PAS
-- limitée par classe — n'importe quel enseignant pouvait lire ET modifier
-- les commentaires de bulletin de n'importe quel élève de l'école, pas
-- seulement les siens.
drop policy if exists "acces bulletins" on bulletins_commentaires;
create policy "acces bulletins" on bulletins_commentaires for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or mon_enseignant_id() is null or
    exists (select 1 from eleves e where e.id = bulletins_commentaires.eleve_id and e.classe_id = any(mes_classes()))
  )
);

-- =====================================================================
-- 20. AUDIT SÉCURITÉ — le calcul du pointage (heure d'arrivée, retard)
-- se faisait entièrement côté navigateur (horloge de l'appareil, calcul
-- en JavaScript), puis était envoyé tel quel à la base. Un compte du
-- personnel techniquement averti pouvait donc, en contournant l'inter-
-- face, enregistrer une heure d'arrivée fabriquée. Voir la nouvelle
-- Edge Function supabase/functions/enregistrer-pointage/index.ts, qui
-- calcule désormais l'heure et le retard côté SERVEUR — le client ne
-- transmet plus que "quel enseignant" et "arrivée ou départ".
--
-- Garde-fou supplémentaire (sans lien avec la sécurité, juste la
-- cohérence des données) : une note ne peut plus être négative ni
-- dépasser le barème de l'évaluation.
-- =====================================================================
alter table notes drop constraint if exists notes_valeur_coherente;
alter table notes add constraint notes_valeur_coherente
  check (note is null or (note >= 0 and note <= note_sur));

-- =====================================================================
-- 21. CORRECTIF AUDIT SÉCURITÉ — fuite de colonnes sensibles sur
-- "enseignants" : la policy "lecture enseignants tous" laissait N'IMPORTE
-- QUEL compte de l'école (y compris un simple enseignant) lire le
-- téléphone, l'email, le SALAIRE et le jeton QR de pointage de TOUS ses
-- collègues via un appel direct à l'API — alors que l'interface ne montre
-- jamais ces champs à un enseignant. Le jeton QR est particulièrement
-- sensible : c'est l'équivalent d'un "mot de passe" de pointage, le lire
-- permettrait de recréer le badge d'un collègue et de pointer à sa place.
--
-- Correctif en deux temps :
-- 1) La table de base "enseignants" n'est plus lisible directement que
--    par le personnel administratif (secretariat/direction/fondation).
-- 2) Une VUE "enseignants_lecture" est créée pour l'usage courant de
--    l'application (afficher un nom de titulaire, une liste d'ensei-
--    gnants dans l'emploi du temps, etc.) : elle masque automatiquement
--    (renvoie null) téléphone/email/salaire/jeton QR pour tout le monde
--    SAUF le personnel administratif — la même requête renvoie donc les
--    vraies valeurs pour Direction/Fondation/Secrétariat, et des valeurs
--    masquées pour un compte enseignant, sans qu'aucun changement ne
--    soit nécessaire dans le reste de l'application.
-- =====================================================================
drop policy if exists "lecture enseignants tous" on enseignants;
create policy "lecture enseignants tous" on enseignants for select using (ecole_id = mon_ecole_id() and est_perso_admin());

create or replace view enseignants_lecture as
select
  id, ecole_id, matricule, nom, prenom, sexe,
  case when est_perso_admin() then telephone else null end as telephone,
  case when est_perso_admin() then email else null end as email,
  classes_assignees, matieres, date_embauche, statut,
  case when est_perso_admin() then salaire_mensuel else null end as salaire_mensuel,
  case when est_perso_admin() then qr_token else null end as qr_token
from enseignants
where ecole_id = mon_ecole_id() or developpeur_a_acces(ecole_id);

grant select on enseignants_lecture to authenticated;

-- =====================================================================
-- 22. CORRECTIF AUDIT SÉCURITÉ — le numéro de téléphone du parent
-- (eleves.parent_tel) devait auparavant transiter par le navigateur pour
-- que l'appel d'un élève absent déclenche le SMS : n'importe quel compte
-- pouvant marquer une présence gardait donc ce numéro en mémoire côté
-- client (accessible via la console du navigateur), même s'il n'était
-- jamais affiché à l'écran pour un enseignant.
--
-- Corrigé en déplaçant TOUTE la logique de notification d'absence côté
-- serveur : voir supabase/functions/notifier-absence-eleve/index.ts.
-- Le client n'envoie plus que { eleveId, date, motif } ; la fonction lit
-- le numéro du parent avec la clé service_role, compose le message,
-- journalise les destinataires et envoie le SMS réel — sans jamais
-- renvoyer le numéro au navigateur. Elle vérifie aussi qu'un compte
-- enseignant relié à une fiche précise ne peut notifier que pour SES
-- classes assignées (même garde-fou que pour la lecture des notes).
--
-- Aucune modification de policy RLS nécessaire ici : la fonction utilise
-- la clé service_role (qui contourne volontairement RLS, comme pour la
-- création/suppression d'école), après avoir vérifié elle-même les
-- droits de l'appelant.
-- =====================================================================

-- =====================================================================
-- 23. SURVEILLANCE TECHNIQUE (PHASE 1 — DIAGNOSTIC 2026-09-22)
-- Jusqu'ici, une erreur technique chez un client n'était connue que si
-- le client la signalait lui-même. Cette table enregistre automatique-
-- ment chaque erreur JavaScript rencontrée dans l'appli, consultable par
-- le développeur (SQL Editor, ou une future page dans la Console).
-- =====================================================================
create table if not exists erreurs_client (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid references ecoles(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  role text,
  message text not null,
  pile text,
  page text,
  user_agent text,
  created_at timestamptz default now()
);
alter table erreurs_client enable row level security;

-- N'importe quel compte connecté peut journaliser UNE erreur (nécessaire
-- puisque l'erreur peut survenir avant que l'école soit chargée), mais
-- seulement pour sa propre école si elle est renseignée — impossible de
-- polluer le journal d'une autre école.
create policy "creation erreurs_client" on erreurs_client for insert
  with check (auth.uid() is not null and (ecole_id is null or ecole_id = mon_ecole_id()));

-- Seul le développeur consulte ce journal (diagnostic technique global,
-- pas une donnée métier d'une école).
create policy "lecture erreurs_client" on erreurs_client for select using (est_developpeur());

-- =====================================================================
-- 24. PISTE D'AUDIT COMPTABLE (ROADMAP COMPTABILITÉ — ÉTAPE 1)
-- Jusqu'ici, supprimer un paiement/une dépense ne laissait aucune trace :
-- impossible de savoir qui a supprimé quoi, quand, ni ce qu'il y avait
-- avant. Cette table enregistre chaque création/modification/suppression
-- des mouvements financiers (scolarité, activités, boutique, salaires,
-- dépenses). Elle est volontairement IMMUABLE : aucune policy update/
-- delete n'existe ci-dessous, donc même la Direction ne peut jamais
-- altérer ou effacer une ligne du journal une fois écrite.
-- =====================================================================
create table if not exists journal_compta (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  table_cible text not null,
  enregistrement_id uuid not null,
  action text not null check (action in ('creation','modification','suppression')),
  donnees_avant jsonb,
  donnees_apres jsonb,
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  auteur_nom text default '',
  auteur_role text default '',
  created_at timestamptz default now()
);
alter table journal_compta enable row level security;

-- Le personnel administratif (secrétariat/direction/fondation) peut écrire
-- une entrée dans le journal, uniquement pour sa propre école — jamais
-- au nom d'une autre école.
create policy "creation journal_compta" on journal_compta for insert
  with check (est_perso_admin() and ecole_id = mon_ecole_id());

-- Seuls Direction/Fondation consultent le journal (comme les totaux
-- financiers globaux, déjà masqués au Secrétariat ailleurs dans l'appli).
create policy "lecture journal_compta" on journal_compta for select
  using (est_admin() and ecole_id = mon_ecole_id());

create policy "acces support developpeur" on journal_compta for select using (developpeur_a_acces(ecole_id));

-- =====================================================================
-- 25. BUDGET PRÉVISIONNEL (ROADMAP COMPTABILITÉ — ÉTAPE 6)
-- Permet à Direction/Fondation de fixer, mois par mois et catégorie par
-- catégorie, un montant prévu — comparé ensuite au réalisé (déjà calculé
-- à partir des tables existantes, aucune donnée dupliquée ici). Réservé
-- à Direction/Fondation, comme les autres totaux globaux du module.
-- =====================================================================
create table if not exists budgets_comptables (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  type text not null check (type in ('recette','depense')),
  categorie text not null,
  mois text not null,
  montant numeric not null default 0,
  created_at timestamptz default now(),
  unique (ecole_id, type, categorie, mois)
);
alter table budgets_comptables enable row level security;

create policy "gestion budgets_comptables" on budgets_comptables for all
  using (est_admin() and ecole_id = mon_ecole_id())
  with check (est_admin() and ecole_id = mon_ecole_id());

create policy "acces support developpeur" on budgets_comptables for select using (developpeur_a_acces(ecole_id));

-- =====================================================================
-- 26. PLAN COMPTABLE SYSCOHADA (ROADMAP COMPTABILITÉ — ÉTAPE 7)
-- Associe un code SYSCOHADA à chaque catégorie déjà existante (recette,
-- dépense, mode de paiement/trésorerie). L'app propose des codes
-- standards par défaut (voir CODES_SYSCOHADA_DEFAUT dans app.js), mais
-- RIEN n'est présenté comme validé par un comptable — chaque école peut
-- ajuster ici. Réservé à Direction/Fondation.
-- =====================================================================
create table if not exists comptes_syscohada (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  type text not null check (type in ('recette','depense','tresorerie')),
  categorie text not null,
  code text not null,
  libelle text not null default '',
  created_at timestamptz default now(),
  unique (ecole_id, type, categorie)
);
alter table comptes_syscohada enable row level security;

create policy "gestion comptes_syscohada" on comptes_syscohada for all
  using (est_admin() and ecole_id = mon_ecole_id())
  with check (est_admin() and ecole_id = mon_ecole_id());

create policy "acces support developpeur" on comptes_syscohada for select using (developpeur_a_acces(ecole_id));

-- =====================================================================
-- 27. RÉGIME DE FACTURATION — REÇUS SIMPLES ou FNE (Facture Normalisée
-- Électronique, obligatoire DGI Côte d'Ivoire pour les reçus de
-- scolarité — voir échange avec l'école du 2026-09-24). Chaque école
-- choisit son régime ; la clé API du prestataire de certification n'est
-- JAMAIS exposée au navigateur, même pour Direction/Fondation — seule la
-- vue fne_config_lecture (sans la clé) est utilisée par l'application.
-- La certification réelle (appel au prestataire) n'est PAS encore
-- câblée : tant qu'aucun prestataire n'a d'intégration codée côté
-- Edge Function, le reçu affiche honnêtement "non certifié", jamais une
-- fausse certification.
-- =====================================================================
create table if not exists fne_config (
  ecole_id uuid primary key references ecoles(id) on delete cascade default mon_ecole_id(),
  regime text not null default 'recus' check (regime in ('recus','fne')),
  prestataire text not null default '',
  api_key text not null default '',
  updated_at timestamptz default now()
);
alter table fne_config enable row level security;

-- Direction/Fondation uniquement : choix du régime, prestataire, clé API.
create policy "gestion fne_config" on fne_config for all
  using (est_admin() and ecole_id = mon_ecole_id())
  with check (est_admin() and ecole_id = mon_ecole_id());

create policy "acces support developpeur" on fne_config for select using (developpeur_a_acces(ecole_id));

-- Vue SANS api_key — lue par tout le personnel (y compris Secrétariat,
-- qui imprime des reçus) pour savoir quel régime afficher.
create or replace view fne_config_lecture as
select ecole_id, regime, prestataire, (api_key <> '') as cle_configuree, updated_at
from fne_config
where ecole_id = mon_ecole_id() or developpeur_a_acces(ecole_id);

grant select on fne_config_lecture to authenticated;

-- =====================================================================
-- 28. TVA (ROADMAP COMPTABILITÉ — ÉTAPE 9, DERNIÈRE)
-- IMPORTANT (voir échange du 2026-09-24) : l'activité d'enseignement est
-- exonérée de TVA dans le CGI ivoirien, mais l'assujettissement dépend
-- du régime fiscal de l'école (forfaitaire/RSI/réel selon le chiffre
-- d'affaires) et certaines recettes (boutique scolaire notamment) ne
-- sont probablement PAS exonérées même quand la scolarité l'est. Rien
-- ici n'est un calcul certifié — seulement une aide de calcul que
-- l'école doit valider avec son comptable. Par défaut : assujetti_tva =
-- false, donc AUCUN comportement existant ne change tant que l'école ne
-- l'active pas explicitement.
-- =====================================================================
alter table ecoles add column if not exists assujetti_tva boolean not null default false;
alter table ecoles add column if not exists taux_tva numeric not null default 18;

-- Réutilise comptes_syscohada (section 26) : chaque catégorie de recette
-- porte déjà un code SYSCOHADA, on lui ajoute juste si la TVA s'y
-- applique. Par défaut (colonne absente sur les lignes déjà créées) :
-- false, donc rien ne change tant que Direction/Fondation ne l'active
-- pas ligne par ligne dans Paramètres.
alter table comptes_syscohada add column if not exists tva_applicable boolean not null default false;

-- comptes_syscohada est réservé à Direction/Fondation en lecture directe
-- (section 26) — mais TOUT LE PERSONNEL doit savoir si la TVA s'applique
-- à une catégorie pour imprimer un reçu juste (Secrétariat compris). Vue
-- minimale, comme fne_config_lecture/enseignants_lecture.
create or replace view tva_categories_lecture as
select categorie, tva_applicable
from comptes_syscohada
where type = 'recette' and (ecole_id = mon_ecole_id() or developpeur_a_acces(ecole_id));

grant select on tva_categories_lecture to authenticated;

-- =====================================================================
-- 29. PAIEMENT EN LIGNE MOBILE MONEY (préparation technique 2026-09-24)
-- Objectif : un parent paie directement via un lien Mobile Money
-- (CinetPay/PayDunya), sans passer par le personnel de l'école. Ceci ne
-- câble PAS encore un vrai appel à un prestataire — voir app.js, la
-- fonction genererLienPaiement affiche honnêtement "en attente de
-- vérification finale de l'API" tant qu'aucune clé réelle n'a permis de
-- tester contre le vrai prestataire. Les identifiants (clé API,
-- site_id...) varient selon le prestataire choisi, donc stockés en JSON
-- libre plutôt qu'en colonnes fixes.
-- =====================================================================
create table if not exists paiement_en_ligne_config (
  ecole_id uuid primary key references ecoles(id) on delete cascade default mon_ecole_id(),
  actif boolean not null default false,
  prestataire text not null default '' check (prestataire in ('', 'cinetpay', 'paydunya')),
  identifiants jsonb not null default '{}'::jsonb,
  updated_at timestamptz default now()
);
alter table paiement_en_ligne_config enable row level security;

create policy "gestion paiement_en_ligne_config" on paiement_en_ligne_config for all
  using (est_admin() and ecole_id = mon_ecole_id())
  with check (est_admin() and ecole_id = mon_ecole_id());

create policy "acces support developpeur" on paiement_en_ligne_config for select using (developpeur_a_acces(ecole_id));

-- Vue SANS les identifiants (comme fne_config_lecture) — tout le
-- personnel doit savoir si le paiement en ligne est actif pour proposer
-- le lien au parent, sans jamais voir la clé API.
create or replace view paiement_en_ligne_config_lecture as
select ecole_id, actif, prestataire, updated_at
from paiement_en_ligne_config
where ecole_id = mon_ecole_id() or developpeur_a_acces(ecole_id);

grant select on paiement_en_ligne_config_lecture to authenticated;

-- Historique des tentatives de paiement en ligne — statut mis à jour par
-- le webhook du prestataire (futur Edge Function, pas encore déployé).
-- Une fois "reussi", une ligne paiements_scolarite normale est créée
-- automatiquement (même piste d'audit que les paiements saisis à la main).
create table if not exists paiements_en_ligne (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid not null references eleves(id) on delete cascade,
  tranche text not null,
  montant numeric not null,
  statut text not null default 'en_attente' check (statut in ('en_attente','reussi','echoue','expire')),
  reference_prestataire text default '',
  paiement_scolarite_id uuid references paiements_scolarite(id) on delete set null,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
alter table paiements_en_ligne enable row level security;

create policy "creation paiements_en_ligne" on paiements_en_ligne for insert
  with check (est_perso_admin() and ecole_id = mon_ecole_id());
create policy "lecture paiements_en_ligne" on paiements_en_ligne for select
  using (est_perso_admin() and ecole_id = mon_ecole_id());
create policy "acces support developpeur" on paiements_en_ligne for select using (developpeur_a_acces(ecole_id));

-- =====================================================================
-- 30. JOURNAL D'AUDIT — CONSOLE DÉVELOPPEUR (élévation du niveau
-- technique de la console, 2026-09-24)
-- Trace chaque action du développeur qui affecte une école cliente :
-- création, suspension, réactivation, suppression, configuration du
-- paiement en ligne. Immuable (aucune policy update/delete, même le
-- développeur ne peut pas l'altérer après coup) — même principe que
-- journal_compta côté appli cliente. "ecole_id" passe à NULL si l'école
-- est supprimée (on delete set null, PAS cascade) : la suppression
-- elle-même doit rester dans le journal même après coup, donc
-- "ecole_nom" capture le nom au moment de l'action, indépendamment.
-- =====================================================================
create table if not exists journal_console_dev (
  id uuid primary key default gen_random_uuid(),
  action text not null,
  ecole_id uuid references ecoles(id) on delete set null,
  ecole_nom text not null default '',
  details jsonb default '{}'::jsonb,
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  auteur_nom text default '',
  created_at timestamptz default now()
);
alter table journal_console_dev enable row level security;

create policy "creation journal_console_dev" on journal_console_dev for insert
  with check (est_developpeur());

create policy "lecture journal_console_dev" on journal_console_dev for select
  using (est_developpeur());

-- =====================================================================
-- 31. COMPTE PARENT — ÉTAPE 1 : FONDATIONS (2026-09-30)
-- Nouveau rôle "parent", volontairement TRÈS limité : contrairement au
-- personnel, un compte parent n'a accès à absolument rien via le
-- chargeur générique chargerDB()/loadAllFromSupabase() (aucune policy
-- "parent" n'est ajoutée sur les tables existantes ici) — il passe par
-- un chemin de chargement dédié, minimal, construit à part (voir
-- app.js). Un parent peut avoir plusieurs enfants ; un élève peut avoir
-- plusieurs comptes parents (père/mère) — d'où une table de liaison.
-- =====================================================================
alter type role_utilisateur add value if not exists 'parent';

create or replace function est_parent() returns boolean
language sql stable security definer set search_path = public as
$$ select mon_role() = 'parent' $$;

create table if not exists parents_eleves (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  parent_profile_id uuid not null references profiles(id) on delete cascade,
  eleve_id uuid not null references eleves(id) on delete cascade,
  created_at timestamptz default now(),
  unique (parent_profile_id, eleve_id)
);
alter table parents_eleves enable row level security;

-- Le parent voit ses propres liens (pour savoir quels enfants il a).
create policy "lecture parents_eleves parent" on parents_eleves for select
  using (parent_profile_id = auth.uid());
-- Le personnel administratif gère les liens (création/suppression depuis
-- la fiche élève) — jamais le parent lui-même (pas d'auto-inscription).
create policy "gestion parents_eleves staff" on parents_eleves for all
  using (est_perso_admin() and ecole_id = mon_ecole_id())
  with check (est_perso_admin() and ecole_id = mon_ecole_id());

-- Un parent peut lire UNIQUEMENT la fiche du/des enfant(s) auquel il est
-- lié — jamais les autres élèves de l'école.
create policy "lecture eleves par parent" on eleves for select
  using (est_parent() and exists (
    select 1 from parents_eleves pe where pe.eleve_id = eleves.id and pe.parent_profile_id = auth.uid()
  ));

-- =====================================================================
-- 32. CORRECTIF SÉCURITÉ — faille découverte en testant le compte parent
-- (2026-09-30) : les policies "lecture eleves"/"acces notes"/"acces
-- presences_eleves"/"acces programmes"/"lecture emploi_temps"/"acces
-- bulletins" (sections 13/19) utilisaient toutes le même raccourci
-- "mon_enseignant_id() is null => accès total à l'école", pensé pour un
-- compte enseignant mal configuré (profil sans fiche enseignant liée).
-- Un compte parent a LUI AUSSI enseignant_id = null (il n'en a jamais eu
-- un), donc ce raccourci lui donnait accès à TOUS les élèves/notes/
-- présences/programmes/emploi du temps de l'école, pas seulement ceux de
-- son enfant — confirmé par un test bout-en-bout avant mise en service.
-- Corrigé en réservant ce raccourci au SEUL rôle "enseignant" : tout
-- futur rôle avec enseignant_id = null n'en bénéficiera plus jamais par
-- accident.
-- =====================================================================
drop policy if exists "lecture eleves" on eleves;
create policy "lecture eleves" on eleves for select using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or (mon_role() = 'enseignant' and mon_enseignant_id() is null) or classe_id = any(mes_classes())
  )
);

drop policy if exists "acces notes" on notes;
create policy "acces notes" on notes for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or (mon_role() = 'enseignant' and mon_enseignant_id() is null) or
    exists (select 1 from eleves e where e.id = notes.eleve_id and e.classe_id = any(mes_classes()))
  )
);

drop policy if exists "acces presences_eleves" on presences_eleves;
create policy "acces presences_eleves" on presences_eleves for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or (mon_role() = 'enseignant' and mon_enseignant_id() is null) or
    presences_eleves.classe_id = any(mes_classes())
  )
);

drop policy if exists "acces programmes" on programmes;
create policy "acces programmes" on programmes for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or (mon_role() = 'enseignant' and mon_enseignant_id() is null) or
    programmes.classe_id = any(mes_classes())
  )
);

drop policy if exists "lecture emploi_temps" on emploi_temps;
create policy "lecture emploi_temps" on emploi_temps for select using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or (mon_role() = 'enseignant' and mon_enseignant_id() is null) or
    emploi_temps.classe_id = any(mes_classes())
  )
);

drop policy if exists "acces bulletins" on bulletins_commentaires;
create policy "acces bulletins" on bulletins_commentaires for all using (
  ecole_id = mon_ecole_id() and (
    est_perso_admin() or (mon_role() = 'enseignant' and mon_enseignant_id() is null) or
    exists (select 1 from eleves e where e.id = bulletins_commentaires.eleve_id and e.classe_id = any(mes_classes()))
  )
);

-- =====================================================================
-- 33. COMPTE PARENT — ÉTAPE 2 : NOTIFICATIONS (lecture seule, 2026-09-30)
-- Le parent peut désormais lire (jamais écrire/modifier) les messages qui
-- concernent SON enfant (ex : notification d'absence, et plus tard les
-- annonces horaires et notifications du portier — voir "messages" section
-- 5/8, alimentée par notifier-absence-eleve). Filtré à la fois sur le
-- lien parent↔élève ET sur destinataire_role='Parent', pour ne jamais lui
-- montrer les messages internes adressés à la Direction/Fondation pour ce
-- même élève.
-- =====================================================================
create policy "lecture messages par parent" on messages for select using (
  est_parent() and destinataire_role = 'Parent' and eleve_id is not null and exists (
    select 1 from parents_eleves pe where pe.eleve_id = messages.eleve_id and pe.parent_profile_id = auth.uid()
  )
);

-- =====================================================================
-- 34. TABLEAU D'AFFICHAGE PUBLIC — ÉTAPE 3 (2026-09-30)
-- Tableaux d'honneur (Élève/Enseignant du mois, du trimestre, de l'année)
-- et bannière d'actualités, pensés pour être projetés sur un écran dans
-- le hall de l'école (TV/tablette), SANS connexion — d'où des vues
-- publiques dédiées, jamais les tables de base ni eleves/enseignants
-- directement. Gestion réservée à Direction/Fondation (est_admin()).
--
-- Les noms des lauréats sont VOLONTAIREMENT dupliqués en clair dans
-- "nom_affiche" (jamais une clé étrangère exposée publiquement vers
-- eleves/enseignants) : l'écran public n'a ainsi jamais besoin d'accès,
-- même en lecture, aux fiches élèves/enseignants complètes.
-- =====================================================================
create table if not exists tableau_honneur (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  categorie text not null check (categorie in ('eleve','enseignant')),
  periode text not null check (periode in ('mois','trimestre','annee')),
  nom_affiche text not null default '',
  classe_ou_matiere text default '',
  libelle_periode text default '',
  commentaire text default '',
  updated_at timestamptz default now(),
  unique (ecole_id, categorie, periode)
);
alter table tableau_honneur enable row level security;
create policy "gestion tableau_honneur" on tableau_honneur for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

create table if not exists actualites_affichage (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  texte text not null,
  created_at timestamptz default now()
);
alter table actualites_affichage enable row level security;
create policy "gestion actualites_affichage" on actualites_affichage for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

-- Vues PUBLIQUES (accès accordé à "anon", pas seulement "authenticated") —
-- c'est la SEULE porte d'entrée pour un visiteur non connecté (l'écran du
-- hall). Aucune donnée sensible : noms déjà destinés à un affichage public,
-- et uniquement pour une école active.
create or replace view ecoles_vitrine as
select id, nom_ecole, logo_url from ecoles where actif = true;
grant select on ecoles_vitrine to anon, authenticated;

create or replace view tableau_honneur_public as
select ecole_id, categorie, periode, nom_affiche, classe_ou_matiere, libelle_periode, commentaire, updated_at
from tableau_honneur;
grant select on tableau_honneur_public to anon, authenticated;

create or replace view actualites_affichage_public as
select ecole_id, id, texte, created_at from actualites_affichage;
grant select on actualites_affichage_public to anon, authenticated;

-- =====================================================================
-- 35. ANNONCES HORAIRES AUTOMATIQUES — ÉTAPE 4 (2026-09-30)
-- 4 annonces quotidiennes (début de matinée, pause de midi, début et fin
-- d'après-midi), avec un horaire propre à chaque école ET à chaque cycle
-- (maternelle/primaire) — configurable depuis Paramètres (Direction/
-- Fondation). Un job pg_cron appelle, CHAQUE MINUTE, la fonction Edge
-- "annoncer-horaires" (clé service_role, jamais exposée au client) qui
-- compare l'heure actuelle aux horaires configurés de chaque école et
-- insère UNE annonce par (école, fonction, cycle, jour) — la contrainte
-- unique empêche tout doublon même si le job tournait deux fois de suite.
--
-- Choix voulu : ces annonces routinières passent par l'application
-- (lues dans l'espace Parent / l'espace Enseignant), PAS par SMS — le SMS
-- reste réservé aux alertes réellement urgentes (absence, portier), pour
-- ne jamais spammer ni facturer 4 SMS/jour/famille.
-- =====================================================================
create table if not exists horaires_annonces (
  ecole_id uuid primary key references ecoles(id) on delete cascade default mon_ecole_id(),
  matin_debut_primaire time default '07:15',
  matin_debut_maternelle time default '07:45',
  midi_pause_primaire time default '11:45',
  midi_pause_maternelle time default '10:45',
  apresmidi_debut_primaire time default '13:45',
  apresmidi_debut_maternelle time default '13:45',
  apresmidi_fin_primaire time default '16:45',
  apresmidi_fin_maternelle time default '15:45',
  actif boolean not null default true
);
alter table horaires_annonces enable row level security;
create policy "lecture horaires_annonces" on horaires_annonces for select
  using (ecole_id = mon_ecole_id());
create policy "gestion horaires_annonces" on horaires_annonces for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

create table if not exists annonces_horaires_envoyees (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  fonction text not null check (fonction in ('matin_debut','midi_pause','apresmidi_debut','apresmidi_fin')),
  cycle text not null check (cycle in ('primaire','maternelle')),
  date date not null,
  contenu text not null,
  created_at timestamptz default now(),
  unique (ecole_id, fonction, cycle, date)
);
alter table annonces_horaires_envoyees enable row level security;
-- Le parent voit une annonce si au moins un de ses enfants est dans le
-- cycle concerné (Garderie/Maternelle → "maternelle", Primaire → "primaire").
create policy "lecture annonces_horaires parent" on annonces_horaires_envoyees for select using (
  est_parent() and exists (
    select 1 from parents_eleves pe
    join eleves e on e.id = pe.eleve_id
    join classes c on c.id = e.classe_id
    where pe.parent_profile_id = auth.uid()
      and pe.ecole_id = annonces_horaires_envoyees.ecole_id
      and (
        (annonces_horaires_envoyees.cycle = 'maternelle' and c.cycle in ('Garderie','Maternelle')) or
        (annonces_horaires_envoyees.cycle = 'primaire' and c.cycle = 'Primaire')
      )
  )
);
-- Tout le personnel de l'école voit toutes les annonces (contenu non
-- sensible, purement informatif sur les horaires de la journée).
create policy "lecture annonces_horaires personnel" on annonces_horaires_envoyees for select using (
  ecole_id = mon_ecole_id() and mon_role() in ('enseignant','secretariat','direction','fondation')
);
-- Aucune policy insert/update/delete : uniquement la fonction Edge
-- "annoncer-horaires" (clé service_role) peut y écrire.

create extension if not exists pg_cron with schema extensions;
create extension if not exists pg_net with schema extensions;

-- Le job pg_cron lui-même (cron.schedule(...)) N'EST PAS dans ce fichier :
-- il doit inclure un secret partagé (pour authentifier l'appel à la
-- fonction Edge) qui ne doit jamais se retrouver sur GitHub (dépôt
-- public). Il est appliqué une seule fois directement en base — voir la
-- note dans supabase/functions/annoncer-horaires/index.ts.

-- =====================================================================
-- 36. "PORTIER" — ÉTAPE 5 (2026-09-30)
-- Un compte "portier" a UNE seule capacité : chercher un élève par nom et
-- signaler que son parent est arrivé — rien d'autre (pas de notes, pas de
-- présences, pas de comptabilité). Le compte est créé manuellement comme
-- les autres comptes du personnel (Supabase Dashboard → profiles, voir
-- section 15), avec role='portier'.
--
-- Sécurité pensée pour donner au portier le MINIMUM de droits possible :
-- il ne lit jamais "eleves" ni "classes.titulaire_id" ni "enseignants" —
-- seulement une vue "eleves_portier_lecture" (nom/prénom/classe, rien de
-- plus : pas de téléphone parent, pas de date de naissance...). Résoudre
-- "quel enseignant prévenir" se fait uniquement CÔTÉ SERVEUR, via un
-- trigger "security definer" — jamais le client portier n'a besoin de
-- savoir qui est le titulaire d'une classe.
-- =====================================================================
alter type role_utilisateur add value if not exists 'portier';

create or replace function est_portier() returns boolean
language sql stable security definer set search_path = public as
$$ select mon_role() = 'portier' $$;

create or replace view eleves_portier_lecture as
select id, prenom, nom, classe_id, matricule, statut
from eleves
where ecole_id = mon_ecole_id() and statut = 'Actif';
grant select on eleves_portier_lecture to authenticated;

create table if not exists notifications_portier (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  eleve_id uuid references eleves(id) on delete set null,
  eleve_nom text not null default '',
  classe_id text references classes(id) on delete set null,
  vue boolean not null default false,
  created_at timestamptz default now(),
  created_by uuid references auth.users(id) on delete set null default auth.uid()
);
alter table notifications_portier enable row level security;

-- Rempli ecole_id/eleve_nom/classe_id CÔTÉ SERVEUR à partir du seul
-- eleve_id fourni par le portier — celui-ci n'a donc jamais accès en
-- lecture à la fiche élève complète ni à la table classes/enseignants
-- pour accomplir sa tâche.
--
-- Le "bon" enseignant à prévenir n'est PAS résolu à l'écriture (pas de
-- colonne enseignant_id) : "classes.titulaire_id" n'étant pas toujours
-- renseigné en pratique, la notification est plutôt visible par TOUT
-- enseignant dont classes_assignees contient la classe de l'élève — même
-- mécanisme déjà utilisé partout ailleurs (notes, présences, mes_classes()).
create or replace function remplir_notification_portier() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_eleve record;
begin
  select id, nom, prenom, classe_id, ecole_id into v_eleve from eleves where id = new.eleve_id;
  if v_eleve is null or v_eleve.ecole_id <> mon_ecole_id() then
    raise exception 'Élève introuvable dans votre école';
  end if;
  new.ecole_id := v_eleve.ecole_id;
  new.eleve_nom := v_eleve.prenom || ' ' || v_eleve.nom;
  new.classe_id := v_eleve.classe_id;
  new.vue := false;
  return new;
end;
$$;
drop trigger if exists avant_insertion_notification_portier on notifications_portier;
create trigger avant_insertion_notification_portier
  before insert on notifications_portier
  for each row execute function remplir_notification_portier();

create policy "creation notifications_portier" on notifications_portier for insert
  with check (est_portier());
create policy "lecture notifications_portier enseignant" on notifications_portier for select
  using (mon_role() = 'enseignant' and (mon_enseignant_id() is null or classe_id = any(mes_classes())));
create policy "maj notifications_portier enseignant" on notifications_portier for update
  using (mon_role() = 'enseignant' and (mon_enseignant_id() is null or classe_id = any(mes_classes())))
  with check (mon_role() = 'enseignant' and (mon_enseignant_id() is null or classe_id = any(mes_classes())));
create policy "lecture notifications_portier personnel" on notifications_portier for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 37. REMPLISSAGE INTELLIGENT DES FORMULAIRES — photo/vocal → pré-
-- remplissage IA (2026-09-30). Voir supabase/functions/smart-fill/
-- index.ts pour la logique (jamais de stockage de l'image/audio, jamais
-- de policy insert cliente sur la table de journalisation — uniquement
-- la fonction Edge, clé service_role).
-- =====================================================================
alter table ecoles add column if not exists limite_remplissage_mensuelle integer not null default 100;

create table if not exists usage_remplissage_intelligent (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  utilisateur_id uuid references auth.users(id) on delete set null default auth.uid(),
  formulaire text not null,
  type_source text not null check (type_source in ('photo','audio')),
  created_at timestamptz default now()
);
alter table usage_remplissage_intelligent enable row level security;
create policy "lecture usage_remplissage" on usage_remplissage_intelligent for select
  using (ecole_id = mon_ecole_id() and est_admin());

-- =====================================================================
-- 38. BULLES — Notifications / Messages / Suggestions (2026-09-30)
-- 3 icônes dans la barre du haut (personnel ET parent) :
--   - Notifications : tout ce qui est généré AUTOMATIQUEMENT (déjà
--     existant : messages/annonces_horaires_envoyees/notifications_portier,
--     simplement regroupés dans un seul menu au lieu de panneaux séparés).
--   - Messages : écrits par une PERSONNE (le personnel administratif
--     écrit à un parent ou à un enseignant) — nouvelle table.
--   - Suggestions : n'importe qui (parent, enseignant, personnel) peut
--     en envoyer une ; seuls Direction/Fondation les consultent.
-- =====================================================================
create table if not exists messages_internes (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  auteur_nom text default '',
  destinataire_type text not null check (destinataire_type in ('parent','enseignant')),
  eleve_id uuid references eleves(id) on delete cascade,
  enseignant_id uuid references enseignants(id) on delete cascade,
  contenu text not null,
  lu boolean not null default false,
  created_at timestamptz default now()
);
alter table messages_internes enable row level security;
create policy "creation messages_internes" on messages_internes for insert
  with check (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "lecture messages_internes personnel" on messages_internes for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());
create policy "lecture messages_internes parent" on messages_internes for select
  using (
    destinataire_type = 'parent' and est_parent() and exists (
      select 1 from parents_eleves pe where pe.eleve_id = messages_internes.eleve_id and pe.parent_profile_id = auth.uid()
    )
  );
create policy "maj messages_internes parent" on messages_internes for update
  using (
    destinataire_type = 'parent' and est_parent() and exists (
      select 1 from parents_eleves pe where pe.eleve_id = messages_internes.eleve_id and pe.parent_profile_id = auth.uid()
    )
  )
  with check (
    destinataire_type = 'parent' and est_parent() and exists (
      select 1 from parents_eleves pe where pe.eleve_id = messages_internes.eleve_id and pe.parent_profile_id = auth.uid()
    )
  );
create policy "lecture messages_internes enseignant" on messages_internes for select
  using (
    destinataire_type = 'enseignant' and mon_role() = 'enseignant'
    and (mon_enseignant_id() is null or enseignant_id = mon_enseignant_id())
  );
create policy "maj messages_internes enseignant" on messages_internes for update
  using (
    destinataire_type = 'enseignant' and mon_role() = 'enseignant'
    and (mon_enseignant_id() is null or enseignant_id = mon_enseignant_id())
  )
  with check (
    destinataire_type = 'enseignant' and mon_role() = 'enseignant'
    and (mon_enseignant_id() is null or enseignant_id = mon_enseignant_id())
  );

create table if not exists suggestions (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  auteur_nom text default '',
  auteur_role text default '',
  contenu text not null,
  lu boolean not null default false,
  created_at timestamptz default now()
);
alter table suggestions enable row level security;
create policy "creation suggestions" on suggestions for insert
  with check (ecole_id = mon_ecole_id());
create policy "lecture suggestions" on suggestions for select
  using (ecole_id = mon_ecole_id() and est_admin());
create policy "maj suggestions" on suggestions for update
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

-- =====================================================================
-- 39. POINTAGE ENSEIGNANT PAR LIEN GPS (2026-09-30)
-- Complément au pointage par badge QR existant (enregistrer-pointage) :
-- l'enseignant clique un lien personnel reçu par SMS (pas de connexion à
-- l'appli), autorise sa position, et son arrivée/départ est validé selon
-- la distance à l'école. Voir supabase/functions/generer-lien-pointage/
-- et supabase/functions/valider-pointage-gps/.
-- =====================================================================
alter table ecoles add column if not exists geofence_latitude double precision;
alter table ecoles add column if not exists geofence_longitude double precision;
alter table ecoles add column if not exists geofence_rayon_metres integer not null default 100;

create table if not exists liens_pointage_gps (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  enseignant_id uuid not null references enseignants(id) on delete cascade,
  token text not null unique default encode(gen_random_bytes(24), 'hex'),
  action text not null check (action in ('arrivee','depart')),
  expire_at timestamptz not null,
  utilise_at timestamptz,
  created_at timestamptz default now(),
  created_by uuid references auth.users(id) on delete set null default auth.uid()
);
alter table liens_pointage_gps enable row level security;
create policy "gestion liens_pointage_gps" on liens_pointage_gps for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());
-- Aucune policy publique : la validation se fait uniquement via la
-- fonction Edge "valider-pointage-gps" (service_role) — l'enseignant qui
-- clique le lien n'est jamais connecté à l'application.

create table if not exists pointages_gps (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  enseignant_id uuid not null references enseignants(id) on delete cascade,
  lien_id uuid references liens_pointage_gps(id) on delete set null,
  action text not null check (action in ('arrivee','depart')),
  date date not null, heure time not null,
  latitude double precision not null, longitude double precision not null,
  precision_metres numeric, distance_metres numeric,
  adresse_approx text,
  statut text not null check (statut in ('dans_etablissement','hors_etablissement','a_verifier')),
  created_at timestamptz default now()
);
alter table pointages_gps enable row level security;
create policy "lecture pointages_gps" on pointages_gps for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 40. AUDIT SÉCURITÉ — correctifs RLS (2026-10-01)
-- Revue générale des policies RLS de toute l'appli. Deux trouvailles
-- corrigées ici (les autres points de l'audit, plus spécifiques —
-- restriction de rôle sur la fonction Edge notifier-absence-eleve,
-- suppression de la fonction envoyer-sms non utilisée — sont décrits
-- dans leurs fichiers respectifs).
-- =====================================================================

-- "lecture profils" laissait n'importe quel compte (enseignant, parent,
-- portier) lire la liste complète des noms/rôles de TOUTE l'école — y
-- compris les parents et enseignants d'autres classes que les siennes,
-- contournant le cloisonnement par classe (mes_classes()) appliqué
-- partout ailleurs dans ce schéma. Seul le personnel administratif
-- (qui gère les liens compte-parent/compte-enseignant) et le
-- propriétaire de son propre profil en ont réellement besoin.
drop policy if exists "lecture profils" on profiles;
create policy "lecture profils" on profiles for select
  using (id = auth.uid() or (ecole_id = mon_ecole_id() and est_perso_admin()));

-- "creation messages" ne vérifiait que l'école, pas le rôle — n'importe
-- quel compte authentifié (y compris un parent) pouvait insérer une
-- fausse ligne dans le journal de messages de sa propre école. En
-- pratique seule une fonction Edge (clé service_role, qui contourne déjà
-- RLS) écrit dans cette table ; on restreint quand même côté RLS, par
-- cohérence avec "messages_internes" et pour empêcher un usage direct de
-- l'API par un compte non-admin.
drop policy if exists "creation messages" on messages;
create policy "creation messages" on messages for insert
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 41. AUTO-INSCRIPTION PARENT / PORTIER VIA RÉSEAU SOCIAL (2026-10-09)
-- =====================================================================
-- Un parent ou un portier se connecte avec Google (applications dédiées
-- parent.html / portier.html) : Supabase crée un compte SANS profil, donc
-- sans aucun accès. Il dépose ici une demande ; seul le personnel de son
-- école peut l'approuver (création du profil + lien avec l'enfant pour un
-- parent). Jamais d'accès aux données avant cette validation.
create table if not exists demandes_acces (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  role_demande text not null check (role_demande in ('parent','portier')),
  nom text not null default '',
  email text default (auth.jwt() ->> 'email'),
  message text default '',
  statut text not null default 'en_attente' check (statut in ('en_attente','approuvee','refusee')),
  created_at timestamptz default now(),
  traite_par uuid references auth.users(id) on delete set null,
  unique (user_id, ecole_id, role_demande)
);
alter table demandes_acces enable row level security;

create policy "creation demande acces" on demandes_acces for insert
  with check (
    user_id = auth.uid() and statut = 'en_attente'
    and not exists (select 1 from profiles p where p.id = auth.uid())
  );
create policy "lecture demandes acces" on demandes_acces for select
  using (user_id = auth.uid() or (ecole_id = mon_ecole_id() and est_perso_admin()));
-- Pas de policy update/delete : tout passe par traiter_demande_acces().

create or replace function traiter_demande_acces(p_id uuid, p_approuver boolean, p_eleve_ids uuid[] default '{}')
returns void language plpgsql security definer set search_path = public as $$
declare d demandes_acces%rowtype; e uuid;
begin
  select * into d from demandes_acces where id = p_id for update;
  if not found or d.ecole_id is distinct from mon_ecole_id() or not est_perso_admin() then
    raise exception 'Demande introuvable ou accès refusé';
  end if;
  if d.statut <> 'en_attente' then raise exception 'Demande déjà traitée'; end if;
  if not p_approuver then
    update demandes_acces set statut='refusee', traite_par=auth.uid() where id=p_id;
    return;
  end if;
  if d.role_demande = 'portier' and not est_admin() then
    raise exception 'Seule la direction peut approuver un portier';
  end if;
  if d.role_demande = 'parent' and coalesce(array_length(p_eleve_ids,1),0) = 0 then
    raise exception 'Choisissez au moins un enfant pour ce parent';
  end if;
  if exists (select 1 from profiles where id = d.user_id) then
    raise exception 'Ce compte a déjà un profil';
  end if;
  insert into profiles (id, ecole_id, role, nom_complet)
    values (d.user_id, d.ecole_id, d.role_demande::role_utilisateur, d.nom);
  if d.role_demande = 'parent' then
    foreach e in array p_eleve_ids loop
      if not exists (select 1 from eleves where id = e and ecole_id = d.ecole_id) then
        raise exception 'Élève invalide';
      end if;
      insert into parents_eleves (ecole_id, parent_profile_id, eleve_id) values (d.ecole_id, d.user_id, e);
    end loop;
  end if;
  update demandes_acces set statut='approuvee', traite_par=auth.uid() where id=p_id;
end $$;
revoke all on function traiter_demande_acces(uuid,boolean,uuid[]) from public, anon;
grant execute on function traiter_demande_acces(uuid,boolean,uuid[]) to authenticated;

-- =====================================================================
-- 42. COMPTABILITÉ — le secrétariat ne gère plus que la scolarité (2026-10-10)
-- =====================================================================
-- Décision de la direction : le secrétariat garde les paiements de scolarité,
-- les reçus, les activités et la boutique. Salaires, dépenses, budget et
-- journal d'audit sont réservés à Direction/Fondation — dans la base, pas
-- seulement à l'écran (cohérent avec la politique de confidentialité :
-- « données de paie : direction uniquement »).
drop policy if exists "acces paiements_salaires" on paiements_salaires;
create policy "acces paiements_salaires" on paiements_salaires for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

drop policy if exists "acces depenses" on depenses;
create policy "acces depenses" on depenses for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

drop policy if exists "acces personnel_autre" on personnel_autre;
create policy "acces personnel_autre" on personnel_autre for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

-- Salaire des enseignants : masqué pour tout compte non admin dans la vue
-- de lecture, et impossible à modifier par le secrétariat (le trigger
-- conserve l'ancienne valeur, ou 0 à la création).
create or replace view enseignants_lecture as
select
  id, ecole_id, matricule, nom, prenom, sexe,
  case when est_perso_admin() then telephone else null end as telephone,
  case when est_perso_admin() then email else null end as email,
  classes_assignees, matieres, date_embauche, statut,
  case when est_admin() then salaire_mensuel else null end as salaire_mensuel,
  case when est_perso_admin() then qr_token else null end as qr_token
from enseignants
where ecole_id = mon_ecole_id() or developpeur_a_acces(ecole_id);

create or replace function proteger_salaire_enseignant() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or est_admin() or mon_role() = 'developpeur' then return new; end if;
  if tg_op = 'INSERT' then new.salaire_mensuel := 0;
  else new.salaire_mensuel := old.salaire_mensuel; end if;
  return new;
end $$;
drop trigger if exists trg_proteger_salaire_enseignant on enseignants;
create trigger trg_proteger_salaire_enseignant before insert or update on enseignants
  for each row execute function proteger_salaire_enseignant();

-- =====================================================================
-- 43. PRÉSENCES VISIBLES PAR LE PARENT — ses enfants uniquement (2026-10-11)
-- =====================================================================
-- Accord de Vehi Zoh Junior (refonte motion design, Lot 4) : la fiche
-- enfant de la console parent affiche « la présence de la semaine ».
-- Lecture SEULE, limitée aux enfants reliés à ce parent (parents_eleves) ;
-- aucune écriture, aucune autre classe, aucun autre élève.
drop policy if exists "lecture presences_eleves parent" on presences_eleves;
create policy "lecture presences_eleves parent" on presences_eleves for select
  using (
    est_parent() and exists (
      select 1 from parents_eleves pe
      where pe.eleve_id = presences_eleves.eleve_id
        and pe.parent_profile_id = auth.uid()
    )
  );

-- =====================================================================
-- 44. APPLAUDISSEMENTS DU TABLEAU D'HONNEUR (2026-10-11)
-- =====================================================================
-- Demande de Vehi Zoh Junior : bouton « Applaudir » de la console parent.
-- Un seul applaudissement par parent et par lauréat (catégorie + nom affiché).
-- Aucun accès direct à la table : tout passe par deux fonctions qui ne
-- révèlent jamais QUI a applaudi (seulement le total et « moi oui/non »).
create table if not exists applaudissements_honneur (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  categorie text not null check (categorie in ('eleve','enseignant')),
  nom_cle text not null,
  parent_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz default now(),
  unique (ecole_id, categorie, nom_cle, parent_id)
);
alter table applaudissements_honneur enable row level security;
-- (aucune policy : lecture et écriture uniquement via les fonctions ci-dessous)

create or replace function applaudir_honneur(p_categorie text, p_nom text)
returns integer language plpgsql security definer set search_path = public as $$
declare cle text := lower(btrim(p_nom)); total integer;
begin
  if not est_parent() then raise exception 'Réservé aux parents'; end if;
  if not exists (select 1 from tableau_honneur t where t.ecole_id = mon_ecole_id()
                 and t.categorie = p_categorie and lower(btrim(t.nom_affiche)) = cle and cle <> '') then
    raise exception 'Lauréat introuvable';
  end if;
  insert into applaudissements_honneur (ecole_id, categorie, nom_cle, parent_id)
    values (mon_ecole_id(), p_categorie, cle, auth.uid())
    on conflict (ecole_id, categorie, nom_cle, parent_id) do nothing;
  select count(*) into total from applaudissements_honneur
    where ecole_id = mon_ecole_id() and categorie = p_categorie and nom_cle = cle;
  return total;
end $$;

create or replace function compter_applaudissements()
returns table (categorie text, nom_cle text, total integer, moi boolean)
language sql stable security definer set search_path = public as $$
  select a.categorie, a.nom_cle, count(*)::integer, bool_or(a.parent_id = auth.uid())
  from applaudissements_honneur a
  where a.ecole_id = mon_ecole_id()
  group by a.categorie, a.nom_cle
$$;

revoke all on function applaudir_honneur(text, text) from public, anon;
revoke all on function compter_applaudissements() from public, anon;
grant execute on function applaudir_honneur(text, text) to authenticated;
grant execute on function compter_applaudissements() to authenticated;

-- =====================================================================
-- 45. RÈGLE ANTI-DOUBLON DES MATRICULES (2026-10-11)
-- =====================================================================
-- Demande de Vehi Zoh Junior, après la correction du calcul des matricules
-- et la renumérotation du doublon EL-0005. Dans une même école, deux élèves
-- (ou deux enseignants) ne peuvent plus avoir le même matricule. Le nom
-- de chaque contrainte est reconnu par l'application pour réessayer avec
-- le numéro suivant (voir prochainMatricule dans app.js).
alter table eleves drop constraint if exists eleves_matricule_unique_par_ecole;
alter table eleves add constraint eleves_matricule_unique_par_ecole unique (ecole_id, matricule);
alter table enseignants drop constraint if exists enseignants_matricule_unique_par_ecole;
alter table enseignants add constraint enseignants_matricule_unique_par_ecole unique (ecole_id, matricule);

-- =====================================================================
-- 46. SALAIRES DES ENSEIGNANTS DANS UNE TABLE À PART (2026-10-11)
-- =====================================================================
-- Accord de Vehi Zoh Junior (« oui, déplace les salaires »). Jusqu'ici le
-- salaire restait dans la table "enseignants", que le secrétariat peut
-- lire directement (l'écran le masquait, pas la base). Il est désormais
-- rangé dans "salaires_enseignants", réservée à Direction/Fondation.
-- La colonne enseignants.salaire_mensuel reste (pour ne rien casser) mais
-- vaut toujours 0 : le déclencheur déplace la valeur saisie par
-- Direction/Fondation vers la nouvelle table.
create table if not exists salaires_enseignants (
  enseignant_id uuid primary key references enseignants(id) on delete cascade deferrable initially deferred,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  salaire_mensuel numeric not null default 0,
  updated_at timestamptz default now()
);
-- Lien vérifié en fin d'enregistrement : à la création d'un enseignant, le
-- salaire est rangé (par le déclencheur) juste avant la fiche elle-même.
alter table salaires_enseignants drop constraint if exists salaires_enseignants_enseignant_id_fkey;
alter table salaires_enseignants add constraint salaires_enseignants_enseignant_id_fkey
  foreign key (enseignant_id) references enseignants(id) on delete cascade deferrable initially deferred;
alter table salaires_enseignants enable row level security;
drop policy if exists "acces salaires_enseignants" on salaires_enseignants;
create policy "acces salaires_enseignants" on salaires_enseignants for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

-- Reprise des salaires existants
insert into salaires_enseignants (enseignant_id, ecole_id, salaire_mensuel)
select id, ecole_id, salaire_mensuel from enseignants where coalesce(salaire_mensuel, 0) <> 0
on conflict (enseignant_id) do update set salaire_mensuel = excluded.salaire_mensuel, updated_at = now();

create or replace function proteger_salaire_enseignant() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Seule Direction/Fondation (ou la maintenance) peut fixer un salaire ;
  -- la valeur part dans la table à part. 0 = « non fourni » (un salaire à
  -- 0 est effacé par l'application directement dans salaires_enseignants).
  if (auth.uid() is null or est_admin()) and coalesce(new.salaire_mensuel, 0) <> 0 then
    insert into salaires_enseignants (enseignant_id, ecole_id, salaire_mensuel)
    values (new.id, new.ecole_id, new.salaire_mensuel)
    on conflict (enseignant_id) do update set salaire_mensuel = excluded.salaire_mensuel, updated_at = now();
  end if;
  new.salaire_mensuel := 0;
  return new;
end $$;
-- (le déclencheur trg_proteger_salaire_enseignant existe depuis la section 42)

update enseignants set salaire_mensuel = 0 where coalesce(salaire_mensuel, 0) <> 0;

create or replace view enseignants_lecture as
select
  e.id, e.ecole_id, e.matricule, e.nom, e.prenom, e.sexe,
  case when est_perso_admin() then e.telephone else null end as telephone,
  case when est_perso_admin() then e.email else null end as email,
  e.classes_assignees, e.matieres, e.date_embauche, e.statut,
  case when est_admin() then coalesce((select s.salaire_mensuel from salaires_enseignants s where s.enseignant_id = e.id), 0) else null end as salaire_mensuel,
  case when est_perso_admin() then e.qr_token else null end as qr_token
from enseignants e
where e.ecole_id = mon_ecole_id() or developpeur_a_acces(e.ecole_id);

-- =====================================================================
-- 47. PAIEMENT EN LIGNE — DURCISSEMENT AVANT ACTIVATION (2026-10-11)
-- =====================================================================
-- Accord de Vehi Zoh Junior. Avant que la première école active le
-- paiement Mobile Money :
-- 1) Les clés PayDunya ne sont plus lisibles par AUCUN compte, même
--    Direction/Fondation/Développeur : seules les fonctions serveur les
--    utilisent. La configuration se fait par la fonction
--    configurer-paiement-en-ligne (Console Développeur) ; l'application
--    lit seulement la vue paiement_en_ligne_config_lecture (sans les clés).
drop policy if exists "gestion paiement_en_ligne_config" on paiement_en_ligne_config;
drop policy if exists "acces support developpeur" on paiement_en_ligne_config;
-- 2) Les tentatives de paiement ne sont créées que par la fonction
--    initier-paiement-en-ligne (jamais directement depuis un navigateur).
drop policy if exists "creation paiements_en_ligne" on paiements_en_ligne;
-- 3) Une facture PayDunya ne peut correspondre qu'à une seule tentative.
create unique index if not exists paiements_en_ligne_reference_unique
  on paiements_en_ligne(reference_prestataire) where reference_prestataire <> '';

-- =====================================================================
-- 48. CONTRÔLE DE SÉCURITÉ COMPLET (2026-10-11)
-- =====================================================================
-- Accord de Vehi Zoh Junior. Bilan de l'analyse Supabase (« advisors ») :
-- - Vues « security definer » (8) : voulues. Elles masquent des colonnes
--   (téléphone, salaire, clés) et filtrent par école. Vérifié avec la clé
--   publique, sans connexion : seules ecoles_vitrine, tableau_honneur_public
--   et actualites_affichage_public renvoient des données (écran d'affichage
--   et page de connexion), comme prévu.
-- - Fonctions d'aide (mon_ecole_id, est_admin…) : ont toutes un search_path
--   fixe ; sans connexion elles renvoient null/false. Gardées exécutables car
--   les règles RLS les appellent.
-- - Fonctions de déclenchement : jamais utiles en appel direct → retirées
--   aux comptes (un déclencheur fonctionne sans ce droit).
revoke execute on function proteger_salaire_enseignant() from public, anon, authenticated;
revoke execute on function remplir_notification_portier() from public, anon, authenticated;

-- =====================================================================
-- 49. OBJETS PERDUS — signalés par les parents (2026-10-12)
-- =====================================================================
-- Demande de Vehi Zoh Junior : dans la console parent, un espace « Objets
-- perdus » où le parent signale une affaire de son enfant perdue à l'école
-- (constatée à la maison). Le secrétariat / la direction répond : retrouvé,
-- non retrouvé, rendu.
create table if not exists objets_perdus (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  parent_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  parent_nom text not null default '',
  eleve_id uuid not null references eleves(id) on delete cascade,
  objet text not null check (char_length(objet) between 2 and 200),
  description text not null default '' check (char_length(description) <= 1000),
  date_constat date not null default current_date,
  statut text not null default 'signale' check (statut in ('signale','retrouve','non_retrouve','rendu')),
  reponse_ecole text not null default '' check (char_length(reponse_ecole) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists objets_perdus_ecole_idx on objets_perdus(ecole_id, created_at desc);
alter table objets_perdus enable row level security;

-- Le parent déclare, uniquement pour un de SES enfants, et sans pouvoir
-- fixer lui-même le statut ni la réponse de l'école.
drop policy if exists "creation objets_perdus parent" on objets_perdus;
create policy "creation objets_perdus parent" on objets_perdus for insert
  with check (
    ecole_id = mon_ecole_id() and est_parent() and parent_id = auth.uid()
    and statut = 'signale' and reponse_ecole = ''
    and exists (select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = objets_perdus.eleve_id)
  );
drop policy if exists "lecture objets_perdus parent" on objets_perdus;
create policy "lecture objets_perdus parent" on objets_perdus for select
  using (parent_id = auth.uid());
-- Secrétariat / Direction / Fondation : voient et répondent.
drop policy if exists "gestion objets_perdus personnel" on objets_perdus;
create policy "gestion objets_perdus personnel" on objets_perdus for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());
drop policy if exists "maj objets_perdus personnel" on objets_perdus;
create policy "maj objets_perdus personnel" on objets_perdus for update
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 50. ANNONCES HORAIRES « INTELLIGENTES » (2026-10-12)
-- =====================================================================
-- Demande de Vehi Zoh Junior. Les colonnes de horaires_annonces contiennent
-- désormais l'HEURE RÉELLE de chaque moment (début, pause…) ; la fonction
-- annoncer-horaires prévient les parents « avance_minutes » AVANT (15 min).
-- Nouveautés : pause de 10h, cours de renforcement (élèves cochés), jours
-- de classe, suspension pendant les vacances.
alter table horaires_annonces add column if not exists pause_matin_primaire time default '10:00';
alter table horaires_annonces add column if not exists pause_matin_maternelle time default '10:00';
alter table horaires_annonces add column if not exists renforcement_fin time default '17:00';
alter table horaires_annonces add column if not exists avance_minutes integer not null default 15;
alter table horaires_annonces add column if not exists jours_cours integer[] not null default '{1,2,3,4,5}';
alter table horaires_annonces add column if not exists suspendu_jusquau date;
alter table horaires_annonces drop constraint if exists horaires_annonces_avance_check;
alter table horaires_annonces add constraint horaires_annonces_avance_check check (avance_minutes between 0 and 60);

alter table horaires_annonces alter column matin_debut_primaire set default '07:30';
alter table horaires_annonces alter column matin_debut_maternelle set default '08:00';
alter table horaires_annonces alter column midi_pause_primaire set default '12:00';
alter table horaires_annonces alter column midi_pause_maternelle set default '11:00';
alter table horaires_annonces alter column apresmidi_debut_primaire set default '14:00';
alter table horaires_annonces alter column apresmidi_debut_maternelle set default '14:00';
alter table horaires_annonces alter column apresmidi_fin_primaire set default '16:00';
alter table horaires_annonces alter column apresmidi_fin_maternelle set default '16:00';

-- Horaires réels de SUCCESS KIDS (consignes de Vehi Zoh Junior)
update horaires_annonces set
  matin_debut_primaire = '07:30', matin_debut_maternelle = '08:00',
  pause_matin_primaire = '10:00', pause_matin_maternelle = '10:00',
  midi_pause_primaire = '12:00', midi_pause_maternelle = '11:00',
  apresmidi_debut_primaire = '14:00', apresmidi_debut_maternelle = '14:00',
  apresmidi_fin_primaire = '16:00', apresmidi_fin_maternelle = '16:00',
  renforcement_fin = '17:00', avance_minutes = 15, jours_cours = '{1,2,3,4,5}'
where ecole_id = (select id from ecoles where nom_ecole ilike '%SUCCESS KIDS%');

-- Élèves inscrits au cours de renforcement (cochés sur leur fiche)
alter table eleves add column if not exists renforcement boolean not null default false;

-- Annonces : nouvelles fonctions + ciblage d'élèves précis (renforcement)
alter table annonces_horaires_envoyees drop constraint if exists annonces_horaires_envoyees_fonction_check;
alter table annonces_horaires_envoyees add constraint annonces_horaires_envoyees_fonction_check
  check (fonction in ('matin_debut','pause_matin','midi_pause','apresmidi_debut','apresmidi_fin','renforcement_debut','renforcement_fin'));
-- eleve_ids : seulement les parents de ces élèves ; eleve_ids_exclus : tous sauf eux
alter table annonces_horaires_envoyees add column if not exists eleve_ids uuid[];
alter table annonces_horaires_envoyees add column if not exists eleve_ids_exclus uuid[];

drop policy if exists "lecture annonces_horaires parent" on annonces_horaires_envoyees;
create policy "lecture annonces_horaires parent" on annonces_horaires_envoyees for select using (
  est_parent() and exists (
    select 1 from parents_eleves pe
    join eleves e on e.id = pe.eleve_id
    join classes c on c.id = e.classe_id
    where pe.parent_profile_id = auth.uid()
      and pe.ecole_id = annonces_horaires_envoyees.ecole_id
      and (
        (annonces_horaires_envoyees.cycle = 'maternelle' and c.cycle in ('Garderie','Maternelle')) or
        (annonces_horaires_envoyees.cycle = 'primaire' and c.cycle = 'Primaire')
      )
      and (annonces_horaires_envoyees.eleve_ids is null or e.id = any(annonces_horaires_envoyees.eleve_ids))
      and (annonces_horaires_envoyees.eleve_ids_exclus is null or not (e.id = any(annonces_horaires_envoyees.eleve_ids_exclus)))
  )
);

-- =====================================================================
-- 51. MODULE « COURS DE RENFORCEMENT » (2026-10-12)
-- =====================================================================
-- Demande de Vehi Zoh Junior. Jours où le renforcement a lieu (lundi = 1
-- … dimanche = 7) : les jours sans renforcement, les parents des élèves
-- inscrits reçoivent l'annonce normale de fin des cours.
alter table horaires_annonces add column if not exists jours_renforcement integer[] not null default '{1,2,3,4,5}';

-- =====================================================================
-- 52. NOTIFICATIONS PUSH (2026-10-12)
-- =====================================================================
-- Demande de Vehi Zoh Junior : les parents reçoivent les annonces et
-- messages même application fermée. Chaque téléphone qui accepte les
-- notifications enregistre ici son « abonnement » (adresse du service de
-- notification du téléphone + clés de chiffrement propres à ce téléphone).
-- Les clés VAPID de l'école (secrets VAPID_*) ne sont jamais dans la base.
create table if not exists push_abonnements (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  appareil text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists push_abonnements_user_idx on push_abonnements(user_id);
alter table push_abonnements enable row level security;
-- Chacun gère uniquement les abonnements de ses propres téléphones
drop policy if exists "push abonnements propres" on push_abonnements;
create policy "push abonnements propres" on push_abonnements for all
  using (user_id = auth.uid())
  with check (user_id = auth.uid() and ecole_id = mon_ecole_id());

-- Un téléphone = un seul compte destinataire : si le téléphone change de
-- compte, l'ancien abonnement (d'un autre compte) est remplacé.
create or replace function enregistrer_abonnement_push(p_endpoint text, p_p256dh text, p_auth text, p_appareil text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or mon_ecole_id() is null then raise exception 'Non authentifié'; end if;
  if p_endpoint !~ '^https://' or char_length(p_endpoint) > 1000 then raise exception 'Abonnement invalide'; end if;
  delete from push_abonnements where endpoint = p_endpoint;
  insert into push_abonnements (ecole_id, user_id, endpoint, p256dh, auth, appareil)
  values (mon_ecole_id(), auth.uid(), p_endpoint, left(p_p256dh, 200), left(p_auth, 100), left(coalesce(p_appareil, ''), 160));
end $$;
revoke all on function enregistrer_abonnement_push(text, text, text, text) from public, anon;
grant execute on function enregistrer_abonnement_push(text, text, text, text) to authenticated;

-- =====================================================================
-- 53. ABSENCES SIGNALÉES À L'AVANCE PAR LE PARENT (2026-10-12)
-- =====================================================================
-- Le parent prévient depuis son application (maladie, rendez-vous…) ; à
-- l'appel, l'enseignant / le secrétariat voit l'absence prévue, la saisie
-- est pré-remplie et le parent ne reçoit pas d'alerte inutile.
create table if not exists absences_signalees (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  parent_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  parent_nom text not null default '',
  eleve_id uuid not null references eleves(id) on delete cascade,
  date_debut date not null,
  date_fin date not null,
  motif text not null check (char_length(motif) between 2 and 60),
  commentaire text not null default '' check (char_length(commentaire) <= 500),
  created_at timestamptz not null default now(),
  check (date_fin >= date_debut and date_fin <= date_debut + 60)
);
create index if not exists absences_signalees_idx on absences_signalees(ecole_id, date_debut, date_fin);
alter table absences_signalees enable row level security;

drop policy if exists "creation absences_signalees parent" on absences_signalees;
create policy "creation absences_signalees parent" on absences_signalees for insert
  with check (
    ecole_id = mon_ecole_id() and est_parent() and parent_id = auth.uid()
    and date_debut >= current_date - 1
    and exists (select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = absences_signalees.eleve_id)
  );
drop policy if exists "lecture absences_signalees parent" on absences_signalees;
create policy "lecture absences_signalees parent" on absences_signalees for select
  using (parent_id = auth.uid());
-- Le parent peut annuler son signalement (enfant finalement présent)
drop policy if exists "suppression absences_signalees parent" on absences_signalees;
create policy "suppression absences_signalees parent" on absences_signalees for delete
  using (parent_id = auth.uid());
drop policy if exists "lecture absences_signalees personnel" on absences_signalees;
create policy "lecture absences_signalees personnel" on absences_signalees for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());
-- L'enseignant voit celles des élèves de ses classes (comme pour l'appel)
drop policy if exists "lecture absences_signalees enseignant" on absences_signalees;
create policy "lecture absences_signalees enseignant" on absences_signalees for select
  using (ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and (
    mon_enseignant_id() is null or exists (
      select 1 from eleves e where e.id = absences_signalees.eleve_id and e.classe_id = any(mes_classes()))));

-- =====================================================================
-- 54. VIE DE L'ÉCOLE — photos et vidéos des événements (2026-10-13)
-- =====================================================================
-- Demande de Vehi Zoh Junior : un fil « comme un réseau social » dans la
-- console parent (publications, photos, vidéos, J'aime / Bravo,
-- commentaires). Les photos d'enfants restent PRIVÉES : stockage non
-- public, lisible seulement par les comptes de l'école.
create table if not exists publications (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  auteur_nom text not null default '',
  titre text not null check (char_length(titre) between 2 and 150),
  texte text not null default '' check (char_length(texte) <= 3000),
  date_evenement date,
  classe_ids text[],                       -- null = toute l'école
  created_at timestamptz not null default now()
);
create index if not exists publications_ecole_idx on publications(ecole_id, created_at desc);

create table if not exists publication_medias (
  id uuid primary key default gen_random_uuid(),
  publication_id uuid not null references publications(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  type text not null check (type in ('photo','video','youtube')),
  chemin text not null check (char_length(chemin) <= 500),   -- chemin dans le stockage, ou identifiant YouTube
  ordre integer not null default 0
);
create index if not exists publication_medias_pub_idx on publication_medias(publication_id, ordre);

create table if not exists publication_reactions (
  publication_id uuid not null references publications(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  type text not null default 'coeur' check (type in ('coeur','bravo')),
  created_at timestamptz not null default now(),
  primary key (publication_id, user_id, type)
);

create table if not exists publication_commentaires (
  id uuid primary key default gen_random_uuid(),
  publication_id uuid not null references publications(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  auteur_nom text not null default '',
  texte text not null check (char_length(texte) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists publication_commentaires_pub_idx on publication_commentaires(publication_id, created_at);

alter table publications enable row level security;
alter table publication_medias enable row level security;
alter table publication_reactions enable row level security;
alter table publication_commentaires enable row level security;

-- Qui voit une publication : le personnel de l'école ; un parent si elle
-- concerne toute l'école ou la classe d'un de ses enfants.
create or replace function peut_voir_publication(p_ecole uuid, p_classes text[]) returns boolean
language sql stable security definer set search_path = public as $$
  select p_ecole = mon_ecole_id() and (
    mon_role() in ('enseignant','secretariat','direction','fondation')
    or (est_parent() and (p_classes is null or exists (
      select 1 from parents_eleves pe join eleves e on e.id = pe.eleve_id
      where pe.parent_profile_id = auth.uid() and e.classe_id = any(p_classes))))
  )
$$;
revoke all on function peut_voir_publication(uuid, text[]) from public, anon;
grant execute on function peut_voir_publication(uuid, text[]) to authenticated;

drop policy if exists "lecture publications" on publications;
create policy "lecture publications" on publications for select using (peut_voir_publication(ecole_id, classe_ids));
drop policy if exists "gestion publications" on publications;
create policy "gestion publications" on publications for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

drop policy if exists "lecture publication_medias" on publication_medias;
create policy "lecture publication_medias" on publication_medias for select
  using (exists (select 1 from publications p where p.id = publication_medias.publication_id));
drop policy if exists "gestion publication_medias" on publication_medias;
create policy "gestion publication_medias" on publication_medias for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

drop policy if exists "lecture publication_reactions" on publication_reactions;
create policy "lecture publication_reactions" on publication_reactions for select
  using (exists (select 1 from publications p where p.id = publication_reactions.publication_id));
drop policy if exists "ajout publication_reactions" on publication_reactions;
create policy "ajout publication_reactions" on publication_reactions for insert
  with check (user_id = auth.uid() and exists (select 1 from publications p where p.id = publication_reactions.publication_id));
drop policy if exists "retrait publication_reactions" on publication_reactions;
create policy "retrait publication_reactions" on publication_reactions for delete using (user_id = auth.uid());

drop policy if exists "lecture publication_commentaires" on publication_commentaires;
create policy "lecture publication_commentaires" on publication_commentaires for select
  using (exists (select 1 from publications p where p.id = publication_commentaires.publication_id));
drop policy if exists "ajout publication_commentaires" on publication_commentaires;
create policy "ajout publication_commentaires" on publication_commentaires for insert
  with check (user_id = auth.uid() and ecole_id = mon_ecole_id()
    and exists (select 1 from publications p where p.id = publication_commentaires.publication_id));
-- Chacun retire son commentaire ; le personnel administratif modère tout
drop policy if exists "retrait publication_commentaires" on publication_commentaires;
create policy "retrait publication_commentaires" on publication_commentaires for delete
  using (user_id = auth.uid() or (ecole_id = mon_ecole_id() and est_perso_admin()));

-- Stockage privé des photos / vidéos : dossier = identifiant de l'école
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('publications', 'publications', false, 26214400,
  array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime','video/webm'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "publications lecture ecole" on storage.objects;
create policy "publications lecture ecole" on storage.objects for select to authenticated
  using (bucket_id = 'publications' and (storage.foldername(name))[1] = mon_ecole_id()::text);
drop policy if exists "publications ajout personnel" on storage.objects;
create policy "publications ajout personnel" on storage.objects for insert to authenticated
  with check (bucket_id = 'publications' and (storage.foldername(name))[1] = mon_ecole_id()::text and est_perso_admin());
drop policy if exists "publications suppression personnel" on storage.objects;
create policy "publications suppression personnel" on storage.objects for delete to authenticated
  using (bucket_id = 'publications' and (storage.foldername(name))[1] = mon_ecole_id()::text and est_perso_admin());

-- =====================================================================
-- 55. SCOLARITÉ PARAMÉTRABLE PAR CLASSE (2026-10-13)
-- =====================================================================
-- Demande de Vehi Zoh Junior : chaque école cliente paramètre elle-même
-- sa scolarité et ses tranches de paiement, qui varient selon la classe.
-- Une tranche avec classe_id appartient à cette classe ; sans classe_id,
-- elle fait partie de la « grille commune », utilisée par les classes qui
-- n'ont pas leur propre grille.
alter table echeances_scolarite add column if not exists classe_id text references classes(id) on delete cascade;
create index if not exists echeances_scolarite_classe_idx on echeances_scolarite(ecole_id, classe_id, ordre);

-- L'école décide quand montrer la scolarité aux parents (désactivé par défaut)
alter table ecoles add column if not exists scolarite_visible_parents boolean not null default false;

-- Un parent lit les paiements de SES enfants (reçus, reste à payer)
drop policy if exists "lecture paiements_scolarite parent" on paiements_scolarite;
create policy "lecture paiements_scolarite parent" on paiements_scolarite for select
  using (est_parent() and exists (
    select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = paiements_scolarite.eleve_id));

-- =====================================================================
-- 56. SANTÉ DES ÉCOLES — Console Développeur (2026-10-13)
-- =====================================================================
-- Vehi Zoh Junior suit l'usage réel de chaque école cliente. Uniquement
-- des COMPTES (aucun nom, aucune donnée d'élève), et seulement pour le
-- compte développeur.
create or replace function sante_ecoles()
returns table (ecole_id uuid, eleves_actifs int, eleves_relies int, enseignants int, jours_appel_7j int,
               paiements_30j int, publications int, telephones_abonnes int, derniere_activite date)
language plpgsql stable security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  return query
  select e.id,
    (select count(*)::int from eleves el where el.ecole_id = e.id and el.statut = 'Actif'),
    (select count(distinct pe.eleve_id)::int from parents_eleves pe join eleves el on el.id = pe.eleve_id where pe.ecole_id = e.id and el.statut = 'Actif'),
    (select count(*)::int from enseignants t where t.ecole_id = e.id and t.statut = 'Actif'),
    (select count(distinct p.date)::int from presences_eleves p where p.ecole_id = e.id and p.date >= current_date - 7),
    (select count(*)::int from paiements_scolarite ps where ps.ecole_id = e.id and ps.date >= current_date - 30),
    (select count(*)::int from publications pu where pu.ecole_id = e.id),
    (select count(*)::int from push_abonnements pa where pa.ecole_id = e.id),
    greatest(
      (select max(p.date) from presences_eleves p where p.ecole_id = e.id),
      (select max(ps.date) from paiements_scolarite ps where ps.ecole_id = e.id),
      (select max(pu.created_at)::date from publications pu where pu.ecole_id = e.id),
      (select max(m.created_at)::date from messages_internes m where m.ecole_id = e.id),
      (select max(el.date_inscription) from eleves el where el.ecole_id = e.id and el.date_inscription <= current_date)
    )
  from ecoles e;
end $$;
revoke all on function sante_ecoles() from public, anon;
grant execute on function sante_ecoles() to authenticated;

-- =====================================================================
-- 57. RAPPEL « APPEL NON FAIT » (2026-10-13)
-- =====================================================================
-- Si l'appel d'une classe n'est pas enregistré à l'heure du rappel (9h00
-- par défaut), la Direction, le secrétariat et l'enseignant de la classe
-- reçoivent une notification. null = rappel désactivé.
alter table horaires_annonces add column if not exists rappel_appel time default '09:00';
update horaires_annonces set rappel_appel = '09:00' where rappel_appel is null;

-- Trace des rappels envoyés (un seul par école, type et jour) — serveur seulement
create table if not exists rappels_envoyes (
  ecole_id uuid not null references ecoles(id) on delete cascade,
  type text not null,
  date date not null,
  details jsonb,
  created_at timestamptz not null default now(),
  primary key (ecole_id, type, date)
);
alter table rappels_envoyes enable row level security;
drop policy if exists "lecture rappels_envoyes personnel" on rappels_envoyes;
create policy "lecture rappels_envoyes personnel" on rappels_envoyes for select
  using (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 58. RELANCES AUTOMATIQUES DE SCOLARITÉ (2026-10-13)
-- =====================================================================
-- Si l'école l'active (et a rendu la scolarité visible aux parents), les
-- parents d'un élève qui n'a pas réglé une tranche reçoivent un rappel
-- poli 3 jours avant la date limite, le jour même, puis 7 jours après.
-- Une seule fois par élève, tranche et étape (table rappels_envoyes).
alter table ecoles add column if not exists relances_scolarite boolean not null default false;
alter table ecoles add column if not exists heure_relances time not null default '10:00';

-- =====================================================================
-- 59. ENRÔLEMENT DES PARENTS ET DES ENSEIGNANTS (2026-10-13)
-- =====================================================================
-- Demande de Vehi Zoh Junior :
-- - le parent s'enrôle en cochant le nom de son ou ses enfants ;
-- - l'enseignant s'enrôle en écrivant son nom et en cochant sa ou ses
--   classes, puis ne voit QUE ses classes.
-- La direction (ou le secrétariat) valide toujours : sinon n'importe qui
-- pourrait cocher l'enfant d'un autre.
alter table demandes_acces drop constraint if exists demandes_acces_role_demande_check;
alter table demandes_acces add constraint demandes_acces_role_demande_check check (role_demande in ('parent','portier','enseignant'));
alter table demandes_acces add column if not exists eleve_ids uuid[];
alter table demandes_acces add column if not exists classe_ids text[];
alter table demandes_acces add column if not exists telephone text not null default '';

-- Recherche d'un élève pendant l'enrôlement (compte Google connecté, pas
-- encore validé) : au moins 3 lettres, élèves actifs de l'école, 8 réponses
-- au plus, uniquement prénom, nom et classe.
create or replace function rechercher_eleves_demande(p_ecole uuid, p_texte text)
returns table (id uuid, prenom text, nom text, classe text)
language plpgsql stable security definer set search_path = public as $$
declare t text := lower(trim(coalesce(p_texte, '')));
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  if char_length(t) < 3 then return; end if;
  return query
    select e.id, e.prenom, e.nom, c.nom
    from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
    left join classes c on c.id = e.classe_id
    where e.ecole_id = p_ecole and e.statut = 'Actif'
      and (lower(e.nom || ' ' || e.prenom) like '%' || t || '%' or lower(e.prenom || ' ' || e.nom) like '%' || t || '%')
    order by e.nom, e.prenom limit 8;
end $$;
revoke all on function rechercher_eleves_demande(uuid, text) from public, anon;
grant execute on function rechercher_eleves_demande(uuid, text) to authenticated;

-- Liste des classes pour l'enrôlement d'un enseignant (noms seulement)
create or replace function classes_demande(p_ecole uuid)
returns table (id text, nom text)
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  return query select c.id, c.nom from classes c join ecoles ec on ec.id = c.ecole_id and ec.actif where c.ecole_id = p_ecole order by c.nom;
end $$;
revoke all on function classes_demande(uuid) from public, anon;
grant execute on function classes_demande(uuid) to authenticated;

-- Validation : parent (enfants), portier, ENSEIGNANT (classes ; fiche
-- enseignant créée, ou fiche existante reliée)
drop function if exists traiter_demande_acces(uuid, boolean, uuid[]);
create or replace function traiter_demande_acces(p_id uuid, p_approuver boolean, p_eleve_ids uuid[] default '{}',
                                                 p_classe_ids text[] default '{}', p_enseignant_id uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare d demandes_acces%rowtype; e uuid; v_ens uuid; v_mat text; v_prenom text; v_nom text;
begin
  select * into d from demandes_acces where id = p_id for update;
  if not found or d.ecole_id is distinct from mon_ecole_id() or not est_perso_admin() then
    raise exception 'Demande introuvable ou accès refusé';
  end if;
  if d.statut <> 'en_attente' then raise exception 'Demande déjà traitée'; end if;
  if not p_approuver then
    update demandes_acces set statut='refusee', traite_par=auth.uid() where id=p_id;
    return;
  end if;
  if d.role_demande = 'portier' and not est_admin() then
    raise exception 'Seule la direction peut approuver un portier';
  end if;
  if d.role_demande = 'parent' and coalesce(array_length(p_eleve_ids,1),0) = 0 then
    raise exception 'Choisissez au moins un enfant pour ce parent';
  end if;
  if d.role_demande = 'enseignant' and coalesce(array_length(p_classe_ids,1),0) = 0 then
    raise exception 'Choisissez au moins une classe pour cet enseignant';
  end if;
  if exists (select 1 from profiles where id = d.user_id) then
    raise exception 'Ce compte a déjà un profil';
  end if;

  if d.role_demande = 'enseignant' then
    if exists (select 1 from unnest(p_classe_ids) c where not exists (select 1 from classes where id = c and ecole_id = d.ecole_id)) then
      raise exception 'Classe invalide';
    end if;
    if p_enseignant_id is not null then
      -- fiche déjà créée par l'école : on la relie (si elle n'a pas déjà un compte)
      if not exists (select 1 from enseignants where id = p_enseignant_id and ecole_id = d.ecole_id)
         or exists (select 1 from profiles where enseignant_id = p_enseignant_id) then
        raise exception 'Fiche enseignant invalide ou déjà reliée à un compte';
      end if;
      update enseignants set classes_assignees = p_classe_ids, statut = 'Actif',
        telephone = coalesce(nullif(d.telephone, ''), telephone) where id = p_enseignant_id;
      v_ens := p_enseignant_id;
    else
      v_nom := upper(split_part(trim(d.nom), ' ', array_length(string_to_array(trim(d.nom), ' '), 1)));
      v_prenom := trim(regexp_replace(trim(d.nom), '\s+\S+$', ''));
      if v_prenom = '' then v_prenom := v_nom; end if;
      select 'ENS-' || lpad((coalesce(max(nullif(regexp_replace(matricule, '\D', '', 'g'), '')::int), 0) + 1)::text, 3, '0')
        into v_mat from enseignants where ecole_id = d.ecole_id and matricule like 'ENS-%';
      insert into enseignants (ecole_id, matricule, nom, prenom, telephone, classes_assignees, statut, date_embauche)
        values (d.ecole_id, v_mat, v_nom, v_prenom, d.telephone, p_classe_ids, 'Actif', current_date)
        returning id into v_ens;
    end if;
    insert into profiles (id, ecole_id, role, nom_complet, enseignant_id)
      values (d.user_id, d.ecole_id, 'enseignant', d.nom, v_ens);
  else
    insert into profiles (id, ecole_id, role, nom_complet)
      values (d.user_id, d.ecole_id, d.role_demande::role_utilisateur, d.nom);
  end if;

  if d.role_demande = 'parent' then
    foreach e in array p_eleve_ids loop
      if not exists (select 1 from eleves where id = e and ecole_id = d.ecole_id) then
        raise exception 'Élève invalide';
      end if;
      insert into parents_eleves (ecole_id, parent_profile_id, eleve_id) values (d.ecole_id, d.user_id, e);
    end loop;
  end if;
  update demandes_acces set statut='approuvee', traite_par=auth.uid() where id=p_id;
end $$;
revoke all on function traiter_demande_acces(uuid,boolean,uuid[],text[],uuid) from public, anon;
grant execute on function traiter_demande_acces(uuid,boolean,uuid[],text[],uuid) to authenticated;

-- Fin de l'« accès total » des comptes enseignants non reliés à une fiche :
-- un enseignant ne voit QUE ses classes.
drop policy if exists "lecture absences_signalees enseignant" on absences_signalees;
create policy "lecture absences_signalees enseignant" on absences_signalees for select
  using (ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and exists (
    select 1 from eleves e where e.id = absences_signalees.eleve_id and e.classe_id = any(mes_classes())));
drop policy if exists "acces bulletins" on bulletins_commentaires;
create policy "acces bulletins" on bulletins_commentaires for all using (ecole_id = mon_ecole_id() and (est_perso_admin()
  or exists (select 1 from eleves e where e.id = bulletins_commentaires.eleve_id and e.classe_id = any(mes_classes()))));
drop policy if exists "lecture eleves" on eleves;
create policy "lecture eleves" on eleves for select using (ecole_id = mon_ecole_id() and (est_perso_admin() or classe_id = any(mes_classes())));
drop policy if exists "lecture emploi_temps" on emploi_temps;
create policy "lecture emploi_temps" on emploi_temps for select using (ecole_id = mon_ecole_id() and (est_perso_admin() or classe_id = any(mes_classes())));
drop policy if exists "lecture messages_internes enseignant" on messages_internes;
create policy "lecture messages_internes enseignant" on messages_internes for select
  using (destinataire_type = 'enseignant' and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id());
drop policy if exists "maj messages_internes enseignant" on messages_internes;
create policy "maj messages_internes enseignant" on messages_internes for update
  using (destinataire_type = 'enseignant' and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id())
  with check (destinataire_type = 'enseignant' and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id());
drop policy if exists "acces notes" on notes;
create policy "acces notes" on notes for all using (ecole_id = mon_ecole_id() and (est_perso_admin()
  or exists (select 1 from eleves e where e.id = notes.eleve_id and e.classe_id = any(mes_classes()))));
drop policy if exists "lecture notifications_portier enseignant" on notifications_portier;
create policy "lecture notifications_portier enseignant" on notifications_portier for select
  using (mon_role() = 'enseignant' and classe_id = any(mes_classes()));
drop policy if exists "maj notifications_portier enseignant" on notifications_portier;
create policy "maj notifications_portier enseignant" on notifications_portier for update
  using (mon_role() = 'enseignant' and classe_id = any(mes_classes()))
  with check (mon_role() = 'enseignant' and classe_id = any(mes_classes()));
drop policy if exists "acces presences_eleves" on presences_eleves;
create policy "acces presences_eleves" on presences_eleves for all using (ecole_id = mon_ecole_id() and (est_perso_admin() or presences_eleves.classe_id = any(mes_classes())));
drop policy if exists "acces programmes" on programmes;
create policy "acces programmes" on programmes for all using (ecole_id = mon_ecole_id() and (est_perso_admin() or classe_id = any(mes_classes())));


-- =====================================================================
-- 60. BULLETINS VISIBLES PAR LES PARENTS (2026-10-13)
-- =====================================================================
-- L'école publie un trimestre quand les notes sont complètes ; le parent
-- voit alors les notes et l'appréciation de SES enfants pour ce trimestre.
alter table ecoles add column if not exists bulletins_publies text[] not null default '{}';

drop policy if exists "lecture notes parent" on notes;
create policy "lecture notes parent" on notes for select using (
  est_parent()
  and exists (select 1 from ecoles ec where ec.id = notes.ecole_id and notes.trimestre = any(ec.bulletins_publies))
  and exists (select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = notes.eleve_id)
);
drop policy if exists "lecture bulletins parent" on bulletins_commentaires;
create policy "lecture bulletins parent" on bulletins_commentaires for select using (
  est_parent()
  and exists (select 1 from ecoles ec where ec.id = bulletins_commentaires.ecole_id and bulletins_commentaires.trimestre = any(ec.bulletins_publies))
  and exists (select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = bulletins_commentaires.eleve_id)
);

-- =====================================================================
-- 61. AGENDA DE L'ÉCOLE (2026-10-13)
-- =====================================================================
-- Vacances, compositions, réunions, fêtes, sorties : visibles par le
-- personnel et par les parents concernés (toute l'école ou certaines
-- classes). Une période de vacances arrête les annonces automatiques.
create table if not exists evenements_agenda (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  titre text not null check (char_length(titre) between 2 and 150),
  description text not null default '' check (char_length(description) <= 1000),
  type text not null default 'autre' check (type in ('vacances','examen','reunion','fete','sortie','autre')),
  date_debut date not null,
  date_fin date not null,
  classe_ids text[],                         -- null = toute l'école
  created_at timestamptz not null default now(),
  check (date_fin >= date_debut)
);
create index if not exists evenements_agenda_idx on evenements_agenda(ecole_id, date_debut);
alter table evenements_agenda enable row level security;
drop policy if exists "lecture evenements_agenda" on evenements_agenda;
create policy "lecture evenements_agenda" on evenements_agenda for select using (peut_voir_publication(ecole_id, classe_ids));
drop policy if exists "gestion evenements_agenda" on evenements_agenda;
create policy "gestion evenements_agenda" on evenements_agenda for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 62. MESSAGERIE DANS LES DEUX SENS : le parent écrit à l'école (2026-10-13)
-- =====================================================================
-- destinataire_type 'ecole' = message d'un parent à l'école, au sujet d'un
-- de SES enfants. Lu par le secrétariat / la direction / la fondation.
alter table messages_internes drop constraint if exists messages_internes_destinataire_type_check;
alter table messages_internes add constraint messages_internes_destinataire_type_check
  check (destinataire_type in ('parent','enseignant','ecole'));

drop policy if exists "envoi messages_internes parent" on messages_internes;
create policy "envoi messages_internes parent" on messages_internes for insert with check (
  destinataire_type = 'ecole' and est_parent() and ecole_id = mon_ecole_id() and auteur_id = auth.uid() and lu = false
  and exists (select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = messages_internes.eleve_id)
);
drop policy if exists "lecture messages_internes envoyes parent" on messages_internes;
create policy "lecture messages_internes envoyes parent" on messages_internes for select
  using (destinataire_type = 'ecole' and auteur_id = auth.uid());
-- Le personnel marque comme lus les messages reçus des parents
drop policy if exists "maj messages_internes personnel" on messages_internes;
create policy "maj messages_internes personnel" on messages_internes for update
  using (destinataire_type = 'ecole' and ecole_id = mon_ecole_id() and est_perso_admin())
  with check (destinataire_type = 'ecole' and ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 63. ERREURS RÉCENTES — Console Développeur (2026-10-13)
-- =====================================================================
-- Les erreurs rencontrées dans les applications (déjà enregistrées dans
-- erreurs_client) regroupées par message, pour le compte développeur.
create or replace function erreurs_recentes(p_jours int default 14)
returns table (ecole_id uuid, role text, message text, page text, nombre int, premiere timestamptz, derniere timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  return query
  select e.ecole_id, e.role::text, left(e.message, 300), left(coalesce(e.page, ''), 120), count(*)::int, min(e.created_at), max(e.created_at)
  from erreurs_client e
  where e.created_at >= now() - make_interval(days => greatest(1, least(p_jours, 90)))
  group by 1, 2, 3, 4
  order by max(e.created_at) desc
  limit 50;
end $$;
revoke all on function erreurs_recentes(int) from public, anon;
grant execute on function erreurs_recentes(int) to authenticated;

-- =====================================================================
-- 64. CAHIER DE TEXTES — devoirs par classe (2026-10-13)
-- =====================================================================
-- L'enseignant note les devoirs de SES classes (le secrétariat et la
-- direction aussi, pour toutes). Les parents ne voient que les devoirs
-- de la classe de leurs enfants (peut_voir_publication).
create table if not exists devoirs (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  classe_id text not null references classes(id) on delete cascade,
  matiere text not null default '' check (char_length(matiere) <= 80),
  travail text not null check (char_length(travail) between 2 and 1000),
  pour_le date not null,
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists devoirs_idx on devoirs(ecole_id, pour_le);
alter table devoirs enable row level security;
drop policy if exists "lecture devoirs" on devoirs;
create policy "lecture devoirs" on devoirs for select using (peut_voir_publication(ecole_id, array[classe_id]));
drop policy if exists "gestion devoirs" on devoirs;
create policy "gestion devoirs" on devoirs for all
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant' and classe_id = any(mes_classes()))))
  with check (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant' and classe_id = any(mes_classes())))
    and exists (select 1 from classes c where c.id = devoirs.classe_id and c.ecole_id = devoirs.ecole_id));

-- =====================================================================
-- 65. ANNIVERSAIRES DES ÉLÈVES (2026-10-13)
-- =====================================================================
-- Le jour de l'anniversaire d'un élève, ses parents reçoivent à 8h les
-- vœux de l'école (fonction annoncer-horaires, une fois par élève et par
-- an via rappels_envoyes). L'école peut le désactiver dans Paramètres.
alter table ecoles add column if not exists voeux_anniversaire boolean not null default true;

-- =====================================================================
-- 66. SÉCURITÉ ET SANTÉ DE L'ÉLÈVE (2026-10-13)
-- =====================================================================
-- Le parent indique lui-même les personnes autorisées à venir chercher
-- son enfant et ses informations de santé (allergies…). Lecture : le
-- parent de l'enfant, le personnel administratif, l'enseignant de la
-- classe. Le portier ne voit QUE le nom et le lien des personnes
-- autorisées, élève par élève, via une fonction (jamais téléphone ni santé).
create or replace function est_parent_de(p_eleve uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from parents_eleves pe join eleves e on e.id = pe.eleve_id
    where pe.parent_profile_id = auth.uid() and pe.eleve_id = p_eleve and e.ecole_id = mon_ecole_id())
$$;
revoke all on function est_parent_de(uuid) from public, anon;
grant execute on function est_parent_de(uuid) to authenticated;

create or replace function peut_voir_fiche_eleve(p_eleve uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from eleves e where e.id = p_eleve and e.ecole_id = mon_ecole_id()
    and (est_perso_admin() or (mon_role() = 'enseignant' and e.classe_id = any(mes_classes())) or est_parent_de(p_eleve)))
$$;
revoke all on function peut_voir_fiche_eleve(uuid) from public, anon;
grant execute on function peut_voir_fiche_eleve(uuid) to authenticated;

create table if not exists personnes_autorisees (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid not null references eleves(id) on delete cascade,
  nom text not null check (char_length(nom) between 2 and 120),
  lien text not null default '' check (char_length(lien) <= 60),
  telephone text not null default '' check (char_length(telephone) <= 30),
  created_by uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists personnes_autorisees_idx on personnes_autorisees(eleve_id);
alter table personnes_autorisees enable row level security;
drop policy if exists "lecture personnes_autorisees" on personnes_autorisees;
create policy "lecture personnes_autorisees" on personnes_autorisees for select using (ecole_id = mon_ecole_id() and peut_voir_fiche_eleve(eleve_id));
drop policy if exists "gestion personnes_autorisees" on personnes_autorisees;
create policy "gestion personnes_autorisees" on personnes_autorisees for all
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or est_parent_de(eleve_id)))
  with check (ecole_id = mon_ecole_id() and (est_perso_admin() or est_parent_de(eleve_id))
    and exists (select 1 from eleves e where e.id = eleve_id and e.ecole_id = personnes_autorisees.ecole_id));

create table if not exists sante_eleves (
  eleve_id uuid primary key references eleves(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  allergies text not null default '' check (char_length(allergies) <= 300),
  infos text not null default '' check (char_length(infos) <= 1000),
  maj_par uuid references auth.users(id) on delete set null default auth.uid(),
  maj_at timestamptz not null default now()
);
alter table sante_eleves enable row level security;
drop policy if exists "lecture sante_eleves" on sante_eleves;
create policy "lecture sante_eleves" on sante_eleves for select using (ecole_id = mon_ecole_id() and peut_voir_fiche_eleve(eleve_id));
drop policy if exists "gestion sante_eleves" on sante_eleves;
create policy "gestion sante_eleves" on sante_eleves for all
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or est_parent_de(eleve_id)))
  with check (ecole_id = mon_ecole_id() and (est_perso_admin() or est_parent_de(eleve_id))
    and exists (select 1 from eleves e where e.id = eleve_id and e.ecole_id = sante_eleves.ecole_id));

-- Portier : nom et lien des personnes autorisées d'UN élève de son école
create or replace function personnes_autorisees_portier(p_eleve uuid)
returns table (nom text, lien text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (mon_role() in ('portier','secretariat','direction','fondation')) then raise exception 'Non autorisé'; end if;
  return query select pa.nom, pa.lien from personnes_autorisees pa
    join eleves e on e.id = pa.eleve_id
    where pa.eleve_id = p_eleve and e.ecole_id = mon_ecole_id()
    order by pa.created_at;
end $$;
revoke all on function personnes_autorisees_portier(uuid) from public, anon;
grant execute on function personnes_autorisees_portier(uuid) to authenticated;

-- =====================================================================
-- 67. RÉPONSES DES PARENTS AUX DATES DE L'AGENDA (2026-10-13)
-- =====================================================================
-- Pour une sortie, une réunion, une fête… l'école peut demander une
-- réponse : « autorisation » (j'autorise / je n'autorise pas) ou
-- « presence » (je serai présent / absent). Le parent répond pour CHACUN
-- de ses enfants concernés ; l'école voit les réponses et les oublis.
alter table evenements_agenda add column if not exists demande_reponse text
  check (demande_reponse in ('autorisation','presence'));

create table if not exists reponses_agenda (
  evenement_id uuid not null references evenements_agenda(id) on delete cascade,
  eleve_id uuid not null references eleves(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  reponse boolean not null,
  commentaire text not null default '' check (char_length(commentaire) <= 300),
  repondu_par uuid references auth.users(id) on delete set null default auth.uid(),
  repondu_at timestamptz not null default now(),
  primary key (evenement_id, eleve_id)
);
alter table reponses_agenda enable row level security;
drop policy if exists "lecture reponses_agenda" on reponses_agenda;
create policy "lecture reponses_agenda" on reponses_agenda for select
  using (ecole_id = mon_ecole_id() and peut_voir_fiche_eleve(eleve_id));
-- Le parent répond pour son enfant, si la date le concerne et demande une réponse
drop policy if exists "reponse parent agenda" on reponses_agenda;
create policy "reponse parent agenda" on reponses_agenda for all
  using (ecole_id = mon_ecole_id() and est_parent_de(eleve_id))
  with check (ecole_id = mon_ecole_id() and est_parent_de(eleve_id) and exists (
    select 1 from evenements_agenda ev join eleves e on e.id = reponses_agenda.eleve_id
    where ev.id = reponses_agenda.evenement_id and ev.ecole_id = reponses_agenda.ecole_id
      and ev.demande_reponse is not null and ev.date_fin >= current_date
      and (ev.classe_ids is null or e.classe_id = any(ev.classe_ids))));
-- L'administration peut noter une réponse reçue sur papier ou par téléphone
drop policy if exists "reponse admin agenda" on reponses_agenda;
create policy "reponse admin agenda" on reponses_agenda for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin()
    and exists (select 1 from eleves e where e.id = reponses_agenda.eleve_id and e.ecole_id = reponses_agenda.ecole_id));

-- =====================================================================
-- 68. CORRECTIONS DE FICHE PROPOSÉES PAR LES PARENTS (2026-10-13)
-- =====================================================================
-- Le parent signale une erreur sur la fiche de SON enfant (date de
-- naissance, téléphone, nom du parent, adresse). Rien n'est modifié
-- tant que le secrétariat / la direction n'a pas validé.
create table if not exists corrections_fiches (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid not null references eleves(id) on delete cascade,
  champs jsonb not null check (jsonb_typeof(champs) = 'object' and champs <> '{}'::jsonb
    and (champs - array['date_naissance','parent_tel','parent_nom','parent_adresse']) = '{}'::jsonb
    and char_length(champs::text) <= 1000),
  commentaire text not null default '' check (char_length(commentaire) <= 300),
  statut text not null default 'en_attente' check (statut in ('en_attente','appliquee','refusee')),
  demande_par uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  traite_at timestamptz
);
create index if not exists corrections_fiches_idx on corrections_fiches(ecole_id, statut);
alter table corrections_fiches enable row level security;
drop policy if exists "parent corrections_fiches lecture" on corrections_fiches;
create policy "parent corrections_fiches lecture" on corrections_fiches for select
  using (ecole_id = mon_ecole_id() and demande_par = auth.uid() and est_parent_de(eleve_id));
drop policy if exists "parent corrections_fiches ajout" on corrections_fiches;
create policy "parent corrections_fiches ajout" on corrections_fiches for insert
  with check (ecole_id = mon_ecole_id() and demande_par = auth.uid() and statut = 'en_attente' and traite_at is null and est_parent_de(eleve_id));
drop policy if exists "admin corrections_fiches" on corrections_fiches;
create policy "admin corrections_fiches" on corrections_fiches for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 69. RÉSUMÉ DE LA SEMAINE AUX PARENTS (2026-10-13)
-- =====================================================================
-- Chaque vendredi à 17h30, chaque parent reçoit le bilan de la semaine
-- de ses enfants (présences, devoirs de la semaine suivante, dates à
-- venir) par notification — fonction annoncer-horaires. Désactivable.
alter table ecoles add column if not exists resume_hebdo boolean not null default true;

-- =====================================================================
-- 70. MENU DE LA CANTINE (2026-10-13)
-- =====================================================================
-- Un menu par jour (repas + goûter), saisi par l'administration, lu par
-- tout le personnel et les parents de l'école.
create table if not exists menus_cantine (
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  date date not null,
  repas text not null default '' check (char_length(repas) <= 300),
  gouter text not null default '' check (char_length(gouter) <= 200),
  maj_at timestamptz not null default now(),
  primary key (ecole_id, date)
);
alter table menus_cantine enable row level security;
drop policy if exists "lecture menus_cantine" on menus_cantine;
create policy "lecture menus_cantine" on menus_cantine for select using (peut_voir_publication(ecole_id, null));
drop policy if exists "gestion menus_cantine" on menus_cantine;
create policy "gestion menus_cantine" on menus_cantine for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 71. PRÉ-INSCRIPTION EN LIGNE (2026-10-13)
-- =====================================================================
-- Page publique preinscription.html?ecole=… : une famille (sans compte)
-- envoie une demande. Écriture UNIQUEMENT par la fonction
-- preinscrire() (contrôles + limites anti-abus) ; lecture et suivi par
-- l'administration de l'école.
create table if not exists preinscriptions (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  enfant_prenom text not null check (char_length(enfant_prenom) between 1 and 80),
  enfant_nom text not null check (char_length(enfant_nom) between 1 and 80),
  date_naissance date,
  sexe text check (sexe in ('M','F')),
  classe_souhaitee text not null default '' check (char_length(classe_souhaitee) <= 80),
  parent_nom text not null check (char_length(parent_nom) between 2 and 120),
  parent_tel text not null check (char_length(parent_tel) between 8 and 30),
  message text not null default '' check (char_length(message) <= 500),
  statut text not null default 'nouvelle' check (statut in ('nouvelle','contactee','inscrite','refusee')),
  created_at timestamptz not null default now()
);
create index if not exists preinscriptions_idx on preinscriptions(ecole_id, created_at desc);
alter table preinscriptions enable row level security;
drop policy if exists "admin preinscriptions" on preinscriptions;
create policy "admin preinscriptions" on preinscriptions for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- Informations publiques minimales pour afficher le formulaire
create or replace function ecole_preinscription(p_ecole uuid)
returns table (nom_ecole text, logo_url text, classes text[])
language sql stable security definer set search_path = public as $$
  select e.nom_ecole, coalesce(e.logo_url, ''),
    coalesce((select array_agg(c.nom order by c.nom) from classes c where c.ecole_id = e.id), '{}')
  from ecoles e where e.id = p_ecole and e.actif = true
$$;
revoke all on function ecole_preinscription(uuid) from public;
grant execute on function ecole_preinscription(uuid) to anon, authenticated;

create or replace function preinscrire(p_ecole uuid, p_enfant_prenom text, p_enfant_nom text, p_date_naissance date,
  p_sexe text, p_classe text, p_parent_nom text, p_parent_tel text, p_message text)
returns boolean
language plpgsql security definer set search_path = public as $$
declare v_tel text := regexp_replace(coalesce(p_parent_tel, ''), '\D', '', 'g');
begin
  if not exists (select 1 from ecoles where id = p_ecole and actif = true) then raise exception 'École introuvable'; end if;
  if length(v_tel) < 8 then raise exception 'Numéro de téléphone invalide'; end if;
  if p_date_naissance is not null and (p_date_naissance > current_date or p_date_naissance < current_date - interval '25 years') then
    raise exception 'Date de naissance invalide'; end if;
  -- Limites anti-abus : 3 demandes par numéro et par jour, 40 par école et par heure
  if (select count(*) from preinscriptions where ecole_id = p_ecole and regexp_replace(parent_tel, '\D', '', 'g') = v_tel and created_at > now() - interval '1 day') >= 3
    then raise exception 'Vous avez déjà envoyé plusieurs demandes aujourd’hui. L’école va vous rappeler.'; end if;
  if (select count(*) from preinscriptions where ecole_id = p_ecole and created_at > now() - interval '1 hour') >= 40
    then raise exception 'Trop de demandes en ce moment, réessayez plus tard.'; end if;
  insert into preinscriptions(ecole_id, enfant_prenom, enfant_nom, date_naissance, sexe, classe_souhaitee, parent_nom, parent_tel, message)
  values (p_ecole, trim(p_enfant_prenom), upper(trim(p_enfant_nom)), p_date_naissance, nullif(p_sexe, ''), left(trim(coalesce(p_classe, '')), 80),
    trim(p_parent_nom), trim(p_parent_tel), left(trim(coalesce(p_message, '')), 500));
  return true;
end $$;
revoke all on function preinscrire(uuid, text, text, date, text, text, text, text, text) from public;
grant execute on function preinscrire(uuid, text, text, date, text, text, text, text, text) to anon, authenticated;

-- =====================================================================
-- 72. DEMANDES DE DOCUMENTS PAR LES PARENTS (2026-10-13)
-- =====================================================================
-- Le parent demande un document pour SON enfant (certificat de
-- scolarité…) ; le secrétariat le prépare et le marque « prêt » (le
-- parent est prévenu), puis « remis ».
create table if not exists demandes_documents (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  eleve_id uuid not null references eleves(id) on delete cascade,
  type text not null check (type in ('certificat_scolarite','autre')),
  precision text not null default '' check (char_length(precision) <= 300),
  statut text not null default 'en_attente' check (statut in ('en_attente','pret','remis','refuse')),
  demande_par uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  traite_at timestamptz
);
create index if not exists demandes_documents_idx on demandes_documents(ecole_id, statut);
alter table demandes_documents enable row level security;
drop policy if exists "parent demandes_documents lecture" on demandes_documents;
create policy "parent demandes_documents lecture" on demandes_documents for select
  using (ecole_id = mon_ecole_id() and est_parent_de(eleve_id));
drop policy if exists "parent demandes_documents ajout" on demandes_documents;
create policy "parent demandes_documents ajout" on demandes_documents for insert
  with check (ecole_id = mon_ecole_id() and demande_par = auth.uid() and statut = 'en_attente' and traite_at is null and est_parent_de(eleve_id));
drop policy if exists "admin demandes_documents" on demandes_documents;
create policy "admin demandes_documents" on demandes_documents for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());

-- =====================================================================
-- 73. ACCUSÉS DE LECTURE DES MESSAGES (2026-10-13)
-- =====================================================================
-- Heure à laquelle le destinataire a lu le message (posée par la base,
-- jamais par le navigateur) : l'école voit « Lu le … à … ».
alter table messages_internes add column if not exists lu_at timestamptz;
create or replace function horodater_lecture_message() returns trigger
language plpgsql set search_path = public as $$
begin
  new.lu_at := case when new.lu and not coalesce(old.lu, false) then now()
                    when new.lu then old.lu_at
                    else null end;
  return new;
end $$;
revoke all on function horodater_lecture_message() from public, anon, authenticated;
drop trigger if exists horodater_lecture_message on messages_internes;
create trigger horodater_lecture_message before update on messages_internes
  for each row execute function horodater_lecture_message();

-- =====================================================================
-- 74. SANTÉ DES ÉCOLES — nouveaux indicateurs d'usage (2026-10-13)
-- =====================================================================
-- Toujours des CHIFFRES seulement, réservés au compte développeur.
drop function if exists sante_ecoles();
create or replace function sante_ecoles()
returns table (ecole_id uuid, eleves_actifs int, eleves_relies int, enseignants int, jours_appel_7j int,
               paiements_30j int, publications int, telephones_abonnes int, derniere_activite date,
               comptes_enseignants int, devoirs_30j int, messages_parents_30j int, messages_lus_30j int, preinscriptions_30j int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  return query
  select e.id,
    (select count(*)::int from eleves el where el.ecole_id = e.id and el.statut = 'Actif'),
    (select count(distinct pe.eleve_id)::int from parents_eleves pe join eleves el on el.id = pe.eleve_id where pe.ecole_id = e.id and el.statut = 'Actif'),
    (select count(*)::int from enseignants t where t.ecole_id = e.id and t.statut = 'Actif'),
    (select count(distinct p.date)::int from presences_eleves p where p.ecole_id = e.id and p.date >= current_date - 7),
    (select count(*)::int from paiements_scolarite ps where ps.ecole_id = e.id and ps.date >= current_date - 30),
    (select count(*)::int from publications pu where pu.ecole_id = e.id),
    (select count(*)::int from push_abonnements pa where pa.ecole_id = e.id),
    greatest(
      (select max(p.date) from presences_eleves p where p.ecole_id = e.id),
      (select max(ps.date) from paiements_scolarite ps where ps.ecole_id = e.id),
      (select max(pu.created_at)::date from publications pu where pu.ecole_id = e.id),
      (select max(m.created_at)::date from messages_internes m where m.ecole_id = e.id),
      (select max(d.created_at)::date from devoirs d where d.ecole_id = e.id),
      (select max(el.date_inscription) from eleves el where el.ecole_id = e.id and el.date_inscription <= current_date)
    ),
    (select count(*)::int from profiles pr where pr.ecole_id = e.id and pr.role = 'enseignant' and pr.enseignant_id is not null),
    (select count(*)::int from devoirs d where d.ecole_id = e.id and d.created_at >= now() - interval '30 days'),
    (select count(*)::int from messages_internes m where m.ecole_id = e.id and m.destinataire_type = 'parent' and m.created_at >= now() - interval '30 days'),
    (select count(*)::int from messages_internes m where m.ecole_id = e.id and m.destinataire_type = 'parent' and m.lu and m.created_at >= now() - interval '30 days'),
    (select count(*)::int from preinscriptions pi where pi.ecole_id = e.id and pi.created_at >= now() - interval '30 days')
  from ecoles e;
end $$;
revoke all on function sante_ecoles() from public, anon;
grant execute on function sante_ecoles() to authenticated;

-- =====================================================================
-- 75. ÉCOLE DE DÉMONSTRATION (2026-10-13)
-- =====================================================================
-- Accord de Vehi Zoh Junior (2026-10-13) : une école entièrement fictive
-- pour présenter EcoMaZ aux autres écoles sans montrer de vraies données.
-- ecoles.est_demo = true l'identifie (bandeau « démonstration » dans
-- l'application). remplir_ecole_demo() REFUSE toute école qui n'est pas
-- marquée démo ou qui a déjà des élèves : une vraie école ne peut jamais
-- être touchée. Téléphones fictifs non attribuables (« 00 00 … »).
alter table ecoles add column if not exists est_demo boolean not null default false;

create or replace function remplir_ecole_demo(p_ecole uuid) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_ecole ecoles%rowtype;
  pre text := 'demo-' || left(replace(p_ecole::text, '-', ''), 6) || '-';
  prenoms_f text[] := array['Awa','Aya','Mariam','Fatou','Adjoua','Affoué','Amenan','Grâce','Esther','Christelle','Divine','Océane','Prisca','Naomi','Ange','Emmanuella'];
  prenoms_m text[] := array['Yao','Koffi','Kouamé','Ibrahim','Moussa','Junior','Emmanuel','Jean-Marc','Ismaël','Christ','Daniel','Samuel','Boris','Ange','Elie','Prince'];
  noms text[] := array['KOUASSI','KONÉ','TRAORÉ','YAO','BAMBA','N''GUESSAN','OUATTARA','COULIBALY','KOFFI','DIABATÉ','TOURÉ','ASSI','BROU','KACOU','ZADI','GNAHORÉ','SANOGO','DIARRA','AKA','TANOH'];
  classes text[][] := array[['ps','Petite Section','Maternelle'],['ms','Moyenne Section','Maternelle'],['gs','Grande Section','Maternelle'],
                            ['cp1','CP1','Primaire'],['cp2','CP2','Primaire'],['ce1','CE1','Primaire'],['ce2','CE2','Primaire'],['cm1','CM1','Primaire'],['cm2','CM2','Primaire']];
  mat_mat text[] := array['Langage','Graphisme','Éveil Scientifique','Activités Numériques'];
  mat_pri text[] := array['Français','Mathématiques','Sciences d''Observation','Histoire-Géographie','Anglais'];
  i int; j int; k int; n int := 0; age int; v_ens uuid; v_el uuid; v_cl text; v_cycle text; v_sexe text; v_nom text; v_jour date; v_r float; v_mat text;
  ens_ids uuid[] := '{}';
begin
  if not (est_developpeur() or session_user = 'postgres') then raise exception 'Réservé au compte développeur'; end if;
  select * into v_ecole from ecoles where id = p_ecole;
  if not found then raise exception 'École introuvable'; end if;
  if not v_ecole.est_demo then raise exception 'Refusé : cette école n''est pas une école de démonstration'; end if;
  if exists (select 1 from eleves where ecole_id = p_ecole) then raise exception 'Refusé : cette école a déjà des élèves'; end if;
  perform setseed(0.42);

  update ecoles set directeur_nom = coalesce(nullif(directeur_nom, ''), 'M. Directeur Démo'),
    telephone = coalesce(nullif(telephone, ''), '00 00 00 00 00'), adresse = coalesce(nullif(adresse, ''), 'Abidjan — école de démonstration')
  where id = p_ecole;

  -- Classes et enseignants (un titulaire par classe)
  for i in 1 .. array_length(classes, 1) loop
    v_cl := pre || classes[i][1];
    insert into classes(id, ecole_id, nom, cycle) values (v_cl, p_ecole, classes[i][2], classes[i][3]);
    insert into enseignants(ecole_id, matricule, nom, prenom, sexe, telephone, classes_assignees, matieres, date_embauche, statut)
    values (p_ecole, 'ENS-' || lpad(i::text, 3, '0'), noms[1 + (i * 7) % array_length(noms, 1)],
      case when i % 2 = 0 then prenoms_m[1 + i] else prenoms_f[1 + i] end, case when i % 2 = 0 then 'M' else 'F' end,
      '00 00 00 01 ' || lpad(i::text, 2, '0'), array[v_cl], case when classes[i][3] = 'Maternelle' then mat_mat else mat_pri end,
      date '2021-09-01' + (i * 37), 'Actif') returning id into v_ens;
    update classes set titulaire_id = v_ens where id = v_cl;
    ens_ids := ens_ids || v_ens;
  end loop;

  -- Grille de scolarité commune
  insert into echeances_scolarite(ecole_id, label, montant, date_echeance, ordre) values
    (p_ecole, 'Inscription', 50000, current_date - 40, 1),
    (p_ecole, '1re tranche', 150000, current_date + 10, 2),
    (p_ecole, '2e tranche', 125000, current_date + 75, 3),
    (p_ecole, '3e tranche', 125000, current_date + 150, 4);

  -- Élèves (8 par classe), présences des 10 derniers jours de classe, notes, paiements
  for i in 1 .. array_length(classes, 1) loop
    v_cl := pre || classes[i][1]; v_cycle := classes[i][3];
    age := case classes[i][1] when 'ps' then 3 when 'ms' then 4 when 'gs' then 5 when 'cp1' then 6 when 'cp2' then 7 when 'ce1' then 8 when 'ce2' then 9 when 'cm1' then 10 else 11 end;
    for j in 1 .. 8 loop
      n := n + 1;
      v_sexe := case when random() < 0.5 then 'F' else 'M' end;
      v_nom := noms[1 + floor(random() * array_length(noms, 1))::int];
      insert into eleves(ecole_id, matricule, nom, prenom, sexe, date_naissance, classe_id, parent_nom, parent_tel, parent_adresse, date_inscription, statut)
      values (p_ecole, 'EL-' || lpad(n::text, 4, '0'), v_nom,
        case when v_sexe = 'F' then prenoms_f[1 + floor(random() * 16)::int] else prenoms_m[1 + floor(random() * 16)::int] end, v_sexe,
        (current_date - make_interval(years => age))::date - (floor(random() * 300))::int,
        v_cl, initcap(lower(v_nom)) || ' ' || case when random() < 0.5 then prenoms_f[1 + floor(random() * 16)::int] else prenoms_m[1 + floor(random() * 16)::int] end,
        '00 00 00 ' || lpad((n / 100)::text, 2, '0') || ' ' || lpad((n % 100)::text, 2, '0'), 'Abidjan', current_date - 40 - (n % 10), 'Actif')
      returning id into v_el;
      -- présences
      for k in 0 .. 13 loop
        v_jour := current_date - k;
        continue when extract(isodow from v_jour) > 5;
        v_r := random();
        insert into presences_eleves(ecole_id, date, classe_id, eleve_id, statut, motif)
        values (p_ecole, v_jour, v_cl, v_el, case when v_r < 0.05 then 'Absent' when v_r < 0.08 then 'Retard' else 'Présent' end,
                case when v_r < 0.03 then 'Maladie' else null end);
      end loop;
      -- notes du 1er trimestre
      foreach v_mat in array (case when v_cycle = 'Maternelle' then mat_mat else mat_pri end) loop
        insert into notes(ecole_id, eleve_id, matiere, note, note_sur, trimestre, type, date)
        values (p_ecole, v_el, v_mat, round((8 + random() * 11)::numeric, 1), 20, 'Trimestre 1', 'Devoir', current_date - 20),
               (p_ecole, v_el, v_mat, round((7 + random() * 12)::numeric, 1), 20, 'Trimestre 1', 'Composition', current_date - 5);
      end loop;
      -- paiements : inscription pour tous, 1re tranche pour 70 %
      insert into paiements_scolarite(ecole_id, eleve_id, montant, tranche, date, mode_paiement)
      values (p_ecole, v_el, 50000, 'Inscription', current_date - 30 - (n % 15), case when n % 3 = 0 then 'Mobile Money' else 'Espèces' end);
      if random() < 0.7 then
        insert into paiements_scolarite(ecole_id, eleve_id, montant, tranche, date, mode_paiement)
        values (p_ecole, v_el, 150000, '1re tranche', current_date - (n % 20), case when n % 2 = 0 then 'Mobile Money' else 'Espèces' end);
      end if;
    end loop;
  end loop;

  -- Pointage des enseignants (aujourd'hui)
  insert into presences_enseignants(ecole_id, date, enseignant_id, statut)
  select p_ecole, current_date, x, case when random() < 0.9 then 'Présent' else 'Retard' end from unnest(ens_ids) x;

  -- Devoirs, agenda, cantine
  insert into devoirs(ecole_id, classe_id, matiere, travail, pour_le) values
    (p_ecole, pre || 'cp1', 'Mathématiques', 'Exercices 2 et 3 page 18', current_date + 1),
    (p_ecole, pre || 'ce2', 'Français', 'Apprendre la poésie « Le petit oiseau »', current_date + 2),
    (p_ecole, pre || 'cm2', 'Histoire-Géographie', 'Réviser la leçon sur les régions de Côte d’Ivoire', current_date + 3);
  insert into evenements_agenda(ecole_id, titre, description, type, date_debut, date_fin, classe_ids, demande_reponse) values
    (p_ecole, 'Réunion des parents', 'Présentation des résultats du 1er trimestre', 'reunion', current_date + 5, current_date + 5, null, 'presence'),
    (p_ecole, 'Sortie au Parc national du Banco', 'Prévoir casquette et gourde', 'sortie', current_date + 12, current_date + 12, array[pre || 'ce2', pre || 'cm1'], 'autorisation'),
    (p_ecole, 'Compositions du 1er trimestre', '', 'examen', current_date + 20, current_date + 24, null, null);
  insert into menus_cantine(ecole_id, date, repas, gouter)
  select p_ecole, d::date, (array['Riz sauce graine, poisson','Attiéké poisson braisé','Riz gras au poulet','Foutou sauce arachide','Spaghetti à la viande'])[extract(isodow from d)::int],
    (array['Banane','Bouillie de mil','Mangue','Yaourt','Biscuits'])[extract(isodow from d)::int]
  from generate_series(date_trunc('week', current_date), date_trunc('week', current_date) + interval '4 days', interval '1 day') d;

  return format('%s élèves, %s classes, %s enseignants créés (fictifs)', n, array_length(classes, 1), array_length(ens_ids, 1));
end $$;
revoke all on function remplir_ecole_demo(uuid) from public, anon;
grant execute on function remplir_ecole_demo(uuid) to authenticated;

-- Console Développeur : transformer une école NEUVE (sans aucun élève) en
-- école de démonstration et la remplir de données fictives, en un geste.
create or replace function preparer_ecole_demo(p_ecole uuid) returns text
language plpgsql security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  if exists (select 1 from eleves where ecole_id = p_ecole) then raise exception 'Refusé : cette école a déjà des élèves (ce n''est pas une école neuve)'; end if;
  update ecoles set est_demo = true where id = p_ecole;
  return remplir_ecole_demo(p_ecole);
end $$;
revoke all on function preparer_ecole_demo(uuid) from public, anon;
grant execute on function preparer_ecole_demo(uuid) to authenticated;

-- =====================================================================
-- 76. REMPLISSAGE INTELLIGENT — source « texte collé » (2026-10-14)
-- =====================================================================
alter table usage_remplissage_intelligent drop constraint if exists usage_remplissage_intelligent_type_source_check;
alter table usage_remplissage_intelligent add constraint usage_remplissage_intelligent_type_source_check
  check (type_source in ('photo','audio','texte'));

-- =====================================================================
-- 77. DURCISSEMENT DE SÉCURITÉ — audit Supabase du 13/10/2026
-- =====================================================================
-- Demande de Vehi Zoh Junior : « très sécurisée, protection blindée ».
-- Constats de l'outil d'audit officiel (supabase db advisors) et corrections :
-- 1. eleves_portier_lecture : lisible par TOUT compte de l'école, y compris
--    les parents (liste complète des élèves) → réservée au portier et au
--    personnel.
-- 2. tableau_honneur_public / actualites_affichage_public / ecoles_vitrine :
--    lisibles par n'importe qui sur internet, pour TOUTES les écoles à la
--    fois → les visiteurs passent désormais par des fonctions qui exigent
--    l'identifiant exact de l'école (impossible de tout lister) ; les vues
--    ne montrent plus que l'école du compte connecté.
-- 3. Vues internes et fonctions d'aide inutiles aux visiteurs non connectés
--    → droits retirés au rôle « anon ».

-- 1.
create or replace view eleves_portier_lecture as
select id, prenom, nom, classe_id, matricule, statut
from eleves
where ecole_id = mon_ecole_id() and statut = 'Actif'
  and mon_role() in ('portier','enseignant','secretariat','direction','fondation');

-- 2. Vues limitées à l'école du compte connecté
create or replace view tableau_honneur_public as
select ecole_id, categorie, periode, nom_affiche, classe_ou_matiere, libelle_periode, commentaire, updated_at
from tableau_honneur where ecole_id = mon_ecole_id();
create or replace view actualites_affichage_public as
select ecole_id, id, texte, created_at from actualites_affichage where ecole_id = mon_ecole_id();

-- Écran du hall (affichage.html, sans connexion) : tout en une fois, pour UNE école dont on connaît l'identifiant
create or replace function affichage_ecole(p_ecole uuid) returns json
language sql stable security definer set search_path = public as $$
  select case when e.id is null then null else json_build_object(
    'ecole', json_build_object('id', e.id, 'nom_ecole', e.nom_ecole, 'logo_url', coalesce(e.logo_url, '')),
    'honneurs', coalesce((select json_agg(json_build_object('ecole_id', t.ecole_id, 'categorie', t.categorie, 'periode', t.periode, 'nom_affiche', t.nom_affiche,
        'classe_ou_matiere', t.classe_ou_matiere, 'libelle_periode', t.libelle_periode, 'commentaire', t.commentaire, 'updated_at', t.updated_at))
        from tableau_honneur t where t.ecole_id = e.id), '[]'::json),
    'actualites', coalesce((select json_agg(json_build_object('ecole_id', a.ecole_id, 'id', a.id, 'texte', a.texte, 'created_at', a.created_at) order by a.created_at desc)
        from actualites_affichage a where a.ecole_id = e.id), '[]'::json)) end
  from (select 1) x left join ecoles e on e.id = p_ecole and e.actif = true
$$;
revoke all on function affichage_ecole(uuid) from public;
grant execute on function affichage_ecole(uuid) to anon, authenticated;

-- Nom et logo d'UNE école (titre des applications avant connexion)
create or replace function ecole_vitrine(p_ecole uuid) returns table (id uuid, nom_ecole text, logo_url text)
language sql stable security definer set search_path = public as $$
  select e.id, e.nom_ecole, coalesce(e.logo_url, '') from ecoles e where e.id = p_ecole and e.actif = true
$$;
revoke all on function ecole_vitrine(uuid) from public;
grant execute on function ecole_vitrine(uuid) to anon, authenticated;

-- 3. Les visiteurs non connectés n'ont plus accès aux vues internes
revoke select on eleves_portier_lecture, enseignants_lecture, fne_config_lecture, paiement_en_ligne_config_lecture,
  tva_categories_lecture, tableau_honneur_public, actualites_affichage_public, ecoles_vitrine from anon;

-- … ni aux fonctions d'aide (elles servent aux règles des comptes connectés)
revoke execute on function est_admin(), est_perso_admin(), est_developpeur(), est_parent(), est_portier(), mon_role(),
  mon_ecole_id(), mon_enseignant_id(), mes_classes() from anon, public;
grant execute on function est_admin(), est_perso_admin(), est_developpeur(), est_parent(), est_portier(), mon_role(),
  mon_ecole_id(), mon_enseignant_id(), mes_classes() to authenticated;
revoke execute on function developpeur_a_acces(uuid) from anon, public;
grant execute on function developpeur_a_acces(uuid) to authenticated;

-- =====================================================================
-- 78. CAHIER D'APPEL ET CAMPS DE BASE (2026-10-13)
-- =====================================================================
-- Demande de Vehi Zoh Junior : deux modules de l'application de l'école
-- (jamais les consoles parent et portier) :
-- 1. Cahier d'appel : registre mensuel des présences (presences_eleves) ;
--    un seul relevé par élève et par jour (index unique ci-dessous).
-- 2. Camps de base : évaluations continues (devoirs, exercices de classe,
--    exercices de maison, interrogations), autant que voulu, notées sur 10,
--    20… ; leur moyenne (« moyenne de classe ») entre dans le bulletin avec
--    la composition : (moyenne de classe + 2 × composition) / 3.
create unique index if not exists presences_eleves_un_par_jour on presences_eleves(eleve_id, date);

create table if not exists evaluations (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  classe_id text not null references classes(id) on delete cascade,
  matiere text not null check (char_length(matiere) between 1 and 80),
  trimestre text not null check (trimestre in ('Trimestre 1','Trimestre 2','Trimestre 3')),
  type text not null check (type in ('Devoir','Exercice de classe','Exercice de maison','Interrogation')),
  titre text not null default '' check (char_length(titre) <= 120),
  date date not null default current_date,
  note_sur numeric not null default 20 check (note_sur in (5, 10, 20, 40, 50, 100)),
  created_by uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists evaluations_idx on evaluations(ecole_id, classe_id, trimestre);
alter table evaluations enable row level security;
drop policy if exists "acces evaluations" on evaluations;
create policy "acces evaluations" on evaluations for all
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant' and classe_id = any(mes_classes()))))
  with check (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant' and classe_id = any(mes_classes())))
    and exists (select 1 from classes c where c.id = evaluations.classe_id and c.ecole_id = evaluations.ecole_id));

alter table notes add column if not exists evaluation_id uuid references evaluations(id) on delete cascade;
create index if not exists notes_evaluation_idx on notes(evaluation_id);
create unique index if not exists notes_une_par_evaluation on notes(evaluation_id, eleve_id) where evaluation_id is not null;
alter table notes drop constraint if exists notes_type_valide;
alter table notes add constraint notes_type_valide check (type is null or type in ('Devoir','Composition','Exercice de classe','Exercice de maison','Interrogation'));

-- =====================================================================
-- 79. BULLETIN OFFICIEL : COEFFICIENTS, RANG, STATISTIQUES (2026-10-13)
-- =====================================================================
-- Coefficients par niveau (cycle) et matière, réglés par la direction.
-- Résultats du trimestre (moyenne pondérée, rang, effectif, moyenne de la
-- classe, extrêmes, détail par matière) calculés par la direction au
-- moment de la publication et figés ici : le parent lit SEULEMENT la ligne
-- de son enfant, d'un trimestre publié — jamais les notes des autres.
create table if not exists coefficients_matieres (
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  cycle text not null,
  matiere text not null,
  coefficient numeric not null default 1 check (coefficient > 0 and coefficient <= 10),
  primary key (ecole_id, cycle, matiere)
);
alter table coefficients_matieres enable row level security;
drop policy if exists "lecture coefficients" on coefficients_matieres;
create policy "lecture coefficients" on coefficients_matieres for select
  using (ecole_id = mon_ecole_id() and mon_role() in ('enseignant','secretariat','direction','fondation'));
drop policy if exists "gestion coefficients" on coefficients_matieres;
create policy "gestion coefficients" on coefficients_matieres for all
  using (ecole_id = mon_ecole_id() and est_admin()) with check (ecole_id = mon_ecole_id() and est_admin());

create table if not exists bulletins_resultats (
  eleve_id uuid not null references eleves(id) on delete cascade,
  trimestre text not null check (trimestre in ('Trimestre 1','Trimestre 2','Trimestre 3')),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  classe_id text references classes(id) on delete set null,
  moyenne numeric, rang int, ex_aequo boolean not null default false, effectif int,
  moyenne_classe numeric, plus_forte numeric, plus_faible numeric,
  details jsonb not null default '[]'::jsonb,
  calcule_at timestamptz not null default now(),
  primary key (eleve_id, trimestre)
);
alter table bulletins_resultats enable row level security;
drop policy if exists "lecture resultats personnel" on bulletins_resultats;
create policy "lecture resultats personnel" on bulletins_resultats for select
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant' and classe_id = any(mes_classes()))));
drop policy if exists "lecture resultats parent" on bulletins_resultats;
create policy "lecture resultats parent" on bulletins_resultats for select
  using (ecole_id = mon_ecole_id() and est_parent_de(eleve_id)
    and exists (select 1 from ecoles e where e.id = bulletins_resultats.ecole_id and bulletins_resultats.trimestre = any(e.bulletins_publies)));
drop policy if exists "gestion resultats" on bulletins_resultats;
create policy "gestion resultats" on bulletins_resultats for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin()
    and exists (select 1 from eleves el where el.id = bulletins_resultats.eleve_id and el.ecole_id = bulletins_resultats.ecole_id));

-- =====================================================================
-- 80. SUIVI DES NOTES AU FIL DE L'EAU POUR LES PARENTS (2026-10-13)
-- =====================================================================
-- Si l'école l'active, le parent voit les notes des Camps de base de SES
-- enfants dès leur saisie (pas les compositions, qui restent liées à la
-- publication du bulletin), avec le titre des évaluations.
alter table ecoles add column if not exists notes_continues_parents boolean not null default false;
drop policy if exists "lecture notes continues parent" on notes;
create policy "lecture notes continues parent" on notes for select
  using (evaluation_id is not null and est_parent_de(eleve_id)
    and exists (select 1 from ecoles e where e.id = notes.ecole_id and e.notes_continues_parents));
drop policy if exists "lecture evaluations parent" on evaluations;
create policy "lecture evaluations parent" on evaluations for select
  using (ecole_id = mon_ecole_id() and est_parent()
    and exists (select 1 from ecoles e where e.id = evaluations.ecole_id and e.notes_continues_parents)
    and exists (select 1 from parents_eleves pe join eleves el on el.id = pe.eleve_id
                where pe.parent_profile_id = auth.uid() and el.classe_id = evaluations.classe_id));

-- =====================================================================
-- 81. DOUBLE VÉRIFICATION (code à 6 chiffres) — appliquée PAR LA BASE
-- =====================================================================
-- Un compte qui a activé la double vérification (facteur TOTP vérifié)
-- n'accède à AUCUNE donnée tant que sa session n'est pas au niveau aal2
-- (code saisi). Même avec le mot de passe volé, et même en contournant
-- l'application, la base ne renvoie rien. Les comptes sans double
-- vérification fonctionnent comme avant. Exception : « profiles » (pour
-- reconnaître le compte avant la saisie du code).
create or replace function double_verification_ok() returns boolean
language sql stable security definer set search_path = public, auth as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified')
$$;
revoke all on function double_verification_ok() from public, anon;
grant execute on function double_verification_ok() to authenticated;

do $$
declare t record;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity and c.relname <> 'profiles'
  loop
    execute format('drop policy if exists "double verification" on public.%I', t.relname);
    execute format('create policy "double verification" on public.%I as restrictive for all to authenticated using (double_verification_ok()) with check (double_verification_ok())', t.relname);
  end loop;
end $$;

-- =====================================================================
-- 82. RÉCUPÉRATION DE LA DOUBLE VÉRIFICATION (téléphone perdu)
-- =====================================================================
-- Réservé au compte développeur (Console). La réinitialisation supprime le
-- code de la personne (elle se reconnecte avec son seul mot de passe, puis
-- réactive la protection) et est TOUJOURS inscrite au journal d'audit, par
-- la base elle-même, avec le motif.
create or replace function comptes_double_verification(p_ecole uuid)
returns table (user_id uuid, nom text, role text, protege boolean)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  return query
  select p.id, coalesce(p.nom_complet, ''), p.role::text,
    exists (select 1 from auth.mfa_factors f where f.user_id = p.id and f.status = 'verified')
  from profiles p where p.ecole_id = p_ecole and p.role in ('direction','fondation','secretariat','enseignant')
  order by p.role, p.nom_complet;
end $$;
revoke all on function comptes_double_verification(uuid) from public, anon;
grant execute on function comptes_double_verification(uuid) to authenticated;

create or replace function reinitialiser_double_verification(p_user uuid, p_motif text) returns integer
language plpgsql security definer set search_path = public, auth as $$
declare v_ecole uuid; v_nom text; v_role text; n int;
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  if char_length(coalesce(trim(p_motif), '')) < 5 then raise exception 'Indiquez le motif (5 caractères minimum).'; end if;
  select ecole_id, nom_complet, role::text into v_ecole, v_nom, v_role from profiles where id = p_user;
  if v_ecole is null or v_role = 'developpeur' then raise exception 'Compte introuvable ou non autorisé'; end if;
  delete from auth.mfa_factors where user_id = p_user;
  get diagnostics n = row_count;
  insert into journal_console_dev(action, ecole_id, ecole_nom, details, auteur_id)
  values ('reinitialisation_double_verification', v_ecole, (select nom_ecole from ecoles where id = v_ecole),
    jsonb_build_object('compte', v_nom, 'role', v_role, 'motif', left(trim(p_motif), 300), 'codes_supprimes', n), auth.uid());
  return n;
end $$;
revoke all on function reinitialiser_double_verification(uuid, text) from public, anon;
grant execute on function reinitialiser_double_verification(uuid, text) to authenticated;

-- =====================================================================
-- 83. CLASSES DE PLUSIEURS ÉCOLES (2026-10-17) — correction d'un bug majeur
-- =====================================================================
-- Les classes avaient un identifiant fixe (ps, cp1…) unique pour toute la
-- base : une 2e école ne pouvait créer aucune classe. Désormais chaque
-- classe a un « code » de niveau (ps, cp1…) et un identifiant propre à son
-- école (<8 caractères de l'école>-<code>). Les classes existantes de
-- SUCCESS KIDS gardent leur identifiant actuel (aucune donnée déplacée).
alter table classes add column if not exists code text;
update classes set code = id where code is null and id in ('garderie', 'ps', 'ms', 'gs', 'cp1', 'cp2', 'ce1', 'ce2', 'cm1', 'cm2', 'sixieme', 'cinquieme', 'quatrieme', 'troisieme', 'seconde', 'premiere', 'terminale', 'ge1', 'ge2', 'ge3', 'ge4', 'ge5', 'fq1', 'fq2', 'fp1', 'fp2', 'fp3', 'ft1', 'ft2', 'ft3', 'l1', 'l2', 'l3', 'm1', 'm2');
update classes set code = regexp_replace(id, '^demo-[0-9a-f]+-', '') where code is null and id like 'demo-%';
create unique index if not exists classes_code_par_ecole on classes(ecole_id, code) where code is not null;

create or replace function remplir_ecole_demo(p_ecole uuid) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_ecole ecoles%rowtype;
  pre text := 'demo-' || left(replace(p_ecole::text, '-', ''), 6) || '-';
  prenoms_f text[] := array['Awa','Aya','Mariam','Fatou','Adjoua','Affoué','Amenan','Grâce','Esther','Christelle','Divine','Océane','Prisca','Naomi','Ange','Emmanuella'];
  prenoms_m text[] := array['Yao','Koffi','Kouamé','Ibrahim','Moussa','Junior','Emmanuel','Jean-Marc','Ismaël','Christ','Daniel','Samuel','Boris','Ange','Elie','Prince'];
  noms text[] := array['KOUASSI','KONÉ','TRAORÉ','YAO','BAMBA','N''GUESSAN','OUATTARA','COULIBALY','KOFFI','DIABATÉ','TOURÉ','ASSI','BROU','KACOU','ZADI','GNAHORÉ','SANOGO','DIARRA','AKA','TANOH'];
  classes text[][] := array[['ps','Petite Section','Maternelle'],['ms','Moyenne Section','Maternelle'],['gs','Grande Section','Maternelle'],
                            ['cp1','CP1','Primaire'],['cp2','CP2','Primaire'],['ce1','CE1','Primaire'],['ce2','CE2','Primaire'],['cm1','CM1','Primaire'],['cm2','CM2','Primaire']];
  mat_mat text[] := array['Langage','Graphisme','Éveil Scientifique','Activités Numériques'];
  mat_pri text[] := array['Français','Mathématiques','Sciences d''Observation','Histoire-Géographie','Anglais'];
  i int; j int; k int; n int := 0; age int; v_ens uuid; v_el uuid; v_cl text; v_cycle text; v_sexe text; v_nom text; v_jour date; v_r float; v_mat text;
  ens_ids uuid[] := '{}';
begin
  if not (est_developpeur() or session_user = 'postgres') then raise exception 'Réservé au compte développeur'; end if;
  select * into v_ecole from ecoles where id = p_ecole;
  if not found then raise exception 'École introuvable'; end if;
  if not v_ecole.est_demo then raise exception 'Refusé : cette école n''est pas une école de démonstration'; end if;
  if exists (select 1 from eleves where ecole_id = p_ecole) then raise exception 'Refusé : cette école a déjà des élèves'; end if;
  perform setseed(0.42);

  update ecoles set directeur_nom = coalesce(nullif(directeur_nom, ''), 'M. Directeur Démo'),
    telephone = coalesce(nullif(telephone, ''), '00 00 00 00 00'), adresse = coalesce(nullif(adresse, ''), 'Abidjan — école de démonstration')
  where id = p_ecole;

  -- Classes et enseignants (un titulaire par classe)
  for i in 1 .. array_length(classes, 1) loop
    v_cl := pre || classes[i][1];
    insert into classes(id, ecole_id, nom, cycle, code) values (v_cl, p_ecole, classes[i][2], classes[i][3], classes[i][1]);
    insert into enseignants(ecole_id, matricule, nom, prenom, sexe, telephone, classes_assignees, matieres, date_embauche, statut)
    values (p_ecole, 'ENS-' || lpad(i::text, 3, '0'), noms[1 + (i * 7) % array_length(noms, 1)],
      case when i % 2 = 0 then prenoms_m[1 + i] else prenoms_f[1 + i] end, case when i % 2 = 0 then 'M' else 'F' end,
      '00 00 00 01 ' || lpad(i::text, 2, '0'), array[v_cl], case when classes[i][3] = 'Maternelle' then mat_mat else mat_pri end,
      date '2021-09-01' + (i * 37), 'Actif') returning id into v_ens;
    update classes set titulaire_id = v_ens where id = v_cl;
    ens_ids := ens_ids || v_ens;
  end loop;

  -- Grille de scolarité commune
  insert into echeances_scolarite(ecole_id, label, montant, date_echeance, ordre) values
    (p_ecole, 'Inscription', 50000, current_date - 40, 1),
    (p_ecole, '1re tranche', 150000, current_date + 10, 2),
    (p_ecole, '2e tranche', 125000, current_date + 75, 3),
    (p_ecole, '3e tranche', 125000, current_date + 150, 4);

  -- Élèves (8 par classe), présences des 10 derniers jours de classe, notes, paiements
  for i in 1 .. array_length(classes, 1) loop
    v_cl := pre || classes[i][1]; v_cycle := classes[i][3];
    age := case classes[i][1] when 'ps' then 3 when 'ms' then 4 when 'gs' then 5 when 'cp1' then 6 when 'cp2' then 7 when 'ce1' then 8 when 'ce2' then 9 when 'cm1' then 10 else 11 end;
    for j in 1 .. 8 loop
      n := n + 1;
      v_sexe := case when random() < 0.5 then 'F' else 'M' end;
      v_nom := noms[1 + floor(random() * array_length(noms, 1))::int];
      insert into eleves(ecole_id, matricule, nom, prenom, sexe, date_naissance, classe_id, parent_nom, parent_tel, parent_adresse, date_inscription, statut)
      values (p_ecole, 'EL-' || lpad(n::text, 4, '0'), v_nom,
        case when v_sexe = 'F' then prenoms_f[1 + floor(random() * 16)::int] else prenoms_m[1 + floor(random() * 16)::int] end, v_sexe,
        (current_date - make_interval(years => age))::date - (floor(random() * 300))::int,
        v_cl, initcap(lower(v_nom)) || ' ' || case when random() < 0.5 then prenoms_f[1 + floor(random() * 16)::int] else prenoms_m[1 + floor(random() * 16)::int] end,
        '00 00 00 ' || lpad((n / 100)::text, 2, '0') || ' ' || lpad((n % 100)::text, 2, '0'), 'Abidjan', current_date - 40 - (n % 10), 'Actif')
      returning id into v_el;
      -- présences
      for k in 0 .. 13 loop
        v_jour := current_date - k;
        continue when extract(isodow from v_jour) > 5;
        v_r := random();
        insert into presences_eleves(ecole_id, date, classe_id, eleve_id, statut, motif)
        values (p_ecole, v_jour, v_cl, v_el, case when v_r < 0.05 then 'Absent' when v_r < 0.08 then 'Retard' else 'Présent' end,
                case when v_r < 0.03 then 'Maladie' else null end);
      end loop;
      -- notes du 1er trimestre
      foreach v_mat in array (case when v_cycle = 'Maternelle' then mat_mat else mat_pri end) loop
        insert into notes(ecole_id, eleve_id, matiere, note, note_sur, trimestre, type, date)
        values (p_ecole, v_el, v_mat, round((8 + random() * 11)::numeric, 1), 20, 'Trimestre 1', 'Devoir', current_date - 20),
               (p_ecole, v_el, v_mat, round((7 + random() * 12)::numeric, 1), 20, 'Trimestre 1', 'Composition', current_date - 5);
      end loop;
      -- paiements : inscription pour tous, 1re tranche pour 70 %
      insert into paiements_scolarite(ecole_id, eleve_id, montant, tranche, date, mode_paiement)
      values (p_ecole, v_el, 50000, 'Inscription', current_date - 30 - (n % 15), case when n % 3 = 0 then 'Mobile Money' else 'Espèces' end);
      if random() < 0.7 then
        insert into paiements_scolarite(ecole_id, eleve_id, montant, tranche, date, mode_paiement)
        values (p_ecole, v_el, 150000, '1re tranche', current_date - (n % 20), case when n % 2 = 0 then 'Mobile Money' else 'Espèces' end);
      end if;
    end loop;
  end loop;

  -- Pointage des enseignants (aujourd'hui)
  insert into presences_enseignants(ecole_id, date, enseignant_id, statut)
  select p_ecole, current_date, x, case when random() < 0.9 then 'Présent' else 'Retard' end from unnest(ens_ids) x;

  -- Devoirs, agenda, cantine
  insert into devoirs(ecole_id, classe_id, matiere, travail, pour_le) values
    (p_ecole, pre || 'cp1', 'Mathématiques', 'Exercices 2 et 3 page 18', current_date + 1),
    (p_ecole, pre || 'ce2', 'Français', 'Apprendre la poésie « Le petit oiseau »', current_date + 2),
    (p_ecole, pre || 'cm2', 'Histoire-Géographie', 'Réviser la leçon sur les régions de Côte d’Ivoire', current_date + 3);
  insert into evenements_agenda(ecole_id, titre, description, type, date_debut, date_fin, classe_ids, demande_reponse) values
    (p_ecole, 'Réunion des parents', 'Présentation des résultats du 1er trimestre', 'reunion', current_date + 5, current_date + 5, null, 'presence'),
    (p_ecole, 'Sortie au Parc national du Banco', 'Prévoir casquette et gourde', 'sortie', current_date + 12, current_date + 12, array[pre || 'ce2', pre || 'cm1'], 'autorisation'),
    (p_ecole, 'Compositions du 1er trimestre', '', 'examen', current_date + 20, current_date + 24, null, null);
  insert into menus_cantine(ecole_id, date, repas, gouter)
  select p_ecole, d::date, (array['Riz sauce graine, poisson','Attiéké poisson braisé','Riz gras au poulet','Foutou sauce arachide','Spaghetti à la viande'])[extract(isodow from d)::int],
    (array['Banane','Bouillie de mil','Mangue','Yaourt','Biscuits'])[extract(isodow from d)::int]
  from generate_series(date_trunc('week', current_date), date_trunc('week', current_date) + interval '4 days', interval '1 day') d;

  return format('%s élèves, %s classes, %s enseignants créés (fictifs)', n, array_length(classes, 1), array_length(ens_ids, 1));
end $$;
-- =====================================================================
-- 84. Recherche d'élève pendant l'inscription d'un parent : anti-aspiration
--     (2026-10-18). Avant : tout compte Google connecté pouvait chercher
--     sans limite avec 3 lettres et reconstituer la liste des élèves.
--     Maintenant : enfants proposés d'abord par le téléphone du parent
--     (identique à la fiche), recherche par DÉBUT de nom seulement,
--     20 recherches par heure et par compte, journal invisible (7 jours).
-- =====================================================================
create table if not exists recherches_demande (
  id bigserial primary key,
  user_id uuid not null default auth.uid(),
  ecole_id uuid,
  created_at timestamptz not null default now()
);
create index if not exists recherches_demande_user on recherches_demande (user_id, created_at);
alter table recherches_demande enable row level security;
-- aucune politique « permissive » : personne ne lit ni n'écrit cette table
-- depuis l'application ; seule la fonction ci-dessous y écrit.
drop policy if exists "double verification" on recherches_demande;
create policy "double verification" on recherches_demande as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

drop function if exists rechercher_eleves_demande(uuid, text);
create or replace function rechercher_eleves_demande(p_ecole uuid, p_texte text, p_tel text default null)
returns table (id uuid, prenom text, nom text, classe text)
language plpgsql volatile security definer set search_path = public as $$
declare
  t text := lower(trim(coalesce(p_texte, '')));
  v_tel text := right(regexp_replace(regexp_replace(coalesce(p_tel, ''), '\D', '', 'g'), '^225', ''), 10);
  n int;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  select count(*) into n from recherches_demande r where r.user_id = auth.uid() and r.created_at > now() - interval '1 hour';
  if n >= 20 then raise exception 'Trop de recherches : réessayez dans une heure, ou demandez l’aide de l’école.'; end if;
  insert into recherches_demande (user_id, ecole_id) values (auth.uid(), p_ecole);
  delete from recherches_demande r where r.created_at < now() - interval '7 days';

  -- 1) Téléphone du parent identique à celui de la fiche : ses enfants directement
  if char_length(v_tel) = 10 then
    return query
      select e.id, e.prenom, e.nom, c.nom
      from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
      left join classes c on c.id = e.classe_id
      where e.ecole_id = p_ecole and e.statut = 'Actif'
        and regexp_replace(coalesce(e.parent_tel, ''), '\D', '', 'g') like '%' || v_tel || '%'
      order by e.nom, e.prenom limit 8;
    if found then return; end if;
  end if;

  -- 2) Sinon : recherche par le DÉBUT d'un mot du nom ou du prénom (3 lettres minimum)
  if char_length(t) < 3 then return; end if;
  return query
    select e.id, e.prenom, e.nom, c.nom
    from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
    left join classes c on c.id = e.classe_id
    where e.ecole_id = p_ecole and e.statut = 'Actif'
      and (' ' || lower(e.nom || ' ' || e.prenom)) like '% ' || t || '%'
    order by e.nom, e.prenom limit 8;
end $$;
revoke all on function rechercher_eleves_demande(uuid, text, text) from public, anon;
grant execute on function rechercher_eleves_demande(uuid, text, text) to authenticated;
-- =====================================================================
-- 85. Demandes d'accès : champs bornés et e-mail non falsifiable (2026-10-18)
--     L'e-mail affiché à la direction est forcément celui du compte Google
--     qui fait la demande ; tailles maximales contre le remplissage abusif.
-- =====================================================================
alter table demandes_acces drop constraint if exists demandes_acces_tailles;
alter table demandes_acces add constraint demandes_acces_tailles check (
  char_length(nom) <= 120 and char_length(coalesce(message, '')) <= 1000
  and char_length(coalesce(telephone, '')) <= 40
  and coalesce(cardinality(eleve_ids), 0) <= 10 and coalesce(cardinality(classe_ids), 0) <= 30);
drop policy if exists "creation demande acces" on demandes_acces;
create policy "creation demande acces" on demandes_acces for insert
  with check (
    user_id = auth.uid() and statut = 'en_attente' and traite_par is null
    and email is not distinct from (auth.jwt() ->> 'email')
    and not exists (select 1 from profiles p where p.id = auth.uid())
  );
-- =====================================================================
-- 86. Tailles maximales des textes écrits par les parents (2026-10-18)
--     (le formulaire limite déjà la saisie ; la base le garantit aussi)
-- =====================================================================
alter table messages_internes drop constraint if exists messages_internes_tailles;
alter table messages_internes add constraint messages_internes_tailles check (char_length(contenu) <= 5000 and char_length(coalesce(auteur_nom, '')) <= 150);
alter table suggestions drop constraint if exists suggestions_tailles;
alter table suggestions add constraint suggestions_tailles check (char_length(coalesce(contenu, '')) <= 3000 and char_length(coalesce(auteur_nom, '')) <= 150 and char_length(coalesce(auteur_role, '')) <= 40);
alter table publication_commentaires drop constraint if exists publication_commentaires_auteur;
alter table publication_commentaires add constraint publication_commentaires_auteur check (char_length(coalesce(auteur_nom, '')) <= 150);
alter table objets_perdus drop constraint if exists objets_perdus_parent_nom;
alter table objets_perdus add constraint objets_perdus_parent_nom check (char_length(coalesce(parent_nom, '')) <= 150);
alter table absences_signalees drop constraint if exists absences_signalees_parent_nom;
alter table absences_signalees add constraint absences_signalees_parent_nom check (char_length(coalesce(parent_nom, '')) <= 150);
-- =====================================================================
-- 87. Photos et vidéos de Vie de l'école : lecture du FICHIER soumise aux
--     mêmes règles que la publication (2026-10-18). Avant : tout compte
--     de l'école (portier, parents de toutes les classes) pouvait lire un
--     fichier dont il connaissait le chemin. Maintenant : seulement si la
--     personne a le droit de voir la publication (classe de son enfant,
--     ou toute l'école ; personnel) et a passé la double vérification.
-- =====================================================================
drop policy if exists "publications lecture ecole" on storage.objects;
create policy "publications lecture ecole" on storage.objects for select to authenticated
  using (
    bucket_id = 'publications'
    and (storage.foldername(name))[1] = (public.mon_ecole_id())::text
    and exists (select 1 from public.publications p
                where p.id::text = (storage.foldername(name))[2]
                  and public.peut_voir_publication(p.ecole_id, p.classe_ids))
    and public.double_verification_ok()
  );
-- =====================================================================
-- 88. Civilité, matières des enseignants, scolarité réservée (2026-10-18)
-- =====================================================================
-- a) Civilité (Monsieur / Madame) pour les salutations : chacun la choisit
--    pour lui-même seulement (aucune autre colonne du profil modifiable).
alter table profiles add column if not exists civilite text check (civilite in ('M', 'F'));
create or replace function definir_civilite(p_civilite text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  if p_civilite not in ('M', 'F') then raise exception 'Civilité invalide'; end if;
  update profiles set civilite = p_civilite where id = auth.uid();
end $$;
revoke all on function definir_civilite(text) from public, anon;
grant execute on function definir_civilite(text) to authenticated;

-- b) Matières : un enseignant qui a des matières cochées ne voit et ne saisit
--    que celles-ci (dans ses classes). Sans matière cochée : toutes (cas du primaire).
create or replace function mes_matieres() returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(matieres, '{}') from enseignants where id = mon_enseignant_id()
$$;
create or replace function matiere_autorisee(p_matiere text) returns boolean
language sql stable security definer set search_path = public as $$
  select mon_role() is distinct from 'enseignant'::role_utilisateur
      or coalesce(trim(p_matiere), '') = ''
      or coalesce(cardinality(mes_matieres()), 0) = 0
      or lower(trim(p_matiere)) in (select lower(trim(m)) from unnest(mes_matieres()) m)
$$;
revoke all on function mes_matieres() from public, anon;
revoke all on function matiere_autorisee(text) from public, anon;
grant execute on function mes_matieres() to authenticated;
grant execute on function matiere_autorisee(text) to authenticated;

drop policy if exists "acces notes" on notes;
create policy "acces notes" on notes for all using (
  ecole_id = mon_ecole_id() and (est_perso_admin() or (
    exists (select 1 from eleves e where e.id = notes.eleve_id and e.classe_id = any (mes_classes()))
    and matiere_autorisee(notes.matiere))));

drop policy if exists "acces evaluations" on evaluations;
create policy "acces evaluations" on evaluations for all
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant'::role_utilisateur
    and classe_id = any (mes_classes()) and matiere_autorisee(matiere))))
  with check (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant'::role_utilisateur
    and classe_id = any (mes_classes()) and matiere_autorisee(matiere)))
    and exists (select 1 from classes c where c.id = evaluations.classe_id and c.ecole_id = evaluations.ecole_id));

drop policy if exists "gestion devoirs" on devoirs;
create policy "gestion devoirs" on devoirs for all
  using (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant'::role_utilisateur
    and classe_id = any (mes_classes()) and matiere_autorisee(matiere))))
  with check (ecole_id = mon_ecole_id() and (est_perso_admin() or (mon_role() = 'enseignant'::role_utilisateur
    and classe_id = any (mes_classes()) and matiere_autorisee(matiere)))
    and exists (select 1 from classes c where c.id = devoirs.classe_id and c.ecole_id = devoirs.ecole_id));

drop policy if exists "acces programmes" on programmes;
create policy "acces programmes" on programmes for all using (
  ecole_id = mon_ecole_id() and (est_perso_admin() or (classe_id = any (mes_classes()) and matiere_autorisee(matiere))));

-- c) Scolarité : montants annuels (classes.frais_scolarite) et échéances /
--    tranches : modification réservée à la direction et à la fondation.
drop policy if exists "acces echeances_scolarite" on echeances_scolarite;
create policy "acces echeances_scolarite" on echeances_scolarite for all
  using (ecole_id = mon_ecole_id() and est_admin())
  with check (ecole_id = mon_ecole_id() and est_admin());

create or replace function garder_frais_scolarite() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not est_admin() then
    if tg_op = 'INSERT' and coalesce(new.frais_scolarite, 0) <> 0 then
      raise exception 'Seules la direction et la fondation peuvent définir la scolarité.';
    elsif tg_op = 'UPDATE' and new.frais_scolarite is distinct from old.frais_scolarite then
      raise exception 'Seules la direction et la fondation peuvent modifier la scolarité.';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists garder_frais_scolarite on classes;
create trigger garder_frais_scolarite before insert or update on classes
  for each row execute function garder_frais_scolarite();
-- =====================================================================
-- 89. « Comment voudriez-vous que je vous appelle ? » (2026-10-18)
--     Chaque utilisateur choisit son titre (civilité) et le nom à utiliser
--     dans les salutations — pour lui-même seulement.
-- =====================================================================
alter table profiles add column if not exists nom_appel text check (char_length(nom_appel) between 1 and 80);
create or replace function definir_appellation(p_civilite text, p_nom text) returns void
language plpgsql security definer set search_path = public as $$
declare v text := btrim(regexp_replace(coalesce(p_nom, ''), '\s+', ' ', 'g'));
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  if p_civilite not in ('M', 'F') then raise exception 'Choisissez votre titre.'; end if;
  if char_length(v) < 1 or char_length(v) > 80 then raise exception 'Indiquez le nom à utiliser (80 caractères au plus).'; end if;
  if v ~ '[<>{}]' then raise exception 'Caractères non autorisés dans le nom.'; end if;
  update profiles set civilite = p_civilite, nom_appel = v where id = auth.uid();
end $$;
revoke all on function definir_appellation(text, text) from public, anon;
grant execute on function definir_appellation(text, text) to authenticated;
-- =====================================================================
-- 90. Année scolaire sur les données qui en dépendent (2026-2027) — étape 1
--     de la fin d'année : chaque paiement, cotisation, note, évaluation,
--     échéance, appréciation et résultat de bulletin porte son année
--     scolaire (remplie automatiquement avec l'année en cours de l'école).
--     Invisible pour l'école ; servira au passage à l'année suivante.
-- =====================================================================
create or replace function fixer_annee_scolaire() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.annee_scolaire is null or new.annee_scolaire = '' then
      select annee_scolaire into new.annee_scolaire from ecoles where id = new.ecole_id;
    end if;
  else
    new.annee_scolaire := old.annee_scolaire;   -- une donnée ne change jamais d'année
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['paiements_scolarite','paiements_cotisations','notes','evaluations','echeances_scolarite','bulletins_commentaires','bulletins_resultats'] loop
    execute format('alter table public.%I add column if not exists annee_scolaire text', t);
    execute format('update public.%I x set annee_scolaire = e.annee_scolaire from public.ecoles e where e.id = x.ecole_id and x.annee_scolaire is null', t);
    execute format('drop trigger if exists fixer_annee_scolaire on public.%I', t);
    execute format('create trigger fixer_annee_scolaire before insert or update on public.%I for each row execute function fixer_annee_scolaire()', t);
    execute format('create index if not exists %I on public.%I (ecole_id, annee_scolaire)', t || '_annee', t);
  end loop;
end $$;
-- =====================================================================
-- 91. Santé des écoles : demandes d'accès en attente (2026-10-18)
-- =====================================================================
drop function if exists sante_ecoles();
create or replace function sante_ecoles()
returns table (ecole_id uuid, eleves_actifs int, eleves_relies int, enseignants int, jours_appel_7j int,
               paiements_30j int, publications int, telephones_abonnes int, derniere_activite date,
               comptes_enseignants int, devoirs_30j int, messages_parents_30j int, messages_lus_30j int, preinscriptions_30j int,
               demandes_attente int, plus_ancienne_demande_jours int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au compte développeur'; end if;
  return query
  select e.id,
    (select count(*)::int from eleves el where el.ecole_id = e.id and el.statut = 'Actif'),
    (select count(distinct pe.eleve_id)::int from parents_eleves pe join eleves el on el.id = pe.eleve_id where pe.ecole_id = e.id and el.statut = 'Actif'),
    (select count(*)::int from enseignants t where t.ecole_id = e.id and t.statut = 'Actif'),
    (select count(distinct p.date)::int from presences_eleves p where p.ecole_id = e.id and p.date >= current_date - 7),
    (select count(*)::int from paiements_scolarite ps where ps.ecole_id = e.id and ps.date >= current_date - 30),
    (select count(*)::int from publications pu where pu.ecole_id = e.id),
    (select count(*)::int from push_abonnements pa where pa.ecole_id = e.id),
    greatest(
      (select max(p.date) from presences_eleves p where p.ecole_id = e.id),
      (select max(ps.date) from paiements_scolarite ps where ps.ecole_id = e.id),
      (select max(pu.created_at)::date from publications pu where pu.ecole_id = e.id),
      (select max(m.created_at)::date from messages_internes m where m.ecole_id = e.id),
      (select max(d.created_at)::date from devoirs d where d.ecole_id = e.id),
      (select max(el.date_inscription) from eleves el where el.ecole_id = e.id and el.date_inscription <= current_date)
    ),
    (select count(*)::int from profiles pr where pr.ecole_id = e.id and pr.role = 'enseignant' and pr.enseignant_id is not null),
    (select count(*)::int from devoirs d where d.ecole_id = e.id and d.created_at >= now() - interval '30 days'),
    (select count(*)::int from messages_internes m where m.ecole_id = e.id and m.destinataire_type = 'parent' and m.created_at >= now() - interval '30 days'),
    (select count(*)::int from messages_internes m where m.ecole_id = e.id and m.destinataire_type = 'parent' and m.lu and m.created_at >= now() - interval '30 days'),
    (select count(*)::int from preinscriptions pi where pi.ecole_id = e.id and pi.created_at >= now() - interval '30 days'),
    (select count(*)::int from demandes_acces da where da.ecole_id = e.id and da.statut = 'en_attente'),
    (select (current_date - min(da.created_at)::date)::int from demandes_acces da where da.ecole_id = e.id and da.statut = 'en_attente')
  from ecoles e;
end $$;
revoke all on function sante_ecoles() from public, anon;
grant execute on function sante_ecoles() to authenticated;
-- =====================================================================
-- 92. FAILLE CORRIGÉE (2026-10-18) : pour un compte connecté SANS profil
--     (ex. inscription Google pas encore validée), est_developpeur() etc.
--     renvoyaient NULL au lieu de false ; dans les fonctions « if not
--     est_developpeur() then raise », NULL ne bloquait pas : sante_ecoles,
--     comptes_double_verification, reinitialiser_double_verification,
--     preparer/remplir_ecole_demo, erreurs_recentes étaient appelables.
--     Toutes les vérifications de rôle renvoient désormais true ou false.
-- =====================================================================
create or replace function est_developpeur() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select role = 'developpeur' from profiles where id = auth.uid()), false)
$$;
create or replace function est_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role() in ('direction','fondation'), false)
$$;
create or replace function est_perso_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role() in ('secretariat','direction','fondation'), false)
$$;
create or replace function est_parent() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role() = 'parent', false)
$$;
create or replace function est_portier() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role() = 'portier', false)
$$;
create or replace function developpeur_a_acces(p_ecole_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select est_developpeur() and exists (select 1 from ecoles where id = p_ecole_id and acces_support_developpeur)
$$;
-- 93. remplir_notification_portier : comparaison sûre (is distinct from) — 2026-10-18
CREATE OR REPLACE FUNCTION public.remplir_notification_portier()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_eleve record;
begin
  select id, nom, prenom, classe_id, ecole_id into v_eleve from eleves where id = new.eleve_id;
  if v_eleve is null or v_eleve.ecole_id is distinct from mon_ecole_id() then
    raise exception 'Ã‰lÃ¨ve introuvable dans votre Ã©cole';
  end if;
  new.ecole_id := v_eleve.ecole_id;
  new.eleve_nom := v_eleve.prenom || ' ' || v_eleve.nom;
  new.classe_id := v_eleve.classe_id;
  new.vue := false;
  return new;
end;
$function$
;
-- =====================================================================
-- 94. PROFILS : plus aucune écriture directe depuis l'application
--     (2026-10-18). La règle « gestion profils par admin » permettait à
--     une direction de modifier n'importe quel profil de son école, y
--     compris le RÔLE (jusqu'à « développeur »). Aucun écran ne s'en
--     servait : les comptes sont créés par les fonctions serveur sécurisées
--     (validation des demandes, création d'école, comptes parents).
--     + verrou : le rôle « développeur » ne peut être donné que par les
--       outils serveur, jamais par un utilisateur connecté.
-- =====================================================================
drop policy if exists "gestion profils par admin" on profiles;

create or replace function verrou_role_developpeur() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'developpeur' and (tg_op = 'INSERT' or old.role is distinct from 'developpeur')
     and auth.uid() is not null then
    raise exception 'Le rôle développeur ne peut pas être attribué depuis l’application.';
  end if;
  return new;
end $$;
drop trigger if exists verrou_role_developpeur on profiles;
create trigger verrou_role_developpeur before insert or update on profiles
  for each row execute function verrou_role_developpeur();
-- =====================================================================
-- 95. École : réglages réservés au développeur (2026-10-18). Une direction
--     pouvait modifier « actif » (réactiver une école suspendue),
--     « limite_remplissage_mensuelle » (quota du remplissage intelligent,
--     payant) et « est_demo ». Désormais seuls le développeur et les
--     outils serveur peuvent les changer ; le reste de la fiche école reste
--     modifiable par la direction / la fondation.
-- =====================================================================
create or replace function verrou_reglages_plateforme() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not est_developpeur() and (
       new.actif is distinct from old.actif
    or new.limite_remplissage_mensuelle is distinct from old.limite_remplissage_mensuelle
    or new.est_demo is distinct from old.est_demo) then
    raise exception 'Ce réglage est géré par EcoMaZ (activation, quota, démonstration).';
  end if;
  return new;
end $$;
drop trigger if exists verrou_reglages_plateforme on ecoles;
create trigger verrou_reglages_plateforme before update on ecoles
  for each row execute function verrou_reglages_plateforme();
-- =====================================================================
-- 96. Journal d'audit comptable tenu par la BASE (2026-10-18)
--     Avant : écrit par l'application (« au mieux »), contournable, et
--     falsifiable (tout compte de l'école pouvait y ajouter des lignes).
--     Désormais : chaque création / modification / suppression d'un
--     paiement de scolarité, cotisation, vente, salaire ou dépense est
--     journalisée automatiquement ; plus aucune écriture directe ;
--     le journal n'est jamais modifiable ni effaçable.
-- =====================================================================
create or replace function journaliser_compta() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_nom text; v_role text; v_ecole uuid;
begin
  select nom_complet, role::text into v_nom, v_role from profiles where id = auth.uid();
  v_ecole := coalesce((case when tg_op = 'DELETE' then old.ecole_id else new.ecole_id end), mon_ecole_id());
  insert into journal_compta (ecole_id, table_cible, enregistrement_id, action, donnees_avant, donnees_apres, auteur_id, auteur_nom, auteur_role)
  values (v_ecole, tg_table_name,
          (case when tg_op = 'DELETE' then old.id else new.id end),
          (case tg_op when 'INSERT' then 'creation' when 'UPDATE' then 'modification' else 'suppression' end),
          (case when tg_op = 'INSERT' then null else to_jsonb(old) end),
          (case when tg_op = 'DELETE' then null else to_jsonb(new) end),
          auth.uid(), coalesce(v_nom, case when auth.uid() is null then 'Système' else '' end), coalesce(v_role, ''));
  return coalesce(new, old);
end $$;

do $$
declare t text;
begin
  foreach t in array array['paiements_scolarite','paiements_cotisations','ventes_gadgets','paiements_salaires','depenses'] loop
    execute format('drop trigger if exists journaliser_compta on public.%I', t);
    execute format('create trigger journaliser_compta after insert or update or delete on public.%I for each row execute function journaliser_compta()', t);
  end loop;
end $$;

-- Plus d'écriture directe dans le journal depuis l'application
drop policy if exists "creation journal_compta" on journal_compta;
-- =====================================================================
-- 97. Paiements déjà enregistrés : modification / suppression réservées à
--     la direction et la fondation (décision de Vehi, 2026-10-18).
--     Le secrétariat encaisse (ajout) et consulte ; tout reste journalisé
--     (section 96).
-- =====================================================================
do $$
declare t text;
begin
  foreach t in array array['paiements_scolarite','paiements_cotisations','ventes_gadgets'] loop
    execute format('drop policy if exists %I on public.%I', 'acces ' || t, t);
    execute format('create policy %I on public.%I for select using (ecole_id = mon_ecole_id() and est_perso_admin())', 'lecture ' || t || ' personnel', t);
    execute format('create policy %I on public.%I for insert with check (ecole_id = mon_ecole_id() and est_perso_admin())', 'encaissement ' || t, t);
    execute format('create policy %I on public.%I for update using (ecole_id = mon_ecole_id() and est_admin()) with check (ecole_id = mon_ecole_id() and est_admin())', 'modification ' || t || ' direction', t);
    execute format('create policy %I on public.%I for delete using (ecole_id = mon_ecole_id() and est_admin())', 'suppression ' || t || ' direction', t);
  end loop;
end $$;
-- =====================================================================
-- 98. Notes : historique des modifications + verrou après publication
--     (décision de Vehi, 2026-10-18). Toute modification ou suppression
--     d'une note est historisée par la base (qui, quand, avant/après).
--     Quand les bulletins d'un trimestre sont publiés (année en cours),
--     les notes de ce trimestre ne peuvent plus être ajoutées, modifiées
--     ou supprimées que par la direction / la fondation.
-- =====================================================================
create table if not exists journal_notes (
  id bigserial primary key,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  note_id uuid,
  eleve_id uuid,
  matiere text, trimestre text, annee_scolaire text,
  action text not null check (action in ('modification','suppression','ajout_apres_publication')),
  note_avant numeric, note_apres numeric,
  auteur_id uuid, auteur_nom text default '', auteur_role text default '',
  created_at timestamptz not null default now()
);
create index if not exists journal_notes_ecole on journal_notes (ecole_id, created_at desc);
alter table journal_notes enable row level security;
drop policy if exists "lecture journal_notes" on journal_notes;
create policy "lecture journal_notes" on journal_notes for select using (ecole_id = mon_ecole_id() and est_admin());
drop policy if exists "double verification" on journal_notes;
create policy "double verification" on journal_notes as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

create or replace function verrou_et_journal_notes() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record; e record; v_nom text; v_role text; publie boolean;
begin
  r := case when tg_op = 'DELETE' then old else new end;
  select annee_scolaire, coalesce(bulletins_publies, '{}') bp into e from ecoles where id = r.ecole_id;
  publie := r.trimestre = any (e.bp) and coalesce(r.annee_scolaire, e.annee_scolaire) = e.annee_scolaire;
  if tg_op = 'UPDATE' then
    publie := publie or (old.trimestre = any (e.bp) and coalesce(old.annee_scolaire, e.annee_scolaire) = e.annee_scolaire);
  end if;
  if publie and auth.uid() is not null and not est_admin() then
    raise exception 'Les bulletins du % sont publiés : seule la direction peut encore modifier ces notes.', r.trimestre;
  end if;
  if tg_op = 'INSERT' and not publie then return new; end if;
  if tg_op = 'UPDATE' and old.note is not distinct from new.note and old.matiere is not distinct from new.matiere and old.trimestre is not distinct from new.trimestre then
    return new;   -- rien de visible n'a changé
  end if;
  select nom_complet, role::text into v_nom, v_role from profiles where id = auth.uid();
  insert into journal_notes (ecole_id, note_id, eleve_id, matiere, trimestre, annee_scolaire, action, note_avant, note_apres, auteur_id, auteur_nom, auteur_role)
  values (r.ecole_id, r.id, r.eleve_id, r.matiere, r.trimestre, r.annee_scolaire,
          case tg_op when 'INSERT' then 'ajout_apres_publication' when 'UPDATE' then 'modification' else 'suppression' end,
          case when tg_op = 'INSERT' then null else old.note end,
          case when tg_op = 'DELETE' then null else new.note end,
          auth.uid(), coalesce(v_nom, ''), coalesce(v_role, ''));
  return case when tg_op = 'DELETE' then old else new end;
end $$;
drop trigger if exists verrou_et_journal_notes on notes;
create trigger verrou_et_journal_notes before insert or update or delete on notes
  for each row execute function verrou_et_journal_notes();
-- =====================================================================
-- 99. Appréciations des bulletins : même verrou que les notes après
--     publication du trimestre (année en cours) — direction / fondation
--     seulement (2026-10-18, cohérent avec la décision de Vehi).
-- =====================================================================
create or replace function verrou_appreciations() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record; e record;
begin
  r := case when tg_op = 'DELETE' then old else new end;
  select annee_scolaire, coalesce(bulletins_publies, '{}') bp into e from ecoles where id = r.ecole_id;
  if r.trimestre = any (e.bp) and coalesce(r.annee_scolaire, e.annee_scolaire) = e.annee_scolaire
     and auth.uid() is not null and not est_admin() then
    raise exception 'Les bulletins du % sont publiés : seule la direction peut encore modifier l’appréciation.', r.trimestre;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
drop trigger if exists verrou_appreciations on bulletins_commentaires;
create trigger verrou_appreciations before insert or update or delete on bulletins_commentaires
  for each row execute function verrou_appreciations();
-- =====================================================================
-- 100. Compteur du jour au portail (DESIGN.md §11 Console Portier) :
--      uniquement un NOMBRE (signalements d'aujourd'hui de son école),
--      aucun nom — 2026-10-18.
-- =====================================================================
create or replace function compteur_portier_jour() returns int
language sql stable security definer set search_path = public as $$
  select case when est_portier() or est_perso_admin() then
    (select count(*)::int from notifications_portier
      where ecole_id = mon_ecole_id() and created_at >= date_trunc('day', now()) and created_at < date_trunc('day', now()) + interval '1 day')
  else null end
$$;
revoke all on function compteur_portier_jour() from public, anon;
grant execute on function compteur_portier_jour() to authenticated;
-- 101. Recherche d'élève (inscription) : la limite de 20/heure ne s'applique
--      pas au personnel administratif (qui voit déjà tous les élèves) — 2026-10-18
create or replace function rechercher_eleves_demande(p_ecole uuid, p_texte text, p_tel text default null)
returns table (id uuid, prenom text, nom text, classe text)
language plpgsql volatile security definer set search_path = public as $$
declare
  t text := lower(trim(coalesce(p_texte, '')));
  v_tel text := right(regexp_replace(regexp_replace(coalesce(p_tel, ''), '\D', '', 'g'), '^225', ''), 10);
  n int;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  if not est_perso_admin() then
    select count(*) into n from recherches_demande r where r.user_id = auth.uid() and r.created_at > now() - interval '1 hour';
    if n >= 20 then raise exception 'Trop de recherches : réessayez dans une heure, ou demandez l’aide de l’école.'; end if;
    insert into recherches_demande (user_id, ecole_id) values (auth.uid(), p_ecole);
  end if;
  delete from recherches_demande r where r.created_at < now() - interval '7 days';
  if char_length(v_tel) = 10 then
    return query
      select e.id, e.prenom, e.nom, c.nom
      from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
      left join classes c on c.id = e.classe_id
      where e.ecole_id = p_ecole and e.statut = 'Actif'
        and regexp_replace(coalesce(e.parent_tel, ''), '\D', '', 'g') like '%' || v_tel || '%'
      order by e.nom, e.prenom limit 8;
    if found then return; end if;
  end if;
  if char_length(t) < 3 then return; end if;
  return query
    select e.id, e.prenom, e.nom, c.nom
    from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
    left join classes c on c.id = e.classe_id
    where e.ecole_id = p_ecole and e.statut = 'Actif'
      and (' ' || lower(e.nom || ' ' || e.prenom)) like '% ' || t || '%'
    order by e.nom, e.prenom limit 8;
end $$;
-- =====================================================================
-- 102. « JE M'ENRÔLE » — L'ENSEIGNANT S'INSCRIT DEPUIS SA CONSOLE (2026-10-18)
-- =====================================================================
-- Un compte enseignant sans fiche crée lui-même sa fiche (nom, civilité,
-- téléphone, matières) et DEMANDE ses classes. Il ne voit aucun élève tant
-- que la fondation, la direction ou le secrétariat n'a pas validé ses classes
-- (classes_demandees → classes_assignees). Un enseignant déjà inscrit peut
-- compléter civilité / téléphone / matières et demander d'autres classes,
-- mais pas changer son nom ni s'attribuer lui-même une classe.
alter table enseignants add column if not exists classes_demandees text[] not null default '{}';

create or replace function m_enroler_enseignant(p_civilite text, p_prenom text, p_nom text, p_telephone text,
                                                p_matieres text[], p_classes text[])
returns uuid language plpgsql security definer set search_path = public as $$
declare v_ens uuid := mon_enseignant_id(); v_ecole uuid := mon_ecole_id(); v_mat text; v_nom text; v_prenom text;
begin
  if v_ecole is null or mon_role() is distinct from 'enseignant' then raise exception 'Réservé aux comptes enseignants'; end if;
  if p_civilite not in ('M','F') then raise exception 'Choisissez Monsieur ou Madame'; end if;
  v_prenom := trim(coalesce(p_prenom, '')); v_nom := upper(trim(coalesce(p_nom, '')));
  if char_length(v_prenom) not between 2 and 60 or char_length(v_nom) not between 2 and 60 then raise exception 'Indiquez votre prénom et votre nom'; end if;
  if char_length(regexp_replace(coalesce(p_telephone, ''), '\D', '', 'g')) not between 8 and 15 then raise exception 'Indiquez votre numéro WhatsApp'; end if;
  if coalesce(cardinality(p_matieres), 0) > 20 or coalesce(cardinality(p_classes), 0) > 30
     or exists (select 1 from unnest(coalesce(p_matieres, '{}')) m where char_length(m) > 60) then raise exception 'Trop d''éléments'; end if;
  if exists (select 1 from unnest(coalesce(p_classes, '{}')) c where not exists (select 1 from classes where id = c and ecole_id = v_ecole)) then
    raise exception 'Classe invalide';
  end if;
  if v_ens is null then
    if coalesce(cardinality(p_classes), 0) = 0 then raise exception 'Cochez au moins une classe'; end if;
    select 'ENS-' || lpad((coalesce(max(nullif(regexp_replace(matricule, '\D', '', 'g'), '')::int), 0) + 1)::text, 3, '0')
      into v_mat from enseignants where ecole_id = v_ecole and matricule like 'ENS-%';
    insert into enseignants (ecole_id, matricule, nom, prenom, sexe, telephone, matieres, classes_assignees, classes_demandees, statut, date_embauche)
      values (v_ecole, v_mat, v_nom, v_prenom, p_civilite, trim(p_telephone), coalesce(p_matieres, '{}'), '{}', p_classes, 'Actif', current_date)
      returning id into v_ens;
    update profiles set enseignant_id = v_ens, nom_complet = v_prenom || ' ' || v_nom,
      civilite = p_civilite, nom_appel = v_prenom || ' ' || v_nom where id = auth.uid();
  else
    update enseignants set sexe = p_civilite, telephone = trim(p_telephone), matieres = coalesce(p_matieres, '{}'),
      classes_demandees = array(select c from unnest(coalesce(p_classes, '{}')) c where not c = any(coalesce(classes_assignees, '{}')))
      where id = v_ens and ecole_id = v_ecole;
    update profiles set civilite = p_civilite where id = auth.uid();
  end if;
  return v_ens;
end $$;
revoke all on function m_enroler_enseignant(text,text,text,text,text[],text[]) from public, anon;
grant execute on function m_enroler_enseignant(text,text,text,text,text[],text[]) to authenticated;

-- Classes demandées : visibles par le personnel administratif et par l'enseignant lui-même
create or replace view enseignants_lecture as
select
  e.id, e.ecole_id, e.matricule, e.nom, e.prenom, e.sexe,
  case when est_perso_admin() then e.telephone else null end as telephone,
  case when est_perso_admin() then e.email else null end as email,
  e.classes_assignees, e.matieres, e.date_embauche, e.statut,
  case when est_admin() then coalesce((select s.salaire_mensuel from salaires_enseignants s where s.enseignant_id = e.id), 0) else null end as salaire_mensuel,
  case when est_perso_admin() then e.qr_token else null end as qr_token,
  case when est_perso_admin() or e.id = mon_enseignant_id() then e.classes_demandees else null end as classes_demandees
from enseignants e
where e.ecole_id = mon_ecole_id() or developpeur_a_acces(e.ecole_id);

-- =====================================================================
-- 103. INSCRIPTION GOOGLE : CIVILITÉ, NOM ET PRÉNOMS SÉPARÉS (2026-10-18)
-- =====================================================================
-- « Aboya kouadio simplice » était découpé au hasard (dernier mot = nom).
-- L'enseignant saisit maintenant Monsieur/Madame, son NOM et ses prénoms
-- séparément ; la fiche et la salutation sont exactes dès la validation.
alter table demandes_acces add column if not exists prenom text not null default '';
alter table demandes_acces add column if not exists nom_famille text not null default '';
alter table demandes_acces add column if not exists civilite text;
alter table demandes_acces drop constraint if exists demandes_acces_identite;
alter table demandes_acces add constraint demandes_acces_identite check (
  char_length(prenom) <= 60 and char_length(nom_famille) <= 60 and (civilite is null or civilite in ('M','F')));
create or replace function traiter_demande_acces(p_id uuid, p_approuver boolean, p_eleve_ids uuid[] default '{}',
                                                 p_classe_ids text[] default '{}', p_enseignant_id uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare d demandes_acces%rowtype; e uuid; v_ens uuid; v_mat text; v_prenom text; v_nom text;
begin
  select * into d from demandes_acces where id = p_id for update;
  if not found or d.ecole_id is distinct from mon_ecole_id() or not est_perso_admin() then
    raise exception 'Demande introuvable ou accès refusé';
  end if;
  if d.statut <> 'en_attente' then raise exception 'Demande déjà traitée'; end if;
  if not p_approuver then
    update demandes_acces set statut='refusee', traite_par=auth.uid() where id=p_id;
    return;
  end if;
  if d.role_demande = 'portier' and not est_admin() then
    raise exception 'Seule la direction peut approuver un portier';
  end if;
  if d.role_demande = 'parent' and coalesce(array_length(p_eleve_ids,1),0) = 0 then
    raise exception 'Choisissez au moins un enfant pour ce parent';
  end if;
  if d.role_demande = 'enseignant' and coalesce(array_length(p_classe_ids,1),0) = 0 then
    raise exception 'Choisissez au moins une classe pour cet enseignant';
  end if;
  if exists (select 1 from profiles where id = d.user_id) then
    raise exception 'Ce compte a déjà un profil';
  end if;

  if d.role_demande = 'enseignant' then
    if exists (select 1 from unnest(p_classe_ids) c where not exists (select 1 from classes where id = c and ecole_id = d.ecole_id)) then
      raise exception 'Classe invalide';
    end if;
    if p_enseignant_id is not null then
      -- fiche déjà créée par l'école : on la relie (si elle n'a pas déjà un compte)
      if not exists (select 1 from enseignants where id = p_enseignant_id and ecole_id = d.ecole_id)
         or exists (select 1 from profiles where enseignant_id = p_enseignant_id) then
        raise exception 'Fiche enseignant invalide ou déjà reliée à un compte';
      end if;
      update enseignants set classes_assignees = p_classe_ids, statut = 'Actif', sexe = coalesce(sexe, d.civilite),
        telephone = coalesce(nullif(d.telephone, ''), telephone) where id = p_enseignant_id;
      v_ens := p_enseignant_id;
    else
      if d.nom_famille <> '' and d.prenom <> '' then
        -- NOM et prénoms saisis séparément par l'enseignant : aucun découpage à deviner
        v_nom := upper(trim(d.nom_famille)); v_prenom := trim(d.prenom);
      else
        v_nom := upper(split_part(trim(d.nom), ' ', array_length(string_to_array(trim(d.nom), ' '), 1)));
        v_prenom := trim(regexp_replace(trim(d.nom), '\s+\S+$', ''));
        if v_prenom = '' then v_prenom := v_nom; end if;
      end if;
      select 'ENS-' || lpad((coalesce(max(nullif(regexp_replace(matricule, '\D', '', 'g'), '')::int), 0) + 1)::text, 3, '0')
        into v_mat from enseignants where ecole_id = d.ecole_id and matricule like 'ENS-%';
      insert into enseignants (ecole_id, matricule, nom, prenom, sexe, telephone, classes_assignees, statut, date_embauche)
        values (d.ecole_id, v_mat, v_nom, v_prenom, d.civilite, d.telephone, p_classe_ids, 'Actif', current_date)
        returning id into v_ens;
    end if;
    insert into profiles (id, ecole_id, role, nom_complet, enseignant_id, civilite, nom_appel)
      values (d.user_id, d.ecole_id, 'enseignant', d.nom, v_ens, d.civilite,
              case when d.civilite is not null then d.nom end);
  else
    insert into profiles (id, ecole_id, role, nom_complet, civilite)
      values (d.user_id, d.ecole_id, d.role_demande::role_utilisateur, d.nom, d.civilite);
  end if;

  if d.role_demande = 'parent' then
    foreach e in array p_eleve_ids loop
      if not exists (select 1 from eleves where id = e and ecole_id = d.ecole_id) then
        raise exception 'Élève invalide';
      end if;
      insert into parents_eleves (ecole_id, parent_profile_id, eleve_id) values (d.ecole_id, d.user_id, e);
    end loop;
  end if;
  update demandes_acces set statut='approuvee', traite_par=auth.uid() where id=p_id;
end $$;
revoke all on function traiter_demande_acces(uuid,boolean,uuid[],text[],uuid) from public, anon;
grant execute on function traiter_demande_acces(uuid,boolean,uuid[],text[],uuid) to authenticated;

-- =====================================================================
-- 104. EMPLOI DU TEMPS AUX HORAIRES RÉELS DE L'ÉCOLE (2026-10-18)
-- =====================================================================
-- Les emplois du temps officiels (PNAPAS) ont des séances de 10 à 40 min,
-- différentes chaque jour, et parfois deux versions dans l'année (CP1 :
-- semaines 1 à 8, puis 9 à 32). Une séance peut donc porter ses propres
-- heures et une période de validité. Sans heures : grille classique.
alter table emploi_temps add column if not exists heure_debut time;
alter table emploi_temps add column if not exists heure_fin time;
alter table emploi_temps add column if not exists valable_du date;
alter table emploi_temps add column if not exists valable_au date;
alter table emploi_temps drop constraint if exists emploi_temps_heures;
alter table emploi_temps add constraint emploi_temps_heures check (
  (heure_debut is null and heure_fin is null) or (heure_debut is not null and heure_fin is not null and heure_fin > heure_debut));
alter table emploi_temps drop constraint if exists emploi_temps_validite;
alter table emploi_temps add constraint emploi_temps_validite check (valable_du is null or valable_au is null or valable_au >= valable_du);
alter table emploi_temps drop constraint if exists emploi_temps_matiere_taille;
alter table emploi_temps add constraint emploi_temps_matiere_taille check (char_length(coalesce(matiere, '')) <= 120);

-- =====================================================================
-- 105. EMPLOI DU TEMPS VISIBLE PAR LES PARENTS (2026-10-19)
-- =====================================================================
-- Un parent lit l'emploi du temps des SEULES classes de ses enfants
-- (journée de l'enfant, rappel « demain il y a EPS »). Lecture seule.
drop policy if exists "lecture emploi_temps parent" on emploi_temps;
create policy "lecture emploi_temps parent" on emploi_temps for select using (
  est_parent() and exists (
    select 1 from parents_eleves pe join eleves e on e.id = pe.eleve_id
    where pe.parent_profile_id = auth.uid() and e.classe_id = emploi_temps.classe_id and e.ecole_id = emploi_temps.ecole_id));

-- =====================================================================
-- 106. INVITATION PERSONNELLE DES PARENTS (2026-10-19)
-- =====================================================================
-- L'école envoie par WhatsApp, au numéro de la fiche de l'enfant, un lien
-- personnel. Le parent se connecte avec Google et entre DIRECTEMENT,
-- relié à ses enfants : pas de recherche, pas d'attente de validation.
-- Garde-fous : code aléatoire long, usage unique, 30 jours, seulement les
-- enfants de la famille (même école), refus si le compte a déjà un profil.
create table if not exists invitations_parents (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  code text not null unique,
  eleve_ids uuid[] not null check (cardinality(eleve_ids) between 1 and 10),
  telephone text not null default '' check (char_length(telephone) <= 20),
  cree_par uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  expire_at timestamptz not null default now() + interval '30 days',
  utilise_par uuid references auth.users(id) on delete set null,
  utilise_at timestamptz
);
create index if not exists invitations_parents_ecole on invitations_parents(ecole_id, telephone);
alter table invitations_parents enable row level security;
drop policy if exists "lecture invitations_parents" on invitations_parents;
create policy "lecture invitations_parents" on invitations_parents for select using (ecole_id = mon_ecole_id() and est_perso_admin());
drop policy if exists "double verification" on invitations_parents;
create policy "double verification" on invitations_parents as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());
-- Aucune écriture directe : tout passe par les deux fonctions ci-dessous.

-- Personnel : crée (ou réutilise) une invitation par famille ; renvoie le code
create or replace function creer_invitation_parent(p_eleve_ids uuid[], p_tel text)
returns text language plpgsql security definer set search_path = public as $$
declare v_ecole uuid := mon_ecole_id(); v_code text; v_tel text := regexp_replace(coalesce(p_tel, ''), '\D', '', 'g');
begin
  if v_ecole is null or not est_perso_admin() then raise exception 'Réservé au personnel administratif'; end if;
  if coalesce(cardinality(p_eleve_ids), 0) = 0 or cardinality(p_eleve_ids) > 10 then raise exception 'Choisissez les enfants de la famille'; end if;
  if exists (select 1 from unnest(p_eleve_ids) x where not exists (select 1 from eleves e where e.id = x and e.ecole_id = v_ecole)) then
    raise exception 'Élève invalide';
  end if;
  select code into v_code from invitations_parents
    where ecole_id = v_ecole and telephone = v_tel and utilise_at is null and expire_at > now() + interval '7 days'
      and eleve_ids @> p_eleve_ids and eleve_ids <@ p_eleve_ids
    order by created_at desc limit 1;
  if v_code is not null then return v_code; end if;
  v_code := translate(encode(extensions.gen_random_bytes(12), 'base64'), '+/=', 'xyz');
  insert into invitations_parents (ecole_id, code, eleve_ids, telephone) values (v_ecole, v_code, p_eleve_ids, left(v_tel, 20));
  return v_code;
end $$;
revoke all on function creer_invitation_parent(uuid[], text) from public, anon;
grant execute on function creer_invitation_parent(uuid[], text) to authenticated;

-- Parent connecté avec Google (sans profil) : aperçu de l'invitation (prénoms et classes seulement)
create or replace function apercu_invitation_parent(p_code text)
returns table (ecole_id uuid, nom_ecole text, enfants text, valide boolean)
language sql stable security definer set search_path = public as $$
  select i.ecole_id, ec.nom_ecole,
    (select string_agg(e.prenom || ' (' || coalesce(c.nom, '') || ')', ', ' order by e.prenom) from eleves e left join classes c on c.id = e.classe_id where e.id = any(i.eleve_ids)),
    i.utilise_at is null and i.expire_at > now()
  from invitations_parents i join ecoles ec on ec.id = i.ecole_id
  where i.code = p_code and auth.uid() is not null
$$;
revoke all on function apercu_invitation_parent(text) from public, anon;
grant execute on function apercu_invitation_parent(text) to authenticated;

-- Parent : utilise l'invitation → profil parent + liens vers ses enfants, en une fois
create or replace function utiliser_invitation_parent(p_code text, p_civilite text, p_nom text)
returns void language plpgsql security definer set search_path = public as $$
declare i invitations_parents%rowtype; v_nom text := trim(coalesce(p_nom, '')); e uuid;
begin
  if auth.uid() is null then raise exception 'Non connecté'; end if;
  if p_civilite not in ('M', 'F') then raise exception 'Choisissez Papa ou Maman'; end if;
  if char_length(v_nom) not between 2 and 80 then raise exception 'Indiquez votre nom'; end if;
  select * into i from invitations_parents where code = p_code for update;
  if not found then raise exception 'Invitation introuvable'; end if;
  if i.utilise_at is not null then raise exception 'Cette invitation a déjà été utilisée. Demandez un nouveau lien à l''école.'; end if;
  if i.expire_at <= now() then raise exception 'Cette invitation a expiré. Demandez un nouveau lien à l''école.'; end if;
  if exists (select 1 from profiles where id = auth.uid()) then raise exception 'Ce compte a déjà un accès EcoMaZ'; end if;
  insert into profiles (id, ecole_id, role, nom_complet, civilite, nom_appel)
    values (auth.uid(), i.ecole_id, 'parent', v_nom, p_civilite, upper(split_part(v_nom, ' ', array_length(string_to_array(v_nom, ' '), 1))));
  foreach e in array i.eleve_ids loop
    if exists (select 1 from eleves where id = e and ecole_id = i.ecole_id) then
      insert into parents_eleves (ecole_id, parent_profile_id, eleve_id) values (i.ecole_id, auth.uid(), e) on conflict do nothing;
    end if;
  end loop;
  update invitations_parents set utilise_par = auth.uid(), utilise_at = now() where id = i.id;
  update demandes_acces set statut = 'approuvee' where user_id = auth.uid() and ecole_id = i.ecole_id and statut = 'en_attente';
end $$;
revoke all on function utiliser_invitation_parent(text, text, text) from public, anon;
grant execute on function utiliser_invitation_parent(text, text, text) to authenticated;

-- =====================================================================
-- 107. MODULE FNE — MODE ASSISTÉ (2026-11-08)
-- =====================================================================
-- Facture Normalisée Électronique (DGI). Tant que l'école n'a pas de clé
-- API délivrée par la DGI, la facture est créée sur la plateforme web FNE
-- de la DGI ; l'école note ici le numéro obtenu (et le lien de
-- vérification) : le reçu EcoMaZ l'affiche avec un QR code. Une ligne par
-- encaissement ; numéro unique par école ; chaque saisie est tracée dans
-- journal_compta (même déclencheur que les paiements).
create table if not exists certifications_fne (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  table_cible text not null check (table_cible in ('paiements_scolarite', 'paiements_cotisations', 'ventes_gadgets')),
  enregistrement_id uuid not null,
  numero text not null check (char_length(trim(numero)) between 3 and 60),
  lien text check (lien is null or (char_length(lien) <= 300 and lien ~ '^https://')),
  certifie_le timestamptz not null default now(),
  certifie_par uuid references auth.users(id) on delete set null default auth.uid(),
  unique (table_cible, enregistrement_id),
  unique (ecole_id, numero)
);
create index if not exists certifications_fne_ecole on certifications_fne(ecole_id);
alter table certifications_fne enable row level security;
drop policy if exists "gestion certifications_fne" on certifications_fne;
create policy "gestion certifications_fne" on certifications_fne for all
  using (ecole_id = mon_ecole_id() and est_perso_admin())
  with check (ecole_id = mon_ecole_id() and est_perso_admin());
drop policy if exists "double verification" on certifications_fne;
create policy "double verification" on certifications_fne as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());
drop trigger if exists journaliser_compta on certifications_fne;
create trigger journaliser_compta after insert or update or delete on certifications_fne
  for each row execute function journaliser_compta();


-- =====================================================================
-- 108. RAPPORT D'ACTIVITÉ DES ENSEIGNANTS (2026-11-08)
-- =====================================================================
-- 1) Qui a fait l'appel, saisi la note, écrit l'appréciation : l'auteur est
--    noté automatiquement (dernier enregistrement) — suivi à partir du 08/11/2026.
alter table presences_eleves add column if not exists saisi_par uuid references auth.users(id) on delete set null;
alter table presences_eleves add column if not exists saisi_le timestamptz;
alter table notes add column if not exists saisi_par uuid references auth.users(id) on delete set null;
alter table notes add column if not exists saisi_le timestamptz;
alter table bulletins_commentaires add column if not exists saisi_par uuid references auth.users(id) on delete set null;
alter table bulletins_commentaires add column if not exists saisi_le timestamptz;
create index if not exists presences_eleves_auteur on presences_eleves(ecole_id, saisi_par, date);
create index if not exists notes_auteur on notes(ecole_id, saisi_par);

create or replace function marquer_auteur() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then new.saisi_par := auth.uid(); new.saisi_le := now(); end if;
  return new;
end $$;
do $$ declare t text; begin
  foreach t in array array['presences_eleves', 'notes', 'bulletins_commentaires'] loop
    execute format('drop trigger if exists marquer_auteur on public.%I', t);
    execute format('create trigger marquer_auteur before insert or update on public.%I for each row execute function marquer_auteur()', t);
  end loop;
end $$;

-- 2) Le rapport : personnel administratif pour tout enseignant de l'école ;
--    un enseignant pour lui-même seulement. Chiffres et faits, jamais le
--    contenu des messages.
create or replace function rapport_activite_enseignant(p_enseignant uuid, p_debut date, p_fin date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t enseignants%rowtype; v_ecole uuid := mon_ecole_id(); comptes uuid[]; v_fin date := least(p_fin, current_date);
  jours int[]; r jsonb;
begin
  select * into t from enseignants where id = p_enseignant;
  if not found or t.ecole_id is distinct from v_ecole then raise exception 'Enseignant introuvable'; end if;
  if not (coalesce(est_perso_admin(), false) or coalesce(mon_enseignant_id() = p_enseignant, false)) then raise exception 'Accès refusé'; end if;
  if p_debut is null or p_fin is null or p_fin < p_debut or p_fin - p_debut > 400 then raise exception 'Période invalide'; end if;
  comptes := array(select id from profiles where enseignant_id = p_enseignant);
  select coalesce(h.jours_cours, '{1,2,3,4,5}') into jours from horaires_annonces h where h.ecole_id = v_ecole;
  jours := coalesce(jours, '{1,2,3,4,5}');

  with jours_classe as (
    select d::date as jour from generate_series(p_debut, v_fin, interval '1 day') d
    where extract(isodow from d)::int = any(jours)
      and not exists (select 1 from evenements_agenda a where a.ecole_id = v_ecole and a.type = 'vacances'
                      and (a.classe_ids is null or cardinality(a.classe_ids) = 0) and d::date between a.date_debut and a.date_fin)
  ), attendus as (
    select j.jour, c as classe_id from jours_classe j cross join unnest(coalesce(t.classes_assignees, '{}')) c
  ), appels as (
    select a.jour, a.classe_id,
      bool_or(p.saisi_par = any(comptes)) as par_lui,
      bool_or(p.saisi_par is not null and not (p.saisi_par = any(comptes))) as par_autre,
      count(p.id) > 0 as fait
    from attendus a left join presences_eleves p on p.ecole_id = v_ecole and p.date = a.jour and p.classe_id = a.classe_id
    group by 1, 2
  )
  select jsonb_build_object(
    'enseignant', jsonb_build_object('nom', t.nom, 'prenom', t.prenom, 'sexe', t.sexe, 'matricule', t.matricule,
        'classes', (select coalesce(jsonb_agg(c.nom order by c.nom), '[]') from classes c where c.id = any(coalesce(t.classes_assignees, '{}'))),
        'matieres', to_jsonb(coalesce(t.matieres, '{}')), 'a_un_compte', cardinality(comptes) > 0),
    'periode', jsonb_build_object('debut', p_debut, 'fin', v_fin, 'jours_classe', (select count(*) from jours_classe)),
    'pointage', (select jsonb_build_object('presents', count(*) filter (where statut = 'Présent'), 'retards', count(*) filter (where statut = 'Retard'),
        'minutes_retard', coalesce(sum(minutes_retard) filter (where statut = 'Retard'), 0), 'absences', count(*) filter (where statut = 'Absent'), 'jours_pointes', count(*))
        from presences_enseignants where ecole_id = v_ecole and enseignant_id = p_enseignant and date between p_debut and v_fin),
    'appels', (select jsonb_build_object('attendus', count(*), 'faits', count(*) filter (where fait), 'par_lui', count(*) filter (where par_lui),
        'par_autre', count(*) filter (where fait and not coalesce(par_lui, false) and coalesce(par_autre, false)),
        'sans_auteur', count(*) filter (where fait and not coalesce(par_lui, false) and not coalesce(par_autre, false)), 'manquants', count(*) filter (where not fait),
        'manques', coalesce((select jsonb_agg(jsonb_build_object('date', x.jour, 'classe', (select nom from classes where id = x.classe_id)) order by x.jour desc)
                   from (select * from appels where not fait order by jour desc limit 12) x), '[]')) from appels),
    'devoirs', (select count(*) from devoirs where ecole_id = v_ecole and auteur_id = any(comptes) and created_at::date between p_debut and v_fin),
    'evaluations', (select count(*) from evaluations where ecole_id = v_ecole and created_by = any(comptes) and created_at::date between p_debut and v_fin),
    'notes', (select count(*) from notes where ecole_id = v_ecole and saisi_par = any(comptes) and saisi_le::date between p_debut and v_fin),
    'appreciations', (select count(*) from bulletins_commentaires where ecole_id = v_ecole and saisi_par = any(comptes) and saisi_le::date between p_debut and v_fin),
    'messages', (select count(*) from messages_internes where ecole_id = v_ecole and auteur_id = any(comptes) and created_at::date between p_debut and v_fin),
    'publications', (select count(*) from publications where ecole_id = v_ecole and auteur_id = any(comptes) and created_at::date between p_debut and v_fin),
    'programmes', (select jsonb_build_object('nb', count(*), 'progression', round(coalesce(avg(progression), 0)))
        from programmes where ecole_id = v_ecole and enseignant_id = p_enseignant),
    'chronologie', (select coalesce(jsonb_agg(jsonb_build_object('quand', s.quand, 'type', s.type, 'texte', s.texte) order by s.quand desc), '[]') from (
        select q.* from (
          select max(p.saisi_le) quand, 'appel' type, 'Appel — ' || coalesce(c.nom, '') || ' (' || to_char(p.date, 'DD/MM') || ')' texte
            from presences_eleves p left join classes c on c.id = p.classe_id
            where p.ecole_id = v_ecole and p.saisi_par = any(comptes) and p.date between p_debut and v_fin group by p.date, c.nom
          union all select d.created_at, 'devoir', 'Devoir noté — ' || coalesce(c.nom, '') || ' · ' || coalesce(d.matiere, '')
            from devoirs d left join classes c on c.id = d.classe_id where d.ecole_id = v_ecole and d.auteur_id = any(comptes) and d.created_at::date between p_debut and v_fin
          union all select e.created_at, 'evaluation', 'Évaluation créée — ' || coalesce(c.nom, '') || ' · ' || e.matiere || ' (' || e.type || ')'
            from evaluations e left join classes c on c.id = e.classe_id where e.ecole_id = v_ecole and e.created_by = any(comptes) and e.created_at::date between p_debut and v_fin
          union all select max(n.saisi_le), 'notes', count(*) || ' note(s) saisie(s) — ' || n.matiere
            from notes n where n.ecole_id = v_ecole and n.saisi_par = any(comptes) and n.saisi_le::date between p_debut and v_fin group by n.saisi_le::date, n.matiere
          union all select u.created_at, 'publication', 'Publication « ' || left(u.titre, 60) || ' »'
            from publications u where u.ecole_id = v_ecole and u.auteur_id = any(comptes) and u.created_at::date between p_debut and v_fin
          union all select max(m.created_at), 'message', count(*) || ' message(s) aux parents'
            from messages_internes m where m.ecole_id = v_ecole and m.auteur_id = any(comptes) and m.created_at::date between p_debut and v_fin group by m.created_at::date
          union all select pe.date::timestamptz, 'pointage', 'Pointage : ' || pe.statut || coalesce(' à ' || left(pe.heure_arrivee::text, 5), '')
              || case when pe.statut = 'Retard' then ' (' || coalesce(pe.minutes_retard, 0) || ' min)' else '' end
            from presences_enseignants pe where pe.ecole_id = v_ecole and pe.enseignant_id = p_enseignant and pe.date between p_debut and v_fin
        ) q order by q.quand desc nulls last limit 30) s)
  ) into r;
  return r;
end $$;
revoke all on function rapport_activite_enseignant(uuid, date, date) from public, anon;
grant execute on function rapport_activite_enseignant(uuid, date, date) to authenticated;

-- =====================================================================
-- 109. ÉTAT DES COMPTES ENSEIGNANTS POUR LA DIRECTION (2026-11-09)
-- =====================================================================
-- Le personnel administratif voit, pour chaque enseignant de SON école,
-- trois informations minimales : a un compte, s'est déjà connecté au moins
-- une fois, a activé les alertes sur au moins un téléphone. Ni heure de
-- connexion, ni appareil, ni adresse d'abonnement : rien d'autre.
create or replace function etat_comptes_enseignants()
returns table (enseignant_id uuid, a_compte boolean, deja_connecte boolean, alertes_actives boolean)
language sql stable security definer set search_path = public as $$
  select e.id,
    exists (select 1 from profiles p where p.enseignant_id = e.id),
    exists (select 1 from profiles p join auth.users u on u.id = p.id where p.enseignant_id = e.id and u.last_sign_in_at is not null),
    exists (select 1 from profiles p join push_abonnements a on a.user_id = p.id where p.enseignant_id = e.id)
  from enseignants e
  where e.ecole_id = mon_ecole_id() and coalesce(est_perso_admin(), false);
$$;
revoke all on function etat_comptes_enseignants() from public, anon;
grant execute on function etat_comptes_enseignants() to authenticated;

-- =====================================================================
-- 110. MOTIF DU PARENT REPORTÉ SUR L'ABSENCE ENREGISTRÉE (2026-11-09)
-- =====================================================================
-- Quand un parent justifie une absence (absences_signalees), le motif est
-- copié sur les absences déjà enregistrées à l'appel pour ces dates, si
-- elles n'ont pas encore de motif. L'auteur de l'appel (saisi_par) reste
-- l'enseignant : le déclencheur marquer_auteur ignore cette mise à jour.
create or replace function marquer_auteur() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('ecomaz.sans_auteur', true), '') = '1' then return new; end if;
  if auth.uid() is not null then new.saisi_par := auth.uid(); new.saisi_le := now(); end if;
  return new;
end $$;

create or replace function reporter_motif_parent() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ecomaz.sans_auteur', '1', true);
  update presences_eleves p set motif = left(new.motif || case when new.commentaire <> '' then ' — ' || new.commentaire else '' end, 200)
    where p.ecole_id = new.ecole_id and p.eleve_id = new.eleve_id and p.date between new.date_debut and new.date_fin
      and p.statut = 'Absent' and coalesce(p.motif, '') = '';
  perform set_config('ecomaz.sans_auteur', '', true);
  return new;
end $$;
drop trigger if exists reporter_motif_parent on absences_signalees;
create trigger reporter_motif_parent after insert on absences_signalees
  for each row execute function reporter_motif_parent();

-- =====================================================================
-- 111. L'ÉCOLE A-T-ELLE SAISI DES VERSEMENTS ? (2026-11-10)
-- =====================================================================
-- Le parent ne voit que les paiements de SES enfants : il ne peut pas savoir si
-- l'école a commencé à saisir les versements. Tant qu'aucun versement n'est saisi,
-- l'application n'affiche ni rappel « Scolarité à régler » ni bip (même garde que les
-- relances du serveur). Réponse : oui / non, rien d'autre.
create or replace function ecole_a_des_versements() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from paiements_scolarite where ecole_id = mon_ecole_id());
$$;
revoke all on function ecole_a_des_versements() from public, anon;
grant execute on function ecole_a_des_versements() to authenticated;

-- =====================================================================
-- 112. ALERTES DU PERSONNEL PAR RÔLE (2026-11-10)
-- =====================================================================
-- Pour la liste « Mise en route » de la direction : par rôle (direction,
-- fondation, secrétariat, portier), nombre de comptes et nombre de comptes
-- ayant activé les alertes sur au moins un téléphone. Rien d'autre.
create or replace function etat_alertes_personnel()
returns table (role text, comptes int, avec_alertes int)
language sql stable security definer set search_path = public as $$
  select p.role::text, count(*)::int,
    count(*) filter (where exists (select 1 from push_abonnements a where a.user_id = p.id))::int
  from profiles p
  where p.ecole_id = mon_ecole_id() and p.role in ('direction', 'fondation', 'secretariat', 'portier') and coalesce(est_admin(), false)
  group by p.role;
$$;
revoke all on function etat_alertes_personnel() from public, anon;
grant execute on function etat_alertes_personnel() to authenticated;

-- =====================================================================
-- 113. SOUCHES DES REÇUS (2026-11-10)
-- =====================================================================
-- Chaque versement de scolarité (saisi au secrétariat OU payé en ligne)
-- reçoit automatiquement un numéro de reçu unique par école et par année
-- (R2026-00001…). La souche est conservée par l'école ; le parent lit les
-- souches de SES enfants (reçu téléchargeable). Aucune modification ni
-- suppression possible depuis l'application : seule la base les crée.
create table if not exists recus (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  numero text not null,
  table_cible text not null default 'paiements_scolarite',
  enregistrement_id uuid not null,
  eleve_id uuid references eleves(id) on delete set null,
  montant numeric not null,
  objet text not null default '',
  mode_paiement text not null default '',
  date_paiement date,
  emis_le timestamptz not null default now(),
  emis_par uuid references auth.users(id) on delete set null,
  en_ligne boolean not null default false,
  unique (ecole_id, numero),
  unique (table_cible, enregistrement_id)
);
create index if not exists recus_ecole on recus(ecole_id, emis_le desc);
create index if not exists recus_eleve on recus(eleve_id);
alter table recus enable row level security;
drop policy if exists "lecture recus personnel" on recus;
create policy "lecture recus personnel" on recus for select using (ecole_id = mon_ecole_id() and est_perso_admin());
drop policy if exists "lecture recus parent" on recus;
create policy "lecture recus parent" on recus for select using (
  ecole_id = mon_ecole_id() and est_parent()
  and exists (select 1 from parents_eleves pe where pe.parent_profile_id = auth.uid() and pe.eleve_id = recus.eleve_id));
drop policy if exists "double verification" on recus;
create policy "double verification" on recus as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

create or replace function emettre_recu() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_annee text := to_char(coalesce(new.date, current_date), 'YYYY'); v_n int;
begin
  perform pg_advisory_xact_lock(hashtext('recus|' || new.ecole_id::text || '|' || v_annee));
  select coalesce(max(substring(numero from '^R' || v_annee || '-(\d+)$')::int), 0) + 1 into v_n
    from recus where ecole_id = new.ecole_id and numero like 'R' || v_annee || '-%';
  insert into recus (ecole_id, numero, table_cible, enregistrement_id, eleve_id, montant, objet, mode_paiement, date_paiement, emis_par, en_ligne)
  values (new.ecole_id, 'R' || v_annee || '-' || lpad(v_n::text, 5, '0'), 'paiements_scolarite', new.id, new.eleve_id, new.montant,
          'Scolarité — ' || coalesce(new.tranche, ''), coalesce(new.mode_paiement, ''), new.date, auth.uid(), coalesce(new.mode_paiement, '') = 'Mobile Money')
  on conflict (table_cible, enregistrement_id) do nothing;
  return new;
end $$;
drop trigger if exists emettre_recu on paiements_scolarite;
create trigger emettre_recu after insert on paiements_scolarite for each row execute function emettre_recu();
-- Le montant et la tranche de la souche suivent une correction du versement (avec la piste d'audit comptable)
create or replace function maj_recu() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update recus set montant = new.montant, objet = 'Scolarité — ' || coalesce(new.tranche, ''), mode_paiement = coalesce(new.mode_paiement, ''), date_paiement = new.date
    where table_cible = 'paiements_scolarite' and enregistrement_id = new.id;
  return new;
end $$;
drop trigger if exists maj_recu on paiements_scolarite;
create trigger maj_recu after update on paiements_scolarite for each row execute function maj_recu();

-- =====================================================================
-- 114. REMPLISSAGE INTELLIGENT — source « document » (PDF, Word, Excel) (2026-11-10)
-- =====================================================================
alter table usage_remplissage_intelligent drop constraint if exists usage_remplissage_intelligent_type_source_check;
alter table usage_remplissage_intelligent add constraint usage_remplissage_intelligent_type_source_check
  check (type_source in ('photo','audio','texte','document'));

-- =====================================================================
-- 115. HORAIRES DE COURS DE CHAQUE ENSEIGNANT (2026-11-14)
-- =====================================================================
-- À l'enrôlement, l'enseignant indique pour chaque classe le ou les jours
-- et les heures où il fait cours (créneaux). Les rappels d'appel ne lui
-- sont envoyés QUE pendant ses créneaux ; sans horaire : aucun rappel.
-- Format : [{"classe":"<id>","jour":1..6,"debut":"HH:MM","fin":"HH:MM"}]
alter table enseignants add column if not exists creneaux jsonb not null default '[]';
alter table enseignants drop constraint if exists enseignants_creneaux_forme;
alter table enseignants add constraint enseignants_creneaux_forme
  check (jsonb_typeof(creneaux) = 'array' and jsonb_array_length(creneaux) <= 60);

-- Enregistre les créneaux : l'enseignant pour lui-même (p_enseignant null),
-- le secrétariat / la direction pour n'importe quel enseignant de l'école.
create or replace function definir_creneaux(p_creneaux jsonb, p_enseignant uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_ecole uuid := mon_ecole_id(); v_ens uuid; v_classes text[]; v_c jsonb; v_propres jsonb := '[]';
begin
  if v_ecole is null then raise exception 'Non autorisé'; end if;
  if p_enseignant is null then
    if mon_role() is distinct from 'enseignant' or mon_enseignant_id() is null then raise exception 'Inscrivez-vous d''abord (Je m''enrôle)'; end if;
    v_ens := mon_enseignant_id();
  else
    if not est_perso_admin() then raise exception 'Réservé au secrétariat et à la direction'; end if;
    v_ens := p_enseignant;
  end if;
  select coalesce(classes_assignees, '{}') || coalesce(classes_demandees, '{}') into v_classes
    from enseignants where id = v_ens and ecole_id = v_ecole;
  if not found then raise exception 'Enseignant introuvable'; end if;
  if jsonb_typeof(coalesce(p_creneaux, '[]')) <> 'array' or jsonb_array_length(coalesce(p_creneaux, '[]')) > 60 then raise exception 'Créneaux invalides'; end if;
  for v_c in select * from jsonb_array_elements(coalesce(p_creneaux, '[]')) loop
    if not (v_c->>'classe' = any(v_classes)) then raise exception 'Créneau pour une classe qui n''est pas la vôtre'; end if;
    if (v_c->>'jour') !~ '^[1-6]$' then raise exception 'Jour invalide (lundi à samedi)'; end if;
    if (v_c->>'debut') !~ '^([01]\d|2[0-3]):[0-5]\d$' or (v_c->>'fin') !~ '^([01]\d|2[0-3]):[0-5]\d$' then raise exception 'Heure invalide'; end if;
    if (v_c->>'debut') >= (v_c->>'fin') then raise exception 'L''heure de fin doit être après l''heure de début'; end if;
    v_propres := v_propres || jsonb_build_object('classe', v_c->>'classe', 'jour', (v_c->>'jour')::int, 'debut', v_c->>'debut', 'fin', v_c->>'fin');
  end loop;
  update enseignants set creneaux = v_propres where id = v_ens;
  return v_propres;
end $$;
revoke all on function definir_creneaux(jsonb, uuid) from public, anon;
grant execute on function definir_creneaux(jsonb, uuid) to authenticated;

-- Les créneaux sont visibles par l'enseignant lui-même et par le personnel administratif
create or replace view enseignants_lecture as
select
  e.id, e.ecole_id, e.matricule, e.nom, e.prenom, e.sexe,
  case when est_perso_admin() then e.telephone else null end as telephone,
  case when est_perso_admin() then e.email else null end as email,
  e.classes_assignees, e.matieres, e.date_embauche, e.statut,
  case when est_admin() then coalesce((select s.salaire_mensuel from salaires_enseignants s where s.enseignant_id = e.id), 0) else null end as salaire_mensuel,
  case when est_perso_admin() then e.qr_token else null end as qr_token,
  case when est_perso_admin() or e.id = mon_enseignant_id() then e.classes_demandees else null end as classes_demandees,
  case when est_perso_admin() or e.id = mon_enseignant_id() then e.creneaux else null end as creneaux
from enseignants e
where e.ecole_id = mon_ecole_id() or developpeur_a_acces(e.ecole_id);

-- =====================================================================
-- 116. « JE CRÉE UNE ÉVALUATION » (enseignant) ET « BOÎTE À ÉVALUATIONS »
--      (secrétariat) (2026-11-14)
-- =====================================================================
-- L'enseignant prépare le sujet d'une évaluation (photo d'une feuille
-- convertie, fichier importé ou saisie), le modifie, puis le VALIDE.
-- Une fois validé, le sujet ne peut plus être modifié ni supprimé par
-- personne, et il arrive dans la Boîte à évaluations du secrétariat,
-- qui ne peut que le lire et l'imprimer.
create table if not exists sujets_evaluation (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  enseignant_id uuid not null references enseignants(id) on delete cascade,
  auteur_id uuid default auth.uid(),
  classe_id text not null references classes(id),
  matiere text not null default '',
  type text not null default 'Devoir',
  titre text not null,
  date_prevue date,
  duree text not null default '',
  contenu_html text not null default '',
  source text not null default 'saisie',
  statut text not null default 'brouillon',
  valide_le timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint sujets_evaluation_bornes check (
    char_length(titre) between 2 and 160 and char_length(matiere) <= 80 and char_length(type) <= 40
    and char_length(duree) <= 40 and char_length(contenu_html) <= 1500000
    and source in ('saisie','photo','fichier') and statut in ('brouillon','validee'))
);
create index if not exists sujets_evaluation_ecole on sujets_evaluation (ecole_id, statut, valide_le desc);
create index if not exists sujets_evaluation_enseignant on sujets_evaluation (enseignant_id, updated_at desc);
alter table sujets_evaluation enable row level security;

-- L'enseignant : uniquement SES sujets, pour SES classes
drop policy if exists "enseignant sujets lecture" on sujets_evaluation;
create policy "enseignant sujets lecture" on sujets_evaluation for select using (
  ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id());
drop policy if exists "enseignant sujets creation" on sujets_evaluation;
create policy "enseignant sujets creation" on sujets_evaluation for insert with check (
  ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id()
  and classe_id = any(mes_classes()) and statut = 'brouillon');
drop policy if exists "enseignant sujets modification" on sujets_evaluation;
create policy "enseignant sujets modification" on sujets_evaluation for update
  using (ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id() and statut = 'brouillon')
  with check (ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id() and classe_id = any(mes_classes()));
drop policy if exists "enseignant sujets suppression" on sujets_evaluation;
create policy "enseignant sujets suppression" on sujets_evaluation for delete using (
  ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id() and statut = 'brouillon');
-- Le secrétariat : lecture seule des sujets VALIDÉS (aucune modification possible)
drop policy if exists "secretariat boite evaluations" on sujets_evaluation;
create policy "secretariat boite evaluations" on sujets_evaluation for select using (
  ecole_id = mon_ecole_id() and mon_role() = 'secretariat' and statut = 'validee');
drop policy if exists "double verification" on sujets_evaluation;
create policy "double verification" on sujets_evaluation as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

-- Validation : définitive (date posée par la base), contenu obligatoire ; un sujet validé est figé
create or replace function figer_sujet_evaluation() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.statut = 'validee' then raise exception 'Évaluation déjà validée : elle ne peut plus être modifiée'; end if;
  if tg_op = 'UPDATE' then
    new.id := old.id; new.ecole_id := old.ecole_id; new.enseignant_id := old.enseignant_id; new.auteur_id := old.auteur_id; new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  if new.statut = 'validee' then
    if char_length(regexp_replace(new.contenu_html, '<[^>]*>|&nbsp;|\s', '', 'g')) < 10 then raise exception 'Le sujet est vide : ajoutez son contenu avant de le valider'; end if;
    new.valide_le := now();
  else
    new.valide_le := null;
  end if;
  return new;
end $$;
drop trigger if exists figer_sujet_evaluation on sujets_evaluation;
create trigger figer_sujet_evaluation before insert or update on sujets_evaluation for each row execute function figer_sujet_evaluation();
create or replace function proteger_sujet_valide() returns trigger
language plpgsql set search_path = public as $$
begin
  -- (seul un traitement d'administration sans utilisateur connecté, ex. suppression d'une école, peut l'effacer)
  if old.statut = 'validee' and auth.uid() is not null then raise exception 'Évaluation validée : elle ne peut pas être supprimée'; end if;
  return old;
end $$;
drop trigger if exists proteger_sujet_valide on sujets_evaluation;
create trigger proteger_sujet_valide before delete on sujets_evaluation for each row execute function proteger_sujet_valide();

grant select, insert, update, delete on sujets_evaluation to authenticated;


-- =====================================================================
-- 117. ÉVALUATION VALIDÉE → GRILLE DE NOTES (2026-11-14)
-- =====================================================================
-- Le jour prévu de l'évaluation passé, l'accueil de l'enseignant propose
-- « Saisir les notes » : une grille de notes (table evaluations, Camps de
-- base) est créée d'après le sujet, et le sujet garde le lien. Seul ce
-- lien peut encore changer sur un sujet validé : tout le reste reste figé.
alter table sujets_evaluation add column if not exists evaluation_id uuid references evaluations(id) on delete set null;

create or replace function figer_sujet_evaluation() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.statut = 'validee' then
    if to_jsonb(new) - 'evaluation_id' - 'updated_at' <> to_jsonb(old) - 'evaluation_id' - 'updated_at' then
      raise exception 'Évaluation déjà validée : elle ne peut plus être modifiée';
    end if;
    if new.evaluation_id is not null and not exists (select 1 from evaluations ev where ev.id = new.evaluation_id and ev.ecole_id = old.ecole_id and ev.classe_id = old.classe_id) then
      raise exception 'Grille de notes invalide';
    end if;
    new.updated_at := now();
    return new;
  end if;
  if tg_op = 'UPDATE' then
    new.id := old.id; new.ecole_id := old.ecole_id; new.enseignant_id := old.enseignant_id; new.auteur_id := old.auteur_id; new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  if new.statut = 'validee' then
    if char_length(regexp_replace(new.contenu_html, '<[^>]*>|&nbsp;|\s', '', 'g')) < 10 then raise exception 'Le sujet est vide : ajoutez son contenu avant de le valider'; end if;
    new.valide_le := now();
  else
    new.valide_le := null;
  end if;
  return new;
end $$;

-- L'enseignant peut mettre à jour ses propres sujets (le déclencheur ci-dessus fige ceux qui sont validés)
drop policy if exists "enseignant sujets modification" on sujets_evaluation;
create policy "enseignant sujets modification" on sujets_evaluation for update
  using (ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id())
  with check (ecole_id = mon_ecole_id() and mon_role() = 'enseignant' and enseignant_id = mon_enseignant_id() and classe_id = any(mes_classes()));

-- =====================================================================
-- 118. DURCISSEMENT DES DROITS (audit du 2026-11-14)
-- =====================================================================
-- Les règles RLS protégeaient déjà chaque table ; on retire en plus au
-- visiteur non connecté (anon) tout droit d'écriture sur les tables, et
-- à tout le monde les droits TRUNCATE / REFERENCES / TRIGGER, que la
-- RLS ne couvre pas et dont l'application n'a jamais besoin.
-- Les fonctions de déclencheurs ne sont plus appelables directement.
do $$ declare t record; f record; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind in ('r', 'v') loop
    execute format('revoke insert, update, delete, truncate, references, trigger on public.%I from anon', t.relname);
    execute format('revoke truncate, references, trigger on public.%I from authenticated', t.relname);
  end loop;
  for f in select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) args from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prorettype = 'trigger'::regtype loop
    execute format('revoke all on function public.%I(%s) from public, anon, authenticated', f.proname, f.args);
  end loop;
end $$;

-- =====================================================================
-- 119. REMPLISSAGE INTELLIGENT : COMPTEUR DU MOIS VISIBLE (2026-11-15)
-- =====================================================================
-- Le personnel voit, avant d'analyser un document, combien d'analyses
-- l'école a utilisées ce mois-ci sur son quota (aucun détail : ni qui,
-- ni quel formulaire). Le détail reste réservé à la direction.
create or replace function usage_remplissage_mois()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when mon_ecole_id() is null or mon_role() not in ('secretariat', 'direction', 'fondation', 'enseignant') then null
    else jsonb_build_object(
      'utilise', (select count(*) from usage_remplissage_intelligent u where u.ecole_id = mon_ecole_id() and u.created_at >= date_trunc('month', now())),
      'limite', (select coalesce(limite_remplissage_mensuelle, 100) from ecoles where id = mon_ecole_id()))
  end
$$;
revoke all on function usage_remplissage_mois() from public, anon;
grant execute on function usage_remplissage_mois() to authenticated;

-- =====================================================================
-- 120. CANTINE DANS LA COMPTABILITÉ (2026-11-15)
-- =====================================================================
-- La cantine devient un module de la comptabilité : un tarif (par mois,
-- trimestre ou année), les élèves inscrits, leurs paiements et ce qui
-- reste dû depuis leur inscription. Elle réutilise les tables des
-- activités (mêmes règles d'accès, mêmes reçus), marquée type = 'cantine'.
alter table activites add column if not exists type text not null default 'activite';
alter table activites drop constraint if exists activites_type_check;
alter table activites add constraint activites_type_check check (type in ('activite', 'cantine'));
-- Une seule cantine par école
create unique index if not exists activites_une_cantine on activites (ecole_id) where type = 'cantine';

-- =====================================================================
-- 121. LIMITATION DES APPELS RÉPÉTÉS + PLAFOND DU MOTEUR PAYANT (2026-11-17)
-- =====================================================================
-- Trace minimale (qui, quelle action, quand ; aucun contenu) pour limiter
-- les appels répétés aux fonctions serveur. Lisible et modifiable par le
-- seul service (aucune règle d'accès pour les utilisateurs).
create table if not exists limites_appels (
  id bigint generated always as identity primary key,
  user_id uuid not null,
  action text not null check (char_length(action) <= 60),
  created_at timestamptz not null default now()
);
create index if not exists limites_appels_idx on limites_appels (user_id, action, created_at desc);
alter table limites_appels enable row level security;
revoke all on limites_appels from anon, authenticated;

-- Moteur d'IA utilisé à chaque analyse (groq = gratuit ; secours = Anthropic, payant) :
-- permet de plafonner le moteur payant pour toute la plateforme.
alter table usage_remplissage_intelligent add column if not exists moteur text;

-- =====================================================================
-- 122. VISITEUR NON CONNECTÉ : PLUS AUCUN DROIT DE LECTURE (2026-11-17)
-- =====================================================================
-- Rapport d'attaque « API » : seule push_abonnements répondait 200 (0 ligne)
-- à un visiteur anonyme. Les pages publiques (affichage, préinscription,
-- pointage GPS) passent UNIQUEMENT par des fonctions contrôlées : le rôle
-- anon n'a besoin d'aucun droit sur les tables et vues. Deuxième couche,
-- en plus des règles RLS (qui protégeaient déjà tout).
do $$ declare t record; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind in ('r', 'v', 'm') loop
    execute format('revoke select on public.%I from anon', t.relname);
  end loop;
end $$;
-- Tables créées plus tard : pas de droit automatique pour anon
alter default privileges in schema public revoke select, insert, update, delete, truncate, references, trigger on tables from anon;

-- =====================================================================
-- 123. RECHERCHE D'ENFANT AVANT VALIDATION : PLUS DE « 3 LETTRES » (2026-11-17)
-- =====================================================================
-- Rapport d'attaque « navigateur » : un compte Google non encore validé
-- pouvait, en tapant 3 lettres, lister des enfants (prénom, nom, classe).
-- Désormais, par le nom, il faut connaître le NOM DE FAMILLE COMPLET de
-- l'enfant + le début de son prénom (2 lettres au moins), ou ses prénoms
-- et nom complets. La recherche par le numéro du parent (10 chiffres déjà
-- enregistrés) reste la voie principale. 10 recherches par heure, 5 réponses.
create or replace function norm_nom(t text) returns text
language sql immutable set search_path = public as $$
  select regexp_replace(lower(translate(coalesce(t, ''), 'àâäáãéèêëíìîïóòôöõúùûüçñÀÂÄÁÃÉÈÊËÍÌÎÏÓÒÔÖÕÚÙÛÜÇÑ''’-', 'aaaaaeeeeiiiiooooouuuucnaaaaaeeeeiiiiooooouuuucn   ')), '\s+', ' ', 'g')
$$;

create or replace function rechercher_eleves_demande(p_ecole uuid, p_texte text, p_tel text default null)
returns table (id uuid, prenom text, nom text, classe text)
language plpgsql volatile security definer set search_path = public as $$
declare
  t text := trim(norm_nom(p_texte));
  v_tel text := right(regexp_replace(regexp_replace(coalesce(p_tel, ''), '\D', '', 'g'), '^225', ''), 10);
  n int;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  if not est_perso_admin() then
    select count(*) into n from recherches_demande r where r.user_id = auth.uid() and r.created_at > now() - interval '1 hour';
    if n >= 10 then raise exception 'Trop de recherches : réessayez dans une heure, ou demandez l’aide de l’école.'; end if;
    insert into recherches_demande (user_id, ecole_id) values (auth.uid(), p_ecole);
  end if;
  delete from recherches_demande r where r.created_at < now() - interval '7 days';
  if char_length(v_tel) = 10 then
    return query
      select e.id, e.prenom, e.nom, c.nom
      from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
      left join classes c on c.id = e.classe_id
      where e.ecole_id = p_ecole and e.statut = 'Actif'
        and regexp_replace(coalesce(e.parent_tel, ''), '\D', '', 'g') like '%' || v_tel || '%'
      order by e.nom, e.prenom limit 5;
    if found then return; end if;
  end if;
  if char_length(t) < 5 then return; end if;
  return query
    select e.id, e.prenom, e.nom, c.nom
    from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
    left join classes c on c.id = e.classe_id
    where e.ecole_id = p_ecole and e.statut = 'Actif'
      and (
        -- NOM complet + au moins 2 lettres du prénom
        (norm_nom(e.nom || ' ' || e.prenom) like t || '%' and char_length(t) >= char_length(norm_nom(e.nom)) + 3)
        -- ou prénoms complets + NOM complet
        or norm_nom(e.prenom || ' ' || e.nom) = t
      )
    order by e.nom, e.prenom limit 5;
end $$;

-- =====================================================================
-- 124. INSCRIPTION PUBLIQUE PAR E-MAIL FERMÉE (2026-11-17, accord du fondateur)
-- =====================================================================
-- Seule l'inscription par Google reste ouverte au public (puis validation
-- par l'école). Les comptes créés PAR L'APPLICATION (parents, enseignants
-- activés par l'école, direction d'une nouvelle école) passent par
-- l'API d'administration avec email_confirm = true : ils arrivent déjà
-- confirmés et ne sont pas concernés. Une inscription publique par e-mail
-- arrive, elle, NON confirmée : elle est refusée.
create or replace function public.refuser_inscription_email_publique()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.raw_app_meta_data->>'provider', 'email') = 'email' and new.email_confirmed_at is null and coalesce(new.is_anonymous, false) = false then
    raise exception 'Inscription par e-mail fermée : utilisez « Continuer avec Google », puis attendez la validation de l''école.';
  end if;
  return new;
end $$;
revoke all on function public.refuser_inscription_email_publique() from public, anon, authenticated;
drop trigger if exists refuser_inscription_email_publique on auth.users;
create trigger refuser_inscription_email_publique before insert on auth.users
  for each row execute function public.refuser_inscription_email_publique();

-- =====================================================================
-- 125. UNE PERSONNE, PLUSIEURS FONCTIONS, ESPACES SÉPARÉS (2026-11-20)
-- =====================================================================
-- Dans une petite école, la même personne peut être directeur, enseignant,
-- secrétaire… Un seul compte (une seule connexion Google), plusieurs
-- FONCTIONS ; la personne choisit « Se connecter en tant que … ».
-- La fonction ACTIVE est profiles.role : toutes les règles d'accès (RLS)
-- l'utilisent déjà. En fonction non enseignante, le compte n'est plus relié
-- à la fiche enseignant (profiles.enseignant_id = null) : AUCUNE donnée ni
-- tâche ni rappel d'enseignant n'est visible tant qu'il n'a pas choisi
-- « Enseignant ». La séparation est faite par le serveur, pas par l'écran.
create table if not exists fonctions_compte (
  user_id uuid not null references auth.users(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  role role_utilisateur not null check (role in ('direction', 'fondation', 'secretariat', 'enseignant')),
  enseignant_id uuid references enseignants(id) on delete cascade,
  ajoute_par uuid default auth.uid(),
  created_at timestamptz not null default now(),
  primary key (user_id, role),
  check ((role = 'enseignant') = (enseignant_id is not null))
);
create unique index if not exists fonctions_compte_une_fiche on fonctions_compte (enseignant_id) where enseignant_id is not null;
alter table fonctions_compte enable row level security;
drop policy if exists "fonctions lecture" on fonctions_compte;
create policy "fonctions lecture" on fonctions_compte for select using (
  ecole_id = mon_ecole_id() and (user_id = auth.uid() or est_admin()));
-- Écritures : uniquement par les fonctions ci-dessous (aucune règle d'écriture directe)
revoke insert, update, delete on fonctions_compte from anon, authenticated;
grant select on fonctions_compte to authenticated;

-- Mes fonctions (pour le choix « Se connecter en tant que »)
create or replace function mes_fonctions() returns table (role text, enseignant_id uuid, active boolean)
language sql stable security definer set search_path = public as $$
  select f.role::text, f.enseignant_id, f.role = (select p.role from profiles p where p.id = auth.uid())
  from fonctions_compte f where f.user_id = auth.uid() and f.ecole_id = mon_ecole_id()
  order by array_position(array['direction','fondation','secretariat','enseignant'], f.role::text);
$$;
revoke all on function mes_fonctions() from public, anon;
grant execute on function mes_fonctions() to authenticated;

-- Changer de fonction : seulement vers une fonction que l'école lui a donnée
create or replace function changer_fonction(p_role text)
returns text language plpgsql security definer set search_path = public as $$
declare f fonctions_compte;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  select * into f from fonctions_compte where user_id = auth.uid() and role::text = p_role and ecole_id = mon_ecole_id();
  if not found then raise exception 'Cette fonction ne vous a pas été attribuée'; end if;
  update profiles set role = f.role, enseignant_id = f.enseignant_id where id = auth.uid();
  return f.role::text;
end $$;
revoke all on function changer_fonction(text) from public, anon;
grant execute on function changer_fonction(text) to authenticated;

-- La direction / la fondation attribue une fonction à un compte du personnel de l'école.
-- La fonction actuelle du compte est enregistrée aussi (pour pouvoir y revenir).
create or replace function attribuer_fonction(p_user uuid, p_role text, p_enseignant uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare p profiles;
begin
  if not coalesce(est_admin(), false) then raise exception 'Réservé à la direction et à la fondation'; end if;
  if p_role not in ('direction', 'fondation', 'secretariat', 'enseignant') then raise exception 'Fonction invalide'; end if;
  if p_role = 'fondation' and mon_role() <> 'fondation' then raise exception 'Seule la fondation peut attribuer la fonction Fondation'; end if;
  select * into p from profiles where id = p_user and ecole_id = mon_ecole_id();
  if not found or p.role::text not in ('direction', 'fondation', 'secretariat', 'enseignant') then raise exception 'Compte du personnel introuvable dans votre école'; end if;
  if p_role = 'enseignant' then
    if p_enseignant is null or not exists (select 1 from enseignants e where e.id = p_enseignant and e.ecole_id = mon_ecole_id()) then raise exception 'Choisissez la fiche enseignant'; end if;
    if exists (select 1 from profiles x where x.enseignant_id = p_enseignant and x.id <> p_user)
       or exists (select 1 from fonctions_compte x where x.enseignant_id = p_enseignant and x.user_id <> p_user) then
      raise exception 'Cette fiche enseignant est déjà reliée à un autre compte'; end if;
  end if;
  -- la fonction actuelle d'abord
  insert into fonctions_compte (user_id, ecole_id, role, enseignant_id)
    values (p.id, p.ecole_id, p.role, case when p.role = 'enseignant' then p.enseignant_id end)
    on conflict (user_id, role) do nothing;
  insert into fonctions_compte (user_id, ecole_id, role, enseignant_id)
    values (p.id, p.ecole_id, p_role::role_utilisateur, case when p_role = 'enseignant' then p_enseignant end)
    on conflict (user_id, role) do update set enseignant_id = excluded.enseignant_id;
end $$;
revoke all on function attribuer_fonction(uuid, text, uuid) from public, anon;
grant execute on function attribuer_fonction(uuid, text, uuid) to authenticated;

create or replace function retirer_fonction(p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(est_admin(), false) then raise exception 'Réservé à la direction et à la fondation'; end if;
  if (select role::text from profiles where id = p_user and ecole_id = mon_ecole_id()) = p_role then
    raise exception 'C''est la fonction en cours de ce compte : il doit d''abord se connecter avec une autre fonction'; end if;
  delete from fonctions_compte where user_id = p_user and role::text = p_role and ecole_id = mon_ecole_id();
  -- une seule fonction restante : plus de choix à faire
  delete from fonctions_compte where user_id = p_user and (select count(*) from fonctions_compte where user_id = p_user) = 1;
end $$;
revoke all on function retirer_fonction(uuid, text) from public, anon;
grant execute on function retirer_fonction(uuid, text) to authenticated;

-- Suivi des comptes enseignants : un enseignant qui a la fonction sur un autre compte A un compte
create or replace function etat_comptes_enseignants()
returns table (enseignant_id uuid, a_compte boolean, deja_connecte boolean, alertes_actives boolean)
language sql stable security definer set search_path = public as $$
  with lien as (
    select p.enseignant_id as ens, p.id as uid from profiles p where p.enseignant_id is not null
    union select f.enseignant_id, f.user_id from fonctions_compte f where f.enseignant_id is not null)
  select e.id,
    exists (select 1 from lien l where l.ens = e.id),
    exists (select 1 from lien l join auth.users u on u.id = l.uid where l.ens = e.id and u.last_sign_in_at is not null),
    exists (select 1 from lien l join push_abonnements a on a.user_id = l.uid where l.ens = e.id)
  from enseignants e
  where e.ecole_id = mon_ecole_id() and coalesce(est_perso_admin(), false);
$$;
revoke all on function etat_comptes_enseignants() from public, anon;
grant execute on function etat_comptes_enseignants() to authenticated;

-- =====================================================================
-- 126. POINTAGE DEPUIS L'APPLICATION : GPS DÉTERMINANT (2026-11-20)
-- =====================================================================
-- L'enseignant pointe lui-même depuis son accueil, de 3 façons : GPS,
-- scan de l'affiche QR de l'école, photo prise en direct. Dans les 3 cas,
-- la fonction Edge « pointer-presence » vérifie la position GPS du
-- téléphone : hors de la zone de l'établissement, le pointage est REFUSÉ.
-- Toute tentative refusée est enregistrée (alertes_pointage) et signalée
-- aussitôt à la direction (notification).
-- Appel des élèves : un élève ne peut être noté présent / en retard que
-- par un compte dont la position a été vérifiée DANS l'établissement
-- depuis moins de 2 heures (déclencheur sur presences_eleves, côté
-- serveur : impossible à contourner depuis le navigateur).
-- La direction et la fondation (qui reçoivent les alertes) ne sont pas
-- soumises à cette vérification. Sans zone configurée, rien ne change.
-- =====================================================================

-- Alertes : détail de la tentative refusée
alter table alertes_pointage add column if not exists type text not null default 'enseignant';
alter table alertes_pointage add column if not exists methode text;
alter table alertes_pointage add column if not exists latitude double precision;
alter table alertes_pointage add column if not exists longitude double precision;
alter table alertes_pointage add column if not exists distance_metres integer;
alter table alertes_pointage add column if not exists precision_metres numeric;
alter table alertes_pointage add column if not exists photo_chemin text;
alter table alertes_pointage add column if not exists classe_id text references classes(id) on delete set null;
alter table alertes_pointage add column if not exists auteur_id uuid references auth.users(id) on delete set null;
alter table alertes_pointage add column if not exists auteur_nom text;

-- Pointages : méthode utilisée, photo, motif du refus
alter table pointages_gps add column if not exists methode text not null default 'lien';
alter table pointages_gps add column if not exists photo_chemin text;
alter table pointages_gps add column if not exists motif_refus text;

-- Jeton secret de l'affiche QR de l'école (illisible par les enseignants)
create table if not exists pointage_jetons (
  ecole_id uuid primary key references ecoles(id) on delete cascade,
  jeton text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  cree_le timestamptz not null default now()
);
alter table pointage_jetons enable row level security;  -- aucune policy : seul le serveur y accède
revoke all on pointage_jetons from anon, authenticated;

create or replace function jeton_qr_pointage() returns text
language plpgsql security definer set search_path = public as $$
declare j text;
begin
  if not coalesce(est_perso_admin(), false) then raise exception 'Réservé au personnel de l''école'; end if;
  insert into pointage_jetons(ecole_id) values (mon_ecole_id()) on conflict (ecole_id) do nothing;
  select jeton into j from pointage_jetons where ecole_id = mon_ecole_id();
  return j;
end $$;
revoke all on function jeton_qr_pointage() from public, anon;
grant execute on function jeton_qr_pointage() to authenticated;

-- Nouvelle affiche (l'ancienne ne fonctionne plus) : direction / fondation
create or replace function renouveler_jeton_qr_pointage() returns text
language plpgsql security definer set search_path = public as $$
declare j text;
begin
  if not coalesce(est_admin(), false) then raise exception 'Réservé à la direction'; end if;
  insert into pointage_jetons(ecole_id) values (mon_ecole_id())
    on conflict (ecole_id) do update set jeton = replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), cree_le = now();
  select jeton into j from pointage_jetons where ecole_id = mon_ecole_id();
  return j;
end $$;
revoke all on function renouveler_jeton_qr_pointage() from public, anon;
grant execute on function renouveler_jeton_qr_pointage() to authenticated;

-- Positions vérifiées DANS l'établissement par le serveur (écrites par la fonction Edge seulement)
create table if not exists positions_valides (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  verifie_le timestamptz not null default now(),
  distance_metres integer
);
create index if not exists positions_valides_recent on positions_valides(user_id, verifie_le desc);
alter table positions_valides enable row level security;  -- aucune policy : seul le serveur y accède
revoke all on positions_valides from anon, authenticated;

-- Appel des élèves : « Présent » / « Retard » seulement depuis l'établissement
create or replace function verifier_position_appel() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text; zone boolean;
begin
  if auth.uid() is null then return new; end if;                          -- serveur / maintenance
  if new.statut not in ('Présent', 'Retard') then return new; end if;     -- absent : aucune restriction
  if tg_op = 'UPDATE' and old.statut in ('Présent', 'Retard') then return new; end if; -- motif, présent↔retard
  r := mon_role()::text;
  if r is null or r in ('direction', 'fondation') then return new; end if;
  select (geofence_latitude is not null and geofence_longitude is not null) into zone from ecoles where id = new.ecole_id;
  if not coalesce(zone, false) then return new; end if;
  if not exists (select 1 from positions_valides v where v.user_id = auth.uid() and v.ecole_id = new.ecole_id
                 and v.verifie_le > now() - interval '2 hours') then
    raise exception 'Appel refusé : votre position n''a pas été vérifiée dans l''établissement. Activez la localisation du téléphone et refaites l''appel depuis l''école.';
  end if;
  return new;
end $$;
drop trigger if exists verifier_position_appel on presences_eleves;
create trigger verifier_position_appel before insert or update on presences_eleves
  for each row execute function verifier_position_appel();

-- Photos de pointage : stockage privé, dossier = identifiant de l'école ; lecture par le personnel de l'école
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pointages', 'pointages', false, 2097152, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "pointages lecture personnel" on storage.objects;
create policy "pointages lecture personnel" on storage.objects for select to authenticated
  using (bucket_id = 'pointages' and (storage.foldername(name))[1] = mon_ecole_id()::text and est_perso_admin());

-- =====================================================================
-- 127. ALERTES DE POINTAGE CLASSÉES : SUSPECT OU TECHNIQUE (2026-11-21)
-- =====================================================================
-- « fraude » : clairement hors de l'établissement, position trop parfaite
-- (fausse position GPS), QR détourné. « technique » : position incertaine
-- ou trop imprécise, localisation coupée — sans soupçon de fraude.
-- Les anciennes alertes restent « fraude » (valeur par défaut prudente).
-- =====================================================================
alter table alertes_pointage add column if not exists gravite text not null default 'fraude';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'alertes_pointage_gravite_check') then
    alter table alertes_pointage add constraint alertes_pointage_gravite_check check (gravite in ('fraude', 'technique'));
  end if;
end $$;

-- =====================================================================
-- 128. MOT DE PASSE PERSONNEL OBLIGATOIRE (2026-11-21)
-- =====================================================================
-- Plusieurs comptes réels avaient reçu le MÊME mot de passe connu. Chaque
-- compte qui se connecte par e-mail + mot de passe (pas Google) doit
-- choisir son propre mot de passe à la prochaine connexion.
-- Le drapeau ne s'efface QUE quand le mot de passe change vraiment
-- (déclencheur sur auth.users) : ni la personne ni la direction ne peut
-- l'effacer à la main. La direction peut en revanche l'imposer à nouveau.
-- =====================================================================
alter table profiles add column if not exists mdp_a_changer boolean not null default false;

update profiles p set mdp_a_changer = true
where p.role::text <> 'developpeur'
  and exists (select 1 from auth.identities i where i.user_id = p.id and i.provider = 'email');

create or replace function verrou_mdp_a_changer() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Depuis l'application (utilisateur connecté) : on peut imposer, jamais effacer
  if auth.uid() is not null and old.mdp_a_changer and not new.mdp_a_changer then
    new.mdp_a_changer := true;
  end if;
  return new;
end $$;
drop trigger if exists verrou_mdp_a_changer on profiles;
create trigger verrou_mdp_a_changer before update on profiles
  for each row execute function verrou_mdp_a_changer();

create or replace function mdp_change_efface_drapeau() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password then
    update public.profiles set mdp_a_changer = false where id = new.id;
  end if;
  return new;
end $$;
drop trigger if exists mdp_change_efface_drapeau on auth.users;
create trigger mdp_change_efface_drapeau after update of encrypted_password on auth.users
  for each row execute function mdp_change_efface_drapeau();

-- =====================================================================
-- 129. PERSONNES CONNECTÉES ET MESSAGES ENTRE COLLÈGUES (2026-11-26)
-- =====================================================================
-- Demande de Vehi Zoh Junior : « comme sur Messenger » — le personnel
-- (direction, fondation, secrétariat, enseignants) voit qui est connecté
-- (voyant vert) ou non (voyant gris), et peut s'écrire directement.
-- Présence : l'application signale « je suis là » toutes les minutes tant
-- qu'elle est ouverte ; une personne est « connectée » si son dernier
-- signal date de moins de 2 minutes. Aucun parent, aucun portier.
-- Messages : de personne à personne, dans la même école uniquement ;
-- chacun ne lit que ses propres conversations ; seul le destinataire
-- marque un message comme lu (fonction ci-dessous, pas d'écriture directe).
-- =====================================================================
create or replace function est_personnel() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role() in ('direction','fondation','secretariat','enseignant'), false)
$$;
revoke all on function est_personnel() from public, anon;
grant execute on function est_personnel() to authenticated;

create table if not exists presence_personnel (
  user_id uuid primary key references profiles(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  vu_le timestamptz not null default now()
);
alter table presence_personnel enable row level security;
revoke all on presence_personnel from anon, authenticated;   -- lecture/écriture par les fonctions seulement
drop policy if exists "double verification" on presence_personnel;
create policy "double verification" on presence_personnel as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

create table if not exists messages_personnel (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  expediteur_id uuid not null references profiles(id) on delete cascade,
  destinataire_id uuid not null references profiles(id) on delete cascade,
  contenu text not null check (char_length(btrim(contenu)) between 1 and 2000),
  lu_at timestamptz,
  created_at timestamptz not null default now(),
  check (expediteur_id <> destinataire_id)
);
create index if not exists messages_personnel_dest on messages_personnel (destinataire_id, lu_at);
create index if not exists messages_personnel_conv on messages_personnel (ecole_id, expediteur_id, destinataire_id, created_at desc);
alter table messages_personnel enable row level security;
revoke all on messages_personnel from anon;
revoke update, delete on messages_personnel from authenticated;
grant select, insert on messages_personnel to authenticated;

drop policy if exists "messages personnel lecture" on messages_personnel;
create policy "messages personnel lecture" on messages_personnel for select using (
  est_personnel() and ecole_id = mon_ecole_id() and auth.uid() in (expediteur_id, destinataire_id));

drop policy if exists "messages personnel envoi" on messages_personnel;
create policy "messages personnel envoi" on messages_personnel for insert with check (
  est_personnel() and expediteur_id = auth.uid() and ecole_id = mon_ecole_id() and lu_at is null
  and exists (select 1 from profiles d where d.id = destinataire_id and d.ecole_id = mon_ecole_id()
              and d.role::text in ('direction','fondation','secretariat','enseignant')));

drop policy if exists "double verification" on messages_personnel;
create policy "double verification" on messages_personnel as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

-- « Je suis là » (appelé toutes les minutes par l'application ouverte)
create or replace function signaler_presence() returns void
language plpgsql security definer set search_path = public as $$
begin
  if not est_personnel() or not double_verification_ok() then return; end if;
  insert into presence_personnel (user_id, ecole_id, vu_le) values (auth.uid(), mon_ecole_id(), now())
  on conflict (user_id) do update set ecole_id = excluded.ecole_id, vu_le = now();
end $$;
revoke all on function signaler_presence() from public, anon;
grant execute on function signaler_presence() to authenticated;

-- Déconnexion : le voyant passe au gris tout de suite
create or replace function quitter_presence() returns void
language sql security definer set search_path = public as $$
  update presence_personnel set vu_le = now() - interval '10 minutes' where user_id = auth.uid();
$$;
revoke all on function quitter_presence() from public, anon;
grant execute on function quitter_presence() to authenticated;

-- Liste du personnel de MON école : nom, fonction, connecté ou non, messages non lus
create or replace function personnel_connecte()
returns table (id uuid, nom text, role text, civilite text, en_ligne boolean, vu_le timestamptz, non_lus integer)
language sql stable security definer set search_path = public as $$
  select p.id,
         coalesce(nullif(btrim(p.nom_complet), ''), 'Sans nom'),
         p.role::text, p.civilite,
         coalesce(pp.vu_le > now() - interval '2 minutes', false),
         pp.vu_le,
         (select count(*)::int from messages_personnel m
           where m.destinataire_id = auth.uid() and m.expediteur_id = p.id and m.lu_at is null)
  from profiles p
  left join presence_personnel pp on pp.user_id = p.id
  where est_personnel() and double_verification_ok()
    and p.ecole_id = mon_ecole_id() and p.id <> auth.uid()
    and p.role::text in ('direction','fondation','secretariat','enseignant')
  order by 5 desc, 2;
$$;
revoke all on function personnel_connecte() from public, anon;
grant execute on function personnel_connecte() to authenticated;

-- Le destinataire marque comme lus les messages reçus d'une personne
create or replace function marquer_messages_lus(p_de uuid) returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not est_personnel() or not double_verification_ok() then return 0; end if;
  update messages_personnel set lu_at = now()
   where destinataire_id = auth.uid() and expediteur_id = p_de and lu_at is null;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function marquer_messages_lus(uuid) from public, anon;
grant execute on function marquer_messages_lus(uuid) to authenticated;

-- =====================================================================
-- 130. REGISTRE DES NOTES DU JOUR — SECRÉTARIAT (2026-11-26)
-- =====================================================================
-- Demande de Vehi Zoh Junior : la secrétaire prend des notes pendant la
-- journée (chaque note datée et horodatée), le soir elle les met au propre
-- et les envoie à la validation ; validée, la page entre dans le registre
-- des notes journalières et n'est plus modifiable.
-- Une page par jour et par auteur. Écriture : secrétariat, direction,
-- fondation (personnel administratif). Validation : direction ou fondation,
-- jamais sa propre page. Lecture : l'auteur, la direction et la fondation.
-- Les règles (statut, validation, verrouillage) sont tenues par le serveur.
-- =====================================================================
create table if not exists notes_jour_pages (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  auteur_id uuid not null references profiles(id) on delete cascade,
  auteur_nom text,
  jour date not null,
  contenu_propre text not null default '' check (char_length(contenu_propre) <= 20000),
  statut text not null default 'brouillon' check (statut in ('brouillon', 'a_valider', 'a_corriger', 'validee')),
  soumis_le timestamptz,
  valide_par uuid references profiles(id) on delete set null,
  valide_par_nom text,
  valide_le timestamptz,
  commentaire_validation text check (char_length(commentaire_validation) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (ecole_id, auteur_id, jour)
);
create index if not exists notes_jour_pages_ecole_jour on notes_jour_pages (ecole_id, jour desc);

create table if not exists notes_jour_entrees (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  page_id uuid not null references notes_jour_pages(id) on delete cascade,
  auteur_id uuid not null references profiles(id) on delete cascade,
  categorie text not null default 'Divers' check (char_length(categorie) <= 40),
  texte text not null check (char_length(btrim(texte)) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index if not exists notes_jour_entrees_page on notes_jour_entrees (page_id, created_at);

alter table notes_jour_pages enable row level security;
alter table notes_jour_entrees enable row level security;
revoke all on notes_jour_pages, notes_jour_entrees from anon;
grant select, insert, update on notes_jour_pages to authenticated;
revoke delete on notes_jour_pages from authenticated;
grant select, insert, delete on notes_jour_entrees to authenticated;
revoke update on notes_jour_entrees from authenticated;

-- Pages
drop policy if exists "notes jour lecture" on notes_jour_pages;
create policy "notes jour lecture" on notes_jour_pages for select using (
  ecole_id = mon_ecole_id() and est_perso_admin() and (auteur_id = auth.uid() or est_admin()));
drop policy if exists "notes jour creation" on notes_jour_pages;
create policy "notes jour creation" on notes_jour_pages for insert with check (
  ecole_id = mon_ecole_id() and est_perso_admin() and auteur_id = auth.uid() and statut = 'brouillon'
  and valide_par is null and valide_le is null and soumis_le is null);
drop policy if exists "notes jour modification" on notes_jour_pages;
create policy "notes jour modification" on notes_jour_pages for update using (
  ecole_id = mon_ecole_id() and est_perso_admin() and (auteur_id = auth.uid() or est_admin()))
  with check (ecole_id = mon_ecole_id());

-- Garde du serveur : qui peut changer quoi, horodatage, verrouillage après validation
create or replace function garder_notes_jour_pages() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_nom text;
begin
  if tg_op = 'INSERT' then
    select nullif(btrim(nom_complet), '') into v_nom from profiles where id = new.auteur_id;
    new.auteur_nom := coalesce(v_nom, 'Secrétariat');
    new.created_at := now(); new.updated_at := now();
    return new;
  end if;
  if old.statut = 'validee' then raise exception 'Cette note du jour est validée : elle ne peut plus être modifiée.'; end if;
  -- Champs jamais modifiables
  new.id := old.id; new.ecole_id := old.ecole_id; new.auteur_id := old.auteur_id; new.auteur_nom := old.auteur_nom;
  new.jour := old.jour; new.created_at := old.created_at;
  if new.statut in ('validee', 'a_corriger') and new.statut is distinct from old.statut then
    -- Validation : direction / fondation, page envoyée, jamais sa propre page
    if not coalesce(est_admin(), false) then raise exception 'Seules la direction et la fondation valident les notes du jour.'; end if;
    if old.auteur_id = auth.uid() then raise exception 'On ne valide pas sa propre note du jour.'; end if;
    if old.statut <> 'a_valider' then raise exception 'Cette note n''a pas été envoyée à la validation.'; end if;
    select nullif(btrim(nom_complet), '') into v_nom from profiles where id = auth.uid();
    new.contenu_propre := old.contenu_propre; new.soumis_le := old.soumis_le;
    new.valide_par := auth.uid(); new.valide_par_nom := coalesce(v_nom, 'Direction'); new.valide_le := now();
    if new.statut = 'a_corriger' and coalesce(btrim(new.commentaire_validation), '') = '' then
      raise exception 'Indiquez ce qu''il faut corriger.'; end if;
  else
    -- Auteur : brouillon ou envoi à la validation ; rien sur les champs de validation
    if old.auteur_id <> auth.uid() then raise exception 'Seul l''auteur modifie sa note du jour.'; end if;
    if new.statut not in ('brouillon', 'a_valider') then new.statut := old.statut; end if;
    new.valide_par := old.valide_par; new.valide_par_nom := old.valide_par_nom; new.valide_le := old.valide_le;
    new.commentaire_validation := old.commentaire_validation;
    if new.statut = 'a_valider' and old.statut <> 'a_valider' then
      if coalesce(btrim(new.contenu_propre), '') = '' then raise exception 'Mettez la note au propre avant de l''envoyer.'; end if;
      new.soumis_le := now();
    else new.soumis_le := old.soumis_le; end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists garder_notes_jour_pages on notes_jour_pages;
create trigger garder_notes_jour_pages before insert or update on notes_jour_pages
  for each row execute function garder_notes_jour_pages();

-- Notes de la journée (entrées horodatées par le serveur)
drop policy if exists "notes jour entrees lecture" on notes_jour_entrees;
create policy "notes jour entrees lecture" on notes_jour_entrees for select using (
  ecole_id = mon_ecole_id() and exists (select 1 from notes_jour_pages p where p.id = page_id));
drop policy if exists "notes jour entrees ajout" on notes_jour_entrees;
create policy "notes jour entrees ajout" on notes_jour_entrees for insert with check (
  ecole_id = mon_ecole_id() and auteur_id = auth.uid()
  and exists (select 1 from notes_jour_pages p where p.id = page_id and p.auteur_id = auth.uid() and p.statut in ('brouillon', 'a_corriger')));
drop policy if exists "notes jour entrees retrait" on notes_jour_entrees;
create policy "notes jour entrees retrait" on notes_jour_entrees for delete using (
  ecole_id = mon_ecole_id() and auteur_id = auth.uid()
  and exists (select 1 from notes_jour_pages p where p.id = page_id and p.statut in ('brouillon', 'a_corriger')));

create or replace function horodater_note_jour_entree() returns trigger
language plpgsql as $$ begin new.created_at := now(); return new; end $$;
drop trigger if exists horodater_note_jour_entree on notes_jour_entrees;
create trigger horodater_note_jour_entree before insert on notes_jour_entrees
  for each row execute function horodater_note_jour_entree();

drop policy if exists "double verification" on notes_jour_pages;
create policy "double verification" on notes_jour_pages as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());
drop policy if exists "double verification" on notes_jour_entrees;
create policy "double verification" on notes_jour_entrees as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

-- =====================================================================
-- 131. APPELS DE LA CANTINE, DES ACTIVITÉS ET DU RENFORCEMENT ;
--      DEMANDES DE PERMISSION (2026-11-27)
-- =====================================================================
-- Demande de Vehi Zoh Junior :
--  - appel des élèves à la cantine chaque midi, au taekwondo (et toute autre
--    activité) les jours d'entraînement, au cours de renforcement (espace
--    enseignant) ;
--  - demandes de permission : personnel → direction, parent → école,
--    élève → enseignant (noté par l'enseignant).
-- =====================================================================

-- Jours où l'on fait l'appel d'une activité (1 = lundi … 7 = dimanche)
alter table activites add column if not exists jours_appel int[];

create table if not exists appels_groupes (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  groupe text not null check (groupe = 'renforcement' or groupe ~ '^activite:[0-9a-f-]{36}$'),
  eleve_id uuid not null references eleves(id) on delete cascade,
  date date not null,
  statut text not null check (statut in ('Présent', 'Absent', 'Retard')),
  saisi_par uuid default auth.uid(),
  saisi_le timestamptz not null default now(),
  unique (ecole_id, groupe, eleve_id, date)
);
create index if not exists appels_groupes_jour on appels_groupes (ecole_id, groupe, date);
alter table appels_groupes enable row level security;
revoke all on appels_groupes from anon;
grant select, insert, update, delete on appels_groupes to authenticated;

-- Peut faire l'appel de cet élève dans ce groupe ?
--  personnel administratif : toujours ; enseignant : activités de l'école,
--  et renforcement seulement pour les élèves de ses classes.
create or replace function peut_appeler_groupe(p_groupe text, p_eleve uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from eleves e where e.id = p_eleve and e.ecole_id = mon_ecole_id())
     and (coalesce(est_perso_admin(), false)
          or (mon_role() = 'enseignant' and (
                p_groupe like 'activite:%'
                or exists (select 1 from eleves e join enseignants t on t.id = mon_enseignant_id()
                           where e.id = p_eleve and e.classe_id = any(coalesce(t.classes_assignees, '{}'))))))
$$;
revoke all on function peut_appeler_groupe(text, uuid) from public, anon;
grant execute on function peut_appeler_groupe(text, uuid) to authenticated;

drop policy if exists "appels groupes lecture" on appels_groupes;
create policy "appels groupes lecture" on appels_groupes for select using (ecole_id = mon_ecole_id() and peut_appeler_groupe(groupe, eleve_id));
drop policy if exists "appels groupes ecriture" on appels_groupes;
create policy "appels groupes ecriture" on appels_groupes for insert with check (ecole_id = mon_ecole_id() and peut_appeler_groupe(groupe, eleve_id) and date <= current_date and date >= current_date - 7);
drop policy if exists "appels groupes modification" on appels_groupes;
create policy "appels groupes modification" on appels_groupes for update using (ecole_id = mon_ecole_id() and peut_appeler_groupe(groupe, eleve_id))
  with check (ecole_id = mon_ecole_id() and peut_appeler_groupe(groupe, eleve_id) and date <= current_date and date >= current_date - 7);
drop policy if exists "appels groupes retrait" on appels_groupes;
create policy "appels groupes retrait" on appels_groupes for delete using (ecole_id = mon_ecole_id() and peut_appeler_groupe(groupe, eleve_id) and date >= current_date - 7);
drop policy if exists "double verification" on appels_groupes;
create policy "double verification" on appels_groupes as restrictive for all to authenticated using (double_verification_ok()) with check (double_verification_ok());

create or replace function horodater_appel_groupe() returns trigger language plpgsql as $$
begin new.saisi_par := auth.uid(); new.saisi_le := now(); return new; end $$;
drop trigger if exists horodater_appel_groupe on appels_groupes;
create trigger horodater_appel_groupe before insert or update on appels_groupes for each row execute function horodater_appel_groupe();

-- Les enseignants peuvent LIRE les activités et leurs inscrits (pour faire l'appel), sans les modifier
drop policy if exists "activites lecture enseignant" on activites;
create policy "activites lecture enseignant" on activites for select using (ecole_id = mon_ecole_id() and mon_role() = 'enseignant');
drop policy if exists "inscriptions activites lecture enseignant" on inscriptions_activites;
create policy "inscriptions activites lecture enseignant" on inscriptions_activites for select using (ecole_id = mon_ecole_id() and mon_role() = 'enseignant');

-- ---------------------------------------------------------------------
-- Demandes de permission
-- ---------------------------------------------------------------------
create table if not exists permissions (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  categorie text not null check (categorie in ('personnel', 'parent', 'eleve')),
  demandeur_id uuid not null references profiles(id) on delete cascade,
  demandeur_nom text,
  eleve_id uuid references eleves(id) on delete cascade,
  type text not null check (char_length(type) between 2 and 60),
  date_debut date not null,
  date_fin date not null,
  heure_debut time,
  heure_fin time,
  motif text not null check (char_length(btrim(motif)) between 2 and 1000),
  qui_recupere text check (char_length(qui_recupere) <= 120),
  statut text not null default 'en_attente' check (statut in ('en_attente', 'accordee', 'refusee', 'annulee')),
  decision_par uuid references profiles(id) on delete set null,
  decision_nom text,
  decision_le timestamptz,
  commentaire text check (char_length(commentaire) <= 1000),
  heure_retour time,
  created_at timestamptz not null default now(),
  check (date_fin >= date_debut),
  check ((categorie = 'personnel') = (eleve_id is null))
);
create index if not exists permissions_ecole on permissions (ecole_id, date_debut desc);
alter table permissions enable row level security;
revoke all on permissions from anon;
grant select, insert, update on permissions to authenticated;
revoke delete on permissions from authenticated;

drop policy if exists "permissions lecture" on permissions;
create policy "permissions lecture" on permissions for select using (
  ecole_id = mon_ecole_id() and (
    demandeur_id = auth.uid()
    or coalesce(est_admin(), false)
    or (mon_role() = 'secretariat' and categorie in ('parent', 'eleve'))
    or (mon_role() = 'enseignant' and categorie in ('parent', 'eleve') and exists (select 1 from eleves e join enseignants t on t.id = mon_enseignant_id()
          where e.id = eleve_id and e.classe_id = any(coalesce(t.classes_assignees, '{}'))))
    or (coalesce(est_portier(), false) and categorie = 'parent' and statut = 'accordee' and current_date between date_debut and date_fin)));
drop policy if exists "permissions creation" on permissions;
create policy "permissions creation" on permissions for insert with check (
  ecole_id = mon_ecole_id() and demandeur_id = auth.uid() and (
    (categorie = 'personnel' and (coalesce(est_personnel(), false) or coalesce(est_portier(), false)) and statut = 'en_attente')
    or (categorie = 'parent' and coalesce(est_parent_de(eleve_id), false) and statut = 'en_attente')
    or (categorie = 'eleve' and (coalesce(est_perso_admin(), false) or (mon_role() = 'enseignant' and peut_appeler_groupe('renforcement', eleve_id))) and statut = 'accordee')));
drop policy if exists "permissions modification" on permissions;
create policy "permissions modification" on permissions for update using (ecole_id = mon_ecole_id() and (demandeur_id = auth.uid() or coalesce(est_perso_admin(), false)))
  with check (ecole_id = mon_ecole_id());
drop policy if exists "double verification" on permissions;
create policy "double verification" on permissions as restrictive for all to authenticated using (double_verification_ok()) with check (double_verification_ok());

-- Garde du serveur : nom du demandeur, décision réservée, plus rien ne bouge après décision
create or replace function garder_permissions() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_nom text;
begin
  if tg_op = 'INSERT' then
    select nullif(btrim(nom_complet), '') into v_nom from profiles where id = new.demandeur_id;
    new.demandeur_nom := coalesce(v_nom, new.demandeur_nom, 'Demandeur');
    new.created_at := now();
    if new.categorie = 'eleve' then new.decision_par := auth.uid(); new.decision_nom := v_nom; new.decision_le := now();
    else new.decision_par := null; new.decision_nom := null; new.decision_le := null; new.commentaire := null; end if;
    return new;
  end if;
  -- champs jamais modifiables
  new.id := old.id; new.ecole_id := old.ecole_id; new.categorie := old.categorie; new.demandeur_id := old.demandeur_id;
  new.demandeur_nom := old.demandeur_nom; new.eleve_id := old.eleve_id; new.created_at := old.created_at;
  if old.categorie = 'eleve' then
    -- permission en classe : seul l'heure de retour se complète
    new.type := old.type; new.motif := old.motif; new.date_debut := old.date_debut; new.date_fin := old.date_fin;
    new.heure_debut := old.heure_debut; new.statut := old.statut; new.decision_par := old.decision_par; new.decision_nom := old.decision_nom; new.decision_le := old.decision_le;
    return new;
  end if;
  if old.statut <> 'en_attente' then raise exception 'Cette demande a déjà reçu une réponse : elle ne peut plus être modifiée.'; end if;
  if new.statut in ('accordee', 'refusee') then
    if old.demandeur_id = auth.uid() then raise exception 'On ne répond pas à sa propre demande.'; end if;
    if old.categorie = 'personnel' and not coalesce(est_admin(), false) then raise exception 'Seules la direction et la fondation répondent aux demandes du personnel.'; end if;
    if old.categorie = 'parent' and not coalesce(est_perso_admin(), false) then raise exception 'Réponse réservée à l’administration.'; end if;
    select nullif(btrim(nom_complet), '') into v_nom from profiles where id = auth.uid();
    new.decision_par := auth.uid(); new.decision_nom := coalesce(v_nom, 'Direction'); new.decision_le := now();
    -- la demande elle-même ne change pas
    new.type := old.type; new.motif := old.motif; new.date_debut := old.date_debut; new.date_fin := old.date_fin;
    new.heure_debut := old.heure_debut; new.heure_fin := old.heure_fin; new.qui_recupere := old.qui_recupere;
  elsif new.statut = 'annulee' then
    if old.demandeur_id <> auth.uid() then raise exception 'Seul le demandeur annule sa demande.'; end if;
    new.decision_par := null; new.decision_nom := null; new.decision_le := null; new.commentaire := old.commentaire;
  else
    -- encore en attente : seul le demandeur modifie sa demande
    if old.demandeur_id <> auth.uid() then raise exception 'Seul le demandeur modifie sa demande.'; end if;
    new.statut := 'en_attente'; new.decision_par := null; new.decision_nom := null; new.decision_le := null; new.commentaire := old.commentaire;
  end if;
  return new;
end $$;
drop trigger if exists garder_permissions on permissions;
create trigger garder_permissions before insert or update on permissions for each row execute function garder_permissions();

-- =====================================================================
-- 132. INVITATION PARENT : PAPA ET MAMAN, ET COMPTE GOOGLE DÉJÀ UTILISÉ (2026-11-30, accord du fondateur)
-- =====================================================================
-- Constat : une invitation par famille, à usage unique. Le 2e parent de la
-- famille (ou le même parent qui choisit une autre adresse Gmail sur un
-- nouveau téléphone) tombait sur « déjà utilisée » et restait bloqué.
-- Désormais : une invitation sert à DEUX comptes Google différents au plus
-- (Papa et Maman), dans ses 30 jours. Si elle a déjà servi, l'aperçu indique
-- l'adresse masquée (ex. j•••@gmail.com) pour que le parent reprenne le bon compte.
alter table invitations_parents add column if not exists utilise_par2 uuid references auth.users(id) on delete set null;
alter table invitations_parents add column if not exists utilise_at2 timestamptz;

create or replace function masquer_email(p text) returns text
language sql immutable set search_path = public as $$
  select case when coalesce(p, '') !~ '@' then '' else left(split_part(p, '@', 1), 1) || '•••@' || split_part(p, '@', 2) end
$$;
revoke all on function masquer_email(text) from public, anon, authenticated;

drop function if exists apercu_invitation_parent(text);
create function apercu_invitation_parent(p_code text)
returns table (ecole_id uuid, nom_ecole text, enfants text, valide boolean, compte_deja_utilise text, deja_moi boolean)
language sql stable security definer set search_path = public as $$
  select i.ecole_id, ec.nom_ecole,
    (select string_agg(e.prenom || ' (' || coalesce(c.nom, '') || ')', ', ' order by e.prenom) from eleves e left join classes c on c.id = e.classe_id where e.id = any(i.eleve_ids)),
    i.expire_at > now() and (i.utilise_at is null or i.utilise_at2 is null),
    (select string_agg(masquer_email(u.email), ' ou ') from auth.users u where u.id in (i.utilise_par, i.utilise_par2)),
    coalesce(auth.uid() in (i.utilise_par, i.utilise_par2), false)
  from invitations_parents i join ecoles ec on ec.id = i.ecole_id
  where i.code = p_code and auth.uid() is not null
$$;
revoke all on function apercu_invitation_parent(text) from public, anon;
grant execute on function apercu_invitation_parent(text) to authenticated;

create or replace function utiliser_invitation_parent(p_code text, p_civilite text, p_nom text)
returns void language plpgsql security definer set search_path = public as $$
declare i invitations_parents%rowtype; v_nom text := trim(coalesce(p_nom, '')); e uuid;
begin
  if auth.uid() is null then raise exception 'Non connecté'; end if;
  if p_civilite not in ('M', 'F') then raise exception 'Choisissez Papa ou Maman'; end if;
  if char_length(v_nom) not between 2 and 80 then raise exception 'Indiquez votre nom'; end if;
  select * into i from invitations_parents where code = p_code for update;
  if not found then raise exception 'Invitation introuvable'; end if;
  if i.expire_at <= now() then raise exception 'Cette invitation a expiré. Demandez un nouveau lien à l''école.'; end if;
  if i.utilise_at is not null and i.utilise_at2 is not null then raise exception 'Cette invitation a déjà servi aux deux parents. Demandez un nouveau lien à l''école.'; end if;
  if exists (select 1 from profiles where id = auth.uid()) then raise exception 'Ce compte a déjà un accès EcoMaZ'; end if;
  insert into profiles (id, ecole_id, role, nom_complet, civilite, nom_appel)
    values (auth.uid(), i.ecole_id, 'parent', v_nom, p_civilite, upper(split_part(v_nom, ' ', array_length(string_to_array(v_nom, ' '), 1))));
  foreach e in array i.eleve_ids loop
    if exists (select 1 from eleves where id = e and ecole_id = i.ecole_id) then
      insert into parents_eleves (ecole_id, parent_profile_id, eleve_id) values (i.ecole_id, auth.uid(), e) on conflict do nothing;
    end if;
  end loop;
  if i.utilise_at is null then
    update invitations_parents set utilise_par = auth.uid(), utilise_at = now() where id = i.id;
  else
    update invitations_parents set utilise_par2 = auth.uid(), utilise_at2 = now() where id = i.id;
  end if;
  update demandes_acces set statut = 'approuvee' where user_id = auth.uid() and ecole_id = i.ecole_id and statut = 'en_attente';
end $$;
revoke all on function utiliser_invitation_parent(text, text, text) from public, anon;
grant execute on function utiliser_invitation_parent(text, text, text) to authenticated;

-- =====================================================================
-- 133. SIGNAL DES PARENTS ET DU PORTIER ; SUIVI DES LIENS D'INVITATION (2026-11-30)
-- =====================================================================
-- Demande du fondateur : savoir CONCRÈTEMENT si le parent qui a reçu le lien
-- a pu se connecter, voir combien de parents sont connectés, et avoir le
-- voyant (vert / gris) aussi pour les parents et pour le portier.
-- - Présence : les applications Parent et Portier envoient le même signal
--   « je suis là » que le personnel (table presence_personnel).
-- - Le portier apparaît dans la liste « Personnes connectées » du personnel
--   (voyant seulement : la messagerie entre collègues reste au personnel).
-- - Les parents ne sont visibles QUE par l'administration (secrétariat,
--   direction, fondation) : nom, enfants, voyant, dernière connexion.
-- - Suivi des liens d'invitation : pour chaque lien, utilisé ou non, par
--   qui (Papa / Maman), quand, et si le parent est connecté maintenant.
create or replace function signaler_presence() returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(mon_role()::text, '') not in ('direction','fondation','secretariat','enseignant','parent','portier') then return; end if;
  if not double_verification_ok() then return; end if;
  insert into presence_personnel (user_id, ecole_id, vu_le) values (auth.uid(), mon_ecole_id(), now())
  on conflict (user_id) do update set ecole_id = excluded.ecole_id, vu_le = now();
end $$;
revoke all on function signaler_presence() from public, anon;
grant execute on function signaler_presence() to authenticated;

create or replace function personnel_connecte()
returns table (id uuid, nom text, role text, civilite text, en_ligne boolean, vu_le timestamptz, non_lus integer)
language sql stable security definer set search_path = public as $$
  select p.id,
         coalesce(nullif(btrim(p.nom_complet), ''), 'Sans nom'),
         p.role::text, p.civilite,
         coalesce(pp.vu_le > now() - interval '2 minutes', false),
         pp.vu_le,
         (select count(*)::int from messages_personnel m
           where m.destinataire_id = auth.uid() and m.expediteur_id = p.id and m.lu_at is null)
  from profiles p
  left join presence_personnel pp on pp.user_id = p.id
  where est_personnel() and double_verification_ok()
    and p.ecole_id = mon_ecole_id() and p.id <> auth.uid()
    and p.role::text in ('direction','fondation','secretariat','enseignant','portier')
  order by 5 desc, 2;
$$;
revoke all on function personnel_connecte() from public, anon;
grant execute on function personnel_connecte() to authenticated;

-- Parents de MON école (administration seulement)
create or replace function parents_connectes()
returns table (id uuid, nom text, civilite text, enfants text, en_ligne boolean, vu_le timestamptz, derniere_connexion timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, coalesce(nullif(btrim(p.nom_complet), ''), 'Parent'), p.civilite,
    (select string_agg(e.prenom || ' ' || e.nom || coalesce(' (' || c.nom || ')', ''), ', ' order by e.nom, e.prenom)
       from parents_eleves pe join eleves e on e.id = pe.eleve_id left join classes c on c.id = e.classe_id
      where pe.parent_profile_id = p.id),
    coalesce(pp.vu_le > now() - interval '2 minutes', false),
    pp.vu_le,
    greatest(pp.vu_le, u.last_sign_in_at)
  from profiles p
  join auth.users u on u.id = p.id
  left join presence_personnel pp on pp.user_id = p.id
  where est_perso_admin() and double_verification_ok()
    and p.ecole_id = mon_ecole_id() and p.role = 'parent'
  order by 5 desc, 7 desc nulls last, 2;
$$;
revoke all on function parents_connectes() from public, anon;
grant execute on function parents_connectes() to authenticated;

-- Suivi des liens d'invitation (administration seulement)
create or replace function suivi_invitations_parents()
returns table (id uuid, enfants text, eleve_ids uuid[], telephone text, cree_le timestamptz, expire_le timestamptz,
               parent1 text, utilise_le1 timestamptz, parent2 text, utilise_le2 timestamptz,
               en_ligne boolean, vu_le timestamptz)
language sql stable security definer set search_path = public as $$
  select i.id,
    (select string_agg(e.prenom || ' ' || e.nom || coalesce(' (' || c.nom || ')', ''), ', ' order by e.nom, e.prenom)
       from eleves e left join classes c on c.id = e.classe_id where e.id = any(i.eleve_ids)),
    i.eleve_ids, i.telephone, i.created_at, i.expire_at,
    (select coalesce(case p.civilite when 'M' then 'Papa' when 'F' then 'Maman' end || ' — ', '') || coalesce(p.nom_complet, '') from profiles p where p.id = i.utilise_par),
    i.utilise_at,
    (select coalesce(case p.civilite when 'M' then 'Papa' when 'F' then 'Maman' end || ' — ', '') || coalesce(p.nom_complet, '') from profiles p where p.id = i.utilise_par2),
    i.utilise_at2,
    coalesce((select bool_or(pp.vu_le > now() - interval '2 minutes') from presence_personnel pp where pp.user_id in (i.utilise_par, i.utilise_par2)), false),
    (select max(pp.vu_le) from presence_personnel pp where pp.user_id in (i.utilise_par, i.utilise_par2))
  from invitations_parents i
  where est_perso_admin() and double_verification_ok() and i.ecole_id = mon_ecole_id()
  order by coalesce(i.utilise_at2, i.utilise_at, i.created_at) desc;
$$;
revoke all on function suivi_invitations_parents() from public, anon;
grant execute on function suivi_invitations_parents() to authenticated;

-- =====================================================================
-- 134. PLATEFORMES DE L'ÉCOLE SUR LA CONSOLE PARENT (2026-12-01)
-- =====================================================================
-- Chaque école ajoute, depuis Paramètres, les liens de ses plateformes
-- (groupe WhatsApp des parents, Facebook, site…), affichés aux parents.
-- Liste JSON : [{ type, titre, url }] ; 12 liens au plus ; https seulement.
-- Lecture : règle existante « lecture ecole » ; écriture : direction / fondation.
alter table ecoles add column if not exists liens_plateformes jsonb not null default '[]'::jsonb;
alter table ecoles drop constraint if exists ecoles_liens_plateformes_ok;
alter table ecoles add constraint ecoles_liens_plateformes_ok check (
  jsonb_typeof(liens_plateformes) = 'array'
  and jsonb_array_length(liens_plateformes) <= 12
  and not jsonb_path_exists(liens_plateformes, '$[*] ? (!(@.url starts with "https://") || @.url.size() > 500)')
  and char_length(liens_plateformes::text) <= 8000
);

-- =====================================================================
-- 135. PHOTOS DE PROFIL (2026-12-01)
-- =====================================================================
-- Demande du fondateur : chaque utilisateur ajoute sa photo de profil,
-- « comme sur les réseaux sociaux ». Petite image JPEG carrée (256 px),
-- gardée dans la base (pas de lien public). Écriture : la personne
-- elle-même seulement (fonction ci-dessous). Lecture : soi-même ; le
-- personnel voit les photos du personnel et du portier ; les photos des
-- parents ne sont visibles que par l'administration (secrétariat,
-- direction, fondation), comme la liste des parents (section 133).
create table if not exists photos_profils (
  user_id uuid primary key references profiles(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  photo text not null check (photo like 'data:image/jpeg;base64,%' and char_length(photo) <= 70000),
  maj timestamptz not null default now()
);
alter table photos_profils enable row level security;
revoke all on photos_profils from anon, authenticated;   -- tout passe par les fonctions

create or replace function definir_photo_profil(p_photo text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare v_maj timestamptz := now();
begin
  if auth.uid() is null or mon_ecole_id() is null then raise exception 'Non connecté'; end if;
  if not double_verification_ok() then raise exception 'Double vérification requise'; end if;
  if p_photo is null or p_photo = '' then
    delete from photos_profils where user_id = auth.uid();
    return null;
  end if;
  if p_photo not like 'data:image/jpeg;base64,%' or char_length(p_photo) > 70000 then
    raise exception 'Photo trop lourde ou dans un format non accepté';
  end if;
  insert into photos_profils (user_id, ecole_id, photo, maj) values (auth.uid(), mon_ecole_id(), p_photo, v_maj)
  on conflict (user_id) do update set ecole_id = excluded.ecole_id, photo = excluded.photo, maj = excluded.maj;
  return v_maj;
end $$;
revoke all on function definir_photo_profil(text) from public, anon;
grant execute on function definir_photo_profil(text) to authenticated;

create or replace function photos_profils_de(p_ids uuid[])
returns table (user_id uuid, photo text, maj timestamptz)
language sql stable security definer set search_path = public as $$
  select ph.user_id, ph.photo, ph.maj
  from photos_profils ph join profiles p on p.id = ph.user_id
  where ph.user_id = any(p_ids[1:200]) and ph.ecole_id = mon_ecole_id() and double_verification_ok()
    and (ph.user_id = auth.uid()
         or (est_personnel() and (p.role::text <> 'parent' or est_perso_admin())))
$$;
revoke all on function photos_profils_de(uuid[]) from public, anon;
grant execute on function photos_profils_de(uuid[]) to authenticated;

-- Les listes « Personnes connectées » et « Parents » donnent la version de la photo
-- (l'image elle-même n'est chargée qu'une fois, puis gardée sur le téléphone)
drop function if exists personnel_connecte();
create function personnel_connecte()
returns table (id uuid, nom text, role text, civilite text, en_ligne boolean, vu_le timestamptz, non_lus integer, photo_maj timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id,
         coalesce(nullif(btrim(p.nom_complet), ''), 'Sans nom'),
         p.role::text, p.civilite,
         coalesce(pp.vu_le > now() - interval '2 minutes', false),
         pp.vu_le,
         (select count(*)::int from messages_personnel m
           where m.destinataire_id = auth.uid() and m.expediteur_id = p.id and m.lu_at is null),
         ph.maj
  from profiles p
  left join presence_personnel pp on pp.user_id = p.id
  left join photos_profils ph on ph.user_id = p.id
  where est_personnel() and double_verification_ok()
    and p.ecole_id = mon_ecole_id() and p.id <> auth.uid()
    and p.role::text in ('direction','fondation','secretariat','enseignant','portier')
  order by 5 desc, 2;
$$;
revoke all on function personnel_connecte() from public, anon;
grant execute on function personnel_connecte() to authenticated;

drop function if exists parents_connectes();
create function parents_connectes()
returns table (id uuid, nom text, civilite text, enfants text, en_ligne boolean, vu_le timestamptz, derniere_connexion timestamptz, photo_maj timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, coalesce(nullif(btrim(p.nom_complet), ''), 'Parent'), p.civilite,
    (select string_agg(e.prenom || ' ' || e.nom || coalesce(' (' || c.nom || ')', ''), ', ' order by e.nom, e.prenom)
       from parents_eleves pe join eleves e on e.id = pe.eleve_id left join classes c on c.id = e.classe_id
      where pe.parent_profile_id = p.id),
    coalesce(pp.vu_le > now() - interval '2 minutes', false),
    pp.vu_le,
    greatest(pp.vu_le, u.last_sign_in_at),
    ph.maj
  from profiles p
  join auth.users u on u.id = p.id
  left join presence_personnel pp on pp.user_id = p.id
  left join photos_profils ph on ph.user_id = p.id
  where est_perso_admin() and double_verification_ok()
    and p.ecole_id = mon_ecole_id() and p.role = 'parent'
  order by 5 desc, 7 desc nulls last, 2;
$$;
revoke all on function parents_connectes() from public, anon;
grant execute on function parents_connectes() to authenticated;

-- =====================================================================
-- 136. LA DIRECTION PEUT UTILISER L'INTERFACE PORTIER (2026-12-01)
-- =====================================================================
-- Demande du fondateur : le directeur / la directrice se connecte à toutes
-- les interfaces (principale, portier, console parent). Au portail, la
-- direction peut donc signaler l'arrivée d'un parent comme le portier.
-- (La console parent, elle, s'ouvre en APERÇU, en lecture seule — côté écran.)
drop policy if exists "creation notifications_portier" on notifications_portier;
create policy "creation notifications_portier" on notifications_portier for insert
  with check (est_portier() or coalesce(mon_role() = 'direction', false));

-- =====================================================================
-- 137. TÂCHES OBLIGATOIRES DU PERSONNEL ET BILAN DU SOIR (2026-12-01)
-- Demande du fondateur : le personnel inscrit (secrétariat, enseignants,
-- portier) doit utiliser l'application. Chaque soir, chacun reçoit la liste
-- des tâches non faites, avec les preuves tirées de l'application.
-- AUCUNE retenue d'argent : le Code du travail ivoirien (loi 2015-532,
-- art. 17.1) interdit les sanctions pécuniaires (choix du fondateur). La
-- direction voit un relevé et décide elle-même des suites légales.
-- - Tâches automatiques : vérifiées dans les données (pointage, appel,
--   cahier de textes, notes, ouverture de l'application, demandes en attente).
-- - Tâches ajoutées par la direction : la personne coche « Fait » ; la date
--   et l'heure du cochage sont la preuve. On ne coche que la période en cours.
-- - Périodes : jour, semaine, mois, trimestre (T1 sept.–déc., T2 janv.–mars,
--   T3 avr.–juil.). Une tâche de semaine / mois / trimestre est contrôlée le
--   dernier jour de classe de la période.
-- - Le bilan part à l'heure choisie (18h30 par défaut), les jours de classe
--   seulement, par la fonction Edge annoncer-horaires (job pg_cron existant).
-- - Désactivé par défaut : la direction l'active après avoir prévenu l'équipe.
-- =====================================================================
create table if not exists reglages_taches (
  ecole_id uuid primary key references ecoles(id) on delete cascade default mon_ecole_id(),
  actif boolean not null default false,
  heure_bilan time not null default '18:30',
  actif_depuis date,
  auto_desactivees text[] not null default '{}',
  updated_at timestamptz not null default now()
);
alter table reglages_taches enable row level security;
drop policy if exists "lecture reglages_taches" on reglages_taches;
create policy "lecture reglages_taches" on reglages_taches for select using (ecole_id = mon_ecole_id() and est_admin());
drop policy if exists "gestion reglages_taches" on reglages_taches;
create policy "gestion reglages_taches" on reglages_taches for all
  using (ecole_id = mon_ecole_id() and est_admin()) with check (ecole_id = mon_ecole_id() and est_admin());
drop policy if exists "double verification" on reglages_taches;
create policy "double verification" on reglages_taches as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

create table if not exists taches_personnel (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  libelle text not null check (char_length(btrim(libelle)) between 3 and 160),
  consigne text not null default '' check (char_length(consigne) <= 500),
  role_cible text not null check (role_cible in ('enseignant','secretariat','portier')),
  periode text not null check (periode in ('jour','semaine','mois','trimestre')),
  actif boolean not null default true,
  cree_par uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists taches_personnel_idx on taches_personnel(ecole_id, role_cible);
alter table taches_personnel enable row level security;
drop policy if exists "gestion taches_personnel" on taches_personnel;
create policy "gestion taches_personnel" on taches_personnel for all
  using (ecole_id = mon_ecole_id() and est_admin()) with check (ecole_id = mon_ecole_id() and est_admin());
drop policy if exists "double verification" on taches_personnel;
create policy "double verification" on taches_personnel as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

create table if not exists taches_cochees (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  tache_id uuid not null references taches_personnel(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  periode_debut date not null,
  coche_le timestamptz not null default now(),
  commentaire text not null default '' check (char_length(commentaire) <= 300),
  unique (tache_id, user_id, periode_debut)
);
alter table taches_cochees enable row level security;
drop policy if exists "lecture taches_cochees" on taches_cochees;
create policy "lecture taches_cochees" on taches_cochees for select
  using (user_id = auth.uid() or (ecole_id = mon_ecole_id() and est_admin()));
-- Aucune policy d'écriture : cocher / décocher passe par cocher_tache() / decocher_tache().

create table if not exists bilans_taches (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  nom text not null default '',
  role text not null default '',
  date date not null,
  total int not null default 0,
  faites int not null default 0,
  manquees jsonb not null default '[]',
  created_at timestamptz not null default now(),
  unique (user_id, date)
);
create index if not exists bilans_taches_idx on bilans_taches(ecole_id, date);
alter table bilans_taches enable row level security;
drop policy if exists "lecture bilans_taches" on bilans_taches;
create policy "lecture bilans_taches" on bilans_taches for select
  using (user_id = auth.uid() or (ecole_id = mon_ecole_id() and est_admin()));
-- Aucune policy d'écriture : seul generer_bilans_taches() (service_role) écrit.

-- ---------- Calendrier : jour de classe, début / fin de période, échéance ----------
create or replace function tache_jour_classe(p_ecole uuid, p_date date) returns boolean
language sql stable security definer set search_path = public as $$
  select extract(isodow from p_date)::int = any(coalesce((select h.jours_cours from horaires_annonces h where h.ecole_id = p_ecole), '{1,2,3,4,5}'))
    and not exists (select 1 from horaires_annonces h where h.ecole_id = p_ecole and h.suspendu_jusquau >= p_date)
    and not exists (select 1 from evenements_agenda a where a.ecole_id = p_ecole and a.type = 'vacances'
                    and (a.classe_ids is null or cardinality(a.classe_ids) = 0) and p_date between a.date_debut and a.date_fin)
$$;
create or replace function tache_periode_debut(p_periode text, d date) returns date
language sql immutable as $$
  select case p_periode
    when 'semaine' then date_trunc('week', d)::date
    when 'mois' then date_trunc('month', d)::date
    when 'trimestre' then case when extract(month from d) >= 9 then make_date(extract(year from d)::int, 9, 1)
                               when extract(month from d) <= 3 then make_date(extract(year from d)::int, 1, 1)
                               else make_date(extract(year from d)::int, 4, 1) end
    else d end
$$;
create or replace function tache_periode_fin(p_periode text, d date) returns date
language sql immutable as $$
  select case p_periode
    when 'semaine' then date_trunc('week', d)::date + 6
    when 'mois' then (date_trunc('month', d) + interval '1 month - 1 day')::date
    when 'trimestre' then case when extract(month from d) >= 9 then make_date(extract(year from d)::int, 12, 31)
                               when extract(month from d) <= 3 then make_date(extract(year from d)::int, 3, 31)
                               else make_date(extract(year from d)::int, 7, 31) end
    else d end
$$;
-- Vrai si p_date est le jour où l'on contrôle une tâche de cette période :
-- un jour de classe, et le dernier jour de classe de la période.
create or replace function tache_echeance(p_ecole uuid, p_periode text, d date) returns boolean
language sql stable security definer set search_path = public as $$
  select tache_jour_classe(p_ecole, d) and (p_periode = 'jour' or (d <= tache_periode_fin(p_periode, d) and not exists (
    select 1 from generate_series(d + 1, tache_periode_fin(p_periode, d), interval '1 day') g where tache_jour_classe(p_ecole, g::date))))
$$;
revoke all on function tache_jour_classe(uuid, date) from public, anon;
revoke all on function tache_echeance(uuid, text, date) from public, anon;

-- ---------- Évaluation des tâches d'une personne, pour un jour ----------
-- Renvoie un tableau d'objets : code, tache_id, periode, type (auto | coche),
-- libelle, consigne, faite, excuse, echeance, fin, preuve.
create or replace function taches_evaluer(p_user uuid, p_date date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  p profiles%rowtype; t enseignants%rowtype; v_ecole uuid; desact text[]; r jsonb := '[]'::jsonb;
  jour int := extract(isodow from p_date)::int; jc boolean; absent boolean := false;
  cl text[]; faits text[]; manque text[]; n int; x record; c record; v_vu timestamptz; dem text[];
begin
  select * into p from profiles where id = p_user;
  if not found or p.ecole_id is null or coalesce(p.role::text, '') not in ('enseignant','secretariat','portier') then return r; end if;
  v_ecole := p.ecole_id;
  desact := coalesce((select auto_desactivees from reglages_taches where ecole_id = v_ecole), '{}');
  jc := tache_jour_classe(v_ecole, p_date);
  select vu_le into v_vu from presence_personnel where user_id = p_user;

  if p.role::text = 'enseignant' and p.enseignant_id is not null then
    select * into t from enseignants where id = p.enseignant_id;
    absent := exists (select 1 from presences_enseignants where ecole_id = v_ecole and enseignant_id = t.id and date = p_date and statut = 'Absent');
    -- Classes du jour : celles de ses créneaux du jour (s'il en a déclaré), sinon toutes ses classes ; avec des élèves actifs
    cl := array(select k from unnest(coalesce(t.classes_assignees, '{}')) k
      where exists (select 1 from eleves e where e.classe_id = k and e.statut = 'Actif')
        and (jsonb_typeof(t.creneaux) is distinct from 'array' or jsonb_array_length(t.creneaux) = 0
             or exists (select 1 from jsonb_array_elements(t.creneaux) cr where cr->>'classe' = k and (cr->>'jour')::int = jour)));

    if not ('ens_pointage' = any(desact)) then
      select heure_arrivee, statut into x from presences_enseignants
        where ecole_id = v_ecole and enseignant_id = t.id and date = p_date and statut in ('Présent','Retard') order by heure_arrivee nulls last limit 1;
      r := r || jsonb_build_object('code','ens_pointage','periode','jour','type','auto','libelle','Pointer mon arrivée à l’école',
        'faite', found, 'excuse', absent, 'echeance', jc, 'fin', p_date,
        'preuve', case when found then 'Arrivée enregistrée' || coalesce(' à ' || to_char(x.heure_arrivee, 'HH24"h"MI'), '') || case when x.statut = 'Retard' then ' (en retard)' else '' end
                       when absent then 'Absence enregistrée ce jour' else 'Aucun pointage d’arrivée enregistré ce jour' end);
    end if;

    if not ('ens_appel' = any(desact)) and cardinality(cl) > 0 then
      faits := array(select k.nom from classes k where k.id = any(cl)
        and exists (select 1 from presences_eleves pe where pe.ecole_id = v_ecole and pe.date = p_date and pe.classe_id = k.id) order by k.nom);
      manque := array(select k.nom from classes k where k.id = any(cl)
        and not exists (select 1 from presences_eleves pe where pe.ecole_id = v_ecole and pe.date = p_date and pe.classe_id = k.id) order by k.nom);
      r := r || jsonb_build_object('code','ens_appel','periode','jour','type','auto','libelle','Faire l’appel dans chacune de mes classes',
        'faite', cardinality(manque) = 0, 'excuse', absent, 'echeance', jc, 'fin', p_date,
        'preuve', concat_ws(' · ', case when cardinality(faits) > 0 then 'Appel enregistré : ' || array_to_string(faits, ', ') end,
                                   case when cardinality(manque) > 0 then 'Appel non fait : ' || array_to_string(manque, ', ') end));
    end if;

    if not ('ens_cahier' = any(desact)) and cardinality(coalesce(t.classes_assignees, '{}')) > 0 then
      select count(*) into n from devoirs where ecole_id = v_ecole and auteur_id = p_user and created_at::date = p_date;
      r := r || jsonb_build_object('code','ens_cahier','periode','jour','type','auto','libelle','Remplir le cahier de textes',
        'faite', n > 0, 'excuse', absent, 'echeance', jc, 'fin', p_date,
        'preuve', case when n > 0 then n || ' travail(s) noté(s) dans le cahier de textes ce jour' else 'Rien noté dans le cahier de textes ce jour' end);
    end if;

    if not ('ens_notes' = any(desact)) then
      cl := array(select k.id from classes k where k.id = any(coalesce(t.classes_assignees, '{}')) and coalesce(k.cycle, '') not in ('Garderie','Maternelle')
        and exists (select 1 from eleves e where e.classe_id = k.id and e.statut = 'Actif'));
      if cardinality(cl) > 0 then
        manque := array(select k.nom from classes k where k.id = any(cl) and not exists (
          select 1 from notes nt join eleves e on e.id = nt.eleve_id where nt.ecole_id = v_ecole and e.classe_id = k.id and nt.saisi_par = p_user
            and nt.saisi_le::date between tache_periode_debut('mois', p_date) and p_date) order by k.nom);
        r := r || jsonb_build_object('code','ens_notes','periode','mois','type','auto','libelle','Saisir des notes dans chacune de mes classes',
          'faite', cardinality(manque) = 0, 'excuse', false, 'echeance', tache_echeance(v_ecole, 'mois', p_date), 'fin', tache_periode_fin('mois', p_date),
          'preuve', case when cardinality(manque) = 0 then 'Notes saisies ce mois-ci dans toutes vos classes' else 'Aucune note saisie ce mois-ci en : ' || array_to_string(manque, ', ') end);
      end if;
    end if;
  end if;

  if p.role::text in ('secretariat','portier') and not ((case when p.role::text = 'portier' then 'por_connexion' else 'sec_connexion' end) = any(desact)) then
    r := r || jsonb_build_object('code', case when p.role::text = 'portier' then 'por_connexion' else 'sec_connexion' end, 'periode','jour','type','auto',
      'libelle', case when p.role::text = 'portier' then 'Ouvrir l’interface Portier (être en service)' else 'Ouvrir l’application EcoMaZ' end,
      'faite', v_vu is not null and v_vu::date = p_date, 'excuse', false, 'echeance', jc, 'fin', p_date,
      'preuve', case when v_vu is not null and v_vu::date = p_date then 'Application ouverte ce jour (dernière activité à ' || to_char(v_vu, 'HH24"h"MI') || ')'
                     else 'Application pas ouverte ce jour' end);
  end if;

  if p.role::text = 'secretariat' and not ('sec_demandes' = any(desact)) then
    dem := array(select coalesce(nullif(d.nom, ''), 'sans nom') from demandes_acces d
      where d.ecole_id = v_ecole and d.statut = 'en_attente' and d.created_at < p_date::timestamptz order by d.created_at limit 6);
    r := r || jsonb_build_object('code','sec_demandes','periode','jour','type','auto','libelle','Traiter les demandes d’accès en attente (parents, portier)',
      'faite', cardinality(dem) = 0, 'excuse', false, 'echeance', jc, 'fin', p_date,
      'preuve', case when cardinality(dem) = 0 then 'Aucune demande d’accès en attente depuis la veille'
                     else cardinality(dem) || ' demande(s) en attente depuis plus d’un jour : ' || array_to_string(dem, ', ') end);
  end if;

  -- Tâches ajoutées par la direction (cochées « Fait »)
  for x in select * from taches_personnel where ecole_id = v_ecole and actif and role_cible = p.role::text
           order by array_position(array['jour','semaine','mois','trimestre'], periode), created_at loop
    select coche_le, commentaire into c from taches_cochees
      where tache_id = x.id and user_id = p_user and periode_debut = tache_periode_debut(x.periode, p_date);
    r := r || jsonb_build_object('code','perso','tache_id', x.id,'periode', x.periode,'type','coche','libelle', x.libelle,'consigne', x.consigne,
      'faite', found, 'excuse', x.periode = 'jour' and absent, 'echeance', tache_echeance(v_ecole, x.periode, p_date), 'fin', tache_periode_fin(x.periode, p_date),
      'preuve', case when found then 'Cochée « Fait » le ' || to_char(c.coche_le, 'DD/MM à HH24"h"MI') || case when c.commentaire <> '' then ' — ' || c.commentaire else '' end
                     else 'Pas cochée « Fait »' end);
  end loop;
  return r;
end $$;
revoke all on function taches_evaluer(uuid, date) from public, anon, authenticated;

-- ---------- Pour la personne connectée ----------
create or replace function mes_taches() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_ecole uuid := mon_ecole_id(); reg reglages_taches%rowtype;
begin
  if auth.uid() is null or not double_verification_ok() then raise exception 'Accès refusé'; end if;
  select * into reg from reglages_taches where ecole_id = v_ecole;
  return jsonb_build_object('actif', coalesce(reg.actif, false), 'heure_bilan', to_char(coalesce(reg.heure_bilan, '18:30'::time), 'HH24"h"MI'),
    'jour_classe', tache_jour_classe(v_ecole, current_date), 'date', current_date,
    'taches', case when coalesce(reg.actif, false) then taches_evaluer(auth.uid(), current_date) else '[]'::jsonb end);
end $$;
revoke all on function mes_taches() from public, anon;
grant execute on function mes_taches() to authenticated;

create or replace function cocher_tache(p_tache uuid, p_commentaire text default '') returns void
language plpgsql security definer set search_path = public as $$
declare x taches_personnel%rowtype;
begin
  if auth.uid() is null or not double_verification_ok() then raise exception 'Accès refusé'; end if;
  select * into x from taches_personnel where id = p_tache;
  if not found or x.ecole_id is distinct from mon_ecole_id() or not x.actif or x.role_cible is distinct from mon_role()::text then raise exception 'Tâche introuvable'; end if;
  insert into taches_cochees (ecole_id, tache_id, user_id, periode_debut, commentaire)
  values (x.ecole_id, x.id, auth.uid(), tache_periode_debut(x.periode, current_date), left(btrim(coalesce(p_commentaire, '')), 300))
  on conflict (tache_id, user_id, periode_debut) do nothing;
end $$;
revoke all on function cocher_tache(uuid, text) from public, anon;
grant execute on function cocher_tache(uuid, text) to authenticated;

create or replace function decocher_tache(p_tache uuid) returns void
language plpgsql security definer set search_path = public as $$
declare x taches_personnel%rowtype;
begin
  if auth.uid() is null or not double_verification_ok() then raise exception 'Accès refusé'; end if;
  select * into x from taches_personnel where id = p_tache and ecole_id = mon_ecole_id();
  if not found then raise exception 'Tâche introuvable'; end if;
  -- Le bilan du soir déjà fait ne change plus : on ne décoche pas après lui
  if exists (select 1 from bilans_taches where user_id = auth.uid() and date = current_date) then raise exception 'Le bilan de ce soir est déjà fait'; end if;
  delete from taches_cochees where tache_id = x.id and user_id = auth.uid() and periode_debut = tache_periode_debut(x.periode, current_date);
end $$;
revoke all on function decocher_tache(uuid) from public, anon;
grant execute on function decocher_tache(uuid) to authenticated;

-- ---------- Pour la direction : l'état de l'équipe aujourd'hui ----------
create or replace function etat_taches_equipe() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_ecole uuid := mon_ecole_id();
begin
  if not coalesce(est_admin(), false) or not double_verification_ok() then raise exception 'Accès refusé'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', pr.id, 'nom', coalesce(nullif(pr.nom_appel, ''), pr.nom_complet, ''), 'role', pr.role::text,
      'taches', taches_evaluer(pr.id, current_date)) order by pr.role::text, coalesce(nullif(pr.nom_appel, ''), pr.nom_complet, ''))
    from profiles pr where pr.ecole_id = v_ecole and pr.role::text in ('enseignant','secretariat','portier')
      and (pr.role::text <> 'enseignant' or exists (select 1 from enseignants e where e.id = pr.enseignant_id and e.statut = 'Actif'))), '[]'::jsonb);
end $$;
revoke all on function etat_taches_equipe() from public, anon;
grant execute on function etat_taches_equipe() to authenticated;

-- ---------- Le bilan du soir (appelé par la fonction Edge, clé service_role) ----------
-- Une ligne par personne et par jour (contrainte unique) : relancer ne refait rien.
-- Renvoie seulement les bilans créés à cet appel, pour les notifications.
create or replace function generer_bilans_taches(p_ecole uuid, p_date date)
returns table (user_id uuid, nom text, role text, total int, faites int, manquees jsonb)
language plpgsql security definer set search_path = public as $$
declare pr record; ev jsonb; dues jsonb; v_total int; v_faites int; v_manq jsonb;
begin
  if not exists (select 1 from reglages_taches g where g.ecole_id = p_ecole and g.actif and (g.actif_depuis is null or g.actif_depuis <= p_date)) then return; end if;
  if not tache_jour_classe(p_ecole, p_date) then return; end if;
  for pr in select x.id, coalesce(nullif(x.nom_appel, ''), x.nom_complet, '') as n, x.role::text as r from profiles x
            where x.ecole_id = p_ecole and x.role::text in ('enseignant','secretariat','portier')
              and (x.role::text <> 'enseignant' or exists (select 1 from enseignants e where e.id = x.enseignant_id and e.statut = 'Actif')) loop
    ev := taches_evaluer(pr.id, p_date);
    select coalesce(jsonb_agg(e), '[]'::jsonb) into dues from jsonb_array_elements(ev) e
      where (e->>'echeance')::boolean and not coalesce((e->>'excuse')::boolean, false);
    v_total := jsonb_array_length(dues);
    select count(*) filter (where (e->>'faite')::boolean),
           coalesce(jsonb_agg(jsonb_build_object('libelle', e->>'libelle', 'periode', e->>'periode', 'preuve', e->>'preuve')) filter (where not (e->>'faite')::boolean), '[]'::jsonb)
      into v_faites, v_manq from jsonb_array_elements(dues) e;
    insert into bilans_taches (ecole_id, user_id, nom, role, date, total, faites, manquees)
    values (p_ecole, pr.id, pr.n, pr.r, p_date, v_total, coalesce(v_faites, 0), v_manq)
    on conflict on constraint bilans_taches_user_id_date_key do nothing;
    if found then
      user_id := pr.id; nom := pr.n; role := pr.r; total := v_total; faites := coalesce(v_faites, 0); manquees := v_manq;
      return next;
    end if;
  end loop;
end $$;
revoke all on function generer_bilans_taches(uuid, date) from public, anon, authenticated;
grant execute on function generer_bilans_taches(uuid, date) to service_role;

-- =====================================================================
-- 138. UN ÉLÈVE N'EST RELIÉ QU'À UN VRAI COMPTE PARENT (2026-12-01)
-- Demande du fondateur : « veille à ce qu'un enfant ne soit pas affecté à
-- quelqu'un qui n'en est pas parent ». Le serveur refuse désormais :
-- - de relier un élève à un compte qui n'est pas un compte PARENT
--   (direction, fondation, secrétariat, enseignant, portier) ;
-- - de relier un élève à un parent d'une autre école ;
-- - de transformer en compte du personnel un compte parent encore relié à
--   des enfants (il faut d'abord retirer les liens).
-- Vérifié avant : aucun lien existant vers un compte non parent.
-- (L'aperçu « Console des parents » de la direction n'a jamais créé de lien :
--  c'était l'affichage du nom de la direction, corrigé dans l'application.)
-- =====================================================================
create or replace function verifier_lien_parent_eleve() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role text; v_ecole_parent uuid; v_ecole_eleve uuid;
begin
  select role::text, ecole_id into v_role, v_ecole_parent from profiles where id = new.parent_profile_id;
  select ecole_id into v_ecole_eleve from eleves where id = new.eleve_id;
  if coalesce(v_role, '') <> 'parent' then
    raise exception 'Ce compte n''est pas un compte parent : impossible de lui relier un élève.';
  end if;
  if v_ecole_parent is distinct from v_ecole_eleve or new.ecole_id is distinct from v_ecole_eleve then
    raise exception 'Le parent et l''élève ne sont pas dans la même école.';
  end if;
  return new;
end $$;
drop trigger if exists lien_parent_eleve_verifie on parents_eleves;
create trigger lien_parent_eleve_verifie before insert or update on parents_eleves
  for each row execute function verifier_lien_parent_eleve();

create or replace function verifier_role_parent_avec_enfants() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.role::text = 'parent' and new.role::text is distinct from 'parent'
     and exists (select 1 from parents_eleves where parent_profile_id = new.id) then
    raise exception 'Ce compte parent est relié à des enfants : retirez d''abord ces liens avant d''en faire un compte du personnel.';
  end if;
  return new;
end $$;
drop trigger if exists role_parent_avec_enfants on profiles;
create trigger role_parent_avec_enfants before update of role on profiles
  for each row execute function verifier_role_parent_avec_enfants();

-- =====================================================================
-- 139. PERSONNES CONNECTÉES SUR LA CONSOLE DES PARENTS (2026-12-01)
-- Choix du fondateur (les 3 options proposées) : un parent voit
-- - l'école connectée : direction, secrétariat et les enseignants de SES
--   enfants (nom, fonction, photo, voyant vert, dernière connexion) ;
-- - le nombre de parents connectés ;
-- - les noms et photos des parents connectés.
-- Pour les familles : on ne montre d'un parent que son nom d'appel
-- (« Papa KOUASSI ») et sa photo — jamais ses enfants, son téléphone ni
-- son email ; seulement les parents connectés à cet instant, de la même école.
-- =====================================================================
create or replace function connectes_pour_parent() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_ecole uuid := mon_ecole_id(); v_classes text[];
begin
  if not coalesce(est_parent(), false) or not double_verification_ok() then raise exception 'Accès refusé'; end if;
  v_classes := array(select e.classe_id from parents_eleves pe join eleves e on e.id = pe.eleve_id
                     where pe.parent_profile_id = auth.uid() and e.classe_id is not null);
  return jsonb_build_object(
    'ecole', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nom', s.nom, 'role', s.role, 'libelle', s.libelle,
        'en_ligne', s.en_ligne, 'vu_le', s.vu_le, 'photo_maj', s.photo_maj) order by s.ordre, s.en_ligne desc, s.nom)
      from (
        select p.id, coalesce(nullif(btrim(p.nom_appel), ''), nullif(btrim(p.nom_complet), ''), 'Sans nom') as nom, p.role::text as role,
          case p.role::text when 'direction' then 'Direction' when 'secretariat' then 'Secrétariat'
            else 'Enseignant(e) — ' || coalesce((select string_agg(c.nom, ', ' order by c.nom) from classes c
                   where c.id = any(t.classes_assignees) and c.id = any(v_classes)), '') end as libelle,
          case p.role::text when 'direction' then 1 when 'secretariat' then 2 else 3 end as ordre,
          coalesce(pp.vu_le > now() - interval '2 minutes', false) as en_ligne, pp.vu_le, ph.maj as photo_maj
        from profiles p
        left join enseignants t on t.id = p.enseignant_id
        left join presence_personnel pp on pp.user_id = p.id
        left join photos_profils ph on ph.user_id = p.id
        where p.ecole_id = v_ecole
          and (p.role::text in ('direction','secretariat')
               or (p.role::text = 'enseignant' and t.statut = 'Actif' and t.classes_assignees && v_classes))
      ) s), '[]'::jsonb),
    'nb_parents', (select count(*) from profiles p join presence_personnel pp on pp.user_id = p.id
                   where p.ecole_id = v_ecole and p.role::text = 'parent' and pp.vu_le > now() - interval '2 minutes'),
    'parents', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nom', x.nom, 'moi', x.moi, 'photo_maj', x.photo_maj) order by x.moi desc, x.nom)
      from (
        select p.id, p.id = auth.uid() as moi, ph.maj as photo_maj,
          concat_ws(' ', case p.civilite when 'M' then 'Papa' when 'F' then 'Maman' end,
            coalesce(nullif(btrim(p.nom_appel), ''), upper(split_part(btrim(coalesce(p.nom_complet, '')), ' ', 1)), 'Parent')) as nom
        from profiles p join presence_personnel pp on pp.user_id = p.id
        left join photos_profils ph on ph.user_id = p.id
        where p.ecole_id = v_ecole and p.role::text = 'parent' and pp.vu_le > now() - interval '2 minutes'
        order by p.id = auth.uid() desc, pp.vu_le desc limit 60
      ) x), '[]'::jsonb));
end $$;
revoke all on function connectes_pour_parent() from public, anon;
grant execute on function connectes_pour_parent() to authenticated;

-- Photos visibles par un parent : le personnel de son école, et les parents connectés en ce moment
create or replace function photos_profils_de(p_ids uuid[])
returns table (user_id uuid, photo text, maj timestamptz)
language sql stable security definer set search_path = public as $$
  select ph.user_id, ph.photo, ph.maj
  from photos_profils ph join profiles p on p.id = ph.user_id
  where ph.user_id = any(p_ids[1:200]) and ph.ecole_id = mon_ecole_id() and double_verification_ok()
    and (ph.user_id = auth.uid()
         or (est_personnel() and (p.role::text <> 'parent' or est_perso_admin()))
         or (coalesce(est_parent(), false) and (p.role::text in ('direction','secretariat','enseignant')
             or (p.role::text = 'parent' and exists (select 1 from presence_personnel pp where pp.user_id = p.id and pp.vu_le > now() - interval '10 minutes')))))
$$;
revoke all on function photos_profils_de(uuid[]) from public, anon;
grant execute on function photos_profils_de(uuid[]) to authenticated;

-- =====================================================================
-- 140. CONSOLE DÉVELOPPEUR « TOUR DE CONTRÔLE » (2026-12-01)
-- Demande du fondateur : ConsoDevEcoMaZ pilote tout EcoMaZ (création des
-- écoles, veille technique, abonnements, réglages à distance).
-- Principe gardé : la console ne lit AUCUNE donnée personnelle d'élève, de
-- note ou de comptabilité ; seulement des comptes (chiffres), l'état
-- technique et les réglages. Tout est réservé au rôle « developpeur » et
-- chaque réglage modifié est inscrit au journal d'audit de la console.
-- =====================================================================

-- ---------- Abonnements (installation 200 000 F, maintenance 50 000 F / an) ----------
create table if not exists abonnements_ecoles (
  ecole_id uuid primary key references ecoles(id) on delete cascade,
  date_installation date,
  montant_installation integer not null default 200000 check (montant_installation >= 0),
  maintenance_annuelle integer not null default 50000 check (maintenance_annuelle >= 0),
  echeance_maintenance date,
  note text not null default '' check (char_length(note) <= 500),
  updated_at timestamptz not null default now()
);
alter table abonnements_ecoles enable row level security;
drop policy if exists "abonnements developpeur" on abonnements_ecoles;
create policy "abonnements developpeur" on abonnements_ecoles for all using (est_developpeur()) with check (est_developpeur());

create table if not exists paiements_abonnement (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  objet text not null check (objet in ('installation','maintenance','autre')),
  montant integer not null check (montant > 0),
  date_paiement date not null default current_date,
  mode text not null default '' check (char_length(mode) <= 40),
  note text not null default '' check (char_length(note) <= 300),
  nouvelle_echeance date,
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists paiements_abonnement_idx on paiements_abonnement(ecole_id, date_paiement desc);
alter table paiements_abonnement enable row level security;
drop policy if exists "paiements abonnement developpeur" on paiements_abonnement;
create policy "paiements abonnement developpeur" on paiements_abonnement for all using (est_developpeur()) with check (est_developpeur());

-- ---------- Messages de la console à la direction d'une école ----------
create table if not exists messages_console (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade,
  titre text not null check (char_length(btrim(titre)) between 3 and 120),
  texte text not null check (char_length(btrim(texte)) between 3 and 1500),
  created_at timestamptz not null default now(),
  lu_le timestamptz,
  lu_par uuid references auth.users(id) on delete set null
);
create index if not exists messages_console_idx on messages_console(ecole_id, created_at desc);
alter table messages_console enable row level security;
drop policy if exists "messages console developpeur" on messages_console;
create policy "messages console developpeur" on messages_console for all using (est_developpeur()) with check (est_developpeur());
drop policy if exists "messages console lecture direction" on messages_console;
create policy "messages console lecture direction" on messages_console for select using (ecole_id = mon_ecole_id() and coalesce(est_admin(), false));

create or replace function marquer_message_console_lu(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(est_admin(), false) then raise exception 'Accès refusé'; end if;
  update messages_console set lu_le = now(), lu_par = auth.uid() where id = p_id and ecole_id = mon_ecole_id() and lu_le is null;
end $$;
revoke all on function marquer_message_console_lu(uuid) from public, anon;
grant execute on function marquer_message_console_lu(uuid) to authenticated;

-- ---------- Tour de contrôle : tout, en direct, pour chaque école (des chiffres seulement) ----------
create or replace function tour_controle() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au rôle développeur'; end if;
  return coalesce((select jsonb_agg(x order by x->>'nom') from (
    select jsonb_build_object(
      'id', e.id, 'nom', e.nom_ecole, 'actif', e.actif is not false, 'demo', coalesce(e.est_demo, false),
      'eleves', (select count(*) from eleves el where el.ecole_id = e.id and el.statut = 'Actif'),
      'eleves_relies', (select count(distinct pe.eleve_id) from parents_eleves pe join eleves el on el.id = pe.eleve_id where pe.ecole_id = e.id and el.statut = 'Actif'),
      'comptes_parents', (select count(*) from profiles p where p.ecole_id = e.id and p.role::text = 'parent'),
      'parents_en_ligne', (select count(*) from profiles p join presence_personnel pp on pp.user_id = p.id where p.ecole_id = e.id and p.role::text = 'parent' and pp.vu_le > now() - interval '2 minutes'),
      'parents_aujourdhui', (select count(*) from profiles p join presence_personnel pp on pp.user_id = p.id where p.ecole_id = e.id and p.role::text = 'parent' and pp.vu_le::date = current_date),
      'personnel_en_ligne', (select count(*) from profiles p join presence_personnel pp on pp.user_id = p.id where p.ecole_id = e.id and p.role::text in ('direction','fondation','secretariat','enseignant','portier') and pp.vu_le > now() - interval '2 minutes'),
      'personnel_aujourdhui', (select count(*) from profiles p join presence_personnel pp on pp.user_id = p.id where p.ecole_id = e.id and p.role::text in ('direction','fondation','secretariat','enseignant','portier') and pp.vu_le::date = current_date),
      'comptes_personnel', (select count(*) from profiles p where p.ecole_id = e.id and p.role::text in ('direction','fondation','secretariat','enseignant','portier')),
      'classes', (select count(*) from classes c where c.ecole_id = e.id and exists (select 1 from eleves el where el.classe_id = c.id and el.statut = 'Actif')),
      'classes_appel', (select count(distinct pr.classe_id) from presences_eleves pr where pr.ecole_id = e.id and pr.date = current_date),
      'pointages', (select count(*) from presences_enseignants pe2 where pe2.ecole_id = e.id and pe2.date = current_date and pe2.statut in ('Présent','Retard')),
      'refus_pointage', (select count(*) from alertes_pointage a where a.ecole_id = e.id and a.date = current_date),
      'paiements', (select count(*) from paiements_scolarite ps where ps.ecole_id = e.id and ps.date = current_date),
      'demandes_attente', (select count(*) from demandes_acces d where d.ecole_id = e.id and d.statut = 'en_attente'),
      'demandes_anciennes', (select count(*) from demandes_acces d where d.ecole_id = e.id and d.statut = 'en_attente' and d.created_at < now() - interval '2 days'),
      'erreurs_24h', (select count(*) from erreurs_client ec where ec.ecole_id = e.id and ec.created_at > now() - interval '24 hours'),
      'derniere_connexion', (select max(pp.vu_le) from profiles p join presence_personnel pp on pp.user_id = p.id where p.ecole_id = e.id),
      'zone_gps', e.geofence_latitude is not null and e.geofence_longitude is not null,
      'taches_actif', coalesce((select r.actif from reglages_taches r where r.ecole_id = e.id), false),
      'jour_classe', tache_jour_classe(e.id, current_date),
      'echeance', (select a.echeance_maintenance from abonnements_ecoles a where a.ecole_id = e.id),
      'installation_payee', exists (select 1 from paiements_abonnement pa where pa.ecole_id = e.id and pa.objet = 'installation'),
      'messages_non_lus', (select count(*) from messages_console m where m.ecole_id = e.id and m.lu_le is null)
    ) as x from ecoles e) s), '[]'::jsonb);
end $$;
revoke all on function tour_controle() from public, anon;
grant execute on function tour_controle() to authenticated;

-- ---------- Veille technique : le robot, les tâches planifiées, les refus, les erreurs ----------
create or replace function veille_technique() returns jsonb
language plpgsql stable security definer set search_path = public, extensions as $$
declare v jsonb := '{}'::jsonb;
begin
  if not est_developpeur() then raise exception 'Réservé au rôle développeur'; end if;
  -- Le robot (fonction annoncer-horaires appelée chaque minute) : réponses gardées quelques heures par pg_net
  begin
    v := v || jsonb_build_object('robot', (select jsonb_build_object(
      'derniere', max(r.created),
      'appels_1h', count(*) filter (where r.created > now() - interval '1 hour'),
      'ok_1h', count(*) filter (where r.created > now() - interval '1 hour' and r.status_code = 200 and coalesce(r.content, '') like '%"ok":true%'),
      'echecs', coalesce((select jsonb_agg(jsonb_build_object('quand', z.created, 'statut', z.status_code, 'detail', left(coalesce(z.error_msg, z.content, ''), 220)) order by z.created desc)
        from (select * from net._http_response r2 where r2.created > now() - interval '6 hours'
              and (r2.status_code is distinct from 200 or coalesce(r2.content, '') not like '%"ok":true%' or coalesce(r2.content, '') like '%"erreurs":["%')
              order by r2.created desc limit 12) z), '[]'::jsonb),
      'envois_6h', coalesce((select sum(nullif(substring(r3.content from '"nbEnvoyees":(\d+)'), '')::int) from net._http_response r3 where r3.created > now() - interval '6 hours'), 0)
    ) from net._http_response r));
  exception when others then v := v || jsonb_build_object('robot', jsonb_build_object('indisponible', sqlerrm));
  end;
  -- Les tâches planifiées (pg_cron) et leurs échecs sur 24 h
  begin
    v := v || jsonb_build_object('cron', coalesce((select jsonb_agg(jsonb_build_object('nom', j.jobname, 'planning', j.schedule, 'actif', j.active,
        'derniere', (select max(d.start_time) from cron.job_run_details d where d.jobid = j.jobid),
        'echecs_24h', (select count(*) from cron.job_run_details d where d.jobid = j.jobid and d.status = 'failed' and d.start_time > now() - interval '24 hours'),
        'dernier_echec', (select left(d.return_message, 200) from cron.job_run_details d where d.jobid = j.jobid and d.status = 'failed' order by d.start_time desc limit 1)))
      from cron.job j), '[]'::jsonb));
  exception when others then v := v || jsonb_build_object('cron', '[]'::jsonb);
  end;
  -- Refus de pointage (7 jours) par école et par cause
  v := v || jsonb_build_object('refus_pointage', coalesce((select jsonb_agg(jsonb_build_object('ecole', s.nom, 'ecole_id', s.ecole_id, 'localisation', s.loc, 'hors_zone', s.hors, 'imprecis', s.impr, 'autres', s.autres, 'total', s.total) order by s.total desc)
    from (select a.ecole_id, e.nom_ecole as nom,
      count(*) filter (where a.raison like 'Localisation%') as loc, count(*) filter (where a.raison like 'Hors%') as hors,
      count(*) filter (where a.raison like 'Position%') as impr,
      count(*) filter (where a.raison not like 'Localisation%' and a.raison not like 'Hors%' and a.raison not like 'Position%') as autres, count(*) as total
      from alertes_pointage a join ecoles e on e.id = a.ecole_id where a.date > current_date - 7 group by 1, 2) s), '[]'::jsonb));
  -- Erreurs des utilisateurs, téléphones abonnés aux notifications, bilans du soir
  v := v || jsonb_build_object(
    'erreurs_24h', (select count(*) from erreurs_client where created_at > now() - interval '24 hours'),
    'erreurs_7j', (select count(*) from erreurs_client where created_at > now() - interval '7 days'),
    'telephones_notifies', (select count(*) from push_abonnements),
    'bilans_taches_hier', (select count(*) from bilans_taches where date = current_date - 1),
    'bilans_taches_auj', (select count(*) from bilans_taches where date = current_date),
    'taille_base', (select pg_size_pretty(pg_database_size(current_database()))));
  return v;
end $$;
revoke all on function veille_technique() from public, anon;
grant execute on function veille_technique() to authenticated;

-- ---------- Réglages à distance d'une école ----------
create or replace function console_reglages_ecole(p_ecole uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not est_developpeur() then raise exception 'Réservé au rôle développeur'; end if;
  return (select jsonb_build_object('id', e.id, 'nom', e.nom_ecole, 'telephone', e.telephone,
      'geofence_latitude', e.geofence_latitude, 'geofence_longitude', e.geofence_longitude, 'geofence_rayon_metres', e.geofence_rayon_metres,
      'scolarite_visible_parents', e.scolarite_visible_parents, 'notes_continues_parents', e.notes_continues_parents,
      'taches_actif', coalesce(r.actif, false), 'taches_heure', to_char(coalesce(r.heure_bilan, '18:30'::time), 'HH24:MI'),
      'comptes', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'nom', coalesce(nullif(p.nom_complet, ''), 'Sans nom'), 'role', p.role::text,
            'email', u.email, 'derniere_connexion', greatest(u.last_sign_in_at, pp.vu_le)) order by array_position(array['direction','fondation','secretariat','enseignant','portier'], p.role::text), p.nom_complet)
          from profiles p left join auth.users u on u.id = p.id left join presence_personnel pp on pp.user_id = p.id
          where p.ecole_id = e.id and p.role::text in ('direction','fondation','secretariat','enseignant','portier')), '[]'::jsonb),
      'nb_parents', (select count(*) from profiles p where p.ecole_id = e.id and p.role::text = 'parent'),
      'messages', coalesce((select jsonb_agg(jsonb_build_object('titre', m.titre, 'texte', m.texte, 'envoye', m.created_at, 'lu', m.lu_le) order by m.created_at desc)
          from (select * from messages_console m where m.ecole_id = e.id order by created_at desc limit 10) m), '[]'::jsonb))
    from ecoles e left join reglages_taches r on r.ecole_id = e.id where e.id = p_ecole);
end $$;
revoke all on function console_reglages_ecole(uuid) from public, anon;
grant execute on function console_reglages_ecole(uuid) to authenticated;

create or replace function console_regler_ecole(p_ecole uuid, p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare v_nom text; v_auteur text;
begin
  if not est_developpeur() then raise exception 'Réservé au rôle développeur'; end if;
  select nom_ecole into v_nom from ecoles where id = p_ecole;
  if v_nom is null then raise exception 'École introuvable'; end if;
  if p ? 'geofence_rayon_metres' and ((p->>'geofence_rayon_metres')::int not between 10 and 2000) then raise exception 'Rayon entre 10 et 2000 m'; end if;
  if p ? 'geofence_latitude' and ((p->>'geofence_latitude')::float8 not between -90 and 90) then raise exception 'Latitude invalide'; end if;
  if p ? 'geofence_longitude' and ((p->>'geofence_longitude')::float8 not between -180 and 180) then raise exception 'Longitude invalide'; end if;
  update ecoles set
    geofence_latitude = case when p ? 'geofence_latitude' then (p->>'geofence_latitude')::float8 else geofence_latitude end,
    geofence_longitude = case when p ? 'geofence_longitude' then (p->>'geofence_longitude')::float8 else geofence_longitude end,
    geofence_rayon_metres = case when p ? 'geofence_rayon_metres' then (p->>'geofence_rayon_metres')::int else geofence_rayon_metres end,
    scolarite_visible_parents = case when p ? 'scolarite_visible_parents' then (p->>'scolarite_visible_parents')::boolean else scolarite_visible_parents end,
    notes_continues_parents = case when p ? 'notes_continues_parents' then (p->>'notes_continues_parents')::boolean else notes_continues_parents end
  where id = p_ecole;
  if p ? 'taches_actif' or p ? 'taches_heure' then
    insert into reglages_taches (ecole_id, actif, heure_bilan, actif_depuis)
    values (p_ecole, coalesce((p->>'taches_actif')::boolean, false), coalesce((p->>'taches_heure')::time, '18:30'), current_date)
    on conflict (ecole_id) do update set
      actif = coalesce((p->>'taches_actif')::boolean, reglages_taches.actif),
      heure_bilan = coalesce((p->>'taches_heure')::time, reglages_taches.heure_bilan),
      actif_depuis = case when coalesce((p->>'taches_actif')::boolean, false) and not reglages_taches.actif then current_date else reglages_taches.actif_depuis end,
      updated_at = now();
  end if;
  select nom_complet into v_auteur from profiles where id = auth.uid();
  insert into journal_console_dev (action, ecole_id, ecole_nom, details, auteur_id, auteur_nom)
  values ('reglage_a_distance', p_ecole, v_nom, p, auth.uid(), coalesce(v_auteur, ''));
end $$;
revoke all on function console_regler_ecole(uuid, jsonb) from public, anon;
grant execute on function console_regler_ecole(uuid, jsonb) to authenticated;

-- =====================================================================
-- 141. INSCRIPTION PARENT : CHOISIR LA CLASSE PUIS SON ENFANT (2026-12-02)
-- Demande du fondateur : avec le lien unique envoyé dans le groupe WhatsApp,
-- le parent choisit la classe puis le nom de son enfant. Choix du fondateur
-- pour protéger les élèves : la liste montre seulement le PRÉNOM et l'INITIALE
-- du nom (« Koffi K. »), jamais le nom complet. L'école valide toujours
-- chaque inscription avant que le parent voie quoi que ce soit.
-- Limite : 30 listes de classe par heure et par compte (contre l'aspiration).
-- =====================================================================
create or replace function eleves_classe_demande(p_ecole uuid, p_classe text)
returns table (id uuid, libelle text)
language plpgsql volatile security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  if not coalesce(est_perso_admin(), false) then
    select count(*) into n from recherches_demande r where r.user_id = auth.uid() and r.created_at > now() - interval '1 hour';
    if n >= 30 then raise exception 'Trop de recherches : réessayez dans une heure, ou demandez l’aide de l’école.'; end if;
    insert into recherches_demande (user_id, ecole_id) values (auth.uid(), p_ecole);
  end if;
  return query
    select e.id, initcap(split_part(btrim(e.prenom), ' ', 1)) || ' ' || upper(left(btrim(e.nom), 1)) || '.'
    from eleves e join ecoles ec on ec.id = e.ecole_id and ec.actif
    where e.ecole_id = p_ecole and e.classe_id = p_classe and e.statut = 'Actif'
    order by e.prenom, e.nom;
end $$;
revoke all on function eleves_classe_demande(uuid, text) from public, anon;
grant execute on function eleves_classe_demande(uuid, text) to authenticated;

-- =====================================================================
-- 142. BANDES ANNONCES (2026-12-05)
-- Demande du fondateur : une bande annonce défilante dans chaque interface
-- (application principale, enseignants, parents, portier). Une annonce est
-- GÉNÉRALE (toutes les interfaces) ou SPÉCIFIQUE (les interfaces cochées :
-- parents, enseignants, administration, portier), avec une affiche
-- facultative (ex. l'affiche de Noël), des dates de début et de fin et un
-- style (info, fête, important). Publiée par l'administration de l'école.
-- L'affiche est gardée compressée dans la ligne (comme les photos de profil).
-- =====================================================================
create table if not exists bandes_annonces (
  id uuid primary key default gen_random_uuid(),
  ecole_id uuid not null references ecoles(id) on delete cascade default mon_ecole_id(),
  titre text not null check (char_length(btrim(titre)) between 2 and 80),
  message text not null default '' check (char_length(message) <= 600),
  cibles text[] not null check (cardinality(cibles) between 1 and 4 and cibles <@ array['parents','enseignants','administration','portier']),
  style text not null default 'info' check (style in ('info','fete','important')),
  affiche text check (affiche is null or (affiche like 'data:image/%' and char_length(affiche) <= 700000)),
  date_debut date not null default current_date,
  date_fin date not null default (current_date + 7),
  actif boolean not null default true,
  auteur_id uuid references auth.users(id) on delete set null default auth.uid(),
  auteur_nom text not null default '',
  created_at timestamptz not null default now(),
  check (date_fin >= date_debut and date_fin <= date_debut + 366)
);
create index if not exists bandes_annonces_idx on bandes_annonces(ecole_id, date_fin);
alter table bandes_annonces enable row level security;
drop policy if exists "gestion bandes_annonces" on bandes_annonces;
create policy "gestion bandes_annonces" on bandes_annonces for all
  using (ecole_id = mon_ecole_id() and coalesce(est_perso_admin(), false))
  with check (ecole_id = mon_ecole_id() and coalesce(est_perso_admin(), false));
drop policy if exists "double verification" on bandes_annonces;
create policy "double verification" on bandes_annonces as restrictive for all to authenticated
  using (double_verification_ok()) with check (double_verification_ok());

-- Les annonces en cours pour une interface. Chacun ne lit que celles de SON
-- interface ; l'administration peut demander celles d'une autre interface
-- (aperçu de la console des parents, interface portier de la direction).
create or replace function mes_bandes_annonces(p_espace text)
returns table (id uuid, titre text, message text, style text, affiche text, date_fin date)
language plpgsql stable security definer set search_path = public as $$
declare v_role text := coalesce(mon_role()::text, ''); v_espace text;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  v_espace := case
    when v_role = 'parent' then 'parents'
    when v_role = 'portier' then 'portier'
    when v_role = 'enseignant' then 'enseignants'
    when v_role in ('direction','fondation','secretariat') then
      case when p_espace in ('parents','enseignants','administration','portier') then p_espace else 'administration' end
    else null end;
  if v_espace is null then return; end if;
  return query select b.id, b.titre, b.message, b.style, b.affiche, b.date_fin
    from bandes_annonces b
    where b.ecole_id = mon_ecole_id() and b.actif and v_espace = any(b.cibles)
      and current_date between b.date_debut and b.date_fin
    order by case b.style when 'important' then 0 when 'fete' then 1 else 2 end, b.created_at desc
    limit 5;
end $$;
revoke all on function mes_bandes_annonces(text) from public, anon;
grant execute on function mes_bandes_annonces(text) to authenticated;

-- =====================================================================
-- 143. ANNIVERSAIRES DES ÉLÈVES SUR L'APPLICATION DES PARENTS (2026-12-18)
-- Demande du fondateur : annoncer à tous les parents, bien en évidence,
-- l'anniversaire de chaque élève. Choix du fondateur pour protéger les
-- enfants : PRÉNOM + INITIALE du nom et la classe (« Ange K. — CE1 »),
-- jamais l'âge ni l'année de naissance ; annonce le JOUR MÊME seulement ;
-- un parent (ou l'école) peut REFUSER l'annonce pour son enfant.
-- La liste n'est lue que par une fonction : aucun parent ne lit la table
-- des élèves ni les dates de naissance des autres enfants.
-- =====================================================================
create table if not exists anniversaires_refus (
  eleve_id uuid primary key references eleves(id) on delete cascade,
  ecole_id uuid not null references ecoles(id) on delete cascade,
  par uuid,
  created_at timestamptz not null default now()
);
alter table anniversaires_refus enable row level security;
revoke all on anniversaires_refus from anon, authenticated;

-- Anniversaires d'aujourd'hui (heure d'Abidjan) dans l'école de la personne connectée.
-- Né un 29 février : fêté le 28 février les années non bissextiles.
create or replace function anniversaires_du_jour()
returns table (libelle text, classe text)
language plpgsql stable security definer set search_path = public as $$
declare
  v_ecole uuid := mon_ecole_id();
  v_j date := (now() at time zone 'Africa/Abidjan')::date;
  v_bissextile boolean;
begin
  if auth.uid() is null or v_ecole is null or not coalesce(double_verification_ok(), false) then raise exception 'Accès refusé'; end if;
  if coalesce(est_parent(), false) then
    -- seul un parent déjà relié à un enfant de l'école (validé par l'école) voit la liste
    if not exists (select 1 from parents_eleves pe join eleves e on e.id = pe.eleve_id
                   where pe.parent_profile_id = auth.uid() and e.ecole_id = v_ecole) then return; end if;
  elsif not coalesce(est_perso_admin(), false) then
    raise exception 'Accès refusé';
  end if;
  v_bissextile := extract(day from make_date(extract(year from v_j)::int, 3, 1) - 1) = 29;
  return query
    select initcap(split_part(btrim(e.prenom), ' ', 1)) || ' ' || upper(left(btrim(e.nom), 1)) || '.',
           coalesce(c.nom, '')
    from eleves e left join classes c on c.id = e.classe_id
    where e.ecole_id = v_ecole and e.statut = 'Actif' and e.date_naissance is not null
      and not exists (select 1 from anniversaires_refus r where r.eleve_id = e.id)
      and (to_char(e.date_naissance, 'MM-DD') = to_char(v_j, 'MM-DD')
           or (not v_bissextile and to_char(e.date_naissance, 'MM-DD') = '02-29' and to_char(v_j, 'MM-DD') = '02-28'))
    order by c.nom nulls last, 1;
end $$;
revoke all on function anniversaires_du_jour() from public, anon;
grant execute on function anniversaires_du_jour() to authenticated;

-- Mes enfants dont l'anniversaire n'est PAS annoncé (pour cocher la case du profil).
create or replace function mes_anniversaires_refuses()
returns setof uuid
language sql stable security definer set search_path = public as $$
  select r.eleve_id from anniversaires_refus r
  join parents_eleves pe on pe.eleve_id = r.eleve_id and pe.parent_profile_id = auth.uid()
$$;
revoke all on function mes_anniversaires_refuses() from public, anon;
grant execute on function mes_anniversaires_refuses() to authenticated;

-- Annoncer (true) ou ne pas annoncer (false) l'anniversaire d'un enfant.
-- Permis au parent relié à l'enfant, ou à l'administration de son école.
create or replace function regler_anniversaire(p_eleve uuid, p_annoncer boolean)
returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_ecole uuid;
begin
  if auth.uid() is null or not coalesce(double_verification_ok(), false) then raise exception 'Accès refusé'; end if;
  select ecole_id into v_ecole from eleves where id = p_eleve;
  if v_ecole is null then raise exception 'Élève introuvable'; end if;
  if not (coalesce(est_parent_de(p_eleve), false) or (coalesce(est_perso_admin(), false) and v_ecole = mon_ecole_id())) then
    raise exception 'Accès refusé';
  end if;
  if p_annoncer then
    delete from anniversaires_refus where eleve_id = p_eleve;
  else
    insert into anniversaires_refus (eleve_id, ecole_id, par) values (p_eleve, v_ecole, auth.uid())
    on conflict (eleve_id) do update set par = excluded.par, created_at = now();
  end if;
end $$;
revoke all on function regler_anniversaire(uuid, boolean) from public, anon;
grant execute on function regler_anniversaire(uuid, boolean) to authenticated;

-- =====================================================================
-- 144. LA DIRECTION A UN ACCÈS TOTAL À LA CONSOLE PARENT (2026-12-25)
-- =====================================================================
-- Demande du fondateur : le directeur / la directrice utilise la console
-- parent pour TOUS les élèves de son école, et peut agir (signaler une
-- absence, un objet perdu, demander une permission, applaudir…). Chaque
-- action est enregistrée sous SON compte (parent_id / demandeur_id = la
-- direction), jamais au nom d'un parent. Le paiement en ligne reste réservé
-- aux parents (bloqué dans l'application). Rôle « direction » seulement.
create or replace function est_direction() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role() = 'direction', false)
$$;
revoke all on function est_direction() from public, anon;
grant execute on function est_direction() to authenticated;

drop policy if exists "creation absences_signalees direction" on absences_signalees;
create policy "creation absences_signalees direction" on absences_signalees for insert
  with check (
    ecole_id = mon_ecole_id() and est_direction() and parent_id = auth.uid()
    and date_debut >= current_date - 1
    and exists (select 1 from eleves e where e.id = absences_signalees.eleve_id and e.ecole_id = mon_ecole_id()));

drop policy if exists "creation objets_perdus direction" on objets_perdus;
create policy "creation objets_perdus direction" on objets_perdus for insert
  with check (
    ecole_id = mon_ecole_id() and est_direction() and parent_id = auth.uid()
    and statut = 'signale' and reponse_ecole = ''
    and exists (select 1 from eleves e where e.id = objets_perdus.eleve_id and e.ecole_id = mon_ecole_id()));

drop policy if exists "permissions creation direction" on permissions;
create policy "permissions creation direction" on permissions for insert with check (
  ecole_id = mon_ecole_id() and demandeur_id = auth.uid() and est_direction()
  and categorie = 'parent' and statut = 'en_attente'
  and exists (select 1 from eleves e where e.id = permissions.eleve_id and e.ecole_id = mon_ecole_id()));

create or replace function applaudir_honneur(p_categorie text, p_nom text)
returns integer language plpgsql security definer set search_path = public as $$
declare cle text := lower(btrim(p_nom)); total integer;
begin
  if not (est_parent() or est_direction()) then raise exception 'Réservé aux parents'; end if;
  if not exists (select 1 from tableau_honneur t where t.ecole_id = mon_ecole_id()
                 and t.categorie = p_categorie and lower(btrim(t.nom_affiche)) = cle and cle <> '') then
    raise exception 'Lauréat introuvable';
  end if;
  insert into applaudissements_honneur (ecole_id, categorie, nom_cle, parent_id)
    values (mon_ecole_id(), p_categorie, cle, auth.uid())
    on conflict (ecole_id, categorie, nom_cle, parent_id) do nothing;
  select count(*) into total from applaudissements_honneur
    where ecole_id = mon_ecole_id() and categorie = p_categorie and nom_cle = cle;
  return total;
end $$;

-- Personnes connectées vues depuis la console parent : la direction voit
-- l'équipe de TOUTES les classes (un parent ne voit que celle de ses enfants).
create or replace function connectes_pour_parent() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_ecole uuid := mon_ecole_id(); v_classes text[];
begin
  if not (coalesce(est_parent(), false) or coalesce(est_direction(), false)) or not double_verification_ok() then raise exception 'Accès refusé'; end if;
  if est_direction() then
    v_classes := array(select c.id from classes c where c.ecole_id = v_ecole);
  else
    v_classes := array(select e.classe_id from parents_eleves pe join eleves e on e.id = pe.eleve_id
                       where pe.parent_profile_id = auth.uid() and e.classe_id is not null);
  end if;
  return jsonb_build_object(
    'ecole', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nom', s.nom, 'role', s.role, 'libelle', s.libelle,
        'en_ligne', s.en_ligne, 'vu_le', s.vu_le, 'photo_maj', s.photo_maj) order by s.ordre, s.en_ligne desc, s.nom)
      from (
        select p.id, coalesce(nullif(btrim(p.nom_appel), ''), nullif(btrim(p.nom_complet), ''), 'Sans nom') as nom, p.role::text as role,
          case p.role::text when 'direction' then 'Direction' when 'secretariat' then 'Secrétariat'
            else 'Enseignant(e) — ' || coalesce((select string_agg(c.nom, ', ' order by c.nom) from classes c
                   where c.id = any(t.classes_assignees) and c.id = any(v_classes)), '') end as libelle,
          case p.role::text when 'direction' then 1 when 'secretariat' then 2 else 3 end as ordre,
          coalesce(pp.vu_le > now() - interval '2 minutes', false) as en_ligne, pp.vu_le, ph.maj as photo_maj
        from profiles p
        left join enseignants t on t.id = p.enseignant_id
        left join presence_personnel pp on pp.user_id = p.id
        left join photos_profils ph on ph.user_id = p.id
        where p.ecole_id = v_ecole
          and (p.role::text in ('direction','secretariat')
               or (p.role::text = 'enseignant' and t.statut = 'Actif' and t.classes_assignees && v_classes))
      ) s), '[]'::jsonb),
    'nb_parents', (select count(*) from profiles p join presence_personnel pp on pp.user_id = p.id
                   where p.ecole_id = v_ecole and p.role::text = 'parent' and pp.vu_le > now() - interval '2 minutes'),
    'parents', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nom', x.nom, 'moi', x.moi, 'photo_maj', x.photo_maj) order by x.moi desc, x.nom)
      from (
        select p.id, p.id = auth.uid() as moi, ph.maj as photo_maj,
          concat_ws(' ', case p.civilite when 'M' then 'Papa' when 'F' then 'Maman' end,
            coalesce(nullif(btrim(p.nom_appel), ''), upper(split_part(btrim(coalesce(p.nom_complet, '')), ' ', 1)), 'Parent')) as nom
        from profiles p join presence_personnel pp on pp.user_id = p.id
        left join photos_profils ph on ph.user_id = p.id
        where p.ecole_id = v_ecole and p.role::text = 'parent' and pp.vu_le > now() - interval '2 minutes'
        order by p.id = auth.uid() desc, pp.vu_le desc limit 60
      ) x), '[]'::jsonb));
end $$;
revoke all on function connectes_pour_parent() from public, anon;
grant execute on function connectes_pour_parent() to authenticated;

-- Anniversaires non annoncés : la direction voit ceux de toute son école.
create or replace function mes_anniversaires_refuses()
returns setof uuid
language sql stable security definer set search_path = public as $$
  select r.eleve_id from anniversaires_refus r
  where (exists (select 1 from parents_eleves pe where pe.eleve_id = r.eleve_id and pe.parent_profile_id = auth.uid()))
     or (est_direction() and r.ecole_id = mon_ecole_id())
$$;
revoke all on function mes_anniversaires_refuses() from public, anon;
grant execute on function mes_anniversaires_refuses() to authenticated;

-- =====================================================================
-- 145. LES INFORMATIONS « À VENIR » S'EN VONT TOUTES SEULES (2026-12-27)
-- Demande du fondateur : quand la date passe, l'information quitte la bande « À venir »
-- (console des parents) et l'écran du hall. Chaque information a une date de fin ;
-- les anciennes, sans date, restent 14 jours après leur publication puis passent
-- dans « Informations passées ».
-- =====================================================================
alter table actualites_affichage add column if not exists date_fin date;

create or replace view actualites_affichage_public as
select ecole_id, id, texte, created_at, date_fin from actualites_affichage where ecole_id = mon_ecole_id();

create or replace function affichage_ecole(p_ecole uuid) returns json
language sql stable security definer set search_path = public as $$
  select case when e.id is null then null else json_build_object(
    'ecole', json_build_object('id', e.id, 'nom_ecole', e.nom_ecole, 'logo_url', coalesce(e.logo_url, '')),
    'honneurs', coalesce((select json_agg(json_build_object('ecole_id', t.ecole_id, 'categorie', t.categorie, 'periode', t.periode, 'nom_affiche', t.nom_affiche,
        'classe_ou_matiere', t.classe_ou_matiere, 'libelle_periode', t.libelle_periode, 'commentaire', t.commentaire, 'updated_at', t.updated_at))
        from tableau_honneur t where t.ecole_id = e.id), '[]'::json),
    'actualites', coalesce((select json_agg(json_build_object('ecole_id', a.ecole_id, 'id', a.id, 'texte', a.texte, 'created_at', a.created_at, 'date_fin', a.date_fin) order by a.created_at desc)
        from actualites_affichage a where a.ecole_id = e.id
          and coalesce(a.date_fin, (a.created_at at time zone 'UTC')::date + 14) >= (now() at time zone 'UTC')::date), '[]'::json)) end
  from (select 1) x left join ecoles e on e.id = p_ecole and e.actif = true
$$;
revoke all on function affichage_ecole(uuid) from public;
grant execute on function affichage_ecole(uuid) to anon, authenticated;

alter type role_utilisateur add value if not exists 'comptable';
-- =====================================================================
-- 146. INTERFACE COMPTABILITÉ : LE COMPTABLE SAISIT, LA DIRECTION ET LA
--      FONDATION VOIENT, LE SECRÉTARIAT N'Y A PLUS ACCÈS (2026-12-27)
-- =====================================================================
-- Demande du fondateur : « coupe et copie tout ce qui se retrouve dans
-- comptabilité … ferme tous les accès de la comptabilité au secrétariat …
-- le comptable saisit tout et voit tout. La direction ne peut pas saisir,
-- mais voit tout. La fondation ne peut pas saisir, mais voit aussi toute
-- la comptabilité. » Aucune donnée n'est déplacée ni supprimée : seules
-- les règles d'accès changent. Une même personne peut avoir les deux
-- fonctions (Secrétariat + Comptabilité) grâce aux fonctions multiples
-- (section 125). Chaque saisie garde l'heure à laquelle elle a été faite.
-- (La valeur 'comptable' du type role_utilisateur est ajoutée à part,
--  juste avant cette section : alter type ... add value 'comptable'.)

create or replace function est_comptable() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role()::text = 'comptable', false)
$$;
create or replace function voit_compta() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(mon_role()::text in ('comptable', 'direction', 'fondation'), false)
$$;
revoke all on function est_comptable(), voit_compta() from public, anon;
grant execute on function est_comptable(), voit_compta() to authenticated;

-- Tables de la comptabilité : lecture comptable + direction + fondation ; saisie comptable seul
do $$
declare t text; p record;
begin
  foreach t in array array['paiements_scolarite','paiements_cotisations','ventes_gadgets','gadgets','depenses',
                           'paiements_salaires','budgets_comptables','comptes_syscohada','certifications_fne'] loop
    for p in select policyname from pg_policies where schemaname = 'public' and tablename = t
               and policyname not in ('double verification', 'acces support developpeur')
               and policyname not like '%parent' loop
      execute format('drop policy %I on public.%I', p.policyname, t);
    end loop;
    execute format('create policy "compta lecture" on public.%I for select using (ecole_id = mon_ecole_id() and voit_compta())', t);
    execute format('create policy "compta saisie" on public.%I for insert with check (ecole_id = mon_ecole_id() and est_comptable())', t);
    execute format('create policy "compta correction" on public.%I for update using (ecole_id = mon_ecole_id() and est_comptable()) with check (ecole_id = mon_ecole_id() and est_comptable())', t);
    execute format('create policy "compta suppression" on public.%I for delete using (ecole_id = mon_ecole_id() and est_comptable())', t);
  end loop;
end $$;

-- Échéancier de scolarité : paramétré par le comptable ou la direction ; lu aussi par les parents
drop policy if exists "acces echeances_scolarite" on echeances_scolarite;
drop policy if exists "lecture echeances_scolarite" on echeances_scolarite;
drop policy if exists "compta lecture" on echeances_scolarite;
drop policy if exists "compta parametrage" on echeances_scolarite;
create policy "compta lecture" on echeances_scolarite for select using (
  ecole_id = mon_ecole_id() and (voit_compta() or coalesce(est_parent(), false)));
create policy "compta parametrage" on echeances_scolarite for all
  using (ecole_id = mon_ecole_id() and (est_comptable() or est_admin()))
  with check (ecole_id = mon_ecole_id() and (est_comptable() or est_admin()));

-- Personnel non enseignant (paie) : comptable et direction
drop policy if exists "acces personnel_autre" on personnel_autre;
drop policy if exists "compta lecture" on personnel_autre;
drop policy if exists "compta gestion" on personnel_autre;
create policy "compta lecture" on personnel_autre for select using (ecole_id = mon_ecole_id() and voit_compta());
create policy "compta gestion" on personnel_autre for all
  using (ecole_id = mon_ecole_id() and (est_comptable() or est_admin()))
  with check (ecole_id = mon_ecole_id() and (est_comptable() or est_admin()));

-- Activités extra-scolaires et cantine : le comptable fixe les tarifs et inscrit (le secrétariat garde les groupes d'appel)
drop policy if exists "compta activites" on activites;
create policy "compta activites" on activites for all
  using (ecole_id = mon_ecole_id() and est_comptable()) with check (ecole_id = mon_ecole_id() and est_comptable());
drop policy if exists "compta inscriptions" on inscriptions_activites;
create policy "compta inscriptions" on inscriptions_activites for all
  using (ecole_id = mon_ecole_id() and est_comptable()) with check (ecole_id = mon_ecole_id() and est_comptable());

-- Reçus, journal d'audit, paiements Mobile Money : lecture comptable + direction + fondation
drop policy if exists "lecture recus personnel" on recus;
create policy "lecture recus personnel" on recus for select using (ecole_id = mon_ecole_id() and voit_compta());
drop policy if exists "lecture journal_compta" on journal_compta;
create policy "lecture journal_compta" on journal_compta for select using (ecole_id = mon_ecole_id() and voit_compta());
drop policy if exists "lecture paiements_en_ligne" on paiements_en_ligne;
create policy "lecture paiements_en_ligne" on paiements_en_ligne for select using (ecole_id = mon_ecole_id() and voit_compta());

-- FNE : réglage par la direction ou le comptable
drop policy if exists "gestion fne_config" on fne_config;
create policy "gestion fne_config" on fne_config for all
  using (ecole_id = mon_ecole_id() and (est_admin() or est_comptable()))
  with check (ecole_id = mon_ecole_id() and (est_admin() or est_comptable()));

-- Salaires des enseignants : lus par le comptable (pour payer), fixés par la direction
drop policy if exists "acces salaires_enseignants" on salaires_enseignants;
drop policy if exists "lecture salaires_enseignants" on salaires_enseignants;
drop policy if exists "gestion salaires_enseignants" on salaires_enseignants;
create policy "lecture salaires_enseignants" on salaires_enseignants for select using (ecole_id = mon_ecole_id() and voit_compta());
create policy "gestion salaires_enseignants" on salaires_enseignants for all
  using (ecole_id = mon_ecole_id() and est_admin()) with check (ecole_id = mon_ecole_id() and est_admin());

-- Ce dont le comptable a besoin pour travailler, en lecture seule :
-- les élèves (nom, classe, parent à relancer) et les noms du personnel (journal, paie)
drop policy if exists "lecture eleves" on eleves;
create policy "lecture eleves" on eleves for select using (
  ecole_id = mon_ecole_id() and (est_perso_admin() or est_comptable() or classe_id = any (mes_classes())));
drop policy if exists "lecture profils" on profiles;
create policy "lecture profils" on profiles for select using (
  id = auth.uid() or (ecole_id = mon_ecole_id() and (est_perso_admin() or (est_comptable() and role::text <> 'parent'))));

-- Fonctions multiples : « Comptabilité » est une fonction comme les autres
alter table fonctions_compte drop constraint if exists fonctions_compte_role_check;
alter table fonctions_compte add constraint fonctions_compte_role_check
  check (role::text in ('direction', 'fondation', 'secretariat', 'comptable', 'enseignant'));

-- Inscription d'un comptable (application de la comptabilité), validée par la direction seule
alter table demandes_acces drop constraint if exists demandes_acces_role_demande_check;
alter table demandes_acces add constraint demandes_acces_role_demande_check
  check (role_demande in ('parent', 'portier', 'enseignant', 'comptable'));
drop policy if exists "lecture demandes acces" on demandes_acces;
create policy "lecture demandes acces" on demandes_acces for select using (
  user_id = auth.uid() or (ecole_id = mon_ecole_id() and est_perso_admin() and (role_demande <> 'comptable' or est_admin())));

-- Messagerie entre collègues : le comptable écrit et reçoit
drop policy if exists "messages personnel envoi" on messages_personnel;
create policy "messages personnel envoi" on messages_personnel for insert with check (
  est_personnel() and expediteur_id = auth.uid() and ecole_id = mon_ecole_id() and lu_at is null
  and exists (select 1 from profiles d where d.id = destinataire_id and d.ecole_id = mon_ecole_id()
              and d.role::text in ('direction','fondation','secretariat','comptable','enseignant')));

-- Frais de scolarité par classe et loyer : fixés depuis la comptabilité (comptable ou direction)
create or replace function fixer_frais_scolarite(p_classe text, p_montant numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (est_comptable() or est_admin()) then raise exception 'Réservé à la comptabilité'; end if;
  if p_montant is null or p_montant < 0 then raise exception 'Montant invalide'; end if;
  update classes set frais_scolarite = p_montant where id = p_classe and ecole_id = mon_ecole_id();
  if not found then raise exception 'Classe introuvable'; end if;
end $$;
create or replace function fixer_loyer_mensuel(p_montant numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (est_comptable() or est_admin()) then raise exception 'Réservé à la comptabilité'; end if;
  if p_montant is null or p_montant < 0 then raise exception 'Montant invalide'; end if;
  update ecoles set loyer_mensuel = p_montant where id = mon_ecole_id();
end $$;
revoke all on function fixer_frais_scolarite(text, numeric), fixer_loyer_mensuel(numeric) from public, anon;
grant execute on function fixer_frais_scolarite(text, numeric), fixer_loyer_mensuel(numeric) to authenticated;

-- Heure de chaque saisie : posée par le serveur (impossible à antidater), jamais modifiée ensuite.
-- Les saisies d'avant reprennent l'heure notée dans le journal d'audit quand elle existe.
create or replace function fixer_saisi_le() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then new.saisi_le := now(); else new.saisi_le := old.saisi_le; end if;
  return new;
end $$;
do $$
declare t text;
begin
  foreach t in array array['paiements_scolarite','paiements_cotisations','ventes_gadgets','depenses','paiements_salaires',
                           'gadgets','inscriptions_activites','personnel_autre','activites','echeances_scolarite'] loop
    execute format('alter table public.%I add column if not exists saisi_le timestamptz', t);
    execute format('update public.%I x set saisi_le = j.quand from (select enregistrement_id, min(created_at) quand from journal_compta
                    where table_cible = %L and action = ''creation'' group by 1) j where j.enregistrement_id = x.id and x.saisi_le is null', t, t);
    execute format('alter table public.%I alter column saisi_le set default now()', t);
    execute format('drop trigger if exists fixer_saisi_le on public.%I', t);
    execute format('create trigger fixer_saisi_le before insert or update on public.%I for each row execute function fixer_saisi_le()', t);
  end loop;
end $$;

-- Vue des enseignants : le salaire est visible par le comptable aussi
do $$
declare v text := pg_get_viewdef('public.enseignants_lecture'::regclass);
begin
  if position('WHEN est_admin() THEN COALESCE(' in v) > 0 then
    execute 'create or replace view public.enseignants_lecture as '
      || replace(v, 'WHEN est_admin() THEN COALESCE(', 'WHEN voit_compta() THEN COALESCE(');
  end if;
end $$;

-- Aucun versement ne se perd : un élève qui a des paiements ne peut être supprimé que par
-- la comptabilité ou la direction (sinon : le passer en « Inactif », réversible)
create or replace function proteger_versements_eleve() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not voit_compta()
     and (exists (select 1 from paiements_scolarite where eleve_id = old.id)
          or exists (select 1 from paiements_cotisations where eleve_id = old.id)) then
    raise exception 'Cet élève a des versements enregistrés : passez sa fiche en « Inactif » au lieu de la supprimer';
  end if;
  return old;
end $$;
drop trigger if exists proteger_versements_eleve on eleves;
create trigger proteger_versements_eleve before delete on eleves for each row execute function proteger_versements_eleve();
CREATE OR REPLACE FUNCTION public.est_personnel()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(mon_role()::text in ('direction','fondation','secretariat','comptable','enseignant'), false)
$function$;

CREATE OR REPLACE FUNCTION public.attribuer_fonction(p_user uuid, p_role text, p_enseignant uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare p profiles;
begin
  if not coalesce(est_admin(), false) then raise exception 'Réservé à la direction et à la fondation'; end if;
  if p_role not in ('direction', 'fondation', 'secretariat', 'comptable', 'enseignant') then raise exception 'Fonction invalide'; end if;
  if p_role = 'fondation' and mon_role() <> 'fondation' then raise exception 'Seule la fondation peut attribuer la fonction Fondation'; end if;
  select * into p from profiles where id = p_user and ecole_id = mon_ecole_id();
  if not found or p.role::text not in ('direction', 'fondation', 'secretariat', 'comptable', 'enseignant') then raise exception 'Compte du personnel introuvable dans votre école'; end if;
  if p_role = 'enseignant' then
    if p_enseignant is null or not exists (select 1 from enseignants e where e.id = p_enseignant and e.ecole_id = mon_ecole_id()) then raise exception 'Choisissez la fiche enseignant'; end if;
    if exists (select 1 from profiles x where x.enseignant_id = p_enseignant and x.id <> p_user)
       or exists (select 1 from fonctions_compte x where x.enseignant_id = p_enseignant and x.user_id <> p_user) then
      raise exception 'Cette fiche enseignant est déjà reliée à un autre compte'; end if;
  end if;
  -- la fonction actuelle d'abord
  insert into fonctions_compte (user_id, ecole_id, role, enseignant_id)
    values (p.id, p.ecole_id, p.role, case when p.role = 'enseignant' then p.enseignant_id end)
    on conflict (user_id, role) do nothing;
  insert into fonctions_compte (user_id, ecole_id, role, enseignant_id)
    values (p.id, p.ecole_id, p_role::role_utilisateur, case when p_role = 'enseignant' then p_enseignant end)
    on conflict (user_id, role) do update set enseignant_id = excluded.enseignant_id;
end $function$;

CREATE OR REPLACE FUNCTION public.mes_fonctions()
 RETURNS TABLE(role text, enseignant_id uuid, active boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select f.role::text, f.enseignant_id, f.role = (select p.role from profiles p where p.id = auth.uid())
  from fonctions_compte f where f.user_id = auth.uid() and f.ecole_id = mon_ecole_id()
  order by array_position(array['direction','fondation','secretariat','comptable','enseignant'], f.role::text);
$function$;

CREATE OR REPLACE FUNCTION public.mes_bandes_annonces(p_espace text)
 RETURNS TABLE(id uuid, titre text, message text, style text, affiche text, date_fin date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_role text := coalesce(mon_role()::text, ''); v_espace text;
begin
  if auth.uid() is null then raise exception 'Non authentifié'; end if;
  v_espace := case
    when v_role = 'parent' then 'parents'
    when v_role = 'portier' then 'portier'
    when v_role = 'enseignant' then 'enseignants'
    when v_role = 'comptable' then 'administration'
    when v_role in ('direction','fondation','secretariat') then
      case when p_espace in ('parents','enseignants','administration','portier') then p_espace else 'administration' end
    else null end;
  if v_espace is null then return; end if;
  return query select b.id, b.titre, b.message, b.style, b.affiche, b.date_fin
    from bandes_annonces b
    where b.ecole_id = mon_ecole_id() and b.actif and v_espace = any(b.cibles)
      and current_date between b.date_debut and b.date_fin
    order by case b.style when 'important' then 0 when 'fete' then 1 else 2 end, b.created_at desc
    limit 5;
end $function$;

CREATE OR REPLACE FUNCTION public.personnel_connecte()
 RETURNS TABLE(id uuid, nom text, role text, civilite text, en_ligne boolean, vu_le timestamp with time zone, non_lus integer, photo_maj timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.id,
         coalesce(nullif(btrim(p.nom_complet), ''), 'Sans nom'),
         p.role::text, p.civilite,
         coalesce(pp.vu_le > now() - interval '2 minutes', false),
         pp.vu_le,
         (select count(*)::int from messages_personnel m
           where m.destinataire_id = auth.uid() and m.expediteur_id = p.id and m.lu_at is null),
         ph.maj
  from profiles p
  left join presence_personnel pp on pp.user_id = p.id
  left join photos_profils ph on ph.user_id = p.id
  where est_personnel() and double_verification_ok()
    and p.ecole_id = mon_ecole_id() and p.id <> auth.uid()
    and p.role::text in ('direction','fondation','secretariat','comptable','enseignant','portier')
  order by 5 desc, 2;
$function$;

CREATE OR REPLACE FUNCTION public.signaler_presence()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(mon_role()::text, '') not in ('direction','fondation','secretariat','comptable','enseignant','parent','portier') then return; end if;
  if not double_verification_ok() then return; end if;
  insert into presence_personnel (user_id, ecole_id, vu_le) values (auth.uid(), mon_ecole_id(), now())
  on conflict (user_id) do update set ecole_id = excluded.ecole_id, vu_le = now();
end $function$;

CREATE OR REPLACE FUNCTION public.traiter_demande_acces(p_id uuid, p_approuver boolean, p_eleve_ids uuid[] DEFAULT '{}'::uuid[], p_classe_ids text[] DEFAULT '{}'::text[], p_enseignant_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$

declare d demandes_acces%rowtype; e uuid; v_ens uuid; v_mat text; v_prenom text; v_nom text;

begin

  select * into d from demandes_acces where id = p_id for update;

  if not found or d.ecole_id is distinct from mon_ecole_id() or not est_perso_admin() then

    raise exception 'Demande introuvable ou accès refusé';

  end if;

  if d.statut <> 'en_attente' then raise exception 'Demande déjà traitée'; end if;

  if not p_approuver then

    update demandes_acces set statut='refusee', traite_par=auth.uid() where id=p_id;

    return;

  end if;

  if d.role_demande = 'comptable' and not est_admin() then
    raise exception 'Seule la direction peut approuver un comptable';
  end if;
  if d.role_demande = 'portier' and not est_admin() then

    raise exception 'Seule la direction peut approuver un portier';

  end if;

  if d.role_demande = 'parent' and coalesce(array_length(p_eleve_ids,1),0) = 0 then

    raise exception 'Choisissez au moins un enfant pour ce parent';

  end if;

  if d.role_demande = 'enseignant' and coalesce(array_length(p_classe_ids,1),0) = 0 then

    raise exception 'Choisissez au moins une classe pour cet enseignant';

  end if;

  if exists (select 1 from profiles where id = d.user_id) then

    raise exception 'Ce compte a déjà un profil';

  end if;



  if d.role_demande = 'enseignant' then

    if exists (select 1 from unnest(p_classe_ids) c where not exists (select 1 from classes where id = c and ecole_id = d.ecole_id)) then

      raise exception 'Classe invalide';

    end if;

    if p_enseignant_id is not null then

      -- fiche déjà créée par l'école : on la relie (si elle n'a pas déjà un compte)

      if not exists (select 1 from enseignants where id = p_enseignant_id and ecole_id = d.ecole_id)

         or exists (select 1 from profiles where enseignant_id = p_enseignant_id) then

        raise exception 'Fiche enseignant invalide ou déjà reliée à un compte';

      end if;

      update enseignants set classes_assignees = p_classe_ids, statut = 'Actif', sexe = coalesce(sexe, d.civilite),

        telephone = coalesce(nullif(d.telephone, ''), telephone) where id = p_enseignant_id;

      v_ens := p_enseignant_id;

    else

      if d.nom_famille <> '' and d.prenom <> '' then

        -- NOM et prénoms saisis séparément par l'enseignant : aucun découpage à deviner

        v_nom := upper(trim(d.nom_famille)); v_prenom := trim(d.prenom);

      else

        v_nom := upper(split_part(trim(d.nom), ' ', array_length(string_to_array(trim(d.nom), ' '), 1)));

        v_prenom := trim(regexp_replace(trim(d.nom), '\s+\S+$', ''));

        if v_prenom = '' then v_prenom := v_nom; end if;

      end if;

      select 'ENS-' || lpad((coalesce(max(nullif(regexp_replace(matricule, '\D', '', 'g'), '')::int), 0) + 1)::text, 3, '0')

        into v_mat from enseignants where ecole_id = d.ecole_id and matricule like 'ENS-%';

      insert into enseignants (ecole_id, matricule, nom, prenom, sexe, telephone, classes_assignees, statut, date_embauche)

        values (d.ecole_id, v_mat, v_nom, v_prenom, d.civilite, d.telephone, p_classe_ids, 'Actif', current_date)

        returning id into v_ens;

    end if;

    insert into profiles (id, ecole_id, role, nom_complet, enseignant_id, civilite, nom_appel)

      values (d.user_id, d.ecole_id, 'enseignant', d.nom, v_ens, d.civilite,

              case when d.civilite is not null then d.nom end);

  else

    insert into profiles (id, ecole_id, role, nom_complet, civilite)

      values (d.user_id, d.ecole_id, d.role_demande::role_utilisateur, d.nom, d.civilite);

  end if;



  if d.role_demande = 'parent' then

    foreach e in array p_eleve_ids loop

      if not exists (select 1 from eleves where id = e and ecole_id = d.ecole_id) then

        raise exception 'Élève invalide';

      end if;

      insert into parents_eleves (ecole_id, parent_profile_id, eleve_id) values (d.ecole_id, d.user_id, e);

    end loop;

  end if;

  update demandes_acces set statut='approuvee', traite_par=auth.uid() where id=p_id;

end $function$;

