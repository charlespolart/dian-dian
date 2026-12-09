# Widgets, lot 2 : colorier sans ouvrir — design (2026-12-09)

Chantier 12, lot 2 : le widget 5 de la maquette du 2026-12-09
(https://claude.ai/artifact/VdYChGARsQ6MSNZCBFyPXs, « 5 · Colorier sans
ouvrir — moyen, interactif »). Le lot 1 (widgets 1, 2, 3, 4 et 6, en
lecture seule) est construit, relu et fusionné (master 2b8eecb) ; ce
document part de lui et de son spec,
`docs/superpowers/specs/2026-12-09-widgets-design.md`, dont tout ce qui
n'est pas redit ici reste vrai (thème, langue, polices, résumé partagé,
choix du tracker, vie privée, accessibilité).

Ce qui est de Charles est marqué comme tel (fin du document) ; le reste est
l'avis de Fable, marqué *(choix de Fable)*.

**Approuvé par Charles le 2026-12-09, construit le même jour** (plan
`docs/superpowers/plans/2026-12-09-widgets-lot2.md` ; ses décisions de
construction dans le registre de suivi et le rapport de fin). Ce qui
diffère du texte ci-dessous : sur Android, les zones des couleurs font 40
de 276 parts de la largeur (40 dp dès 276 dp, 36 dp au minimum de 250 dp,
et au moins 70 dp de haut), les zones au-delà de la légende invisibles ;
la politique et le registre nomment l'écran verrouillé avec les mots
d'Apple (« affichage du jour », “今天”视图, 「今天概覽」).

## Objectif

Le geste du jour en un toucher : colorier aujourd'hui depuis l'écran
d'accueil, sans ouvrir l'app. Le lot 1 rappelle (« À colorier ») ; le lot 2
laisse répondre sur place. C'est le widget qui sert le plus souvent, donc
celui qui doit être le plus sûr : un jour colorié depuis le widget est un
jour colorié, partout, comme dans l'app.

## Objectifs, non-objectifs, anti-objectifs

Objectifs :
- Un widget moyen (iPhone sous iOS 17 ou plus, Android en 4×2) : un
  tracker, le point du jour, ses couleurs en boutons ; un toucher sur une
  couleur colorie le jour, sans ouvrir l'app.
- Le geste se voit tout de suite sur tous les widgets de Dian Dian, et
  rejoint l'app, sa file hors ligne et le serveur comme un point colorié
  dans l'app : jamais perdu, jamais compté deux fois, jamais en conflit
  silencieux avec un geste fait ailleurs.
- Un rappel devenu sans objet ne sonne pas.

Non-objectifs :
- Colorier un autre jour qu'aujourd'hui (sauf le cas de minuit, plus bas),
  écrire un commentaire, changer de tracker d'un toucher : l'app le fait.
- Un widget à plusieurs trackers interactifs (le widget 2 reste en
  lecture).
- Envoyer le geste au serveur sans ouvrir l'app (voir « Le chemin du
  geste ») : les autres appareils le voient après la prochaine ouverture de
  l'app sur ce téléphone.
- L'écran verrouillé et StandBy (le widget 5 est moyen : ni l'un ni
  l'autre ne le montrent).

Anti-objectifs :
- Un geste perdu, ou doublé ; un jour que le widget montre colorié et que
  l'app montre vide (ou l'inverse) une fois l'app ouverte.
- Un commentaire effacé sans que la personne l'ait voulu.
- Un rappel « à colorier » pour un jour colorié depuis le widget.
- Un toucher qui lance l'app, ou qui la ralentit à l'ouverture.
- Un widget qui culpabilise (mêmes règles que le lot 1).

## Contraintes

