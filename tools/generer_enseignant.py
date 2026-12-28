"""Construit enseignant.html (application « EcoMaZ-ENSEIGNANTS <école> ») et
comptable.html (application « EcoMaZ-COMPTABILITÉ <école> », 27/12/2026) à
partir de index.html : même écran que le personnel, mais réservé à un seul
rôle, avec inscription par Google (la direction valide). À relancer après
chaque modification de index.html.
Usage : python tools/generer_enseignant.py
"""
import os

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = open(os.path.join(RACINE, 'index.html'), encoding='utf-8', newline='').read()
NL = '\r\n' if '\r\n' in SOURCE else '\n'

D_PERSO = 'Connexion à EcoMaZ pour la direction, le secrétariat et la fondation : élèves, présences, notes, comptabilité et familles.'
ESPACES = {
    'enseignant': {
        'titre': 'EcoMaZ — Espace Enseignant',
        'description': 'L’application des enseignants : appel, cahier de textes, notes, emploi du temps et pointage depuis l’école.',
    },
    'comptable': {
        'titre': 'EcoMaZ — Comptabilité',
        'description': 'L’application de la comptabilité de l’école : encaissements, dépenses, salaires, reçus et rapports financiers.',
    },
}


def construire(espace, conf):
    s = SOURCE.replace('\r\n', '\n')

    def rep(a, b):
        nonlocal s
        assert s.count(a) == 1, a[:70]
        s = s.replace(a, b)

    rep('<title id="pageTitle">EcoMaZ — Gestion Scolaire</title>', f'<title id="pageTitle">{conf["titre"]}</title>')
    # Aperçu de partage (WhatsApp…) et description : propres à chaque application
    s = s.replace(f'content="{D_PERSO}"', f'content="{conf["description"]}"')
    rep('<meta property="og:title" content="EcoMaZ — Espace du personnel">', f'<meta property="og:title" content="{conf["titre"]}">')
    rep('<meta property="og:url" content="https://vehizohjunior.github.io/ecomaz-app/">', f'<meta property="og:url" content="https://vehizohjunior.github.io/ecomaz-app/{espace}.html">')
    rep('<link rel="manifest" href="manifest.json">', """<script>
  // Manifeste d'installation servi par le serveur, au nom de l'école
  (function(){
    var e = new URLSearchParams(location.search).get('ecole');
    try{ if(e) localStorage.setItem('ecomaz_ecole_ESPACE', e); else e = localStorage.getItem('ecomaz_ecole_ESPACE'); }catch(_){}
    var l = document.createElement('link'); l.rel = 'manifest';
    l.href = 'https://hvqtsvpkxffseclsfoun.supabase.co/functions/v1/manifeste-application?espace=ESPACE' + (e ? '&ecole=' + encodeURIComponent(e) : '');
    document.head.appendChild(l);
  })();
</script>""".replace('ESPACE', espace))
    rep('<script src="supabase-client.min.js"></script>\n<script src="motion.min.js"></script>',
        f"<script src=\"supabase-client.min.js\"></script>\n<script>window.ESPACE_FIXE='{espace}';</script>\n<script src=\"espace-fixe.min.js\"></script>\n<script src=\"motion.min.js\"></script>")
    rep('<html lang="fr">', '<html lang="fr">\n<!-- Généré par tools/generer_enseignant.py à partir de index.html : ne pas modifier à la main -->')
    open(os.path.join(RACINE, f'{espace}.html'), 'w', encoding='utf-8', newline='').write(s.replace('\n', NL))
    print(f'{espace}.html écrit')


for espace, conf in ESPACES.items():
    construire(espace, conf)
