# Vérifications sur appareil — release 1.5.0

Faire les sessions dans l'ordre : chacune part de l'état laissé par la précédente. Cocher chaque ligne ; son détail est dans `docs/FABLE.md`, « Les essais sur appareil, à la fin de la release », au chantier indiqué entre parenthèses.
« [sim] » : la ligne peut se faire sur le simulateur iOS avec le backend local (le « mode avion » y est le backend arrêté) ; Fable la passe d'avance et note le résultat sous la ligne. Le simulateur suit l'horloge du Mac : la part d'une ligne qui attend le lendemain ou une heure précise reste pour le téléphone. Sur Android, tout se fait sur le téléphone.
Un point qui échoue : noter sous la ligne l'appareil, le geste et ce qui s'est vu, puis le dire à Fable — ne rien corriger sur place (voir « Si un point échoue », en bas).
Passage au simulateur, 2026-12-09 au soir : la session 0 entière, et dans les quatre langues l'accueil, le premier tracker, la proposition des rappels, la première astuce, les modèles, la fiche Cycle et la fenêtre « Données de santé » (captures d'un parcours scripté : l'écran du Mac était verrouillé). Les autres lignes [sim] demandent de piloter l'écran du simulateur (widgets posés sur l'écran d'accueil, gestes, VoiceOver, date) : elles restent ouvertes.
Les builds de la release parlent au serveur de production : les comptes créés pour les essais se suppriment à la fin (session 10).

## Matériel

- **iPhone** sous iOS 17 ou plus (le principal : Face ID, StandBy) ; un **second iPhone** et un **iPad** avec trackpad, sur le même compte iCloud, trousseau iCloud activé ; un **petit iPhone** (SE) ; un Mac pour une sauvegarde chiffrée.
- **Android 13 ou plus** (le principal) : services Google Play à jour, compte Google, sauvegarde Google activée, verrouillage d'écran ; un **second Android** et un câble ; un **petit Android** (étroit) ; si possible un Android plus ancien que 13 ; un Android **sans services Google Play**.
- Côté Android encore : la navigation à trois boutons et à gestes ; un téléphone à haute densité ; un lanceur Samsung (One UI) et le lanceur Pixel ; `adb` ou Android Studio.
- **Builds** : la release sur TestFlight et sur la piste de test interne de Play (build de release, R8) ; l'app **1.4.0** des stores encore installée sur un iPhone et un Android ; un **build de débogage** pour la pub (session 9) ; le simulateur iOS et le backend local pour les lignes [sim].
- **Comptes et données** : un compte ancien fait sous 1.4.0 (plus de 30 cases, un commentaire, deux trackers ; un Sommeil, un Sport, une Lecture ; un tracker à deux couleurs, un à deux couleurs identiques) ; un compte gratuit et un compte Premium avec des semaines de données (Sommeil et Humeur, Lecture, Cycle, Émotions, un perso « sortes », un « seulement quand » à plusieurs couleurs, une Migraine) ; un compte qui a des points.
- **Bac à sable** : sur iOS et sur Play, un testeur neuf et un qui a déjà eu l'essai ; un compte enfant (« Demander l'autorisation d'acheter ») ; le partage familial d'Apple ; la carte de test lente de Play.
- **E-mail** : de vraies boîtes — une adresse neuve, une qui a déjà un compte, une adresse relais d'Apple.
- **Serveur** : ses journaux ; `backend/scripts/prod-accounts.sql`, `prod-events.sql`, `prod-sync.sql` ; `./set-prod-env.sh` ; pour la pop-up Premium, un compte gratuit de plus de 3 jours ou un serveur de test avec `UPSELL_AFTER_DAYS=0` et `UPSELL_EVERY_DAYS=0`.
- **Avant les achats** : les réglages RevenueCat du lot 4 faits (FABLE, « Ce que Charles fait », dont l'achat à vie Android « non-consumable ») ; **avant le code vers une adresse relais** : le domaine d'envoi enregistré chez Apple.

## Session 0 — Au Mac, avant les téléphones

- [x] [sim] `make test` ; `cd backend && npx tsx --test "src/**/*.test.ts"` ; `npx tsx scripts/smoke.ts` contre le backend local → tout passe (Vérifier)
  > Simulateur, Fable, 2026-12-09 : tout passe — Flutter 1908 tests, analyze propre, backend 436/436, smoke OK (webhooks compris ; il cherchait encore la date du 8 décembre de la politique, corrigé).
- [x] [sim] `cd backend && npx tsx scripts/sync-scenarios.ts` (H17 à H29) et `cd flutter_app && flutter test integration/backend_e2e_test.dart`, backend local lancé → tout passe (chantier 10)
  > Simulateur, Fable, 2026-12-09 : 20 scénarios passent ; `backend_e2e_test` 7/7.
- [x] [sim] `cd backend && npx tsx scripts/seed-join-account.ts` puis `flutter test integration_test/join_app_test.dart -d <id>` avec ses arguments ; `invitation_app_test.dart` (trousseau du simulateur vidé, app désinstallée) → passent (chantier 9, lot 3)
  > Simulateur, Fable, 2026-12-09 : passent, après trois corrections : `invitation_app_test` (la marque du compte, « dots ») et `join_app_test` (la proposition des rappels) n'avaient pas tourné depuis les lots 4 et 5 ; et un vrai défaut trouvé par `join_app_test` — « 1 tracker ajouté à votre compte. » disparaissait seul en moins d'une seconde après « J'ai déjà un compte » depuis les réglages. Corrigé (l'écran « Ce compte existe déjà » ne se ferme plus deux fois ; le message attend que rien ne soit ouvert), le test passe deux fois de suite.
- [x] [sim] `welcome_app_test.dart` et `join_app_test.dart` avec le lot 4 ; un chemin du lot 4 : serveur local `REVENUECAT_STUB=on` sur :3001 → passent (chantier 9, lot 4)
  > Simulateur, Fable, 2026-12-09 : passent, serveur local `REVENUECAT_STUB=on`.
- [x] [sim] `keychain_probe_test.dart` (ce que fait vraiment le paquet du trousseau) et `lot5_app_test.dart` (une clé sans copie, une copie sans clé) → passent (chantier 9, lot 5)
  > Simulateur, Fable, 2026-12-09 : passent (les deux variantes de `lot5_app_test`).
- [x] [sim] `offline_sync_app_test.dart`, `widgets_app_test.dart` et `widget_gesture_app_test.dart` → passent (chantier 10 ; chantier 12, lots 1 et 2)
  > Simulateur, Fable, 2026-12-09 : passent.

## Session 1 — Mise à jour depuis 1.4.0 (iPhone et Android, le compte ancien, serveur de la release déployé)

