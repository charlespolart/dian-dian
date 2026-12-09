# Widgets — design (2026-12-09)

Point 4 de `docs/ROADMAP.md` (engagement, « widgets en dernier »). Une
personne les a demandés par le formulaire de contact le 2026-12-08 ; Charles
a répondu oui, à discuter une fois tous les lots de la release unique
construits (fait : master 27f25d6). Maquettes du 2026-12-09 :
https://claude.ai/artifact/VdYChGARsQ6MSNZCBFyPXs (six widgets, taille réelle
d'iPhone, aux couleurs des thèmes).

Charles a validé le 2026-12-09 (« go ») la recommandation faite sur ces
maquettes : **un premier lot de cinq widgets qui ne font que montrer (1, 2,
3, 4 et 6), puis le widget 5, « Colorier sans ouvrir », dans un lot à lui**.
Puis, le même jour : **gratuits, et dans la release en cours** (fin du
document).
**Lot 1 construit, relu et fusionné le 2026-12-09** (plan
`docs/superpowers/plans/2026-12-09-widgets-lot1.md`, master 2b8eecb) ;
le lot 2 a son spec, `docs/superpowers/specs/2026-12-09-widgets-lot2-design.md`, construit le même jour (plan `docs/superpowers/plans/2026-12-09-widgets-lot2.md`). Ce qui diffère du texte ci-dessous, décidé au plan : sur
Android, des widgets classiques dessinés en une image (pas Glance, qui
n'affiche pas les polices de l'app) ; les liens par un canal à nous,
`app.mydiandian/widget_links`, le routage des liens par Flutter coupé sur
les deux systèmes ; la mesure compte les sortes de widgets posées (iOS ne
dit pas combien de chaque). Les décisions du constructeur sont à la fin
du plan (« Rulings »).

