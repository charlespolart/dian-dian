# Pinterest — plan éditorial

Premier canal de communication (décidé le 2026-10-15). Objectif : du trafic
évergreen vers la landing, et donc les stores, à partir des recherches
"year in pixels", "mood tracker", "habit tracker", "bullet journal".
Pinterest est un moteur de recherche visuel : une épingle vit des mois, le
rythme compte plus que le volume.

Langues : anglais (le gros du trafic), français (communauté bullet journal
très active, langue des réponses aux commentaires) et chinois traditionnel
(Taïwan, Hong Kong : audience Pinterest petite, mais les épingles existent
déjà, donc coût nul). Pas de chinois simplifié, Pinterest n'est pas
disponible en Chine continentale.

## Compte et tableaux

Compte Business "Dian Dian" (profil : icône du chat, bio "One dot a day —
year in pixels, mood & habit tracker. Free on iOS & Android.", site
`diandian.overridedev.com`, déjà vérifié). Depuis le 2026-12-22 la page
d'accueil a sa propre adresse, `diandiantracker.com` : les épingles du lot 1
y sont renvoyées. Ce site est revendiqué dans Pinterest depuis ce jour-là
(Paramètres > Lien vers Pinterest > Sites Web ; la balise de vérification de la
page a suffi, le code est le même pour tout le compte) et c'est lui que le
profil affiche. L'ancien reste revendiqué : les épingles du lot 1 pointent
encore vers lui. Le champ « site » du profil ne prend qu'un site revendiqué,
sans paramètre de suivi.

Tableaux (un par intention de recherche, titres = mots-clés) :

| Tableau | Contenu |
|---|---|
| Year in Pixels | épingles "year", exports d'utilisateurs, idées de palettes |
| Mood Tracker Ideas | épingles "mood", palettes d'humeur, légendes types |
| Habit Tracker | épingles "habits", "exercise", "reading" |
| Sleep Tracker | épingles "sleep" |
| Suivi d'humeur & habitudes | toutes les épingles françaises |
| 心情與習慣追蹤 | toutes les épingles en chinois traditionnel |

Les deux derniers étaient prévus avec « (FR) » et « (繁體) » à la fin : sur le
profil ils s'appellent sans (lu sur le profil le 2026-12-22). Les textes des
publications nomment les tableaux tels qu'ils existent.

Descriptions des tableaux : une phrase avec le mot-clé du tableau, "one dot
a day" et "Dian Dian, free on iOS & Android".

## Les épingles

Générées par `marketing/pinterest/pins.py` dans le style de l'app
(1000 × 1500, le format Pinterest), une par thème et par langue, avec
`pins.csv` à côté : titre, description, texte alternatif, mots-clés et lien
de chaque épingle, à coller tels quels.

```bash
python3 marketing/pinterest/pins.py "/Users/charlespolart/Documents/Store captures/Dian Dian/Pinterest"
```

Règles de copie (celles de Pinterest) : titre ≤ 100 caractères avec le
mot-clé principal au début ; description 200–500 caractères, 2 ou 3
mots-clés placés naturellement, pas de liste de hashtags ; texte alternatif
descriptif ; lien vers la landing avec `utm_source=pinterest` et un
`utm_campaign` par épingle (la landing le reporte sur les boutons stores,
voir "Mesure").

