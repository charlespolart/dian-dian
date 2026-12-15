# Brief pour Fable

Point d'entrée de la passe de confirmation puis de la construction.
Rédigé le 2026-11-23, à la fin de la phase de préparation (recherches,
audits, specs, sans code — `docs/ROADMAP.md`, en tête) ; mis à jour le
2026-11-24 avec la spec des stats (seconde version, validée sur maquettes)
et la mise à jour des rappels et de la pop-up qui en découle ; le
2026-11-25 avec la spec du zoom (mois et semaine) et celle des astuces.

**Passe de confirmation faite le 2026-11-25** : `docs/CONFIRMATION.md`
(les contradictions et les trous trouvés en comparant chaque spec au code,
et ce qui a été tranché). Chaque spec finit par une section « Passe de
confirmation du 2026-11-25 ».

Charles est le propriétaire et le seul développeur. Il écrit en français ;
le code, les identifiants et les libellés de configuration (stores,
RevenueCat) sont en anglais ; les textes de l'app vouvoient.

## Ce qu'on attend de toi

1. **Confirmer** : lire chaque spec, vérifier qu'elle se construit telle
   quelle dans le code d'aujourd'hui, signaler les contradictions et les
   trous. Les décisions marquées « décidé » ou « questions closes » sont
   celles de Charles : ne pas les rouvrir sans raison nouvelle. Les
   « *mon choix* » sont des propositions du rédacteur, à discuter si tu as
   mieux.
2. **Construire**, chantier par chantier, dans l'ordre ci-dessous, avec un
   plan par chantier avant le code.

## À lire, dans l'ordre

1. Ce fichier, puis `docs/CONFIRMATION.md` (la passe de confirmation du
   2026-11-25).
