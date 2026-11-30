"""Construit landing/index.html (page de présentation d'EcoMaZ pour les écoles).

Refonte du 01/12/2026 (demande de Vehi Zoh Junior : « hero moderne, de belles
illustrations ») :
- hero sur fond « tableau d'école » : illustration originale (bâtiment au toit
  de tuiles, flamboyant en fleurs, portail, parent et enfant, soleil) et deux
  téléphones montrant de VRAIS écrans de l'application (démo, école fictive
  « Votre école ») ;
- « Une appli pour chaque personne de l'école » : 5 onglets avec captures ;
- fonctionnalités à jour, journée type illustrée, tarifs, questions, contact.
Captures : node tools/landing/capturer_landing.mjs (démo locale sur le port
5191), puis python tools/landing/optimiser_images.py → landing/images/*.webp.
Icônes : tools/lucide-icons (Lucide, licence ISC), intégrées dans la page.
Usage : python tools/generer_landing.py
"""
import os, re
from html import escape

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICONES = os.path.join(RACINE, 'tools', 'lucide-icons')


def ico(nom, classe='ico'):
    s = open(os.path.join(ICONES, nom + '.svg'), encoding='utf-8').read()
    inner = re.sub(r'\s*\n\s*', '', re.search(r'<svg[^>]*>(.*)</svg>', s, re.S).group(1))
    return (f'<svg class="{classe}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
            f'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">{inner}</svg>')


FONCTIONS = [
    ('circle-check', 'menthe', 'L’appel en 20 secondes', "« Tous présents », puis Absent ou Retard : l’appel est validé et la direction voit chaque classe en direct. Aussi pour la cantine, le sport et le renforcement."),
    ('bell', 'corail', 'Parents informés aussitôt', "Absences, retards, devoirs, notes, bulletins, menus et annonces arrivent sur le téléphone du parent, dans son espace à lui."),
    ('wallet', 'or', 'Scolarité par Mobile Money', "Les familles paient depuis leur téléphone ; le paiement arrive dans la comptabilité avec son reçu, sans file d’attente."),
    ('door-open', 'menthe', 'Le portail sous contrôle', "Le portier signale l’arrivée d’un parent, voit les sorties autorisées du jour ; l’enseignant est prévenu sans quitter sa classe."),
    ('chart-column', 'corail', 'Comptabilité complète', "Scolarité, salaires, dépenses, budget, rapport financier et plan SYSCOHADA, avec reçus et exports Excel."),
    ('sparkles', 'or', 'Remplissage intelligent', "Une photo d’un cahier, une note vocale ou un texte : les formulaires se remplissent tout seuls. Vous vérifiez, vous enregistrez."),
    ('users', 'menthe', 'Une équipe connectée', "Qui est connecté en ce moment, messages entre collègues, photos de profil : l’école travaille ensemble, même à distance."),
    ('download', 'corail', 'Rapports en un toucher', "Rapport général du mois, rapport d’activité des enseignants, registre du jour : tout se télécharge et s’imprime."),
    ('plug', 'or', 'Même sans internet', "L’application s’ouvre et enregistre même hors connexion ; tout part automatiquement dès que le réseau revient."),
]

ROLES = [
    ('direction', 'Direction', 'presentation', 'direction-tableau',
     "L’école d’un coup d’œil", ["Encaissements, présences et retards du jour en un écran", "Un assistant signale ce qui demande votre attention", "Pointage des enseignants, rapport d’activité, validations"]),
    ('secretariat', 'Secrétariat', 'receipt', 'secretariat-scolarite',
     "Encaisser, inscrire, informer", ["Scolarité, reçus et relances polies par WhatsApp", "Inscriptions, fiches élèves, registre des notes du jour", "Rapport financier et exports Excel"]),
    ('enseignants', 'Enseignants', 'notebook-pen', 'enseignant-appel',
     "La classe, sans paperasse", ["L’appel en 20 secondes, même hors connexion", "Cahier de textes, notes (même en photo), bulletins", "Pointage d’arrivée par QR code ou lien GPS"]),
    ('parents', 'Parents', 'hand-heart', 'parent-accueil',
     "Rassurés, tous les jours", ["Présence de l’enfant, devoirs, notes et bulletins", "Payer la scolarité, signaler une absence, demander une permission", "Le groupe WhatsApp et les pages officielles de l’école"]),
    ('portier', 'Portier', 'key-round', 'portier',
     "Le portail, simplement", ["Signaler l’arrivée d’un parent en deux touches", "Les sorties autorisées du jour, avec qui vient chercher l’enfant", "Fonctionne sur n’importe quel téléphone"]),
]