- [ ] Journal du serveur au premier démarrage après le déploiement → « Trackers recognised from their templates: N », une seule fois (un redémarrage ne le relance pas) (chantier 5, lot 1)
- [ ] L'app 1.4.0 contre le nouveau serveur → inscription refusée avec son message ; connexion, « mot de passe oublié » et Apple sur une adresse qui a un compte marchent (chantier 9, lot 2)
- [ ] Mettre à jour vers la release en mode avion, ouvrir, puis rendre le réseau → rien de perdu, hors ligne puis en ligne (chantier 10)
- [ ] Première ouverture après la mise à jour → pas de carte « Pour des stats justes » tant que la copie complète n'est pas arrivée (chantier 5, lot 2)
- [ ] Le jour de la mise à jour → nouveautés, rappels, astuces restent espacés ; ce compte ancien ne voit aucune astuce (chantier 8, lot 1)
- [ ] Sommeil, Sport, Lecture faits par 1.4.0 → le badge « Modèle … · ses phrases restent » dans leurs réglages, sans avertissement (chantier 5, lot 1)
- [ ] [sim] Légende du tracker à deux couleurs → la carte « …, … : ces couleurs vont… » à chaque ouverture tant qu'on n'a pas répondu ; « Du plus au moins » avec des jours → « Vérifiez l'ordre… », HAUT / BAS, la puce « dans l'échelle », « Inverser l'ordre » ; une couleur déjà prise refusée (chantier 5, lot 1)
- [ ] Tracker à deux couleurs identiques → la ligne « Deux couleurs identiques… » ; recolorer l'une ne déplace aucun jour, sur les deux téléphones (chantier 5, lot 1)
- [ ] [sim] Un tracker 1.4.0 jamais demandé → « Pour des stats justes » en haut ; « Seulement quand ça arrive » met le rappel sur Non ; l'ordre des couleurs sur la même carte, « Du plus au moins » avec des jours ouvre la légende (chantier 5, lot 2)
- [ ] La proposition des rappels sur ce compte d'avant la release, « Pas maintenant » → plus jamais reproposée (chantier 4)
- [ ] « Plus tard » sur « Pour des stats justes » → la carte revient 7 jours après (avancer la date du téléphone, puis la remettre) (chantier 5, lot 2)

## Session 2 — Un iPhone, compte neuf, en français

### 2.1 Entrer sans compte, créer des trackers

- [x] [sim] Écran d'accueil → quatre boutons de même taille, dont Apple (chantier 9, lot 1)
  > Simulateur, Fable, 2026-12-09 : vu dans les quatre langues : quatre boutons de même largeur, Apple en premier, la phrase du compte dessous.
- [ ] Une fenêtre Apple ouverte puis annulée → retour à l'écran d'accueil, rien de cassé (chantier 9, lot 1)
- [ ] [sim] « Continuer sans compte » en mode avion, un tracker et des jours, puis le réseau → le compte naît, tout arrive (chantier 9, lot 1)
  > Simulateur, Fable, 2026-12-09 : en ligne seulement (`welcome_app_test` : le compte naît sous l'identifiant du téléphone, le tracker et le jour arrivent) ; la part en mode avion reste pour le téléphone.
- [ ] [sim] Les six tuiles de l'écran d'accueil du nouveau compte → les modèles d'aujourd'hui (Sommeil : « 9 h et + »…, rappel le matin) (chantier 5, lot 1)
  > Simulateur, Fable, 2026-12-09 : les six tuiles vues dans les quatre langues (Humeur, Sommeil, Sport, Lecture, Habitudes, Autre…) ; le rappel du matin de Sommeil n'a pas été ouvert.
- [ ] [sim] « + » → les neuf modèles en puces ; fiche Sport : « Seulement les jours… » met le rappel sur Non ; fiche Cycle : « Seulement les jours où ça arrive », rappel Non, « Estimer les prochaines règles » activé (chantier 5, lot 1)
  > Simulateur, Fable, 2026-12-09 : les neuf puces vues dans les quatre langues ; fiche Cycle : « Seulement les jours où ça arrive » choisi, rappel Non, « Estimer les prochaines règles » allumé. La fiche Sport reste à voir.
- [ ] [sim] Cycle, « + Créer » → la fenêtre « Données de santé » ; « Annuler » : rien n'est créé, la fiche reste telle quelle (nom changé, estimation) ; « + Créer » redemande (points ouverts, Cycle)
  > Simulateur, Fable, 2026-12-09 : la fenêtre vue dans les quatre langues, texte entier, les deux boutons ; « Annuler » reste à essayer.
- [ ] [sim] « Politique de confidentialité » dans la fenêtre → la politique dans l'app, dans sa langue, avec « Données de santé (tracker Cycle) » (points ouverts, Cycle)
  > Simulateur, Fable, 2026-12-09 : s'ouvre dans l'app, dans sa langue ; c'est la politique du site de production (21 août) tant que le backend de la release n'est pas déployé — la section « Données de santé » se vérifie sur le téléphone, après le déploiement.
- [ ] [sim] « J'accepte », en ligne puis en mode avion → le tracker créé et ouvert, légende comprise ; hors ligne, il part au retour du réseau (points ouverts, Cycle ; chantier 5, lot 1)
- [ ] [sim] Sommeil, Humeur, Émotions, Sport, et un tracker à soi nommé « Règles » → jamais la fenêtre (points ouverts, Cycle)
- [ ] [sim] Un tracker perso → la question dès le nom tapé, « Créer » attend la réponse ; « sport » propose le modèle ; après « Créer », la légende avec ses légendes prêtes, puis le tracker quand on la ferme (chantier 5, lot 1)
- [ ] [sim] La roue des réglages (barre du haut en portrait, panneau de gauche en paysage) : « Seulement quand ça arrive » → rappel sur Non ; « RÉTABLIR » le remet (chantier 5, lot 1)
- [ ] [sim] Le bloc STATS d'un « seulement quand » → « N fois · depuis X j » (ou « jours »), aussi replié (chantier 5, lot 1)
- [ ] [sim] L'éditeur de jour → passe du 28 février au 1er mars ; rien après le 31 décembre ni avant le 1er janvier (chantier 2)
- [ ] [sim] La bannière publicitaire sur l'iPhone → bien en place (chantier 3)

### 2.2 Les jours suivants : rappels et astuces

- [ ] [sim] Le jour de la création → aucun rappel ; le premier jour colorié → la proposition des rappels, jamais pendant l'accueil ; « Pas maintenant » → reproposée une seule fois, un autre jour (chantier 4)
  > Simulateur, Fable, 2026-12-09 : la proposition arrive après « Ouvrir mon tracker », jamais pendant l'accueil, dans les quatre langues ; « Pas maintenant » la ferme. La reproposition un autre jour reste pour le téléphone.
- [ ] [sim] « Oui » → le dialogue du système, puis aussitôt Réglages › Rappels sans la ligne « coupées » ; le lendemain à 20 h 30, un rappel sans nom de tracker (chantier 4)
- [ ] [sim] Astuce 1 sur le tracker après l'accueil (après la demande des rappels si elle vient) ; toucher la case encadrée, colorier → « C'EST ÇA ! » au retour, avec le son ; le lendemain, l'astuce 2 (chantier 8, lot 1)
  > Simulateur, Fable, 2026-12-09 : l'astuce « Hier compte aussi : touchez un jour pour le colorier » vient après la proposition des rappels, dans les quatre langues ; la réussite et l'astuce 2 restent à voir.
- [ ] [sim] Le pinceau en deux temps ; le ranger sans colorier → l'astuce part (chantier 8, lot 1)
- [ ] [sim] Une astuce sous une fenêtre que l'app ouvre seule (atterrissage, invitation) → elle part sans compter, revient à une autre ouverture (chantier 8, lot 1)
- [ ] [sim] Une seule astuce par ouverture, jamais le jour des nouveautés, rien pendant un geste ni la saisie ; la bulle au-dessus de la bannière, jamais sur sa cible (chantier 8, lot 1)
- [ ] [sim] Astuce 4 dans la fenêtre d'un jour (cinq cases, aucun commentaire) ; astuce 9 sur la liste ; astuce 8 sur la roue (chantier 8, lot 1)
- [ ] [sim] Astuce 5 sur l'année en cours (sept jours ce mois-ci, ou un commentaire) → la colonne du mois éclairée, dans les sept thèmes ; les deux doigts fantômes restent dans l'écran ; la bulle ne couvre ni la lettre ni les doigts ; un pincement l'ouvre (« C'EST ÇA ! ») ; la lettre l'ouvre aussi, sans réussite (chantier 8, lot 2)
- [ ] [sim] Astuce 6 en entrant dans la vue Mois (après deux pages tournées aux flèches), le doigt au milieu → un glissement la réussit ; un pincement vers la semaine la garde (« … de semaine ») (chantier 8, lot 2)
- [ ] [sim] Astuce 7 sur un mois au commentaire coupé → la bulle au-dessus de la vue Mois, le doigt sur la barre ; glisser la barre la réussit, le chevron la fait partir (chantier 8, lot 2)
- [ ] [sim] Astuces 1 et 3 dans les vues Mois et Semaine → le point de la ligne du jour encadré ; toucher une autre ligne compte (chantier 8, lot 2)
- [ ] [sim] Pendant un chemin, un pincement, un glissement ou un pliage → aucune bulle ; VoiceOver allumé → ni 5, ni 6, ni 7 d'elles-mêmes, « Montrer » les joue (chantier 8, lot 2)
- [ ] [sim] Réglages › Astuces → « x sur 9 », « Montrer » pour chaque astuce et chaque geste (bord de retour, date de la fenêtre, poignée, titre), sa réussite coche la ligne ; un retour par le bord note le geste ; « Montrer » de 6 et 7 : la vue Mois de ce mois et l'astuce aussitôt, de 5 : l'année (chantier 8, lots 1 et 2)
- [ ] [sim] Réduire les animations → le cadre fixe, pas de grossissement (chantier 8, lot 1)
- [ ] [sim] L'invitation à créer son compte → après le 3ᵉ jour colorié, puis après le 7ᵉ (chantier 9, lot 3)
- [ ] [sim] Sommeil (le matin) et Humeur (le soir) → deux rappels par jour au plus ; colorier Humeur avant 20 h 30 fait taire celui du soir (chantier 4)
- [ ] [sim] Toucher un rappel, l'app en arrière-plan puis tuée → le tracker et l'éditeur du jour si un seul tracker du moment est vide (un abandonné ne compte pas), sinon la liste ; une fenêtre ouverte : il attend qu'elle se ferme ; le lendemain, sur le même tracker resté ouvert, l'éditeur se rouvre (chantier 4)
- [ ] [sim] « Nommer mes trackers » → les noms, aussi sur l'écran verrouillé ; aucun rappel par-dessus l'app ouverte (chantier 4)
- [ ] [sim] Couper les notifications dans les réglages du téléphone, revenir → la ligne de Réglages › Rappels, « Activer », puis « Ouvrir les réglages du téléphone » (chantier 4)
- [ ] Téléphone éteint pendant un moment dû → le rappel en retard part au rallumage (accepté) (chantier 4)
- [ ] [sim] Installer la build par-dessus elle-même → les rappels restent ; le compte sans compte et sa clé aussi (chantier 4 ; chantier 9, lot 1)
- [ ] Désinstaller puis réinstaller → le trousseau garde la clé, le compte revient ; noter si c'est vrai sur cet iOS (chantier 9, lot 1 ; lot 5, cas 87)