Le reste de ce document est l'avis de Fable : chaque choix qui n'est pas de
Charles est marqué *(choix de Fable)*. Les principaux (l'approche native,
iOS 17 pour l'extension, le widget 2 sans réglage, Cycle seulement choisi,
la mesure, pas d'astuce) lui ont été présentés le 2026-12-09 avec ses deux
questions ; il n'en a rouvert aucun.

## Objectif

Faire revenir les gens chaque jour sans notification de plus. Un widget
montre, à chaque déverrouillage du téléphone, le point du jour et la grille
qui se remplit ; il rappelle sans rien envoyer, et un toucher ouvre l'app à
l'endroit voulu. C'est aussi la forme la plus visible de Dian Dian hors de
l'app : la grille de l'année sur l'écran d'accueil.

## Objectifs, non-objectifs, anti-objectifs

Objectifs :
- Cinq widgets (lot 1) sur iPhone et Android, aux couleurs du thème choisi
  dans l'app, avec ses deux polices (Silkscreen, DotGothic16).
- Exacts : les jours qu'un widget montre sont ceux de l'app sur ce
  téléphone (pas ses prévisions, voir plus bas), et le jour change à minuit
  sans ouvrir l'app.
- Un toucher ouvre l'app au bon endroit (tracker, vue Mois, année).

Non-objectifs (lot 1) :
- Colorier depuis le widget (lot 2).
- Les widgets « série » et « avatar » : la série globale et les avatars
  n'existent pas encore (ROADMAP §4) ; ils viendront avec eux.
- iPad « très grand », Apple Watch, widgets de l'écran verrouillé sur
  Android (il n'y en a pas sur téléphone).
- Une mise à jour poussée par le serveur : un jour colorié sur un autre
  appareil n'apparaît qu'après une synchro de ce téléphone (à l'ouverture de
  l'app), comme dans l'app.

Anti-objectifs :
- Un widget qui culpabilise : aucun « Vous avez oublié », aucune série en
  danger, aucun rouge. « À colorier » est un fait, pas un reproche (mêmes
  règles que les textes des rappels).
- Un widget qui ment : une date d'hier, un jour colorié qui n'apparaît pas
  après une saisie dans l'app, un tracker supprimé encore affiché.
- Un nom de tracker ou une couleur sur l'écran verrouillé (widget 6).
- Un tracker Cycle montré sans que la personne l'ait choisi.

## Contraintes

- App Flutter 3.47.5, iOS 15.0 minimum, Android minSdk 24 (celui de
  Flutter), AGP 9.1.1, Kotlin 2.4.0 (chantier 3). Signature iOS
  automatique, équipe MKW79AHB7A, identifiant `app.mydiandian`.
- Les données sont dans une base SQLite par compte, dans le dossier privé de
  l'app (`local_store.dart`) : un widget ne peut pas la lire. L'app doit lui
  écrire un résumé dans un espace partagé.
- Un widget n'exécute pas de Flutter : il se dessine en code natif (SwiftUI
  sur iPhone, Android à part). Les deux affichages sont à écrire et à tester.
- Glance (Android) n'affiche pas de police embarquée (seulement les familles
  du système) : le texte aux polices de l'app doit y être dessiné en image.
- iOS limite les rafraîchissements d'un widget : il se redessine quand l'app
  le demande et aux dates prévues dans sa chronologie (minuit).
- Quatre langues (fr, en, zh-CN, zh-TW) ; le chinois de l'app ne dit jamais
  您 ; le français met ` ` avant « : ».
- Toute donnée nouvelle va au registre (`docs/REGISTRE.md`) et, si besoin, à
  la politique de confidentialité.
- Pas de VIP, jamais : aucun code des widgets ne lit le drapeau VIP.

## Approches

1. **Widgets natifs, l'app écrit un résumé** *(retenue, choix de Fable)*.
   L'app écrit un résumé JSON (trackers, jours de l'année, couleurs du thème,
   mots dans la langue de l'app) dans l'espace partagé, par le plugin
   `home_widget` (0.9.x). SwiftUI (WidgetKit) et Android (au plan : widgets classiques, voir « Android ») le lisent
   et dessinent. Net à toutes les tailles ; le jour change à minuit sans
   l'app ; VoiceOver et TalkBack lisent du vrai texte ; les modes teinté et
   transparent d'iOS 18 et 26 sont gérés par le système. Coût : deux
   affichages natifs, à tester chacun.
2. **Flutter dessine des images, le natif les affiche.** Un seul dessin en
   Dart (les widgets de l'app, testés en `flutter test`), identique au pixel.
   Mais une image par taille et par appareil ; à minuit, rien ne change tant
   que l'app ne tourne pas (date fausse, « aujourd'hui » décalé), sauf à
   dessiner d'avance plusieurs jours ; les modes teinté et transparent d'iOS
   rendent mal une image ; les zones à toucher sont à poser à la main sur
   l'image ; la mémoire d'un widget est comptée. Écartée : elle casse
   l'exigence « exact, le jour change à minuit ».
3. **Mélange** (structure native, grille en image dessinée par Flutter).
   Les défauts de 2 pour la grille, la complexité de 1 pour le reste.
   Écartée.

## Décisions

### Les widgets du lot 1

| # | Nom | iPhone | Android | Montre |
|---|---|---|---|---|
| 1 | Aujourd'hui | petit | 2×2 | Un tracker : son nom, la date, le point du jour en grand (couleur et libellé de la légende, ou rond pointillé « À colorier »), la semaine lundi–dimanche en petits points, aujourd'hui cerclé, les jours à venir pâles. |
| 2 | Mes trackers | moyen | 4×2 | La date, les initiales des jours ; une ligne par tracker (au plus quatre) : son nom et ses sept points de la semaine. |
| 3 | Le mois | petit | 2×2 | Un tracker : son nom, le mois, la grille du mois en semaines (lundi en premier), aujourd'hui cerclé. |
| 4 | L'année | grand | 4×4 | Un tracker : son nom, l'année, les douze initiales des mois, la grille 12 × 31 de l'app, aujourd'hui cerclé, les jours à venir pâles. |
| 6 | Écran verrouillé | rond et bandeau (iOS seulement) | — | Rond : combien de trackers « tous les jours » sont coloriés aujourd'hui (anneau et « 2/4 »). Bandeau : « DIAN DIAN », « 2 trackers à colorier », un point plein ou creux par tracker. Ni nom, ni couleur. |

Les maquettes font foi pour la disposition ; les tailles Android s'adaptent
(redimensionnables entre la taille indiquée et la suivante) *(choix de
Fable)*.

- **« À colorier »** ne vaut que pour un tracker coloré « tous les jours »
  (ou jamais réglé, compté comme tous les jours, comme dans les stats et les
  rappels). Un tracker « seulement quand ça arrive » sans point aujourd'hui
  montre un point vide ordinaire, jamais le rond pointillé, et n'entre pas
  dans le compte du widget 6.
- **Widget 2** prend les quatre premiers trackers dans l'ordre de la liste
  de l'app, sans les trackers Cycle ni les trackers verrouillés *(choix de
  Fable : pas de réglage, l'ordre se change dans l'app)*. Moins de quatre :
  moins de lignes. Aucun : le message « Créez un tracker dans Dian Dian ».