JOURNEE = [
    ('7h30', 'Au portail', "Les enseignants pointent leur arrivée ; le portier accueille les parents.", 'sun'),
    ('8h00', "L’appel", "L’appel est fait en classe ; les parents des absents sont prévenus aussitôt.", 'circle-check'),
    ('12h00', 'La gestion', "Le secrétariat encaisse, imprime les reçus, fait l’appel de la cantine.", 'receipt'),
    ('16h30', 'La sortie', "Les parents arrivent, l’enseignant est prévenu ; le soir, le registre du jour est validé.", 'house'),
]
NIVEAUX = ['Garderie', 'Maternelle', 'Primaire', 'Collège', 'Lycée', 'Grande école', 'Université']
FAQ = [
    ("Faut-il installer un logiciel ?", "Non. EcoMaZ s’ouvre dans le navigateur d’un ordinateur ou d’un téléphone, et s’installe en un toucher comme une application sur l’écran d’accueil (« Télécharger l’application »)."),
    ("Que se passe-t-il quand internet coupe ?", "L’application s’ouvre quand même et garde vos saisies sur l’appareil ; elles sont envoyées automatiquement dès que la connexion revient."),
    ("Qui voit les données de mon école ?", "Seules les personnes de votre école, chacune selon son rôle (direction, secrétariat, enseignant, parent, portier). Une autre école ne peut techniquement pas les voir."),
    ("Comment les parents se connectent-ils ?", "L’école envoie à chaque famille son lien personnel par WhatsApp (ou un coupon papier avec QR code). Papa et Maman se connectent avec leur compte Google et arrivent directement dans leur espace, déjà reliés à leurs enfants."),
    ("Que comprend l’entretien technique ?", "L’hébergement de l’application et de vos données, les sauvegardes, toutes les mises à jour et nouveautés, et l’assistance."),
]
# Témoignage : None tant que la direction de SUCCESS KIDS ne l'a pas donné
# (jamais de texte inventé). Format : ("La citation…", "Nom, fonction")
TEMOIGNAGE = None

