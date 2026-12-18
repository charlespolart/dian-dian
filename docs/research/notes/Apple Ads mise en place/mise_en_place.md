# Apple Ads : mise en place d'une première petite campagne (notes de recherche)

Recherche faite le 18 décembre 2026. Les pages d'aide d'Apple (ads.apple.com/app-store/help) n'affichent aucune date d'article, seulement « Copyright © 2026 ». Pour elles, la date indiquée est donc celle de la consultation (18/12/2026). Les autres sources sont datées quand la page l'est.

**Étiquettes**

| Étiquette | Sens |
|---|---|
| [DOC] | Documentation, conditions ou pages officielles d'Apple (ads.apple.com, developer.apple.com, apple.com/legal) |
| [FOURNISSEUR] | Éditeur d'outil ou agence qui vend un produit autour d'Apple Ads (AppTweak, Adapty, MobileAction, OpenASO, Minimalist Screens…) |
| [ANECDOTE] | Récit d'un développeur ou d'une développeuse, sur un blog ou un forum |
| **Proposition** | Ma synthèse pour ce cas précis : ce n'est pas un fait sourcé |

Les libellés d'interface sont donnés en anglais (`entre accents graves`), puis en français quand la version française de l'aide d'Apple les donne. Les libellés français viennent de l'aide (ads.apple.com/fr/…), pas de captures de l'interface. L'interface réelle peut différer légèrement.

---

## 0. Ce qui change par rapport aux recherches précédentes