### 2.3 Stats et estimation — un compte gratuit puis Premium, avec des semaines de données ; thème clair puis Noir

- [ ] [sim] Gratuit, « détails » sous les stats → En chiffres, Depuis la dernière fois, Ce mois-ci comparé au mois dernier, Ce jour-là l'an dernier, la liste nommée (« — depuis le … », ou la progression sous le seuil) (chantier 5, lot 2)
- [ ] « Voir toutes mes stats » → le paywall : quatre exemples qui défilent au-dessus des formules, celui d'un lien d'abord, le prix visible (chantier 5, lots 2 et 3)
- [ ] [sim] Sommeil et Humeur liés → gratuit : « Un lien apparaît entre Sommeil et Humeur », sans compte ni sens, et la liste nommée ; Premium : les deux phrases du lien et « Voir ces jours » ; sous les seuils, la progression et l'exemple ; un gratuit au-delà de sa limite ne nomme jamais un tracker verrouillé (chantier 5, lot 3)
- [ ] [sim] Premium → l'ordre des cartes d'un Sommeil, d'une Lecture, d'un Cycle, d'une Humeur et d'un perso « sortes » ; Sommeil dit ses nuits en heures ; une année passée affichée, « ce mois-ci » est décembre (chantier 5, lot 2)
- [ ] [sim] « Voir ces jours dans la grille › » → la page se ferme, les autres jours s'estompent, bandeau « … : N en 2026 · … » ; changer d'année garde la mise en avant, × ou quitter le tracker l'enlève ; un jour estompé se colorie comme les autres (chantier 5, lot 2)
- [ ] [sim] Le filet : un « tous les jours » de plus de 3 semaines, vide 7 jours pendant qu'un autre est colorié → « Une question, une fois » ; « Rien ce jour-là » (Lecture : « Pas lu ce jour-là ») ouvre les réglages, remplissage et rappel en surbrillance, « RÉTABLIR » remet le rappel ; « Pas encore noté » ne change rien ; la carte ne revient jamais (chantier 5, lot 2)
- [ ] [sim] Un Cycle → Rythme, Les dernières fois, un écart hors norme « ignoré » ; « Le compter » le compte, encore après une relance de l'app (chantier 5, lot 2)
- [ ] [sim] Un « seulement quand » à plusieurs couleurs → choisir le sujet du rythme ; supprimer cette couleur le vide (chantier 5, lot 2)
- [ ] [sim] Un Cycle à estimation → « Prochaines règles, probablement » en tête, la fenêtre (« Entre le … et le … », « Dans … à … jours »), la mention, la bande « Les 60 derniers jours et la suite » dans la carte du rythme ; la fenêtre en pointillé dans la grille (Premium seulement), dans l'anneau d'aujourd'hui et sous le badge d'un commentaire ; « Le compter » puis retour au tracker : la fenêtre suit (chantier 5, lot 3)
- [ ] [sim] Migraine (sans estimation) → « Estimation désactivée. » après le rythme ; l'interrupteur l'active et la carte passe en tête ; un rythme irrégulier le dit, sans fenêtre (chantier 5, lot 3)
- [ ] [sim] La phrase du jour de la semaine au-dessus de son graphique ; le « jour préféré » d'Émotions dans « Chaque couleur » (chantier 5, lot 3)
- [ ] [sim] La page Stats en paysage → s'affiche bien (chantier 5, lot 2)
- [ ] [sim] VoiceOver → l'interrupteur de l'estimation lu avec son libellé ; la bande des 60 jours en une phrase (ses jours, la fenêtre) (chantier 5, lot 3)

