# Vidéos promotionnelles en série — design

2026-12-13. Recherches : `docs/research/reports/Canaux et concepts de
publicité vidéo.md` (où publier, quels concepts, le payant, le droit, le
calendrier) et `docs/research/reports/Outils pour vidéos publicitaires en
série.md` (capture, montage, son, mascotte, publication). Notes dans
`docs/research/notes/` sous les mêmes titres.

## Pourquoi

Charles, le 13 décembre : « c'est parti pour faire de la pub et faire
connaître l'app », avec des vidéos « générées par IA » publiées sur un compte
TikTok, un compte Instagram, et poussées en pub payante. Il ne veut ni filmer
ni monter.

La demande culmine la semaine du 1er janvier : « year in pixels » pèse en
janvier environ six fois un mois normal, et les jours qui comptent vont du
26 décembre au 7 janvier. Rater cette fenêtre coûte plus cher que rater un
format.

## Ce que Charles a décidé

- **Approche A** (« Approche A, explique », 2026-12-13) : des vidéos simples
  faites à partir de la vraie app, produites en série, publiées sur des
  comptes Dian Dian ; pas de personnes générées par IA ; du payant seulement
  en petit test autour du Nouvel An.
- L'app reste sans SDK publicitaire ni suivi (décision du 2026-12-10, non
  rouverte).

Tout le reste de ce document est ma proposition, à corriger.

## Objectifs

1. Une première publication en ligne au plus tard le **22 décembre**, puis
   une par jour jusqu'au 7 janvier, sur TikTok, Instagram, YouTube Shorts et
   Pinterest.
2. Une chaîne rejouable : une commande refait les captures, une autre rend un
   lot (vidéos, diaporamas, légendes). Refaire une variante d'une vidéo qui
   marche prend quelques minutes, pas une session.
3. Savoir mi-janvier si le canal vaut d'être continué, sans rien ajouter dans
   l'app.

## Hors périmètre

- Personnes générées par IA, voix off, musique de bibliothèque ou générée.
- Vidéos de l'app Android (pas d'émulateur installé).
- Campagnes payantes « à l'installation » sur TikTok ou Meta (elles exigent
  un SDK), et toute campagne dans le gestionnaire de publicités TikTok
  (plancher de 50 $ par jour).
- Accroches en chinois dans le premier lot : aucune des deux polices de
  l'app ne les écrit (Silkscreen n'a pas de chinois, DotGothic16 en manque
  une partie). Elles viendront avec une police pixel chinoise vérifiée.
- Un chat animé (voir « La signature de fin »).
- Créateurs humains rémunérés : complément possible après janvier.

## À ne jamais faire

- Montrer ce que l'app ne fait pas : fausse interface, faux boutons, données
  qu'elle ne pourrait pas produire.
- Promettre un effet sur l'humeur ou la santé.
- Faire dire « j'utilise », « mon année » à quelqu'un qui n'existe pas. Les
  textes parlent de l'app (« one dot a day »), jamais au nom d'un
  utilisateur inventé.
- Utiliser un contenu qui impose une mention IA.
- Avancer l'horloge du Mac ou semer des jours futurs pour fabriquer un
  écran. Une scène ne montre qu'un état qu'un vrai utilisateur peut atteindre
  le jour de la capture.
- Dessiner une imitation de l'écran avec des données inventées. Tout ce qui
  se lit comme l'écran de l'app est une vraie capture.
- Modifier le code de l'app pour les besoins d'une vidéo sans le demander à
  Charles. Le test d'intégration et les scripts marketing suffisent.
- Laisser des essais dans `marketing/out/` (les aperçus vont dans le dossier
  temporaire de la session), ou écrire le mot de passe d'un compte de démo
  dans le dépôt.

## Contraintes vérifiées