# ---------------------------------------------------------------------------
# Illustrations (SVG originaux, dessinés pour EcoMaZ)
# ---------------------------------------------------------------------------
SCENE_HERO = '''<svg class="scene" viewBox="0 0 600 520" aria-hidden="true" focusable="false">
  <defs>
    <radialGradient id="sh-soleil" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="#3DDC97" stop-opacity=".55"/><stop offset="1" stop-color="#3DDC97" stop-opacity="0"/></radialGradient>
    <linearGradient id="sh-mur" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#E6EBF7"/></linearGradient>
    <linearGradient id="sh-toit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D9643F"/><stop offset="1" stop-color="#B8472B"/></linearGradient>
    <linearGradient id="sh-sol" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1B2C6E"/><stop offset="1" stop-color="#111E50"/></linearGradient>
  </defs>
  <circle cx="470" cy="96" r="96" fill="url(#sh-soleil)"/>
  <circle class="sc-soleil" cx="470" cy="96" r="38" fill="#3DDC97"/>
  <g class="sc-craie" fill="none" stroke="#FFFFFF" stroke-opacity=".28" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">
    <path d="M60 70 l10 -26 l10 26 M64 60 h12"/><path d="M96 44 v26 h9 a6 6 0 0 0 0 -13 h-9 m9 0 a6 6 0 0 0 0 -13 h-9"/><path d="M142 50 a11 11 0 1 0 0 16"/>
    <path d="M300 54 l5 11 l12 1 l-9 8 l3 12 l-11 -6 l-11 6 l3 -12 l-9 -8 l12 -1 z"/>
    <path d="M200 92 h16 m-8 -8 v16 M228 92 h16 M262 86 h14 m-14 10 h14"/>
  </g>
  <ellipse cx="300" cy="430" rx="300" ry="76" fill="url(#sh-sol)"/>
  <ellipse cx="300" cy="414" rx="268" ry="40" fill="#22326B" opacity=".55"/>
  <!-- École -->
  <g class="sc-ecole" transform="translate(-34 26) scale(.9)">
    <rect x="96" y="246" width="300" height="160" rx="10" fill="url(#sh-mur)"/>
    <path d="M78 252 L246 168 L414 252 Z" fill="url(#sh-toit)"/>
    <path d="M78 252 L414 252" stroke="#8F351F" stroke-width="6" stroke-linecap="round"/>
    <circle cx="246" cy="214" r="18" fill="#FFFFFF"/><circle cx="246" cy="214" r="13" fill="#0B1640"/>
    <path d="M246 206 v8 l6 4" stroke="#3DDC97" stroke-width="3" stroke-linecap="round" fill="none"/>
    <rect x="186" y="262" width="120" height="26" rx="8" fill="#0B1640"/>
    <text x="246" y="281" text-anchor="middle" font-family="Nunito, sans-serif" font-weight="900" font-size="15" letter-spacing="3" fill="#3DDC97">ÉCOLE</text>
    <g fill="#0B1640"><rect x="118" y="300" width="44" height="40" rx="6"/><rect x="176" y="300" width="44" height="40" rx="6"/><rect x="272" y="300" width="44" height="40" rx="6"/><rect x="330" y="300" width="44" height="40" rx="6"/></g>
    <g stroke="#3DDC97" stroke-width="3" opacity=".9"><path d="M140 300 v40 M118 320 h44 M198 300 v40 M176 320 h44 M294 300 v40 M272 320 h44 M352 300 v40 M330 320 h44"/></g>
    <rect x="226" y="330" width="40" height="76" rx="6" fill="#1B2C6E"/><circle cx="258" cy="370" r="3" fill="#3DDC97"/>
    <path d="M412 252 V 150" stroke="#C6CEEA" stroke-width="4" stroke-linecap="round"/>
    <path class="sc-drapeau" d="M414 152 h34 l-8 10 l8 10 h-34 z" fill="#3DDC97"/>
  </g>
  <!-- Flamboyant -->
  <g class="sc-arbre">
    <path d="M520 410 C 516 360 512 330 498 304 M512 350 C 530 330 548 322 566 318 M506 330 C 486 318 470 314 452 316" stroke="#6B3F2A" stroke-width="12" stroke-linecap="round" fill="none"/>
    <g class="sc-feuillage">
      <ellipse cx="508" cy="294" rx="92" ry="40" fill="#C8432A"/>
      <ellipse cx="470" cy="300" rx="54" ry="28" fill="#E4572E"/>
      <ellipse cx="552" cy="300" rx="52" ry="26" fill="#E4572E"/>
      <ellipse cx="512" cy="276" rx="60" ry="26" fill="#F2774A"/>
      <g fill="#FFB38A"><circle cx="470" cy="286" r="4"/><circle cx="500" cy="270" r="3.5"/><circle cx="536" cy="282" r="4"/><circle cx="560" cy="296" r="3"/><circle cx="450" cy="302" r="3"/><circle cx="520" cy="300" r="3.5"/><circle cx="488" cy="306" r="3"/></g>
      <g fill="#2E8B57"><ellipse cx="438" cy="292" rx="12" ry="5" transform="rotate(-20 438 292)"/><ellipse cx="580" cy="286" rx="12" ry="5" transform="rotate(25 580 286)"/></g>
    </g>
    <g class="sc-petales" fill="#F2774A"><circle cx="470" cy="360" r="3"/><circle cx="540" cy="380" r="2.5"/><circle cx="500" cy="396" r="3"/></g>
  </g>
  <!-- Portail -->
  <g class="sc-portail" transform="translate(-6 14)">
    <rect x="24" y="322" width="16" height="86" rx="4" fill="#C6CEEA"/><rect x="20" y="314" width="24" height="12" rx="4" fill="#E2E6F0"/>
    <g stroke="#C6CEEA" stroke-width="4" stroke-linecap="round"><path d="M40 340 H 86 M40 396 H 86 M52 340 v56 M64 340 v56 M76 340 v56"/></g>
  </g>
  <!-- Parent et enfant -->
  <g class="sc-famille" transform="translate(-14 14)">
    <circle cx="92" cy="350" r="12" fill="#7A4A32"/>
    <path d="M74 412 c0 -30 8 -46 18 -46 s18 16 18 46 z" fill="#3DDC97"/>
    <path d="M106 384 l14 8" stroke="#7A4A32" stroke-width="6" stroke-linecap="round"/>
    <circle cx="128" cy="374" r="9" fill="#7A4A32"/>
    <path d="M116 412 c0 -20 5 -30 12 -30 s12 10 12 30 z" fill="#F2B84B"/>
    <rect x="134" y="386" width="12" height="16" rx="3" fill="#E4572E"/>
  </g>
</svg>'''