- **Widget 6** : compte les trackers ouverts « tous les jours », jamais un
  verrouillé ni un Cycle (comme les rappels). Tout colorié → anneau plein et
  « Tout est colorié » ; aucun tracker « tous les jours » → anneau vide et
  « Rien à colorier aujourd'hui » *(choix de Fable)*.
- **Les couleurs** d'un jour sont celles de sa case dans l'app. Les jours
  d'avant la création du tracker sont vides, comme dans la grille.
- **Pas d'estimation** *(choix de Fable)* : l'anneau pointillé des jours
  prévus (tracker « seulement quand ça arrive » avec « estimer », Premium,
  le Cycle par défaut ; `_estimateWindow` de `tracker_screen.dart`)
  n'apparaît dans aucun widget. C'est une prévision de santé, Premium,
  recalculée par l'app à chaque ouverture : figée dans le résumé, elle serait
  fausse le lendemain, et sur l'écran d'accueil elle ressemblerait au rond
  « À colorier ». Les widgets montrent les jours notés, rien d'autre.

### Choisir le tracker (widgets 1, 3, 4)

Par l'appui long, « Modifier le widget » (iPhone) ou l'écran de réglage
ouvert à l'ajout et à la reconfiguration (Android 12 et plus). La liste
offre les trackers ouverts du compte, dans l'ordre de l'app, Cycle compris
(la personne le choisit elle-même), sans les verrouillés. Pas encore choisi,
ou tracker supprimé, verrouillé ou d'un autre compte : le premier tracker
ouvert qui n'est pas un Cycle *(choix de Fable)*.

### Le toucher

| Widget | Ouvre |
|---|---|
| 1 | Aujourd'hui vide et tracker « tous les jours » : le tracker, la fenêtre du jour ouverte, comme au toucher d'un rappel (`_openTodayFor` du shell). Sinon : le tracker, sur l'année, aujourd'hui en vue. *(choix de Fable : « À colorier » est alors à un toucher de la couleur.)* |
| 2 | Une ligne : ce tracker, comme 1. L'en-tête : la liste des trackers. |
| 3 | Le tracker en vue Mois, sur le mois en cours (`startOnMonth`, chantier 8 lot 2). |
| 4 | Le tracker, sur l'année. |
| 6 | L'app, sur la liste des trackers. |

L'app ouverte par un widget passe par le même chemin que les autres
ouvertures (`_navigate` du shell) : écran de verrouillage d'un compte,
accueil d'un compte invisible, fenêtres du jour, tout s'applique comme
d'habitude. Un tracker devenu introuvable ouvre la liste.

### Thème, langue, polices

