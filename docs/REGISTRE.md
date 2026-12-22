# Registre des activités de traitement — Dian Dian

Registre tenu au titre de l'article 30 du RGPD, sur le modèle simplifié de
la CNIL. Il décrit ce que fait la branche `master` du dépôt : chaque
chantier qui ajoute ou change un traitement met sa fiche à jour dans le même
lot. Un test (`backend/src/lib/registre.test.ts`) échoue quand une table de
la base n'est nommée dans aucune fiche.

**Responsable du traitement** : OVERRIDE, SASU, SIREN 953 122 868.
Contact : contact@diandiantracker.com (depuis le 2026-12-22 ; l'ancienne
adresse contact@diandian.overridedev.com reste relevée). Pas de délégué à
la protection des données désigné.

À ne jamais écrire, ici ni ailleurs : que ces traitements sont « validés par
la CNIL » ou « conformes au RGPD ». La CNIL ne valide rien ; ce registre dit
ce que nous faisons, pourquoi nous pensons être dans le cadre, et là où nous
n'y sommes pas (« Écarts connus », à la fin).

**D'où viennent les faits.** Chaque fiche cite le code. Les durées mesurées
sur le serveur l'ont été le 2026-11-26 (« Relevés du serveur », plus bas).
Les faits des fournisseurs ont été lus sur leurs pages le 2026-11-26 ; leurs
adresses sont dans le tableau des sous-traitants. « À relever par Charles »
marque ce que ni le code ni ces lectures ne disent : rien n'y est deviné.

## Vue d'ensemble

| Fiche | Traitement | Finalité | Base légale | Durée |
|---|---|---|---|---|
| 1 | Mesure d'audience du site | connaître la fréquentation du site | intérêt légitime, sans cookie ni traceur | 25 mois par jour, puis des totaux par mois |
| 2 | Comptes et connexion | ouvrir un compte, s'y connecter, garder ses réglages ; proposer Premium de temps en temps (chantier 6) | contrat ; intérêt légitime pour la proposition Premium | vie du compte |
| 3 | Contenu des trackers | garder et synchroniser ce que la personne note | contrat ; consentement explicite pour un tracker Cycle (données de santé) | vie du compte |
| 4 | Achats et abonnements | donner Premium à qui l'a acheté ; mesurer les ventes | contrat ; intérêt légitime | vie du compte ; 13 mois pour un événement sans compte |
| 5 | E-mails de service | envoyer le code de connexion, la confirmation de suppression, l'avis d'un changement d'adresse et, une fois, celui de la nouvelle politique | contrat ; intérêt légitime pour l'avis de la politique | aucune copie chez nous ; 30 jours chez Resend |
| 6 | Contact et assistance | répondre à qui nous écrit | intérêt légitime | 3 ans après le dernier échange |
| 7 | Événements produit | savoir où l'app bloque ses utilisateurs | intérêt légitime | 13 mois |
| 8 | Statistiques d'usage internes | décider du produit | intérêt légitime | rien de nouveau n'est gardé |
| 9 | Publicité des versions 1.4.0 et antérieures | financer la version gratuite de ces versions, encore installées (l'app 2.0.0 n'a plus de publicité, Charles, 2026-12-10) | aucune : ces versions ne demandent pas de consentement (écart ouvert, fin du registre) | chez Google |
| 10 | Sécurité et journaux | limiter les abus, voir une attaque | intérêt légitime | 15 minutes en mémoire ; journaux 6 mois au plus |
| 11 | Sauvegardes | restaurer la base après une panne | intérêt légitime (sécurité des données) | 30 jours |

## Sous-traitants et destinataires

Personne d'autre que l'éditeur ne lit les données. Les sociétés ci-dessous
les hébergent ou les transportent pour lui (sous-traitants), ou traitent pour
leur propre compte ce que la personne leur confie (responsables de leurs
propres traitements).