### 2.4 Pop-up Premium — un compte gratuit de plus de 3 jours (ou le serveur de test)

- [ ] [sim] 3 trackers (hors Cycle), 5 jours coloriés sur les 14 derniers ; colorier aujourd'hui, ne plus toucher → 1,5 s plus tard « Trackers illimités », « Vous avez vos 3 trackers… » ; le bouton ouvre le paywall, la phrase de la pop-up au-dessus des avantages ; « Plus tard », le fond ou le retour la ferment, puis rien ce jour-là ; au-delà de la limite : « dont 1 verrouillé » (chantier 6)
- [ ] [sim] Un pinceau choisi et plusieurs jours coloriés de suite, l'éditeur du jour ouvert, ou un autre jour qu'aujourd'hui → rien (chantier 6)
- [ ] [sim] Le jour de la proposition des rappels, des nouveautés, de l'invitation, ou d'un écran Premium vu (mur de l'export, puis colorier) → rien ce jour-là (chantier 6)
- [ ] [sim] « Stats prêtes » → « Nouveau pour Sommeil », la carte sur ses propres jours, sans « Voir ces jours » ; « lien » (Sommeil et Humeur depuis quelques semaines) → « Un lien apparaît », les deux trackers, jamais le sens (chantier 6)
- [ ] [sim] Un Cycle → ne compte jamais (ni 3ᵉ tracker, ni sujet, ni lien) ; colorier son jour ne fait jamais venir la pop-up (chantier 6)
- [ ] [sim] Verrouiller juste après avoir colorié (pendant les 1,5 s ou la réclamation) → rien au retour ; en mode avion → rien ; Premium → jamais ; un compte sans adresse dans sa première semaine → l'invitation d'abord (chantier 6)
- [ ] [sim] En paysage → les deux boutons visibles ; VoiceOver → le titre lu comme un en-tête, les deux actions comme des boutons (chantier 6)

### 2.5 Widgets — un Cycle, un « seulement quand », un tracker de 3 couleurs, un de 7, le rappel du soir programmé

- [ ] [sim] Ajouter « Aujourd'hui », « Mes trackers », « Le mois », « L'année », le cercle et la bande sur l'écran verrouillé, et « Colorier sans ouvrir » (moyen) → « Modifier le widget » propose tous les trackers ouverts, Cycle compris ; sans choix, le premier qui n'est pas un Cycle (chantier 12, lots 1 et 2)
- [ ] [sim] L'aspect, à côté des maquettes → les polices (Silkscreen pour les noms, DotGothic16), le point du jour en grand et son libellé, « À colorier » en pointillé, l'anneau du jour, les jours à venir pâles, un nom long coupé par « … » ; thèmes clairs et Minuit (chantier 12, lot 1)
- [ ] [sim] « Colorier sans ouvrir » → le point du jour et son libellé à gauche, les couleurs à droite, l'anneau sur la couleur du jour, « … » au-delà de cinq ; un tracker sans couleur : « Ajoutez des couleurs dans Dian Dian » (chantier 12, lot 2)
- [ ] [sim] Toucher chaque widget, l'app tuée puis en arrière-plan → « Aujourd'hui » d'un « tous les jours » pas colorié : la fenêtre du jour, sinon la vue Année ; « Mes trackers » : le tracker de la ligne (la liste ailleurs) ; « Le mois » : la vue Mois de ce mois ; « L'année » : cette année, même si le tracker est à l'écran sur une autre ; l'écran verrouillé : la liste (chantier 12, lot 1)
- [ ] [sim] Un jour colorié dans l'app → le widget suit en quelques secondes, et dès que l'app passe en arrière-plan ; le thème et la langue changés dans l'app → les widgets suivent (chantier 12, lot 1)
- [ ] [sim] Toucher une couleur du widget 5, l'app tuée, en arrière-plan, ouverte, puis en mode avion → tous les widgets la montrent aussitôt ; la même l'enlève, une autre la remplace ; un jour avec un commentaire : la couleur ouvre le jour dans l'app ; « … » ouvre la fenêtre du jour (chantier 12, lot 2)
- [ ] [sim] Ouvrir l'app ensuite → le jour colorié dans le tracker, sans message « Synchronisé », et parti au serveur (chantier 12, lot 2)
- [ ] [sim] Colorier depuis le widget le dernier tracker qu'attendait le rappel du soir → le rappel ne vient pas (annulé par l'extension) ; ouvrir l'app ne le reprogramme pas (chantier 12, lot 2)
- [ ] [sim] Un tracker choisi puis supprimé, ou verrouillé (gratuit au-delà de 3) → le premier tracker ouvert qui n'est pas un Cycle ; seulement des Cycle → « Créez un tracker dans Dian Dian » ; un Cycle jamais dans « Mes trackers » ni compté par l'écran verrouillé, seulement là où on l'a choisi (chantier 12, lot 1)
- [ ] Minuit passé, l'app fermée → le matin, le jour a avancé (la semaine, l'anneau, « À colorier ») (chantier 12, lot 1)
- [ ] [sim] VoiceOver → chaque widget en une phrase (« Humeur, mercredi 9 décembre : Bien », « Humeur, décembre : 8 jours coloriés ») ; « Mes trackers » : la date puis une phrase par ligne ; l'écran verrouillé : « 2 trackers sur 4 coloriés aujourd'hui » ; le widget 5 : « Colorier : Repos », « Séance, choisi », « Toutes les couleurs, dans Dian Dian » (chantier 12, lots 1 et 2)
- [ ] iPhone verrouillé, le widget 5 dans l'affichage du jour et en mode En veille → toucher une couleur demande de déverrouiller ; rien n'est colorié sans (chantier 12, lot 2)
- [ ] StandBy (en charge, à l'horizontale, verrouillé) → noms, libellés et points masqués selon le réglage du téléphone (chantier 12, lot 1)
- [ ] Le widget montre encore hier (hors réseau après minuit, avant qu'il se redessine) → toucher colorie hier, pas aujourd'hui (chantier 12, lot 2)
- [ ] Colorier puis quitter l'app sur un réseau faible (mode avion juste après, ou un portail Wi-Fi) → le widget suit quand même (chantier 12, lot 1)

### 2.6 En dernier : la date du téléphone, puis la déconnexion

- [ ] Trois rappels sans ouvrir l'app → plus rien ; dix jours après la dernière ouverture, le dernier message, et pas d'autre avant 60 jours (chantier 4)
- [ ] Changer de fuseau (voyage) puis ouvrir l'app → les heures suivent ; le passage à l'heure d'été ou d'hiver garde 20 h 30 (chantier 4)
- [ ] Un Cycle à estimation, la date avancée → « D'ici … » puis « Aujourd'hui, au plus tard », jamais « en retard » ; en janvier, la fenêtre qui passe le Nouvel An, dans la grille (chantier 5, lot 3)
- [ ] En janvier → un Cycle de décembre dit « 0 fois » et compte ses jours depuis décembre (chantier 5, lot 1)
- [ ] Un 1er–6 du mois → Niveau du mois montre le mois complet d'avant et la progression du mois en cours (chantier 5, lot 2)
- [ ] Le 31 décembre au soir, puis le 1er janvier → la semaine du widget montre encore lun. 28 – jeu. 31, le mois et l'année repartent vides ; l'app pas encore rouverte, le widget 5 colorie le jour de l'an (le résumé va jusqu'au 31 janvier) (chantier 12, lots 1 et 2)
- [ ] La date au 26 décembre 2027, 30 jours coloriés en 2027 → la pop-up « Votre année 2027 » ; chaque raison une seule fois, 14 jours entre deux pop-ups (chantier 6)
- [ ] Remettre la date ; se déconnecter → tous les widgets « Ouvrez Dian Dian », sans plantage ; les rappels effacés, plus aucun nom de l'ancien compte ; se reconnecter à un autre compte → ses trackers, jamais ceux du premier (chantier 12, lot 1 ; chantier 4)
- [ ] Se déconnecter sur un réseau faible (mode avion juste après, ou un portail Wi-Fi) → les widgets suivent quand même (chantier 12, lot 1)
- [ ] [sim] Les écrans des blocs 2.1 à 2.5 en chinois, les astuces en anglais, la fenêtre « Données de santé » dans les quatre langues ; relire en français et en anglais les textes `tip.*` et du carnet → textes justes, rien de coupé (chantiers 4, 5, 6, 8, 12 ; points ouverts, Cycle)

## Session 3 — Le même sur Android (piste de test interne, build de release), en chinois

TalkBack à la place de VoiceOver, le retour d'Android à la place du bord.

- [ ] Blocs 2.1 et 2.2 refaits → mêmes résultats ; l'écran d'accueil sans Apple ; une fenêtre Google annulée ; le retour d'Android note le geste dans Réglages › Astuces ; le rappel de 20 h 30 peut arriver jusqu'à une heure plus tard (chantiers 4, 5, 8 ; chantier 9, lot 1)
- [ ] Blocs 2.3 et 2.4 refaits → mêmes résultats (chantier 5, lots 1 à 3 ; chantier 6)
- [ ] Bloc 2.5 refait, sans l'écran verrouillé ni StandBy → mêmes résultats ; le widget 5 touché l'app ouverte : la copie prend la couleur aussitôt (chantier 12)
- [ ] Bloc 2.6 refait, puis un passage en français (astuces : anglais) (chantiers 4, 5, 6, 12)
- [ ] Navigation à trois boutons, puis à gestes → la bannière et l'app bien placées (chantier 3)
- [ ] Build de release, sous R8 9.1 → connexion Google, centre client, partage, pages légales et sons marchent (achat et restauration : session 7) (chantier 3)
- [ ] Rappels : refuser le dialogue une fois, redire « Oui » → l'écran d'explication puis le dernier dialogue ; refusé deux fois → la ligne de Réglages et « Ouvrir les réglages » (chantier 4)
- [ ] Rappels → l'icône (une grille de points) dans la barre ; un rappel dû l'app ouverte s'affiche (accepté) et part dès que le tracker est colorié ; la catégorie « Rappels » (« 提醒 ») dans les réglages du téléphone ; couper seulement cette catégorie → la ligne de Réglages › Rappels (chantier 4)
- [ ] Redémarrer le téléphone → les rappels en attente restent ; un rappel annulé par le widget 5 ne revient pas (chantier 4 ; chantier 12, lot 2)
- [ ] Si possible, les rappels sur un Android plus ancien que 13 → mêmes résultats (chantier 4)
- [ ] Widgets depuis le sélecteur → les quatre, et le 5 en 4×2, avec aperçus, noms et descriptions dans la langue du téléphone ; le choix du tracker s'ouvre à l'ajout (1, 3, 4, 5), le widget dessiné dès le choix ; « Annuler » ou le retour n'ajoute rien ; appui long, « Reconfigurer » → rouvre le choix et redessine aussitôt (chantier 12, lots 1 et 2)
- [ ] Chaque widget agrandi puis réduit → contenu centré, « Mes trackers » garde ses quatre lignes ; widget 5 : chaque zone de toucher sur son bouton ; un 2×2 étiré en largeur : contenu centré, à sa taille (chantier 12, lots 1 et 2)
- [ ] Rouvrir l'app depuis les Récents après un toucher de widget → le toucher n'est pas refait (chantier 12, lot 1)
- [ ] La langue du téléphone changée → « Ouvrez Dian Dian » suit ; l'heure ou le fuseau changés dans les réglages → les widgets se redessinent (chantier 12, lot 1)
- [ ] Lanceur Samsung (One UI) et lanceur Pixel, le widget 5 et « Mes trackers » redimensionnés → chaque couleur touchée est celle sous le doigt, chaque ligne ouvre son tracker, le dessin remplit le widget (chantier 12, lot 2)
- [ ] « L'année » en 4×4 sur un téléphone à haute densité et sur un lanceur Samsung → taille de l'image, coins arrondis, netteté (chantier 12, lot 1)

## Session 4 — Petits écrans, grand texte, iPad

- [ ] Petit iPhone (SE) et petit Android → l'écran d'accueil sans rien de coupé (chantier 9, lot 1)
- [ ] Le paywall sur ces deux téléphones, en texte normal puis en grand texte → le prix de la formule choisie, le bouton, « Restaurer un achat » et la mention légale visibles sans défiler ; la mention dit App Store sur l'iPhone, Google Play sur Android, et la fin de l'essai (chantier 2)
- [ ] VoiceOver et TalkBack sur le paywall → chaque formule dite, et laquelle est choisie (chantier 2)
- [ ] Le paywall des Stats sur l'iPhone SE → on fait défiler jusqu'au prix (chantier 5, lot 2)
- [ ] La fenêtre « Données de santé » sur le plus petit écran (SE, Android étroit) → le texte défile, la question reste collée aux deux boutons (points ouverts, Cycle)
- [ ] Les bulles d'astuce sur un petit téléphone et sur la tablette tournée → au-dessus de la bannière, jamais sur leur cible (chantier 8, lot 1)
- [ ] Les astuces 5, 6 et 7 sur le petit Android et l'iPad → comme au bloc 2.2 ; l'astuce 5 pour décembre, au bord du petit téléphone : les doigts restent dans l'écran (chantier 8, lot 2)
- [ ] Au trackpad de l'iPad → aucune bulle de zoom (chantier 8, lot 2)
- [ ] La pop-up Premium sur un petit téléphone → les deux boutons visibles (chantier 6)
- [ ] La page Stats sur l'iPad → s'affiche bien (chantier 5, lot 2)

## Session 5 — Deux téléphones, un compte

- [ ] H1 à H29, deux téléphones dont l'un en mode avion → la liste à cocher de `docs/superpowers/specs/2026-11-26-sans-compte-hors-ligne-stories.html` (chantier 10)
- [ ] Un Cycle accepté sur l'un, aussi hors ligne → l'autre le reçoit (points ouverts, Cycle)
- [ ] Les réglages d'un tracker changés sur l'un, aussi hors ligne → ils arrivent sur l'autre (chantier 5, lot 1)
- [ ] Le sujet du rythme choisi sur l'un → arrive sur l'autre ; la carte du filet répondue sur l'un → ne revient pas sur l'autre (chantier 5, lot 2)
- [ ] Le tracker supprimé sur l'autre, ou la session fermée, pendant que la page Stats est ouverte → elle se ferme (chantier 5, lot 2)
- [ ] Humeur coloriée sur l'autre, puis ouvrir celui-ci → le rappel du soir se tait (chantier 4)
- [ ] Un jour colorié par le widget 5 → l'autre téléphone le reçoit ; un jour changé entre-temps sur l'autre → le message habituel de ce qui n'a pas été gardé (chantier 12, lot 2)
- [ ] La pop-up Premium montrée sur l'un → jamais sur l'autre ; l'invitation à créer son compte → une seule fois pour les deux (chantier 6 ; chantier 9, lot 3)
- [ ] Compte attaché sur les deux : « Déconnecter mes autres appareils » ; « mot de passe oublié » sur l'un → l'autre dit pourquoi ; la suppression sur l'un → l'autre dit « supprimé depuis un autre appareil » ; un tracker ouvert sur l'un, supprimé sur l'autre (chantier 9, lot 1)
- [ ] Un compte sans compte sur les deux (cas 55), « Supprimer mes données » sur l'un → il dit que l'autre sera effacé aussi (chantier 9, lot 5)
- [ ] « Créer mon compte » sur l'un (cas 55) → il prévient ; l'autre dit « Ce compte a maintenant un identifiant… » avec ses deux boutons ; « Continuer sans compte avec les trackers de cet appareil », puis plus tard « J'ai déjà un compte » → pas de tracker en double (chantier 9, lot 5)
- [ ] Deux appareils Apple sur le même compte sans compte (trousseau iCloud), la jonction depuis l'un → l'autre dit « Ce compte a maintenant un identifiant… » et, connecté au compte, envoie ce qu'il avait en attente (chantier 9, lot 3)
- [ ] Un compte sans compte avec des trackers, « Créer mon compte » avec une adresse neuve, puis avec Apple sur l'iPhone → le compte devient attaché, la clé quitte le trousseau (chantier 9, lot 3)
- [ ] « J'ai déjà un compte » vers un compte qui a des points → « Ce compte existe déjà » (les deux côtés, les phrases), « Continuer », le message d'ajout ; l'autre téléphone de ce compte dit une fois « … depuis un autre appareil » (chantier 9, lot 3)
- [ ] Le même, en mode avion juste après « Continuer » → « Connexion impossible, réessayez », puis le résultat (chantier 9, lot 3)
- [ ] Un compte gratuit qui dépasse 3 trackers après la jonction → le choix s'ouvre ; la jonction garde les réglages des trackers (chantier 9, lot 3 ; chantier 5, lot 1)

## Session 6 — Changer de téléphone : trousseau, sauvegardes, clé Android

Rien de ceci ne se voit au simulateur. Lot 6 : build de release et serveur de la release.

- [ ] Sans compte sur l'iPhone (trousseau iCloud activé), puis l'app installée sur l'iPad → l'écran d'accueil dit qu'il a trouvé des trackers (cas 80), « Les retrouver ici » les ouvre, les deux se synchronisent ; noter le délai d'arrivée de la clé sur l'iPad et sur le second iPhone (chantier 9, lot 5)
- [ ] Une clé écrite trousseau iCloud éteint, puis le trousseau allumé → noter si elle part (chantier 9, lot 5)
- [ ] Un appareil qui a déjà ses trackers sans compte reçoit la clé de l'autre → la fenêtre du cas 82 ; « Les retrouver ici » → « Ce compte existe déjà » (par la clé), puis les deux sur le même compte ; « Plus tard » → la ligne reste dans « Mes données » (cas 81) (chantier 9, lot 5)
- [ ] Se déconnecter d'iCloud en gardant, puis en effaçant les données → noter ce que devient l'entrée synchronisée (chantier 9, lot 5)
- [ ] Changer d'iPhone par transfert direct → la copie et la clé arrivent, l'app entre sans rien demander (cas 84) (chantier 9, lot 5)
- [ ] Restauration iCloud sur un autre iPhone, trousseau activé → pareil ; trousseau éteint → la copie seule : après dix minutes, le compte provisoire et son message (cas 85), les trackers gardent leurs réglages (chantier 9, lot 5 ; chantier 5, lot 1)
- [ ] Le premier iPhone rallumé, « Les retrouver ici » depuis l'un → ce qui a été fait des deux côtés réuni, sans tracker en double (chantier 9, lot 5)
- [ ] Une sauvegarde chiffrée sur le Mac, le transfert qui télécharge depuis iCloud, la restauration avec la protection avancée des données → noter ce qui arrive (chantier 9, lot 5)
- [ ] « Mes données » (cas 79) sur l'iPhone, l'iPad et l'Android, sans compte puis avec → les phrases de « Si je change de téléphone », « Mes appareils », et « Sur le serveur » en mode avion (chantier 9, lot 5)
- [ ] Android, sauvegarde Google activée, restaurer sur l'autre Android → les trackers reviennent (cas 88), l'app ne repart pas vide, le stockage sécurisé n'a pas été restauré ; avec un compte sans adresse, `RestoreKey.forInvisible` étant allumé, elle continue dans le même compte (voir « Les mêmes essais sans compte » plus bas), sans compte provisoire (chantier 9, lots 5 et 6)
- [ ] Puis un transfert direct par câble, puis une réinstallation sur le même téléphone ; les mêmes, sauvegarde coupée → l'écran d'accueil (chantier 9, lot 5)
- [ ] Un compte supprimé par « Supprimer mes données », puis restauré d'une sauvegarde → « Ces trackers avaient été supprimés à votre demande le … Ils ne sont pas rétablis. », rien ne revient (cas 86) (chantier 9, lot 5)
- [ ] Se connecter dans l'app avec une adresse → `cles_creees` monte de 1 dans `prod-accounts.sql` (chantier 9, lot 6)
- [ ] `adb shell bmgr backupnow app.mydiandian`, désinstaller, réinstaller sans ouvrir, `adb shell bmgr list sets`, `adb shell bmgr restore <jeton> app.mydiandian` (ou Android Studio « Backup App Data » puis « Restore App data »), ouvrir → déjà dans le compte, sans écran d'accueil ; `rouverts_avec_compte` monte (chantier 9, lot 6)
- [ ] Deux Android : le transfert par câble pendant la configuration du nouveau, puis la restauration depuis la sauvegarde Google → déjà dans le compte (chantier 9, lot 6)
- [ ] Refaire après s'être déconnecté sur l'ancien (ou après « Déconnecter mes autres appareils » depuis un autre) → l'écran d'accueil, `refus_oublie` monte (chantier 9, lot 6)
- [ ] Sans verrouillage d'écran → la clé est créée quand même (transfert direct seulement) ; le téléphone sans services Google Play → rien ne se passe, l'app marche comme avant (chantier 9, lot 6)
- [ ] Réinstaller sur le même téléphone, sans restauration → noter ce qui arrive (Google : écran d'accueil ; sa méthode d'essai : la clé revient ; rien n'en dépend) (chantier 9, lot 6)
- [ ] Chronométrer le premier lancement d'une installation neuve, sans restauration → l'attente avant l'écran d'accueil ne se voit pas (borne : 5 s) (chantier 9, lot 6)
- [ ] Les mêmes essais sans compte (`RestoreKey.forInvisible` allumé) → l'app continue dans le même compte, sans « Ces trackers viennent d'une sauvegarde… » ; `rouverts_sans_compte` monte (chantier 9, lot 6)
- [ ] `./set-prod-env.sh RESTORE_KEYS_INVISIBLE=off` (ou un serveur de test), le même essai sans compte → « Ces trackers viennent d'une sauvegarde… » (compte provisoire), `refus_sans_compte_coupe` monte ; un compte avec adresse continue comme avant ; puis remettre le réglage (chantier 9, lot 6)
- [ ] Après un refus → `refus_invalide`, ou « Restore key: … origin … » au journal du serveur : lire la raison et l'origine reçue ; côté app, l'échec dans le journal de débogage sous son nom Android (`…TYPE_…`) (chantier 9, lot 6)

Normal, pas un échec (FABLE, « La clé de restauration Android ») : une clé refusée n'est redemandée que le lendemain (attendre un jour, effacer les données de l'app ou réinstaller) ; déconnecté sur l'ancien téléphone, après « Déconnecter mes autres appareils » ou un mot de passe changé, le nouveau se connecte à la main ; un premier lancement hors ligne suivi de « Continuer sans compte » ne demande plus la clé ; réinstaller sur le même Android sans compte donne un compte provisoire.

## Session 7 — Achats en bac à sable (TestFlight, piste de test interne de Play)

Sur Android, ce sont aussi l'achat et la restauration sous R8 (chantier 3).

- [ ] Chaque mur → son titre (« Trackers illimités » pour les deux murs des trackers, avec « Les comptes gratuits sont limités à 3 trackers ») ; l'annuel présélectionné, son prix d'abord (« 14,99 $ par an »), « soit … par mois » plus petit (iOS 1,24, Android 1,25) ; l'achat à vie en deuxième carte ; « ou 2,99 $ par mois » dessous (chantier 2)
- [ ] Testeur neuf → « 7 jours gratuits, puis 14,99 $ par an » ; un testeur iOS ou Android qui a déjà eu l'essai → pas cette ligne (chantier 2)
- [ ] La pop-up Premium → « Essayer 7 jours gratuits » pour un testeur neuf, « Découvrir » pour un testeur qui a déjà eu l'essai (chantier 6)
- [ ] Google Play → la bannière d'essai vue sur le téléphone (hors code)
- [ ] Un achat annulé → le paywall reste, rien n'est dit ; la carte de test lente d'Android → « Achat en attente… » ; « Demander l'autorisation d'acheter » sur iOS → le même message (chantier 2)
- [ ] Toucher deux fois « S'abonner » → une seule feuille du store ; pendant l'achat, ni la croix, ni le retour d'Android, ni un toucher à côté ne ferment l'écran (chantier 2)
- [ ] Acheter depuis la page Stats → elle devient Premium aussitôt (chantier 5, lot 2)
- [ ] Un achat sans compte attaché → l'écran du cas 12 une seule fois, la ligne du cas 13 dans la liste (chantier 9, lot 4)
- [ ] « Restaurer les achats » sur un autre téléphone du même compte Apple → Premium déplacé, le premier dit le cas 43 (tout de suite s'il est ouvert, sinon à l'ouverture) ; « Reprendre mes trackers » → une copie, rien d'effacé, l'original dit le cas 40 ; « Non, Premium seulement » → la ligne reste dans les réglages (chantier 9, lot 4)
- [ ] Un compte attaché qui a acheté, l'achat restauré sur un téléphone sans compte, puis « Reprendre mon Premium » depuis un Android du même compte → le cas 44 (chantier 9, lot 4)
- [ ] Toucher une offre déjà achetée → « rien n'a été débité » (chantier 9, lot 4)
- [ ] Un achat à vie avec un abonnement actif → la fenêtre du cas 26 (résilier, et où) après l'achat, une seule fois ; puis au lancement au plus une fois par semaine, jamais sur l'écran d'accueil ni avant « Quoi de neuf » (chantier 2)
- [ ] « J'ai déjà un compte » depuis un téléphone qui a un achat, vers un compte déjà Premium → le cas 26 (celui de trop, et le lien pour le résilier) (chantier 9, lot 4)
- [ ] Un achat à vie remboursé (bac à sable) avec un abonnement → plus aucun rappel de résilier (chantier 2)
- [ ] L'achat à vie restauré après la suppression du compte qui l'avait fait → Premium revient (chantier 9, lot 4)
- [ ] Un remboursement de test, puis la fin d'un abonnement de test → Premium prend fin (cas 47) (chantier 9, lot 4)
- [ ] Le partage familial d'Apple → Premium, jamais d'offre de reprise (chantier 9, lot 4)
- [ ] Android, une première ouverture sans aucun geste, le compte Google ayant déjà l'achat → le second chemin du cas 31 (chantier 9, lot 4)
- [ ] Un compte supprimé → son client disparaît de RevenueCat (chantier 9, lot 4)
- [ ] Un paiement refusé avec délai de grâce → Premium jusqu'à la fin du délai ; du mensuel à l'annuel → une seule ligne d'achat, Premium jamais coupé (chantier 9, lot 4)
- [ ] Un achat dont le webhook arrive avant la vérification de l'app, puis « Créer mon compte » sur ce téléphone, puis cet achat perdu ailleurs → le bouton « Reprendre mon Premium » est là (chantier 9, lot 4)
- [ ] Une restauration qui croise le webhook de transfert → « Cet achat était lié à un compte Dian Dian… » ; juste après un achat, l'API de RevenueCat lente → Premium revient par la synchro (chantier 9, lot 4)
- [ ] Après chaque essai → aucune ligne « RevenueCat customer … not deleted » ni « Purchase reconcile: … kept » inattendue au journal du serveur (chantier 9, lot 4)

## Session 8 — E-mails réels

- [ ] Un code reçu dans chaque langue de l'app (français, anglais, chinois simplifié, chinois traditionnel), l'e-mail de suppression, celui d'un changement d'adresse → arrivent, dans la bonne langue (chantier 9, lot 2)
- [ ] « Continuer avec un e-mail » sur une adresse neuve, puis sur un compte d'aujourd'hui → l'avis du mot de passe une seule fois (chantier 9, lot 2)
- [ ] « Mot de passe oublié » de bout en bout (chantier 9, lot 2)
- [ ] Sur un iPhone, Apple relié par code, avec une adresse qui a déjà un compte (chantier 9, lot 2)
- [ ] Un code vers une adresse relais d'Apple → reçu (chantier 9, lot 2)
- [ ] Changer d'adresse, puis ouvrir le lien d'annulation depuis la boîte mail → la page, puis son bouton (chantier 9, lot 2)
- [ ] Changer d'adresse vers un compte vide → « remplacé » ; vers un compte avec des points → « Réunir » (chantier 9, lot 3)

## Session 9 — Consentement publicitaire (build de débogage, iPhone puis Android)

`flutter run --dart-define=AD_CONSENT_GEOGRAPHY=eea --dart-define=AD_CONSENT_TEST_DEVICE=<id>` ; l'identifiant, le SDK l'écrit au premier lancement (« …addTestDeviceHashedId(…) » sur Android, « …testDeviceIdentifiers = @[…] » sur iOS) ; `--dart-define=AD_CONSENT_RESET=true` pour repartir d'un téléphone qui n'a jamais choisi (sinon, réinstaller).

- [ ] [sim] Un compte gratuit → rien sur l'écran d'accueil ni à la création du premier tracker ; le formulaire de Google au premier écran avec bannière (le tracker ouvert par la création, ou la liste), avant toute bannière, puis la bannière (chantier 11)
- [ ] [sim] « Nouveautés » (ou une invitation) ouvert à ce moment → le formulaire attend sa fermeture (chantier 11)
- [ ] [sim] « Accepter », puis après réinitialisation « Refuser », puis « Gérer les options » → la bannière reste (chantier 11)
- [ ] [sim] Réglages → « Choix publicitaires », juste après « Politique de confidentialité » → le second formulaire ; sur l'iPhone, les deux formulaires (consentement et options) s'affichent bien (UIScene) (chantier 11)
- [ ] En mode avion, « Choix publicitaires » → « Connexion impossible, réessayez » ; un premier lancement en mode avion → ni bannière, ni message, le formulaire au lancement suivant avec le réseau (chantier 11)
- [ ] Un compte Premium, sur une installation neuve puis après une nouvelle connexion → jamais de formulaire, même dans les premières secondes ; ni bannière, ni ligne dans les réglages (chantier 11)
- [ ] Un iPhone neuf où le trousseau ramène la clé d'un compte sans adresse (cas 82) : « Ce compte existe déjà », « Continuer » vers un compte Premium → le formulaire en attente ne s'affiche pas, aucune bannière (chantier 11)
- [ ] [sim] Sans `AD_CONSENT_GEOGRAPHY` (ou avec `other`) → pas de formulaire, pas de ligne dans les réglages, la bannière comme avant (chantier 11)
- [ ] Quelques heures plus tard, AdMob, « Confidentialité et messagerie » → les choix apparaissent (chantier 11)

## Session 10 — Stores, site, chiffres du serveur

- [ ] Sur l'iPhone, le bouton App Store depuis une épingle Pinterest, puis depuis Safari → passe par `/go/apple` et s'ouvre dans le même onglet (hors code)
- [ ] Les adresses du site saisies dans App Store Connect et la Play Console (assistance, marketing, confidentialité) → chacune ouvre sa page, aucune 404 (hors code)
- [ ] Play Console, l'offre d'essai de l'annuel → éligibilité « Acquisition de nouveaux clients », sans tag `rc-ignore-offer` (vu par Charles le 2026-12-08 ; à revoir si l'essai manque en session 7) (chantier 2)
- [ ] Play Console → la remarque R8 lue (chantier 3)
- [ ] `backend/scripts/prod-events.sql` → l'entonnoir par mur du paywall (chantier 2) ; les pop-ups par raison (montrée, touchée, plus tard, achats sur leur mur) et le coloriage 7 jours après contre 7 jours avant (chantier 6)
- [ ] `prod-events.sql` → les sortes de widgets posées par semaine, les ouvertures par un widget, le retour à J7 et J30 avec ou sans widget ; le bloc du widget 5 (comptes qui l'ont, qui colorient depuis, les jours) et les retours à J7/J30 comptés par un jour colorié depuis un widget (chantier 12, lots 1 et 2)
- [ ] `backend/scripts/prod-sync.sql`, après les essais puis une semaine après la sortie → `cycle_sans_consentement` reste à zéro (points ouverts, Cycle)
- [ ] Les comptes créés pour les essais → supprimés par « Supprimer mes données » (chantier 9, lot 1)

## Si un point échoue

Tout échec se note et se dit à Fable ; ceux-ci ont déjà une suite prévue :
- Un jour se colorie depuis le widget 5 sans déverrouiller l'iPhone → la politique (section 2 « Widgets ») et le registre changent avant la sortie (chantier 12, lot 2).
- L'annulation du rappel du soir depuis l'extension iOS échoue (le rappel de ce jour reste) → l'écrire dans FABLE, sous le lot 2 des widgets (chantier 12, lot 2).
- `cycle_sans_consentement` au-dessus de zéro → un Cycle arrivé sans consentement (une app plus ancienne, ou un chemin qui l'a oublié) (points ouverts, Cycle).
- Le trousseau iCloud trop peu fiable aux essais de la session 6 → le repli prévu : `KeychainKeys.syncedEntry` à `false`, les cas 81 à 83 sortent, le cas 80 garde sa première forme (chantier 9, lot 5).
- La clé de restauration Android défaillante → les replis sans nouvelle app : `./set-prod-env.sh RESTORE_KEYS=off` (tout le lot) ou `RESTORE_KEYS_INVISIBLE=off` (seulement sans compte) ; dans l'app, `RestoreKey.enabled` à `false` sort le lot de la release sans le reste (chantier 9, lot 6).
- « malformed » dans la ligne « Restore key: … » du journal, ou l'attente du premier lancement Android visible → à dire à Fable tel quel (chantier 9, lot 6).
- La nouvelle couche de données à retirer après la sortie → la sortie de secours : l'app 1.4.0 reconstruite sous des numéros de version et de build plus grands (FABLE, « Sortie de secours du chantier 10 »).