- Le widget suit **le thème choisi dans l'app** (les sept), pas le mode
  sombre du système : fond = `shell`, bord = `shellBorder`, texte = `text`,
  cercle d'aujourd'hui et pointillés = `accent`, point vide = `dotEmpty`
  bordé de `dotBorder`, jour à venir = `dotEmpty` pâli. Les couleurs voyagent
  dans le résumé : le natif n'a pas de copie des thèmes. Le widget 6 prend
  les couleurs de l'écran verrouillé (le système).
- Le widget parle **la langue de l'app** : tous les mots (initiales des
  jours et des mois, noms courts, « À colorier », « Tout est colorié »,
  messages vides, textes lus par VoiceOver et TalkBack, avec leurs pluriels)
  viennent du résumé, écrits par l'app dans ses quatre langues. Le natif ne
  fait qu'assembler la date du jour à partir d'un modèle fourni (« {w} {d}
  {m} » en français, l'ordre chinois en chinois).
- Polices : Silkscreen pour les noms et les en-têtes, DotGothic16 pour le
  reste, embarquées dans l'extension iPhone ; sur Android, dessinées dans
  l'image du widget. Les caractères chinois absents de DotGothic16
  prennent la police du système, comme dans l'app.

### Le résumé partagé

- Écrit par l'app avec `home_widget` (iPhone : `UserDefaults` de l'App
  Group `group.app.mydiandian` ; Android : préférences de l'app). Un seul
  document JSON versionné : le compte présent ou non, le thème (ses
  couleurs), les mots, et les trackers ouverts dans l'ordre de l'app, chacun
  avec son identifiant, son nom, son type (Cycle ou non), son remplissage,
  sa légende (couleurs et libellés) et ses jours de l'année en cours **et
  des sept derniers jours de l'année d'avant** (la semaine du Nouvel An),
  **et, depuis la relecture finale du lot 2, du mois de janvier de l'année
  d'après** (le widget 5 colorie le jour de l'an avant que l'app soit
  rouverte).
- Récrit, une seconde au plus après le dernier changement : à l'arrivée de
  la copie au démarrage ; à chaque point colorié, effacé ou recoloré ; à
  chaque tracker créé, renommé, supprimé, déplacé, verrouillé ou
  déverrouillé ; au changement de thème ou de langue ; à l'arrivée d'une
  synchro. Après chaque écriture, l'app demande aux widgets de se redessiner.
  Le modèle est `ReminderScheduler`, qui suit déjà pages, jours, Premium et
  langue *(choix de Fable)*.
- **Déconnexion, suppression du compte** : le résumé est effacé ; chaque
  widget montre « Ouvrez Dian Dian » (le toucher ouvre l'app). Connexion à
  un autre compte : le résumé de ce compte remplace l'autre.
- Le natif calcule seul « aujourd'hui » (date locale) : à minuit, la date,
  le point du jour, la semaine et le mois avancent sans l'app. iPhone : une
  entrée de chronologie à chaque minuit local. Android : une mise à jour
  dans le quart d'heure qui suit minuit, sans alarme exacte *(choix de
  Fable)*. Un 1er janvier sans ouverture de l'app : la nouvelle année est
  vide, ce qui est vrai tant que rien n'est colorié ailleurs.

### iPhone

- Une extension WidgetKit `DianDianWidgets`, identifiant
  `app.mydiandian.widgets`, **iOS 17 minimum pour l'extension seule**
  *(choix de Fable)* : l'app reste ouverte à iOS 15 et 16, où les widgets ne
  sont simplement pas proposés. En échange : la configuration moderne
  (`AppIntentConfiguration`, liste des trackers lue dans le résumé),
  `containerBackground`, et le lot 2 (boutons) sans second chemin.
- L'App Group `group.app.mydiandian` sur l'app et l'extension.
- La cible est ajoutée au projet par script (gem `xcodeproj`, présente avec
  CocoaPods), jamais par l'interface d'Xcode, pour que le changement se
  relise dans le dépôt.
- **Étape de Charles, une fois** : au premier archivage, Xcode (signature
  automatique, connecté au compte développeur) enregistre l'App Group et
  l'identifiant de l'extension. Si `make prod-ios` échoue sur la signature,
  ouvrir le projet dans Xcode une fois, onglet « Signing & Capabilities »,
  puis relancer.