- Celles du lot 1 (Flutter 3.47.5, iOS 15 pour l'app et 17 pour
  l'extension, Android minSdk 24, quatre langues, registre, drapeau de test jamais lu).
- iPhone : un bouton de widget exécute une `AppIntent` ; par défaut le
  système l'exécute **dans le processus de l'extension**, sans l'app ni
  Flutter (doc Apple « Adding interactivity to widgets and Live
  Activities ») ; il ne la passe à l'app que si l'intention l'exige
  (`openAppWhenRun`, `ForegroundContinuableIntent`…), et alors iOS lance
  l'app. Au retour de `perform()`, le système redessine le widget.
- Android : un toucher envoie une `PendingIntent` ; un récepteur natif de
  l'app la reçoit, dans le processus de l'app, sans moteur Flutter.
- La base de l'app (SQLite par compte, `local_store.dart`) est privée et
  tenue en mémoire par l'app quand elle tourne : un autre processus ou un
  second moteur Dart qui y écrirait la désynchroniserait.
- La synchro juge un changement qui a attendu sur la révision qu'il
  connaissait (`base`) : changé ailleurs depuis, il est mis de côté et la
  personne le lit dans le message de fin de synchro (chantier 10).
- `setCell` sans commentaire efface celui du jour ; enlever la couleur
  supprime le jour, commentaire compris.
- Les rappels (chantier 4) sont programmés par l'app
  (`flutter_local_notifications`, identifiants 1 à 3 et 9) à partir de son
  plan ; seule l'app sait les recalculer.

## Approches

1. **Le geste natif, une file dans l'espace partagé, vidée par l'app**
   *(retenue, choix de Fable)*. Le toucher est traité en natif là où le
   système le donne (extension iPhone, récepteur Android) : il écrit le
   geste dans une file de l'espace partagé, le widget se redessine en le
   montrant, et les rappels devenus sans objet sont annulés. À chaque
   ouverture, l'app vide cette file dans la sienne, par le même chemin
   qu'un toucher dans l'app, avant sa première synchro. Rien ne lance
   l'app ni Dart ; une seule écriture dans la base, par l'app. Coût : le
   serveur et les autres appareils n'apprennent le geste qu'à la prochaine
   ouverture ; les rappels sont annulés en natif, à partir d'un plan que
   l'app laisse aux widgets.
2. **Dart en arrière-plan** (l'interactivité de `home_widget` : un moteur
   Flutter sans écran exécute un rappel Dart). Le geste entrerait aussitôt
   dans la base et partirait au serveur. Mais sur iPhone il faut faire
   exécuter l'intention par l'app (`ForegroundContinuableIntent`), donc
   lancer l'app entière en arrière-plan à chaque toucher, plus un second
   moteur Dart ; deux moteurs écriraient la même base pendant que l'app
   tient sa copie en mémoire ; chaque toucher coûte le démarrage d'un
   moteur. Écartée : trop de façons de perdre ou doubler un geste, pour
   gagner quelques heures sur les autres appareils.
3. **Le toucher ouvre l'app sur la couleur choisie.** Simple et sûr, mais
   ce n'est plus « sans ouvrir ». Écartée.

## Décisions

### Le widget 5

*(maquette ; choix de Fable pour ce qu'elle ne dit pas)*

- Moyen (iPhone 364 × 170 pt au plus grand, Android 4×2, redimensionnable
  comme les autres). En haut : le nom du tracker (Silkscreen) et la date
  (« mer. 9 déc. ») ; à gauche, le point du jour en grand et dessous son
  libellé, ou le rond pointillé et « À colorier » ; à droite, les couleurs
  de la légende du tracker en boutons ronds, leur libellé dessous (coupé
  par « … » s'il est long), dans l'ordre de la légende ; la couleur du jour
  porte l'anneau du thème.
- Jusqu'à cinq couleurs (les modèles en ont de trois à cinq). Au-delà
  (jusqu'à douze dans une légende) : les quatre premières et un bouton
  « … » qui ouvre l'app sur la fenêtre du jour de ce tracker.
- Les renders sont vérifiés au plus petit iPhone sous iOS 17 (SE, widget
  moyen 321 × 148 pt) et au plus grand, et aux tailles Android du lot 1 ;
  les boutons font au moins 40 pt (dp) de côté.
- Un tracker sans couleur : « Ajoutez des couleurs dans Dian Dian » ; un
  toucher ouvre l'app sur ce tracker. Sans session : « Ouvrez Dian Dian »,
  comme les autres widgets.
- Le reste du widget (hors boutons) ouvre l'app comme le widget 1
  (fenêtre du jour si le tracker est « tous les jours » et pas colorié,
  sinon sa vue Année).

### Le tracker

**Décision de Charles (2026-12-09) : un seul tracker, choisi comme pour
« Aujourd'hui ».** Le choix se fait comme pour les widgets 1, 3 et 4
(réglages du widget sur iPhone, sélecteur à l'ajout et « Reconfigurer » sur
Android) ; sans choix, le premier tracker ouvert qui n'est pas un Cycle ;
un Cycle seulement si la personne le choisit. Un tracker verrouillé par la
limite gratuite n'est jamais montré (il ne peut donc pas être colorié).

### Le geste

**Décision de Charles (2026-12-09) : toucher la couleur déjà posée
l'enlève ; toucher une autre couleur la remplace.** Comme dans l'app, pour
rattraper un toucher de trop.

- Le jour colorié est celui que le widget montre *(choix de Fable)* : à
  minuit, un widget pas encore redessiné (jusqu'à un quart d'heure sur
  Android) colorie le jour affiché, que la personne voit. Un widget qui
  montrerait un jour plus ancien qu'hier ne colorie pas : il se redessine.
- Le commentaire du jour est gardé quand la couleur change. Enlever la
  couleur d'un jour qui a un commentaire l'effacerait : dans ce cas le
  toucher n'enlève rien et ouvre l'app sur la fenêtre du jour, où la
  personne décide *(choix de Fable)*. Le résumé dit donc, pour aujourd'hui
  et hier seulement, si le jour a un commentaire (oui ou non, jamais son
  texte).
- Le geste se voit tout de suite (en moins d'une seconde) sur tous les
  widgets de Dian Dian du téléphone : point du jour, semaine, mois, année,
  « Mes trackers », écran verrouillé.
- Enlever ou remplacer se décide au moment du toucher, d'après le résumé
  et les gestes déjà dans la file, jamais d'après ce que le bouton portait
  quand le widget a été dessiné : deux touchers rapides avant le redessin
  font bien « poser » puis « enlever » *(relecture du constructeur)*.
- Pas de son ni de vibration (un widget ne peut pas en jouer).

### Le chemin du geste

- **La file des widgets.** Chaque geste est une entrée à part dans
  l'espace partagé (groupe d'apps sur iPhone, préférences de l'app sur
  Android) : un identifiant unique, le compte, le tracker, le jour, la
  couleur et sa légende (ou « enlevée »), la couleur que le widget montrait
  avant, l'heure du toucher. Une entrée par geste, pour qu'un geste écrit
  pendant que l'app vide la file ne se perde pas *(choix de Fable)*.
- **Ce que le résumé apporte de plus.** Le compte auquel il appartient, la
  légende complète de chaque tracker dans son ordre (le lot 1 ne liste que
  les couleurs déjà posées), et « a un commentaire » pour aujourd'hui et
  hier *(relecture du constructeur)*.
- **Ce que les widgets montrent.** Le résumé de l'app, puis par-dessus
  les gestes de la file pour ce compte, du plus ancien au plus récent.
  L'extension et le récepteur ne réécrivent jamais le résumé : seule l'app
  l'écrit, il n'y a donc jamais deux écrivains sur la même donnée.
- **Le vidage.** À chaque ouverture de l'app (lancement, retour), une fois
  la copie du compte chargée et avant sa première synchro, l'app passe
  chaque geste de ce compte, dans l'ordre, par le même chemin qu'un toucher
  dans l'app, comme un changement qui a attendu. Elle retire une entrée de
  la file seulement une fois le changement gardé dans sa propre file : une
  app tuée au milieu reprend à l'ouverture suivante sans doubler. Depuis la
  relecture finale : seulement une fois aussi un résumé qui montre le geste
  enregistré, pour qu'un second toucher rapide se décide sur ce que le
  widget montre ; un geste repris ainsi n'est ni redit ni recompté. La file de
  l'app fusionne les changements d'un même jour et les oublie une fois
  envoyés : elle ne peut pas porter l'identifiant du geste ; la copie du
  compte garde donc les identifiants des gestes déjà pris, écrits dans la
  même transaction que le changement *(relecture du constructeur)*. Sur
  Android, si l'app tourne au moment du geste (même en arrière-plan), le
  récepteur la prévient et elle vide aussitôt.
- **Sans bruit.** Un geste vidé compte comme un jour colorié pour tout ce
  qui lit les données (copie, file, synchro, stats, rappels, widgets), mais
  ne joue aucun son ni animation, et ne fait venir ni astuce ni proposition
  Premium au moment du vidage. Le bandeau « Synchronisé · N modifications
  envoyées » ne les compte pas : le widget les a déjà montrés, et ce bandeau
  viendrait à presque chaque ouverture *(choix de Fable, relecture du
  constructeur)* ; il reste pour les autres changements faits hors ligne.
- **Un jour changé ailleurs entre-temps.** La règle de la synchro, sans
  exception : le geste est jugé sur ce que le widget montrait. Si la copie
  de l'app montre encore pour ce jour la couleur d'avant le geste, il part
  avec la révision qu'elle connaît, et si le serveur a changé ce jour
  depuis, la synchro le met de côté et le dit, comme pour tout changement
  fait hors ligne. Si la copie ne la montre plus (une synchro l'a changé
  entre l'écriture du résumé et le vidage), le geste est mis de côté de la
  même façon, sans attendre le serveur, et la personne le lit dans le même
  message *(choix de Fable, relecture : cohérent avec le chantier 10)*.
- **Un tracker verrouillé entre-temps** (fin de Premium apprise à
  l'ouverture) : le geste a été fait quand le tracker était libre, il est
  gardé et envoyé comme la synchro garde un changement fait avant le
  verrouillage, sans message de limite *(choix de Fable)*.
- **Le compte.** Un geste appartient au compte du résumé qui l'a montré. Il
  suit le sort de la copie de ce compte : vidé quand ce compte a sa
  session, gardé avec sa copie cachée (session fermée par le serveur),
  effacé avec elle, et compté dans « des modifications attendaient » quand
  une connexion à un autre compte prévient qu'elle va l'effacer. Un geste
  sur un tracker supprimé entre-temps est abandonné, comme la synchro
  abandonne un changement dans un tracker supprimé.

### Les rappels

- L'app laisse aux widgets, avec le résumé, son plan de rappels en cours :
  pour chaque rappel programmé, son identifiant, son jour et les trackers
  qu'il attend (jamais son texte).
- Après un geste qui colorie, le natif annule chaque rappel de ce jour dont
  tous les trackers attendus sont maintenant coloriés, et le dernier
  message (identifiant 9 : la personne est là). L'ouverture suivante de
  l'app refait le plan, comme toujours.
- Le natif note les rappels qu'il a annulés ; à l'ouverture, l'app ne les
  compte pas comme partis (ni « rappels passés », ni textes utilisés, ni
  dernier message envoyé, qui sinon bloquerait le suivant 60 jours), et ses
  événements de rappels n'en parlent pas *(relecture du constructeur)*.
- Un geste qui enlève une couleur ne recrée pas en natif un rappel annulé
  *(choix de Fable)* : l'ouverture suivante le refait. Un rappel qui
  attend encore un autre tracker reste, avec son texte d'origine (qui peut
  nommer le tracker qui vient d'être colorié si « Nommer mes trackers » est
  actif) jusqu'à la prochaine ouverture *(choix de Fable)*.

### Vie privée

- Nouvelles données sur le téléphone, jamais envoyées telles quelles : la
  file des gestes (supprimée entrée par entrée après le vidage, effacée avec la
  copie du compte), le plan des rappels sans texte, et l'indication
  « a un commentaire » d'aujourd'hui et d'hier. Au registre (fiche 3, et
  l'analyse d'impact pour le Cycle) et dans la politique (section 2,
  « Widgets »), quatre langues.
- Un iPhone verrouillé montre aussi les widgets de l'écran d'accueil dans
  la vue du jour (balayer vers la droite l'écran verrouillé), si le réglage
  « Autoriser l'accès en mode verrouillé » le permet (c'est le cas par
  défaut). Le widget 5 y est marqué `.privacySensitive()` comme ceux du
  lot 1, et son intention demande le déverrouillage
  (`authenticationPolicy` à `.requiresAuthentication`) *(choix de Fable,
  relecture du constructeur)*. Rien ne garantit qu'iOS l'applique à un
  bouton de widget : l'essai sur appareil de la fin le dira, et la
  politique est écrite pour être vraie dans les deux cas (« le système peut
  montrer vos widgets, et laisser toucher celui qui colorie, sur l'écran
  verrouillé, selon vos réglages »). Au pire, quelqu'un qui tient le
  téléphone verrouillé colorie un jour, que la personne voit et corrige
  dans l'app.
- La politique du lot 1 ne nomme que StandBy ; elle nomme aussi la vue du
  jour (hors lot, corrigé avec ce lot, quatre langues).

### Accessibilité

- VoiceOver et TalkBack lisent le point du jour comme le widget 1
  (« Humeur, mercredi 9 décembre : Bien ») et chaque bouton par son
  libellé et son état (« Bien, choisi » / « Colorier : Bien ») ; un geste
  est annoncé par le redessin.
- Couleur et libellé toujours ensemble : un bouton n'est jamais seulement
  une couleur.

### Le faire connaître

- Dans « Quoi de neuf » et les notes des stores de la release, avec les
  widgets du lot 1.

## Mesure

*(choix de Fable)* Par les événements existants (fiche 7) :
- la sorte du widget 5 dans `widget.installed.<sorte>` (une fois par jour) ;
- un `widget.colored` par jour où au moins un geste a été fait, envoyé au
  vidage **avec le jour du geste** : le serveur date les événements à leur
  arrivée, et un jour colorié depuis le widget est un retour, même si l'app
  n'est ouverte qu'une fois par semaine *(relecture du constructeur)*. Le
  serveur accepte donc, pour cet événement, un jour (celui du téléphone,
  au plus 31 jours en arrière, jamais dans le futur) : un changement du
  backend, dans la même release, avec la section 7 de la politique et la
  fiche 7 du registre.
Question à suivre : parmi les personnes qui ont le widget 5, combien
colorient depuis lui, et reviennent-elles plus à J7 et J30. La requête du
lot 1 compte un retour par `app.open` ; elle compte aussi `widget.colored`
à son jour.

## Tests

- Natifs (Swift, Kotlin) : un geste écrit dans la file ; la superposition
  des gestes sur le résumé (dans l'ordre, par compte, tracker supprimé) ;
  enlever, remplacer ; le jour montré à minuit ; le commentaire qui ouvre
  l'app ; les rappels annulés et gardés ; les boutons au-delà de cinq
  couleurs ; les renders aux petites et grandes tailles, regardés.
- Natifs aussi : deux touchers rapides avant le redessin (poser puis
  enlever) ; un rappel annulé noté comme tel.
- Dart : le vidage (ordre, idempotence par les identifiants gardés, app
  tuée au milieu, compte, tracker supprimé ou verrouillé entre-temps, jour
  changé ailleurs, sans son ni astuce, absent du bandeau « modifications
  envoyées ») ; un rappel annulé par un widget qui ne compte pas comme
  parti (le dernier message surtout) ; `widget.colored` avec son jour ; le
  résumé de référence partagé du lot 1 étendu aux nouvelles données.
- Backend : l'événement daté (jour accepté, refusé dans le futur ou trop
  ancien) et la requête J7/J30 qui le compte.
- Intégration sur le simulateur : un geste laissé dans la file avant le
  lancement se retrouve dans la copie et part au serveur local.
- Les essais sur appareil de la fin (FABLE) : chaque cas de ce document,
  app tuée, app en arrière-plan, hors ligne ; le bouton dans la vue du jour
  d'un iPhone verrouillé.

## Laissé au constructeur

- La forme exacte des entrées de la file, du plan des rappels et des
  nouvelles clés du résumé (et son numéro de version).
- Le moyen d'annuler un rappel en natif sur chaque système, à vérifier au
  début de la construction, sur le simulateur et l'émulateur (iPhone :
  `UNUserNotificationCenter` depuis l'extension ; Android : la même
  `PendingIntent` que le plugin des rappels, et la liste qu'il garde pour
  les reprogrammer au redémarrage). Si l'extension iPhone ne peut pas
  retirer un rappel de l'app, l'intention s'exécute dans le processus de
  l'app en arrière-plan, pour cette annulation seulement, sans Dart ni
  écran ; si iOS ne le permet pas non plus, le rappel de ce jour reste sur
  iPhone, et la limite est écrite dans FABLE et dite à Charles.
- Le nom et la forme de la table des identifiants de gestes déjà pris (et
  la version de la base).
- Le dessin exact des boutons et des zones à toucher sur Android (l'image
  et des zones transparentes, comme le widget 2).
- Le nom de la sorte du widget 5 dans les événements.

## Décisions de Charles du 2026-12-09

1. **Un seul tracker**, choisi comme pour « Aujourd'hui », avec ses
   couleurs de légende en boutons ; un Cycle seulement s'il est choisi.
2. **Toucher la couleur déjà posée l'enlève** ; toucher une autre couleur
   la remplace.
3. (Pour les deux lots) gratuits, dans la release en cours, avant les
   essais sur appareil de la fin.

## Relecture du 2026-12-09

Un constructeur neuf a lu ce document et le code du lot 1. Trois questions,
réglées par Fable (marquées « relecture du constructeur » plus haut) :
1. Un jour colorié depuis le widget compte comme un retour dans la mesure
   J7/J30 : `widget.colored` porte le jour du geste (Mesure).
2. Un iPhone verrouillé montre les widgets dans la vue du jour : le
   widget 5 demande le déverrouillage, la politique est vraie dans les deux
   cas, et celle du lot 1 nomme la vue du jour (Vie privée).
3. Le bandeau « N modifications envoyées » ne compte pas les gestes du
   widget (Le chemin du geste).
Et quatre manques comblés : les rappels annulés ne comptent pas comme
partis ; les identifiants des gestes pris sont gardés dans la copie ; le
résumé porte le compte et la légende complète ; enlever ou remplacer se
décide au toucher, d'après la file.