2. `docs/ROADMAP.md` : la liste des chantiers et leur historique.
3. Les specs de `docs/superpowers/specs/` datées du 2026-11-23 et du
   2026-11-24 : `reminders-design`, `premium-popup-design`,
   `landing-visits-design`, `stats-design`, et celles du 2026-11-25,
   `tracker-zoom-design` et `feature-tips-design`. Pour les stats, les
   maquettes :
   https://claude.ai/artifact/HVMGhCrPR82sjShMxiht2e, la référence (le
   principe, les neuf modèles, sept histoires de « + » jusqu'aux stats, les
   rappels, Premium). L'ancienne page
   (https://claude.ai/artifact/1rF2wxMQx5fMsxf4Rogz3P) ne fait plus foi.
4. Pour les chantiers 10 et 9, décidés le 2026-11-26 :
   `2026-11-26-offline-sync-design.md` (utiliser l'app sans réseau) et
   `2026-11-25-account-later-design.md` (le compte invisible), dans cet
   ordre. Les 116 cas illustrés, sur lesquels Charles a tranché :
   `2026-11-26-sans-compte-hors-ligne-stories.html`, publiés sur
   https://claude.ai/artifact/RjAYoZx4Cid4tWpgKkY7xj. Chaque cas de la
   page porte le numéro du cas de la spec.
5. `docs/PRICING.md` : prix décidés, paywall à refaire (section « Le
   paywall (pour Fable) »).
6. Au besoin, les recherches : `docs/research/reports/` (rapports) et
   `docs/research/notes/` (sources), plus `docs/research/audit-2026-11-22.md`.

## Les branches

| Branche | Contenu | À faire |
|---|---|---|
| `master` | Production : backend **1.2.1** (2026-11-23), app **1.4.0** ; s'y ajoutent, non publiés, les chantiers 0, 1, le registre, 3 et 10 de la release unique | Base de travail |
| `docs/conversion-retention` | Toute la préparation : docs, recherches, specs, scripts marketing ; plus `.gitignore` (`marketing/out/`, la même ligne que sur master), `ANDROID_RELEASE_PLAN.md` et quatre scripts de lecture `backend/scripts/prod-*.sql` (filtre des comptes internes). Partie de master avant ses trois derniers commits (backend 1.2.1) : le code qu'on y voit n'est pas celui de la production | À fusionner dans master avant de coder (aucun code de l'app ni du serveur ; fusion sans conflit, vérifiée le 2026-11-25) |
| `feat/comment-badge` | App : pastille de commentaire à la place de l'anneau troué ; tuiles Sons et Vibrations qui suivent le thème. Testé, analyse propre, entrées dans `flutter_app/CHANGELOG.md` (Unreleased) | À pousser (au 2026-11-25 elle n'existe que sur la machine de Charles) et à fusionner ; sortira avec la prochaine version de l'app ; les notes des stores devront dire que le repère a changé (celles de 1.4.0 parlent d'« un petit anneau ») |
| `feat/landing-store-by-platform` | Déjà fusionnée et en production (1.2.1) | Peut être supprimée |
| `feat/cell-popup-page-list` | Ancien travail en cours, hors de ce brief | — |
| `feat/android-tooling` | Chantier 3 — fusionné dans master le 2026-11-27 | Peut être supprimée |
| `feat/offline-sync` | Chantier 10 — fusionné dans master le 2026-11-27 (avec le chantier 3) | Peut être supprimée |

## Les chantiers, dans l'ordre

| # | Chantier | Spec | Dépend de | Estimation |
|---|---|---|---|---|
| 0 | Mesure des achats : table brute du webhook RevenueCat (chaque événement, avec la période d'essai, le prix, la devise, l'environnement et les raisons), plateforme et version de l'app acceptées sur `events` | audit, « Trous de mesure » 1 et 2 ; `docs/CONFIRMATION.md`, point 10 | rien (backend seul) | ½ à 1 jour |
| 1 | Compteur de visites du site, avec le regroupement du `ct` Apple par source | `2026-11-23-landing-visits-design.md`, ROADMAP §3 | rien (backend seul) | 3 à 4 jours |
| 2 | Refonte du paywall et du mur des 3 trackers (un seul écran par mur, essai affiché selon l'éligibilité), événements du parcours d'achat ; dans la même version de l'app, le correctif des jours invalides de l'éditeur de jour (`docs/CONFIRMATION.md`, point 27) | `docs/PRICING.md` | les prix en stores (Charles, 1er décembre) | construit le 2026-12-07 (plan `docs/superpowers/plans/2026-12-07-paywall.md`) ; essais en bac à sable à la fin de la release |
| 3 | Outillage Android : AGP 9.1.1, Gradle 9.3.1, Kotlin 2.4.0, `compileSdk = 37` écrit à la main, R8 déjà actif (Dart ≥ 3.12 est acquis : Flutter 3.47.5, Dart 3.13.4) ; fait tôt et testé sur appareil avant d'empiler le reste (plus de release dédiée, voir « Une seule release ») | `ANDROID_RELEASE_PLAN.md` §8 | rien | fait le 2026-11-26 (plan `docs/superpowers/plans/2026-11-26-android-tooling.md`) ; R8 était déjà actif ; fusionné le 2026-11-27 ; essai sur appareil à la fin de la release |
| 4 | Rappels (notifications locales, matin et soir, section Rappels, écran de demande) | `2026-11-23-reminders-design.md` | 3 (le plugin le plus récent exige AGP 9) ; 5, lot 1 (le remplissage et le moment du rappel se règlent à la création et dans les réglages du tracker) ; la date de création du compte dans le bootstrap (backend, avant l'app) | construit le 2026-12-07 (plan `docs/superpowers/plans/2026-12-07-reminders.md`) ; essais sur appareil à la fin de la release |
| 5 | Stats plus utiles, en trois lots : réglages et création, avec le chargement de l'année précédente (lot 1), page Stats (lot 2), estimation et liens (lot 3) | `2026-11-24-stats-design.md` | lot 1 : rien ; lots 2 et 3 : le lot 1 | lot 1 construit le 2026-12-07 (plan `docs/superpowers/plans/2026-12-07-stats-lot1.md`) ; l'année précédente n'a pas eu besoin d'un chargement à part (la copie du téléphone tient toutes les années, chantier 10) ; lot 2 (page Stats) construit le 2026-12-08 (plan `docs/superpowers/plans/2026-12-08-stats-lot2.md`, sa section « Après la relecture des choix » prévaut) ; lot 3 (estimation, liens entre trackers, phrase du jour de la semaine, bande des 60 jours, fenêtre dans la grille) construit le 2026-12-08 (plan `docs/superpowers/plans/2026-12-08-stats-lot3.md`, sa section « Après la relecture des choix » prévaut) ; « stats prêtes » note son jour (`WindowDays.note('stats_ready')`) : pas d'astuce ce jour-là (chantier 8) |
| 6 | Pop-up premium occasionnelle | `2026-11-23-premium-popup-design.md` | 4 (passe après l'écran des rappels), 5 lot 2 (`stats_ready` dévoile une stat Premium prête) et lot 3 (`link_found`) | construit le 2026-12-08 (plan `docs/superpowers/plans/2026-12-08-premium-popup.md`, sa section « Après la relecture des choix » prévaut) ; la mémoire est sur le compte (cinq colonnes de `users`, réunies avec le compte), donnée par une réclamation au serveur ; les réglages sont les variables `UPSELL*` du serveur (`backend/.env.example`), pas un fichier ; un mur par raison (`upsell_trackers`, `upsell_stats_ready`, `upsell_link_found`, `upsell_year_end`) ; un tracker Cycle n'y entre jamais ; la pop-up note son jour (`WindowDays.note('premium_popup')`, et `stats_ready` pour sa raison) : pas d'astuce ce jour-là (chantier 8) |
| 7 | Voir un tracker par mois et par semaine (zoom), et plier la barre d'un glissement | `2026-11-25-tracker-zoom-design.md` ; page d'essai https://claude.ai/artifact/TonXNPhgKSxYvDwVet948j (version 2) | la fusion de `feat/comment-badge` (même fichier, `tracker_grid.dart`) ; après la pop-up (6), *mon choix* du 2026-11-25 | construit le 2026-12-08 (plan `docs/superpowers/plans/2026-12-08-tracker-zoom.md`, sa section « Après la relecture des choix » prévaut ; la note « Construit » de la spec dit ce qui a changé) ; à vérifier sur appareil à la fin de la release : le ressenti du pincement sur l'Android le plus lent, le dépliage de la barre pliée sous la navigation par gestes d'Android (le retour du système part du même bord), les lettres des mois (cibles de 20 à 25 px) sur le plus petit téléphone, un pouce posé sur la grille d'une tablette (il compte comme un premier doigt : un toucher devient un pincement et ne colorie rien, spec point 3), le pincement au trackpad d'un iPad avec clavier |
| 8 | Astuces : les fonctions cachées montrées une à une, carnet d'astuces, événements | `2026-11-25-feature-tips-design.md` ; maquettes https://claude.ai/artifact/3HsujtgXLrre5FbtaViGmE | lot 1 : construit le 2026-12-07 sans champ du serveur (le téléphone a la copie complète depuis le chantier 10 ; plan `docs/superpowers/plans/2026-12-07-feature-tips-lot1.md`) ; 5 lot 1 si déjà là (la roue des réglages pour l'astuce 8) ; lot 2 (astuces du zoom) : construit le 2026-12-08 après le zoom (7), plan `docs/superpowers/plans/2026-12-08-zoom-tips.md` ; les événements avec le registre RGPD ; le lot 1 juste après les rappels (4), *mon choix* du 2026-11-25 | à estimer |
| 9 | Entrer sans mur : compte sans identité créé en coulisse, écran d'accueil à quatre boutons, e-mail par code, créer son compte ou rejoindre le sien, Premium sans compte (achat, restauration, reprise des trackers par l'achat), annonces entre deux téléphones, clé dans le trousseau iCloud, écran « Mes données », clé de restauration Android en dernier lot | `2026-11-25-account-later-design.md` ; cas illustrés `2026-11-26-sans-compte-hors-ligne-stories.html` | 10 (il s'appuie sur la copie du téléphone) ; passe avant 2 (le paywall doit connaître le compte invisible) | à estimer, gros ; le plan commence par les vérifications RevenueCat en bac à sable et sur appareils |
| 10 | Utiliser l'app sans réseau, avec ou sans compte : copie complète sur le téléphone, file des modifications, « le serveur gagne » en cas de conflit, sessions qui durent | `2026-11-26-offline-sync-design.md` ; mêmes cas illustrés | 3 | fait le 2026-11-27 (plan `docs/superpowers/plans/2026-11-27-offline-sync.md`), relu, fusionné ; essais sur deux téléphones à la fin de la release |
| 11 | **Retiré le 2026-12-10 avant publication : plus aucune publicité dans l'app (Charles).** Consentement publicitaire : le formulaire de Google affiché avant la première bannière AdMob d'un compte gratuit là où il est requis (Espace économique européen, Royaume-Uni, Suisse), « Choix publicitaires » dans les réglages, rien pour un compte Premium ; pas d'écran de suivi d'Apple (le formulaire ne le demande pas : aucun message « IDFA » publié dans AdMob — décidé le 2026-12-07). Ajouté le 2026-11-26 : l'app affichait la publicité sans rien demander | `2026-12-07-ad-consent-design.md` ; le constat et ses sources : `docs/REGISTRE.md`, fiche 9 | 9 (son écran d'accueil décide du moment où la première bannière peut apparaître) ; le message de consentement publié dans AdMob (fait le 2026-11-26) | construit le 2026-12-07 (spec `docs/superpowers/specs/2026-12-07-ad-consent-design.md`, plan `docs/superpowers/plans/2026-12-07-ad-consent.md`) ; essais sur appareil à la fin de la release |
| 12 | Widgets de l'écran d'accueil (iPhone et Android), gratuits : lot 1, cinq widgets qui montrent (Aujourd'hui, Mes trackers, Le mois, L'année, et l'écran verrouillé sur iPhone), un toucher ouvre l'app au bon endroit ; lot 2, « Colorier sans ouvrir ». Ajouté le 2026-12-09 : une personne les a demandés par le formulaire de contact ; Charles : gratuits, dans la release en cours | `2026-12-09-widgets-design.md` ; maquettes https://claude.ai/artifact/VdYChGARsQ6MSNZCBFyPXs | lot 1 : 10 (la copie du téléphone), 7 (la vue Mois, pour le widget « Le mois ») ; lot 2 : le lot 1, et son propre spec (le geste entre dans la file hors ligne) | lot 1 construit, relu et fusionné le 2026-12-09 (plan `docs/superpowers/plans/2026-12-09-widgets-lot1.md`, ses « Rulings » à la fin) ; lot 2 : spec approuvé par Charles le 2026-12-09 (`docs/superpowers/specs/2026-12-09-widgets-lot2-design.md`), construit le 2026-12-09 (plan `docs/superpowers/plans/2026-12-09-widgets-lot2.md`), relecture finale puis fusion ; une étape de Charles avant le premier `make prod-ios` (« Ce que Charles fait de son côté ») ; « Quoi de neuf » et notes des stores de la release : annoncer le zoom et les widgets ; essais sur appareil à la fin de la release |
| — | Registre RGPD du projet et politique de confidentialité, en quatre langues ; purge des événements produit au-delà de 13 mois. **Construit le 2026-11-26** : `docs/REGISTRE.md` (onze fiches, les écarts connus), la politique réécrite, la purge, un moyen de tenir une opposition aux événements, les polices du site servies par le site | plan `docs/superpowers/plans/2026-11-26-rgpd-register.md` | — | fait |

Chaque spec finit par une section « Relecture » (du 2026-11-23, ou du
2026-11-24 pour les stats) : les trous trouvés en la relisant comme un
constructeur, réglés ou laissés à Charles.

**Le registre se tient à jour avec le code.** Un chantier qui ajoute une
table, un événement produit, un fournisseur ou une durée complète sa fiche
de `docs/REGISTRE.md` et la politique de confidentialité (quatre langues,
`PRIVACY_UPDATED`) dans le même lot ; `backend/src/lib/registre.test.ts`
échoue tant qu'une table n'est nommée dans aucune fiche.

**Ajouté au chantier 9 par le lot registre (2026-11-26).** Supprimer un
compte doit aussi demander à RevenueCat d'effacer le client : aujourd'hui
il y reste, avec l'identifiant du compte et l'historique d'achat
(`docs/REGISTRE.md`, fiche 4). Le chantier 9 apporte la clé d'API qui le
permet. Il décide aussi du sort de la table `email_verification_tokens`,
vide aujourd'hui. Et la fenêtre de suppression du compte dans l'app doit
dire qu'un abonnement des stores continue de se renouveler tant qu'on ne
l'annule pas chez Apple ou Google (la page web `/delete-account` le dit
depuis le lot registre ; l'app, non).

Calendrier à garder en tête : les prix changent le **1er décembre** ; le pic
de l'année est le **Nouvel An** (une année en pixels commence le 1er
janvier). Décidé le 2026-11-23 : **avant le Nouvel An**, le compteur de
visites (1), le registre et la politique de confidentialité, puis la
refonte du paywall (2) ; **en janvier**, l'outillage Android (3) puis les
rappels (4) ; pas de bilan de fin d'année en 2026. Ajusté le 2026-11-24
(décidé par Charles, voir la spec des stats) : le lot 1 des stats
passe entre l'outillage Android et les rappels, et sort avec eux ou juste
avant ; puis les lots 2 et 3 des stats, puis la pop-up (6).

**Une seule release (décidé par Charles le 2026-11-25).** Tous les
chantiers du tableau se construisent, puis sortent ensemble : une release
du backend, puis une version de l'app. Pas de release intermédiaire. Le
calendrier ci-dessus ne dit donc plus quand chaque chantier sort ; il ne
reste qu'un ordre de construction (*mon choix*, Fable) : 0, 1 et le
registre, qui sont du backend ; 3, l'outillage Android, tôt, pour que
tout le reste soit testé dessus ; puis 10 et 9 (ajoutés le 2026-11-26,
validés par Charles : le hors-ligne d'abord, le compte ensuite, tous deux
avant le paywall) ; puis 11, le consentement publicitaire (ajouté le
2026-11-26) ; puis 2, 5 lot 1, 4, 8 lot 1, 5 lots 2 et 3, 6, 7, 8 lot 2 ; puis 12, les widgets (lot 1, puis lot 2), ajoutés le 2026-12-09 par Charles. Charles sait que l'ensemble ne sortira sans doute pas avant le
Nouvel An. Ce que cela change dans les specs est dans
`docs/CONFIRMATION.md`, « Une seule release ». `master` avance sans
release ; un correctif urgent de la production part du tag.

## Règles du projet

- **Jamais `dart format`** dans `flutter_app` (pas de `page_width`, lignes
  posées à la main jusqu'à ~140 colonnes). Les garde-fous sont
  `flutter analyze`, les tests et `git diff --stat`.
- **L'écran de suivi d'Apple (ATT)** n'est pas dans la release (chantier
  11, décidé le 2026-12-07) : le formulaire de Google ne le demande que si
  un message « IDFA » est publié dans AdMob, et aucun ne l'est.
  L'ajouter plus tard demande trois choses : publier ce message dans
  AdMob ; ajouter `NSUserTrackingUsageDescription` dans `Info.plist`
  (et ses traductions, quatre langues) ; déclarer le « suivi » dans la
  fiche de confidentialité de l'App Store.
- **Mettre Flutter à jour** est possible depuis le chantier 3 (AGP 9.1.1,
  Gradle 9.3.1, Kotlin 2.4.0), comme un chantier à part, testé sur
  appareil : à chaque montée, revoir `compileSdk` (écrit à la main à 37
  tant que Flutter fixe moins), `android.newDsl` et `android.builtInKotlin`
  (`flutter_app/android/gradle.properties`), et aligner les fichiers
  Gradle sur le modèle d'app du nouveau Flutter. Deux choses vues le
  2026-12-07, à traiter dans ce chantier-là et pas avant :
  - l'avertissement du build Android (« plugins that apply Kotlin Gradle
    Plugin : purchases_ui_flutter ») vient de `android.builtInKotlin=false`,
    pas de la version du paquet : de 10.15.2 à 12.1.0, il n'applique
    `kotlin-android` que si le Kotlin intégré d'AGP est éteint. Monter
    RevenueCat ne l'enlève donc pas ; allumer `builtInKotlin` le fera, quand
    tous les paquets le supportent ;
  - iOS : le dépôt central de CocoaPods est en lecture seule depuis le 2
    décembre 2026 (les versions déjà publiées s'installent toujours), et
    RevenueCat 12 ne se distribue plus que par Swift Package Manager, que
    la machine de build a éteint (`enable-swift-package-manager: false`).
    Rester sur `purchases_flutter` 10.x tant que le passage à SPM n'a pas
    été fait et essayé sur appareil ; les versions 10.17 et 10.19.3
    changent des comportements d'achat (`syncPurchases` peut échouer sur
    Android, vérification des droits par défaut), à ne monter qu'avec les
    essais en bac à sable.
- **Aucun déploiement automatique.** Backend : `./release-backend.sh
  patch|minor|major` puis `./deploy-prod.sh` (interactifs, lancés par
  Charles dans un terminal), `./rollback-prod.sh` en secours. App :
  `./release-app.sh` puis `make prod-ios` / `make prod-android` depuis le
  tag. Numéro de build = nombre de commits. La CI teste et construit les
  images, elle ne touche jamais au serveur.
- **Changelogs** : `CHANGELOG.md` technique (section Unreleased, datée par le
  script de release) ; notes des stores dans
  `flutter_app/docs/changelogs/X.Y.Z.md`, quatre langues, ≤ 500 caractères.
- **VIP** : uniquement à la main, jamais par SQL, même pour tester.
- **Base de prod** : lecture seule (`SET default_transaction_read_only = on;`
  en tête), avec le filtre des comptes de test et internes des scripts
  `backend/scripts/prod-*.sql`.
- **Commits** : seulement quand Charles le demande ; vérifier
  `git branch --show-current` avant (il se met sur des tags pour les builds).
- **Couleurs dérivées** : toujours calculées depuis le thème (mélange vers
  la couleur d'écran du thème, jamais vers le blanc ou le noir) ; vérifier
  un thème clair et un sombre (Default, Midnight, Noir).
- **Visuels générés** : les regarder soi-même avant de les montrer.
- **Base locale** : Postgres.app sur le port 5433 ; le conflit de port de
  `make db` est normal.
- **Playbook** : `~/Documents/Coding/playbook`, base de connaissances
  commune à tous les projets. À consulter avant d'intégrer un service tiers ;
  un ajout se propose à Charles, ne se fait pas en cachette. Le compteur de
  visites doit y laisser une fiche (voir sa spec).

## Les essais sur appareil, à la fin de la release

Décidé par Charles le 2026-11-27 : les essais sur appareil se font en une
fois, quand tous les chantiers sont construits ; en attendant, chaque
chantier se teste au mieux sans lui (tests, smoke, scénarios, la vraie app
sur le simulateur iOS par `flutter_app/integration_test/`) et se fusionne.
La liste à faire à la fin :
- chantier 2 (paywall), en bac à sable (TestFlight, piste de test interne
  de Play) :
  - chaque mur : son titre (« Trackers illimités » pour les deux murs des
    trackers, avec « Les comptes gratuits sont limités à 3 trackers ») ;
    l'annuel présélectionné, son prix facturé en premier (« 14,99 $ par
    an »), « soit … par mois » plus petit (iOS l'arrondit vers le bas :
    1,24 ; Android : 1,25) ; l'achat à vie en deuxième carte ; « ou 2,99 $
    par mois » dessous ;
  - l'essai : un testeur neuf lit « 7 jours gratuits, puis 14,99 $ par
    an » ; un testeur iOS qui a déjà eu l'essai ne le lit pas ; un testeur
    Android qui l'a déjà eu non plus. Sur Play, vérifier que l'offre
    d'essai est « Acquisition de nouveaux clients » et sans étiquette
    `rc-ignore-offer` ;
  - un achat annulé (le paywall reste, rien n'est dit) ; la carte de test
    lente d'Android (« Achat en attente… ») ; « Demander l'autorisation
    d'acheter » sur iOS (même message) ;
  - un achat à vie avec un abonnement encore actif : la fenêtre du cas 26
    (résilier, et où) après l'achat — une seule fois —, puis au lancement
    au plus une fois par semaine, jamais sur l'écran d'accueil ni avant
    « Quoi de neuf » ; un achat à vie **remboursé** (bac à sable) avec un
    abonnement : plus aucun rappel (l'app lit le droit Premium, sans fin
    seulement pour un achat à vie tenu) ;
  - toucher deux fois « S'abonner » : une seule feuille du store ; pendant
    l'achat, ni la croix, ni le retour d'Android, ni un toucher à côté ne
    ferment l'écran ;
  - sur un petit iPhone (SE) et un petit Android, en texte normal puis en
    grand texte : le prix de la formule choisie, le bouton, « Restaurer un
    achat » et la mention légale visibles sans défiler ; la mention dit
    App Store sur iPhone, Google Play sur Android, et la fin de l'essai ;
    VoiceOver et TalkBack disent chaque formule et laquelle est choisie ;
  - les événements (`prod-events.sql`, l'entonnoir par mur) ;
  - l'éditeur de jour : du 28 février au 1er mars ; rien après le
    31 décembre ni avant le 1er janvier.
- chantier 3 : Android à trois boutons et à gestes, la bannière sur
  iPhone, achat, restauration, connexion Google, centre client, partage,
  pages légales et sons sous R8 9.1, la remarque R8 de la Play Console ;
- chantier 10 : deux téléphones, l'un en mode avion, H1 à H29 (liste à
  cocher dans la page des cas illustrés), puis une mise à jour depuis 1.4.0
  hors ligne puis en ligne.
- chantier 9, lot 1 : l'écran d'accueil sur un iPhone et un Android
  (quatre boutons de même taille, Apple seulement sur l'iPhone, rien de
  coupé sur un petit téléphone) ; « Continuer sans compte » en mode avion,
  un tracker et des jours, puis le réseau (le compte naît, tout arrive) ;
  une fenêtre Apple ou Google annulée ; une mise à jour de l'app garde le
  compte invisible et sa clé ; sur l'iPhone, désinstaller puis réinstaller
  (le trousseau garde la clé : le compte revient) ; deux téléphones sur un
  compte attaché : « Déconnecter mes autres appareils », « mot de passe
  oublié » sur l'un (l'autre dit pourquoi), la suppression sur l'un
  (l'autre dit « supprimé depuis un autre appareil »), un tracker ouvert
  supprimé sur l'autre. Ces essais créent des comptes invisibles en
  production : les supprimer ensuite par « Supprimer mes données ».
- chantier 9, lot 2 : un vrai e-mail de code reçu dans chaque langue de
  l'app (et l'e-mail de suppression, et celui d'un changement d'adresse) ;
  « Continuer avec un e-mail » sur une adresse neuve puis sur un compte
  d'aujourd'hui (l'avis du mot de passe une seule fois) ; « Mot de passe
  oublié » de bout en bout ; Apple relié par code sur un iPhone, avec une
  adresse qui a déjà un compte ; un code reçu sur une adresse relais
  d'Apple (après l'enregistrement ci-dessous) ; changer d'adresse, puis
  ouvrir le lien d'annulation depuis la boîte mail (la page, puis son
  bouton) ; l'app 1.4.0 contre le nouveau serveur : inscription refusée
  avec son message, connexion, « mot de passe oublié », Apple sur une
  adresse qui a un compte.
