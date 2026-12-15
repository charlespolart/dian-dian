# Sons de l'app : source et licence

Dix-huit moments (`SoundCue` dans `lib/services/audio_service.dart`), un
fichier par moment dans `assets/sounds/`, wav PCM 16 bits mono 44,1 kHz,
silence de tête rogné, ≤ 400 ms sauf `tracker_open` et `tracker_close`
≤ 520 ms, `legend_add` ≤ 480 ms, `tracker_create` ≤ 720 ms. Tout est produit
par `python3 tools/sounds/build.py` (palette `round_palette` par défaut,
numpy seulement).

Le niveau de chaque son n'est pas une crête mais ce que l'oreille en reçoit
(`LOUD_DB` dans la palette : pondération A, les 50 ms les plus forts), les
moments les plus fréquents étant les plus discrets : −31 pour `press`, −32
pour `drag_hover`, −27 pour `select` et les flèches, −23 pour `dot_fill`,
−22 pour `tracker_create`. Mesurés de la même façon, le clic de clavier
d'iOS est à −29 et son « message envoyé » à −20.

## Synthèse, propre à l'app

`tools/sounds/round_palette.py` (retenu le 2026-12-15), une seule famille :
une note ronde, un sinus avec deux harmoniques discrètes qui s'éteignent
avant lui. Elle part en gonflant (7 à 20 ms, jamais d'un coup), glisse
lentement de quelques demi-tons vers la note où elle se pose, et revient à
zéro à sa fin. Elle monte pour ce qui s'ouvre, s'ajoute ou avance, descend
pour ce qui se ferme, s'efface ou recule. Tout est en do majeur
pentatonique, entre sol 3 et sol 4 (mi 3 pour une suppression, do 5 pour la
dernière note d'une création). Ouvrir un tracker est un seul geste, une
note qui gonfle et monte avec un souffle à peine audible dessous ; elle
descend pour le fermer. Créer un tracker : do, sol, do. Les sons graves
portent leurs harmoniques pour que le haut-parleur d'un téléphone les
rende. Un seul son par moment, jamais deux superposés. Aucune licence
tierce. Le générateur de bruit est ressemé par moment : modifier un son ne
change pas les fichiers des autres.

Les règles suivies et leurs sources sont dans
`docs/research/reports/Bruitages satisfaisants pour une app mobile.md`. La
palette garde en profils les deux autres formes essayées pour ouvrir et
fermer un tracker (`--profile breath`, un souffle ; `--profile two`, deux
notes liées).

L'ensemble précédent (`bubble_palette.py`, retenu le 2026-10-29 : des
bulles, un sinus qui montait d'une octave en quelques millisecondes, trois
bulles pour ouvrir un tracker) est gardé dans `tools/sounds/aside/bubble/` ;
`python3 tools/sounds/build.py bubble_palette --out tools/sounds/aside/bubble`
le reconstruit. Celui d'avant (`cute_palette.py` : clics en bois, marimba,
cloche, souffle, puis bulles) est dans `tools/sounds/aside/cute/`, de la
même façon. Sans `--out`, le script écrit dans les fichiers de l'app.

## Écartées (essais sur l'appareil, 2026-10-23)

Six palettes ont été comparées avant ces ensembles, par un sélecteur qui
n'existait qu'en debug et a été retiré : `paper` et `pop` (Mixkit),
`interface` (Kenney, CC0), `pixel` (ondes carrées), `soft` et ses variantes
`softer`, `lighter`, `gentle` (bulles sinusoïdales), et une première `cute`
à plings d'onde triangulaire. Toutes sont dans l'historique git, tables
d'identifiants Mixkit comprises.
