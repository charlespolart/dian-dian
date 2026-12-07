# Consentement publicitaire — design (2026-12-07)

Chantier 11 de la release unique (`docs/FABLE.md`, `docs/ROADMAP.md` §15).
Le constat et ses sources : `docs/REGISTRE.md`, fiche 9. Proposé par Fable
le 2026-12-07 ; Charles : « ok go, écris-la comme ça ».

## Objectif

L'app montre aujourd'hui la bannière AdMob sans rien demander. En France,
lire un identifiant sur l'appareil demande un consentement (article 82 de
la loi Informatique et Libertés), et Google ne sert que des annonces
limitées dans l'Espace économique européen, au Royaume-Uni et en Suisse
sans un formulaire de consentement certifié. Le formulaire existe déjà :
« Dian Dian – GDPR consent », publié dans AdMob par Charles le 2026-11-26
pour les deux apps, en anglais, français et chinois simplifié, trois
boutons dès le premier écran (refuser, accepter, gérer les options). Il ne
s'affiche qu'à travers le SDK UMP de Google, que l'app n'appelle pas encore.

## Objectifs, non-objectifs, anti-objectifs

Objectifs :
- le formulaire de Google s'affiche avant la première bannière, là où il
  est requis — Google en décide, selon le pays de l'appareil ;
- on peut revenir sur son choix dans les réglages ;
- le registre (fiche 9) et la politique de confidentialité disent ce qui
  se passe vraiment.

Non-objectifs :
- l'écran de suivi d'Apple (ATT) : pas dans cette release (voir
  « iPhone et iPad ») ;
- un formulaire à nous, ou des textes à nous dans celui de Google : le
  formulaire est celui que Charles a publié, sans retouche ;
- mesurer les choix dans nos propres événements : AdMob le montre déjà
  (« Confidentialité et messagerie », performance des messages) ;
- les messages des États américains : aucun n'est publié dans AdMob.