- chantier 9, lot 3 : depuis un compte invisible avec des trackers,
  « Créer mon compte » avec une adresse neuve, puis avec Apple sur
  l'iPhone (le compte devient attaché, la clé quitte le trousseau) ;
  « J'ai déjà un compte » vers un compte qui a des points : l'écran « Ce
  compte existe déjà » (les deux côtés, les phrases), « Continuer », le
  message d'ajout, et l'autre téléphone du compte qui dit une fois « …
  depuis un autre appareil » ; la même chose en mode avion juste après
  « Continuer » (« Connexion impossible, réessayez », puis le résultat) ;
  un compte gratuit qui dépasse 3 trackers après la jonction (le choix
  s'ouvre) ; deux appareils Apple sur le même compte invisible (trousseau
  iCloud) : la jonction depuis l'un, l'autre dit « Ce compte a maintenant
  un identifiant… » et, connecté au compte, envoie ce qu'il avait en
  attente ; l'invitation après le 3ᵉ jour colorié, puis le 7ᵉ, une seule
  fois même sur deux téléphones ; changer d'adresse vers un compte vide
  (« remplacé ») puis vers un compte avec des points (« Réunir »).
  Sur simulateur : `cd backend && npx tsx scripts/seed-join-account.ts`
  puis `flutter test integration_test/join_app_test.dart -d <id>` avec
  ses arguments ; l'invitation : `flutter test
  integration_test/invitation_app_test.dart -d <id>` (trousseau du
  simulateur vidé, app désinstallée).
- chantier 9, lot 4 (Premium sans compte), en bac à sable (TestFlight,
  piste de test Play), avec les réglages RevenueCat ci-dessous faits :
  un achat sans compte attaché (l'écran du cas 12 une seule fois, la
  ligne du cas 13 dans la liste) ; « Restaurer les achats » sur un autre
  téléphone du même compte Apple (Premium déplacé : le premier téléphone
  dit le cas 43 tout de suite s'il est ouvert, sinon à l'ouverture), puis
  l'offre « Reprendre mes trackers » (une copie, rien d'effacé ; le
  téléphone d'origine dit le cas 40) et « Non, Premium seulement » (la
  ligne reste dans les réglages) ; un compte attaché qui a acheté, son
  achat restauré sur un téléphone sans compte, puis « Reprendre mon
  Premium » depuis un Android du même compte (cas 44) ; toucher une offre
  déjà achetée (« rien n'a été débité ») ; l'achat à vie restauré après
  la suppression du compte qui l'avait fait ; un remboursement de test
  (Premium prend fin, cas 47) et la fin d'un abonnement de test ;
  « J'ai déjà un compte » depuis un téléphone qui a un achat, vers un
  compte déjà Premium (cas 26 : celui de trop et le lien pour le
  résilier) ; le partage familial d'Apple (Premium, jamais d'offre de
  reprise) ; sur Android, une première ouverture sans aucun geste quand
  le compte Google a déjà l'achat (second chemin du cas 31) ; un compte
  supprimé : son client disparaît de RevenueCat ; après la relecture du
  lot 4 : un paiement refusé avec délai de grâce (Premium reste jusqu'à la
  fin du délai), un passage du mensuel à l'annuel (une seule ligne
  d'achat, Premium jamais coupé), un achat dont le webhook arrive avant la
  vérification de l'app puis « Créer mon compte » depuis le même téléphone
  et la perte de cet achat ailleurs (le bouton « Reprendre mon Premium »
  est là), une restauration qui croise le webhook de transfert (« Cet
  achat était lié à un compte Dian Dian… »), et juste après un achat, si
  l'API de RevenueCat tarde, Premium revient par la synchro. Après chaque essai,
  vérifier dans les journaux du serveur qu'aucune ligne « RevenueCat
  customer … not deleted » ni « Purchase reconcile: … kept » inattendue
  n'apparaît.
  Simulateur (sans achat) : `integration_test/welcome_app_test.dart` et
  `join_app_test.dart` passent avec le lot 4 ; un chemin du lot 4 au
  simulateur demande le serveur local avec `REVENUECAT_STUB=on` sur :3001.
- chantier 9, lot 5 (la clé qui suit, la copie qui revient). Rien de ce
  qui suit ne se voit sur un simulateur : il faut deux appareils Apple sur
  le même compte iCloud, et deux Android. Ce sont les essais de la spec,
  « À vérifier pendant la construction », et ils décident du repli
  ci-dessous.
  Le trousseau iCloud : un compte sans compte sur un iPhone, trousseau
  activé, puis l'app installée sur un iPad du même compte iCloud — l'écran
  d'accueil dit qu'il a trouvé des trackers (cas 80), « Les retrouver
  ici » les ouvre, les deux appareils se synchronisent ; noter le délai
  d'arrivée de la clé sur l'iPad et sur un second iPhone. Une clé écrite
  trousseau iCloud éteint part-elle quand on l'allume ensuite. Sur un
  appareil qui a déjà des trackers sans compte, la clé de l'autre arrive
  ensuite : la fenêtre du cas 82, « Les retrouver ici » (l'écran « Ce
  compte existe déjà », par la clé), puis les deux appareils sur le même
  compte ; « Plus tard », et la ligne reste dans « Mes données » (cas 81).
  Se déconnecter d'iCloud en gardant puis en effaçant les données : ce que
  devient l'entrée synchronisée.
  Changer d'iPhone : un transfert direct (la copie et la clé arrivent :
  l'app entre sans rien demander, cas 84) ; une restauration iCloud sur un
  autre iPhone, trousseau activé (la clé synchronisée arrive : pareil) et
  trousseau éteint (la copie seule : après dix minutes, le compte
  provisoire et son message, cas 85) ; puis le premier iPhone rallumé :
  « Les retrouver ici » depuis l'un réunit, sans tracker en double, ce qui
  a été fait des deux côtés. Une sauvegarde chiffrée sur ordinateur. Le
  transfert qui télécharge depuis iCloud, et la restauration avec la
  protection avancée des données. Désinstaller puis réinstaller : la clé
  est-elle encore là sur les iOS d'aujourd'hui (cas 87).
  Android : avec la sauvegarde Google activée, restaurer sur un autre
  téléphone (la copie arrive sans la clé : les trackers reviennent, cas
  88 ; vérifier que l'app ne repart pas vide et que le stockage sécurisé
  n'a pas été restauré), puis un transfert direct par câble, puis une
  réinstallation sur le même téléphone ; les mêmes, sauvegarde coupée
  (l'écran d'accueil). Un compte supprimé par « Supprimer mes données »
  puis restauré d'une sauvegarde : « Ces trackers avaient été supprimés à
  votre demande le … Ils ne sont pas rétablis. » et rien ne revient (cas 86).
  Deux appareils sur un compte sans compte (cas 55) : « Supprimer mes
  données » sur l'un dit que l'autre sera effacé aussi ; « Créer mon
  compte » sur l'un prévient, et l'autre dit « Ce compte a maintenant un
  identifiant… » avec ses deux boutons — « Continuer sans compte avec les
  trackers de cet appareil », puis plus tard « J'ai déjà un compte » : pas
  de tracker en double.
  « Mes données » (cas 79) sur un iPhone, un iPad et un Android, sans
  compte puis avec : les phrases de « Si je change de téléphone », « Mes
  appareils », et « Sur le serveur » en mode avion.
  Simulateur : `flutter test integration_test/keychain_probe_test.dart -d
  <id>` (ce que fait vraiment le paquet du trousseau) et
  `integration_test/lot5_app_test.dart` (une clé dans le trousseau sans
  copie, une copie sans clé).
- Chantier 9, lot 6 (la clé de restauration Android, cas 89). **Rien de ce
  lot n'a tourné sur un vrai Android** : le code natif est compilé, sa
  seule décision est essayée sur la JVM, et tout le reste l'est contre un
  téléphone logiciel. C'est donc ici que le lot se vérifie, avec un build
  de **release** (R8 n'a jamais vu ce chemin) et le serveur de la release.
  Un seul Android suffit — il faut Android 9 ou plus, les services Google
  Play à jour, un compte Google, la sauvegarde activée et un verrouillage
  d'écran (PIN, schéma ou mot de passe) :
  - se connecter dans l'app (un compte avec une adresse) ; dans
    `prod-accounts.sql`, `cles_creees` monte de 1 ;
  - `adb shell bmgr backupnow app.mydiandian`, désinstaller, réinstaller
    **sans ouvrir l'app**, `adb shell bmgr list sets` puis `adb shell bmgr
    restore <jeton> app.mydiandian` (ou, dans Android Studio, « Backup App
    Data » puis « Restore App data ») ; ouvrir l'app : elle doit être déjà
    dans le compte, sans écran d'accueil, et `rouverts_avec_compte` monte ;
  - avec deux téléphones : le transfert par câble pendant la configuration
    du nouveau, puis la restauration depuis la sauvegarde Google ;
  - refaire l'essai après s'être **déconnecté** sur l'ancien (ou après
    « Déconnecter mes autres appareils » depuis un autre) : écran d'accueil,
    `refus_oublie` monte ;
  - sans verrouillage d'écran : la clé est créée quand même (pour un
    transfert direct seulement) ; avec un téléphone sans services Google
    Play : rien ne se passe, et l'app marche comme avant ;
  - réinstaller sur le même téléphone, **sans** restauration : Google dit
    qu'Android efface la clé avec l'app (écran d'accueil attendu), mais sa
    propre méthode d'essai la fait revenir d'une sauvegarde ; noter ce qui
    arrive, rien n'en dépend ;
  - si `refus_invalide` monte, ou si le journal du serveur dit « Restore
    key: … origin … », lire cette ligne : elle donne la raison et l'origine
    reçue (l'empreinte du certificat qui a signé l'app ; « malformed » si
    ce que le téléphone envoie n'a pas la forme attendue — à me dire) ;
  - **chronométrer le premier lancement d'une installation neuve**, sans
    restauration : avant l'écran d'accueil, l'app demande au téléphone
    s'il tient une clé (sans réseau). Si cela se voit, me le dire : la
    seule borne aujourd'hui est celle de 5 secondes ;
  - côté app, un échec du téléphone se lit dans le journal de débogage
    sous le nom que lui donne Android (`…TYPE_…`), pas sous un nom de
    classe : un build de release les réécrit.
  `RestoreKey.forInvisible` est allumé (2026-12-08, voir plus bas) : les
  mêmes essais sans compte, avec la sauvegarde qui porte la copie — l'app
  doit continuer dans le même compte, sans le message « Ces trackers
  viennent d'une sauvegarde… », et `rouverts_sans_compte` monte. Puis le
  repli : `./set-prod-env.sh RESTORE_KEYS_INVISIBLE=off` (ou un serveur de
  test lancé ainsi), le même essai sans compte donne le message « Ces
  trackers viennent d'une sauvegarde… » (compte provisoire) et
  `refus_sans_compte_coupe` monte ; un compte avec adresse continue comme
  avant. Remettre le réglage ensuite.
- points ouverts (consentement d'un tracker Cycle). Sur un Android **et**
  sur un iPhone, dans les quatre langues au moins une fois :
  - créer un tracker depuis le modèle Cycle : la fenêtre « Données de
    santé » s'ouvre au « + Créer » ; sur le plus petit écran (iPhone SE,
    ou un Android étroit), le texte défile et la question reste collée aux
    deux boutons ;
  - « Annuler » : rien n'est créé, la fiche du modèle reste telle quelle
    (le nom changé, le réglage d'estimation) ; « + Créer » redemande ;
  - « Politique de confidentialité » ouvre la politique dans l'app, à sa
    langue ; on y trouve « Données de santé (tracker Cycle) » ;
  - « J'accepte » : le tracker est créé et ouvert ; le second téléphone du
    compte le reçoit ; hors ligne, il se crée aussi et part au retour du
    réseau ;
  - aucun autre modèle (Sommeil, Humeur, Émotions, Sport) ni un tracker à
    soi nommé « Règles » ne montre la fenêtre ;
  - après les essais, et une semaine après la sortie :
    `cycle_sans_consentement` reste à zéro dans
    `backend/scripts/prod-sync.sql` (un Cycle arrivé sans consentement :
    une app plus ancienne, ou un chemin qui l'a oublié — à me dire).
- chantier 11 (consentement publicitaire) — **sans objet depuis le
  2026-12-10 : plus de publicité, le chantier est retiré ; session 9 de
  `docs/VERIFICATIONS-APPAREIL.md` à la place.** Un build de **débogage** se fait
  passer pour l'Europe : `flutter run --dart-define=AD_CONSENT_GEOGRAPHY=eea
  --dart-define=AD_CONSENT_TEST_DEVICE=<id>` (l'identifiant de test, le SDK
  l'écrit dans les journaux au premier lancement : « Use new
  ConsentDebugSettings.Builder().addTestDeviceHashedId(…) » sur Android,
  « …testDeviceIdentifiers = @[…] » sur iOS) ; ajouter
  `--dart-define=AD_CONSENT_RESET=true` pour repartir d'un téléphone qui
  n'a jamais choisi (sinon, réinstaller). Sur un Android **et** sur un
  iPhone :
  - un compte gratuit : rien sur l'écran d'accueil ni à la création du
    premier tracker ; le formulaire de Google au premier écran avec
    bannière — le tracker que la création du premier tracker ouvre, ou la
    liste —, avant toute bannière, puis la bannière ;
  - avec « Nouveautés » (ou une invitation) ouvert à ce moment : le
    formulaire attend qu'il soit fermé ;
  - un compte **Premium** sur une installation neuve, et après une
    nouvelle connexion : jamais de formulaire, même dans les premières
    secondes (avant que le serveur ait dit qu'il est Premium) ;
  - sur un iPhone neuf où le trousseau ramène la clé d'un compte sans
    adresse (cas 82) : « Ce compte existe déjà », puis « Continuer » vers
    un compte **Premium** — le formulaire qui attendait sous la fenêtre ne
    s'affiche pas, aucune bannière ;
  - « Accepter » puis, après réinitialisation, « Refuser » : la bannière
    reste dans les deux cas ; « Gérer les options » aussi ;
  - Réglages → « Choix publicitaires » (juste après « Politique de
    confidentialité ») ouvre le second formulaire de Google ; en mode
    avion, le message « Connexion impossible, réessayez » ;
  - sur l'iPhone, les **deux** formulaires (consentement et options)
    s'affichent bien — l'app tourne sous UIScene, le SDK les présente
    depuis la fenêtre principale ;
  - un compte Premium : ni formulaire, ni bannière, ni ligne dans les
    réglages ;
  - un premier lancement en mode avion : pas de bannière, pas de message ;
    le formulaire au lancement suivant, avec le réseau ;
  - sans `AD_CONSENT_GEOGRAPHY` (ou avec `other`) : pas de formulaire, pas
    de ligne dans les réglages, la bannière comme avant ;
  - les rapports d'AdMob (« Confidentialité et messagerie ») montrent les
    choix quelques heures plus tard.
- chantier 8, lot 1 (astuces), sur un iPhone et sur un Android, en
  français et en anglais (Charles relit aussi ces deux langues des textes
  `tip.*` et du carnet) :
  - un nouveau compte : l'astuce 1 sur le tracker après l'accueil (après la
    demande des rappels si elle vient) ; toucher la case encadrée, colorier :
    « C'EST ÇA ! » au retour, avec le son ; le lendemain l'astuce 2 ;
  - le pinceau en deux temps ; ranger le pinceau sans colorier : partie ;
  - une astuce sous une fenêtre que l'app ouvre seule (atterrissage,
    invitation) : elle part sans compter, revient à une autre ouverture ;
  - une seule astuce par ouverture ; jamais le jour des nouveautés ; rien
    pendant un geste ni pendant la saisie ; la bulle ne cache jamais sa
    cible (petit téléphone, tablette tournée) ;
  - l'astuce 4 dans la fenêtre d'un jour (cinq cases, aucun commentaire) ;
    l'astuce 9 sur la liste ; l'astuce 8 sur la roue ;
  - un compte ancien (plus de 30 cases, un commentaire, deux trackers) :
    aucune de ces astuces ; le jour de la mise à jour, l'enchaînement
    nouveautés, rappels, astuces reste espacé ;
  - Réglages › Astuces : « x sur 9 » (sur 10 depuis l'astuce des couleurs, 2026-12-10), « Montrer » pour chaque astuce et
    chaque geste (le bord de retour, la date de la fenêtre, la poignée, le
    titre), sa réussite coche la ligne ; un retour par le bord ou le retour
    d'Android note le geste ;
  - Réduire les animations : le cadre fixe, pas de grossissement.
- chantier 8, lot 2 (astuces du zoom), sur un iPhone, un petit Android et
  une tablette, en français et en anglais :
  - l'astuce 5 sur l'année en cours (sept jours ce mois-ci, ou un
    commentaire) : la colonne du mois éclairée, dans les sept thèmes ; les
    deux doigts fantômes s'écartent sur elle sans sortir de l'écran, même
    pour décembre au bord d'un petit téléphone ; la bulle ne couvre ni la
    lettre du mois ni les doigts ; un pincement l'ouvre et dit « C'EST
    ÇA ! » ; la lettre l'ouvre aussi, l'astuce part sans réussite ;
  - l'astuce 6 dès l'entrée dans la vue Mois (après deux pages tournées
    aux flèches), le doigt fantôme au milieu de la page ; un glissement la
    réussit ; un pincement vers la semaine la garde (« … de semaine ») ;
  - l'astuce 7 sur un mois avec un commentaire coupé : la bulle au-dessus
    de la vue Mois, le doigt sur la barre ; un glissement de la barre la
    réussit, le chevron la fait partir ;
  - aucune bulle pendant un chemin, un pincement, un glissement ou un
    pliage, ni au trackpad d'un iPad ;
  - VoiceOver et TalkBack : ni 5, ni 6, ni 7 d'elles-mêmes ; « Montrer »
    les joue ;
  - Réglages › Astuces › « Montrer » de 6 et de 7 : le tracker s'ouvre sur
    la vue Mois de ce mois, l'astuce aussitôt ; « Montrer » de 5 : sur
    l'année ;
  - les astuces 1 et 3 dans les vues Mois et Semaine : le point de la
    ligne du jour encadré, toucher une autre ligne compte.
- chantier 4 (rappels), sur un iPhone et sur un Android 13 ou plus (et un
  Android plus ancien si possible), en français et en chinois :
  - un nouveau compte : aucun rappel le jour de sa création ; le
    lendemain, le soir à 20 h 30 (Android peut le retarder jusqu'à une
    heure), sans nom de tracker par défaut ;
  - la proposition après le premier jour colorié, jamais pendant
    l'accueil ; « Pas maintenant », puis une seule fois un autre jour (un
    compte d'avant cette version : plus jamais) ; « Oui » puis le dialogue
    du système, et aussitôt Réglages › Rappels sans la ligne « coupées » ;
    sur Android, refuser une fois, redire « Oui » : l'écran d'explication
    puis le dernier dialogue ; refusé deux fois : la ligne de Réglages et
    « Ouvrir les réglages » ;
  - Sommeil le matin, Humeur le soir : deux rappels par jour au plus ;
    colorier Humeur avant 20 h 30 fait taire le soir ; colorier sur un
    autre téléphone puis ouvrir celui-ci (synchro) aussi ;
  - trois rappels sans ouvrir l'app : plus rien ; dix jours après la
    dernière ouverture, le dernier message (et pas avant 60 jours le
    suivant) ;
  - un tap : le tracker et l'éditeur du jour quand un seul tracker du
    moment est vide (un tracker abandonné ne compte pas), sinon la liste ;
    au démarrage à froid aussi (iOS avec UIScene compris) ; une fenêtre
    ouverte : le tap attend qu'elle se ferme ; le lendemain, un tap sur le
    même tracker resté ouvert rouvre l'éditeur ;
  - « Nommer mes trackers » : les noms, aussi sur l'écran verrouillé ;
    l'icône (une grille de points) dans la barre d'Android ; aucun rappel
    par-dessus l'app ouverte sur iPhone ; sur Android, un rappel dû pendant
    que l'app est ouverte s'affiche (accepté) et part dès que le tracker est
    colorié ; la catégorie s'appelle « Rappels » (« 提醒 ») dans les
    réglages du téléphone ;
  - redémarrer le téléphone avec des rappels en attente : ils restent
    (Android) ; éteint pendant un moment dû, le rappel en retard part au
    rallumage (accepté) ; une mise à jour de l'app par-dessus elle-même
    garde les rappels ;
  - se déconnecter efface les rappels (plus aucun nom de l'ancien compte) ;
  - changer de fuseau (voyage) puis ouvrir l'app : les heures suivent ; le
    passage à l'heure d'été ou d'hiver garde 20 h 30 ;
  - couper les notifications dans les réglages du téléphone, revenir dans
    l'app : la ligne de Réglages › Rappels, « Activer », puis « Ouvrir les
    réglages du téléphone » ; sur Android, couper seulement la catégorie
    « Rappels » : la même ligne.
- chantier 5, lot 1 (réglages et création), sur un iPhone et un Android,
  en français et en chinois :
  - le serveur au premier démarrage après le déploiement : dans son journal,
    « Trackers recognised from their templates: N », une seule fois (un
    redémarrage ne le relance pas) ; un Sommeil, un Sport, une Lecture faits
    par l'app 1.4.0 ont ensuite le badge « Modèle … · ses phrases restent »
    dans leurs réglages, sans avertissement ;
  - « + » : les neuf modèles en puces ; la fiche de Cycle (« Seulement les
    jours où ça arrive », rappel Non, « Estimer les prochaines règles »
    activé) ; « Créer » ouvre le tracker, légende comprise ; la fiche de
    Sport : passer à « Seulement les jours… » met le rappel sur Non ;
  - un tracker perso : la question dès le nom tapé, « Créer » attend une
    réponse ; « sport » propose le modèle ; après « Créer », le tracker
    s'ouvre tout de suite, l'astuce des couleurs sur « Éditer » (Charles,
    2026-12-10 : plus de légende par-dessus la liste ni de légendes prêtes) ;
  - la légende d'un vieux tracker à deux couleurs : la carte « …, … : ces
    couleurs vont… » à chaque ouverture tant qu'on n'a pas répondu ; « Du
    plus au moins » avec des jours : « Vérifiez l'ordre… », HAUT / BAS, la
    puce « dans l'échelle », « Inverser l'ordre » ; une couleur déjà prise
    refusée ; un tracker qui a deux couleurs identiques (il y en a 18 en
    prod) : la ligne « Deux couleurs identiques… », et recolorer l'une ne
    déplace aucun jour, sur les deux téléphones ;
  - la roue des réglages (barre du haut en portrait, panneau de gauche en
    paysage) : passer à « Seulement quand ça arrive » met le rappel sur
    Non, « RÉTABLIR » le remet ; tout changement arrive sur l'autre
    téléphone, aussi fait hors ligne ;
  - le bloc STATS d'un tracker « seulement quand » : « N fois · depuis X
    j » (ou « jours »), aussi replié ; en janvier, un Cycle de décembre dit
    « 0 fois » et compte ses jours depuis décembre ;
  - l'écran d'accueil d'un nouveau compte : ses six tuiles font les modèles
    d'aujourd'hui (Sommeil : « 9 h et + »… et rappel le matin) ; depuis le
    2026-12-10 : Humeur, Études, Sommeil, Lecture, Sport, Autre… (Études à la
    place d'Habitudes, d'après les premiers trackers en prod) ;
  - une copie qui devient un compte (chantier 9, lot 5) et une jointure
    gardent les réglages.
- chantier 5, lot 2 (page Stats), sur un iPhone et un Android, en français
  et en chinois, en thème clair et en Noir :
  - « détails » sous les stats d'un tracker ouvre la page ; compte gratuit :
    En chiffres, Depuis la dernière fois, Ce mois-ci comparé au mois
    dernier (« Ce jour-là, l'an dernier » est retirée depuis le
    2026-12-14), la liste nommée (« — depuis le … »,
    ou la progression sous le seuil), « Voir toutes mes stats » : le
    paywall montre quatre exemples qu'on fait défiler, au-dessus des
    formules, le prix visible (un iPhone SE fait défiler) ; acheter depuis
    la page la rend Premium aussitôt ;
  - compte Premium : l'ordre des cartes d'un Sommeil, d'une Lecture, d'un
    Cycle, d'une Humeur et d'un perso « sortes » ; Sommeil dit ses nuits en
    heures ; un 1er–6 du mois, Niveau du mois montre le mois complet
    d'avant et la progression du mois en cours ; une année passée affichée,
    « ce mois-ci » est décembre ;
  - « Voir ces jours dans la grille › » : la page se ferme, les autres jours
    s'estompent, le bandeau « … : N en 2026 · … » ; changer d'année garde
    la mise en avant, × ou quitter le tracker l'enlève ; un jour estompé se
    colorie comme les autres ;
  - un tracker de l'app 1.4.0 jamais demandé : « Pour des stats justes » en
    haut ; « Seulement quand ça arrive » met le rappel sur Non ; l'ordre de
    ses couleurs suit sur la même carte, « Du plus au moins » avec des
    jours ouvre la légende pour vérifier ; « Plus tard » : la carte revient
    7 jours après (changer la date du téléphone) ; pas de carte tant que la
    copie complète n'est pas arrivée (première ouverture après la mise à
    jour) ;
  - le filet : un tracker « tous les jours » de plus de 3 semaines, laissé
    vide 7 jours où un autre est colorié : « Une question, une fois » ;
    « Rien ce jour-là » (une Lecture : « Pas lu ce jour-là ») ouvre les
    réglages, remplissage et rappel en surbrillance, « RÉTABLIR » remet le
    rappel ; « Pas encore noté » ne change rien ; la carte ne revient
    jamais, aussi sur l'autre téléphone ;
  - un Cycle : Rythme, Les dernières fois, un écart hors norme « ignoré »,
    « Le compter » le compte et reste compté après avoir relancé l'app ;
  - un « seulement quand » à plusieurs couleurs : choisir le sujet du
    rythme, il arrive sur l'autre téléphone ; supprimer cette couleur le
    vide ;
  - la page en paysage et sur iPad ; un tracker supprimé ailleurs, ou la
    session fermée, pendant que la page est ouverte : elle se ferme.
- chantier 5, lot 3 (estimation, liens), sur un iPhone et un Android, en
  français et en chinois, en thème clair et en Noir :
  - un Cycle à estimation : « Prochaines règles, probablement » en tête, la
    fenêtre (« Entre le … et le … », « Dans … à … jours », puis « D'ici … »
    et « Aujourd'hui, au plus tard » en changeant la date du téléphone),
    jamais « en retard » une fois passée ; la mention ; la bande « Les 60
    derniers jours et la suite » dans la carte du rythme ; la fenêtre en
    pointillé dans la grille (Premium seulement), dans l'anneau
    d'aujourd'hui et sous le badge d'un commentaire, aussi en janvier
    quand elle passe le Nouvel An ; « Le compter » puis retour au tracker :
    la fenêtre suit ;
  - un « seulement quand » sans estimation (Migraine) : « Estimation
    désactivée. » après le rythme, son interrupteur l'active, la carte passe
    en tête ; un rythme irrégulier le dit sans fenêtre ;
  - deux trackers liés (Sommeil et Humeur, quelques semaines) : compte
    gratuit, « Un lien apparaît entre Sommeil et Humeur » sans compte ni
    sens, et la liste nommée ; Premium, les deux phrases du lien et « Voir
    ces jours » ; sous les seuils, la progression et l'exemple ; un compte
    gratuit au-delà de sa limite ne nomme jamais un tracker verrouillé ;
  - la phrase du jour de la semaine au-dessus de son graphique ; le « jour
    préféré » d'Émotions dans « Chaque couleur » ; le paywall montre
    d'abord l'exemple d'un lien.
  - VoiceOver et TalkBack : l'interrupteur de l'estimation se lit avec son
    libellé, la bande des 60 jours en une phrase (ses jours, la fenêtre).
- chantier 6 (pop-up Premium occasionnelle), sur un iPhone et un Android,
  en français et en chinois, avec un compte gratuit de plus de 3 jours (ou
  un serveur de test où `UPSELL_AFTER_DAYS=0` et `UPSELL_EVERY_DAYS=0`) :
  - la limite : 3 trackers (hors Cycle), 5 jours coloriés sur les 14
    derniers ; colorier le jour d'aujourd'hui, ne plus toucher l'écran :
    1,5 s plus tard « Trackers illimités », « Vous avez vos 3 trackers… »,
    « Essayer 7 jours gratuits » pour un testeur neuf (bac à sable),
    « Découvrir » pour un testeur qui a déjà eu l'essai ; le bouton ouvre
    le paywall, la phrase de la pop-up au-dessus des avantages ; « Plus
    tard », le fond ou le retour la ferment, et rien d'autre ne vient ce
    jour-là ; un compte au-delà de sa limite lit « dont 1 verrouillé » ;
  - jamais au milieu d'un rattrapage : un pinceau choisi, plusieurs jours
    coloriés de suite, rien tant que le pinceau reste choisi ; l'éditeur
    du jour ouvert, rien ; un jour colorié d'un autre jour qu'aujourd'hui,
    rien ;
  - jamais le jour de la proposition des rappels, des nouveautés, de
    l'invitation, ni d'un écran Premium vu (ouvrir le mur de l'export puis
    colorier : rien ce jour-là) ; une seule fois par raison, et 14 jours
    entre deux ;
  - « stats prêtes » : un tracker dont une carte Premium est prête
    (« Nouveau pour Sommeil », la carte sur ses propres jours, sans « Voir
    ces jours ») ; « lien » : Sommeil et Humeur depuis quelques semaines
    (« Un lien apparaît », les deux trackers, jamais le sens) ; « fin
    d'année » : la date du téléphone au 26 décembre 2027, 30 jours
    coloriés en 2027 (« Votre année 2027 ») ;
  - un tracker Cycle ne compte jamais (ni troisième tracker, ni sujet, ni
    lien), et colorier son jour d'aujourd'hui ne la fait jamais venir ;
  - le téléphone mis en veille juste après avoir colorié (pendant les
    1,5 s, ou pendant la réclamation) : rien au retour ;
  - deux téléphones du même compte : une pop-up montrée sur l'un ne
    revient jamais sur l'autre ; en mode avion, rien ; un compte Premium,
    jamais ; un compte sans adresse dans sa première semaine :
    l'invitation d'abord ;
  - un petit téléphone et le paysage : les deux boutons visibles ;
    VoiceOver et TalkBack : le titre lu comme un en-tête, les deux actions
    comme des boutons ;
  - `backend/scripts/prod-events.sql` lit ensuite les pop-ups par raison
    (montrée, touchée, plus tard, achats sur leur mur) et le coloriage 7
    jours après contre 7 jours avant.
- chantier 12, lot 1 (widgets), sur un iPhone (iOS 17 ou plus) et un
  Android, en français et en chinois, avec un compte qui a des trackers
  (dont un Cycle et un « seulement quand ») :
  - ajouter chacun : sur iPhone « Aujourd'hui », « Mes trackers », « Le
    mois », « L'année » et, sur l'écran verrouillé, le cercle et la bande ;
    sur Android les quatre, depuis le sélecteur de widgets (leurs aperçus,
    leurs noms et descriptions dans la langue du téléphone). Sur Android,
    le choix du tracker s'ouvre à l'ajout (1, 3, 4), le widget est dessiné
    dès qu'on choisit, « Annuler » ou le retour n'ajoute rien ; un appui
    long, « Reconfigurer », rouvre le choix et redessine aussitôt. Sur
    iPhone, « Modifier le widget » propose tous les trackers ouverts, le
    Cycle compris ; sans choix, le premier qui n'est pas un Cycle ;
  - l'aspect, à côté des maquettes : les polices de l'app (Silkscreen pour
    les noms, DotGothic16), le point du jour en grand et son libellé, « À
    colorier » en pointillé, l'anneau du jour, les jours à venir pâles ;
    les thèmes clairs et Minuit ; sur Android, chaque widget agrandi et
    réduit (le contenu reste centré, « Mes trackers » garde ses quatre
    lignes) ; un tracker au nom long coupé par « … » ;
  - toucher chacun, l'app tuée, puis l'app en arrière-plan : « Aujourd'hui »
    d'un tracker « tous les jours » pas encore colorié ouvre la fenêtre du
    jour, sinon la vue Année ; « Mes trackers » ouvre le tracker de la
    ligne touchée, la liste ailleurs ; « Le mois » la vue Mois de ce mois,
    « L'année » la vue Année de cette année, même quand ce tracker est déjà
    à l'écran sur une autre année ; l'écran verrouillé, la liste. Sur
    Android, rouvrir ensuite l'app depuis les Récents ne refait pas le
    toucher ;
  - un jour colorié dans l'app : le widget suit en quelques secondes, et
    dès que l'app passe en arrière-plan ; le thème et la langue changés
    dans l'app : les widgets suivent ; la langue du téléphone changée :
    « Ouvrez Dian Dian » suit sur Android ;
  - minuit, l'app fermée : le lendemain matin le jour a avancé (la semaine,
    l'anneau, « À colorier ») ; le 31 décembre au soir (date du
    téléphone), le 1er janvier la semaine montre encore lun. 28 – jeu. 31,
    le mois et l'année repartent vides ; sur Android, l'heure ou le fuseau
    changés dans les réglages du téléphone redessinent les widgets ;
  - se déconnecter : tous les widgets disent « Ouvrez Dian Dian », sans
    que l'app plante (sur iPhone, l'effacement passe par notre canal) ; se
    déconnecter, ou colorier puis quitter l'app, sur un réseau faible (mode
    Avion juste après, ou un portail Wi-Fi) : le widget suit quand même ; se
    reconnecter à un autre compte : ses trackers, jamais ceux du premier ;
    un tracker choisi puis supprimé ou verrouillé (compte gratuit au-delà
    de 3) : le widget prend le premier tracker ouvert qui n'est pas un
    Cycle ; seulement des Cycle : « Créez un tracker dans Dian Dian » ;
  - un tracker Cycle n'est jamais dans « Mes trackers » ni compté par
    l'écran verrouillé ; il n'apparaît que dans un widget où on l'a choisi ;
  - StandBy (iPhone en charge, à l'horizontale, verrouillé) : noms, libellés
    et points masqués selon le réglage du téléphone ;
  - VoiceOver et TalkBack : chaque widget lu comme une phrase (« Humeur,
    mercredi 9 décembre : Bien », « Humeur, décembre : 8 jours coloriés »),
    « Mes trackers » la date puis une phrase par ligne, l'écran verrouillé
    « 2 trackers sur 4 coloriés aujourd'hui » ;
  - Android : « L'année » en 4×4 sur un téléphone à haute densité et sur un
    lanceur Samsung (taille de l'image, coins arrondis, netteté) ; un
    widget 2×2 étiré en largeur : son contenu centré, à sa taille ;
  - `backend/scripts/prod-events.sql` lit ensuite les sortes de widgets
    posées par semaine, les ouvertures par un widget, et le retour à J7 et
    J30 avec ou sans widget.
- chantier 12, lot 2 (« Colorier sans ouvrir »), sur le même iPhone et le
  même Android, avec un tracker de 3 couleurs, un de 7 et un rappel du soir
  programmé :
  - l'ajouter (iPhone : widget moyen ; Android : 4×2, choix du tracker à
    l'ajout) ; l'aspect, à côté des maquettes : le point du jour et son
    libellé à gauche, les couleurs à droite, l'anneau sur la couleur du
    jour, « … » au-delà de cinq, « Ajoutez des couleurs dans Dian Dian »
    pour un tracker sans couleur ; sur Android, réduit et agrandi, chaque
    zone de toucher sur son bouton ;
  - toucher une couleur l'app tuée, puis en arrière-plan, puis l'app
    ouverte (Android : la copie la prend aussitôt), puis en mode Avion :
    tous les widgets la montrent aussitôt ; la même couleur l'enlève ; une
    autre la remplace ; un jour avec un commentaire : sa couleur ouvre le
    jour dans l'app au lieu de l'effacer ; « … » ouvre la fenêtre du jour ;
  - ouvrir l'app ensuite : le jour est colorié dans le tracker, sans
    message « Synchronisé », et part au serveur (un autre téléphone du
    compte le reçoit) ; un jour changé entre-temps sur un autre téléphone :
    le message habituel de ce qui n'a pas été gardé ;
  - le rappel du soir : colorier depuis le widget le dernier tracker qu'il
    attendait l'annule (il ne vient pas) ; ouvrir l'app ne le reprogramme
    pas ; sur iPhone, l'annulation depuis l'extension (si elle échoue, le
    rappel de ce jour reste : l'écrire ici et le dire à Charles) ; sur
    Android, redémarrer le téléphone ne le fait pas revenir ;
  - iPhone verrouillé, le widget dans l'affichage du jour (et en mode En
    veille) : toucher une couleur demande de déverrouiller ; rien n'est
    colorié sans (si un jour se colorie sans déverrouiller : le dire à
    Charles, et la politique, section 2 « Widgets », et le registre
    changent avant la sortie) ;
  - le téléphone réglé au 1er janvier, l'app pas encore rouverte : le
    widget 5 colorie le jour de l'an (le résumé va jusqu'au 31 janvier) ;
  - laisser le widget montrer hier (téléphone hors réseau après minuit,
    avant qu'il se redessine) : toucher colorie hier, pas aujourd'hui ;
  - VoiceOver et TalkBack : « Colorier : Repos », « Séance, choisi »,
    « Toutes les couleurs, dans Dian Dian » ;
  - Android, sur un lanceur Samsung (One UI) et sur le lanceur Pixel, le
    widget 5 et « Mes trackers » redimensionnés : chaque couleur touchée
    est celle dessinée sous le doigt, chaque ligne ouvre son tracker ; le
    dessin remplit le widget (étiré s'il le faut, plus de bandes vides) ;
  - `backend/scripts/prod-events.sql` lit ensuite le bloc du widget 5 (les
    comptes qui l'ont, ceux qui colorient depuis, les jours) et les retours
    à J7/J30 comptés par un jour colorié depuis un widget.

## Le repli du trousseau synchronisé (chantier 9, lot 5)

La spec le prévoit : si le trousseau iCloud se révèle trop peu fiable aux
essais ci-dessus, seule l'entrée propre à l'appareil est gardée. C'est une
constante, `KeychainKeys.syncedEntry` dans
`flutter_app/lib/services/keychain_keys.dart` : à `false`, l'entrée
synchronisée n'est plus ni écrite ni lue, les cas 81 à 83 sortent, le cas
80 ne garde que sa première forme (cas 87 et 90), et les cas 84 à 88
tiennent sans le reste. Rien d'autre à changer ; les tests du module
couvrent les deux valeurs. Les entrées déjà synchronisées par une version
sortie resteraient dans le trousseau des personnes, sans effet.

Ce que le lot 5 laisse, à savoir avant de sortir :
- **Le risque connu du cas 90 s'élargit.** Qui a la clé d'un compte sans
  compte l'ouvre, et rien ne ferme de loin la session d'un tel appareil
  (un téléphone cédé sans être effacé). Réunir deux comptes par la clé
  donne au compte qui reste les clés des deux : tout appareil qui a eu
  l'une ou l'autre l'ouvre. Écrit dans `docs/REGISTRE.md` (fiche 2), pas
  dans la politique publique ; créer un compte retire toutes les clés.
- Un compte **attaché** dont le jeton est resté dans le trousseau d'un
  iPhone après une réinstallation se rouvre comme aujourd'hui : la spec
  ne le change pas.
- Des choix de Fable que Charles peut reprendre : un compte né d'une
  copie cesse d'être provisoire quand l'original n'a pas été rouvert
  depuis 30 jours (`COPY_IDLE_DAYS`) ; l'iPhone attend dix minutes la clé
  du trousseau avant de faire d'une copie un compte provisoire
  (`AuthProvider.keyWait`) ; au plus 10 copies par heure et par adresse IP
  (`COPIES_PER_HOUR`) ; c'est le téléphone, pas le serveur, qui choisit
  les identifiants d'un compte né d'une copie.
- La clé de restauration Android (cas 89) est le lot 6 : section suivante.

## La clé de restauration Android (chantier 9, lot 6)

Google Play l'exige à partir d'avril 2027 de toute app qui propose une
connexion, facultative ou non ([la règle](https://support.google.com/googleplay/android-developer/answer/17492799)).
Plan : `docs/superpowers/plans/2026-12-07-account-later-lot6.md` (ce que la
documentation de Google établit, les treize choix et leur relecture).

**Les replis, chacun en une ligne :**
- `RestoreKey.enabled` (`flutter_app/lib/services/restore_key.dart`) à
  `false` : l'app ne crée ni ne lit aucune clé. La décision 15 de la spec
  (« peut sortir de la release sans emporter le reste ») tient là.
- `RESTORE_KEYS=off` sur le serveur (`./set-prod-env.sh RESTORE_KEYS=off`) :
  les quatre routes répondent 404 et le serveur ne dit plus aux Android de
  créer une clé — sans nouvelle version de l'app.
- `RestoreKey.forInvisible`, **allumé** (décidé le 2026-12-08, Charles :
  « fais selon tes recommandations, et pas de on fera plus tard ») : un
  compte sans identité reçoit une clé de restauration lui aussi, et
  changer d'Android sans compte continue dans le même compte (cas 84) au
  lieu de faire un compte provisoire de la copie (cas 85 : le message
  « Ces trackers viennent d'une sauvegarde… », et l'original laissé à
  l'effacement automatique). Quand l'ancien Android sert encore, deux
  Android partagent alors un compte sans identité, ce que la spec rangeait
  dans ses non-objectifs (une note datée y renvoie ici) ; le risque est
  pesé dans l'analyse d'impact de `docs/REGISTRE.md`, fiche 3. La politique
  dit la clé « avec ou sans adresse ».
- `RESTORE_KEYS_INVISIBLE=off` sur le serveur
  (`./set-prod-env.sh RESTORE_KEYS_INVISIBLE=off`) : le repli de la ligne
  du dessus, sans nouvelle version de l'app. Un compte sans identité n'est
  plus prévenu et ne fait plus de clé ; une clé qu'il avait faite reste
  gardée avec sa session mais n'ouvre rien tant que le réglage est éteint (`/restore` répond « pas ici » : la copie devient un
  compte provisoire, cas 85) ; compté `refus_sans_compte_coupe` dans
  `backend/scripts/prod-accounts.sql`. Les comptes avec une identité
  gardent leur clé. Le démarrage du serveur le dit dans son journal.

**Ce qui est fixé pour de bon :** le nom sous lequel les clés sont créées,
`diandian.overridedev.com` (`RESTORE_KEY_RP_ID` côté serveur,
`RestoreKey.rpId` côté app, comparés par la suite de bout en bout). Ce
n'est qu'un nom — Google n'y vérifie rien, aucun fichier n'est à héberger —
mais une clé créée sous un nom est refusée sous un autre : si le site
change un jour de domaine, ce réglage ne change pas.

**Ce que le lot laisse, à savoir avant de sortir :**
- **Pas de `BackupAgent`.** La clé est lue à la première ouverture sans
  session, ce que la règle admet en toutes lettres (« upon first launch on
  the new device »). Google recommande pourtant de rétablir la session en
  arrière-plan, pendant la restauration, quand la sauvegarde de l'app est
  permise (c'est notre cas), annonce des précisions « in the coming
  months », et pourrait mesurer la part des téléphones restaurés où la clé
  a été lue : quelqu'un qui n'ouvre pas l'app ne compte pas. **Relire la
  règle avant avril 2027.**
- **Se déconnecter sur l'ancien téléphone avant d'ouvrir le nouveau** : la
  clé n'ouvre plus rien, il faut se reconnecter. Google conseille de la
  garder valable quelque temps ; la spec, relue pour un téléphone volé ou
  prêté, la tue tout de suite, et c'est elle qui est suivie.
- **Premier lancement sans réseau, puis « Continuer sans compte »** : l'app
  a maintenant une session, elle ne demande plus la clé que Google avait
  portée ; il faudra se connecter à la main. (La clé portée reste sur le
  téléphone, sans effet, jusqu'à ce qu'une session en crée une autre —
  tout de suite, `RestoreKey.forInvisible` étant allumé.)
- **« Déconnecter mes autres appareils » et un mot de passe changé font
  aussi oublier la clé du téléphone qui le demande** (il en recrée une au
  renouvellement suivant) : une copie de cette clé, portée sur un
  téléphone prêté ou volé et pas encore ouvert, n'ouvre plus rien. La spec
  ne demandait que les sessions fermées ; coût : un téléphone neuf
  restauré d'une sauvegarde faite avant doit se connecter à la main.
- **Une clé refusée reste sur le téléphone et n'est redemandée que le
  lendemain** (refus du serveur, lot éteint, trois lectures ratées de
  suite). Aux essais : après un refus, attendre un jour, ou effacer les
  données de l'app, ou réinstaller.
- **Une session garde ses trois dernières clés** : une clé créée sans
  sauvegarde ne suit qu'un transfert direct, et Google a pu la porter
  avant que l'ancien téléphone en recrée une ; elle doit ouvrir encore.
- **Une déconnexion faite hors ligne** est maintenant dite au serveur au
  retour du réseau (au plus cinq en attente) : avant ce lot, sa session
  restait ouverte côté serveur jusqu'à l'expiration de ses jetons.
- **Une session dont le jeton s'est périmé sans que le serveur l'ait
  fermée** (« Reconnectez-vous ») garde sa clé de restauration : au
  lancement suivant, si la session vit encore côté serveur, l'app y
  retourne sans rien demander.
- Une phrase du lot 5 était fausse : la clé de restauration n'est **pas**
  le remède d'une réinstallation sur le même téléphone (Android l'efface
  avec l'app, d'après Google). Réinstaller sur le même Android sans compte
  donne toujours un compte provisoire et un original laissé à
  l'effacement automatique.
- Des choix de Fable que Charles peut reprendre : 5 secondes d'attente au
  plus avant l'écran d'accueil ; 10 secondes au plus pour un appel au
  téléphone ; un défi vaut 5 minutes ; un téléphone qui ne peut pas créer
  de clé n'est plus sollicité pendant 30 jours ; une clé créée sans
  sauvegarde (pas de verrouillage d'écran ce jour-là) est recréée 7 jours
  plus tard ; trois échecs de lecture de suite valent un refus (un jour).

## Vérifier

- App : `make test` (analyse Flutter + tests + typecheck du backend).
- Backend : `cd backend && npx tsx --test "src/**/*.test.ts"` ; la suite
  smoke `npx tsx scripts/smoke.ts` contre un backend local lancé.

- Hors ligne (chantier 10) : `cd backend && npx tsx scripts/sync-scenarios.ts`
  (les cas à deux téléphones H17 à H29) et
  `cd flutter_app && flutter test integration/backend_e2e_test.dart`, contre
  un backend local lancé.

## Sortie de secours du chantier 10 (choix 9 de la confirmation)

Si la nouvelle couche de données de l'app devait être retirée après la
sortie, l'app 1.4.0 se reconstruit telle quelle : le serveur garde les
routes qu'elle utilise, et ce qu'elle y écrit compte comme un autre
appareil pour les téléphones encore sur la nouvelle version (cas H26).

1. `git switch -c release/back-to-1.4.0 app-v1.4.0`, puis donner dans
   `flutter_app/pubspec.yaml` un numéro de version plus grand que celui de
   la release retirée (les stores refusent un numéro plus petit).
2. Le numéro de build est le nombre de commits, plus petit sur cette
   branche que sur la release retirée : l'imposer plus grand,
   `make prod-ios BUILD_NUMBER=<n>` et `make prod-android BUILD_NUMBER=<n>`
   (une variable donnée à `make` remplace celle du `Makefile`).
3. Les notes des stores le disent : ce qui avait été fait hors ligne et
   n'était pas encore envoyé reste sur le téléphone, dans un fichier
   (`dian_<compte>.db`) que l'app 1.4.0 ne lit pas ; tout ce qui était déjà
   envoyé est sur le serveur. L'app 1.4.0 relit le serveur à l'ouverture.
4. Le backend, lui, ne revient pas en arrière en deçà de la version de cette
   release tant qu'une app qui synchronise est installée : elle a besoin de
   `/api/sync` et des numéros. Retirer l'app ne demande rien au serveur.

## Au déploiement de la release (chantier 9)

- Chantier 9, lot 6 : **rien n'est obligatoire.** Au démarrage le serveur
  dit « Restore keys: on, every Android origin accepted (no
  ANDROID_CERT_SHA256) » : c'est le réglage par défaut, et il est sûr
  (seuls les services Google Play signent avec une clé, et seulement pour
  l'app qui l'a créée). Pour restreindre quand même aux certificats de
  l'app : `./set-prod-env.sh ANDROID_CERT_SHA256=AB:CD:…` avec l'empreinte
  SHA-256 lue dans la Play Console (Tester et publier › Intégrité de
  l'app › Signature d'application), plus celle de la clé d'importation,
  séparée par une virgule, si un build de release est installé hors du
  Play Store. Une empreinte mal écrite empêche le serveur de démarrer
  (il le dit) ; une empreinte fausse fait monter `refus_invalide` dans
  `prod-accounts.sql`. Ne jamais poser `RESTORE_KEY_RP_ID`. La migration
  0043 crée deux tables et une colonne, sans rien réécrire.

- Chantier 9, lot 4 : la clé RevenueCat (`REVENUECAT_API_KEY`, « Customer
  information : Read & write ») est déjà dans `/srv/dian-dian/.env` ; ne
  jamais y poser `REVENUECAT_STUB` (le serveur refuserait de démarrer).
  Juste après le déploiement, une fois : `docker compose exec backend node
  dist/scripts/rcBackfill.js --dry-run` (il dit combien d'achats
  d'aujourd'hui RevenueCat reconnaît), puis sans `--dry-run` ; le relancer
  s'il dit « unanswered ». Au démarrage le serveur dit une fois s'il n'a
  pas de clé.

- Les e-mails partent en production d'eux-mêmes (`EMAIL_SEND` vaut
  `NODE_ENV=production`) ; ne jamais poser `OAUTH_TEST_TOKENS` sur le VPS
  (le serveur refuserait de toute façon ses jetons en production).

- Entre `drizzle-kit migrate` et le redémarrage, l'ancien backend répond
  500 aux connexions et aux renouvellements (`session_id` devenu
  obligatoire) : les apps le prennent pour une coupure réseau et
  réessaient. Enchaîner les deux sans attendre.
- IPv6 : le VPS n'en a pas (vu par Charles dans Vultr le 2026-11-28 :
  « a subnet has not yet been assigned »), donc pas d'AAAA et tous les
  clients arrivent en IPv4, sous leur vraie adresse. Avant d'activer un
  jour l'IPv6 du serveur, vérifier ce que le backend voit pour un client
  IPv6 (une connexion refusée exprès en `curl -6`, puis l'adresse écrite
  au journal) : derrière Caddy en réseau Docker ponté, sans l'IPv6 de
  Docker, tous les clients IPv6 paraîtraient sous l'adresse de la
  passerelle et partageraient chaque limite par adresse (création de
  comptes invisibles, connexion, mot de passe oublié). Corriger alors par
  `network_mode: host` pour Caddy, ou l'IPv6 de Docker.

## Ce que Charles fait de son côté (hors code)

- Chantier 12 (widgets), avant le premier `make prod-ios` de la release :
  ouvrir `flutter_app/ios/Runner.xcworkspace` dans Xcode, cible Runner
  puis cible DianDianWidgets, onglet « Signing & Capabilities » : équipe
  MKW79AHB7A, signature automatique, et « App Groups » coché avec
  `group.app.mydiandian` sur les deux. Xcode enregistre alors le groupe et
  l'identifiant `app.mydiandian.widgets` dans le compte développeur et
  refait les profils ; rien à ajouter dans App Store Connect (l'extension
  part dans l'app). Sans cette étape, l'archive échoue à la signature.
  **FAIT par Charles le 2026-12-10** : les deux cibles vues dans Xcode
  (équipe OVERRIDE, signature automatique, `group.app.mydiandian`, profil
  géré par Xcode, aucune erreur).
- Notes de la release (« Quoi de neuf », `flutter_app/lib/data/whats_new.dart`,
  et notes des stores, `flutter_app/docs/changelogs/X.Y.Z.md`, quatre
  langues) : annoncer le zoom (mois, semaine) et les widgets, gratuits.

- Chantier 9, lot 2 : enregistrer chez Apple le domaine d'envoi des
  e-mails (« Sign in with Apple for Email Communication » : le domaine
  `diandian.overridedev.com` et l'adresse `contact@diandian.overridedev.com`,
  avec SPF et DKIM chez Resend) ; sans cela, les codes et les e-mails vers
  une adresse relais d'Apple n'arrivent pas.
  **FAIT par Charles le 2026-12-10** : sources `diandian.overridedev.com`,
  `send.diandian.overridedev.com` (le domaine d'enveloppe de Resend) et
  `contact@diandian.overridedev.com`, SPF vert pour les trois (les anciennes
  `overridedev.com` et `noreply@overridedev.com` restent). Jusque-là, seules
  les anciennes étaient enregistrées : depuis le changement d'expéditeur du
  2026-10-15, les e-mails vers les adresses relais ne passaient sans doute
  pas. L'essai réel : session 8.
- Le compte de revue des stores garde son mot de passe : les relecteurs
  passent par « Continuer avec un e-mail » puis « Utiliser mon mot de
  passe » (pas de code fixe sur le serveur). Le dire dans les notes de
  revue d'App Store Connect et de la Play Console.

- Programmer les nouveaux prix dans App Store Connect au plus tard le 28 ou
  le 29 novembre ; Google Play à la main le 1er décembre, pays par pays. **FAIT** :
  Charles, le 2026-12-10, les prix des deux stores à jour.
- Charger les nouvelles images App Store (en-tête, recherche), retirer
  l'image universelle ; soumettre le message de résiliation (avec Premium
  Yearly).
- Google Play : bannière d'essai à vérifier sur un téléphone, abonnement à
  renommer « Dian Dian Premium », délai de grâce, packages RevenueCat.
  **FAIT le 2026-12-10** : le nom, et les packages (chacun porte son
  produit Play, lu par l'API de RevenueCat), et le délai de grâce (Play 7
  jours sur le mensuel, 14 sur l'annuel ; App Store 16 jours, tous les
  renouvellements, production et bac à sable). Reste la bannière
  (session 7).
- Chantier 9, lot 4, dans RevenueCat avant les essais en bac à sable : le
  réglage de restauration « Transfer to new App User ID » (Project
  settings → General), l'achat à vie Android non consommable (ci-dessous),
  le partage familial d'Apple activé pour les produits qui l'ont dans App
  Store Connect. Fait par Charles le 2026-12-01 : « Transfer to new App
  User ID » vérifié (sans réglage séparé pour le bac à sable), et la clé du
  serveur a reçu « Project configuration : Read only » — il lit le nom des
  produits et limite un « Reprendre mon Premium » à l'app du store.
- Vérifier dans RevenueCat que l'achat à vie Android est déclaré
  « non-consumable » : sinon le SDK le consomme, Google le laisse racheter et
  « Restaurer » ne le retrouve plus (trouvé par la recherche du 2026-11-25,
  `docs/research/2026-11-25-hors-connexion-et-sans-compte.md`).
  **FAIT** : vu par Charles le 2026-12-10, `dian_dian_premium_lifetime`
  (Play Store, publié) est « Non-consumable » dans RevenueCat.
- Relever les premiers téléchargements iOS et les nouveaux utilisateurs
  Android du 28 septembre au 22 novembre, pour mesurer combien de personnes
  s'arrêtent à l'écran de connexion (même document, « Ce que je
  recommande »).
- **Avant la sortie de la release** (points ouverts, 2026-12-08 ; le
  serveur garde maintenant des données de santé) :
  - **Vultr, avenant de traitement (DPA)** : ticket envoyé le 2026-12-08 ;
    Vultr le fait signer par DocuSign (signataire : Charles Polart,
    président d'OVERRIDE, contact@diandian.overridedev.com ; réponse
    envoyée, avec la question du mécanisme de transfert). Reste : signer le
    DocuSign, puis donner à Fable la date et le mécanisme confirmé, pour
    `docs/REGISTRE.md` (« Sous-traitants » et « Écarts connus »).
  - **FAIT par Charles le 2026-12-08** (détail dans `docs/REGISTRE.md`,
    « Déclarations aux stores ») : Play « Applis de santé » (Suivi des
    règles, Gestion du sommeil, Activité et remise en forme) et « Sécurité
    des données » (santé et activité physique ajoutées, plus ce qui
    manquait déjà : position approximative, interactions avec l'appli,
    identifiants de l'appareil, historique des achats) ; App Store « App
    Privacy » (Santé, Activité physique, Achats, Interaction avec le
    produit, Données publicitaires, Emplacement approximatif, les trois
    Diagnostic) et classification d'âge (9+ : « Sujets de santé ou de
    bien-être » Oui, « Informations médicales » Aucun). Catégorie App
    Store Productivité / Style de vie : pas de déclaration de dispositif
    médical.
  - **Play Console → Data safety, à la publication de la release (pas
    avant)** : « Collecte des données et sécurité », méthodes de création
    de compte : cocher « Nom d'utilisateur, mot de passe et autres méthodes
    d'authentification » à la place de « Nom d'utilisateur et mot de
    passe » (le code par e-mail ouvre ou crée un compte sans mot de passe,
    chantier 9) ; garder « OAuth ». Les URL de suppression ne changent pas
    (`/delete-account`, corrigée le 2026-12-08 pour un compte sans adresse).
  - **À chaque nouvelle donnée, SDK ou finalité** : mettre à jour les deux
    déclarations en même temps que la politique (la liste est au
    registre).
  - **La pop-up Premium occasionnelle (chantier 6) est allumée par défaut**
    à la sortie, avec ces réglages (variables du serveur, décrites dans
    `backend/.env.example`, lues au démarrage ; une valeur fausse empêche
    le serveur de démarrer et la nomme) : `UPSELL=on` (`off` l'éteint
    partout), `UPSELL_TRIGGERS=trackers,stats_ready,link_found,year_end`,
    `UPSELL_AFTER_DAYS=3` (pas avant le 3e jour du compte),
    `UPSELL_EVERY_DAYS=14` (au moins 14 jours entre deux),
    `UPSELL_REFUSALS=2` (deux « Plus tard » de suite l'arrêtent),
    `UPSELL_TRACKERS_DAYS=5` et `UPSELL_TRACKERS_WINDOW=14`,
    `UPSELL_YEAR_END_DAYS=30`. `UPSELL_REFUSALS_SINCE=<date>` remet les
    refus à zéro pour ceux d'avant cette date (pas l'opposition d'une
    personne). Rien à faire si ces valeurs conviennent : Charles, le
    2026-12-09, la garde allumée avec ces valeurs.
  - Si quelqu'un s'oppose à la pop-up Premium : transmettre sa demande à
    Fable, qui lance la requête de la fiche 2 du registre (par l'adresse
    du compte ; pour un compte sans adresse, par l'identifiant que porte un
    message écrit depuis l'app).
  - **Play Console, l'offre d'essai de l'abonnement annuel** : l'éligibilité
    « Acquisition de nouveaux clients » est vérifiée (capture du
    2026-12-08) et ses tags ne contiennent pas `rc-ignore-offer` (vérifié
    par Charles le 2026-12-08).
- Au déploiement de la release : les sauvegardes passent à 30 jours et
  les journaux à 6 mois au plus, sans rien faire de plus
  (`deploy-prod.sh` installe le réglage de journald et reconstruit le
  conteneur de la base) ; le conteneur Caddy est recréé une fois (ses
  journaux changent de place), le site coupe quelques secondes.
- Sauvegardes de Vultr : relevées et coupées le 2026-12-08 (registre,
  fiche 11) ; les secrets du serveur sont dans le gestionnaire de mots de
  passe. Ne pas les réactiver : ce serait une copie de plus de la base, non
  chiffrée par nous.
- Registre : les données de santé (fiche 3) sont tranchées le 2026-12-08
  (consentement explicite avant un tracker Cycle, analyse d'impact courte,
  le texte libre et les autres modèles en risque accepté). Un avis de
  juriste reste possible, pas nécessaire à la sortie.
- Boîte de contact : les échanges de plus de 3 ans s'effacent dans Outlook
  (fiche 6 ; Charles, 2026-11-26 : « je vais me débrouiller pour
  Outlook »).
- Si quelqu'un s'oppose aux événements produit : transmettre sa demande à
  Fable, qui lance les deux requêtes de la fiche 7 du registre (par
  l'adresse, ou par l'identifiant pour un compte sans adresse).
- Chantier 11 (retiré le 2026-12-10, plus de publicité : ce message ne
  s'affiche nulle part) : le message de consentement européen est **publié dans
  AdMob depuis le 2026-11-26** (« Dian Dian – GDPR consent », les deux
  apps, trois boutons ; détail dans `docs/REGISTRE.md`, fiche 9). Les deux
  cases recommandées dans les réglages (« Ajouter automatiquement des
  sources d'annonces… », « Vérifier le consentement des créations… ») sont
  cochées (Charles, 2026-12-08).
- Tester le bouton App Store depuis une épingle Pinterest sur iPhone, et
  depuis Safari : depuis le chantier 1 il passe par `/go/apple` et s'ouvre
  dans le même onglet (plus de nouvel onglet).
- Vérifier les adresses du site saisies dans App Store Connect et la Play
  Console (assistance, marketing, confidentialité) : un chemin inconnu
  répond maintenant 404 au lieu de renvoyer à l'accueil.
- L'e-mail de la nouvelle politique (Charles, 2026-12-09 : oui, la
  politique en production date d'août et la release la réécrit) : le jour
  de la sortie, après le déploiement du backend, compter sur le serveur
  (`docker compose exec backend node dist/scripts/policyNotice.js` : combien
  de comptes, par langue, rien d'envoyé), puis envoyer avec `--send`
  seulement sur le go de Charles ; s'il s'arrête, reprendre avec
  `--send --after <id>` qu'il affiche. Chaque adresse d'un compte sauf les
  relais d'Apple et les comptes de test ; dans la langue du compte, les
  quatre versions quand la personne n'en a jamais choisi
  (`backend/src/lib/emailTexts.ts`, `policyChangedEmail`). La phrase « pas
  de profilage » est réécrite le même jour (ce qui n'est pas fait, et le
  moment de la proposition Premium calculé sur le téléphone).
- Compteur de visites, après le déploiement de la release : porter la date
  de mise en service dans `docs/REGISTRE.md` ; une semaine plus tard, lancer
  `backend/scripts/prod-landing.sql` et vérifier que plusieurs pays
  apparaissent (un seul pays, ou « ?? » partout, voudrait dire que le
  serveur ne voit pas l'adresse des visiteurs ou n'a pas pu charger la base
  des pays) ; chaque trimestre, relire la table des robots
  (`backend/src/audience/bots.ts`) face aux listes citées dans son en-tête.
- Pour le chantier 9 : créer une clé d'API RevenueCat et la poser sur le
  serveur ; vérifier dans RevenueCat que le réglage de restauration est
  « Transfer to new App User ID » ; vérifier dans App Store Connect si le
  partage familial est activé pour les produits ; donner aux relecteurs
  d'Apple et de Google un compte de test dont le code de connexion est
  fixe ; faire sur de vrais appareils (deux iPhone, ou un iPhone et un
  iPad ; deux Android) les essais du trousseau, des sauvegardes et de la
  clé de restauration que la spec liste sous « À essayer ».
- Avant la sortie du paywall refait : mettre à jour les étiquettes de
  confidentialité de l'App Store et la sécurité des données de Google Play
  (événements du parcours d'achat liés au compte).

## Questions encore ouvertes

- Le relais des `utm_*` vers les liens stores (en production depuis le
  15 octobre) demande-t-il un avis juridique ? (spec du compteur) —
  Tranché le 2026-12-09 (Charles, « fait selon tes recommandations ») :
  non, pas pour la sortie (des noms de campagne, aucune donnée d'une
  personne) ; pas d'avis de juriste non plus sur les données de santé
  pour la sortie (registre, fiche 3).

Tranché le 2026-11-26 avec le plan du lot registre (Charles : « fait
selon tes recommandations, go », donc des *mon choix* de Fable) : 13 mois
aussi pour les événements d'achat sans compte ; une opposition aux
événements produit se fait en nous écrivant et se tient par un drapeau
posé à la main ; les polices du site sont servies par le site ; les
messages de contact sont gardés 3 ans au plus ; le consentement
publicitaire devient le chantier 11 de la release ; l'effacement du client
RevenueCat entre dans le chantier 9. Décidé par Charles le même jour,
après la relecture : sauvegardes gardées 30 jours (7 avant), journaux
6 mois au plus, rien d'effacé à la main (« je ne vais pas supprimer à la
main ») sauf la boîte de contact, dont il s'occupe dans Outlook ; les dix
anciennes sauvegardes de l'été 2026 et leur clé sont supprimées.

Tranché le 2026-11-23 après les relectures (détail dans chaque spec) :
« Nommer mes trackers » désactivé par défaut ; pas de bilan ni de jalon de
fin d'année pour le Nouvel An 2026 ; pas de lifetime pour les abonnés ni les
essais ; événements du parcours d'achat sous intérêt légitime, avec la
politique de confidentialité ; l'annuel reste présélectionné partout.

Tranché le 2026-11-24 (spec des stats, seconde version, validée par
Charles sur maquettes) : une seule couleur par case ; à la création, une
seule question, sur l'habitude (« Vous allez le colorier… » tous les jours /
seulement quand ça arrive), et l'ordre des couleurs demandé dans la
légende, à la 2ᵉ couleur ; des libellés de modèles sans ambiguïté (Sommeil
en heures, Dépenses sans chevauchement, Cycle en intensités) ; **rien n'est
définitif** : des réglages du tracker où tout se change, un modèle qui
garde ses phrases tant que sa légende garde sa forme et les retrouve si
elle la retrouve, une estimation qui ne dépend pas du modèle ; un filet de
sécurité pour les trackers « tous les jours » coloriés seulement quand ça
arrive ; les trackers existants reconnus quand ils viennent d'un modèle,
sinon une question une fois sur la page Stats ; l'essai proposé dès le
premier jour, avec des cartes d'exemple ; rappels Non / Matin / Soir par
tracker, au plus deux par jour ; la pop-up « stats prêtes » à la place des
jalons de 7 et 30 jours.

Ajouté le 2026-11-25 : voir un tracker par mois et par semaine, en plus de
l'année (`2026-11-25-tracker-zoom-design.md`, `docs/ROADMAP.md` §11),
spécifié après deux versions d'une page d'essai, gratuit ; et les astuces
qui montrent une à une les fonctions cachées
(`2026-11-25-feature-tips-design.md`, `docs/ROADMAP.md` §12), validées sur
maquettes.

Tranché le 2026-11-25 (passe de confirmation, `docs/CONFIRMATION.md` ;
Charles : « fais selon tes recommandations », donc des *mon choix* de
Fable, à rediscuter si mieux) : les chemins inconnus du site répondent 404 ;
la mesure des achats devient le chantier 0 ; « 5 jours
sur 14 » veut dire 5 dates coloriées parmi les 14 derniers jours ;
l'ancienne légende de Sport et d'Habitudes est une forme à part, et sa
troisième couleur part dans la nouvelle ; un seul écran par mur Premium,
le paywall, sans fenêtre intermédiaire ; le glissement d'une page à l'autre
tourne aussi les années ; le lot 1 des astuces après les rappels, le zoom
après la pop-up. Le même jour, Charles a décidé qu'il n'y aurait qu'une
seule release (voir « Les chantiers, dans l'ordre »).