| Qui | Rôle | Ce qu'il reçoit | Où | Contrat et transfert hors d'Europe | Source, lue le 2026-11-26 |
|---|---|---|---|---|---|
| Vultr (The Constant Company, LLC, États-Unis ; contact privacy@vultr.com) | sous-traitant : le serveur | tout ce que le serveur traite, base comprise | centre de Paris, France | avenant de traitement (« Data Protection Addendum », 2026) demandé par ticket le 2026-12-08, **signé par OVERRIDE le 2026-12-10** (DocuSign, Charles Polart, président) ; contre-signature de Vultr attendue ; transferts couverts par les clauses contractuelles types de l'UE, module 2 (responsable → sous-traitant), son annexe C ; copie signée gardée par Charles, hors du dépôt | `docs.vultr.com/support/platform/compliance/does-vultr-offer-a-data-processing-addendum`, `…/are-vultr-services-gdpr-compliant` |
| Cloudflare (Cloudflare, Inc., États-Unis) | sous-traitant : stockage R2 des sauvegardes ; acheminement des e-mails reçus à l'adresse de contact | les sauvegardes, chiffrées avant de quitter le serveur et illisibles sans une clé que Cloudflare n'a pas ; les messages écrits à l'adresse de contact, le temps de les faire suivre : sa documentation dit qu'Email Routing les fait suivre en temps réel, sans file d'attente ni nouvel essai de sa part, et montre dans le tableau de bord un journal de l'acheminement (expéditeur, destinataire, objet, date, résultat ; sa durée n'est pas donnée pour Email Routing) ; aucune page ne dit que le corps d'un message est gardé (lu le 2026-12-08 ; écart fermé) | R2 : juridiction Union européenne (le point d'accès du dépôt est en `.eu.r2.cloudflarestorage.com`) | DPA inclus dans ses conditions (il couvre les « Services » que Cloudflare traite pour le client, sans nommer Email Routing) ; inscrit au Data Privacy Framework, clauses contractuelles types en second | `cloudflare.com/dpa`, `cloudflare.com/trust-hub/gdpr` ; `developers.cloudflare.com/email-routing/postmaster`, `…/email-routing/get-started/email-routing-analytics` (lus le 2026-12-08) |
| Resend (Resend, Inc., États-Unis) | sous-traitant : envoi des e-mails | l'adresse du destinataire, l'objet et le corps de chaque e-mail (fiches 5 et 6), gardés 30 jours | États-Unis | DPA en vigueur pour tout compte ; clauses contractuelles types, et inscription au Data Privacy Framework | `resend.com/legal/dpa`, `resend.com/security/gdpr` |
| RevenueCat (RevenueCat, Inc., États-Unis) | sous-traitant : état des achats | l'identifiant du compte (un UUID), les reçus d'achat des stores, des informations techniques sur l'appareil ; jamais l'adresse e-mail (fiche 4). Depuis le chantier 9, lot 4, le serveur l'interroge aussi (clé secrète d'API v2, « Customer information » en lecture et écriture et « Project configuration » en lecture seule, gardée sur le serveur seul) : ce que porte un compte, qui porte un achat, le nom des produits et les apps du projet, déplacer un achat, effacer un client | États-Unis | DPA inclus dans ses conditions (version en vigueur depuis août 2026) ; clauses contractuelles types ; le Data Privacy Framework n'y est pas mentionné. Une demande d'effacement est à notre charge : le DPA ne décrit aucun moyen ; le serveur la fait par l'API à chaque suppression ou effacement d'un compte | `revenuecat.com/dpa`, `revenuecat.com/gdpr` |
| Apple | responsable de ses propres traitements : « Se connecter avec Apple », App Store (vente et encaissement) | de nous : rien. Apple sait que la personne se connecte à Dian Dian ou y achète. Par le système de l'iPhone, quand la personne les a activés : la clé d'un compte invisible dans le trousseau iCloud (chiffré de bout en bout, chantier 9, lot 5) et la copie du téléphone dans sa sauvegarde iCloud (fiche 3) | — | ses propres conditions | `apple.com/legal/privacy` |
| Google | responsable de ses propres traitements : connexion Google, Google Play (vente et encaissement), AdMob (publicité des versions 1.4.0 et antérieures, fiche 9) | de notre serveur : rien. Par le SDK publicitaire des versions 1.4.0 et antérieures, encore installées : des identifiants de l'appareil et des données d'usage, selon ses règles. Par le système d'Android, quand la personne a activé la sauvegarde : la copie du téléphone et les préférences de l'app (fiche 3), jamais la clé du compte ni la session (chantier 9, lot 5). Par les services Google Play, sur Android 9 et plus (chantier 9, lot 6) : la clé de restauration de l'app, qu'ils créent, gardent et portent vers le téléphone suivant (transfert direct, ou sauvegarde Android chiffrée de bout en bout) ; elle ne contient ni adresse ni identifiant de compte (fiche 2) | — | pour AdMob, « Google Ads Controller-Controller Data Protection Terms » | `support.google.com/admob/answer/9035987`, `business.safety.google/adscontrollerterms` |
| Microsoft (boîte Outlook de l'éditeur) | fournisseur de la boîte où arrivent les messages de contact | les messages de contact et leurs réponses | à relever par Charles | à relever par Charles | aucune : su par l'éditeur, pas par le code |

DB-IP et les opérateurs de robots (fiche 1) ne reçoivent rien : le serveur
télécharge leurs fichiers publics.

## Hébergement, transferts et sauvegardes

Le serveur est une machine virtuelle louée à Vultr dans son centre de Paris.
La base PostgreSQL, le backend et le serveur web (Caddy) y tournent ; seuls
les ports du web et de SSH sont ouverts. Vultr est une société américaine
(The Constant Company, LLC) : son avenant de traitement est signé par
OVERRIDE le 2026-12-10, la contre-signature de Vultr est attendue ; les
transferts vers les États-Unis y sont couverts par les clauses
contractuelles types de l'UE, module 2 (responsable → sous-traitant).

Toute la base est sauvegardée, chiffrée, vers Cloudflare R2 dans la
juridiction Union européenne (fiche 11). Les e-mails partent par Resend et
les achats passent par RevenueCat, tous deux aux États-Unis : ce sont les
deux transferts hors d'Europe de données rattachées à un compte.

Depuis le 2026-11-26 le site sert lui-même ses polices
(`backend/public/fonts/`) : une visite du site n'envoie plus aucune requête à
un tiers. Avant, chaque page les chargeait chez Google Fonts, qui recevait
l'adresse IP de chaque visiteur.

## Demandes des personnes

Une demande arrive à l'adresse de contact ; elle reçoit une réponse sous un
mois.

- **Effacement** : dans l'app (Réglages, « Supprimer le compte »), immédiat
  et en cascade sur toutes les tables (`backend/src/routes/auth.ts:272`) ; à
  la main pour qui n'a plus accès à l'app. Ce qui reste ensuite est dit dans
  les fiches 4 (Apple et Google) et 11 (sauvegardes, 30 jours) ; le client
  RevenueCat du compte est effacé par l'API, après la suppression.
- **Accès et copie** : à la main. Les lignes du compte sont lues dans la base
  par `psql` et envoyées à la personne. Aucun script n'existe : il n'y a
  encore eu aucune demande.
- **Rectification** : l'app permet de tout modifier, sauf l'adresse e-mail,
  changée à la main sur demande.
- **Opposition aux événements produit** : fiche 7.
- **Opposition à la proposition Premium occasionnelle** : fiche 2.
- **Opposition à la mesure d'audience du site** : fiche 1.
- **Réclamation** : auprès de la CNIL (`cnil.fr/fr/plaintes`), ce que la
  politique de confidentialité indique.

---

## Fiche 1 — Mesure d'audience du site

| | |
|---|---|
| Créée le | 2026-11-25 |
| Mise à jour | 2026-12-22 (la page d'accueil a sa propre adresse) |
| Mise en service | avec la release unique (date à porter ici par Charles) |
| Code | `backend/src/audience/`, branché dans `backend/src/routes/landing.ts` |

### Finalité

Mesurer la fréquentation de la page d'accueil du site, à son adresse
`diandiantracker.com` (jusqu'au 2026-12-22 : `diandian.overridedev.com`, qui
y renvoie désormais et reste l'adresse de l'app et des pages légales), pour
le seul compte de Dian Dian : nombre de visites et de visiteurs du jour, clics vers
l'App Store et Google Play, site d'où viennent les visiteurs, type
d'appareil, pays, et passages des robots. Les chiffres ne sont jamais reliés
à un compte de l'app, à une installation, ni transmis à un tiers.

### Base légale et cadre

- RGPD : intérêt légitime (article 6.1.f) à connaître la fréquentation de
  son propre site.
- Article 82 de la loi Informatique et Libertés : aucun cookie ni traceur
  de mesure n'est déposé ni lu sur l'appareil du visiteur. Le seul cookie
  lié à ce traitement est celui de l'opposition, déposé à la demande du
  visiteur.
- Référence suivie : les lignes directrices de la CNIL sur les cookies et
  autres traceurs (délibération 2020-091) et sa grille d'auto-évaluation de
  la mesure d'audience (juillet 2025).

### Personnes concernées

Les visiteurs du site. Pas les utilisateurs de l'app en tant que tels :
l'app n'appelle pas les pages du site que le compteur regarde.

### Données

| Donnée | Ce qui en est fait |
|---|---|
| Adresse IP | Lue en mémoire le temps de la requête : pour trouver le pays (base DB-IP chargée en mémoire), pour l'empreinte du jour, et pour vérifier qu'un robot vient bien des plages d'adresses de son opérateur. Jamais écrite : ni en base, ni dans un journal. |
| `User-Agent` | Lu en mémoire : réduit à une classe d'appareil, une famille de navigateur, le nom d'une app à navigateur intégré, ou le nom d'un robot. Le `User-Agent` complet n'est jamais écrit. |
| En-tête `Referer` | Réduit au nom de domaine du site d'origine. L'adresse de la page d'origine n'est jamais écrite. |
| Paramètre `utm_source` | Sa valeur n'est jamais écrite. Seul reste le fait qu'un lien était marqué, et, quand il n'y a pas de `Referer`, le nom de domaine que désigne une valeur d'une liste fermée (voir « Risque résiduel »). `utm_campaign` n'est jamais lu par le compteur. |
| Empreinte du jour | `SHA-256(sel du jour ‖ domaine ‖ IP ‖ User-Agent)`, gardée en mémoire jusqu'à minuit UTC pour compter les visiteurs distincts. Le sel est tiré au hasard chaque jour, vit en mémoire seulement, n'est dérivé d'aucun secret et n'est jamais écrit. Le sel et les empreintes d'un jour sont effacés de la mémoire dans les secondes qui suivent minuit UTC (un contrôle toutes les 5 secondes) : passé ce moment, elles ne peuvent plus être recalculées. Un redémarrage du serveur efface le tout. |
| Ce qui est écrit en base | Des compteurs par jour (`audience_counts`, `audience_totals`), puis par mois (`audience_months`) : type (visite ou clic store), store, site d'origine, lien marqué ou non, classe d'appareil, famille de navigateur, app à navigateur intégré, langue de la page, pays, et pour les robots leur famille, leur nom et le résultat de la vérification. Aucune ligne ne décrit une personne. |

Aucune donnée sensible. Aucun identifiant de visiteur ne dure plus d'un jour.

### Destinataires

Le responsable du traitement, seul. Pas d'outil d'analyse tiers, pas de
script tiers sur la page, et depuis le 2026-11-26 plus aucune ressource
chargée chez un tiers : le site sert lui-même ses polices. Sous-traitant :
l'hébergeur du serveur (voir « Hébergement, transferts et sauvegardes »).

### Durées de conservation

- Compteurs par jour : 25 mois au plus (le mois en cours et les 24
  précédents), puis remplacés par un total par mois (visites, clics par
  store, passages de robots).
- Sauvegardes chiffrées de la base, où ces compteurs figurent : 30 jours
  (fiche 11).
- Empreintes et sel : la journée en cours, en mémoire.
- Cookie d'opposition (`dd_noaudience`) : 13 mois sur l'appareil du visiteur.

### Information et droit d'opposition

- Section « Mesure d'audience du site » de la politique de confidentialité
  (`/privacy`), en quatre langues, et ligne en pied de page du site.
- Opposition : page `/privacy/audience`, qui dépose le cookie
  `dd_noaudience` ; le visiteur n'est alors plus compté du tout. Depuis le
  2026-12-22 cette page n'est servie qu'à l'adresse où les visites sont
  comptées (`diandiantracker.com`) : demandée à l'adresse de l'app, elle y
  renvoie, car le cookie n'appartient qu'à une adresse. Limite connue : un
  refus exprimé à l'ancienne adresse avant cette date reste respecté pour
  les visites qui passent par elle (la page y est alors servie sans être
  comptée), mais il est inconnu à la nouvelle, où le visiteur doit le
  refaire ; ces cookies s'éteignent au plus tard en janvier 2028. Les
  navigateurs qui envoient « Global Privacy Control » ou « Do Not Track » ne
  sont pas comptés non plus, sans rien avoir à faire. L'opposition est
  vérifiée avant que l'adresse IP ou le `User-Agent` ne soient lus par le
  compteur (la page elle-même lit le `User-Agent` de chaque visiteur, sans
  le garder, pour choisir le bouton du store à afficher).
- Les droits d'accès, de rectification et d'effacement n'ont pas d'objet :
  aucune ligne ne peut être rattachée à une personne.

### Hébergement et transferts

Serveur privé virtuel loué à Vultr, dans son centre de Paris : les compteurs
sont dans la base PostgreSQL de ce serveur, en France. Comme le reste de la
base, ils figurent dans ses sauvegardes chiffrées, envoyées vers Cloudflare
R2 dans la juridiction Union européenne (fiche 11). L'avenant de traitement
de Vultr est signé par OVERRIDE le 2026-12-10 : voir « Hébergement,
transferts et sauvegardes ».

Deux services sont interrogés par le serveur, sans qu'aucune donnée de
visiteur ne leur soit envoyée : DB-IP (téléchargement mensuel de la base
des pays, licence CC BY 4.0, lien « IP Geolocation by DB-IP » sur le site)
et les opérateurs de robots qui publient leurs plages d'adresses
(téléchargement quotidien de listes publiques).

### Mesures de sécurité

- Rien d'identifiant n'est écrit ; le compteur ne peut donc rien divulguer
  sur une personne, même en cas de fuite de la base.
- Les valeurs écrites par celui qui envoie la requête (site d'origine, nom
  de robot) sont nettoyées et plafonnées par jour. Le nom d'un robot n'est
  gardé que s'il a la forme d'un nom de produit : un morceau d'adresse
  e-mail ou d'URL trouvé dans un `User-Agent` est compté sous « other ».
- La page d'opposition n'accepte un choix que de son propre formulaire : un
  autre site ne peut ni opposer un visiteur ni lever son opposition.
- Pas de journal d'accès du serveur web (Caddy) ; le journal de requêtes du
  backend n'existe qu'en développement.
- Lecture des chiffres par un script SQL en lecture seule
  (`backend/scripts/prod-landing.sql`), qui affiche « <10 » pour toute
  cellule sous dix dans les croisements par mois.

### Risque résiduel : le repli sur `utm_source`

La grille d'auto-évaluation de la CNIL (juillet 2025) exclut de l'exemption
de consentement « toute mesure à visée marketing », dont la « mesure des
canaux d'acquisition », et recommande de désactiver « toute collecte …
d'UTM ou d'identifiant de campagne dans les URLs ».

Ce que fait le compteur : quand le navigateur n'envoie pas de `Referer`, un
`utm_source` qui figure dans une liste fermée de sites (`pinterest.com`,
`chatgpt.com`, `instagram.com`…) est traduit en ce nom de domaine ; toute
autre valeur est jetée, et `utm_campaign` n'est jamais lu. La colonne
`origin_from` dit, pour chaque compteur, si l'origine vient du `Referer` ou
de ce repli, ce qui permet de mesurer sa part.

Pourquoi : les apps ChatGPT n'envoient presque jamais de `Referer` ; sans
ce repli, ces visites n'auraient pas d'origine du tout. Notre lecture : la
valeur gardée n'en dit pas plus qu'un nom de domaine d'origine, que
l'exemption admet. C'est une lecture, pas une certitude : le risque est
qu'elle soit jugée trop large.

Ce qui permet de revenir en arrière : le réglage `AUDIENCE_TAG_FALLBACK=off`
éteint le repli sans changer le code ; il ne reste alors que le drapeau
« lien marqué ». Décidé par Charles le 2026-11-23, à revoir si la CNIL
précise sa position.

Le détail par épingle ou par campagne ne se lit pas sur le site : il reste
dans Pinterest Analytics, App Store Connect et la Play Console.

---

## Fiche 2 — Comptes et connexion

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/routes/auth.ts`, `backend/src/lib/oauth.ts`, `backend/src/lib/jwt.ts`, `backend/src/db/schema.ts` ; la proposition Premium : `backend/src/lib/upsell.ts`, `flutter_app/lib/data/upsell.dart`, `upsell_proposer.dart` |

**Finalité.** Ouvrir un compte, s'y connecter (adresse e-mail et mot de
passe, Apple ou Google), retrouver l'accès à son compte, et garder ses
réglages d'un appareil à l'autre. Depuis le chantier 6 (2026-12-08) :
proposer Premium de temps en temps, au bon moment, sans insister (la
pop-up Premium occasionnelle, `docs/superpowers/specs/2026-11-23-premium-popup-design.md`).

**Base légale.** Exécution du contrat (article 6.1.b) : sans compte, l'app
d'aujourd'hui ne fonctionne pas. La proposition Premium : intérêt légitime
(article 6.1.f), choisir quand proposer Premium ; la personne s'y oppose en
nous écrivant (plus bas), et la politique le dit.

**Personnes concernées.** Les utilisateurs de l'app.

| Donnée | Ce qui en est fait |
|---|---|
| `users` | L'adresse e-mail, absente pour un compte invisible (chantier 9 : un compte créé sans identité, rouvert par la clé du téléphone, voir `account_keys`) ; la date du dernier contact de l'app (`last_seen_at`, au plus une mise à jour par heure), d'où partent les effacements automatiques des comptes invisibles ; pour un compte né de la copie qu'un téléphone gardait d'un autre compte encore existant (chantier 9, lot 5 : téléphone restauré sans la clé du compte, ou « Continuer sans compte avec les trackers de cet appareil »), l'identifiant de ce compte d'origine (`copy_of`), effacé quand le compte reçoit une identité ; l'empreinte Argon2id du mot de passe, jamais le mot de passe (vide pour un compte ouvert par Apple ou Google) ; `email_verified`, vrai seulement quand Apple ou Google l'affirme (une adresse saisie n'est pas vérifiée aujourd'hui) ; le thème, la langue et le curseur choisis ; la date de création ; `vip`, posé à la main par l'éditeur pour ses comptes de test et ses invités ; `events_opt_out` (fiche 7) ; `invitations_shown`, le dernier palier de l'invitation à créer un compte déjà montré (0, 3 ou 7 jours coloriés, chantier 9, lot 3), pour ne jamais la montrer deux fois. Depuis le chantier 6, la mémoire de la proposition Premium occasionnelle : les raisons déjà montrées (`upsell_shown` : `trackers`, `stats_ready`, `link_found`, `year_end_<année>`), la date de la dernière (`upsell_last_at`), les « Plus tard » de suite et la date du dernier (`upsell_refusals`, `upsell_refused_at`), et l'opposition de la personne (`upsell_off`). Le serveur ne sait rien de plus : la raison est choisie sur le téléphone (fiche 3), il ne fait que la donner une fois (`POST /api/auth/upsell`) et noter la réponse (`/upsell/answer`) ; deux comptes réunis gardent l'union des raisons montrées, la date la plus récente, les refus les plus nombreux et l'opposition de l'un ou l'autre (`backend/src/lib/joinAccounts.ts`). Les réglages (`UPSELL*`, `backend/.env.example`) ne concernent personne en particulier. |
| `oauth_accounts` | Le fournisseur (Apple ou Google) et l'identifiant stable qu'il donne pour la personne. Du jeton qu'il envoie, le serveur ne lit que l'identifiant et l'adresse e-mail (pour Apple, ce peut être une adresse relais) ; un jeton Google peut porter un nom et une photo, qui ne sont ni lus ni gardés. L'app demande à Apple le nom de la personne (`flutter_app/lib/widgets/oauth_buttons.dart`) mais ne l'envoie jamais au serveur. |
| `account_keys` | Les clés d'un compte invisible (chantier 9) : pour chacune, l'empreinte SHA-256 d'un secret de 32 octets créé par un téléphone, qui rouvre la session de ce compte. Jamais la clé elle-même. Un compte en a une, ou plusieurs depuis le chantier 9, lot 5 : quand deux comptes invisibles sont réunis par la clé (un appareil a trouvé dans le trousseau la clé d'un autre compte de la personne), le compte qui reste reçoit les clés de celui qui disparaît, pour que ses autres appareils continuent sur le compte qui reste. Conséquence connue : tout appareil qui a eu la clé de l'un des deux ouvre le compte réuni. Parties avec le compte, et toutes quand il reçoit une identité. |
| `deleted_accounts` | Le souvenir d'un compte supprimé ou effacé d'office (compte invisible inactif, raison `purged`, chantier 9, lot 4) : son identifiant, la raison et la date, et pour un compte absorbé par un autre (chantier 9, lot 3 : « J'ai déjà un compte », ou une adresse reprise par un autre compte ; lot 5 : deux comptes invisibles réunis par la clé, raison `keys_merged`), l'identifiant de celui qui l'a absorbé ; rien d'autre. Une clé ou une copie de téléphone restaurée qui revient apprend que le compte a été supprimé, ou rejoint, au lieu de le faire revivre ; un téléphone resté hors ligne envoie ce qu'il avait en attente au compte qui l'a absorbé. Gardé 24 mois (purge quotidienne, `backend/src/lib/retention.ts`), comme les traces de suppression. Quand un compte en absorbe un autre, ce qui suit le compte qui reste : ses trackers (sauf ceux identiques à un tracker du compte, et aucun si le téléphone n'avait pas un seul point), ses achats et leurs événements, ses événements produit (sauf si le compte qui reste s'y est opposé), ses traces de suppression, les réponses de synchronisation et ses identités Apple ou Google. |
| `account_notices` | Ce qui est arrivé à un compte depuis un autre appareil, pour que ses autres téléphones le disent une fois (« 2 trackers ont été ajoutés à votre compte depuis un autre appareil ») : le compte, la sorte d'avis, un nombre, ce qu'il dit de plus pour un Premium déplacé, fini ou repris (le genre de compte où il est allé, le store, la date de fin, un remboursement : chantier 9, lot 4), le numéro de synchronisation et la session qui l'a causé (elle ne le reçoit pas). Gardé 90 jours (purge horaire, `backend/src/index.ts`) ; parti avec le compte. |
| `sessions` | Une ligne par appareil connecté à un compte, de sa connexion à sa déconnexion : son identifiant, le compte, la date d'ouverture, et depuis le chantier 9, lot 5 : le genre d'appareil que l'app annonce (`iphone`, `ipad`, `android`, `web` ou `other`, jamais un modèle ni un nom) et la date du dernier contact de cette session (à l'heure près), que l'écran « Mes données » montre à la personne dans « Mes appareils ». Un téléphone qui rouvre son compte invisible par la clé envoie le jeton de la session qu'il tenait encore : elle est remplacée par la nouvelle, au lieu de rester ouverte comme « un autre appareil ». Les jetons d'accès la nomment et chaque requête vérifie qu'elle existe encore ; la fermer (déconnexion, compte supprimé, mot de passe changé par « mot de passe oublié », « Déconnecter mes autres appareils ») la supprime avec ses jetons. Depuis le lot 6 : le numéro de la demande qui a ouvert la session par une clé de restauration (`restore_request`, tiré au hasard par le téléphone), pour qu'une demande rejouée après une réponse perdue remplace cette session au lieu d'en laisser deux. Partie avec le compte ; une session dont tous les jetons ont expiré est supprimée par la purge horaire. |
| `restore_keys` | Les clés de restauration d'un Android (chantier 9, lot 6, cas 89 ; une session en garde trois au plus) : les services Google Play créent une paire de clés sur le téléphone et la portent vers le téléphone suivant de la personne (transfert direct, ou sauvegarde Android chiffrée de bout en bout) ; le serveur n'en garde que la moitié publique et l'identifiant, tirés au hasard par le téléphone, avec la session qui l'a créée et son compte. La clé elle-même ne quitte jamais les services Google Play, et ne porte ni adresse ni identifiant de compte (son « utilisateur » est tiré au hasard, son nom est celui de l'app). Sur le nouveau téléphone, elle signe un défi du serveur, qui ouvre alors une nouvelle session du même compte. Supprimée avec sa session, quelle que soit la façon dont celle-ci finit (déconnexion, « Déconnecter mes autres appareils », mot de passe changé, compte réuni ou supprimé, identité donnée au compte depuis un autre appareil, session inutilisée 18 mois) : une clé déjà portée sur un autre téléphone n'ouvre alors plus rien. Depuis le 2026-12-08, pour un compte sans identité aussi (voir plus bas). |
| `restore_challenges` | Les défis donnés à signer avec une clé de restauration : 32 octets au hasard, et la session qui l'a demandé quand il sert à créer une clé. Aucune donnée d'une personne. Effacé à l'usage, sinon après 5 minutes (purge horaire, `backend/src/lib/restoreKeys.ts`). |
| `refresh_tokens` | L'empreinte SHA-256 du jeton de session, valable 548 jours (18 mois) et renouvelée à chaque usage ; le jeton remplacé reste valable tant que son remplaçant n'a jamais servi (une réponse perdue ne déconnecte pas), puis est effacé ; les jetons expirés sont effacés toutes les heures. Le jeton d'accès (15 minutes) n'est écrit nulle part. |
| `ended_sessions` | L'empreinte des jetons d'une session fermée par le serveur (compte supprimé, mot de passe changé, « Déconnecter mes autres appareils ») et l'identifiant de la session, avec la raison : le téléphone concerné l'apprend à sa requête ou à son renouvellement suivant et dit pourquoi ; après une suppression, il efface sa copie. Rien d'autre, aucun lien avec un compte. Gardée 548 jours, la durée d'une session (purge quotidienne). |
| `email_codes` | Une ligne par adresse e-mail à qui un code a été envoyé (chantier 9, lot 2 : connexion, création de compte, « mot de passe oublié ») : l'adresse, que la personne ait un compte ou non ; une empreinte HMAC du code à 6 chiffres, jamais le code ; les essais (5 au plus) et l'expiration (10 minutes) ; les compteurs d'envois (5 par quart d'heure, 10 par jour) ; après usage, le numéro de la demande, le compte et la session qu'il a ouverts, pour qu'une demande rejouée après une réponse perdue retrouve la même réponse. Effacée 24 heures après le dernier envoi (purge horaire, `backend/src/lib/emailCodes.ts`), et avec le compte. |
| `login_failures` | Par adresse e-mail saisie à la connexion par mot de passe, qu'elle ait un compte ou non (chantier 9, lot 2, cas 76) : le nombre d'échecs de suite et la date du dernier. Sert la limite d'essais recommandée par la CNIL (5 essais, puis une attente qui double d'une minute à 2 heures). Effacée par un succès, et 24 heures après le dernier échec (purge horaire, `backend/src/lib/loginLimit.ts`). |
| `email_changes` | Un changement d'adresse d'un compte (chantier 9, lot 2, cas 77) : l'ancienne adresse, prouvée, et la nouvelle ; l'empreinte du lien d'annulation envoyé à l'ancienne adresse, jamais le lien ; l'expiration (7 jours) et la date d'usage. Tant qu'il vaut, l'ancienne adresse est tenue : personne d'autre ne la prend. Effacé à son expiration (purge horaire, `backend/src/index.ts`), et avec le compte. |
| `identity_proofs` | La preuve d'une identité faite depuis un compte invisible (chantier 9, lot 3 : « Créer mon compte », « J'ai déjà un compte »), ou la nouvelle adresse d'un compte qui appartient déjà à un autre compte (cas 77, « Réunir ») : le compte invisible et sa session, la sorte de preuve, l'adresse prouvée ou l'identifiant Apple/Google, le compte auquel elle mène s'il y en a un, l'empreinte du jeton (jamais le jeton) et celle de la clé du compte invisible, le résultat une fois servie. Valable 15 minutes ; effacée une heure après (purge horaire, `backend/src/index.ts`), pour qu'une demande rejouée retrouve sa réponse. |
| Sur le téléphone | Le jeton de session, l'adresse e-mail et l'identifiant du compte, dans le stockage sécurisé du système (`flutter_app/lib/services/storage_service.dart`) ; pour un compte invisible, la marque qui dit que le serveur l'a créé (`invisible_created_<id>`) et sa clé (32 octets), rangée depuis le chantier 9, lot 5 en deux entrées du trousseau (`flutter_app/lib/services/keychain_keys.dart`) : `invisible_key_<id>`, propre à l'appareil, jamais synchronisée ; et, sur iPhone et iPad seulement, `invisible_synced_<id>`, qu'Apple recopie sur les autres appareils Apple de la personne quand elle a activé le trousseau iCloud (chiffré de bout en bout par Apple : ni Apple ni l'éditeur ne lisent la clé). L'entrée synchronisée n'est pas écrite pour un compte provisoire (né d'une copie dont l'original existe encore) et part quand le compte reçoit une identité, est supprimé ou réuni ; la constante `KeychainKeys.syncedEntry` la retire d'un mot (le repli de la spec). Le jeton d'accès en mémoire seulement. Dans les préférences de l'app : les réglages, et depuis le lot 5 l'identifiant du compte courant (`current_account`), la fin définitive d'un compte de ce téléphone pour la redire à l'écran d'accueil (`account_end_<id>`), les reprises d'une copie envoyée ou d'une réunion par la clé dont la réponse s'est perdue (`copy_pending`, `copy_waiting_<id>`, `keys_join_pending` : des identifiants, jamais une clé) et ce qui a déjà été dit une fois (`key_said_<id>`). Sur Android, la sauvegarde de Google et le transfert d'un téléphone à l'autre n'emportent que le dossier des bases de données de l'app (la copie du compte, et celles que d'autres composants y rangent) et ses préférences (`flutter_app/android/app/src/main/res/xml/backup_rules.xml`, `data_extraction_rules.xml`) : jamais le stockage sécurisé, donc ni la clé ni la session. |

**Destinataires.** L'éditeur ; Vultr (hébergement). Apple ou Google quand la
personne choisit de se connecter par eux. Apple, pour la clé d'un compte
invisible, quand la personne a activé le trousseau iCloud (chantier 9, lot
5) : il la transporte chiffrée de bout en bout vers ses autres appareils,
sans pouvoir la lire.

**Durées.** La vie du compte. Un compte attaché (adresse, mot de passe,
Apple ou Google) n'est jamais effacé d'office. Un compte invisible que l'app
n'a pas rouvert depuis 12 mois — 30 jours s'il n'a pas un seul point — est
effacé avec ses trackers (chantier 9, lot 4, cas 61 et 62 ;
`backend/src/lib/retention.ts`, une minute après le démarrage puis chaque
jour) ; le délai part du plus tardif de son dernier contact et de la fin du
dernier achat qu'il a porté, et ne court pas tant qu'un tel achat est en
cours, sur lui ou sur un autre compte. Il est retenu comme effacé
(`deleted_accounts`, raison `purged`) : son téléphone l'apprend et garde sa
copie. La suppression, dans l'app, est immédiate et emporte toutes les
tables par cascade (`auth.ts`) ; un e-mail de confirmation part ensuite
(fiche 5) ; le compte reste 30 jours dans les sauvegardes (fiche 11).

**Opposition à la proposition Premium.** La politique de confidentialité
dit de nous écrire. À la demande, Charles lance sur la base, avec l'adresse
du compte :

```sql
UPDATE users SET upsell_off = true WHERE lower(email) = lower('<adresse>');
```

Un compte sans adresse (un compte invisible, chantier 9) se trouve par son
identifiant : un message écrit depuis l'app (Réglages, « Idée, bug ou
question ? ») le porte dans ses dernières lignes (`user: <identifiant>`).
Sinon, demander à la personne d'écrire depuis l'app.

```sql
UPDATE users SET upsell_off = true WHERE id = '<identifiant>';
```

Le serveur ne donne alors plus aucune pop-up à ce compte, quels que soient
les réglages (`UPSELL_REFUSALS_SINCE` ne remet pas l'opposition à zéro) ;
la réunion avec un autre compte la garde.

**Mesures de sécurité.** Argon2id ; jetons gardés sous forme d'empreinte ;
30 tentatives par quart d'heure et par adresse IP sur l'inscription, la
connexion et la connexion par Apple ou Google, 5 sur la demande de code ;
une connexion refusée et une demande de code répondent de la même façon que
le compte existe ou non ; HTTPS partout.

**Limite connue.** L'inscription répond « un compte existe déjà » pour une
adresse déjà prise : quelqu'un peut ainsi savoir si une adresse a un compte.
Le chantier 9 remplace cette inscription par un code envoyé à l'adresse.

**Risque connu : la clé d'un compte invisible (cas 90 de la spec).** Qui a
la clé ouvre le compte, et rien ne permet de fermer de loin la session d'un
appareil d'un compte invisible : un téléphone cédé sans avoir été effacé,
ou un appareil Apple resté sur le compte iCloud de la personne, garde
l'accès à ses trackers tant que le compte n'a pas reçu d'identité (ce qui
retire toutes ses clés) ou n'est pas supprimé. Depuis le lot 5, réunir deux
comptes invisibles par la clé donne au compte qui reste les clés des deux :
le risque s'étend à tout appareil qui a eu l'une ou l'autre. Accepté par la
spec ; « Mes données » montre les appareils connectés au compte, et créer
un compte ferme ces accès. À qui présente une clé fausse, le serveur ne dit
rien de ce qu'un compte contient (`backend/src/lib/accountKeys.ts`). À qui
présente l'identifiant d'un compte qui n'a plus de clé — il a reçu une
identité, a été supprimé à la demande ou effacé d'office —, il dit cet état,
et rien d'autre. `POST /api/auth/copy/status` répond de même sur
l'identifiant seul : l'état du compte, s'il est resté 30 jours sans être
ouvert, et la date d'une suppression à la demande. Cet identifiant est un
UUID tiré au hasard par le téléphone, que seul connaît un appareil qui a eu
le compte ou sa copie. Les demandes par clé et par identifiant sont limitées
par adresse IP (`backend/src/index.ts`) ; une copie envoyée, à 10 par heure,
comptées avant que son corps soit lu.

**La clé de restauration Android (lot 6, cas 89).** Elle est créée et
gardée par les services Google Play sur le téléphone, liée à l'app (son
nom de paquet et le certificat qui la signe), et portée par Google vers le
téléphone suivant de la personne : par transfert direct, ou dans la
sauvegarde Android chiffrée de bout en bout quand elle est activée avec un
verrouillage d'écran. Google agit là pour son propre compte (voir
« Sous-traitants et destinataires »). La clé ne porte rien de la personne :
son « utilisateur » est tiré au hasard à chaque création, son nom est
celui de l'app. Le serveur ne garde que sa moitié publique (`restore_keys`),
pour la session du téléphone qui l'a créée (les trois dernières qu'elle a
créées : une clé faite sans sauvegarde a pu être portée par transfert
direct avant que le téléphone en refasse une) : tout ce qui ferme cette
session — et une déconnexion faite hors ligne est dite au serveur dès le
retour du réseau — fait que la clé n'ouvre plus rien, même déjà portée
ailleurs. « Déconnecter mes autres appareils » et un mot de passe changé
font aussi oublier les clés du téléphone qui le demande, qui en refait
une. Sans un défi du serveur, rien n'est dit d'une clé. Avec un défi, à
qui présente l'identifiant d'une clé qu'aucune session ne tient plus (32
octets au hasard, que seuls le téléphone, Google et le serveur ont eus),
le serveur dit seulement cela ; d'une clé qu'il tient, il ne dit rien
avant d'avoir vérifié la signature, puis seulement qu'un compte sans
identité n'est pas tenu par ce téléphone. Un compte
sans identité rouvert ainsi reçoit une clé de compte de plus, tirée par le
téléphone : chaque téléphone restauré depuis une même clé de restauration
en ajoute une, comme le fait déjà chaque appareil d'un trousseau ; toutes
tombent quand le compte reçoit une identité. Au journal du serveur :
l'origine d'une clé refusée ou acceptée, seulement quand elle a la forme
de l'empreinte d'un certificat public (sinon le mot « malformed » : c'est
un texte que le client envoie), une fois par valeur, 200 lignes au plus
par démarrage, et rien d'autre de la clé. Une déconnexion dite par le seul
jeton de la session a son propre plafond (30 par quart d'heure et par
adresse IP). Créer une clé demande, en plus de la session, son jeton de
rafraîchissement : un jeton d'accès seul (15 minutes), s'il fuyait un
jour, ne suffit pas à fabriquer une clé, donc un accès durable.

**Pour un compte sans identité aussi (2026-12-08).** Charles a demandé
d'appliquer les recommandations de Fable : l'app crée aussi la clé d'un
compte sans identité (`RestoreKey.forInvisible`,
`flutter_app/lib/services/restore_key.dart`). Un changement d'Android
continue alors dans le même compte (cas 84) au lieu d'en faire un compte
provisoire (cas 85). Le serveur ne rouvre un tel compte que sur un
téléphone qui en garde la copie ou la marque (principe 7), et le
téléphone y ajoute une clé de compte à lui (principe 4). Ce que cela
ouvre — deux Android, ou deux personnes qui partagent un compte Google ou
une sauvegarde, dans un même compte sans identité — est pesé dans
l'analyse d'impact de la fiche 3. Repli sur le serveur seul, sans
nouvelle version de l'app : `RESTORE_KEYS_INVISIBLE=off`. Un compte sans
identité n'est alors plus prévenu et ne fait plus de clé ; celles qu'il
avait faites restent avec leur session mais n'ouvrent rien tant que le
réglage est éteint : `/restore` répond « pas ici » (la copie du téléphone
devient un compte provisoire, cas 85), compté à part (`account.restore.refused.invisible_off`,
`backend/scripts/prod-accounts.sql`).

## Fiche 3 — Contenu des trackers

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/routes/pages.ts`, `cells.ts`, `legends.ts`, `bootstrap.ts`, `stats.ts`, `backend/src/lib/ws.ts` |

**Finalité.** Garder ce que la personne note dans ses trackers et le lui
rendre sur tous ses appareils.

**Base légale.** Exécution du contrat (article 6.1.b). Pour un tracker
Cycle, depuis le 2026-12-08 : le consentement explicite de la personne
(article 9.2.a), demandé avant sa création (plus bas).

**Personnes concernées.** Les utilisateurs de l'app.

| Donnée | Ce qui en est fait |
|---|---|
| `pages` | Un tracker : son titre, son année, sa position, sa palette, deux marques techniques (`keep_free`, `client_id`), ses numéros de version (synchronisation hors ligne), et depuis le chantier 9, lot 5, dans un compte né de la copie d'un téléphone : l'identifiant du tracker du compte d'origine dont il est la copie (`origin_id`), pour qu'un retour vers ce compte reporte les changements au lieu de doubler le tracker. Effacé quand le tracker rejoint un autre compte ou que le compte reçoit une identité. Depuis le chantier 5 (lot 1), ses réglages : comment il se colorie (`cadence` : tous les jours, ou seulement les jours où ça arrive ; vide = jamais demandé), si ses couleurs vont du plus au moins (`scale`), son rappel (`reminder` : non, matin, soir), le modèle dont il vient et sa forme (`template`, `template_form`), l'estimation de la prochaine fois (`estimate`), et la date où son remplissage a été confirmé (`fill_confirmed_at`). Depuis le chantier 5 (lot 2), pour un tracker « seulement quand » qui en a plusieurs, la couleur dont la carte du rythme de la page Stats parle (`rhythm_legend_id`, vide = la couleur du haut ; vidée quand cette couleur est supprimée). Les trackers qui existaient avant sont reconnus une fois par le serveur, qui compare leurs libellés à ceux des légendes que l'app 1.4.0 faisait (voir `server_jobs`) ; il ne déduit jamais un modèle nouveau, Cycle compris, d'un texte libre. Depuis le 2026-12-08, pour un tracker Cycle, la date du consentement explicite de la personne (`health_consent_at`) : l'horloge du serveur pour un consentement donné à l'instant ; celle que le téléphone garde déjà quand le tracker revient d'une copie, d'un retour ou d'une réunion de comptes, si elle est valide et pas dans le futur. Vide pour tout autre tracker. |
| `cells` | Un jour colorié : la date, la couleur, un commentaire libre, les dates de création et de modification. |
| `legends` | Une entrée de légende : une couleur et son libellé ; depuis le chantier 5 (lot 1), si elle est dans l'échelle ou à part (`in_scale`), si c'est la couleur « rien » d'un modèle (`nothing`), et sa place dans le modèle (`template_slot`). |
| `server_jobs` | Les tâches que le serveur lance une seule fois à son démarrage (chantier 5 : reconnaître les trackers qui existaient avant leurs réglages) : un nom, quand elle a commencé, quand elle a fini. Aucune donnée personnelle. |
| Synchronisation en direct | Par WebSocket, entre les appareils d'un même compte. Rien n'y est gardé. |
| `deletions` | La trace de ce qui a été supprimé (un tracker, une légende, un jour) : son identifiant, son tracker, son numéro de version, sa date, rien de son contenu. Sert aux autres téléphones du compte et à écarter une modification faite hors ligne sur ce qui n'existe plus. Gardée 24 mois (purge quotidienne, `backend/src/lib/retention.ts`), comme le souvenir des comptes supprimés ; partie avec le compte. |
| `sync_mutations` | Les modifications qu'un téléphone envoie, en ligne comme après avoir été hors ligne : l'identifiant qu'il leur donne et la réponse du serveur (appliquée, écartée, refusée), pour qu'un renvoi ne soit jamais appliqué deux fois. Une modification écartée garde dans sa réponse la version que le serveur a conservée (une couleur, un commentaire, un nom) : c'est ce que le téléphone montre dans son message. Gardées 90 jours (purge quotidienne, `backend/src/lib/retention.ts`) ; parties avec le compte. |
| `sync_stats` | La mesure de la synchronisation hors ligne, par semaine : synchronisations qui ont envoyé des modifications faites hors ligne, leur nombre, combien ont été écartées et pourquoi ; et celle des comptes (chantier 9, lot 3) : comptes invisibles créés, comptes créés avec une identité, connexions par code, comptes invisibles qui ont pris une identité ensuite (par tranche d'âge du compte, avec ou sans achat), comptes rejoints, réunis ou remplacés, supprimés à la demande, codes envoyés jamais saisis ; depuis le lot 5 : comptes invisibles retrouvés par une clé du trousseau (celle de l'appareil ou celle qu'Apple synchronise), comptes invisibles réunis par la clé, comptes nés d'une copie de téléphone, comptes effacés revenus par leur copie, copies refusées parce que le compte avait été supprimé à la demande, copies revenues à leur compte d'origine. Des nombres seulement, aucun compte ni appareil (lu par `backend/scripts/prod-sync.sql` et `backend/scripts/prod-accounts.sql`). Depuis le chantier 5 (lot 1), le nombre de trackers créés depuis chaque modèle (`tracker.created.template.<modèle>`), par semaine, sans le compte. Depuis le 2026-12-08, jamais un tracker Cycle : ses données ne servent qu'à la personne. Seul un défaut est compté, un Cycle arrivé sans consentement (`tracker.cycle_without_consent`, qui doit rester à zéro). Un tracker que le téléphone recrée sur le compte après un retour (`rejoin`, rare) ou rapporte d'un compte absorbé (H25) y est compté une seconde fois (jamais un Cycle). |
| Sur le téléphone | Depuis la release du chantier 10, une copie complète du compte (tous les trackers, légendes, jours et commentaires de toutes les années, les réglages) et la file des modifications pas encore acceptées par le serveur, dans une base SQLite par compte, `dian_<id du compte>.db` du dossier des bases de l'app (`flutter_app/lib/data/local_store.dart`). Avec chaque modification en attente, le nom du tracker et de la légende au moment du geste, pour le message qui dit ce qui n'a pas été gardé. Depuis le 2026-12-08, la date du consentement d'un tracker Cycle (`health_consent_at`, version 4 du schéma), qui part avec la copie et la réunion de comptes. Effacée à la déconnexion et quand le compte est supprimé ; quand le serveur ferme la session, elle reste sur le téléphone, cachée, jusqu'à la reconnexion à ce compte, et une connexion à un autre compte l'efface (après avoir prévenu si des modifications attendaient). L'ancienne copie de l'année affichée (`snapshot_v1.json`, apps 1.3.0 et 1.4.0) n'est plus écrite : lue à la première ouverture après la mise à jour, elle est effacée dès que la copie complète est arrivée. Comme le reste des données de l'app, la copie peut être emportée par la sauvegarde du téléphone (iCloud ; sur Android, la sauvegarde automatique de Google, que l'app ne désactive pas et qui, depuis le chantier 9, lot 5, n'emporte que les bases et les préférences de l'app, jamais le stockage sécurisé). Depuis le lot 5, une copie arrivée sur un téléphone sans la clé de son compte (téléphone restauré d'une sauvegarde ; sur iPhone, après dix minutes laissées à la clé du trousseau iCloud pour arriver) est envoyée au serveur (`POST /api/auth/copy`, `backend/src/lib/copies.ts`), qui en fait un compte invisible : le compte effacé d'office revient sous son identifiant ; si le compte d'origine existe encore, un compte neuf dit provisoire, qui retient l'identifiant du compte d'origine (`users.copy_of`) et de chacun de ses trackers (`pages.origin_id`), et dont le téléphone garde, cachée, la copie d'origine, pour qu'un retour à ce compte y reporte les changements au lieu de doubler les trackers. Quand le compte d'origine n'a pas été rouvert par l'app depuis 30 jours (`COPY_IDLE_DAYS`), le compte né de sa copie n'est plus provisoire : sa clé est alors rangée aussi dans l'entrée synchronisée, comme celle d'un autre compte invisible. La copie d'un compte supprimé à la demande n'est jamais reprise : le serveur la refuse et le téléphone l'efface ; celle d'un compte attaché ne devient un compte que si la personne le demande (« Continuer sans compte avec les trackers de cet appareil »). Au plus 10 copies par heure et par adresse IP. Depuis le chantier 4, les rappels : leurs réglages (activés, heures, « Nommer mes trackers »), le plan programmé et les rappels passés pas encore lus par une ouverture (heures, moments, identifiant du texte — jamais un nom), les textes déjà utilisés, la date du dernier message et de la dernière ouverture, le jour du dernier `app.open`, l'état de la proposition et le jour de sa dernière apparition, la date du premier lancement de cette version, et la date de création de chaque compte entré sur ce téléphone (`account_created_at_<id>`, effacée avec le compte), dans les préférences (sauvegardées comme elles) ; « autorisation vue sur cette installation » et « refus déjà donné au dialogue du système » dans le cache de l'app (hors sauvegarde, partis avec une réinstallation comme l'autorisation du téléphone). Les notifications sont programmées par le téléphone ; leur texte nomme des trackers seulement si la personne l'a choisi, et alors aussi sur l'écran verrouillé. Rien n'en part vers le serveur, sauf les événements de la fiche 7. Depuis le chantier 8, les astuces : par compte, ce que la personne a déjà fait (`features_used_<id>` : des noms de gestes et leur nombre, borné à 99), l'état de chaque astuce (`tips_<id>` : sorties, dernière date, réussie ou rangée), les jours d'usage (`usage_days_<id>`) et le dernier tracker ouvert pour le carnet (`tips_last_tracker_<id>`), effacés avec le compte ; depuis le chantier 7, huit noms de gestes de plus (`zoom.pinch`, `zoom.selector`, `zoom.letter`, `page.swipe`, `page.arrows`, `view.zoomed`, `sidebar.swipe`, `sidebar.chevron`), et ni le niveau du zoom ni l'état de la barre ne sont gardés (un tracker s'ouvre toujours sur l'année, barre dépliée ; le dernier mois ouvert dans chaque année reste en mémoire le temps de la séance) ; le jour où chaque fenêtre de l'app s'est montrée (`window_day_<nom>`). Rien n'en part vers le serveur, sauf les événements de la fiche 7. Depuis le chantier 5 (lot 2), la page Stats : par tracker, le jour où « Plus tard » a été répondu à sa question sur le remplissage (`stats_later_<id du tracker>`) ou sur l'ordre de ses couleurs (`stats_later_order_<id du tracker>`), la question revenant sept jours après, et les écarts du rythme que la personne a demandé de compter quand même (`stats_counted_<id du tracker>` : la date de début de chaque écart ; l'écran du tracker le lit aussi, pour la fenêtre de l'estimation dans sa grille). Le lot 3 (estimation, liens entre trackers, phrase du jour de la semaine) ne garde rien de plus : tout est recalculé à chaque ouverture. Rien n'en part vers le serveur, sauf les événements de la fiche 7. Depuis le chantier 6, la proposition Premium occasionnelle : pour choisir quand proposer Premium, le téléphone lit la copie du compte (combien de trackers, les jours coloriés, une carte Premium prête, un lien entre deux trackers), sur le téléphone, jamais avec un tracker Cycle (ni sujet, ni dans un lien, ni compté, et un jour colorié dans un tracker Cycle ne la fait jamais venir) ; il ne garde que le jour où un écran Premium a été vu (`paywall_seen_day`), le jour de la pop-up (`window_day_premium_popup`, `window_day_stats_ready`) et une réponse que le serveur n'a pas reçue (`upsell_pending_answer` : l'identifiant du compte, la raison, la réponse), effacée une fois envoyée. Vers le serveur ne partent que le nom de la raison et la réponse (fiche 2), et les événements de la fiche 7. Depuis le chantier 12 (2026-12-09), les widgets : tant qu'une session est ouverte, qu'un widget soit posé ou non, l'app écrit pour eux un résumé (`dd_widget_summary`, `flutter_app/lib/data/widget_summary.dart`, `lib/services/widget_publisher.dart`) : la palette du thème, les mots dans la langue de l'app, et ses trackers non verrouillés, dans l'ordre de la liste — leur identifiant, leur nom, s'ils sont un Cycle, leur cadence, leurs couleurs avec leur libellé et l'identifiant de leur légende, et la couleur de chaque jour du 25 décembre de l'an passé au 31 janvier de l'an prochain (depuis la relecture finale du lot 2 : le widget 5 colorie le jour de l'an avant que l'app soit rouverte) ; jamais un commentaire. Depuis le lot 2 (widget 5, « Colorier sans ouvrir »), le résumé porte aussi l'identifiant du compte de la session (`account`), toute la légende de chaque tracker dans son ordre (`legend` : couleur, libellé, identifiant) et, pour aujourd'hui et hier seulement, s'ils ont un commentaire (`noted`, la place du jour — jamais le commentaire). Sur iPhone dans l'espace partagé avec les widgets (groupe d'apps `group.app.mydiandian`), qu'emporte la sauvegarde iCloud comme le reste de l'app ; sur Android dans les préférences de home_widget (`HomeWidgetPreferences`), hors de la sauvegarde Google (qui ne prend que les bases et `FlutterSharedPreferences`). Effacé dès que la session se ferme (déconnexion, suppression du compte, session fermée par le serveur, compte rejoint), et à un lancement qui s'achève sans session (l'app tuée pendant une déconnexion) ; les widgets se redessinent alors en « Ouvrez Dian Dian ». Sur Android, le tracker choisi pour chaque widget (`DianDianWidgets`, `tracker_<widget>`), oublié quand le widget est retiré, hors sauvegarde ; sur iPhone, ce choix est gardé par le système avec le widget. Depuis le lot 2, un toucher sur une couleur du widget 5 écrit un geste par entrée, à côté du résumé (`dd_widget_gesture.<id>` : identifiant, compte, tracker, jour, couleur posée ou rien pour un jour effacé, identifiant de sa légende, couleur montrée avant, « le jour avait un commentaire », heure du toucher), par l'extension des widgets sur iPhone (`ios/DianDianWidgets/Gestures.swift`) et par le récepteur de l'app sur Android (`widgets/ColorReceiver.kt`, `Gestures.kt`), sans Dart ni écran. Chaque lecture du résumé par un widget y pose les gestes de son compte. À l'ouverture suivante, l'app prend les gestes du compte de la session dans sa copie et sa file, comme un jour colorié dans l'app (`lib/services/widget_gestures.dart`), et efface chaque entrée une fois enregistré un résumé qui montre son geste (un second toucher se décide ainsi sur ce que le widget montre) ; elle garde l'identifiant de chaque geste pris 90 jours (table `widget_gestures` de la base du compte, version 5 du schéma, avec la colonne `queue.quiet`), pour ne jamais prendre deux fois le même. Les gestes d'un compte partent avec sa copie (déconnexion sans garder la copie, copie oubliée) et ceux d'un compte qui n'a plus de copie sur le téléphone à la prise suivante. Pour que le widget annule un rappel devenu inutile, l'app écrit à côté du résumé le plan des rappels du compte (`dd_widget_reminders` : compte, et pour chaque rappel son numéro, son heure, son jour et les trackers qu'il attend — jamais son texte), effacé à la fin de la session ; un rappel annulé par un widget est noté (`dd_widget_cancelled.<numéro>@<heure>`) jusqu'à ce que son heure soit passée ou qu'il soit reprogrammé, et effacé à la fin de la session. Sur Android, l'annulation retire l'alarme de flutter_local_notifications et son entrée de la liste que le plugin garde pour les redémarrages (préférences `scheduled_notifications`). Les jours coloriés depuis un widget pas encore comptés attendent dans les préférences (`widgets_colored_days` : compte et jour), jusqu'à l'envoi de l'événement de la fiche 7. L'heure du dernier geste pris y est gardée aussi (`widgets_last_gesture`), pour le téléphone comme celle de la dernière ouverture : les rappels la comptent comme une présence, et leur dernier message ne vient que dix jours après la plus tardive des deux. Le résumé, le plan, les gestes en attente et les notes d'annulation sont dans l'espace du résumé, avec ses sauvegardes (iCloud ; hors de la sauvegarde Google) ; `widgets_colored_days`, `widgets_last_gesture` (préférences de l'app) et les identifiants des gestes pris (base du compte) sont sauvegardés comme elles, iCloud ou Google. Les widgets montrent les noms et les jours des trackers sur l'écran d'accueil, à qui voit le téléphone déverrouillé ; sur iPhone, le système peut aussi les montrer téléphone verrouillé (affichage du jour, mode En veille) selon les réglages de la personne : noms, libellés et points sont marqués `privacySensitive`, que le système masque selon ces réglages, et l'app demande au système qu'un toucher sur une couleur du widget 5 y fasse d'abord déverrouiller (`ColorIntent`, `authenticationPolicy = .requiresAuthentication`), à vérifier sur un iPhone avant la sortie (`docs/FABLE.md`), la politique ne disant que ce que l'app demande ; celui de l'écran verrouillé ne montre que des nombres. Un tracker Cycle n'est montré que dans un widget où la personne l'a choisi (jamais par défaut, jamais dans « Mes trackers ») ; ses jours sont pourtant dans le résumé, pour ce choix. Rien n'en part vers le serveur, sauf les événements de la fiche 7 ; la politique le dit (section 2, « Widgets »). |

**Destinataires.** L'éditeur, qui ne lit le contenu de personne en
particulier (voir la fiche 8 pour les totaux) ; Vultr (hébergement).

**Durées.** La vie du compte. Un tracker, un jour ou une légende supprimés
dans l'app le sont aussitôt dans la base, et 30 jours plus tard dans les
sauvegardes.

**Données de santé : le tracker Cycle (décidé le 2026-12-08).** Charles a
demandé d'appliquer les recommandations de Fable (« fais selon tes
recommandations, et pas de on fera plus tard »). Un tracker Cycle (les
jours des règles et leur intensité) n'est créé qu'avec le consentement
explicite de la personne (article 9.2.a), demandé par une fenêtre avant
sa création (`flutter_app/lib/widgets/health_consent_dialog.dart`, quatre
langues) : ce qui est gardé et où, avec ou sans compte, ni partage ni
publicité, le retrait en supprimant le tracker, et « si vous avez moins
de 15 ans, demandez à un parent ». « Annuler » laisse la fiche du modèle
telle quelle ; rien n'est créé. La date du consentement est gardée avec
le tracker (`pages.health_consent_at`) et le suit partout : synchronisation,
copie d'un téléphone, retour, réunion de comptes, reprise d'un achat. Le
retrait se fait en supprimant le tracker : ses données sont effacées
aussitôt de la base, 30 jours plus tard des sauvegardes. Un tracker Cycle
n'est compté nulle part (`sync_stats` ci-dessus, fiche 8), sauf le défaut
qui suit, que la politique nomme. Un `page.create`
de modèle Cycle sans consentement (une app plus ancienne, ou un chemin
oublié) reste accepté, mais il est compté à part pour se voir
(`tracker.cycle_without_consent`). Depuis le lot 3 du chantier 5
(2026-12-08), ses jours entrent aussi, sur le téléphone, dans les liens
avec les autres trackers de la personne (sur sa page Stats et sur les
leurs), même verrouillés, jamais nommés alors : rien n'en part vers le
serveur, et la politique le dit (« to compute the Stats pages (its own,
and its links with your other trackers) and the estimate »). La fenêtre de
consentement, qui parle de garder les données, ne change pas. La
proposition Premium du chantier 6 ne le lit jamais (ni sujet, ni dans un
lien, ni compté, ni ses jours) : sa fenêtre de consentement dit que ses
données ne servent jamais à la publicité.

**Analyse d'impact (courte, 2026-12-08).** Critères des lignes directrices
du CEPD (WP248) : données sensibles, oui ; personnes vulnérables, possible
(des mineurs) ; ni grande échelle, ni profilage, ni décision automatisée,
ni croisement de données au sens du CEPD (depuis le lot 3 du chantier 5,
les liens rapprochent sur le téléphone les trackers d'une même personne et
ne les montrent qu'à elle ; rien n'en part), ni technologie nouvelle. Deux
critères au plus :
pas d'analyse d'impact complète ni de consultation préalable de la CNIL ;
cette analyse en tient lieu, à revoir si l'app grandit beaucoup ou change
d'usage.

- *Données* : les jours coloriés d'un tracker Cycle, leur intensité, ses
  commentaires, son titre, la date du consentement.
- *Finalités* : les montrer à la personne sur ses appareils ; calculer sur
  son téléphone les pages Stats (la sienne, et ses liens avec ses autres
  trackers, depuis le lot 3 du chantier 5) et l'estimation des prochaines
  règles. Rien d'autre : ni statistique, ni publicité, ni partage.
- *Nécessité* : les garder sur le serveur est ce qui permet de les
  retrouver sur un autre appareil ou un nouveau téléphone ; un compte sans
  adresse les y garde aussi, et la fenêtre le dit.
- *Risques et mesures* :
  - une fuite du serveur : hébergement en France, connexions chiffrées,
    sauvegardes chiffrées avant de partir (fiches 10, 11), aucune donnée
    de santé dans les journaux (d'une erreur de la base, le journal ne
    garde que son code et les noms qu'elle concerne, fiche 10) ;
  - un téléphone dans d'autres mains : l'app ouvre la copie du téléphone
    sans code, comme toute app de suivi ; le verrouillage du téléphone
    protège ; ses sauvegardes (iCloud, Google) emportent la copie, sous la
    responsabilité d'Apple et de Google ; depuis le chantier 12, un tracker
    Cycle n'est sur l'écran d'accueil (ou sur l'écran verrouillé d'un
    iPhone, affichage du jour et mode En veille) que dans un widget où la
    personne l'a choisi, jamais par défaut ; le widget 5 ne colorie pas un
    iPhone verrouillé sans le déverrouiller ;
  - deux Android dans un même compte sans identité (la clé de
    restauration, fiche 2) : un téléphone restauré depuis la sauvegarde
    d'un autre voit et change les mêmes trackers tant que l'ancien sert ;
    de même un compte Google ou une sauvegarde partagés, restaurés sur le
    téléphone d'une autre personne. Remèdes : donner une identité au
    compte puis « Déconnecter mes autres appareils », ou supprimer le
    tracker ; repli sur le serveur : `RESTORE_KEYS_INVISIBLE=off` ;
  - la reprise d'un achat fait sans compte donne une copie des trackers à
    qui tient le même compte de store (fiche 4) : gardée telle quelle,
    Cycle compris, car c'est le chemin pour retrouver ses trackers quand
    la clé est perdue ; la politique le dit ;
  - une copie dans un autre compte (le compte d'origine d'un compte
    provisoire, une reprise d'achat) n'est pas atteinte par la
    suppression du tracker, et les sauvegardes le gardent 30 jours : la
    politique le dit (section 2).
- *Mineurs* : en France, avant 15 ans, le consentement se donne avec un
  parent (article 45 de la loi Informatique et Libertés) ; la fenêtre et
  la politique le disent ; l'app ne vérifie pas l'âge.
- *Sous-traitant* : l'avenant de traitement de Vultr, demandé le
  2026-12-08, est signé par OVERRIDE le 2026-12-10 (clauses contractuelles
  types, module 2) ; la contre-signature de Vultr est attendue.
  Les sauvegardes automatiques de Vultr, des copies du disque non chiffrées
  par nous et de durée non publiée, sont coupées le 2026-12-08 (fiche 11).
- *Conclusion* : avec ces mesures, le risque résiduel est acceptable.

**Risque résiduel accepté : le texte libre et les autres modèles.** Un
titre, un libellé ou un commentaire est un texte libre : rien n'empêche
d'y suivre des symptômes ou un traitement. Les modèles Humeur, Sommeil,
Émotions (Fatigue, Stress, Tristesse) et la couleur « Malade » de Sport
notent un état que la personne décrit elle-même ou la raison d'un jour :
l'app n'en déduit aucune condition et ne calcule rien sur la santé ; pas
de fenêtre de consentement pour eux (décidé le 2026-12-08). La
reconnaissance des trackers existants ne lit que les légendes que l'app
1.4.0 faisait : elle ne déduit jamais un Cycle d'un texte libre, et un
tracker à soi nommé « Règles » n'est pas un Cycle (ni fenêtre, ni date).

## Fiche 4 — Achats et abonnements

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/routes/purchase.ts`, `backend/src/lib/rcEvent.ts`, `backend/src/lib/premium.ts`, `backend/src/lib/purchases.ts`, `backend/src/lib/revenuecat.ts`, `backend/src/lib/retention.ts`, `flutter_app/lib/services/purchase_service.dart` |

**Finalités.** Donner Premium au compte qui l'a acheté ; mesurer les ventes
(essais commencés et convertis, résiliations et leurs raisons, revenu par
mois : `backend/scripts/prod-purchases.sql`).

**Bases légales.** Exécution du contrat pour la première ; intérêt légitime
(article 6.1.f) pour la mesure.

**Personnes concernées.** Les acheteurs.

| Donnée | Ce qui en est fait |
|---|---|
| `subscriptions` | L'état présent : store, produit, identifiant de la transaction d'origine et de la dernière, identifiant de l'achat chez RevenueCat, date de fin, actif ou non et depuis quand il ne l'est plus, achat propre ou reçu par le partage familial d'Apple, le compte sous lequel il a été fait et la session qui l'a signalé la première (chantier 9, lot 4 : « Reprendre mon Premium » n'est offert qu'à ce compte ; effacé quand ce compte est supprimé ou effacé), le compte qui le tenait juste avant et depuis quand celui d'aujourd'hui le tient (pour dire d'où vient un achat restauré, cas 34), et ce qui l'a changé en dernier (webhook, vérification, jonction). |
| `purchase_carriers` | Les comptes invisibles qui ont porté un achat (chantier 9, lot 4) : le compte, les identifiants de l'achat (transaction d'origine, identifiant RevenueCat), depuis quand. Sert à proposer à qui détient l'achat aujourd'hui d'en reprendre les trackers (cas 37 à 41), et à ne jamais effacer un compte invisible tant qu'un achat qu'il a porté est en cours. Part avec le compte, et quand il reçoit une identité ; survit à la ligne de l'achat (supprimée avec le compte qui le tenait en dernier) pour que la reprise reste possible quand l'achat revient. |
| `purchase_offers` | Les offres de reprendre des trackers par l'achat (chantier 9, lot 4, cas 37 à 41) : le compte qui détient ou a détenu l'achat, le compte invisible d'origine qui l'a porté, quand l'offre a été faite, refusée, et quand le compte d'origine a reçu une identité. Aucun contenu de tracker : la copie se fait au moment où la personne l'accepte. L'offre suit le compte qui l'a reçue (attaché ou absorbé) ; elle part avec lui, et avec le compte d'origine quand il est supprimé ou effacé. |
| `subscription_events` | Chaque événement que RevenueCat nous envoie, tel qu'il arrive : type, environnement (réel ou bac à sable), store, produit, période d'essai ou non, prix en dollars et dans la devise de l'achat, pays du store, raisons d'annulation et d'expiration, identifiant de transaction, dates. Du reste de l'événement, les champs qui disent de qui il s'agit sont retirés avant l'écriture (`app_user_id`, `original_app_user_id`, `aliases`, `transferred_from`, `transferred_to`, `subscriber_attributes` : `rcEvent.ts`). |
| Ce que nous n'avons jamais | Un moyen de paiement, un nom, une adresse de facturation : Apple et Google vendent et encaissent. |
| Ce que RevenueCat reçoit de l'app | L'identifiant du compte, une fois que le serveur a le compte (`PurchaseService.identify` : le SDK n'est jamais configuré en client anonyme, chantier 9, lot 4), et les reçus des stores. L'app ne lui donne ni adresse e-mail ni aucun autre attribut. |
| Ce que le serveur demande à RevenueCat | Par l'API v2 et sa clé secrète (`backend/src/lib/revenuecat.ts`) : les achats d'un compte, le client qui porte un achat (par ses identifiants de transaction), l'historique d'un abonnement, le déplacement des achats d'un client vers un autre (jonction de comptes, « Reprendre mon Premium »), l'effacement d'un client. Rien n'est gardé de ses réponses que les lignes de `subscriptions` et `purchase_carriers`. |

**Destinataires.** L'éditeur ; RevenueCat (sous-traitant) ; Apple et Google,
qui sont à l'origine de ces données.

**Durées.** Les lignes d'un compte vivent autant que lui et partent avec lui.
Un événement qui ne nomme aucun de nos comptes (compte supprimé depuis,
achat fait sous un identifiant anonyme, événement de test) est effacé
13 mois au plus après sa réception (la politique et la page de suppression le
disent, avec le fait qu'un abonnement continue de se renouveler après la
suppression du compte) : le mois en cours et les 12 précédents
(`retention.ts`, purge au démarrage puis toutes les heures).

**Effacement chez RevenueCat.** Depuis le chantier 9, lot 4, supprimer un
compte, ou l'effacement automatique d'un compte invisible (fiche 2), demande
à RevenueCat d'effacer le client correspondant, après la suppression
(meilleur effort : un refus ou une absence de réponse est écrit au journal,
sans identifiant). Un compte absorbé par un autre n'est pas effacé chez
RevenueCat : ses achats y passent au compte qui reste. Apple et Google
gardent leur historique selon leurs règles.

## Fiche 5 — E-mails de service

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/lib/email.ts` |

**Finalité.** Envoyer les e-mails du service, dans la langue de l'app
(celle de la demande, sinon celle choisie dans l'app, sinon l'anglais) :
le code à 6 chiffres qui connecte, crée un compte ou remplace un mot de
passe oublié (chantier 9, lot 2 ; fiche 1, `email_codes`) ; la
confirmation qu'un compte a été supprimé ; à l'ancienne adresse d'un
compte dont l'adresse change, l'avis du changement avec son lien
d'annulation (7 jours), ou l'avis que deux comptes ont été réunis (cas
77). Depuis le 2026-12-09, une fois, à la sortie de la release unique :
l'avis que la politique de confidentialité change, à chaque adresse d'un
compte sauf les relais d'Apple et les comptes de test, dans la langue du
compte, les quatre versions quand la personne n'en a jamais choisi
(`backend/src/scripts/policyNotice.ts`, lancé à la main sur le serveur ;
sa section « Modifications » le promet). Aucun e-mail publicitaire.

**Base légale.** Exécution du contrat (article 6.1.b) ; pour l'avis de la
politique, l'intérêt légitime (article 6.1.f) : prévenir d'un changement
important, comme la politique le promet.

**Données.** L'adresse du destinataire, l'objet et le corps du message.
L'objet de l'e-mail du code contient le code, valable 10 minutes ; l'avis
d'un changement d'adresse montre la nouvelle adresse masquée.

**Destinataires.** Resend, sous-traitant, aux États-Unis.

**Durées.** Nous ne gardons aucune copie. Resend garde le contenu et le
journal des e-mails envoyés 30 jours (ses offres Free, Pro et Scale, d'après
`resend.com/security/gdpr`) ; il n'offre pas d'effacer un e-mail avant.

## Fiche 6 — Contact et assistance

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/index.ts` (`POST /api/contact`), `backend/src/routes/legal.ts` (page `/contact`) |

**Finalité.** Répondre à qui nous écrit, par le formulaire du site ou
directement à l'adresse de contact.

**Base légale.** Intérêt légitime (article 6.1.f) à répondre aux messages
reçus.

**Données.** Le nom, l'adresse et le message que la personne saisit. Rien
n'est écrit dans la base : le formulaire envoie un e-mail par Resend à
l'adresse de contact, que Cloudflare fait suivre vers la boîte Outlook de
l'éditeur (ce dernier point est su par l'éditeur, il n'est pas dans le
code).

**Durées.** 3 ans au plus après le dernier message de l'échange (proposé
par Fable, accepté avec le plan le 2026-11-26). La boîte est un compte
Outlook personnel, qui n'offre aucune suppression automatique à 3 ans (son
« Balayage » ne sait que « plus de 10 jours ») et que le serveur n'atteint
pas : Charles s'en charge dans Outlook (2026-11-26 : « je vais me
débrouiller pour Outlook »).

**Mesures de sécurité.** 5 messages par quart d'heure et par adresse IP ; le
contenu saisi est neutralisé avant d'entrer dans l'e-mail.

## Fiche 7 — Événements produit

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/routes/events.ts`, `backend/src/lib/retention.ts`, `backend/scripts/prod-events.sql`, `flutter_app/lib/services/events_service.dart`, `flutter_app/lib/services/widget_publisher.dart` |

**Finalité.** Savoir combien de comptes butent sur chaque limite de la
version gratuite, et sur quelle plateforme, et ce qu'ils font ensuite dans
l'écran Premium (formule choisie, achat lancé, son issue), pour régler ces
limites et le paywall.

**Base légale.** Intérêt légitime (article 6.1.f), décidé le 2026-11-23
(`docs/PRICING.md`). Rien n'est lu sur l'appareil : l'événement part de la
session du compte, comme n'importe quelle action de l'app.

**Personnes concernées.** Les utilisateurs de l'app.

| Donnée | Ce qui en est fait |
|---|---|
| `events` | Un nom, le compte, la plateforme (`ios`, `android`, `web`), la version de l'app, la date. Un nom est une suite de mots en minuscules, 64 caractères au plus : aucun contenu, aucune valeur libre. Depuis le chantier 12, lot 2, pour `widget.colored` seulement, le jour (`day`) que l'événement compte : un jour du calendrier du téléphone colorié depuis un widget, envoyé à l'ouverture suivante ; le serveur ne le garde que s'il est une vraie date des 31 derniers jours (`backend/src/lib/eventDay.ts`), jamais la couleur ni le tracker. |
| Noms d'aujourd'hui | Les murs Premium (`<mur>` : `tracker_limit`, `locked_tracker`, `themes`, `cursor`, `export`, `stats`, `global_stats`, `no_ads` (versions 1.4.0 et antérieures seulement : plus de publicité depuis la 2.0.0), `list_upgrade`, `settings_upgrade` ; depuis le chantier 6, un mur par raison de la pop-up Premium : `upsell_trackers`, `upsell_stats_ready`, `upsell_link_found`, `upsell_year_end`) : `paywall.<mur>`, l'écran Premium s'est affiché (depuis le chantier 2, un seul écran par mur) ; `paywall.<mur>.pick.<formule>`, une autre formule choisie (`monthly`, `yearly`, `lifetime`) ; `purchase.<mur>.<formule>.start`, l'achat lancé, puis `.done`, `.cancel`, `.pending`, `.owned` (déjà acheté) ou `.error`. Après un achat ou une restauration (chantier 9, lot 4) : `purchase.with_account`, `purchase.without_account`, `purchase.already_owned`, `restore.found`, `restore.none`, `restore.failed`, `restore.already_here`, `restore.arrival`, `restore.from_account`, `restore.take_back`, `restore.unchecked`, `premium.moved`, `premium.ended`, `premium.purchase_taken`, `premium.taken_back`, `after_purchase.shown`, `after_purchase.accepted`, `after_purchase.later`, `offer.shown`, `offer.accepted`, `offer.declined`. L'invitation à créer un compte : `invitation.shown`, `invitation.accepted`, `invitation.later`, `invitation.closed`. Depuis le chantier 6, la pop-up Premium occasionnelle : `upsell.<raison>.shown`, `upsell.<raison>.tapped` (son bouton, qui ouvre l'écran Premium de son mur), `upsell.<raison>.dismissed` (« Plus tard », le fond ou le retour) ; `<raison>` est `trackers`, `stats_ready`, `link_found` ou `year_end_<année>`. Aucun ne nomme un tracker ni une carte. Un début d'essai ne se distingue pas ici d'un achat payé : il se lit dans `subscription_events` (fiche 4). Depuis le chantier 5 (lot 1) : `tracker_created.custom.<daily|occasional>`, un tracker perso créé et son remplissage ; `tracker.order_answered.<scale|kinds>`, l'ordre des couleurs d'un tracker réglé pour la première fois. Depuis le chantier 5 (lot 2), la page Stats : `stats.opened.<free|premium>`, la page ouverte, selon que le compte est Premium ou non (`paywall.stats` ne part plus qu'au bouton « Voir toutes mes stats ») ; `stats.form_answered`, la question « Comment coloriez-vous … ? » répondue pour un tracker jamais demandé (l'ordre de ses couleurs, répondu ensuite sur la même carte, envoie `tracker.order_answered.<scale|kinds>`) ; `stats.safety_net.<daily|occasional>`, la réponse au filet de sécurité (« Pas encore noté » ou « Rien ce jour-là »). Depuis la 2.0.0, « Mes stats » (le sommaire de la liste, à la place des stats globales) : `stats_summary.opened.<free|premium>`, le sommaire ouvert, selon que le compte est Premium ou non (`paywall.global_stats` ne part plus qu'à son bouton « Voir toutes mes stats »). Aucun ne nomme un tracker ni ne dit sa réponse au-delà de ces mots. Aucun événement ne nomme un modèle (voir `sync_stats`, fiche 3). Depuis le chantier 4 : `app.open` (l'ouverture de l'app, au plus une fois par jour et par appareil), `reminder.prompt_shown`, `reminder.prompt_yes`, `reminder.prompt_later` (la proposition des rappels), `reminder.permission_granted`, `reminder.permission_denied`, `reminder.permission_revoked` (la réponse du téléphone), `reminder.tap.<morning|evening>`, `reminder.open_2h`, `reminder.silence_return`, `reminder.final_open_48h` (ce que les rappels font revenir), `reminder.disabled`. Aucun ne nomme un tracker. Depuis le chantier 8 : `tip.shown.<id>`, `tip.done.<id>`, `tip.dismissed.<id>` (une astuce montrée, réussie, rangée par « Compris »), suivis de `.notebook` quand le carnet l'a montrée ; `<id>` est le nom de l'astuce (`legend` depuis le 2026-12-10, `other_day`, `today_button`, `brush`, `comment`, `open_month`, `page_swipe`, `sidebar_swipe`, `tracker_settings`, `second_tracker`, `date_swipe`, `reorder`, `rename`, `back_edge` ; les trois du zoom depuis son lot 2). Aucun ne nomme un tracker. Depuis le chantier 12 : `widget.installed.<sorte>`, les sortes de widgets posées (au plus une fois par jour et par appareil ; iOS ne dit pas combien de chaque), et `widget.opened.<sorte>`, l'app ouverte par un widget ; `<sorte>` est `today`, `trackers`, `month`, `year`, `lock` ou, depuis le lot 2, `color` (« Colorier sans ouvrir ») ; depuis le lot 2, `widget.colored`, un par jour colorié depuis un widget, avec ce jour (`day`), pour compter comme un retour un jour où l'app n'a pas été ouverte. Aucun ne nomme un tracker ni une couleur. |

**Destinataires.** L'éditeur, seul. Jamais partagés.

**Durées.** 13 mois au plus : le mois en cours et les 12 précédents
(`retention.ts`, purge au démarrage puis toutes les heures). Les événements d'un
compte partent avec lui.

**Droit d'opposition.** La politique de confidentialité dit de nous écrire.
À la demande, Charles lance sur la base, avec l'adresse du compte :

```sql
UPDATE users SET events_opt_out = true WHERE lower(email) = lower('<adresse>');
DELETE FROM events WHERE user_id IN (SELECT id FROM users WHERE lower(email) = lower('<adresse>'));
```

Un compte sans adresse se trouve par son identifiant, que porte un message
écrit depuis l'app (Réglages, « Idée, bug ou question ? » : la ligne
`user: <identifiant>`) ; sinon, demander à la personne d'écrire depuis
l'app :

```sql
UPDATE users SET events_opt_out = true WHERE id = '<identifiant>';
DELETE FROM events WHERE user_id = '<identifiant>';
```

Le serveur n'écrit alors plus aucun événement pour ce compte, et répond à
l'app comme d'habitude.

**Mesures de sécurité.** 120 événements par quart d'heure et par adresse IP.

## Fiche 8 — Statistiques d'usage internes

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/scripts/prod-stats.sql`, `prod-activation.sql`, `prod-trackers.sql`, `prod-events.sql`, `prod-purchases.sql`, `backend/src/lib/prodScripts.test.ts` |

**Finalité.** Décider du produit : combien de comptes, combien s'en servent
encore, combien de trackers ils créent, où ils s'arrêtent.

**Base légale.** Intérêt légitime (article 6.1.f).

**Ce qui est fait.** L'éditeur lance ces scripts à la main, par SSH, sur la
base de production. Ils ne font que lire : chacun se déclare en lecture
seule à la base, et un test refuse un script qui écrirait. Les résultats
s'affichent dans son terminal ; des chiffres en sont recopiés dans les
documents du projet, jamais une ligne qui décrit une personne.

**Données lues.** Des totaux et des répartitions sur l'ensemble des comptes
(`users`, `pages`, `cells`, `subscriptions`, `events`,
`subscription_events`). Deux exceptions à connaître :

- `prod-trackers.sql` affiche les titres portés par au moins deux trackers.
  Un titre est un texte libre : un titre rare donné deux fois par la même
  personne s'afficherait.
- `prod-trackers.sql` compte aussi, depuis le chantier 5, les trackers par
  modèle et par remplissage (`pages.template`, `pages.cadence`) : des totaux.
- Depuis le 2026-12-08, aucun script ne lit un tracker Cycle, ni ses jours,
  ni son titre (`p.template IS DISTINCT FROM 'cycle'` dans
  `prod-trackers.sql`, `prod-activation.sql` et `prod-stats.sql`) : ce sont
  des données de santé, gardées pour la personne seule (fiche 3). Un test
  le vérifie pour chaque requête qui lit les trackers ou leurs jours.
- `prod-stats.sql` affiche les adresses des comptes écartés des chiffres :
  les comptes de test et les comptes `vip`.

**Destinataires.** L'éditeur, seul.

## Fiche 9 — Publicité des versions 1.4.0 et antérieures

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | aucun dans l'app depuis la 2.0.0 ; `backend/src/index.ts` (`/app-ads.txt`, gardé pour les versions 1.4.0 et antérieures) ; `flutter_app/test/no_ads_test.dart` |
| Mise à jour | 2026-12-10 (plus de publicité) |

**Depuis le 2026-12-10 : plus de publicité.** Décidé par Charles : les
bannières ne rapportaient presque rien et donnaient une raison de partir
dans les premiers jours, alors que le but est de garder les gens ; la
version gratuite garde ses limites, pas de bannière. L'app 2.0.0 n'a plus
le SDK Google Mobile Ads ni le SDK de consentement de Google, plus
d'identifiant AdMob (`Info.plist`, manifeste Android), plus de
« Choix publicitaires » ni de « Sans publicité » au paywall, et le
manifeste Android retire la permission `AD_ID` quoi qu'une bibliothèque y
ajoute ; `test/no_ads_test.dart` les tient dehors. Elle ne fait aucune
demande publicitaire à Google, pour personne. Restent les versions 1.4.0
et antérieures encore installées : le SDK de Google y démarre à l'ouverture
de l'app, quel que soit le compte (aucun délai de mesure avant la 2.0.0), et
elles affichent des bannières AdMob aux comptes gratuits, sans demander de
consentement, jusqu'à leur mise à jour (politique, sections 3 et 8 ; écart
ouvert, fin du registre). Le compte AdMob reste
ouvert pour elles, et `/app-ads.txt` avec lui. Tout ce qui suit décrit le
chantier 11, retiré avant d'avoir été publié : gardé pour l'historique.

**Finalité (jusqu'à la 1.4.0).** Financer la version gratuite : une bannière Google AdMob pour
les comptes qui ne sont pas Premium, sur iPhone, iPad et Android.

**Ce qui était prévu** (chantier 11, 2026-12-07 ; retiré le 2026-12-10, jamais publié). Avant la première bannière
d'un compte gratuit, l'app demande à Google si un choix est requis sur ce
téléphone (le SDK UMP de Google, dans le paquet `google_mobile_ads`) et,
s'il l'est — Espace économique européen, Royaume-Uni, Suisse : Google en
décide —, montre son formulaire ; le SDK des annonces ne démarre
qu'ensuite, et seulement si Google le permet. Jamais sur l'écran d'accueil
ni à la création du premier tracker, jamais par-dessus une autre fenêtre de
l'app. Le choix est gardé sur le téléphone par le SDK de Google (les clés
`IABTCF_…` du cadre TCF), pas sur notre serveur ; Google le redemande quand
il le faut. Les réglages offrent « Choix publicitaires » là où Google
demande un moyen de revenir sur son choix. Un compte Premium : ni demande à
Google, ni formulaire, ni SDK des annonces (le statut doit être connu
d'abord). La mesure d'app de Google attend le consentement
(`DELAY_APP_MEASUREMENT_INIT`, `GADDelayAppMeasurementInit`). Sur iOS,
l'app n'affiche pas l'écran de suivi d'Apple (ATT) : l'identifiant
publicitaire n'y est pas lisible. La bannière elle-même reste une demande
sans réglage (`AdRequest()`) : le SDK applique le choix de lui-même.

**Base légale prévue** (chantier 11). Le consentement (article 6.1.a ; pour la lecture et
l'écriture sur l'appareil, article 82 de la loi Informatique et Libertés et
recommandation de la CNIL sur les applications mobiles), recueilli par le
formulaire certifié de Google (TCF) là où il est requis — Google exige
depuis 2024 un formulaire certifié pour servir autre chose que des annonces
limitées dans l'Espace économique européen, au Royaume-Uni et en Suisse.
Le même formulaire affiche les finalités pour lesquelles les partenaires
publicitaires invoquent leur intérêt légitime (article 6.1.f, options du
TCF actives par défaut, réglages AdMob ci-dessous), que la personne peut
refuser une à une ; ces partenaires en sont responsables. Hors de ces
pays, Google décide seul de ce qu'il collecte et en est responsable.
Politique de confidentialité : sections 3 et 8.

**Écart.** Réduit par l'app 2.0.0, qui n'a plus de publicité (2026-12-10) ; ouvert tant que des versions 1.4.0 et antérieures sont installées (fin du registre). Le chantier 11 devait le fermer autrement. Jusque-là, l'app ne
demandait aucun consentement. Le « message de
remplacement » que Google propose aux apps sans SDK UMP (réglage
« Autoriser Google à maximiser la couverture des messages », coché, et
interrupteur « Solution de remplacement (consentement) » par app, laissé
désactivé) ne peut rien y changer : Google l'affiche dans une annonce
interstitielle ou d'ouverture d'app, et l'app n'a que des bannières
(`support.google.com/admob/answer/14237900`, lu le 2026-11-26). Décidé par Charles le 2026-11-26 : un chantier « consentement
publicitaire » (chantier 11) entre dans la release unique (le formulaire
de Google, déjà dans le paquet `google_mobile_ads`, affiché avant la
première bannière là où il est requis). Fait : la fiche ci-dessus et la
section 8 de la politique de confidentialité (quatre langues).

**Réglages AdMob** (« Confidentialité et messagerie » → « Réglementations
européennes », 2026-11-26) : les 199 partenaires publicitaires courants
inclus d'office, Google compris ; la couverture des messages maximisée
(message de remplacement) ; les options d'intérêt légitime du TCF
affichées, actives par défaut, que la personne peut refuser une à une ;
ni mode Consentement, ni fonctionnalité spéciale 2 (analyse des
caractéristiques de l'appareil pour l'identifier), ni synchronisation du
consentement entre applications, ni finalité propre à l'éditeur. Deux
cases recommandées par Fable le même jour, cochées par Charles (confirmé
le 2026-12-08) : « Ajouter automatiquement des sources d'annonces en tant que
partenaires publicitaires » et « Vérifier le consentement des créations de
partenaires publicitaires pour les partenaires d'enchères en temps réel ».

**Message de consentement**, publié par Charles le 2026-11-26 :
« Dian Dian – GDPR consent », pour les deux apps (Android `app.mydiandian`,
iOS 6761432329), en anglais (langue par défaut), français et chinois
simplifié, pour les pays soumis au RGPD (EEE, Royaume-Uni, Suisse), avec
trois boutons dès le premier écran (refuser, accepter, gérer les options),
le texte de Google sans retouche, et l'adresse de la politique de
confidentialité. Il ne s'affiche qu'à travers le SDK UMP, qu'aucune version
publiée de l'app n'intègre (chantier 11 retiré le 2026-12-10) : il ne
s'affiche nulle part. Le dépublier dans AdMob est facultatif.

## Fiche 10 — Sécurité et journaux

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `backend/src/index.ts`, `backend/src/routes/auth.ts:97`, `backend/src/middleware/auth.ts:27`, `ops/Caddyfile` |

**Finalité.** Limiter les abus (essais de mots de passe, envois en masse) et
pouvoir constater une attaque.

**Base légale.** Intérêt légitime (article 6.1.f) à protéger le service et
les comptes.

| Donnée | Ce qui en est fait |
|---|---|
| Adresse IP, limitation des abus | Comptée en mémoire pendant 15 minutes, par route sensible. Jamais écrite. |
| Adresse IP, connexions refusées | Une connexion refusée ou un jeton de session refusé écrit une ligne avec l'adresse IP, sans adresse e-mail, dans la sortie du backend, qui va au journal du système (voir « Durées »). |
| Erreurs du serveur | Une ligne par erreur. Aucune ne nomme un compte volontairement. Depuis le 2026-12-08 (relecture des points ouverts), aucune ne cite ce qu'une requête écrivait : d'une erreur de la base, le journal ne garde que son code (SQLSTATE), la table, la colonne, la contrainte et l'endroit du code (`loggableError`, `backend/src/lib/pgError.ts`) ; avant, la requête entière et ses valeurs — les jours d'un tracker compris — pouvaient y être écrites. Un test refuse une ligne de journal qui écrirait une erreur autrement. |
| Serveur web (Caddy) | Pas de journal d'accès. Son journal de fonctionnement (certificats, erreurs) ne suit pas les requêtes. |
| Base PostgreSQL | Ni les requêtes ni les connexions ne sont journalisées (`log_statement = none`). |
| Système du serveur | Le journal du système garde les tentatives de connexion SSH et les bannissements, avec leurs adresses IP. |
| Journal de requêtes du backend | En développement seulement, jamais en production. |

**Durées.** 6 mois au plus, comme la CNIL le recommande pour des journaux
(entre 6 mois et 1 an). Les trois conteneurs écrivent dans le journal du
système (`logging: driver: journald`, `ops/docker-compose.prod.yml`), qui
efface une entrée au plus tard 179 jours après (`ops/journald/dian-dian.conf` :
`MaxRetentionSec=178d`, un fichier par jour), réglage que `deploy-prod.sh`
installe sur le serveur. Un test (`backend/src/lib/retentionConfig.test.ts`)
tient ces réglages et la durée annoncée ensemble. En service avec le
déploiement de la release unique ; jusque-là, les journaux n'ont pas de
durée maximale (relevés ci-dessous).

## Fiche 11 — Sauvegardes

| | |
|---|---|
| Créée le | 2026-11-26 |
| Code | `ops/pgbackrest/`, `ops/scripts/backup.sh`, `ops/docker-compose.prod-backup.yml` |

**Finalité.** Pouvoir restaurer la base, à la minute près, après une panne
ou une erreur.

**Base légale.** Intérêt légitime (article 6.1.f) ; c'est aussi l'obligation
de sécurité de l'article 32.

**Données.** Toute la base, donc toutes les tables des autres fiches.

**Ce qui est fait.** pgBackRest envoie vers Cloudflare R2 (juridiction Union
européenne) une sauvegarde complète chaque nuit, une différentielle chaque
heure et les journaux de transactions en continu. Tout est chiffré en
AES-256 avant de quitter le serveur ; la clé est sur le serveur et dans le
gestionnaire de mots de passe de l'éditeur, Cloudflare ne l'a pas. Une
restauration a été essayée avec succès le 2026-08-03.

**Durées.** 30 sauvegardes complètes sont gardées, soit **30 jours**
(`repo1-retention-full=30`, `ops/pgbackrest/pgbackrest.conf`) : une donnée
supprimée de la base n'est plus dans aucune sauvegarde 30 jours plus tard,
et un problème découvert tard (un bug qui abîme des trackers, signalé deux
semaines après) peut encore être réparé. C'est la réponse à « et vos
sauvegardes ? » après une suppression de compte. Décidé par Charles le
2026-11-26 (7 jours avant) ; en service avec le déploiement de la release
unique, qui reconstruit le conteneur de la base.

**Anciennes sauvegardes, supprimées le 2026-11-26.** Dix fichiers de
l'ancien système (une copie de la base chiffrée chaque nuit et laissée sur
le serveur, `pg-2026-07-25.sql.age` à `pg-2026-08-03.sql.age`) étaient
restés dans `/srv/dian-dian/backups/` après le passage à pgBackRest le
2026-08-03. Ils contenaient la base de cette époque, comptes supprimés
depuis compris. Supprimés avec leur dossier, et la clé qui les ouvrait
effacée du poste de l'éditeur, avec l'accord de Charles.

**Copies de Vultr (relevé le 2026-12-08).** Les sauvegardes automatiques
de Vultr étaient activées pour ce serveur : une image de son système de
fichiers, base et secrets compris, que nous ne chiffrions pas et dont Vultr
ne publie ni la durée ni le lieu. Coupées par Charles le 2026-12-08 et les
images déjà faites supprimées : pgBackRest suffit à restaurer la base, et le
reste du serveur se reconstruit depuis le dépôt (`deploy-prod.sh`). Aucun
instantané (snapshot) : ils ne se font qu'à la main, la liste est vide. Les
deux fichiers de secrets qu'il faut pour rebâtir et restaurer
(`/srv/dian-dian/.env`, `/srv/dian-dian/.env.pgbackrest`) sont copiés dans le
gestionnaire de mots de passe de l'éditeur depuis le 2026-12-08 ; la copie
passée par son poste pour cela est effacée.

---

## Déclarations aux stores (2026-12-08)

Remplies par Charles le 2026-12-08, sur les conseils de Fable (sources : les
pages de Google sur le SDK Google Mobile Ads pour Play et pour Apple, et
celles de RevenueCat, lues le même jour). Elles doivent dire la même chose
que la politique : à revoir à chaque nouvelle donnée, nouveau SDK ou nouvelle
finalité.

**Google Play — Applis de santé.** Suivi des règles, Gestion du sommeil,
Activité et remise en forme. Rien sous « Médecine », ni Nutrition, ni
Gestion du stress.

**Google Play — Sécurité des données.** Données chiffrées en transit ;
suppression du compte et de données à part : `/delete-account`.

| Type | Collectées / partagées | Requise | Finalités | D'où |
|---|---|---|---|---|
| Adresse e-mail, ID utilisateur | déjà déclarés avant (inchangés) | | | le compte |
| Infos sur la santé, Infos sur l'activité physique | collectées | facultatives | fonctionnement de l'appli, analyse | trackers (fiches 3, 8) |
| Autre contenu généré par l'utilisateur | déjà déclaré (inchangé) | | | trackers |
| Historique des achats | collecté (RevenueCat est notre prestataire) | requise | fonctionnement de l'appli, analyse | fiche 4 |
| Position approximative | collectée et partagée | requise | publicité, analyse, prévention des fraudes | AdMob (adresse IP), fiche 9 |
| Interactions avec l'appli | collectées et partagées | requise | analyse, publicité, prévention des fraudes | fiche 7 ; AdMob |
| Journaux de plantage, Diagnostics | collectés et partagés | requise | analyse, publicité, prévention des fraudes | AdMob |
| Identifiants de l'appareil ou autres | collectés et partagés | requise | publicité, analyse, prévention des fraudes | AdMob (identifiant publicitaire, app set ID) |

Aucune donnée n'est déclarée « traitée de manière éphémère ». Méthodes de
création de compte : « Nom d'utilisateur et mot de passe » et « OAuth » ; à
la publication de la release, « Nom d'utilisateur, mot de passe et autres
méthodes d'authentification » (le code par e-mail), et OAuth (FABLE).

**App Store — Confidentialité de l'app.** La fiche publiée déclarait en fait
« Identifiant de l'appareil » « utilisé à des fins de suivi », pour les
publicités tierces (AdMob ; relevé sur la fiche le 2026-12-10), alors que
l'app n'affiche pas l'écran ATT ; cette ligne part avec la 2.0.0, et avec
elle tout suivi.

| Type | Liée à l'utilisateur | Finalités |
|---|---|---|
| Adresse e-mail, Identifiant de l'utilisateur, Autres données | déjà déclarés avant (inchangés) | fonctionnalité de l'app |
| Identifiant de l'appareil | non | publicités tierces, suivi (AdMob seul : l'app n'envoie aucun identifiant d'appareil, et RevenueCat n'en lit que si l'app appelle `collectDeviceIdentifiers`, ce qu'elle ne fait pas) |
| Santé, Activité physique | oui | fonctionnalité de l'app, analyses |
| Achats | oui | fonctionnalité de l'app, analyses |
| Interaction avec le produit | oui | analyses, publicités tierces |
| Données publicitaires, Emplacement approximatif, Données de performance, Autres données de diagnostic | oui | publicités tierces, analyses |
| Données sur les pannes | non (Google : « non-user related crash logs ») | publicités tierces, analyses |

**App Store — Classification d'âge.** 9+ : « Sujets de santé ou de
bien-être » Oui (Apple cite le suivi des calories), « Informations médicales
ou de traitement » Aucun, publicité Oui, contenu des utilisateurs,
réseaux sociaux, messagerie, rencontres : Non. Catégories Productivité et
Style de vie : aucune déclaration de dispositif médical demandée.

**À la soumission de la 2.0.0 (2026-12-10) : plus de publicité.** À changer
par Charles au moment de soumettre (pas avant : la 1.4.0 en ligne affiche
encore des bannières ; les deux fiches décrivent la version publiée).

- Google Play, « Contenu de l'application » → « Annonces » : l'appli ne
  contient pas d'annonces ; « Identifiant publicitaire » : non utilisé (le
  manifeste retire `AD_ID`).
  *État au 2026-12-22 :* « Identifiant publicitaire » sur Non depuis le
  14 décembre. « Annonces » était restée sur Oui (dernière modification le
  24 juillet) et la fiche publique affichait encore « Contient des
  annonces » sous la 2.0.1 ; passée sur Non et envoyée en examen ce jour, à
  la demande de Charles (versions actives ce jour : 1026 en production, 944
  en tests internes, toutes deux sans publicité).
- Google Play, « Sécurité des données » : retirer « Position
  approximative », « Journaux de plantage, Diagnostics » et « Identifiants de
  l'appareil ou autres » (AdMob seul) ; « Interactions avec l'appli » :
  collectées, non partagées, finalité analyse seulement (fiche 7).
  *État au 2026-12-22 :* fait ce jour dans la Play Console, à la demande de
  Charles, et envoyé en examen avec « Annonces » (l'examen en cours a été
  relancé pour contenir les deux). Les quatre types d'AdMob sont retirés ;
  « Interactions avec l'appli » : collectées, non partagées, analyse seule
  (« Publicité ou marketing » et « Prévention des fraudes » décochées) ;
  l'aperçu de la console annonce « Aucune donnée partagée avec des tiers ».
  Méthodes de création de compte : « Nom d'utilisateur, mot de passe et
  autres méthodes d'authentification » et OAuth. Adresse de suppression du
  compte et des données : `https://diandiantracker.com/delete-account` (avant :
  le même chemin à `diandian.overridedev.com`, qui répond toujours). Jusqu'à
  la fin de l'examen, la fiche publique garde l'ancienne déclaration
  (« Location, App activity and 2 others » partagées avec des tiers).
- App Store, « Confidentialité de l'app » : retirer « Données
  publicitaires, Emplacement approximatif, Données de performance, Autres
  données de diagnostic », « Données sur les pannes » et « Identifiant de
  l'appareil » (AdMob seul ; plus aucune donnée utilisée pour le suivi) ;
  « Interaction avec le produit » : analyses seulement, plus « publicités
  tierces ».
- App Store, « Classification d'âge » : publicité Non.
  *État au 2026-12-22 :* pas fait, et pas faisable ce jour. Dans App Store
  Connect (Informations sur l'app → Classifications par âge), le
  questionnaire ne s'ouvre qu'en lecture (« Afficher », réponses grisées)
  tant que la seule version est « Prête pour la distribution » ; « Publicité »
  y est sur Oui, et la fiche publique dit « Contient : Publicité ». À passer
  sur Non à la prochaine version de l'appli, avant de la soumettre.

Côté Google Play, constaté le 2026-12-12 : Play refuse « Identifiant
publicitaire : non » tant qu'une version encore active l'utilise (la 1.4.0
en production, ou une ancienne version sur une piste de test). Le 944 est
donc soumis avec « Oui », ce qui reste exact tant que ces versions sont
actives, et la « Sécurité des données » garde ses lignes AdMob jusque-là.
Une fois le 944 déployé à 100 % et aucune piste de test sur une ancienne
version : « Identifiant publicitaire » passe à « Non », et la « Sécurité
des données » est nettoyée comme ci-dessus.

## Relevés du serveur (2026-11-26, 16:42 UTC)

Lus sur le serveur de production, sans rien y changer.

| Commande | Résultat |
|---|---|
| `docker inspect -f '{{.HostConfig.LogConfig}}'` sur les trois conteneurs ; `/etc/docker/daemon.json` | pilote `json-file` sans option, pas de `daemon.json` : aucune rotation. Journal du backend : 4 Ko, première ligne du 2026-11-23, jour du dernier déploiement |
| `journalctl --disk-usage` ; `/etc/systemd/journald.conf` | 2,2 Go, première entrée du 2026-05-14 ; réglages par défaut, aucune durée maximale |
| `pgbackrest --stanza=dian-dian info` | état `ok` ; 7 sauvegardes complètes, du 20 au 26 novembre ; 29 différentielles |
| `ls /srv/dian-dian/backups/` | 10 fichiers `pg-2026-07-25.sql.age` à `pg-2026-08-03.sql.age` ; supprimés le même jour (fiche 11) |
| `pg_settings` | `log_statement = none`, `log_min_duration_statement = -1`, `log_connections = off` |
| `ops/Caddyfile` sur le serveur | aucune directive `log` |

## Écarts connus et décisions attendues

| Écart | Fiche | Ce qui le règle | Qui |
|---|---|---|---|
| Les versions 1.4.0 et antérieures, encore installées, démarrent le SDK de Google à l'ouverture et affichent de la publicité sans demander de consentement | 9 | l'app 2.0.0 n'a plus de publicité (Charles, 2026-12-10 ; le consentement du chantier 11, retiré avant publication, ne sert plus). À la sortie de la 2.0.0 : archiver les blocs d'annonces dans AdMob (plus aucune annonce servie ; le SDK de ces versions démarre encore à l'ouverture) ; fermé quand ces versions auront disparu | Charles, à la sortie de la 2.0.0 |
| Les journaux n'ont pas de durée maximale tant que la release n'est pas déployée | 10 | le déploiement de la release unique (6 mois au plus ensuite) | Charles, en déployant |
| L'avenant de traitement de Vultr attend sa contre-signature | « Sous-traitants », 3 | **signé par OVERRIDE le 2026-12-10** (clauses contractuelles types, module 2) ; Vultr contre-signe : garder sa copie contre-signée avec les papiers de la société, hors du dépôt public | Charles |
| Ce que Cloudflare garde d'un e-mail qu'il achemine n'était pas établi | « Sous-traitants » | **fermé le 2026-12-08** : sa documentation dit un acheminement en temps réel, sans file d'attente, et un journal de l'acheminement ; aucun corps de message gardé n'y est décrit | — |
| Boîte de contact chez Microsoft | « Sous-traitants » | la relever dans le tableau de bord (les sauvegardes de Vultr : **fermé le 2026-12-08**, coupées, fiche 11) | Charles |
| Les messages de contact ne s'effacent pas tout seuls au bout de 3 ans (Outlook personnel ne le permet pas) | 6 | Charles s'en charge dans Outlook | Charles |
| Des données de santé peuvent être notées dans un contenu libre, et l'app propose depuis le chantier 5 un modèle Cycle, gardé par compte avec le tracker | 3 | **Cycle : fermé le 2026-12-08** (consentement explicite avant la création, sa date gardée, analyse d'impact courte) ; le texte libre et les modèles Humeur, Sommeil, Émotions et « Malade » : risque résiduel accepté (fiche 3) | — |
| L'inscription disait si une adresse avait déjà un compte | 2 | **fermé par le chantier 9** : l'inscription passe par un code envoyé à l'adresse, `/email/code` répond de même qu'un compte existe ou non, et `/register` est fermé (403) | — |

## Violations de données

Aucune violation connue au 2026-11-26.

Si une fuite ou une perte de données est découverte : noter l'heure de la
découverte (les 72 heures partent de là), changer les secrets exposés,
établir ce qui a fui et pour qui, puis notifier la CNIL sous 72 heures s'il y
a un risque pour les personnes
(`cnil.fr/fr/notifier-une-violation-de-donnees-personnelles`), et les
personnes elles-mêmes si le risque est élevé. Chaque incident est inscrit
ici avec sa date, son périmètre et ce qui a été décidé, même quand il n'est
pas notifié, avec la raison.

| Date | Ce qui s'est passé | Données et personnes touchées | Notifié ? | Suites |
|---|---|---|---|---|
| — | — | — | — | — |
