# Feuille de route

Une seule liste pour ce qui reste à faire, par ordre de priorité, avec les
mesures qui la justifient. Les plans détaillés vivent à part
(`ANDROID_RELEASE_PLAN.md`, `docs/superpowers/specs/`). Mise à jour le
2026-11-25.

**Phase actuelle (décidée le 2026-11-23)** : recherche, audits et specs
seulement. Rien n'est codé avant une passe de confirmation avec Fable 5 ;
c'est Fable qui codera ensuite. Les recherches vivent dans `docs/research/`.
Point d'entrée pour Fable : `docs/FABLE.md` (ordre des chantiers, branches,
règles du projet, questions ouvertes).
**Passe de confirmation faite le 2026-11-25** : `docs/CONFIRMATION.md`. La
construction peut commencer, chantier par chantier, un plan avant le code.
**Une seule release (Charles, 2026-11-25)** : tout ce qui suit se construit
puis sort ensemble, sans release intermédiaire. Les sorties par chantier
écrites plus bas (« avant le Nouvel An », « en janvier », « release
dédiée ») ne valent plus que comme ordre de construction.

## Audit de conversion (prod, 2026-11-22)

Détail : `docs/research/audit-2026-11-22.md`. 195 vrais comptes (hors test,
VIP et comptes internes, aujourd'hui en `@diandiantracker.com`, exclus des scripts
`backend/scripts/prod-*.sql` depuis le 2026-11-23), 50 actifs par semaine,
84 par mois. Rétention : 19 inscrits sur 100 saisissent encore après J7 —
**le goulot, avant le prix**. 9 achats, tous sur l'App Store : 3 lifetime
(≈ 73 % du revenu), 5 essais annuels (2 convertis), 1 essai mensuel ; achats
dans les 51 h après l'inscription ; personne ne s'abonne sans essai ; les 3
acheteurs du lifetime étaient à la limite des 3 trackers. Android : 0 vente,
faute d'essai gratuit configuré (corrigé le 2026-11-23).

## Mesures (prod, hors comptes test et VIP, 2026-10-15)

Requêtes : `backend/scripts/prod-stats.sql`, `backend/scripts/prod-trackers.sql`.

| Indicateur | Valeur |
|---|---|
| Vrais utilisateurs | 73 (71 gratuits, 2 payants) |
| Ont rempli au moins une case | 39 (53 %) |
| Actifs 30 jours (case remplie) | 18 |
| Ont ouvert l'app sur 30 jours | 34 |
| Inscriptions | 23 en septembre, 16 à mi-octobre |
| Trackers gratuits : possèdent 1 / 2 / 3 / 4+ | 43 / 12 / 15 / 1 |
| Gratuits à la limite de 3 qui en utilisent vraiment 3 (30 j) | 4 sur 16 |
| Actifs gratuits 30 j : utilisent 1 / 2 / 3 trackers | 12 / 1 / 4 |
| Trackers gratuits jamais remplis | 64 sur 118 (54 %), dont 45 encore nommés "My Tracker" |
| Payants | 6,5 trackers en moyenne (un en utilise 4+ sur 30 j) |

## Décisions

- **Limite gratuite : rester à 3 trackers.** Elle mord peu (4 gratuits la
  saturent), personne de visible ne manque d'un 4e, et les deux payants sont
  justement des multi-trackers : elle joue son rôle de déclencheur pour les
  gros utilisateurs. La baisser à 2 toucherait les gratuits les plus engagés
  pour un gain incertain sur un échantillon de 73.
- **Le vrai sujet est l'activation, pas le prix d'entrée** : la moitié des
  comptes ne remplissent jamais une case et gardent le tracker par défaut
  vide.

## À faire, par priorité

### 1. Activation (premier geste) — implémenté, à sortir
Objectif : faire poser le premier point à l'inscription. Spec validé le
2026-10-15 : `docs/superpowers/specs/2026-10-15-activation-first-tracker-design.md`,
plan `docs/superpowers/plans/2026-10-15-activation-first-tracker.md`.
- Backend 1.2.0 : `POST /api/pages` avec légendes et remplacement d'une page
  vide, `bootstrap.activated`, plus de "My Tracker" à l'inscription,
  `cells.created_at`, `scripts/prod-activation.sql`.