### Android

- Widgets classiques (`AppWidgetProvider`, `RemoteViews`) qui montrent une
  image dessinée par l'app avec `Canvas` *(choix de Fable, au plan du
  2026-12-09 ; d'abord Glance)* : Glance n'affiche pas les polices de l'app,
  il aurait fallu dessiner le texte en image de toute façon ; une image
  entière est identique sur toutes les versions d'Android et n'ajoute ni
  Compose ni son compilateur. Un récepteur par widget (1, 2, 3, 4), aperçus
  dans le sélecteur de widgets, redimensionnables, zones à toucher
  transparentes par-dessus l'image (les lignes du widget 2).
- L'écran de choix du tracker est natif, simple (une liste aux couleurs du
  thème), pas un écran Flutter *(choix de Fable : pas de moteur Flutter à
  lancer pour un choix)*.
- Le texte aux polices de l'app est dessiné en image ; les points et les
  grilles aussi si c'est plus simple (une image par widget, à la taille du
  widget).

### Vie privée

- Le résumé est une copie partielle de données déjà sur le téléphone, dans
  un espace réservé à l'app et à son extension ; rien ne part vers le
  serveur. Sur iPhone, l'espace partagé part dans la sauvegarde comme le
  reste de l'app ; sur Android, non : les règles de sauvegarde n'emportent
  que les bases et `FlutterSharedPreferences.xml`, et l'app récrit le résumé
  à la première ouverture après une restauration. Registre, fiche 3 : une ligne de plus (ce que contient le résumé, où, quand
  il est effacé). Politique de confidentialité : à relire, une phrase si
  elle décrit ce qui reste sur le téléphone.
- Un tracker Cycle n'apparaît que dans un widget où la personne l'a choisi
  elle-même ; jamais dans le widget 2, jamais compté dans le widget 6.
- L'écran verrouillé (widget 6) ne montre ni nom ni couleur, quel que soit
  le réglage « Nommer mes trackers » des rappels.
- Un téléphone verrouillé peut aussi montrer les widgets 1 à 4 : StandBy
  (iPhone en charge, à l'horizontale, iOS 17 et plus), et l'affichage du
  jour (balayer l'écran verrouillé vers la droite), selon les réglages de
  la personne — oublié ici, ajouté au lot 2 dans la politique et le
  registre. Leurs noms, libellés
  et points sont marqués `.privacySensitive()` *(choix de Fable)* : le
  système les masque quand il montre un widget sur un téléphone verrouillé,
  selon les réglages de la personne. L'écran d'accueil, lui, ne se voit que
  déverrouillé.

### Accessibilité

Chaque widget se lit comme une phrase, fournie par l'app : « Humeur,
mercredi 9 décembre : Bien » ; « Sport, mercredi 9 décembre : pas encore
colorié » ; « Humeur, décembre : 8 jours coloriés » ; « Humeur, 2026 :
312 jours coloriés » ; « 2 trackers sur 4 coloriés aujourd'hui ». Le
widget 2 : une phrase par ligne. Contrastes : le texte prend `text` du
thème (4,5:1 sur `shell` pour les thèmes clairs vérifiés dans les
maquettes) ; aucune information par la couleur seule hors des points
eux-mêmes (le rond pointillé dit « vide », pas une teinte).

### Les faire connaître

- La release qui les porte les annonce dans « Quoi de neuf »
  (`lib/data/whats_new.dart`) et dans les notes des stores
  (`docs/changelogs/`), quatre langues.
- Pas d'astuce dédiée dans le lot 1 *(choix de Fable : l'astuce montre un
  geste dans l'app ; ajouter un widget se fait hors de l'app, que le
  carnet ne peut pas montrer)*.

## Lot 2 : colorier sans ouvrir (widget 5)

Esquisse, pour que le lot 1 ne ferme aucune porte ; son propre spec avant
d'être construit. iPhone (iOS 17, boutons `AppIntent`) et Android : un
toucher sur une couleur colorie aujourd'hui. Le geste doit entrer dans la
file hors ligne de l'app (`local_store.dart`, chantier 10) comme un point
colorié dans l'app, même app fermée, et ne jamais se perdre ni se doubler
avec un geste fait ailleurs. Pistes : le rappel en arrière-plan de
`home_widget` (Dart lancé sans écran) ou une file d'attente dans le résumé,
vidée par l'app à son ouverture. Le lot 1 garde donc dans le résumé
l'identifiant de chaque légende, et ne suppose nulle part que le widget ne
fait que lire.

## Mesure

*(choix de Fable)* Par les événements existants (fiche 7) :
- une fois par jour, à l'ouverture, les sortes de widgets installées (iOS
  ne dit pas combien de chaque), lues par `home_widget` ;