- **Facturation au tap en Advanced, à l'installation en Basic, plafond de Basic : confirmé.** Le plafond de Basic est « Up to $10,000 (U.S.) per app, per month ». Basic existe toujours en décembre 2026, avec sa connexion propre. — [DOC] [Compare Apple Ads solutions](https://ads.apple.com/app-store/help/apple-ads-basic/0001-compare-apple-ads-solutions)
- **Pas de minimum publié : confirmé.** La seule contrainte chiffrée trouvée : « your new bid amount must be less than your daily budget ». — [DOC] [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids)
- **Crédit de 100 USD : toujours affiché le 18/12/2026**, y compris sur le site français (« crédit de 100 USD »). Les conditions sont au §1.9. — [DOC] [ads.apple.com/app-store](https://ads.apple.com/app-store), [ads.apple.com/fr/app-store](https://ads.apple.com/fr/app-store)
- **Coûts par installation 2025 (US 4,06 $, UK 2,60 $, Canada 2,24 $, Australie 2,19 $) : confirmés comme médianes AppTweak**, données 2025, page publiée le 19/08/2026. Ce sont des coûts par installation (CPI) toutes catégories confondues, pas des coûts par tap (CPT). Les CPT médians sont au §3.3. — [FOURNISSEUR] [AppTweak, Apple Ads benchmarks 2026](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)
- **« Jusqu'à deux annonces par recherche depuis mars 2026 » : à nuancer.**
  - Apple confirme des annonces supplémentaires « further down in search results » depuis le 3 mars 2026.
  - Apple ne donne pas leur nombre. Le chiffre « up to two » vient d'AppTweak (fournisseur). Voir §2.12.
- **Nouveautés de 2026 à connaître** — [DOC] [News and Updates](https://ads.apple.com/news), [Manage budgets](https://ads.apple.com/app-store/help/bids-and-budget/0016-manage-budgets), [Best practices, Maximize Conversions](https://ads.apple.com/app-store/best-practices/maximize-conversions) :
  - nouvelle stratégie d'enchères automatique `Maximize Conversions` (25/02/2026) ;
  - outil d'analyse `Insights` (17/03/2026) ;
  - budgets totaux (« lifetime budget ») supprimés en juin 2026 : il ne reste que le budget quotidien ;
  - le plafond `CPA cap` « will soon be unavailable » ;
  - créations publicitaires libres (« creative assets ») annoncées le 08/06/2026, toujours « Coming soon » le 18/12/2026.

---

## 1. Créer le compte

### 1.1 Adresses et type de compte

- **Advanced.** Le bouton « Get started » de [ads.apple.com/app-store](https://ads.apple.com/app-store) mène à `https://ui.ads.apple.com/`. C'est aussi l'adresse de connexion à Advanced. — [DOC] (liens relevés sur la page le 18/12/2026)
- **Basic.** Connexion à `https://app-ads.apple.com/cm/basic/app/` ; présentation sur [ads.apple.com/app-store/basic](https://ads.apple.com/app-store/basic). — [DOC]
- **Étapes officielles** — [DOC] [Set up an account](https://ads.apple.com/app-store/help/get-started/0004-set-up-an-account) :
  1. « Click the Get Started button to set up an Apple Ads Advanced account. Or visit the Apple Ads Basic page to create a Basic account. »
  2. « Sign in using your Apple Account. »
  3. Choisir la langue et le format de date et d'heure.
  4. Remplir les réglages du compte et les informations sur l'entreprise (§1.4).
  5. Accepter « Apple Advertising Services Terms of Service ».
  6. Remplir la page `Business Details` avec les informations fiscales.
  7. « Set up your payment method. »
- **Commencer en Advanced est autorisé.** Passer à Basic en cours de création d'un compte Advanced provoque une erreur. Il faut d'abord finir le compte Advanced et le lier à App Store Connect. — [DOC] (même page)
- **Navigateurs pris en charge :** Safari 15 ou plus récent, Chrome 125 ou plus récent ; macOS High Sierra 10.13.2 ou plus récent. — [DOC] [Solve setup and access issues](https://ads.apple.com/app-store/help/get-started/0052-solve-setup-and-access-issues)

### 1.2 Quel compte Apple, et comment l'app est liée

- **Préparer le bon compte.** Apple demande : « Have your Apple Account that's associated with your App Store Connect account ready. » — [DOC] [Create campaigns](https://ads.apple.com/app-store/help/campaigns/0005-create-campaigns)
- **Sans liaison à App Store Connect, aucune promotion n'est possible.** « If you don't link to an App Store Connect account, you won't be able to promote an app with Apple Ads. » — [DOC] [Link App Store Connect accounts](https://ads.apple.com/app-store/help/get-started/0012-link-app-store-connect-accounts)
- **Rôles et adresse e-mail.** Pour lier ou délier un compte, il faut :
  - l'un des rôles `Account Holder`, `App Manager`, `Admin` ou `Marketer` dans App Store Connect ;
  - l'un des rôles `Account Admin`, `Campaign Group Manager` ou `Link Accounts` dans Apple Ads ;
  - et « use the same email address to sign in for both ». — [DOC] (même page)
- **Conséquence pour un développeur seul** (compte Apple Developer « Individual ») : se connecter à Apple Ads avec le compte Apple titulaire d'App Store Connect (`Account Holder`). C'est aussi la condition du crédit de 100 USD (§1.9). — déduction des deux pages [DOC] ci-dessus
- **Comptes refusés.** « Apple Accounts that use phone numbers only aren't accepted. » Il faut un compte Apple avec une adresse e-mail. — [DOC] [Solve setup and access issues](https://ads.apple.com/app-store/help/get-started/0052-solve-setup-and-access-issues)
- **Où lier.** La liaison se fait à la création du compte, ou plus tard : menu en haut à gauche au-dessus de `Campaigns` › `Settings` › « Link accounts ». — [DOC] [Link App Store Connect accounts](https://ads.apple.com/app-store/help/get-started/0012-link-app-store-connect-accounts)
- **Délais d'affichage.**
  - Une app toute neuve peut mettre jusqu'à 24 h pour apparaître dans la création de campagne.
  - Un changement de métadonnées met jusqu'à 2 h pour se refléter dans l'annonce, et 24 h dans l'aperçu. — [DOC] (page « Solve setup… »)
- **Contact et e-mail de connexion non modifiables dans Apple Ads :** ils sont liés au compte Apple. — [DOC] [Manage account preferences](https://ads.apple.com/app-store/help/get-started/0009-manage-account-preferences)

### 1.3 Basic ou Advanced ?

| | Advanced | Basic |
|---|---|---|
| Emplacements | `Today tab`, `Search tab`, `search results`, `product pages` | résultats de recherche seulement |
| Mots-clés | oui (`Manage Bids`), ou automatique (`Maximize Conversions`) | « No keywords or audience settings » |
| Tarif | au tap, « up to a maximum price you choose » | à l'installation, « at a cost you choose » (`max CPI`) |
| Budget | « daily budget. No budget maximum. » | budget mensuel, « Up to $10,000 (U.S.) per app, per month » |
| Rapports | détaillés, par mot-clé et terme recherché | « Quick-view dashboard » ; « No keyword data » |

Source du tableau : [DOC] [Compare Apple Ads solutions](https://ads.apple.com/app-store/help/apple-ads-basic/0001-compare-apple-ads-solutions), [Promote an app with Basic](https://ads.apple.com/app-store/help/apple-ads-basic/0039-promote-an-app-with-basic)

- **Faire tourner Basic et Advanced pour la même app n'apporte rien.** « There's no advantage in the auction… Only one ad for the same app is eligible per auction. » — [DOC] [Switch Apple Ads solutions](https://ads.apple.com/app-store/help/apple-ads-basic/0069-switch-apple-ads-solutions)
- **Une promotion Basic oubliée continue de facturer à l'installation** même si toutes les campagnes Advanced sont en pause. — [DOC] [Solve billing issues](https://ads.apple.com/app-store/help/billing/0033-solve-billing-issues)
- **Proposition : Advanced, stratégie `Manage Bids`.** Le test porte sur des mots-clés précis en correspondance exacte. Basic ne permet ni de choisir les mots-clés ni de les lire, et `Maximize Conversions` impose `Search Match` (voir §2.4).

### 1.4 Champs à la création (anglais / français) et ce qui ne se change plus

Champs listés par Apple — [DOC] [Set up an account](https://ads.apple.com/app-store/help/get-started/0004-set-up-an-account) ; français : [version FR](https://ads.apple.com/fr/app-store/help/get-started/0004-set-up-an-account)

| Anglais (aide) | Français (aide FR) | Remarque |
|---|---|---|
| `Account name` | `Nom du compte` | nom interne |
| `Country or region` | `Pays ou région` | non modifiable ? non dit (voir « Non vérifié ») |
| `The currency you wish to pay in` | `Devise que vous souhaitez utiliser pour les transactions` | **définitive** |
| `Time zone` | `Fuseau horaire` | **définitif** |
| `Legal entity name` | `Nom de l'entité juridique` | figure sur les factures |
| `Whether you're acting as an agent` | `Si vous agissez en tant qu'agent` | répondre non (annonceur pour soi) |
| `The primary contact` | `Contact principal` | |
| `Your email notifications preference` | préférences de notifications | |

- **Devise et fuseau horaire sont définitifs.** « Note that once you set the time zone and currency for your account, you cannot change them. Billing will be based on UTC, rather than the time zone you select. » — [DOC]
- **Une seule devise par compte.** « You can select only one currency per account, and once it's set you can't change it. If you want to use a different currency, create another account. » — [DOC] [Set your payment method](https://ads.apple.com/app-store/help/get-started/0030-set-your-payment-method)
- **Devises possibles :** AUD, GBP, CAD, EUR, JPY, MXN, NZD, USD (RMB et INR sous conditions). — [DOC] (même page)
- **Fuseau horaire et rapports.** Le fuseau choisi fixe les heures de début et de fin des groupes d'annonces et des rapports : « the time zone you set when you created your Apple Ads account will define the start and end times for all of your ad groups and reporting metrics. » — [DOC] [Understand and create ad groups](https://ads.apple.com/app-store/help/ad-groups/0017-understand-and-create-ad-groups)
- **Page `Business Details`** (FR : `Informations sur l'entreprise`), modifiable ensuite dans `Account Settings` — [DOC] [Set up an account](https://ads.apple.com/app-store/help/get-started/0004-set-up-an-account) :
  - `Legal entity name` : « The registered name of your business as written in incorporation documents and/or tax returns. »
  - Statut d'entité commerciale (FR : `Statut d'entité commerciale`) : « If you're a sole proprietor, you'll select No. »
  - `Tax ID` : numéro de TVA, « including the two-letter EU member state code at the beginning ».
  - `Address` : l'adresse fiscale.
- **Agent et loi Sapin.** La question « agent » sert notamment à la loi Sapin pour les campagnes diffusées en France. Une campagne en France peut afficher « Incomplete » tant qu'un administrateur n'a pas répondu. Sans objet si on ne diffuse pas en France. — [DOC] [Solve setup and access issues](https://ads.apple.com/app-store/help/get-started/0052-solve-setup-and-access-issues) ; [Countries and Regions Specific Terms](https://ads.apple.com/countries-regions-terms) (en vigueur au 01/05/2026)
- **Proposition :**
  - devise **EUR** ;
  - fuseau **Europe/Paris** ;
  - `Business entity` : **No** (entrepreneur individuel) ;
  - `Legal entity name` : le nom exact tel qu'il figure au registre et dans la base TVA (voir l'anecdote du §1.7) ;
  - agent : **No**.

### 1.5 Paiement et facturation

- **Sans moyen de paiement valide, rien ne tourne.** « Your Apple Ads campaign won't run until your account includes a valid payment method. » — [DOC] [Set your payment method](https://ads.apple.com/app-store/help/get-started/0030-set-your-payment-method)
- **Cartes acceptées :** Visa, Mastercard, American Express, et cartes de débit Visa et Mastercard « PIN-less and PIN-optional ».
- **Moyens refusés :** cartes prépayées, cartes cadeaux, cartes ATM, PayPal, Venmo.
- **Un seul moyen de paiement actif à la fois.** Un contact de facturation est facultatif.
- **Chemin :** nom du compte en haut à droite › `Settings` › onglet `Billing` › `Payment Method` (FR : `Paramètres`, onglet `Facturation`, `Mode de paiement`). — [DOC] (même page)
- **Cartes émises dans l'EEE : authentification forte possible.** « European legislation may require your bank to authenticate your payment card… you'll be redirected to your bank. » — [DOC] (même page)
- **Pré-autorisation de 0 ou 1 USD** à l'enregistrement, retirée par la banque « usually within 14 days ». — [DOC] [Solve billing issues](https://ads.apple.com/app-store/help/billing/0033-solve-billing-issues)
- **Rythme des prélèvements.** « Apple Ads campaign charges will usually occur every $500 (U.S.)* spent, or every seven days, whichever comes first. » À 7 €/jour, cela fait un prélèvement par semaine environ. — [DOC] [Understand the billing cycle](https://ads.apple.com/app-store/help/billing/0040-understand-the-billing-cycle)
- **Plusieurs prélèvements possibles chaque semaine.** Les frais sont ventilés par entité Apple selon le pays où l'annonce s'affiche : « up to five separate charges ». Pour les quatre pays visés — [DOC] [Countries and Regions Specific Terms](https://ads.apple.com/countries-regions-terms), en vigueur au 01/05/2026 :

  | Pays de diffusion | Entité Apple qui facture |
  |---|---|
  | États-Unis | Apple Inc. |
  | Canada | Apple Canada Inc. |
  | Australie | Apple Pty Limited |
  | Royaume-Uni | Apple Distribution International Ltd. (« all other locations ») |

  Il faut donc s'attendre à **jusqu'à quatre lignes ou prélèvements distincts**. Apple conseille de prévenir l'émetteur de la carte, à cause des transactions étrangères. Apple ne prend pas de frais, mais l'émetteur peut en facturer. — [DOC] [Billing cycle](https://ads.apple.com/app-store/help/billing/0040-understand-the-billing-cycle), [Set your payment method](https://ads.apple.com/app-store/help/get-started/0030-set-your-payment-method)
- **Paiement refusé.** Apple « may pause your ads » et retente le prélèvement dans les 24 h. — [DOC] [Solve billing issues](https://ads.apple.com/app-store/help/billing/0033-solve-billing-issues)
- **Statut « On Hold » (FR : « en attente »)** si — [DOC] [Solve setup and access issues](https://ads.apple.com/app-store/help/get-started/0052-solve-setup-and-access-issues) :
  - la date de fin est passée ;
  - aucun moyen de paiement valide n'est enregistré ;
  - la carte a été refusée ;
  - un impayé (chargeback) a eu lieu ;
  - les règles ou les conditions ont été violées.
- **Factures.** `Settings` › `Billing` › `Invoices` ; résumés en PDF dans `Billing Summaries`. Chaque facture indique l'entité Apple, la ligne `CPT-KW` (tap en résultats de recherche), le pays, les unités (taps), le montant, la TVA et le crédit promotionnel utilisé. — [DOC] [Understand invoices](https://ads.apple.com/app-store/help/billing/0088-understand-invoices), [Monthly invoicing](https://ads.apple.com/app-store/help/billing/0031-monthly-invoicing)
- **Écarts entre factures et tableaux de bord.** Petites différences normales : facturation en UTC, tableaux de bord dans le fuseau du compte. — [DOC] (mêmes pages)
- **Contestation d'une facture :** dans les 30 jours, par courriel à advertisingservices-finance@apple.com. — [DOC] [Terms of Service](https://ads.apple.com/terms-of-service), §7(f), en vigueur au 28/07/2026
- **Budget plafonné global : pas pour un compte payé par carte.** Les « budget orders » (plafond global sur une période) sont réservés aux comptes facturés mensuellement (`line of credit`). — [DOC] [Monthly invoicing](https://ads.apple.com/app-store/help/billing/0031-monthly-invoicing)

### 1.6 TVA pour un entrepreneur individuel en France

- **Ce que dit Apple pour la France** (et pour l'UE et le Royaume-Uni) — [DOC] [Tax Obligations and Requirements](https://ads.apple.com/taxes), en vigueur au 02/11/2026 :
  - « If You have provided a valid VAT ID, Apple is not required to charge VAT on invoices issued to You. You may have Your own VAT compliance responsibilities under Your home country's VAT regime… »
  - « If You have not provided a valid VAT ID, Apple may be required to charge VAT on the invoices issued to You per tax laws in your business location country. Apple is registered for VAT in Your business location country… »
- **La taxe s'ajoute au budget.** « Tax will not be accounted for in your campaign budget. » Elle apparaît en ligne séparée ou dans le prélèvement carte. — [DOC] [Tax information](https://ads.apple.com/app-store/help/billing/0034-tax-information)
- **Le crédit promotionnel ne paie pas la taxe.** « Offers may not be applied towards Your payment of taxes or other fees. » — [DOC] [Promotional Credits Terms](https://ads.apple.com/promo-terms), en vigueur au 14/08/2026
- **Autoliquidation éventuelle.** Si une autorité fiscale impose l'autoliquidation, c'est à l'annonceur de la faire (Terms of Service §7(e)). — [DOC]
- **Conséquence pratique** (déduction) :
  - sans numéro de TVA valide, prévoir environ 20 % de TVA française en plus des 150 € de dépenses ;
  - avec un numéro de TVA intracommunautaire, pas de TVA sur la facture Apple, mais l'autoliquidation se fait côté français.
  - Le bon choix pour une micro-entreprise en franchise en base n'a pas été vérifié ici : voir « Non vérifié ».

### 1.7 Vérifications et délai avant que les annonces tournent

- **Aucune procédure de vérification d'identité ou d'entreprise n'est documentée** dans l'aide pour un compte App Store hors Chine continentale. La Chine continentale a une page `Documents` et une approbation. — [DOC] [Set up an account](https://ads.apple.com/app-store/help/get-started/0004-set-up-an-account)
- **Les conditions permettent toutefois une vérification.** Les données de l'entreprise peuvent être utilisées « for verification purposes, including to confirm Your identity ». — [DOC] [Terms of Service](https://ads.apple.com/terms-of-service), §4
- **Pas de revue pour l'annonce par défaut en résultats de recherche.** Aucune revue n'est décrite : l'annonce est construite à partir de la fiche App Store déjà approuvée. Une variante à partir d'une page produit personnalisée (`custom product page`) exige que la page soit approuvée dans App Store Connect. — [DOC] [Create ad variations](https://ads.apple.com/app-store/help/ads/0077-create-ad-variations), [Ad variations troubleshooting](https://ads.apple.com/app-store/help/ads/0079-ad-variations-troubleshooting)
- **Une campagne sans moyen de paiement démarre seule au premier paiement valide.** « If you create a campaign before adding a payment method, your ads will automatically start running when a valid payment method is added… unless you set your campaign status to Pause. » — [DOC] [Create campaigns](https://ads.apple.com/app-store/help/campaigns/0005-create-campaigns)
- [ANECDOTE] Statut « App Pending Review » sur une première campagne d'un compte neuf, passé à « Running » après environ 4 h, sans lien avec l'état de l'app sur l'App Store. Sujet créé en novembre 2026, aucune réponse d'Apple. — [Apple Developer Forums, thread 854907](https://developer.apple.com/forums/thread/854907)
- [ANECDOTE] Campagnes bloquées par le bandeau « Your campaigns are on hold because your tax information couldn't be verified. Make sure that your GSTIN and Legal Entity Name are correct. » Cas indien (GSTIN), juin 2026, sans réponse. Leçon probable : le `Legal entity name` doit correspondre exactement au registre fiscal. — [Apple Developer Forums, thread 836037](https://developer.apple.com/forums/thread/836037)
- **Proposition :** créer le compte et les campagnes vers le 21–22 décembre, avec une date de début programmée au 26 décembre. Cela laisse plusieurs jours pour la pré-autorisation de la carte, un éventuel « pending review » ou un souci de TVA.

### 1.8 Ce que les règles européennes (DSA) rendent public

- **Un répertoire public existe, mais seulement pour l'UE.** Apple publie un répertoire des annonces (article 39 du DSA) : « this repository contains information about Apple-delivered advertising on the App Store in European Union countries and regions ». Adresse : https://adrepository.apple.com/ — [DOC] [Apple, European Digital Services Act](https://www.apple.com/legal/dsa/en)
- **Champs publiés par annonce**, d'après l'API du répertoire (version 1.0, mars 2025) — [DOC] [Ad Repository API (PDF)](https://developer.apple.com/support/downloads/Ad-Repository.pdf) :
  - nom de l'app ;
  - `developerName` : « the developer as identified on the App Store which is the entity on whose behalf the subject advertising was presented » ;
  - `legalName` : « The legal name of the person or entity identified under the seller field on the App Store » ;
  - emplacement, pays de l'UE, utilisation ou non d'un ciblage par âge, sexe, lieu ou type de client ;
  - dates de première et dernière impression, visuels.
  - Aucun champ « payeur » distinct n'est documenté.
- **Conséquence 1 : rien de publié pour cette campagne** (déduction). Elle ne diffuse qu'aux États-Unis, au Royaume-Uni, au Canada et en Australie, hors UE, donc ses annonces ne devraient pas figurer dans ce répertoire.
- **Conséquence 2 : pas de nom commercial possible** (déduction). Même pour une diffusion dans l'UE, le nom affiché serait le nom de vendeur App Store, déjà public sur la fiche. Pour un compte développeur individuel : « Your name will be displayed as the seller name of your apps on the App Store ». Pour une organisation, Apple « do[es] not accept DBAs, fictitious business names, trade names ». Un nom commercial n'est donc possible ni dans un cas ni dans l'autre. — [DOC] [Apple Developer Program, Enrollment](https://developer.apple.com/programs/enroll/)
- **Le `Legal entity name` saisi dans Apple Ads** figure sur les factures (« Customer Information… based on what you entered on the Business Details page »). Rien n'indique qu'il soit publié. — [DOC] [Understand invoices](https://ads.apple.com/app-store/help/billing/0088-understand-invoices)

### 1.9 Crédit promotionnel de 100 USD (décembre 2026)

- **Toujours proposé.** « Try ads on the App Store for free with a 100 USD credit.* » ; note : « *Eligible developers who sign up for Apple Ads will have a 100 USD credit applied to their new account. Full terms and conditions apply. » Même mention en français : « crédit de 100 USD ». — [DOC] [ads.apple.com/app-store](https://ads.apple.com/app-store), [Basic](https://ads.apple.com/app-store/basic), [FR](https://ads.apple.com/fr/app-store), consultés le 18/12/2026
- **Fonctionnement et conditions** — [DOC] [Apple Ads promo credit](https://ads.apple.com/app-store/help/billing/0032-apple-ads-promo-credit) :
  - **Automatique, pas de code.** « When you first set up your Apple Ads account for ads on the App Store, we automatically give you a $100 (U.S.) credit… You'll see this at the top of the Billing page when you add a payment method. »
  - **Éligibilité.** « You're eligible… if you're a developer and registered account holder on App Store Connect, and have at least one app available for sale on the App Store in the available countries and regions. »
  - **Liaison obligatoire, au bon niveau.** « You must link your Apple Ads account to an App Store Connect account to receive the promo credit. If you link a campaign group instead of your top-level account, the credit won't be applied. »
  - **Conversion en euros** au taux quotidien d'Apple si la devise du compte n'est pas l'USD.
  - **Vérification.** `Account Settings` › `Billing` › section `Promo Credit` (FR : `Crédit promotionnel`) ; consommation visible sur chaque facture (section `Invoices`).
- **La France n'est pas exclue.** Elle fait partie des pays où l'on peut être annonceur et où Apple Ads diffuse. Aucune exclusion par pays n'est écrite. — [DOC] [Countries and Regions](https://ads.apple.com/app-store/countries-and-regions)
- **Conditions générales des crédits** — [DOC] [Promotional Credits Terms](https://ads.apple.com/promo-terms), en vigueur au 14/08/2026 :
  - non cessible, sans valeur monétaire ;
  - ne paie ni les taxes ni les factures antérieures ;
  - « Apple may not always notify You when an Offer is issued, exhausted, or expired ».
- **Aucune règle propre à ce crédit sur la page d'éligibilité.** La page « Credit Eligibility Criteria and Limitations » (en vigueur au 12/10/2026) ne liste que des offres Apple Maps, dont un crédit de 150 USD ou 120 € pour Maps. — [DOC] [Credit eligibility criteria](https://ads.apple.com/credit-eligibility-criteria-and-limitations)
- **Conséquence pour le budget** (déduction) : si le crédit s'applique, environ 85 à 95 € selon le taux du jour (non vérifié), les 147 € de dépenses prévues coûteront nettement moins, ou bien on peut dépenser davantage pour le même débours. Voir §6.

---

## 2. Créer une campagne en résultats de recherche avec un très petit budget

### 2.1 Une campagne pour les quatre pays, ou une par pays ?

- **Recommandations d'Apple** — [DOC] [Structure campaigns](https://ads.apple.com/app-store/help/campaigns/0056-structure-campaigns), [Structure your account](https://ads.apple.com/app-store/help/get-started/0010-structure-your-account) :
  - **un seul pays** si l'on veut un budget dédié ou « understand the value of a particular country » ;
  - **plusieurs pays** si l'objectif est la simplicité, que la valeur client est comparable, ou si c'est « your first time running paid campaigns in the markets ».
- **Ce qui est partagé dans une campagne multi-pays.** Le budget quotidien, les mots-clés et les enchères. Un mot-clé ajouté « apply to all the same countries and regions associated with your campaign ». Une seule enchère vaut donc pour tous les pays de la campagne. — [DOC] [Add and manage keywords](https://ads.apple.com/app-store/help/keywords/0014-add-and-manage-keywords)
- **On peut quand même lire les résultats par pays.** `Charts` montre les performances « by date, countries and regions… » et `Insights` a un rapport prédéfini « Country or Region ». — [DOC] [Use the Charts dashboard](https://ads.apple.com/app-store/help/reporting/0025-use-the-charts-dashboard), [Explore and visualize insights](https://ads.apple.com/app-store/help/reporting/0091-explore-and-visualize-insights)
- **Le CPT américain est nettement plus cher.** Médianes en résultats de recherche (§3.3) :
  - AppTweak, 2025 : US 1,91 $, UK 1,35 $, Canada 1,17 $, Australie 1,15 $ ;
  - Adapty : US 1,58 $, Royaume-Uni 1,31 $, Australie 1,17 $, Canada 0,96 $.
  
  Une enchère commune serait donc soit trop basse pour les États-Unis, soit trop haute pour le Canada et l'Australie. — [FOURNISSEUR]
- **Proposition : deux campagnes**, « US » et « UK + CA + AU », pour avoir deux niveaux d'enchères (§6).

### 2.2 Budget quotidien

- **Définition.** « Your daily budget is the average amount you want to spend on your campaign each day over the course of a month. »
- **Il peut être dépassé certains jours.** « On days with opportunities to get more downloads, your spend may exceed your daily budget. »
- **Plafond mensuel.** « Your monthly spend won't be more than your daily budget times… 30.4 days. »
- **Plafond avec date de fin.** « If you set an end date, you won't spend more than the total number of days in the campaign times your daily budget. »

  Source des quatre points : [DOC] [Manage budgets](https://ads.apple.com/app-store/help/bids-and-budget/0016-manage-budgets)
- **Modifier le budget.** Clic sur le montant dans la colonne `Daily Budget` du tableau `Campaigns`. Effet en général le jour même. Baisser sous le montant déjà dépensé dans la journée arrête la diffusion jusqu'au lendemain. — [DOC] (même page)
- **Plus de budget total.** « All campaigns that used lifetime budget were paused in June 2026. » Il n'existe plus que le budget quotidien. — [DOC] (même page)
- **Minimum.** Aucun montant minimum documenté. Contrainte : l'enchère doit rester inférieure au budget quotidien. — [DOC] [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids)
- **Le libellé de la colonne en français** est `Budget quotidien`. — [DOC] aide FR

### 2.3 Dates de début et de fin

- **Par défaut, sans fin.** Une campagne démarre « today » sans date de fin.
- **Réglages possibles.** On peut fixer une date et une heure de début et de fin à la création ou plus tard : `Edit Campaign Settings` › `Start and End Date`.
- **Les dates de la campagne priment sur celles des groupes d'annonces.**

  Source : [DOC] [Schedule campaigns](https://ads.apple.com/app-store/help/campaigns/0080-schedule-campaigns), [Create campaigns](https://ads.apple.com/app-store/help/campaigns/0005-create-campaigns)
- **Statut « On Hold » une fois la date de fin passée** : c'est normal. — [DOC] [Solve setup and access issues](https://ads.apple.com/app-store/help/get-started/0052-solve-setup-and-access-issues)

### 2.4 Stratégie d'enchères : `Manage Bids` ou `Maximize Conversions`

- **Choix à la création, modifiable ensuite.** À la création d'une campagne en résultats de recherche, on choisit `Maximize Conversions` (FR : `Maximisez vos conversions`) ou `Manage Bids` (FR : `Gestion des enchères`). Changement ultérieur : `Actions` › `Edit Bid Strategy`. — [DOC] [Create campaigns](https://ads.apple.com/app-store/help/campaigns/0005-create-campaigns), [Use Maximize Conversions](https://ads.apple.com/app-store/help/campaigns/0095-maximize-conversions)
- **Ce qu'impose `Maximize Conversions`** — [DOC] [Use Maximize Conversions](https://ads.apple.com/app-store/help/campaigns/0095-maximize-conversions), [Best practices](https://ads.apple.com/app-store/best-practices/maximize-conversions) :
  - un `target CPA` (FR : `objectif de CPA`) ; le coût réel peut être au-dessus ou au-dessous de la cible selon les jours ;
  - un groupe d'annonces automatique avec `Search Match` obligatoire : « You won't be able to turn Search Match off in this ad group » ;
  - pas d'enchère par mot-clé : « you can't add or manage keyword bids » ;
  - Apple recommande « a daily budget that allows for at least five conversions per day » ;
  - et de laisser tourner « at least two weeks before assessing their impact ».
- **Le plafond `CPA cap`** (en `Manage Bids`) est facultatif et « limits impressions and installs ». Apple écrit qu'il « will soon be unavailable ». — [DOC] [Set and adjust your CPA cap](https://ads.apple.com/app-store/help/bids-and-budget/0063-set-and-adjust-your-CPA-cap), [Best practices](https://ads.apple.com/app-store/best-practices/maximize-conversions)
- **Proposition : `Manage Bids`, sans `CPA cap`.** Cinq installations par jour à 2–4 $ demandent 10 à 20 $ par jour, au-dessus des 7 € prévus. Deux semaines d'apprentissage prennent la quasi-totalité de la fenêtre. Et `Search Match` imposé élargit les termes au-delà de l'exact.
- **Inconnu :** l'option présélectionnée dans l'écran de création. Il faudra choisir `Manage Bids` explicitement.

### 2.5 Groupe d'annonces : enchère par défaut et enchère suggérée

- **Étapes de création** (`Create Ad Group`) — [DOC] [Understand and create ad groups](https://ads.apple.com/app-store/help/ad-groups/0017-understand-and-create-ad-groups) :
  1. nom ;
  2. `Default Max CPT Bid` (FR : `Enchère CPT maximale par défaut`), avec option `CPA cap` ;
  3. `Search Match` activé ou désactivé ;
  4. mots-clés et mots-clés négatifs ;
  5. appareils ;
  6. audience ;
  7. dates et plages horaires (dayparting).
- **L'enchère est un plafond.** « Your max CPT bid acts as a price ceiling… the actual price you end up paying may be less. » Le prix dépend de la pertinence, des enchères concurrentes et de « the presence of a reserve price ». — [DOC] [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids)
- **Enchère suggérée et indications d'Apple.**
  - Apple affiche « a max CPT bid suggestion… when you create a new campaign or ad group… It's simply a reference point ».
  - Des « bid insights » apparaissent aussi dans `All Keywords` et `Ad Group Keywords` : enchères recommandées dans la colonne `Max CPT Bid`.
  - La page `Recommendations` (lien en haut à droite des tableaux de bord) donne, par mot-clé, `Search Popularity` (1 à 5), `Impression Share`, `Rank`, et des estimations sur 7 jours.

  Sources : [DOC] [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids), [Manual Bidding best practices](https://ads.apple.com/app-store/best-practices/bidding), [Review recommendations](https://ads.apple.com/app-store/help/recommendations/0055-review-recommendations)
- **Recommandations d'enchères seulement en exact.** « for bid recommendations, recommendations are available only for exact match. If you're using only broad match or Search Match, you won't see bid recommendations. » — [DOC] [Review recommendations](https://ads.apple.com/app-store/help/recommendations/0055-review-recommendations)
- **Formule d'Apple pour l'enchère de départ.** Coût acceptable par client × taux d'installation estimé. Exemple d'Apple : 2,50 $ × 40 % = 1,00 $. — [DOC] [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids)
- **Enchère par mot-clé.** Une enchère fixée sur un mot-clé remplace l'enchère par défaut du groupe pour ce mot-clé. Les nouveaux mots-clés prennent l'enchère par défaut. Un changement d'enchère « may not take effect right away ». — [DOC] [Considerations for keyword bids](https://ads.apple.com/app-store/help/bids-and-budget/0076-considerations-for-keyword-bids), [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids)
- **Placer l'essentiel du budget sur l'exact.** Apple conseille des enchères plus agressives en exact, modérées en large et `Search Match`, et « most of your traffic should come from exact match ». — [DOC] [Manual Bidding best practices](https://ads.apple.com/app-store/best-practices/bidding)

### 2.6 `Search Match` : activé ou non

- **Activé par défaut** en `Manage Bids` : « Search Match is a default feature for Manage Bids search results campaigns. » Il apparie l'annonce à des recherches à partir des métadonnées, des apps similaires et d'autres données de recherche. — [DOC] [Understand Search Match](https://ads.apple.com/app-store/help/campaigns/0006-understand-search-match)
- **Pour le couper :** `Edit ad group settings`, puis l'interrupteur de la section `Search Match` (le bleu disparaît). — [DOC] (même page)
- **Apple le réserve à une campagne « Discovery » à part :** un groupe en large sans `Search Match`, et un groupe `Search Match` sans mots-clés. — [DOC] [Structure campaigns](https://ads.apple.com/app-store/help/campaigns/0056-structure-campaigns)
- [ANECDOTE, relayée seulement par l'extrait d'un moteur de recherche : page Indie Hackers inaccessible (403)] Un développeur indépendant raconte avoir lancé une campagne large avec `Search Match` sans comprendre ces réglages : « $300 gone, a couple dozen downloads, and zero insight into which keywords mattered ». — [Indie Hackers](https://www.indiehackers.com/post/a-year-solo-on-my-baby-tracker-450-downloads-mo-150-mrr-and-why-i-lose-money-on-ads-on-purpose-T8YVhq8vMDN0Dn1ibS5e)
- **Proposition : `Search Match` désactivé** dans les groupes en correspondance exacte, et pas de campagne Discovery avec ce budget.

### 2.7 Types de correspondance et saisie de l'exact

- **Deux types :** `Broad match` (FR : `requête large`), par défaut ; `Exact match` (FR : `requête exacte`). — [DOC] [Understand keyword match types](https://ads.apple.com/app-store/help/keywords/0059-understand-keyword-match-types)
- **L'exact n'est pas strict.** « It may still include spelling variations, word rearrangements, translations, and other variants deemed close by our systems. » Exemple d'Apple : `photo edit free` en exact peut correspondre à « free photo editor app ». — [DOC] (même page)
- **Saisie de l'exact :** « include brackets around the search term, like this [keyword] when you add it to your ad group » (FR : « entre crochets (ex. : [mot-clé]) »). — [DOC]
- **Le type ne se change plus après enregistrement.** Les nouveaux mots-clés sont en large par défaut. Pour changer de type : mettre en pause et ajouter à nouveau. Avant d'enregistrer, le bouton `Edit` de la boîte `My Keyword List` permet de basculer large ou exact et de fixer l'enchère. — [DOC] [Add and manage keywords](https://ads.apple.com/app-store/help/keywords/0014-add-and-manage-keywords)
- **Termes déclenchés.** On les voit dans l'onglet `Search Terms` (FR : `Termes recherchés`). Ceux qui n'atteignent pas 10 impressions par jour et par groupe d'annonces apparaissent sous « (Low volume terms) ». — [DOC] [Reporting options and definitions](https://ads.apple.com/app-store/help/reporting/0023-reporting-options-and-definitions), [Glossary](https://ads.apple.com/app-store/help-glossary)

### 2.8 Mots-clés négatifs

- **En exact par défaut.** `Negative Keywords` (FR : `Mots-clés à exclure`). « Exact match… won't stop your ad from appearing for close variants ».
- **Négatif large.** Il bloque toute recherche contenant tous ses mots, quel que soit l'ordre : « All the words in your broad match negative keywords need to be present ».

  Source : [DOC] [Understand keyword match types](https://ads.apple.com/app-store/help/keywords/0059-understand-keyword-match-types)
- **Ajout.** À la création, ou ensuite : onglet `Negative Keywords` › `Add Negative Keywords`, au niveau de la campagne ou du groupe. Un terme de l'onglet `Search Terms` s'ajoute par `Actions` › `Add as Negative Keywords`. — [DOC] [Use negative keywords](https://ads.apple.com/app-store/help/keywords/0060-use-negative-keywords), [Understand dashboards and settings](https://ads.apple.com/app-store/help/get-started/0013-understand-dashboards-and-settings)

### 2.9 Audience, appareils, plages horaires

- **Réglage par défaut : la plus large audience.** « Reach All Eligible Users » (FR : « Atteindre tous les utilisateurs éligibles »). Toute modification « will narrow your audience and reduce the number of impressions ». — [DOC] [Modify audience settings](https://ads.apple.com/app-store/help/ad-groups/0021-modify-audience-settings)
- **Types de client** (`Customer type`) — [DOC] (même page) :

  | Anglais | Français (aide FR) |
  |---|---|
  | `All users` | `Tous les utilisateurs et utilisatrices` |
  | `New users` | `Nouveaux utilisateurs` |
  | `Returning users` | `Anciens utilisateurs` |
  | `Users of my other apps` | `Utilisateurs de mes autres apps` |
- **Limites de `New users`** — [DOC] (même page) :
  - il faut jusqu'à 7 jours, la première fois, pour exclure les anciens téléchargeurs ;
  - des retéléchargements restent possibles, notamment de personnes qui ont désactivé les publicités personnalisées (« Personalized Ads ») ;
  - une audience modifiée doit dépasser 5 000 clients, sinon le groupe d'annonces reste « on hold ».
- **Les réglages d'âge ou de sexe excluent les personnes sans publicités personnalisées.** « When you apply age or gender refinements, you automatically exclude customers with Personalized Ads turned Off. » Ce sont 78 % du volume de recherche App Store sur iOS 17 et plus. — [DOC] (même page)
- **Point ambigu :** une autre phrase de la même page dit que toute audience modifiée exclut ces personnes. Voir « Non vérifié ».
- **Appareils.** Par défaut, tous les appareils compatibles (iPhone et iPad). On peut séparer iPhone et iPad. — [DOC] (même page)
- **Plages horaires.** Section `Dayparting` des réglages du groupe, dans le fuseau du compte. — [DOC] [Schedule ad groups and ads](https://ads.apple.com/app-store/help/ad-groups/0020-schedule-ad-groups-and-ads)
- **Proposition :**
  - audience par défaut (`All users`) ;
  - lire ensuite `New Downloads (Tap-Through)` et `Redownloads (Tap-Through)` dans le tableau de bord, plutôt que de restreindre ;
  - iPhone et iPad ;
  - pas de plages horaires.

### 2.10 Annonce par défaut ou page produit personnalisée

- **Annonce par défaut.** Elle est créée automatiquement à partir des captures et vidéos de la fiche par défaut, dans l'ordre d'envoi dans App Store Connect. — [DOC] [Create ad variations](https://ads.apple.com/app-store/help/ads/0077-create-ad-variations)
- **Variante d'annonce** (`ad variation`) depuis une page produit personnalisée (`custom product page`) — [DOC] (même page) :
  - la page doit d'abord être créée et approuvée dans App Store Connect (rôle `Marketing` suffisant) ;
  - jusqu'à 70 pages ;
  - une seule annonce personnalisée active par groupe ;
  - l'annonce par défaut prend le relais si la variante est « on hold ».
- [FOURNISSEUR] Aux États-Unis en 2025, les apps qui utilisent une page personnalisée convertissent 58,7 % des taps en installations, contre 55,5 % avec la page par défaut. — [AppTweak](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks), 19/08/2026
- **Intérêt sans SDK, voir §4.3 :** une page personnalisée réservée à Apple Ads donne, dans App Store Connect, ses téléchargements et ses revenus (« Proceeds »).

### 2.11 Automatisations de 2025–2026

- **`Maximize Conversions`** (25/02/2026) : enchères automatiques avec `Search Match` obligatoire et objectif de CPA (voir §2.4). — [DOC] [News](https://ads.apple.com/news)
- **`Recommendations`** :
  - mots-clés, enchères, objectif de CPA, budget quotidien ;
  - application en un clic (« ✓ ») ou rejet (« — ») ;
  - « There is no guarantee of specific results. You are responsible for your campaign choices. »

  Source : [DOC] [Review recommendations](https://ads.apple.com/app-store/help/recommendations/0055-review-recommendations), [Manage recommendations](https://ads.apple.com/app-store/help/recommendations/0090-manage-recommendations)
- **`Insights`** (17/03/2026) : outil d'analyse avec rapports prédéfinis (Campaigns, Keywords, Search Terms, Country or Region, Impression Share). — [DOC] [Explore and visualize insights](https://ads.apple.com/app-store/help/reporting/0091-explore-and-visualize-insights)
- **Proposition pour un débutant :**
  - lire les recommandations de mots-clés pour leur `Search Popularity` ;
  - ne pas appliquer en bloc les recommandations de budget (elles poussent à dépenser plus) ;
  - pas de `Maximize Conversions` pour ce test.

### 2.12 Annonces supplémentaires dans les résultats (mars 2026)

- **Ce qu'Apple a annoncé.** Le 17/12/2025 : « we'll begin running additional ads in search results… The new ads will appear further down in search results ». — [DOC] [News](https://ads.apple.com/news)
- **Ce que dit l'aide actuelle.** « your ad can appear either at the top of their search results or further down the page… you can't select or bid for a particular ad position. » — [DOC] [Search results](https://ads.apple.com/app-store/help/ad-placements/0082-search-results)
- **Calendrier.** Début le 3 mars 2026 au Royaume-Uni et au Japon, puis par étapes, « appearing across all markets by the end of March ». Aucun changement de campagne requis. — courriel d'Apple aux développeurs cité par [MacRumors, 23/01/2026](https://www.macrumors.com/2026/01/23/more-app-store-ads-coming-soon/)
- **Nombre d'annonces par recherche : Apple ne le publie pas.** « Up to two ads can now appear for a single search query » vient d'AppTweak. — [FOURNISSEUR] [AppTweak, 03/03/2026](https://www.apptweak.com/en/aso-blog/apple-ads-search-results-are-expanding)
- **Rapports.** On distingue désormais `Impression Share (First Ad Position)` et `Impression Share (All Ad Positions)`. Ces métriques ne figurent que dans les rapports `Impression Share` et la page `Recommendations`. — [DOC] [Reporting options and definitions](https://ads.apple.com/app-store/help/reporting/0023-reporting-options-and-definitions)
- **Effets mesurés par les fournisseurs** :
  - [FOURNISSEUR] MobileAction (panel, données d'avril à octobre 2026, page non datée) :
    - impressions des campagnes en résultats de recherche +23 % ;
    - CPT −9,3 % et coût par installation −8,6 % ;
    - pas de changement mesurable du taux de tap (TTR) ni du taux d'installation (CR) ;
    - « smaller campaigns » : la plus forte hausse ;
    - un mot-clé médian compte 4 annonceurs en première position et 10 dans la position supplémentaire. — [MobileAction, State of additional ads 2026](https://www.mobileaction.co/report/state-of-additional-ads-in-app-store-search-results-2026/executive-summary/)
  - [FOURNISSEUR] AppTweak, États-Unis, 28 jours avant et après le 25/03/2026 :
    - campagnes Discovery : impressions +44,9 %, installations +35,8 % ;
    - CPT −4,4 % à −5,6 % sur les campagnes marque, génériques et concurrents. — [AppTweak](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)
  - [ANECDOTE, relayée par un éditeur d'outil (OpenASO, 01/11/2026), sans groupe témoin] Jeremy Provost : impressions organiques en recherche −26 %, −23 % et −30 % sur trois apps non promues, +3 % sur une app promue. — [OpenASO](https://openaso.thirdtechapps.com/blog/are-apple-ads-worth-it/)
- **Conséquence pratique** (déduction) :
  - plus d'inventaire, donc un petit annonceur à enchère modeste a plus de chances d'obtenir des impressions, probablement en position basse ;
  - le taux de conversion « over 60% » mis en avant par Apple concerne « ads at the top of search results ». — [DOC] [Search results](https://ads.apple.com/app-store/help/ad-placements/0082-search-results)

---

## 3. Mots-clés

### 3.1 Enchérir sur la marque d'un concurrent

- **Apple n'instruit pas les plaintes sur les mots-clés de marque.** « If you believe that an App or Search Ad available through the App Store violates your intellectual property rights, you can submit your claim here. Please note that Apple does not investigate claims regarding branded terms used as Search Ads keywords. » — [DOC] [Apple, App Store Content Dispute](https://www.apple.com/legal/intellectual-property/dispute-forms/app-store/)
- **Responsabilité de l'annonceur.** Les règles publicitaires (mises à jour le 26/02/2025) imposent seulement que l'annonce et l'usage du service ne violent pas les droits de propriété intellectuelle d'autrui (1.4), et interdisent d'utiliser la marque Apple (1.9). Aucune règle spécifique aux mots-clés concurrents n'a été trouvée. — [DOC] [Apple Advertising Policies](https://ads.apple.com/policies)
- **Apple prévoit une campagne « Competitor »** dans sa structure recommandée (« focused on customers searching for apps similar to yours… exact match »). — [DOC] [Structure campaigns](https://ads.apple.com/app-store/help/campaigns/0056-structure-campaigns)
- **Les mots-clés concurrents coûtent le plus cher.** États-Unis, apps, 2025 : CPT médian 3,26 $, coût par installation 6,78 $, TTR 3,8 %, CR 50,1 %. — [FOURNISSEUR] [AppTweak](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)
- **Proposition :** pas de mots-clés concurrents dans un test à 150 €.

### 3.2 Popularité et concurrence des termes visés

- **Aucune donnée publique fiable** n'a été trouvée pour « year in pixels », « mood tracker », « habit tracker », « mood journal », « pixel journal », « daily mood tracker » ou « mood diary » :
  - pas d'indice de popularité Apple ;
  - pas de CPT par mot-clé.
  - Les pages AppGoblin qui en donnent refusent l'accès automatisé (401). Voir « Non vérifié ».
- **Où trouver la popularité.** Apple l'affiche dans l'interface : `Search Popularity`, « displayed as numbers from 1 to 5, with 5 being the most popular ». On la voit dans les recommandations de mots-clés et dans le rapport `Impression Share` d'`Insights`, par pays. — [DOC] [Review recommendations](https://ads.apple.com/app-store/help/recommendations/0055-review-recommendations), [Explore and visualize insights](https://ads.apple.com/app-store/help/reporting/0091-explore-and-visualize-insights)
- **La pertinence prime sur l'enchère.** « If your app isn't relevant to what the user is searching for, it won't be displayed — regardless of how much you may be willing to pay. » — [DOC] [Search results](https://ads.apple.com/app-store/help/ad-placements/0082-search-results)
- **Conséquence** (déduction) : « habit tracker » ne donnera d'impressions que si les métadonnées de l'app (titre, sous-titre, mots-clés App Store) parlent d'habitudes.
- [FOURNISSEUR, estimation, pas une mesure] « habit tracker » coûterait 1,50 à 3,00 $ le tap, une variante longue traîne 0,30 à 0,80 $. Raisonnement à partir de la demande, pas d'une mesure de CPT. — [Sonar, Apple Search Ads cost](https://trysonar.app/blog/apple-search-ads-cost)

### 3.3 CPT réalistes, États-Unis, Royaume-Uni, Canada, Australie

**[FOURNISSEUR] AppTweak** (publié le 19/08/2026, données 2025, médianes, résultats de recherche, toutes catégories) — [AppTweak, Apple Ads benchmarks 2026](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)

| | US | UK | Canada | Australie |
|---|---|---|---|---|
| CPT médian | 1,91 $ | 1,35 $ | 1,17 $ | 1,15 $ |
| CPI médian | 4,06 $ | 2,60 $ | 2,24 $ | 2,19 $ |
| TTR médian | 6,6 % | 7,2 % | 7,6 % | 7,8 % |
| CR médian | (n.d.) | 57 % | 56 % | 56 % |

- États-Unis par catégorie, 2025 :
  - **Health & Fitness** : CPT 1,68 $, CPI 3,77 $, CR 50,3 %, TTR 7,5 % ;
  - **Lifestyle** : CPT 1,18 $, CPI 2,62 $, CR 54,8 %, TTR 7,4 %.
- États-Unis par type de campagne (apps) :

  | Type | CPT | CPI | TTR | CR |
  |---|---|---|---|---|
  | Marque | 2,05 $ | 2,84 $ | 25,3 % | 73,5 % |
  | Générique | 2,75 $ | 5,31 $ | 8,5 % | 59,8 % |
  | Concurrent | 3,26 $ | 6,78 $ | 3,8 % | 50,1 % |
  | Discovery | 1,16 $ | 3,10 $ | 4,2 % | 44,5 % |

**[FOURNISSEUR] Adapty** (mis à jour le 13/07/2026, « 1M+ ad groups », apps à abonnement, CPA = coût par téléchargement) — [Adapty, Apple Ads benchmarks 2026](https://adapty.io/blog/apple-ads-benchmarks-2026/)

- **Par pays** :

  | Pays | CPT | CPA | Autres |
  |---|---|---|---|
  | US | 1,58 $ | 2,51 $ | TTR 9,0 % |
  | Royaume-Uni | 1,31 $ | 2,02 $ | TTR 9,0 %, CR 64,7 % |
  | Australie | 1,17 $ | 1,89 $ | TTR 8,7 %, CR 61,8 % |
  | Canada | 0,96 $ | 1,58 $ | TTR 8,6 %, CR 60,5 % |
- **Par niche** :

  | Niche | CPT | CR | CPA |
  |---|---|---|---|
  | « Health Tracker » | 1,25 $ | 66,0 % | 1,89 $ |
  | « Health & Fitness » | 1,64 $ | 54,2 % | 3,02 $ |
  | « Lifestyle » | 1,32 $ | 64,7 % | 2,04 $ |
- Installation vers achat payant, Health & Fitness, apps américaines de 100 000 à 500 000 installations : 7,80 %.

**[FOURNISSEUR] MobileAction** (données 2025) : la Grande-Bretagne serait le marché le plus cher, CPT 2,60 $ et CPA 4,53 $. Méthode différente, qui contredit les deux autres. — [MobileAction, Apple Ads 2026 Benchmark Report](https://www.mobileaction.co/report/apple-ads-2026-benchmark-report/executive-summary/)

**[ANECDOTE]** Matt Corey, développeur indépendant, 27/05/2025 :
- 10 $/jour sur Apple Ads ;
- CPC 1,59 $ et CPA 4,36 $ sur avril 2025 ;
- environ 75 impressions et 6 taps par jour ;
- pays non précisés.

« Apple Search Ads has always felt like a black hole, with expensive clicks, limited reach ». — [Matt Corey, Rethinking my indie app advertising](https://mattcorey.substack.com/p/rethinking-my-indie-app-advertising)

### 3.4 Quelle enchère pour avoir des impressions

- **Apple ne publie ni minimum ni prix de réserve.** Il mentionne seulement « the presence of a reserve price in a particular auction ». — [DOC] [Set and adjust bids](https://ads.apple.com/app-store/help/bids-and-budget/0062-set-and-adjust-bids)
- **Peu ou pas d'impressions : les leviers d'Apple** — [DOC] [Tips for solving performance issues](https://ads.apple.com/app-store/help/reporting/0007-tips-for-solving-performance-issues) :
  - garder l'audience par défaut ;
  - augmenter le `max CPT` (« Many developers raise it gradually while measuring results ») ;
  - suivre les recommandations d'enchères ;
  - vérifier que le `CPA cap` n'est pas trop bas ;
  - regarder la part d'impressions (`Impression Share`).
- **Repères** (déduction des médianes du §3.3) : un plafond nettement sous le CPT médian du pays laisse probablement peu d'impressions sur les termes génériques. Par exemple, moins d'environ 1 $ aux États-Unis sur « mood tracker » ou « habit tracker ».
- [FOURNISSEUR] « Bid too low and you get the opposite problem: the ad barely shows and you learn nothing. » — [Minimalist Screens](https://www.minimalistscreens.com/en/blog/apple-search-ads) (éditeur d'outil ASO)

### 3.5 Taux de tap et d'installation typiques

- **Chiffre d'Apple.** « delivering more than a 60 percent average conversion rate for ads at the top of search results ». — [DOC] [Search results](https://ads.apple.com/app-store/help/ad-placements/0082-search-results)
- **Chiffre d'Apple.** « 95% of downloads after an ad tap occur within a minute ». — [DOC] [ads.apple.com/app-store](https://ads.apple.com/app-store)
- **[FOURNISSEUR] AppTweak :**
  - TTR médian en résultats de recherche, mondial : 7,4 % ; 6,6 % à 7,8 % pour les quatre pays ;
  - CR médian : 56 % ; Health & Fitness aux États-Unis : 50,3 %.
- **[ANECDOTE, relayée par un éditeur d'outil, publications Reddit] Taux d'installation beaucoup plus bas chez de petites apps :**
  - « Finelly » (29/09/2026) : environ 200 $, 235 taps, 23 installations, soit environ 10 % ;
  - un jeu de rythme (24/11/2026) : 68,48 $, 67 taps, 6 installations, dépense surtout sur « broad category terms ». — [Minimalist Screens](https://www.minimalistscreens.com/en/blog/apple-search-ads)
- **Conséquence** (déduction) : une app avec peu de notes peut convertir bien en dessous des médianes. Le taux d'installation (CR) est l'indicateur à surveiller en premier.

---

## 4. Lire les résultats sans SDK

### 4.1 Ce que montre le tableau de bord

- **Où.** Tableaux `Campaigns`, `Ad Groups`, `Keywords` et `Search Terms`, colonnes choisies via « Edit columns ». — [DOC] [View Campaigns dashboard metrics](https://ads.apple.com/app-store/help/reporting/0024-view-campaigns-dashboard-metrics)
- **Métriques utiles** (définitions d'Apple et libellés français de l'aide) — [DOC] [Reporting options and definitions](https://ads.apple.com/app-store/help/reporting/0023-reporting-options-and-definitions) :

| Anglais | Français (aide) | Définition d'Apple |
|---|---|---|
| `Impressions` | `Impressions` | nombre d'affichages de l'annonce |
| `Taps` | `Touchers` | nombre de taps |
| `TTR` | `Taux de tap` | taps ÷ impressions |
| `Spend` | `Dépenses` | somme du coût des taps |
| `Avg CPT` | `CPT moyen` | coût moyen d'un tap |
| `Installs (Tap-Through)` | `Installations (Tap-through)` | « new downloads and redownloads from users who tapped on your ad within a 30-day window » |
| `New Downloads (Tap-Through)` | `Nouveaux téléchargements (Tap-through)` | premiers téléchargements après un tap, fenêtre de 30 jours |
| `Redownloads (Tap-Through)` | `Retéléchargements (Tap-through)` | retéléchargements après un tap, 30 jours |
| `Installs (View-Through)` | `Installations (View-Through)` | après une simple vue, sans tap, « within a one-day window » |
| `CR (Tap-Through)` | `Taux de conversion (Tap-Through)` | installations après tap ÷ taps |
| `Avg CPA (Tap-Through)` | `CPA moy. (Tap-Through)` | dépense ÷ installations après tap |
| `Avg CPA (Total)` | `CPA moy. (Total)` | dépense ÷ installations après tap ou vue |

- **Mots-clés et termes recherchés.** `Match Source` indique si l'impression vient de `Search Match` ou d'un mot-clé. `Search Popularity` va de 1 à 5. `% Low Volume Impressions` donne la part des impressions regroupées sous « (Low volume terms) ». — [DOC] (même page)
- **Revenus et abonnements : rien dans Apple Ads sans SDK.** L'API AdServices demande du code dans l'app ; elle est hors sujet ici. — [DOC] [Measuring ad performance](https://ads.apple.com/app-store/help/attribution/0028-measuring-ad-performance)

### 4.2 Fenêtres d'attribution et délais

- **Fenêtres.** « The attribution window for Apple Ads is 30 days » après un tap ; un jour après une vue. — [DOC] [Glossary](https://ads.apple.com/app-store/help-glossary)
- **Délai des données.** « It may take 24–48 hours for performance data to gather once a new campaign is activated, so we recommend letting your campaign run for several days before making major changes. » — [DOC] [Tips for solving performance issues](https://ads.apple.com/app-store/help/reporting/0007-tips-for-solving-performance-issues)
- **Période affichée par défaut.** Le tableau `Campaigns` montre par défaut « the last seven days, which excludes the current day ». Il faut changer la plage de dates pour voir le jour en cours. — [DOC] (même page)
- **Fuseau.** Tableaux de bord dans le fuseau du compte, facturation en UTC. Le pied de page des campagnes permet de passer en UTC. — [DOC] [Understand the billing cycle](https://ads.apple.com/app-store/help/billing/0040-understand-the-billing-cycle)
- **Conséquence** (déduction) : comme 95 % des téléchargements après tap ont lieu dans la minute, les installations d'un jour sont presque complètes dès que les données sont remontées (24–48 h). Les derniers jours d'un relevé restent toutefois à recompter.

### 4.3 Côté App Store Connect

- **Pas de distinction payant / organique en recherche.** La source `App Store search` « Includes views and downloads from ads that appear in App Store search results ». On ne peut donc comparer que l'avant et le pendant, par territoire. — [DOC] [App Store Connect Analytics, Acquisition](https://developer.apple.com/help/app-store-connect-analytics/acquisition/acquisition)
- **Chemin :** `Apps` › l'app › `Analytics` › `Acquisition` › `Sources`, puis filtrer par territoire. — [DOC] (même page)
- **Une page produit personnalisée réservée à Apple Ads peut servir de mesure de substitution** — [DOC] [App Store Connect Analytics, Custom Product Pages](https://developer.apple.com/help/app-store-connect-analytics/acquisition/custom-product-pages) :
  - App Store Connect affiche pour chaque page personnalisée « product page views, downloads, and conversion rate, along with downstream metrics like subscription performance and sales », dont un graphique `Proceeds` ;
  - « Data for a particular Custom Product Page will appear once it receives at least five first-time downloads » ;
  - chemin : `Analytics` › `Acquisition` › `Product Pages`.
- **Conséquence** (déduction) : si cette page n'est utilisée que comme destination de l'annonce, ses revenus approchent ceux générés par la publicité. Elle ne doit pas être utilisée ailleurs : pas de lien, pas d'affectation à des mots-clés organiques.

### 4.4 Quoi regarder à J+3 et J+7

**Proposition** (synthèse des conseils d'Apple ci-dessus, pas une règle d'Apple). Lire le matin suivant, à cause du délai de 24–48 h.

- **À J+3** (environ 20 € dépensés) :
  1. Statut de chaque campagne et groupe : `Running`, pas `On Hold`.
  2. Par mot-clé : impressions. Si un mot-clé a 0 impression :
     - comparer l'enchère à l'enchère recommandée ;
     - monter de 20 % ;
     - le laisser s'il a une `Search Popularity` de 1, car il ne coûte rien.
  3. Taux de tap (TTR) par mot-clé ayant au moins environ 100 impressions. S'il est sous environ 3 %, le terme n'est pas pertinent ou la fiche n'attire pas : baisser l'enchère ou mettre en pause.
  4. Onglet `Search Terms` : ajouter en négatif les variantes hors sujet.
- **À J+7** (environ 50 €) :
  1. Taux d'installation (`CR (Tap-Through)`) par campagne. S'il est sous environ 30 %, le problème vient de la fiche, pas des enchères : ne pas monter les enchères.
  2. `Avg CPA (Tap-Through)` par pays (via `Charts` ou `Insights` › « Country or Region ») et par mot-clé.
  3. Déplacer le budget quotidien vers la campagne au CPA le plus bas.
  4. `New Downloads` contre `Redownloads`.
  5. App Store Connect : téléchargements `App Store search` des quatre territoires, à comparer aux trois semaines précédentes.

### 4.5 Règles d'arrêt ou d'ajustement pour 150 €

**Proposition** (synthèse, pas une règle d'Apple). Fixer d'abord un CPA cible, par exemple les revenus moyens par premier téléchargement observés dans App Store Connect sur ces territoires.

- **Mot-clé à mettre en pause :** dépense supérieure ou égale à deux fois le CPA cible sans aucune installation.
- **Tout arrêter et garder le reste du budget :** après 7 jours et environ 50 €, CPA moyen supérieur à deux fois la cible et pas d'amélioration 3 jours après une baisse d'enchères de 20 %.
- **Monter l'enchère d'un mot-clé de 10–20 % :** CPA sous la cible avec peu d'impressions, comme le suggère Apple.
- **Ne jamais :** passer en large, activer `Search Match` ou augmenter le budget pendant le test.

---

## 5. Pièges signalés

1. **`Search Match` activé par défaut** dans les groupes `Manage Bids`. Il faut le couper explicitement. — [DOC] [Understand Search Match](https://ads.apple.com/app-store/help/campaigns/0006-understand-search-match) ; [ANECDOTE] Indie Hackers (§2.6)
2. **Mots-clés en large par défaut**, et type non modifiable après enregistrement. — [DOC] [Add and manage keywords](https://ads.apple.com/app-store/help/keywords/0014-add-and-manage-keywords)
3. **Dépense surtout en termes larges :** jeu de rythme, 6 installations pour 68 $. — [ANECDOTE relayée] §3.5
4. **Enchère trop basse, zéro impression, et pertinence.** Une app jugée non pertinente n'a aucune impression, quelle que soit l'enchère. — [DOC] §3.4, [Search results](https://ads.apple.com/app-store/help/ad-placements/0082-search-results)
5. **Mots-clés à faible volume :** termes masqués sous « (Low volume terms) » sous 10 impressions par jour et par groupe ; recommandations absentes faute d'activité. — [DOC] [Glossary](https://ads.apple.com/app-store/help-glossary), [Review recommendations](https://ads.apple.com/app-store/help/recommendations/0055-review-recommendations)
6. **Rythme de dépense :** le budget quotidien est une moyenne ; certains jours le dépassent. Seule une date de fin plafonne le total. — [DOC] [Manage budgets](https://ads.apple.com/app-store/help/bids-and-budget/0016-manage-budgets)
7. **Campagnes en attente** (« On Hold ») pour carte refusée, absence de paiement, date de fin, ou informations fiscales non vérifiées. — [DOC] §1.5 ; [ANECDOTE] §1.7
8. **Délai de revue :** pas de revue décrite pour l'annonce par défaut en recherche ; « App Pending Review » d'environ 4 h. Les pages produit personnalisées passent par la revue App Store Connect. — [DOC] / [ANECDOTE] §1.7
9. **Champs fiscaux :**
   - le nom légal doit correspondre au numéro de TVA ;
   - la TVA s'ajoute au budget si aucun numéro valide n'est fourni ;
   - le crédit ne paie pas la taxe.

   — [DOC] / [ANECDOTE] §1.6–1.7
10. **Devise et fuseau horaire définitifs.** — [DOC] §1.4
11. **Promotion Basic oubliée qui continue de facturer.** — [DOC] §1.3
12. **Saisonnalité autour du Nouvel An :**
    - [FOURNISSEUR] AppTweak (États-Unis, 2025, toutes catégories, CPT comparé à la moyenne annuelle de chaque annonceur) :

      | Type de campagne | Décembre | Janvier |
      |---|---|---|
      | Générique | +8,4 % | −10,3 % |
      | Concurrent | +6,0 % | −9,0 % |
      | Discovery | +5,7 % | −10,0 % |
      | Marque | −8,7 % | −11,8 % |

      — [AppTweak](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)
    - [DOC] Apple décrit lui-même « the annual New Year's resolution spike in the Health & Fitness category » (étude de cas Calz). — [Apple Ads, Calz success story](https://ads.apple.com/app-store/success-stories/calz-calorie-counter-ai)
    - Aucun chiffre de CPT propre à la catégorie en janvier n'a été trouvé. La demande monte, la concurrence sur « habit tracker » probablement aussi. Voir « Non vérifié ».
13. **Position basse :** avec les annonces supplémentaires, une enchère modeste vise probablement la position basse, dont Apple ne publie pas le taux de conversion. — [DOC] / [FOURNISSEUR] §2.12
14. **Peu de notes :** un taux d'installation très inférieur aux médianes est fréquent chez les petites apps. — [ANECDOTE relayée] §3.5

---

## 6. Proposition de réglages pour ce cas

Synthèse à partir des faits ci-dessus. Les chiffres sont des points de départ, à confronter aux enchères suggérées affichées par Apple au moment de la création.

### 6.1 Compte

- Advanced, depuis https://ui.ads.apple.com/.
- Connexion avec le compte Apple titulaire d'App Store Connect.
- Réglages :
  - devise EUR ;
  - fuseau Europe/Paris ;
  - agent : No ;
  - `Business entity` : No ;
  - `Legal entity name` exact ;
  - numéro de TVA selon le choix validé côté comptable ;
  - carte Visa, Mastercard ou Amex, pas prépayée.
- Vérifier que le crédit de 100 USD apparaît sous `Billing` › `Promo Credit`.

### 6.2 Deux campagnes en résultats de recherche (`Search results`), stratégie `Manage Bids`

| | Campagne « US » | Campagne « UK-CA-AU » |
|---|---|---|
| Pays | États-Unis | Royaume-Uni, Canada, Australie |
| Budget quotidien | 3,50 € | 3,50 € |
| Dates | 26/12/2026 00:00 → 15/01/2027 23:59 | idem |
| Plafond théorique | 73,50 € | 73,50 € |
| `Default Max CPT Bid` de départ | 1,50 € | 1,00 € |
| Enchère maximale tolérée après hausses | 2,20 € | 1,60 € |

Le plafond théorique se calcule sur 21 jours, ce qui donne **147 € au total**.

- **Pourquoi ces enchères.** Elles sont proches des CPT médians des fournisseurs : US 1,58 à 1,91 $ et Health & Fitness US 1,68 $ ; UK, CA et AU entre 0,96 et 1,35 $. Les deux enchères restent sous leur budget quotidien, comme Apple l'exige.
- **Groupe d'annonces unique « Exact » par campagne :**
  - `Search Match` désactivé ;
  - audience par défaut, iPhone et iPad ;
  - pas de `CPA cap` ;
  - annonce par défaut.
- **Mots-clés, tous en exact, entre crochets :**
  - [year in pixels] : enchère par défaut + 20 %, le terme le plus spécifique ;
  - [mood tracker]
  - [habit tracker] : seulement si les métadonnées parlent d'habitudes ;
  - [mood journal]
  - [mood diary]
  - [daily mood tracker]
  - [pixel journal]
  - [mood calendar]
  - [emotion tracker]

  Ne pas mettre « pixels » seul, trop ambigu (pixel art, appareils photo, jeux).
- **Mots-clés négatifs.** En large au niveau de la campagne, pour couper les variantes « proches » que l'exact peut accepter : kids, baby, period, pregnancy, art, game, wallpaper, camera. À compléter depuis `Search Terms` à J+3.
- **Variante « une seule campagne »** si l'on veut faire au plus simple : les quatre pays, 7 €/jour, enchère 1,20 €. Les États-Unis auront alors probablement peu d'impressions.
- **Effet du crédit de 100 USD** s'il est appliqué : soit garder 147 € de dépenses pour un débours d'environ 50–60 € plus la TVA éventuelle, soit porter le budget à environ 5,50 € par campagne pour un débours proche de 150 €. Décider à J+7, pas avant.
- **Facultatif, pour mesurer les revenus sans SDK :** une page produit personnalisée en anglais réservée à Apple Ads, utilisée comme variante d'annonce dans les deux groupes. Elle doit être créée et approuvée avant le 26/12 : prévoir la revue pendant les fêtes.

---

## Non vérifié

- **Libellés exacts de l'interface en décembre 2026.** Les libellés ci-dessus viennent de l'aide d'Apple, anglaise et française, pas de captures d'écran. En particulier :
  - le nom et l'affichage de la fourchette d'« enchère suggérée » à côté de chaque mot-clé ;
  - l'option présélectionnée entre `Maximize Conversions` et `Manage Bids` dans l'écran de création.
- **Le champ `Country or region` du compte est-il modifiable après création ?** L'aide ne cite comme définitifs que la devise et le fuseau.
- **Crédit de 100 USD :**
  - montant exact en euros au taux Apple du jour ;
  - date d'expiration, s'il y en a une : aucune n'est publiée ;
  - répartition entre les entités Apple qui facturent ;
  - traitement de la TVA sur la part couverte par le crédit ;
  - la page d'éligibilité en vigueur au 12/10/2026 ne mentionne que les offres Maps.
- **TVA côté français :** la bonne option pour une micro-entreprise en franchise en base (fournir ou non un numéro de TVA intracommunautaire, autoliquidation) n'a pas été vérifiée. À confirmer avec un comptable.
- **Vérification des numéros de TVA européens par Apple Ads** (VIES ?) et risque de blocage en cas d'écart de nom : seule une anecdote indienne a été trouvée.
- **Délai réel entre la création du compte et la première impression :** seule l'anecdote « App Pending Review » d'environ 4 h a été trouvée. Pas de chiffre officiel.
- **Effet exact du type de client `New users` sur les personnes ayant désactivé les publicités personnalisées.** L'aide d'Apple se contredit en partie. Elles semblent encore voir l'annonce, d'où des retéléchargements, alors qu'une autre phrase dit que les audiences modifiées les excluent.
- **Nombre d'annonces par recherche depuis mars 2026 :** Apple ne publie pas de chiffre ; « deux » vient d'AppTweak. Taux de conversion des positions basses inconnu.
- **Popularité et CPT par mot-clé pour « year in pixels », « mood tracker », « habit tracker », « mood journal », « pixel journal », « daily mood tracker », « mood diary » :** aucune donnée publique fiable. À lire dans l'interface (`Search Popularity` 1–5, enchères recommandées) au moment de la création.
- **CPT par catégorie pour le Royaume-Uni, le Canada et l'Australie** (Health & Fitness, Lifestyle) : seulement des chiffres pour les États-Unis ou tous pays confondus, et les fournisseurs se contredisent (MobileAction place la Grande-Bretagne au-dessus des États-Unis).
- **Hausse du CPT propre à Health & Fitness au Nouvel An :** la demande est documentée par Apple ; aucun chiffre de coût n'a été trouvé.
- **Répertoire DSA :**
  - absence de champ « payeur » dans l'interface publique (l'API de mars 2025 n'en a pas) ;
  - non-inclusion des campagnes diffusées hors UE (déduction, pas d'énoncé explicite d'Apple).
- **Récits indépendants :**
  - le témoignage Indie Hackers (§2.6) n'a été lu que dans un extrait de moteur de recherche (page en 403) ;
  - les récits Reddit (§3.5) et celui de Jeremy Provost (§2.12) n'ont été lus que via des éditeurs d'outils, pas à la source.
- **Calendrier de revue App Store Connect pendant les fêtes 2026** (si l'on crée une page produit personnalisée) : non vérifié.