ILLU_TABLEAU = '''<svg class="illu-tableau" viewBox="0 0 320 200" aria-hidden="true" focusable="false">
  <rect x="10" y="10" width="300" height="170" rx="14" fill="#123A2C"/><rect x="10" y="10" width="300" height="170" rx="14" fill="none" stroke="#8B5A3C" stroke-width="10"/>
  <g fill="none" stroke="#FFFFFF" stroke-opacity=".85" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">
    <path d="M44 64 l12 12 l24 -28"/><path d="M96 62 h120"/><path d="M44 108 l12 12 l24 -28"/><path d="M96 106 h96"/><path d="M44 152 l12 12 l24 -28"/><path d="M96 150 h140"/>
  </g>
  <rect x="210" y="176" width="60" height="8" rx="3" fill="#C6CEEA"/>
</svg>'''

ILLU_BOUCLIER = '''<svg class="illu-bouclier" viewBox="0 0 200 220" aria-hidden="true" focusable="false">
  <path d="M100 12 L178 42 V 106 C 178 156 144 192 100 208 C 56 192 22 156 22 106 V 42 Z" fill="#0B1640"/>
  <path d="M100 30 L162 54 V 106 C 162 146 136 176 100 190 C 64 176 38 146 38 106 V 54 Z" fill="#111E50" stroke="#3DDC97" stroke-width="3"/>
  <rect x="72" y="96" width="56" height="44" rx="10" fill="#3DDC97"/>
  <path d="M82 96 v-12 a18 18 0 0 1 36 0 v12" fill="none" stroke="#3DDC97" stroke-width="8" stroke-linecap="round"/>
  <circle cx="100" cy="116" r="6" fill="#0B1640"/><path d="M100 120 v10" stroke="#0B1640" stroke-width="5" stroke-linecap="round"/>
</svg>'''


def telephone(image, alt, classe=''):
    return (f'<figure class="telephone {classe}"><span class="tel-encoche" aria-hidden="true"></span>'
            f'<img src="images/{image}.webp" width="560" height="1212" alt="{escape(alt)}" loading="lazy" decoding="async"></figure>')


def bloc_temoignage():
    if not TEMOIGNAGE:
        return ''
    citation, auteur = TEMOIGNAGE
    return f'''<section class="section" aria-labelledby="titre-temoignage">
  <div class="conteneur temoignage revele">
    <h2 id="titre-temoignage" class="sr-only">Témoignage</h2>
    <blockquote class="citation">{escape(citation)}</blockquote>
    <p class="auteur">{escape(auteur)}</p>
  </div>
</section>
'''