- `widget.opened` avec la sorte du widget, à chaque ouverture de l'app par
  un widget.
Rien d'autre : ni le tracker choisi, ni son contenu. Question à suivre :
parmi les personnes qui ont un widget, combien reviennent à J7 et J30,
contre celles qui n'en ont pas.

## Laissé au constructeur

- La forme exacte du JSON (compacte : les jours en une chaîne d'indices
  dans la légende, par exemple) et son numéro de version.
- Le schéma des liens d'ouverture et leur branchement dans le shell. Au
  plan : un canal à nous, pas celui de `home_widget`, qui ne connaît pas
  les scènes d'iOS (l'app en a depuis Flutter 3.38) ; le routage
  automatique des liens par Flutter coupé (iOS et Android).
- Le détail du dessin Android (une image par widget, à sa taille).
- Les tests natifs : au minimum, la logique « aujourd'hui, la semaine, le
  mois, l'année » à partir du résumé, en tests unitaires Swift et Kotlin ;
  un rendu en image des vues SwiftUI (`ImageRenderer`) pour la revue
  visuelle sur le simulateur iPhone 18 Pro ; sur Android, le rendu de l'image en test (Robolectric).
- L'ordre des lots du plan.
- Les appels à `home_widget` sans effet là où il n'existe pas (tests,
  plateformes sans widgets).

## Décisions de Charles du 2026-12-09

1. **Gratuits** : tous les widgets, pour tous les comptes (invisibles
   compris), sans Premium. Le code des widgets ne lit pas Premium, sauf à
   travers les trackers verrouillés d'un compte gratuit au-dessus de la
   limite (ils ne sont jamais montrés).
2. **Dans la release unique en cours** : les deux lots (1, puis 5) y
   entrent, avant les essais sur appareil de la fin ; le lot 2 a son propre
   spec avant d'être construit.

## Relecture du 2026-12-09

Relue par un constructeur (sous-agent Opus) qui a lu les maquettes et le
code. Ce qu'il tenait pour vrai l'est : un tracker couvre plusieurs années,
un Cycle est `template == 'cycle'`, les sept thèmes ont les champs nommés,
`startOnMonth` existe, la semaine commence le lundi, les événements portent
le compte (la comparaison J7/J30 est possible). Ses questions, toutes
réglées sans Charles :
1. Les choix de Fable sont-ils arrêtés, iOS 17 surtout ? Oui (présentés à
   Charles, aucun rouvert). La maquette du widget 5 disait encore « sous
   iOS 15 et 16, le toucher ouvre l'app » : corrigée.
2. StandBy montre les petits widgets sur un téléphone verrouillé :
   `.privacySensitive()` (Vie privée).
3. L'estimation des jours prévus : absente des widgets (Les widgets du
   lot 1).
4. Le toucher du widget 1 : la fenêtre du jour si « À colorier », sinon le
   tracker (Le toucher).
Plus petits, réglés aussi : la maquette ajoute le thème Noir ; la sauvegarde
Android n'emporte pas le résumé (Vie privée) ; le widget 6 ne compte jamais
un tracker verrouillé ; `home_widget` sans effet là où il manque.