- **Capture** : `xcrun simctl io <sim> recordVideo --codec=h264` donne du
  1206×2622, Display P3, sans son, à cadence variable (une image n'est écrite
  que si l'écran change). Mesuré sur une animation système, pas encore sur
  l'app.
- **Montage** : le ffmpeg installé (9.0.2) n'a pas `drawtext`. Le texte est
  dessiné par Pillow en PNG transparent, puis incrusté.
- **Son** : les musiques de TikTok et de Meta sont verrouillées sur leur
  plateforme. Les 18 sons de l'app (`flutter_app/assets/sounds/`) sont
  synthétisés par nos scripts, donc utilisables partout, pub payante
  comprise.
- **Apple** : un cadre d'iPhone doit être celui d'Apple, non modifié ni
  animé, et un zoom n'est permis qu'après un plan de l'appareil entier. Un
  écran d'accueil ne se montre que sans contenu d'app tierce.
- **TikTok** : toute campagne exige un compte ; l'interface officielle de
  publication reste privée pour un outil personnel ; le lien cliquable du
  profil demande 1 000 abonnés ou un compte d'entreprise enregistré.
- **Simulateurs** : l'iPhone 18 Pro est le mien ; ne pas toucher l'iPad Air
  (session de Charles) ; n'en créer aucun.
- **Disque** : 37 Go libres le 13 décembre au soir. Une minute de capture
  pèse environ 20 Mo.

## Approches

Pour le plan d'ensemble, trois voies ont été présentées à Charles :

| Voie | Principe | Pourquoi (non) |
|---|---|---|
| **A. La vraie grille en série** | Vidéos simples tirées de l'app, comptes qui publient, payant minime | **Choisie par Charles.** Les preuves vont au simple et au nombre ; le payant ne se rembourse pas (0,26–0,60 $ de revenu par installation contre 1,78–4 $ de coût) |
| B. Payant d'abord | Comptes vides, campagnes | Sans SDK on n'achète que des clics ; 600 $ par mois au minimum sur TikTok |
| C. Créateurs humains | 5 à 10 petits créateurs de journaling | 138–300 $ la vidéo, 1 à 3 semaines de délai : trop tard pour le Nouvel An |

Pour la fabrication, trois voies ont été comparées :

| Voie | Principe | Pourquoi (non) |
|---|---|---|
| **1. Simulateur + ffmpeg + Pillow** | On filme la vraie app pilotée par test, on monte par script | **Retenue (mon choix).** Rien à installer, l'écran est réel, le dépôt a déjà la moitié du dispositif |
| 2. Remotion | Recréer l'interface en React | Ce ne serait plus la vraie app ; à garder en secours si le texte animé manque |
| 3. Générateurs vidéo | Tout générer | Inventent des boutons, bavent sur le pixel art, imposent la mention IA |

## La chaîne

```text
test d'intégration ──► enregistrements bruts + journal des gestes
   (app réelle, compte de démo)        │
                                       ▼
fiche d'une vidéo ──► rendu ──► fichier maître 1080×1920 + couverture
 (scènes, accroche)   (ffmpeg + Pillow)       │
                                              ▼
                              dossier de publication (fichiers + légendes)
```

### 1. Capture

- Un nouveau test, `flutter_app/integration_test/promo_clips_app_test.dart`,
  sur le modèle de `store_shots_app_test.dart` : backend local sur `:3001`,
  barre d'état à 9:41 pleine.
- **Un compte gratuit, trois trackers au plus** (Humeur, Sommeil, Lecture),
  thème par défaut : c'est ce que voit quelqu'un qui installe l'app. Les
  comptes de démo des stores sont Premium (11 à 15 trackers) et ne servent
  qu'à V11, dont la légende dit « Premium ». Le semis du compte gratuit est
  un nouveau script à côté de `backend/scripts/seed-stats-local.ts`, qui ne
  remplit que jusqu'à la veille, comme lui.
- Les dates à l'écran sont celles du jour de la capture. Une vidéo publiée
  en janvier peut montrer un « aujourd'hui » de décembre dans un gros plan ;
  les recadrages évitent d'afficher une date quand elle n'apporte rien.
- `marketing/shots/shot_server.py` gagne trois routes : démarrer un
  enregistrement, l'arrêter (SIGINT, pour un fichier propre), et noter un
  geste (instant, coordonnées, son joué). Le journal part dans un fichier
  JSON à côté de chaque enregistrement.
- Un lanceur `marketing/shots/run-clips.zsh` sur le modèle de
  `run-shots.zsh`.
- L'accéléré d'une année se fait en images fixes : une capture par étape,
  assemblées ensuite. C'est exact et ça évite la cadence variable.
- Les bruts restent dans `marketing/out/social/raw/` (ignoré par git, mais
  durable : les bruts des captures du store ont été perdus dans un dossier
  temporaire).

Scènes à capturer pour le premier lot : remplir une semaine d'humeur ; une
grille de l'année suivante vide puis son premier point ; l'année qui se
remplit ; trois trackers qui reçoivent chacun leur point ; écrire une note
sur un point ; passer de l'année au mois puis à la semaine ; créer un tracker
depuis un modèle ; l'écran de stats.

### 2. Rendu

- Un paquet Python `marketing/video/` : une fiche par vidéo (scènes,
  recadrage, accroche par langue, dates de publication), un rendu qui
  enchaîne ffmpeg et Pillow.
- Normalisation de chaque brut : cadence constante, fin immobile prolongée,
  couleurs converties en BT.709, recadrage 1080×1920 sans mise à l'échelle
  (les pixels restent exacts). Un gros plan s'agrandit au plus proche voisin.
- Texte : Silkscreen pour l'anglais et le français, à une taille multiple
  entier de son corps, dans la zone commune aux quatre plateformes (x 65–885,
  y 270–1130).
- Son : les sons de l'app replacés aux instants du journal. Pas de musique,
  et c'est un choix (Charles, 2026-12-13 : « que des vidéos sans musique,
  juste avec les bruitages de l'app, voire d'autres bruitages simples
  ajoutés, pour rester chill et super sobre »). Un texte qui apparaît peut
  venir avec un petit son du jeu de l'app (le plus petit, `press`) :
  c'est la ponctuation de la vidéo. Entendu sur V1 et gardé par Charles
  (« son ajouté ok pas mal », 2026-12-13).