Thèmes étiquetés (le champ « Thèmes étiquetés » du créateur d'épingle) :
ce sont des nœuds de la taxonomie d'intérêts Pinterest, invisibles pour les
lecteurs mais utilisés pour la distribution dans le feed. Le sélecteur ne
prend que des noms existants, et sur ce compte il les liste en français :
un nom anglais ne trouve rien (vu le 2026-12-22 : « Bullet Journal » ne donne
aucun résultat, « Journal à Bulles » est l'entrée). Ils se choisissent à la
création de l'épingle : le panneau « Modifier » d'une épingle publiée n'a pas
ce champ (les deux premières épingles vidéo, parties sans thèmes, ont été
supprimées et republiées ce jour-là). La liste
publiée par Pinterest pour les annonceurs (sous-ensemble du même arbre,
3 400 entrées) est la Google Sheet liée depuis l'aide du bulk editor
(`help.pinterest.com/en/business/article/use-the-bulk-editor`, lien
« Interest targeting »), copie dans `pinterest-interests.csv` à côté des
épingles. Par thème :

| Thème | Thèmes étiquetés |
|---|---|
| mood | Bullet Journal, Daily Routine, Lifestyle, Health |
| sleep | Sleep, Night Routine, Daily Routine, Bullet Journal |
| exercise | Fitness and Exercises, Exercise Plan, 30 Day Workout Challenge, Daily Routine |
| reading | Reading, Books To Read, Book, Bullet Journal |
| habits | Daily Routine, Lifestyle, Bullet Journal, Study Planner |
| year | Bullet Journal, Daily Routine, Lifestyle, DIY Stationery |

Le tableau ci-dessus vient de la liste des annonceurs, en anglais. Les
entrées que le sélecteur propose réellement (relevées le 2026-12-22), par
tableau, sont celles que `marketing/video/publish.py` écrit dans chaque
`pinterest.txt` (TOPICS) :

| Tableau | Thèmes étiquetés (intitulés du sélecteur) |
|---|---|
| Year in Pixels | Journal à Bulles, Idées de Journal, Planificateur Personnel, Papeterie |
| Mood Tracker Ideas | Journal à Bulles, Idées de Journal, Développement Personnel, Développement Émotionnel |
| Habit Tracker | Journal à Bulles, Planificateur Personnel, Gestion du Temps, Développement Personnel |
| Sleep Tracker | Rituel de Sommeil, Dormir, Routine de Nuit, Journal à Bulles |

Les épingles françaises prennent les thèmes du tableau anglais de leur
publication. Cherchés sans résultat utile : routine quotidienne, habitudes,
humeur, santé mentale (seulement « Citations sur la Santé Mentale »), style de
vie seul (« Un Style de Vie Équilibré », « Style de Vie Heureux » existent).
Existent aussi : Agenda, Organisation Personnelle, Objectifs, Routine du
Matin, Bien-être Naturel, Pixel Art.

Thèmes v1 : mood, sleep, exercise, reading, habits, year (18 épingles).
Thèmes à ajouter ensuite : water, meditation, study, period, "12 things to
track in 2027" (épingle liste), palettes de couleurs (épingle "5 palettes
pour un mood tracker"), avant/après (grille vide → grille pleine).

### Libellés des cartes et modèles de l'app (2026-12-13)

Les cartes des épingles sont dessinées, avec leurs propres légendes. Celle de
l'humeur reprend maintenant les libellés du modèle Humeur de l'app (l'anglais
disait « Amazing, Great, Good, Okay, Meh », le chinois « 不錯, 普通 » ; l'app
dit « Great, Good, Okay, Meh, Low » et « 還行, 一般 »). Les épingles déjà
publiées restent telles quelles.

Les quatre autres thèmes (sommeil, sport, lecture, habitudes) ont des
légendes qui ne sont pas celles des modèles de l'app : « 8h+ … <5h » contre
« 9 h or more … 5 h or less », des sports contre « Workout, A little, Rest,
Sick », des pages contre des durées, cinq niveaux d'habitude contre quatre.
Ce n'est pas faux (l'app laisse créer ses propres légendes), mais quelqu'un
qui installe l'app ne retrouve pas la carte de l'épingle. À trancher avant le
prochain lot : garder ces légendes d'idée, ou reprendre celles des modèles.

## Rythme

- Semaine 1 : créer le compte et les tableaux, publier 6 épingles anglaises
  (une par thème), 3 françaises (mood, year, habits) et 2 en chinois
  traditionnel (mood, year), étalées sur la semaine avec "Publier à une
  date ultérieure".
- Ensuite : 3 à 5 épingles par semaine, programmées d'avance dans Pinterest
  (bouton "Publier à une date"), en alternant thèmes et langues. Une même
  image peut être réépinglée sur un second tableau pertinent deux semaines
  plus tard.
- Tous les mois : régénérer un lot avec de nouvelles palettes (changer les
  `seed`) et de nouveaux thèmes, 10 à 15 épingles.
- Les effets arrivent à 2–3 mois ; ne rien juger avant 8 semaines.

## Contenu d'utilisateurs (le vrai levier)

L'export PNG de l'app est déjà une image de tracker avec titre, légendes,
stats et "点点 Dian Dian". Prochaine évolution de l'app (1.3.x) : le rendre
directement épinglable — format 2:3, le chat, un lien court — et proposer
"Partager sur Pinterest" dans la feuille de partage. Chaque utilisateur qui
partage son année devient une épingle de plus vers la landing.

## Mesure

- Pinterest Analytics : impressions, enregistrements, clics sortants par
  épingle (les enregistrements sont le signal le plus fiable).
- Landing : les liens d'épingles portent `utm_source=pinterest&utm_campaign=…` ;
  la landing reporte la campagne sur les boutons stores (lien campagne App
  Store Connect, `referrer` Play), donc les installations attribuées
  apparaissent dans App Store Connect → Analytics → Sources et dans la Play
  Console → Acquisition.
- À regarder toutes les deux semaines : épingles enregistrées, clics,
  installations attribuées, et quel thème/langue marche le mieux pour
  orienter le lot suivant.

## Après Pinterest

Vidéo courte (TikTok / Reels / Shorts) : le remplissage d'une grille en 10 s
est "satisfying" et se fait en capture d'écran, sans visage ni montage. À
instruire : quels outils IA génèrent ces vidéos à partir de captures
(l'app elle-même peut aussi exporter une animation du remplissage).
