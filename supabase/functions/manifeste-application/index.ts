// =====================================================================
// EcoMaZ — Fonction Edge PUBLIQUE : manifeste d'installation des
// applications PARENTS D'ELEVES et PORTIER de chaque école.
// =====================================================================
// Pourquoi côté serveur : sur Android, Chrome fait fabriquer une vraie
// application (WebAPK) par les serveurs de Google, qui doivent pouvoir
// télécharger le manifeste. Un manifeste fabriqué dans le téléphone
// (adresse « blob: ») n'est pas accessible de l'extérieur : l'installation
// échouait ou se réduisait à un simple raccourci.
// Appel : .../manifeste-application?espace=parent|portier&ecole=<uuid>
// Ne renvoie que le nom public de l'école (déjà visible sur l'écran de
// connexion, vue ecoles_vitrine). Déployée avec --no-verify-jwt.
// =====================================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const SITE = 'https://vehizohjunior.github.io/ecomaz-app/';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ENTETES = {
  'Access-Control-Allow-Origin': '*',
  'Content-Type': 'application/manifest+json; charset=utf-8',
  'Cache-Control': 'public, max-age=3600',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: { 'Access-Control-Allow-Origin': '*' } });
  const url = new URL(req.url);
  const demande = url.searchParams.get('espace');
  const espace = demande === 'portier' ? 'portier' : demande === 'enseignant' ? 'enseignant' : demande === 'comptable' ? 'comptable' : 'parent';
  const ecoleId = url.searchParams.get('ecole') || '';

  let nomEcole = '';
  if (UUID.test(ecoleId)) {
    try {
      const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!);
      // La vue ecoles_vitrine n'est plus lisible sans connexion (section 47) : on passe par
      // la fonction publique ecole_vitrine, qui ne renvoie que le nom et le logo de l'école
      const { data } = await sb.rpc('ecole_vitrine', { p_ecole: ecoleId });
      nomEcole = (Array.isArray(data) ? data[0]?.nom_ecole : data?.nom_ecole) || '';
    } catch (_e) { /* nom générique */ }
  }

  const page = `${espace}.html`;
  const nom = espace === 'parent'
    ? `EcoMaZ-PARENTS D'ELEVES${nomEcole ? ' ' + nomEcole : ''}`
    : espace === 'enseignant' ? `EcoMaZ-ENSEIGNANTS${nomEcole ? ' ' + nomEcole : ''}`
    : espace === 'comptable' ? `EcoMaZ-COMPTABILITÉ${nomEcole ? ' ' + nomEcole : ''}`
    : `EcoMaZ-PORTIER${nomEcole ? ' ' + nomEcole : ''}`;
  const suffixe = UUID.test(ecoleId) ? `?ecole=${ecoleId}` : '';
  const manifeste = {
    id: `${SITE}${page}${suffixe}`,
    name: nom,
    // Nom court lisible sous l'icône du téléphone (le nom officiel complet reste dans « name »)
    short_name: espace === 'parent' ? 'EcoMaZ Parents' : espace === 'enseignant' ? 'EcoMaZ Enseignants' : espace === 'comptable' ? 'EcoMaZ Compta' : 'EcoMaZ Portier',
    description: `Espace ${espace === 'parent' ? 'parents' : espace === 'enseignant' ? 'enseignants' : espace === 'comptable' ? 'comptabilité' : 'portier'}${nomEcole ? ' — ' + nomEcole : ''}`,
    start_url: `${SITE}${page}${suffixe}`,
    // 06/12/2026 : chaque application a SON territoire (sa page). Avant, les trois partageaient
    // tout le site : si l'application principale était déjà installée, le téléphone proposait
    // « Ouvrir » au lieu d'« Installer » pour les parents et le portier.
    scope: `${SITE}${page}`,
    display_override: ['standalone', 'minimal-ui'],
    display: 'standalone',
    background_color: '#ffffff',
    theme_color: '#0B1640',
    orientation: 'portrait-primary',
    lang: 'fr',
    icons: [
      { src: `${SITE}icon-192.png`, sizes: '192x192', type: 'image/png', purpose: 'any' },
      { src: `${SITE}icon-512.png`, sizes: '512x512', type: 'image/png', purpose: 'any' },
      { src: `${SITE}icon-maskable-512.png`, sizes: '512x512', type: 'image/png', purpose: 'maskable' },
    ],
  };
  return new Response(JSON.stringify(manifeste), { headers: ENTETES });
});