- Niveau : les sons de l'app sont ceux du nouveau jeu, plus rond et moins
  fort, que Charles a validé le 2026-12-15 après « les sons ils sont un peu
  brutal, pas assez rond, et un peu trop fort »
  (`flutter_app/docs/SOUNDS.md`). Chaque bande-son est ces fichiers montés
  du même gain, 6,5 dB, pour toutes les vidéos : l'équilibre entre les sons
  est celui de l'app, d'une vidéo à l'autre aussi (avant, chaque bande était
  remontée jusqu'à −1,5 dBFS, si bien qu'un diaporama, qui n'a que le petit
  son des textes, sonnait aussi fort qu'une vidéo). V1 est à −21,5 LUFS,
  contre −15,4 avec les anciens sons : doux à côté de ce qui passe autour,
  et c'est voulu.
- Depuis le 2026-12-18, les sons sont ceux du jeu léger, une bulle par son,
  que Charles a choisi ce jour-là (« mets l'option A ») ; le lot est rendu
  de nouveau avec eux, même gain. Ces bulles sont aussi fortes à l'oreille
  que les sons ronds, son pour son, mais plus brèves et plus pointues en
  crête : la bulle de création, qui clôt chaque vidéo sur la signature,
  dépasse seule le plafond de 1,3 dB, si bien que chaque vidéo est 1,3 dB
  plus bas, toutes pareil. Les vidéos sont entre −18 et −24 LUFS (V1 :
  −23,9), les diaporamas à −31 ; l'image n'a pas changé.
- Plein cadre, sans cadre d'iPhone ni badge App Store : c'est ce qui laisse
  zoomer librement. Un accéléré porte la mention « time-lapse ».
- Fichier maître unique : 1080×1920, H.264 High, 60 images/s constantes,
  AAC 48 kHz, démarrage rapide. Il respecte les limites des quatre
  plateformes.
- Diaporamas : composés par Pillow à partir de **vraies captures** de l'app
  (titre et fond de `marketing/common.py`, mais pas ses cartes dessinées,
  dont les données sont inventées), en 1080×1920 pour TikTok et 1080×1350
  pour Instagram, plus une version vidéo pour YouTube. L'app apparaît dès la
  2e ou 3e image. Une image d'idée sans écran (un titre, quelques points)
  reste permise.

### 3. La signature de fin

J'avais proposé « le chat en signature ». En regardant le dépôt : le chat de
l'icône n'est pas du pixel art, il vient de ChatGPT, Charles le trouve « peu
réussi », et le remplacement de l'icône est mis de côté depuis le
10 décembre. Je ne rouvre pas ce sujet ici.

La fin de chaque vidéo reprend donc le titre que Charles a déjà validé pour
l'en-tête de l'App Store (`marketing/header_page.py`, variante « week ») :
点点 au-dessus de « Dian Dian » sur le papier à points, et la rangée de sept
points d'humeur qui se remplit, le dernier en dernier. L'icône actuelle
figure en petit à côté, pour qu'on la reconnaisse dans le store. Durée :
environ une seconde. Un chat animé attendra la décision sur l'icône.

### 4. Dossier de publication

`marketing/out/social/<date>-<nom>/` contient le fichier vidéo ou les images,
une couverture, et un fichier de légendes par plateforme : légende TikTok,
légende Instagram (5 mots-dièse au plus), titre de Short, titre, description
et lien d'épingle. Un `index.csv` liste le lot avec la date prévue de chaque
publication, comme `pins.csv`.

La couverture d'une vidéo est sa première image. Une légende qui s'y arrête
sur une virgule (« Your 2027 tracker, », que la légende suivante termine) la
perd sur la couverture seulement, à la même taille : dans la grille d'un
profil, une couverture se lit seule (Charles, 2026-12-22). Les textes disent
« iOS », pas « iPhone » : l'app tourne aussi sur iPad (même jour).

Liens : la page du site avec `utm_source` par réseau, ce que le site reporte
déjà sur les boutons des stores. Un seul nom de campagne par réseau, pas par
publication : Apple n'affiche une campagne qu'à partir de 5 téléchargements.

### 5. Publication

Premier lot : Charles publie à la main ou avec les planificateurs gratuits
de chaque réseau, à partir du dossier. Compte TikTok **Business**, compte
Instagram professionnel, chaîne YouTube, le Pinterest existant. Tout en
anglais ; les variantes françaises vont sur le tableau Pinterest français.

Si publier chaque jour pèse trop, deuxième temps : un planificateur agréé
(Buffer, 5 $ par compte et par mois) alimenté par script. Pas avant d'avoir
vu la première semaine.

### 6. Payant

Proposition, que Charles tranche : un plafond de **250 € sur la fenêtre**
(26 décembre – 15 janvier).

- Apple Ads, environ 150 € : mots-clés exacts (« year in pixels », « mood
  tracker », « habit tracker »), États-Unis, Royaume-Uni, Canada, Australie.
- Coups de pouce, environ 100 € : TikTok Promote ou Boost Instagram, 5 à
  10 € par jour, seulement sur une publication qui a déjà décollé seule,
  payés par carte depuis le web, vers la page du site.

### 7. Lecture des résultats

Trois lectures : 2, 9 et 16 janvier. Pour chacune : vues et durée regardée
par publication (statistiques des réseaux), visites du site et appuis sur
les boutons des stores par provenance (`backend/scripts/prod-landing.sql`),
provenance des téléchargements dans App Store Connect, nouveaux comptes par
jour comparés à la moyenne de début décembre
(`backend/scripts/prod-accounts.sql`, hors comptes de test, VIP et internes).
On verra une hausse, pas quelle vidéo a amené quelle installation.

Le 16 janvier : continuer, ajuster ou arrêter.

## Premier lot

Douze vidéos (6 à 12 s prévues ; Charles a trouvé la V1 de 10,9 s « un peu court », elle fait 17 s : viser 12 à 18 s quand la vidéo montre plus d'un écran) et six diaporamas. Accroches en anglais, variante
française pour chacune.

| # | Vidéo | Ce qu'on voit | Accroche |
|---|---|---|---|
| V1 | Un point par jour | Une semaine d'humeur se remplit, puis l'année entière, puis la liste des trackers (17 s) | One dot a day. / Your year in colors. / Track anything. |
| V2 | 365 points vides | La grille 2027 vide, puis le premier point | January 1st. 365 empty dots. |
| V3 | L'année en 8 secondes | La grille se remplit en accéléré | A whole year, one dot a day. |
| V4 | Humeur, sommeil, lecture | Trois trackers, un point chacun | Mood. Sleep. Reading. One dot each. |
| V5 | Une note sur un point | On écrit une note sur le point du jour | Every dot can keep a note. |
| V6 | De l'année à aujourd'hui | Année, mois, semaine | Zoom from your year to today. |
| V7 | Prêt en 10 secondes | Créer un tracker depuis un modèle | Your 2027 tracker, ready in 10 seconds. |
| V8 | 2026 en pixels | La grille 2026 telle qu'elle est le jour de la capture, lent parcours | 2026, in pixels. |
| V9 | Sans les feutres | La grille, texte seul | The year-in-pixels page of your bullet journal, without the markers. |
| V10 | Ni pub ni compte | Remplissage, texte seul | No ads. No account needed. Just dots. |
| V11 | Les chiffres de l'année | L'écran de stats | What 365 days look like in numbers. |
| V12 | Le rituel du soir | Ouvrir l'app, poser le point, fermer : 5 secondes | The 5-second habit. |

| # | Diaporama | Images |
|---|---|---|
| D1 | 5 things worth tracking in 2027 | Accroche, puis cinq modèles de l'app, capturés |
| D2 | How a year in pixels works | Un jour, une couleur ; une semaine ; un an |
| D3 | 12 tracker ideas for 2027 | Douze modèles du catalogue de l'app, capturés |
| D4 | One app, three ways to fill a year | Humeur, sommeil, lecture : la même grille |
| D5 | Your year at a glance | Année, mois, semaine, note d'un jour |
| D6 | New Year reset checklist | Liste, la grille en 3e image |

V2, V7, V8, D1, D3 et D6 sortent entre le 26 décembre et le 3 janvier. Une
fonction Premium montrée (stats de V11) est dite Premium dans la légende.

- **V8** montre la grille remplie jusqu'à la veille de la capture, avec ses
  derniers jours vides : pas de jours semés d'avance. Si une session a lieu
  le 1er janvier ou après, elle est recapturée pleine et republiée.
- **V10** reprend les mots déjà validés pour les fiches des stores (« No
  ads, for everyone », « No account needed to start »). « No tracking » est
  écarté : l'app envoie ses propres événements d'usage, le mot prêterait à
  discussion. V10 ne sort que lorsque la fiche Google Play affiche la 2.0.0
  sans « Contient des annonces ».
- Les diaporamas « papier contre app » et « palettes » de la première liste
  sont retirés : le premier demandait une image de carnet que nous n'avons
  pas (pas d'image générée), le second des couleurs que l'app ne propose pas
  telles quelles.

### Tel que construit (2026-12-13)

Ce qui s'écarte des deux tableaux ci-dessus, et pourquoi. Le détail est
dans `marketing/video/specs.py` (vidéos), `slides.py` (diaporamas) et
`lot.py` (dates et textes des publications).

- **D3** s'appelle « 9 tracker ideas for 2027 » : l'app a neuf modèles, pas
  douze, et le titre suit l'app.
- **V2** finit sur « 364 to go. », **V6** sur « And back. » : une troisième
  phrase là où la dernière partie de la vidéo restait sans texte.
- **V11** dit « The full page is Premium. » à l'image, à la fin, et pas
  seulement dans la légende de la publication : qui regarde sans lire la
  légende le sait aussi. Elle est tournée sur le compte promo passé en
  Premium pour la capture, puis remis en gratuit.
- **V3** dure 16 s (une année remplie à la main en 64 s, montrée six fois
  plus vite) et porte une petite étiquette « time-lapse » tant que l'image
  est accélérée. Le premier jour de chaque mois garde son son.
- **V12** fait 9 s : c'est son idée (« The 5-second habit »).
- **V2 et V7** resserrent le cadre sur le premier point : un point parmi
  365 est trop petit en plan large.
- **Diaporamas** : un titre en grand sur une vraie capture qui sort par le
  bas, puis une capture entière par image sous sa phrase. Deux formats,
  recomposés et non recadrés : 1080×1920 (TikTok) et 1080×1350 (carrousel
  Instagram), plus une vidéo des images pour YouTube et Pinterest (un
  carrousel Pinterest tient cinq images au plus : le diaporama y va en
  épingle vidéo, sa première image en couverture).
- **Français** : pour le tableau Pinterest français seulement. Une vidéo
  en `.mp4`, un diaporama en `.mp4` avec sa couverture ; pas d'images
  Instagram en français.
- **Calendrier** : dix-huit pièces, une par jour du 22 décembre au 8
  janvier. V8 le 31 décembre, V2 le 1er janvier ; V10 en dernier, le 8, et
  seulement si la fiche Google Play est passée à la version sans annonces.
- **Liens** : `utm_campaign=videos-en` ou `videos-fr`, un par réseau
  (`utm_source`), comme les épingles. L'App Store ne voit que le réseau
  (`ct`) : une vidéo sur Pinterest s'y confond avec les épingles, seul
  Google Play voit `videos-en`.

La chaîne aussi s'écarte de ce que disent « Capture », « Rendu » et « La
signature de fin » plus haut :

- **Compte gratuit** : pas de nouveau script. `seed-stats-local.ts` a reçu
  `--free`, `--only=` et `--empty-from=`, et refuse une option inconnue.
- **Accéléré** : filmé d'une traite, l'année remplie à la main dans l'app,
  puis accéléré au rendu. Pas d'images fixes assemblées : la cadence tient.
- **Cadre** : l'écran est réduit à 0,75 (Lanczos) et posé sur le papier à
  points de l'app, prolongé autour ; un gros plan agrandit jusqu'à 1,5. Ce
  n'est donc ni « sans mise à l'échelle » ni au plus proche voisin : la
  vue semaine remplit la hauteur de l'écran, et un recadrage exact perdait
  des jours.
- **Signature de fin** : 1,7 s, pas « environ une seconde » : les sept
  points ont le temps de se remplir.
- **Texte** : un accent sur une capitale et la queue d'une virgule font
  partie du texte ; l'étiquette leur fait de la place.
- **Scènes** : chacune vérifie le compte avant d'enregistrer (ses trackers,
  gratuit ou Premium, pas de trou en fin d'année) et refuse un jour pour
  lequel sa vidéo n'est pas écrite : l'année du lot (2026, puis seule
  `years` rejoue, sur 2026), un dimanche pour `note` et `stills` (la ligne
  d'aujourd'hui est alors la dernière de la semaine, là où V5 cadre).
  `REHEARSAL=1` rejoue une scène n'importe quel jour pour la tester, dans
  un dossier à part.
- **Dates** : le lot va jusqu'au 8 janvier, pas le 7.

## Ordre de construction

1. **Une vidéo d'essai** (V1) de bout en bout, montrée à Charles avant tout
   le reste : c'est elle qui valide l'allure, la taille du texte, la
   signature de fin et le son.
2. Les autres captures, puis le rendu du lot et les diaporamas.
3. Le dossier de publication du premier lot.
4. Le texte promotionnel « 2027 » de l'App Store dans les 4 langues
   (`flutter_app/docs/store-listing/`), qui se change sans nouvelle version.

Chaque vidéo rendue est regardée image par image par moi avant d'être
montrée, et vérifiée par script : dimensions, cadence constante, codec,
présence du son, absence de métadonnées de provenance IA.

## À vérifier dès le début de la construction

- L'enregistrement du simulateur sur l'app réelle est-il fluide ? Sinon,
  repli sur des images fixes assemblées pour les scènes concernées.
- L'app affiche-t-elle la grille 2027 avant le 1er janvier, et laisse-t-elle
  y poser un point ? Sinon V2 montre un tracker neuf de 2026 qui reçoit son
  point du 1er janvier (un jour passé se remplit) et l'accroche reste
  vraie ; aucune modification de l'app pour ça.
- `APPLE_CAMPAIGN_PT` est-il toujours en place en prod ? Le nom de campagne
  par réseau existe déjà (`backend/src/lib/storeLinks.ts`).

## Ce qui dépend de Charles

- Créer les comptes TikTok (Business) et Instagram, et la chaîne YouTube.
- Le plafond du payant (250 € proposés) et le compte Apple Ads.
- Publier à la main, ou passer à un planificateur après la première semaine.
- Dire quand la fiche Google Play est passée à la 2.0.0 sans annonces (pour
  V10), et si une session le 1er janvier est possible (pour refaire V8).
- Une treizième vidéo possible où c'est lui qui parle, en texte seul (« I'm
  a solo dev. I removed every ad from my app. ») : vraie, mais elle l'expose.
  Absente du lot tant qu'il ne la demande pas.
- En Europe, chaque pub affiche au nom de qui elle est diffusée et qui l'a
  payée : son nom peut y apparaître. La recherche n'a pas établi si un nom
  commercial peut le remplacer.

## Trouvé en route

Les épingles anglaises du lot 1 portent des libellés d'humeur que l'app n'a
pas (« Amazing, Great, Good, Okay, Meh » dans `marketing/pinterest/pins.py`,
contre « Great, Good, Okay, Meh, Low » dans le modèle Humeur de l'app ; les
libellés français concordent). Corrigé dans le générateur sur cette branche
(2026-12-13) ; les épingles déjà publiées restent.

## Laissé au constructeur

Le format des fiches, le découpage des scripts, le dessin exact d'un repère
de toucher (ou son absence), les recadrages scène par scène, le texte des
légendes et des mots-dièse, le calendrier jour par jour à l'intérieur des
fenêtres ci-dessus.