def page():
    h = []
    a = h.append
    a('''<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>EcoMaZ — Gestion scolaire de la garderie à l'université | Côte d'Ivoire</title>
<link rel="canonical" href="https://vehizohjunior.github.io/ecomaz-app/landing/">
<meta name="description" content="Appel en 20 secondes, parents informés, paiement Mobile Money, comptabilité : EcoMaZ gère votre école de la garderie à l'université. Conçu à Abidjan.">
<meta property="og:type" content="website">
<meta property="og:title" content="EcoMaZ — Gestion scolaire de la garderie à l'université">
<meta property="og:description" content="Appel, parents informés, Mobile Money, comptabilité : EcoMaZ gère votre école. Conçu à Abidjan.">
<meta property="og:url" content="https://vehizohjunior.github.io/ecomaz-app/landing/">
<meta property="og:image" content="https://vehizohjunior.github.io/ecomaz-app/landing/partage.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="EcoMaZ — gestion scolaire, de la garderie à l'université. Conçu à Abidjan.">
<meta name="twitter:card" content="summary_large_image">
<meta property="og:locale" content="fr_FR">
<meta name="theme-color" content="#0B1640">
<link rel="icon" href="../icon-192.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700;800;900&display=swap" rel="stylesheet">
<link rel="stylesheet" href="../ecomaz-tokens.css">
<link rel="stylesheet" href="style.css">
</head>
<body>
<a class="lien-evitement" href="#contenu">Aller au contenu</a>

<header class="nav" id="nav">
  <div class="conteneur nav-ligne">
    <a class="logo" href="#haut" aria-label="EcoMaZ, retour en haut"><span class="logo-e" aria-hidden="true">E</span><span class="logo-nom">EcoMaZ</span></a>
    <nav class="nav-liens" aria-label="Sections">
      <a href="#pour-qui">Pour qui ?</a>
      <a href="#fonctionnalites">Fonctionnalités</a>
      <a href="#tarifs">Tarifs</a>
      <a href="#questions">Questions</a>
    </nav>
    <a class="btn btn-menthe btn-nav" data-cfg-href="whatsapp" href="#contact">Demander une démo</a>
  </div>
</header>

<main id="contenu">
<section class="hero" id="haut">
  <div class="hero-fond" aria-hidden="true"></div>
  <div class="conteneur hero-grille">
    <div class="hero-texte">
      <p class="pilule apparait" style="--d:60ms"><span class="point-vert" aria-hidden="true"></span><span>En service à <strong data-cfg="ecolePilote">SUCCESS KIDS</strong>, Abidjan</span></p>
      <h1 class="apparait" style="--d:140ms">Toute votre école,<br><span class="surligne">dans la poche.</span></h1>
      <p class="hero-para apparait" style="--d:240ms">L’appel, les parents, la scolarité par Mobile Money, la comptabilité et le portail : une seule application, pensée pour les écoles de Côte d’Ivoire, de la garderie à l’université.</p>
      <div class="hero-boutons apparait" style="--d:340ms">
        <a class="btn btn-menthe btn-grand btn-reflet" data-cfg-href="whatsapp" href="#contact">Demander une démo ''' + ico('send') + '''</a>
        <a class="btn btn-contour btn-grand" href="https://vehizohjunior.github.io/ecomaz-demo/" target="_blank" rel="noopener">Essayer l’application</a>
      </div>
      <ul class="hero-atouts apparait" style="--d:440ms">
        <li>''' + ico('check') + '''Rien à installer</li>
        <li>''' + ico('check') + '''Marche même sans internet</li>
        <li>''' + ico('check') + '''Données protégées</li>
      </ul>
    </div>
    <div class="hero-visuel apparait" style="--d:200ms">
      ''' + SCENE_HERO + '''
      ''' + telephone('enseignant-appel', "Écran de l’appel d’une classe dans EcoMaZ", 'tel-arriere flotte-lent') + '''
      ''' + telephone('parent-accueil', "Accueil de la console parent dans EcoMaZ", 'tel-avant flotte') + '''
      <div class="puce-flottante puce-1" aria-hidden="true">''' + ico('circle-check') + '''<span><b>Appel validé · CP1</b><small>8 présents · 7h58</small></span></div>
      <div class="puce-flottante puce-2" aria-hidden="true">''' + ico('door-open') + '''<span><b>Papa de Boris est au portail</b><small>L’enseignant est prévenu</small></span></div>
      <div class="puce-flottante puce-3" aria-hidden="true">''' + ico('wallet') + '''<span><b>Scolarité reçue</b><small>Mobile Money · reçu envoyé</small></span></div>
    </div>
  </div>
  <svg class="hero-vague" viewBox="0 0 1440 80" preserveAspectRatio="none" aria-hidden="true"><path d="M0 40 C 240 90 480 0 720 30 C 960 60 1200 10 1440 40 V 80 H 0 Z" fill="var(--em-bg)"/></svg>
</section>

<div class="bandeau" aria-label="Niveaux couverts">
  <div class="bandeau-piste">''')
    liste = ''.join(f'<span>{n}</span>' for n in NIVEAUX)
    a(f'<div class="bandeau-lot">{liste}</div><div class="bandeau-lot" aria-hidden="true">{liste}</div>')
    a('''</div>
</div>

<section class="section" id="pour-qui" aria-labelledby="titre-pour-qui">
  <div class="conteneur">
    <p class="sur-titre">Pour qui ?</p>
    <h2 id="titre-pour-qui">Une application pour chaque personne de l’école.</h2>
    <p class="intro">Chacun a son espace, avec seulement ce qui le concerne. Touchez un rôle pour voir son écran.</p>
    <div class="roles">
      <div class="roles-onglets" role="tablist" aria-label="Rôles">''')
    for i, (cle, nom, icone, _img, _t, _l) in enumerate(ROLES):
        a(f'''
        <button type="button" class="role-onglet" role="tab" id="onglet-{cle}" aria-controls="panneau-{cle}" aria-selected="{'true' if i == 0 else 'false'}" tabindex="{0 if i == 0 else -1}">{ico(icone)}<span>{nom}</span></button>''')
    a('''
      </div>''')
    for i, (cle, nom, _icone, image, titre, lignes) in enumerate(ROLES):
        puces = ''.join(f'<li>{ico("check")}{escape(l)}</li>' for l in lignes)
        a(f'''
      <div class="role-panneau" role="tabpanel" id="panneau-{cle}" aria-labelledby="onglet-{cle}"{'' if i == 0 else ' hidden'}>
        <div class="role-texte">
          <p class="role-nom">{nom}</p>
          <h3>{titre}</h3>
          <ul class="coches">{puces}</ul>
        </div>
        <div class="role-ecran">{telephone(image, f"Écran {nom.lower()} dans EcoMaZ")}</div>
      </div>''')
    a('''
    </div>
  </div>
</section>

<section class="section section--douce" id="fonctionnalites" aria-labelledby="titre-fonctions">
  <div class="conteneur">
    <p class="sur-titre">Tout en un</p>
    <h2 id="titre-fonctions">Ce qui prenait des heures se fait en quelques gestes.</h2>
    <div class="grille-fonctions">''')
    for nom, couleur, titre, texte in FONCTIONS:
        a(f'''
      <article class="carte-fonction revele">
        <span class="pastille pastille--{couleur}">{ico(nom)}</span>
        <h3>{titre}</h3>
        <p>{texte}</p>
      </article>''')
    a('''
    </div>
  </div>
</section>

<section class="section" aria-labelledby="titre-journee">
  <div class="conteneur">
    <p class="sur-titre">Une journée avec EcoMaZ</p>
    <h2 id="titre-journee">Du portail au bulletin, tout s’enchaîne.</h2>
    <ol class="journee">''')
    for heure, titre, texte, icone in JOURNEE:
        a(f'''
      <li class="moment revele"><span class="moment-ic">{ico(icone)}</span><span class="moment-heure">{heure}</span><h3>{titre}</h3><p>{texte}</p></li>''')
    a('''
    </ol>
  </div>
</section>

<section class="section" id="donnees" aria-labelledby="titre-donnees">
  <div class="conteneur">
    <div class="carte-donnees revele">
      ''' + ILLU_BOUCLIER + '''
      <div>
        <h2 id="titre-donnees">Vos données restent les vôtres.</h2>
        <p>Chaque école est cloisonnée au niveau même de la base de données : une autre école ne peut techniquement pas voir vos élèves, vos notes ou vos comptes. EcoMaZ héberge, sauvegarde et protège ces données pour vous, sans jamais les vendre ni les utiliser à d’autres fins.</p>
        <ul class="coches coches--clair">
          <li>''' + ico('check') + '''Cloisonnement strict entre les écoles</li>
          <li>''' + ico('check') + '''Accès personnel, selon le rôle de chacun</li>
          <li>''' + ico('check') + '''Aucune revente, aucune publicité</li>
        </ul>
      </div>
    </div>
  </div>
</section>

''' + bloc_temoignage() + '''<section class="section section--douce" id="tarifs" aria-labelledby="titre-tarifs">
  <div class="conteneur">
    <p class="sur-titre">Tarifs</p>
    <h2 id="titre-tarifs">Un prix clair, sans surprise.</h2>
    <div class="grille-tarifs">
      <article class="carte-tarif revele">
        <span class="pastille pastille--or">''' + ico('wrench') + '''</span>
        <h3>Installation</h3>
        <p class="prix">200 000 <span>F CFA</span></p>
        <p class="tarif-note">Paiement unique.</p>
        <ul class="coches">
          <li>''' + ico('check') + '''Mise en place de l’application</li>
          <li>''' + ico('check') + '''Paramétrage de votre école (classes, frais, personnel)</li>
          <li>''' + ico('check') + '''Prise en main avec votre équipe</li>
        </ul>
      </article>
      <article class="carte-tarif carte-tarif--forte revele">
        <span class="pastille pastille--menthe">''' + ico('shield') + '''</span>
        <h3>Entretien technique</h3>
        <p class="prix">50 000 <span>F CFA / an</span></p>
        <p class="tarif-note">Tout compris, toute l’année.</p>
        <ul class="coches coches--clair">
          <li>''' + ico('check') + '''Hébergement et sauvegardes</li>
          <li>''' + ico('check') + '''Mises à jour et nouveautés</li>
          <li>''' + ico('check') + '''Assistance</li>
        </ul>
      </article>
    </div>
  </div>
</section>

<section class="section" id="questions" aria-labelledby="titre-faq">
  <div class="conteneur conteneur--etroit">
    <p class="sur-titre">Questions</p>
    <h2 id="titre-faq">Vos questions, nos réponses.</h2>
    <div class="faq">''')
    for i, (q, r) in enumerate(FAQ):
        a(f'''
      <div class="faq-item">
        <h3><button type="button" class="faq-q" aria-expanded="false" aria-controls="faq-r{i}" id="faq-q{i}">{q}{ico('chevron-down', 'ico faq-chevron')}</button></h3>
        <div class="faq-r" id="faq-r{i}" role="region" aria-labelledby="faq-q{i}"><div><p>{r}</p></div></div>
      </div>''')
    a('''
    </div>
  </div>
</section>

<section class="section" id="contact" aria-labelledby="titre-contact">
  <div class="conteneur">
    <div class="appel-final revele">
      <div class="appel-texte">
        <h2 id="titre-contact">Voyez EcoMaZ fonctionner dans votre école.</h2>
        <p>Une démonstration sur vos propres classes, sans engagement.</p>
        <div class="hero-boutons">
          <a class="btn btn-menthe btn-grand" data-cfg-href="whatsapp" href="#">''' + ico('send') + '''Écrire sur WhatsApp</a>
          <a class="btn btn-contour btn-grand" data-cfg-href="telephone" href="#">Appeler</a>
        </div>
      </div>
      ''' + ILLU_TABLEAU + '''
    </div>
  </div>
</section>
</main>

<footer class="pied">
  <div class="conteneur pied-grille">
    <div><p class="pied-nom"><span class="logo-e" aria-hidden="true">E</span>EcoMaZ</p><p>Gestion scolaire conçue à <span data-cfg="ville">Abidjan, Côte d’Ivoire</span>.</p></div>
    <ul class="pied-contacts">
      <li>Téléphone : <a data-cfg-href="telephone" data-cfg="telephoneAffiche" href="#">+225 05 44 15 61 26</a></li>
      <li>WhatsApp : <a data-cfg-href="whatsapp" data-cfg="whatsappAffiche" href="#">+225 07 49 66 06 43</a></li>
      <li>E-mail : <a data-cfg-href="email" data-cfg="email" href="#">zohjunior@gmail.com</a></li>
    </ul>
  </div>
  <div class="conteneur pied-legal"><a href="../confidentialite.html">Confidentialité</a> · <a href="../conditions.html">Conditions d’utilisation</a></div>
</footer>

<script src="site-config.js"></script>
<script src="script.js"></script>
</body>
</html>
''')
    return ''.join(h)


if __name__ == '__main__':
    os.makedirs(os.path.join(RACINE, 'landing'), exist_ok=True)
    with open(os.path.join(RACINE, 'landing', 'index.html'), 'w', encoding='utf-8') as f:
        f.write(page())
    print('landing/index.html écrit')