- App 1.4.0 : parcours en deux écrans (modèle → point du jour) pour tout
  compte sans case, bouton Aujourd'hui dans le tracker.
- Mesure de succès : part des nouveaux comptes avec ≥ 1 case à J+1 et J+7
  par cohorte hebdomadaire (aujourd'hui ~53 % à vie). Première lecture de
  référence à la sortie, bilan à huit semaines.

### 2. Mesurer la demande bloquée par la limite — fait (2026-10-16, backend 1.2.0 / app 1.4.0)
`POST /api/events` + table `events` : l'app envoie un événement à chaque mur
premium affiché (`paywall.tracker_limit`, `locked_tracker`, `themes`, …).
Lecture : `backend/scripts/prod-events.sql`. À lire quelques semaines après
la sortie de la 1.4.0, avant de toucher à la limite. Au passage : limite
appliquée côté serveur, et le passage en gratuit laisse choisir les 3
trackers gardés (les plus actifs par défaut).
**Reste (audit du 2026-11-22, « Trous de mesure »)** : la plateforme et la
version de l'app sur les événements ; les étapes du parcours d'achat
(paywall affiché, formule, achat lancé / réussi / annulé) ; le webhook
RevenueCat qui ignore `CANCELLATION` et jette période (essai ou non), prix,
devise, raison d'annulation et environnement (sandbox) — garder chaque
événement brut dans une table à part ; une ouverture d'app.
**Fait le 2026-11-25, à sortir avec la release unique** (chantier 0 de
`docs/FABLE.md`, branche `feat/purchase-measurement`) : la table
`subscription_events` garde chaque événement RevenueCat (lecture :
`backend/scripts/prod-purchases.sql`), et chaque événement de l'app porte sa
plateforme et sa version. Restent, réparti le 2026-11-25
(`docs/CONFIRMATION.md`, point 10) : les étapes du
parcours d'achat avec la refonte du paywall ; l'ouverture d'app avec les
rappels.

### 3. Communication — Pinterest en cours (décidé le 2026-10-15)
Plan éditorial : `marketing/pinterest/PLAN.md`. Épingles générées
(`marketing/pinterest/pins.py`, 6 thèmes × en / fr / zh-Hant, 1000 × 1500,
copies dans `pins.csv`). La landing reporte `utm_source` / `utm_campaign`
sur les boutons stores (referrer Play ; App Store via `pt`/`ct`, en prod
depuis le 2026-10-15 avec backend 1.1.1). Compte Business, 6 tableaux et
lot 1 (6 en + 3 fr + 2 zh-Hant) publiés le 2026-10-15. Reste : lire
Pinterest Analytics et App Store Connect → Sources vers le 29 octobre, lot 2
(nouveaux thèmes) ensuite, mesurer à 8 semaines ; puis export PNG
épinglable dans l'app (1.3.x). Ensuite : vidéo courte (TikTok / Reels /
Shorts) avec des outils IA pour éviter le montage.
Lot 1 lu le 2026-11-22 : l'anglais fait ≈ 93 % des clics ; meilleures
épingles Mood (2,3 k impressions, 54 clics) et Sleep (1,2 k, 58 clics) ;
lot 2 surtout en anglais, thème 2027.
**Attribution App Store, à corriger (noté le 2026-11-23)** : aucune ligne
Pinterest n'apparaît dans App Store Connect › Acquisition › Campagnes. La
landing (`storeLinks()` dans `backend/src/routes/landing.ts`) fait
`ct = <source>-<campagne>`, soit un nom par épingle (`pinterest-mood-en`,
`pinterest-sleep-fr`…), et Apple n'affiche un nom qu'à partir de 5 premiers
téléchargements dans les 24 h du clic : les téléchargements Pinterest sont
éparpillés sous le seuil. À faire avec Fable : un `ct` par source (`pinterest`)
ou par source et langue (`pinterest-en`), le détail par épingle restant dans
le referrer Play. Retenu le 2026-11-25 : un `ct` par source ; fait le même jour avec le compteur de visites (`backend/src/lib/storeLinks.ts`), à sortir avec la release unique. En face, ChatGPT cite la landing avec
`utm_source=chatgpt.com`, sans campagne : une seule ligne `chatgptcom`, 34
vues de la page App Store et 10 téléchargements entre mi-octobre et le
22 novembre. La landing n'a pas de journal de visites (Caddy sans log
d'accès) : ses visites ne se comptent pas.
**Compteur de visites du site — construit le 2026-11-25** (chantier 1, plan `docs/superpowers/plans/2026-11-25-landing-visits.md`, à sortir avec la release unique ; lecture par `backend/scripts/prod-landing.sql`, fiche du registre dans `docs/REGISTRE.md`). Spécifié le 2026-11-23, révisé après la
recherche `docs/research/reports/Mesure de trafic auto hébergée.md` :
`docs/superpowers/specs/2026-11-23-landing-visits-design.md`. Compteur maison
dans le backend (aucun outil open source ne tient sur le VPS en nommant les
robots), sans cookie ni IP gardée : visites, visiteurs uniques du jour, site
d'origine, navigateur intégré, appareil, pays (DB-IP Lite), clics vers
chaque store par `/go/apple` et `/go/play`, robots nommés par famille et
vérifiés par les listes d'IP des opérateurs. Pas de valeur `utm_*` stockée
(la grille CNIL de juillet 2025 exclut la mesure des canaux d'acquisition) :
le détail par épingle se lit dans Pinterest Analytics, App Store Connect et
la Play Console ; option de repli activée (quand le `Referer` manque,
`utm_source` traduit en nom de site d'une liste fermée), car les apps
ChatGPT n'en envoient presque jamais. Pas d'écran : lecture par `prod-landing.sql` (Claude Code ou
scripts). Module autonome ; Fable écrira la fiche du playbook
(`~/Documents/Coding/playbook`). Volet légal : section de la politique de
confidentialité, lien d'opposition, registre. Environ 3 à 4 jours, dans le
même lot que le regroupement du `ct` Apple. L'Install Referrer Android lié
au compte est abandonné (2026-11-23). Fait hors lot et en production le
2026-11-23 (backend 1.2.1) : le site ne montre plus que l'App Store sur
iPhone et Google Play sur Android, les deux quand l'appareil ne se reconnaît
pas.
Images App Store (iOS 27), refaites le 2026-11-23 : en-tête de page produit
= le titre 点点 / Dian Dian avec une semaine de points
(`marketing/header_page.py`, une image pour toutes les langues) ; image des
résultats de recherche = trois trackers, sans logo, par langue
(`marketing/search_results.py`). Une image par emplacement : l'image
universelle 16:9 était recadrée dans la recherche. Reste : les charger,
vérifier l'aperçu iPhone et iPad.

### 4. Engagement : succès, série, notifications (puis avatars, widgets)
Brainstorm du 2026-10-14, en pause ; rappel et précisions du 2026-10-28. But :
faire revenir les gens tous les jours, de façon un peu plus ludique, sans
devenir anxiogène (ton cozy / pixel-art). À reprendre par un spec
(`docs/superpowers/specs/`), aucun code avant.

- **Collection et succès.** Des icônes à collectionner, des succès nommés
  (premier point, une semaine, un mois sans trou, 100 jours, année pleine,
  5 trackers, 50 commentaires, 8 couleurs, saisie après minuit, 1er janvier…).
  Purement symboliques : pas de jours premium gagnés, pas de thèmes vendus
  en premium débloqués (décidé le 14). Couche cosmétique à part : avatars
  de chat (skins), personnels, hors premium.
- **Série (streak).** Règle énoncée par Charles le 2026-10-28 : utiliser
  l'app cinq jours d'affilée = série de 5 ; un jour sans, ça repart à zéro.
  **Rattrapage** (idée du 2026-10-28, à discuter au spec) : plutôt qu'une
  remise à zéro sèche, un système de « sauvetage » — quand la série casse, un
  bouton pour la sauver et la continuer, limité par un stock de rattrapages
  (crédits), qui pourrait être plus petit en gratuit, ou conditionné à une
  pub vidéo de 30 s en gratuit ; en premium, sans pub (jamais de pub en
  premium) et peut-être plus de rattrapages. Point d'attention : la règle
  « récompenses purement symboliques » (pas de valeur économique) tient
  toujours, le rattrapage est une tolérance, pas une monnaie ; et une pub
  récompensée est un nouveau format AdMob à intégrer (caduc depuis le
  2026-12-10 : plus aucune pub dans l'app, la pub vidéo est exclue). La « vie »
  hebdomadaire proposée le 14 (un jour manqué pardonné) est une variante
  plus simple du même besoin. Deux séries distinctes : la série **globale**
  d'engagement (jour où l'utilisateur a saisi quelque chose, quelle que soit
  la date coloriée) et les séries **par tracker**, calendaires, qui existent
  déjà côté client. La série globale doit être **serveur** (multi-appareils,
  widgets, notifications) ; il faut stocker le fuseau horaire de
  l'utilisateur (aucun aujourd'hui, sinon ça casse à minuit UTC). Des
  « pixels » (+1 par jour saisi, bonus aux paliers, ne baissent jamais)
  amortissent la casse d'une série ; pas de niveaux ni d'XP.
- **Notifications — spécifié le 2026-11-23** :
  `docs/superpowers/specs/2026-11-23-reminders-design.md`, appuyé sur la
  recherche `docs/research/reports/Notifications de rappel et fidélisation.md`.
  Locales, opt-in. Mis à jour le 2026-11-24 : chaque tracker choisit Non,
  Matin ou Soir (prérempli à la création : le soir pour « tous les jours »,
  rien pour « seulement quand ça arrive », le matin pour Sommeil) ; deux
  heures pour tous (9 h 00 et 20 h 30), au plus deux rappels groupés par
  jour, chacun seulement s'il reste un de ses trackers vide, dès J1 ;
  silence après 3 rappels ignorés, un dernier message à J+10 au plus tous
  les 60 jours ;
  écran de demande juste après le premier point ; section « Rappels » dans
  les réglages ; noms de trackers masqués sur l'écran verrouillé.
  **Abandonnés** d'après la recherche : « série en danger » et « succès
  débloqué » en notification, et toute promotion ; le rappel de fin d'essai
  aussi (Charles, 2026-11-23 : pas de gain démontré). Décidé le 2026-11-23 : plugin dans sa version la plus récente,
  donc montée en AGP 9 d'abord (point 6).
  Pour la série, la recherche recommande de compter les **jours coloriés**
  (rattraper un jour répare la série) et de ne jamais afficher de remise à
  zéro : à reprendre au spec de la série.
- **Widgets — spécifié le 2026-12-09** :
  `docs/superpowers/specs/2026-12-09-widgets-design.md` (maquettes :
  https://claude.ai/artifact/VdYChGARsQ6MSNZCBFyPXs). Demandés par une
  personne le 2026-12-08. Décidé par Charles le 2026-12-09 : lot 1, cinq
  widgets qui montrent (Aujourd'hui, Mes trackers, Le mois, L'année, écran
  verrouillé sur iPhone) ; lot 2, « Colorier sans ouvrir » ; gratuits ; dans
  la release en cours (FABLE, chantier 12). Série et avatar : avec la série
  et les avatars, pas avant.

Détail des décisions et du catalogue dans la note de reprise (mémoire de
session, `handoff_engagement_roadmap`) ; à finir de recopier ici au spec.

### 5. Grille du tracker en CustomPainter (phase 2 perf)
Un seul paint au lieu de ~2000 widgets par tap. Gain réel sur les
appareils lents, risque visuel : à faire isolément, avec comparaison
pixel-à-pixel.

### 6. Toolchain Android — construit le 2026-11-26
Remarques Play Console : bannière AdMob sous la navigation 3 boutons à
vérifier, puis AGP 9.1 / Gradle 9.3.1 (et non 9.1) / Kotlin 2.3 + R8 dans une release
dédiée testée sur appareil. Détail : `ANDROID_RELEASE_PLAN.md` §8.
Prérequis des rappels (point 4), décidé le 2026-11-23 : pas de plugin
ancien, on monte en AGP 9 même si la mise à niveau demande du travail, puis
on prend la version la plus récente de `flutter_local_notifications` (23.x
exige AGP ≥ 9.1.1).
Vérifié le 2026-11-25 : le projet est déjà en Flutter 3.47.5 et Dart 3.13.4
(rien à faire pour Dart) ; AGP 8.11.1 est le plancher de ce Flutter, donc
pas de mise à jour de Flutter avant ce chantier.
Construit le 2026-11-26 (chantier 3) : AGP 9.1.1, Gradle 9.3.1, Kotlin 2.4.0,
`compileSdk` 37 ; R8 était déjà actif (Flutter le met sur tout build
release) ; bannière au-dessus de la barre système, sur Android et iPhone
(sans objet depuis le 2026-12-10 : plus de bannière).
Reste l'essai sur appareil de Charles.

### 7. Esthétique : animations, sons, vibrations, écran de lancement — fusionné sur master le 2026-10-28
Brainstormé et spécifié le 2026-10-22 :
`docs/superpowers/specs/2026-10-22-animations-design.md`, branche
`feat/animations`, livraison en app 1.5.0 après la 1.4.0. Une seule règle de
timing (`lib/theme/motion.dart`), zéro en animations réduites. Périmètre :
morphing carte → tracker à l'ouverture et à la fermeture, ouverture et
fermeture de tous les pop-ups, pop du point qui se remplit, glissement au
changement d'année, boutons sous le doigt, cascade et apparition /
suppression des cartes. Ton de référence : la boîte « Nouveautés », léger,
jamais un spectacle.
Lot 2, brainstormé et spécifié le 2026-10-23 :
`docs/superpowers/specs/2026-10-23-sounds-design.md`, plan
`docs/superpowers/plans/2026-10-23-sounds.md`. Dix moments, trois palettes
à l'essai sur l'appareil (Papeterie / Mixkit, Interface douce / Kenney CC0,
Pixel / synthèse), une seule livrée, réglage « Sons » pour tout couper.
Validé sur l'iPhone et fusionné le 2026-10-28 (70 commits) : morphing,
reveal, dix-huit sons synthétisés (`tools/sounds/cute_palette.py`, famille
bulles / plops / marimba / ding / souffle, plus aucun clic en bois),
réglages « Sons » et « Vibrations », vibrations ciblées, écran de lancement
natif (titre et points, `tools/launch/render.py`). Décidé le 2026-10-29 :
tout sort en **une seule version, la 1.4.0** (jamais publiée) ; ses notes
(CHANGELOG, `docs/changelogs/1.4.0.md`, encart Nouveautés) couvrent
l'activation et tout ceci. Backend 1.2.0 à déployer avant l'app. Passe Android encore à
faire (sons, vibrations, écran de lancement sur Android 11 et moins).
Lot 3, fait le 2026-10-28 : un point qui porte un commentaire est un anneau
(un trou de la couleur de l'écran au centre, un tiers du point), choisi sur
maquettes contre une pastille, une queue de bulle et un trait ; le morphing
fait apparaître le trou avec les points ; rien sur les cartes ni l'export.
Petits points clos le 2026-10-29 : le titre voyage aussi en paysage (ancre
du panneau avec sa taille, centré ; un titre replié se fond dans le bloc),
le crayon du titre en paysage sur sa ligne et à l'échelle ; « Réduire les
animations » marche enfin sur iOS (Flutter livre Reduce Motion comme
`reduceMotion`, jamais dans MediaQuery) et l'encart Nouveautés comme le pop
du point sont instantanés sous l'option ; l'anneau de commentaire a un
liseré accent pour rester visible sur un point de la couleur de l'écran ;
titre long qui défile pendant le morphing : jugé invisible, laissé. Écarté
le 2026-10-29 : avaler le retour
système pendant la fermeture du tracker (deux retours rapides fermaient
l'app sur Android) — décision de Charles, deux appuis rapides sont une
intention de sortir, le correctif a été annulé.

### 8. Prix : étude de marché avant de retoucher l'offre — fait le 2026-11-23
**Livré** : `docs/PRICING.md`, d'après la recherche
`docs/research/reports/Prix abonnement et achat à vie.md` et l'audit.
Abonnement et lifetime gardés ; mensuel 2,99 $ inchangé, annuel 8,99 →
14,99 $, lifetime 22,99 → 29,99 $ (décidé le 2026-11-23) ; en euros 2,99 /
14,99 / 29,99 € (aujourd'hui 1,99 / 9,99 / 24,99 €) ; essai de 7 jours
gardé ; mêmes prix sur Android ; abonnés actuels protégés ; changement le
1er décembre, relecture début mars. Android : offres d'essai
`monthly-free-trial` / `yearly-free-trial` créées le 2026-11-23. Message de
résiliation App Store rédigé (quatre langues). Promotions saisonnières en
pause. Reste : changer les prix le 1er décembre (Charles), vérifications Android,
refonte du paywall (annuel présélectionné partout, prix facturé d'abord,
mensuel en lien, lifetime visible ; mur des 3 trackers sur « trackers
illimités », décidé le 2026-11-23).

Demande d'origine (2026-10-28) :
Intuition de départ : les prix actuels (mensuel / annuel / à vie, via
RevenueCat ; les montants vivent dans App Store Connect et la Play Console,
pas dans le code) ne sont « pas forcément adaptés ». Avant d'y toucher, une
recherche approfondie : études déjà publiées sur ce que les gens acceptent de
payer pour un suivi d'habitudes / d'humeur / « année en pixels », abonnement
contre achat unique (part des utilisateurs qui refusent l'abonnement, prix
d'ancrage d'un achat à vie, conversion et rétention typiques des apps de
suivi), benchmarks de prix de l'existant (à lire avec prudence : peu de
téléchargements sur cette catégorie, donc peu probant), et tout ce qui
existe sur le sujet (rapports RevenueCat « State of Subscription Apps »,
Sensor Tower / data.ai, forums d'indés, enquêtes de disposition à payer).
Croiser avec nos propres chiffres : murs premium affichés (point 2,
`backend/scripts/prod-events.sql`) et ventes réelles. Livrable : une note
`docs/PRICING.md` avec les sources, une fourchette recommandée par formule
(mensuel, annuel, à vie), et la question abonnement seul / achat unique seul
/ les deux tranchée avec ses raisons. Ne rien changer dans les stores avant
cette note.

### 9. Pop-up premium occasionnelle — spécifié le 2026-11-23
`docs/superpowers/specs/2026-11-23-premium-popup-design.md`. Après le point
du jour, jamais au lancement ; étapes affichées une seule fois (3 trackers
avec un usage régulier ; depuis le 2026-11-24, une stat Premium prête
(`stats_ready`) ou un premier lien entre trackers (`link_found`), dévoilés
une fois sur ses données, à la place des jalons de 7 et 30 jours ; fin
d'année avec l'export) ; rien les premiers jours, une pop-up toutes les
deux semaines au plus, plus rien après 2 refus (définitif), jamais pour les
payants ; réglable à distance par le bootstrap. Décidé le 2026-11-23 : usage
régulier = 5 jours sur 14 ; l'aperçu dévoile gratuitement une vraie stat,
les plus poussées restent premium (voir le point 10). Public encore petit (≈ 16 gratuits
actifs à 3 trackers) : il grandit avec la rétention, donc après les rappels.
**Pop-up promo** (annonces datées pilotées par le serveur, prix barré par un
produit promo) : décrite dans le même spec, **en pause** avec toutes les
promotions.

### 10. Stats plus utiles — spécifié le 2026-11-24
`docs/superpowers/specs/2026-11-24-stats-design.md`, maquettes
https://claude.ai/artifact/HVMGhCrPR82sjShMxiht2e (la référence ; sept
histoires de « + » jusqu'aux stats). Charles : même en premium, les stats
« n'apportent pas grand-chose » ; aujourd'hui elles ne font que compter le
remplissage (`StatsDetailDialog`, `GlobalStatsDialog`).
Le principe : l'app sait comment un tracker se colorie et si ses couleurs
ont un ordre, et c'est ce qui décide de ses stats. Trois réglages par
tracker : le remplissage (« tous les jours, même les jours sans » ou
« seulement les jours où ça arrive », demandé à la création), l'ordre des
couleurs (« du plus au moins » ou « des sortes différentes », demandé à la
2ᵉ couleur) et le rappel (Non / Matin / Soir). Un modèle arrive réglé, avec
ses phrases ; un perso a les mêmes calculs avec des phrases génériques.
Neuf modèles aux libellés sans ambiguïté, dont quatre nouveaux (Cycle,
Études, Dépenses, Émotions). Rien n'est définitif : des réglages du tracker
où tout se change ; un modèle modifié ne perd que ses phrases, et les
retrouve. Un filet de sécurité pour les trackers coloriés seulement quand
ça arrive (8 sur 53 en prod). Gratuit : ce mois-ci comparé au mois dernier,
depuis la dernière fois, l'annonce d'un lien ; Premium : niveau et
tendance, combien de fois et à quel niveau, mois par mois, jour de la
semaine, rythme et estimation, liens entre trackers, avec les seuils de la
recherche. Une première version (une question à 3 choix à la création) a
été remplacée le même jour ; la seconde est validée par Charles sur
maquettes.

### 11. Voir un tracker par mois et par semaine — spécifié le 2026-11-25
Demandé par Charles le 2026-11-24, pour Fable. Spec :
`docs/superpowers/specs/2026-11-25-tracker-zoom-design.md` ; page d'essai
(version 2, qui fait foi pour le geste) :
https://claude.ai/artifact/TonXNPhgKSxYvDwVet948j. Trois niveaux fixes
(Année, Mois en une ligne par jour, Semaine en sept lignes avec les
commentaires entiers) ; sélecteur dans la barre, lettre du mois, et
pincement sur un chemin fixe que l'écart des doigts fait avancer (longueur
Moyen, moitié du chemin pour lâcher) ; glissement d'une page à l'autre en
Mois et Semaine ; la barre de gauche ne se plie jamais seule mais se plie et
se déplie d'un glissement sur elle-même, dans les trois vues. Gratuit
(Charles, 2026-11-25). Complété le 2026-11-25 : le glissement d'une page à
l'autre vaut aussi pour l'année ; le chantier passe après la pop-up
premium (`docs/CONFIRMATION.md`, décisions 6 et 7).

### 12. Astuces : montrer les fonctions cachées — spécifié le 2026-11-25
Demandé par Charles le 2026-11-25 : après l'accueil, un chemin complet qui
montre une à une les fonctions qui ne se devinent pas, jamais toutes d'un
coup, jamais pour ce qu'on sait déjà faire. Spec :
`docs/superpowers/specs/2026-11-25-feature-tips-design.md` ; maquettes
validées (« ça me paraît pas mal tout ça ») :
https://claude.ai/artifact/3HsujtgXLrre5FbtaViGmE.
- Neuf astuces, dans l'ordre :
  - colorier un autre jour ;
  - le bouton du jour ;
  - le pinceau, en deux temps ;
  - le commentaire ;
  - ouvrir un mois en pinçant ;
  - tourner les pages ;
  - plier la barre ;
  - la légende ;
  - un deuxième tracker.
- La forme : un cadre qui clignote, une bulle d'une phrase, des doigts
  fantômes pour les gestes, une réussite quand le geste est fait.
- Le rythme : au plus une astuce par ouverture de l'app, jamais le jour
  d'une autre fenêtre, aucune ne vend Premium.
- Le relevé des usages est sur l'appareil ; deux champs du bootstrap
  (`cells_total`, `has_comment`) servent à reconnaître les comptes anciens.
- Les astuces 1 à 3 ne visent que les trackers « tous les jours ».
- En plus : un carnet d'astuces dans les réglages, et trois événements par
  astuce.
- Deux lots : sans le zoom, puis avec.
- Place (2026-11-25) : le lot 1 juste après les rappels, le lot 2 avec le
  zoom.

### 13. Utiliser l'app sans réseau — spécifié le 2026-11-26
Demandé par Charles : l'app doit s'utiliser hors ligne, avec ou sans
compte, et toutes les modifications doivent se synchroniser au retour du
réseau. Aujourd'hui un jour colorié hors ligne s'affiche puis disparaît
sans un mot, et créer un tracker ne fait rien. Spec :
`docs/superpowers/specs/2026-11-26-offline-sync-design.md`.
- Le téléphone garde une copie complète ; chaque modification s'y écrit
  d'abord, puis attend dans une file.
- En cas de conflit entre deux téléphones, le serveur gagne (règle de
  Charles), et l'app dit toujours ce qui n'a pas été gardé.
- Deux téléphones en ligne gardent la règle d'aujourd'hui : le dernier qui
  écrit gagne.
- Chantier 10, construit avant le compte : construit le 2026-11-27 sur
  `feat/offline-sync` (12 tâches, scénarios H17–H29 verts), en attente des
  essais de Charles sur deux téléphones avant la fusion.

### 14. Entrer sans mur : le compte invisible — spécifié le 2026-11-26
Environ 31 % des installations ne créent jamais de compte (mesuré du 28
septembre au 22 novembre). Charles : l'app doit s'utiliser sans compte, et
Premium doit pouvoir s'acheter sans compte. Spec :
`docs/superpowers/specs/2026-11-25-account-later-design.md` ; les 116 cas
illustrés : https://claude.ai/artifact/RjAYoZx4Cid4tWpgKkY7xj.
- Un compte sans identité créé en coulisse ; le compte proposé à l'accueil
  et plus tard, jamais exigé, pas même pour acheter (la recherche a montré
  qu'Apple refuse « compte exigé pour acheter »).
- Par e-mail, un code confirme l'adresse ; code et mot de passe coexistent.
- Restaurer un achat rend Premium et propose une copie des trackers.
- La clé du compte suit la personne par le trousseau iCloud ; l'écran
  « Mes données » dit ce que l'app sait, et rien de plus.
- Sur Android, la session est rétablie sur un nouveau téléphone (exigé par
  Google Play en avril 2027).
- Chantier 9, construit après le hors-ligne et avant le paywall.

### 15. Consentement publicitaire — décidé le 2026-11-26
Trouvé en écrivant le registre RGPD : l'app affiche les bannières AdMob
sans rien demander. En France, lire l'identifiant publicitaire demande un
consentement, et Google ne sert que des annonces limitées en Europe sans
formulaire certifié. Charles : le chantier entre dans la release unique.
- Le formulaire de Google (déjà dans le paquet `google_mobile_ads`),
  affiché avant la première bannière là où il est requis ; un moyen de
  revenir sur son choix dans les réglages.
- Chantier 11, construit le 2026-12-07 après le compte (9) : spec
  `docs/superpowers/specs/2026-12-07-ad-consent-design.md` (le formulaire à
  la première bannière d'un compte gratuit, « Choix publicitaires » dans
  les réglages, rien pour Premium, pas d'écran de suivi d'Apple).
- Le constat et sa source : `docs/REGISTRE.md`, fiche 9.
- **Remplacé le 2026-12-10** : plus aucune publicité pour personne, dès
  l'app 2.0.0 (Charles : les bannières ne rapportaient presque rien et
  donnaient une raison de partir, le but est de fidéliser). Le chantier 11
  est retiré avant d'avoir été publié ; la politique (backend 1.3.1) dit
  que l'app n'affiche plus de pub.

### 16. Version Apple Watch — idée notée le 2026-12-18, à étudier
Charles : « On pourrait peut-être penser à faire une version Apple Watch,
ça pourrait être cool. » Rien n'est décidé, pas même la forme ; à discuter
avant toute conception.
- **La question à trancher d'abord** (la sienne) : une app complète
  repensée pour le petit écran, ou seulement quelques gestes, comme un
  widget (une complication sur le cadran, une tuile dans la pile
  intelligente) ?
- Piste la plus petite, à confronter aux autres : colorier le point du jour
  depuis le poignet, comme le widget de l'écran d'accueil le fait déjà, et
  voir le mois ou l'année en cours.
- À vérifier pendant l'étude, pas avant : Flutter ne produit pas d'app
  watchOS à ma connaissance, donc une cible native en Swift à côté de
  l'app, comme les widgets iOS ; comment la montre lit et écrit les données
  (par l'iPhone, ou seule par le serveur) ; ce que ça donne sans compte et
  hors ligne ; l'équivalent Wear OS sur Android, ou rien.
- Pas de date. Ne passe devant rien de ce qui est en cours (la publicité,
  la prochaine version de l'app).

## Fait récemment
- 2026-11-26 : registre RGPD complet (`docs/REGISTRE.md`, onze fiches, les
  écarts connus), politique de confidentialité réécrite en quatre langues,
  événements produit effacés à 13 mois, polices du site servies par le site
  au lieu de Google Fonts ; à sortir avec la release unique.
- 2026-11-23 : audit de conversion, `docs/PRICING.md`, specs des rappels et
  de la pop-up premium, essais gratuits Android, images App Store ; branche
  `docs/conversion-retention`. Branche `feat/comment-badge` (non fusionnée) :
  pastille de commentaire à la place de l'anneau troué, tuiles Sons et
  Vibrations qui suivent le thème.
- 2026-10-14 : backend 1.1.0 en prod (bootstrap en une requête, store
  client, snapshot disque, fixes décembre / déconnexions / sync légendes),
  outillage de release et de déploiement par script, app 1.3.0 taguée.