Anti-objectifs (ce qui rendrait le chantier raté même s'il marche) :
- le formulaire sur l'écran d'accueil, ou pendant la création du premier
  tracker : il passerait avant que la personne ait décidé d'utiliser
  l'app ;
- le formulaire, ou n'importe quel échange avec Google pour la publicité,
  pour un compte Premium ;
- une bannière affichée avant que le choix ait été demandé, là où il est
  requis.

## Contraintes

- `google_mobile_ads` 9.1.0 porte déjà le SDK UMP (`ConsentInformation`,
  `ConsentForm`) : aucune nouvelle dépendance.
- La bannière n'existe que sur la liste des trackers
  (`page_list_screen.dart`) et sur un tracker (`tracker_screen.dart`) ;
  l'app démarre aujourd'hui le SDK des annonces dès qu'un compte gratuit
  est connecté (`main.dart`, `AdService().init()`).
- Le choix est gardé sur le téléphone par le SDK de Google, pas par nous :
  il vaut pour le téléphone, quel que soit le compte.
- Textes de l'app en quatre langues (français, anglais, chinois simplifié,
  chinois traditionnel ; le chinois de l'app tutoie : 你) ; la politique
  vouvoie partout (您 en chinois).
- Pas de `dart format` dans `flutter_app`.

## Approches

1. **Le formulaire au moment de la première bannière** (retenue) : la
   première fois qu'un écran avec bannière apparaît pour un compte
   gratuit, l'app demande à Google si un choix est requis, montre le
   formulaire s'il l'est, puis seulement démarre le SDK des annonces et
   charge la bannière. Le moment est celui où la publicité commence
   vraiment ; l'accueil et le premier tracker restent intacts.
2. Le formulaire dès l'ouverture de l'app, comme l'exemple de Google :
   écartée — il passerait avant l'écran d'accueil (chantier 9), et serait
   demandé à des gens qui ne verront peut-être jamais de publicité
   (Premium, ou partis avant leur premier tracker).
3. Notre propre écran, avec une demande d'annonces non personnalisées :
   écartée — ce n'est pas un formulaire certifié ; Google ne servirait que
   des annonces limitées en Europe.

## Décisions

### Le moment

- Le formulaire peut s'afficher la première fois, à chaque lancement, qu'un
  écran avec bannière est à l'écran pour un compte gratuit : la liste des
  trackers, ou un tracker (l'app peut rouvrir directement le dernier).
  Jamais sur l'écran d'accueil, ni sur la création du premier tracker
  (`first_tracker_screen.dart`), qui n'ont pas de bannière.
- Dans l'ordre : demander à Google l'état du choix
  (`requestConsentInfoUpdate`), montrer le formulaire s'il est requis
  (`loadAndShowConsentFormIfRequired`), puis, si Google le permet
  (`canRequestAds`), démarrer le SDK des annonces et charger la bannière.
  Rien d'autre ne démarre le SDK des annonces ; aujourd'hui `main.dart` le
  démarre dès la connexion : c'est déplacé ici.
- Une fois par lancement : les écrans suivants réutilisent ce qui a été
  obtenu. C'est Google qui décide de redemander (nouvelle version du
  formulaire, choix devenu trop ancien).
- Le formulaire ne s'ouvre jamais par-dessus une autre fenêtre de l'app
  (une invitation, la fin d'une session, les nouveautés) : il attend que
  l'écran avec la bannière soit au premier plan.

### Compte Premium

- Ni demande à Google, ni formulaire, ni SDK des annonces tant que le
  compte est Premium. Le statut doit être connu (le serveur, ou la copie
  du téléphone) avant toute demande : un Premium dont le statut arrive
  une seconde après le lancement ne voit pas le formulaire.
- Un compte qui redevient gratuit (fin d'abonnement) suit le chemin d'un
  compte gratuit à la prochaine bannière.

### Refus, sans réseau, échec

- Refuser n'enlève pas la bannière : Google sert alors des annonces
  limitées ou non personnalisées, selon ce qui a été accepté. Le refus
  est le choix de la personne, pas une erreur.
- Sans réseau, la demande à Google échoue : l'app s'en tient au dernier
  choix gardé sur le téléphone (`canRequestAds`). Au tout premier
  lancement hors ligne, il n'y en a pas : pas de bannière, et le
  formulaire viendra au prochain lancement avec réseau. L'espace gardé en
  bas de l'écran pour la bannière reste ce qu'il est aujourd'hui (il ne
  saute pas quand une annonce arrive).
- Un formulaire qui ne se charge pas (Google indisponible) : pas de
  bannière ce lancement-ci, rien n'est montré à la personne.

### Réglages : « Choix publicitaires »

- Une ligne dans la section des liens des réglages, juste après
  « Politique de confidentialité ». Elle n'apparaît que pour un compte
  gratuit, et seulement quand Google dit qu'un moyen de revenir sur son
  choix est requis (`getPrivacyOptionsRequirementStatus` = `required`,
  connu une fois la demande du lancement faite).
- La toucher ouvre le formulaire des options de Google
  (`showPrivacyOptionsForm`). Le choix modifié vaut pour les annonces
  suivantes ; rien d'autre à faire.
- Sans réseau, le formulaire ne s'ouvre pas : l'app le dit avec son
  message habituel d'absence de réseau.

### iPhone et iPad

Pas d'écran de suivi d'Apple dans cette release. Charles avait dit « et
l'écran de suivi d'Apple si le formulaire le demande » : le formulaire ne
le demande que si un message « IDFA » est publié dans AdMob, et aucun ne
l'est. L'identifiant publicitaire d'Apple reste donc illisible, comme
aujourd'hui. L'ajouter plus tard demande trois choses, notées dans
`docs/FABLE.md` : publier ce message dans AdMob, ajouter la phrase
d'explication d'Apple dans l'app (`NSUserTrackingUsageDescription`, quatre
langues), et déclarer le « suivi » dans la fiche de confidentialité de
l'App Store.

### Textes de l'app

La ligne des réglages :

| Langue | Texte |
|---|---|
| Français | Choix publicitaires |
| Anglais | Ad privacy choices |
| Chinois simplifié | 广告隐私选择 |
| Chinois traditionnel | 廣告隱私選擇 |

Le formulaire lui-même est celui de Google, dans la langue de l'appareil
quand AdMob l'a (anglais, français, chinois simplifié), en anglais sinon.

### Politique de confidentialité (section 8, « Publicité »)

Remplace le paragraphe actuel, en quatre langues, et `PRIVACY_UPDATED`
prend la date du jour. Le texte français :

> La version gratuite de l'application affiche des bannières
> publicitaires via **Google AdMob**. Dans l'Espace économique européen,
> au Royaume-Uni et en Suisse, l'application vous demande votre accord
> avant la première bannière, avec le formulaire de Google : vous pouvez
> accepter, refuser, ou choisir finalité par finalité. Si vous refusez,
> Google n'affiche que des annonces limitées ou non personnalisées, selon
> ce que vous avez accepté. Vous pouvez changer d'avis à tout moment dans
> les réglages de l'application, « Choix publicitaires ». Votre choix est
> gardé sur votre téléphone, pas sur notre serveur. AdMob peut collecter
> des identifiants d'appareil et des données d'utilisation, dans les
> limites de votre choix là où il est demandé, que Google traite pour son
> propre compte conformément à la Politique de confidentialité de Google.
> Sur iPhone et iPad, l'application ne demande pas l'autorisation de
> suivi d'Apple : l'identifiant publicitaire de l'appareil n'y est pas
> lu. Les utilisateurs Premium ne voient pas de publicités, et
> l'application ne fait pour eux aucune demande publicitaire à Google.

L'anglais, le chinois simplifié et le chinois traditionnel disent la même
chose, au vouvoiement (您), avec le lien vers la politique de Google comme
aujourd'hui.

### Registre (fiche 9)

- « Ce qui est fait » : le formulaire de Google avant la première
  bannière, là où il est requis ; le choix gardé sur le téléphone par le
  SDK de Google ; la ligne des réglages ; ni formulaire ni demande pour
  un compte Premium ; pas d'écran de suivi d'Apple.
- « Base légale » : le consentement, recueilli par le formulaire certifié
  de Google (TCF) là où il est requis.
- « Écart » : fermé par le chantier 11. Restent à confirmer par Charles
  les deux cases recommandées dans AdMob (déjà listées dans
  `docs/FABLE.md`).

### Essais sur appareil (à la fin de la release)

Ajoutés à la liste de `docs/FABLE.md` : un build de débogage peut se
faire passer pour l'Europe (`ConsentDebugSettings`, `DebugGeography.
debugGeographyEea`, avec l'identifiant de test que le SDK écrit dans les
journaux), par une option de compilation qui n'existe que dans les builds
de débogage. Sur un Android et sur un iPhone : le formulaire avant la
première bannière et pas avant ; accepter, refuser (la bannière reste) ;
la ligne des réglages et le formulaire des options ; un compte Premium qui
ne voit rien ; un premier lancement hors ligne (pas de bannière, le
formulaire au lancement suivant). Puis la même chose hors d'Europe : pas
de formulaire, pas de ligne dans les réglages.

## Laissé au constructeur

- Où vit le geste (un service à côté d'`AdService`, avec une couture pour
  les tests comme la clé de restauration du lot 6), et comment la
  bannière attend la fin de la demande.
- Comment l'app sait que le statut Premium est connu au lancement.
- Comment le formulaire attend qu'aucune autre fenêtre de l'app ne soit
  ouverte.
- Le nom de l'option de compilation des essais en Europe.
