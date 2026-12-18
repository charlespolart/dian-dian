# Sons de l'app : source et licence

Dix-huit moments (`SoundCue` dans `lib/services/audio_service.dart`), un
fichier par moment dans `assets/sounds/`, wav PCM 16 bits mono 44,1 kHz,
silence de tête rogné, de 35 ms (`drag_hover`) à 170 ms (`tracker_create`).
Tout est produit par `python3 tools/sounds/build.py` (palette
`light_palette` par défaut, numpy seulement).

Le niveau de chaque son n'est pas une crête mais ce que l'oreille en reçoit
(`LOUD_DB` dans la palette : pondération A, les 50 ms les plus forts), les
moments les plus fréquents étant les plus discrets : −32 pour `press`, −33
pour `drag_hover`, de −27 à −28,5 pour `select` et les flèches, −23,4 pour
`dot_fill`, −19,3 pour `tracker_create`. Mesurés de la même façon, le clic
de clavier d'iOS est à −29 et son « message envoyé » à −20. Chaque son est
réglé pour être entendu aussi fort que le même son du jeu rond (sonie de
Zwicker, mesurée avec MoSQITo), soit environ deux fois moins fort que les
bulles de la 2.0.0.

## Synthèse, propre à l'app

`tools/sounds/light_palette.py` (retenu le 2026-12-18), une seule chose :
une bulle. Un son est une bulle, deux pour ce qui est créé (une légende, un
tracker). Une bulle est un sinus pur, sans harmonique, sans écho et sans
accord, qui part en 2,5 ms et sonne une dizaine de périodes pendant que sa
hauteur parcourt environ 8 demi-tons : vers le haut pour ce qui s'ouvre,
s'ajoute ou avance, vers le bas pour ce qui se ferme, s'efface ou recule.
Ce qui distingue les sons est la taille de la bulle (plus grave, elle
sonne plus longtemps) et son sens. La bulle du point est à 740 Hz ; le
bouton, le son le plus entendu, est juste au-dessus, plus court et
moins mobile ; un panneau, un pop-up et un tracker s'ouvrent un demi-ton plus
bas chacun, sans descendre là où le haut-parleur d'un téléphone ne rend
presque plus rien. Une bulle qui descend sonne plus court que celle qui
monte. Un seul son par moment, jamais deux superposés. Aucune licence
tierce, aucun bruit : les mêmes fichiers à chaque construction.

Le modèle est la bulle mesurée sur des fichiers de référence, et les règles
viennent de `docs/research/reports/Outils pour générer des bruitages.md`
(notes dans `docs/research/notes/Outils pour générer des bruitages/`).
Charles a écouté sept voix de cette bulle sur une page, en a gardé deux,
puis a choisi la plus grave (« grosse » dans la palette). L'autre reste en
profil (`--profile bulle`, la bulle du modèle, à 988 Hz) ; les cinq
écartées sont dans l'historique git.

Les ensembles précédents sont gardés à côté, fichiers compris, et
`build.py` les reconstruit à l'identique :

- `round_palette.py`, dans `tools/sounds/aside/round/` (retenu le
  2026-12-15, jamais sorti : des notes rondes à deux harmoniques, un départ
  qui gonfle, un glissé lent ; entendu dans l'app, Charles l'a aimé
  « moyen ») ;
- `bubble_palette.py`, dans `tools/sounds/aside/bubble/` (retenu le
  2026-10-29, celui de l'app jusqu'à la 2.0.0 : des bulles qui montaient
  d'une octave en quelques millisecondes, trois pour ouvrir un tracker) ;
- `cute_palette.py`, dans `tools/sounds/aside/cute/` (clics en bois,
  marimba, cloche, souffle, puis bulles).

`python3 tools/sounds/build.py round_palette --out tools/sounds/aside/round`
reconstruit le premier, et de même pour les autres. Sans `--out`, le script
écrit dans les fichiers de l'app.

## Écartées (essais sur l'appareil, 2026-10-23)

Six palettes ont été comparées avant ces ensembles, par un sélecteur qui
n'existait qu'en debug et a été retiré : `paper` et `pop` (Mixkit),
`interface` (Kenney, CC0), `pixel` (ondes carrées), `soft` et ses variantes
`softer`, `lighter`, `gentle` (bulles sinusoïdales), et une première `cute`
à plings d'onde triangulaire. Toutes sont dans l'historique git, tables
d'identifiants Mixkit comprises.
