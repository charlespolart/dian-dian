# Premium sans compte (chantier 9, lot 4) — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Un achat fait sans compte est rattaché au compte invisible et n'est jamais perdu ; le serveur, seul à éteindre Premium, vérifie auprès de RevenueCat qui porte quel achat (achat, restauration, transfert, remboursement) ; un achat qui change de compte, prend fin ou se double le dit ; les trackers d'un compte invisible qui a porté l'achat se reprennent par lui (cas 37 à 41) ; les comptes invisibles abandonnés s'effacent (cas 61, 62).

**Architecture:** Un client RevenueCat côté serveur (API v2, clé secrète) et une fonction de **réconciliation** par compte : elle demande à RevenueCat ce que ce compte porte, met nos lignes d'achat d'accord, retient quels comptes invisibles ont porté chaque achat, et dit ce qui a changé (gagné, déplacé, fini, en double, offre de reprise). L'app l'appelle après un achat, une restauration et une arrivée sans geste ; le webhook l'appelle sur un transfert et un remboursement. L'app s'identifie toujours auprès de RevenueCat sous l'identifiant du compte (jamais anonyme) ; le « oui » du SDK allume Premium à titre provisoire, seul le serveur l'éteint.

**Tech Stack:** Backend Node 22 / Express 4 / drizzle 0.45 / PostgreSQL 16, API REST v2 de RevenueCat (`https://api.revenuecat.com/v2`, `Authorization: Bearer`). App Flutter 3.47.5, `purchases_flutter` 10 ; aucun paquet nouveau.

**Spec:** `docs/superpowers/specs/2026-11-25-account-later-design.md` — cas 12, 13, 25, 26, 27 à 47, 49, 61, 62 ; règles « Premium », « Reprendre », « Limite gratuite » ; « À vérifier pendant la construction » (RevenueCat). Découpage : `docs/superpowers/plans/2026-11-27-account-later.md` (lots 1 à 3 fusionnés, le dernier le 2026-11-30). Points ouverts : `docs/PRICING.md` « Trouvé pendant le chantier 0 », `docs/REGISTRE.md` (client RevenueCat jamais effacé), `docs/FABLE.md` (réglages RevenueCat).

## Global Constraints

- Branche `feat/account-later`, partie de `master` (`146d896`). Pas de release.
- **Seul le serveur éteint Premium.** Le « oui » du SDK allume Premium à titre provisoire (cas 29) ; son « non » n'éteint rien. Un geste refusé pendant ce temps répond « Votre achat est en cours de validation. Réessayez dans un instant. », jamais un geste annulé sans un mot.
- **Jamais de client RevenueCat anonyme** : le SDK n'est configuré qu'une fois un compte connu, sous son identifiant ; se déconnecter ne repasse jamais en anonyme. Rien ne s'achète depuis l'écran d'accueil.
- **Personne ne redevient gratuit en payant** : une vérification ne retire jamais un achat que la trace d'absorption explique (`deleted_accounts.merged_into`), ni sur une réponse incomplète de RevenueCat (erreur, délai) : elle ne change alors rien.
- **La clé RevenueCat** (`REVENUECAT_API_KEY`, `REVENUECAT_PROJECT_ID`) ne quitte jamais le serveur ; absente, le serveur garde le comportement d'aujourd'hui (webhook seul) et le dit une fois au démarrage. La clé est en lecture et écriture sur « Customer information » (Charles, 2026-11-30) : les transferts demandés par le serveur (cas 25, 44) et l'effacement du client RevenueCat sont faits par le serveur ; leur repli (spec, « Si l'une de ces vérifications échoue ») ne sert que si RevenueCat refuse ou ne répond pas.
- **Rien n'est effacé d'un compte en usage** : les effacements automatiques ne touchent que des comptes invisibles non rouverts depuis 12 mois (30 jours sans aucun point), jamais tant qu'un achat qu'ils ont porté est en cours.
- VIP : jamais lu, jamais posé (Charles, 2026-11-30).
- Textes de la spec mot pour mot en français, quatre langues ; registre et politique pour toute table, donnée ou destinataire nouveaux ; jamais `dart format` ; migrations générées ; changelogs sous « Unreleased » ; après chaque tâche, toutes les suites (backend unitaires, smoke avec `OAUTH_TEST_TOKENS=on` et `REVENUECAT_STUB=on`, `sync-scenarios.ts`, app `flutter analyze && flutter test`, `integration/backend_e2e_test.dart`).

## Choix de Fable (laissés au constructeur par la spec)

1. **Le client RevenueCat** (`backend/src/lib/revenuecat.ts`) : `holdings(customerId)` (abonnements et achats à vie du client qui donnent accès : identifiant RevenueCat `id`, store, produit du store, fin de période ou rien, `ownership`, environnement), `holderOf(storeIdentifier)` (recherche par identifiant de transaction passé ou présent : `GET /subscriptions?store_subscription_identifier=`, puis `GET /purchases?store_purchase_identifier=` ; le client qui le porte, ou personne), `transfer(from, to)` (`POST /customers/{from}/actions/transfer`), `deleteCustomer(id)`. Délai de 5 secondes, une erreur ou un 429 = « RevenueCat n'a pas répondu » (rien ne change). Pour les essais, `REVENUECAT_STUB=on` remplace RevenueCat par une mémoire que le smoke règle par `POST /api/test/revenuecat` (refusé en production, comme `OAUTH_TEST_TOKENS`).
2. **Ce que le serveur retient d'un achat** (migration) : `subscriptions` gagne `rc_id` (l'identifiant RevenueCat de l'abonnement ou de l'achat, unique quand connu), `ownership` (`purchased` ou partagé en famille), `bought_by` (le compte sous lequel il a été fait) et `bought_session_id` (la session qui l'a signalé la première, pour le cas 44), `ended_at`. Une table `purchase_carriers {subscription_id, user_id, since}` retient les **comptes invisibles** qui l'ont porté ; une ligne part quand ce compte reçoit une identité ou est effacé. Les lignes d'achat d'un compte supprimé partent avec lui comme aujourd'hui : RevenueCat garde l'achat, une restauration le refait.
3. **La réconciliation** (`backend/src/lib/purchases.ts`, `reconcile(userId, {path})`) : `holdings(userId)` chez RevenueCat ; chaque article qui donne accès est rattaché à ce compte (ligne trouvée par `rc_id`, sinon par recherche de son identifiant, sinon créée) ; chacune de nos lignes actives de ce compte absente de RevenueCat est cherchée par `holderOf` : portée par un autre de nos comptes → déplacée (et ce compte prévenu, cas 43/44), par un compte absorbé dans celui-ci → gardée, par personne → finie (cas 47). Rend `{premium, gained, moved: [{to: 'invisible'|'attached'}], ended, double?, offer?}`. Une seule transaction par compte (verrou de la ligne `users`), et rien sur une réponse incomplète.
4. **Quand le serveur réconcilie** : `POST /api/purchase/verify {path: 'purchase'|'restore'|'arrival'}` (l'app, après un achat, une restauration, et quand le SDK annonce un achat que le serveur n'a pas — cas 31) ; le webhook sur `TRANSFER` (les deux comptes nommés, puis seulement les achats que RevenueCat leur donne, plus « tous les achats » d'un compte), sur une `CANCELLATION` de remboursement (`cancel_reason` `CUSTOMER_SUPPORT`) et sur un `PRODUCT_CHANGE` (le produit vient de `new_product_id`). Les autres événements gardent le chemin d'aujourd'hui.
5. **Les messages d'un compte qui gagne, perd ou finit Premium** passent par `account_notices` (lot 3) : `premium_moved {to}` (cas 43, 44, avec `canTakeBack`), `premium_ended {at, refunded}` (cas 47), `purchase_taken {}` sur le compte d'origine d'une reprise (cas 40) ; poussés en direct (`notifySync` + `premium` sur le canal) et relus au retour au premier plan (cas 49). Le profil et la lecture de synchro portent `premium` comme aujourd'hui, plus `premiumProvisional: false` (pour l'app : le serveur a parlé).
6. **L'offre de reprise** (cas 37 à 41) : cherchée à chaque réconciliation qui trouve un achat en cours sur le compte, sauf par « Reprendre mon Premium » et pour un achat partagé en famille ; ses comptes d'origine = les `purchase_carriers` des achats portés, autres que ce compte, existants et toujours invisibles. Gardée dans `purchase_offers {user_id, origin_user_id, made_at, declined_at, origin_attached_at}` (suit le compte quand il est attaché ou absorbé ; part avec le compte d'origine). `GET /api/purchase/offer` (trackers et points proposés — la règle des doubles de `joinAccounts.ts`, deux identiques entre eux comptés une fois — noms déjà présents, date limite quand l'achat d'origine a pris fin), `POST /api/purchase/take-back {requestId}` (copie, nouveaux identifiants, à la suite, tout ou rien, rejouable), `POST /api/purchase/offer/decline`. Message aux autres téléphones : la notice `trackers_added` du lot 3.
7. **« Reprendre mon Premium »** (cas 44) : `POST /api/purchase/take-back-premium` ; permis quand le compte a fait l'achat (`bought_by` est ce compte, ou un compte invisible devenu ou absorbé par lui depuis la session qui avait signalé l'achat) ; le serveur demande le transfert à RevenueCat depuis le porteur actuel, puis réconcilie sans chercher d'offre. Sans droit d'écriture : la phrase de repli.
8. **Rejoindre avec un achat** (cas 25, 26) : la jonction (lot 3) déplace déjà nos lignes ; après le commit, le serveur demande le transfert RevenueCat du compte absorbé vers celui qui reste (repli : l'app synchronise ses achats sous le nouveau compte) ; la réponse de la jonction et la réconciliation disent `double {store, product, cancelUrl}` quand le compte a deux achats en cours (celui de trop : l'abonnement face à un achat à vie ; entre deux abonnements, celui qui se renouvelle le plus tôt ; rien pour deux achats à vie).
9. **Effacements automatiques** (cas 61, 62) : purge quotidienne (`lib/retention.ts`) des comptes invisibles dont le plus tardif de « dernier contact » et « fin du dernier achat porté » a plus de 12 mois (30 jours sans aucun point), jamais avec un achat porté en cours (sur lui ou ailleurs) ; gardés dans `deleted_accounts` avec la raison `purged` ; `/key` et le renouvellement répondent `purged` (copie gardée sur le téléphone : son retour vers le serveur est au lot 5). Mesure : `account.purged`.
10. **Le client RevenueCat d'un compte supprimé** est effacé après la suppression (meilleur effort, journalisé) ; comble l'écart du registre. Sans droit d'écriture : l'écart reste, dit au registre.
11. **L'app et RevenueCat** : `PurchaseService.identify(userId)` configure le SDK sous cet identifiant la première fois, puis `logIn` ; jamais `logOut` (le SDK reste sur le dernier compte, rien ne s'achète hors session) ; après un achat, une restauration, une arrivée sans geste (le SDK annonce l'accès alors que le serveur ne l'a pas) : `verify`. `PremiumProvider` : le serveur décide ; le SDK peut seulement allumer à titre provisoire jusqu'à la réponse ; un refus `tracker_limit`/`locked` pendant ce temps dit le message de validation.
12. **Les écrans** : l'écran plein du cas 12 (une fois par achat, retenu par son `rc_id`), la ligne du cas 13 en haut de la liste, les réponses de restauration 31 à 36, l'offre (37) et sa ligne dans les réglages (39), les messages 40, 43, 44 (avec « Reprendre mon Premium » ou la phrase), 47 (et sa suite pour un compte invisible), 26.

## Review Focus

1. **Personne ne perd ce qu'il a payé** : un achat fait sans compte, à vie compris, arrive sur le compte invisible ; une erreur de RevenueCat ne retire rien ; un compte absorbé garde son achat chez nous tant que RevenueCat n'a pas suivi ; un remboursement éteint Premium.
2. **Premium ne se multiplie pas** : un achat est sur un seul compte ; restauré ailleurs, il quitte l'autre, qui le dit (43, 44) ; « Reprendre mon Premium » n'est offert qu'au compte qui l'a fait.
3. **La reprise ne copie que ce qu'elle doit** : jamais pour un achat partagé en famille, ni depuis un compte d'origine qui a reçu une identité ; les doubles écartés ; rejouée, elle ne copie pas deux fois.
4. **Les effacements automatiques** ne touchent jamais un compte en usage, ni celui qui paie ou a payé il y a moins de 12 mois, ni un compte attaché.
5. **L'app ne s'éteint jamais seule** : ni à la déconnexion, ni au passage d'un compte à un autre, ni sur un « non » du SDK.

---

### Task 1: Le client RevenueCat et son double (serveur)

**Files:**
- Create: `backend/src/lib/revenuecat.ts`, `backend/src/lib/revenuecatStub.ts`, `backend/scripts/rc-probe.ts` (lit, avec la vraie clé, la forme des réponses d'un client de test et l'affiche sans données personnelles)
- Modify: `backend/src/lib/env.ts` (`REVENUECAT_API_KEY` ; `REVENUECAT_PROJECT_ID`, par défaut `projf19b75b4`, le projet de Charles — pas un secret, donc rien à poser sur le VPS ; `REVENUECAT_STUB`), `backend/src/index.ts` (`/api/test/revenuecat`, hors production)
- Test: `backend/src/lib/revenuecat.test.ts` (lecture des réponses : abonnement, achat à vie, partagé en famille, bac à sable ; erreurs et 429 = pas de réponse)

**Interfaces:**
- Produces: `holdings(id) → {ok: true, items: Holding[]} | {ok: false}`, `holderOf(storeId) → {ok: true, customerId: string | null} | {ok: false}`, `transfer(from, to) → 'done' | 'forbidden' | 'failed'`, `deleteCustomer(id) → 'done' | 'forbidden' | 'failed'` ; `Holding = {rcId, kind: 'subscription'|'purchase', store, productStoreId, endsAt: Date | null, familyShared: boolean, sandbox: boolean}`.

- [ ] **Step 1: Tests d'abord, écrire, verts ; `rc-probe.ts` lancé avec la clé de Charles (lecture seule), formes notées au registre d'exécution ; commit.**

### Task 2: Ce que le serveur retient d'un achat, et la réconciliation (serveur)

**Files:**
- Modify: `backend/src/db/schema.ts` (`subscriptions.rc_id`, `ownership`, `bought_by`, `bought_session_id`, `ended_at` ; `purchase_carriers`), `backend/src/lib/premium.ts`
- Create: `backend/src/lib/purchases.ts` (`reconcile`, `doubleOf`, les décisions pures)
- Test: `backend/src/lib/purchases.test.ts` (les décisions : rattacher, déplacer, garder par absorption, finir, ne rien faire sur une réponse incomplète, le double), `backend/scripts/smoke.ts` (avec le double de RevenueCat)

**Interfaces:**
- Produces: `reconcile(userId, {path, sessionId?}) → {premium, gained, moved, ended, double, offer}` ; `purchase_carriers` alimentée quand un compte invisible porte un achat.

- [ ] **Step 1: Tests d'abord, écrire, verts, registre, commit.**

### Task 3: Vérifier, et le webhook qui s'en sert (serveur)

**Files:**
- Modify: `backend/src/routes/purchase.ts` (`POST /verify`, webhook `TRANSFER`, remboursement, `PRODUCT_CHANGE`), `backend/src/lib/rcEvent.ts`, `backend/src/routes/sync.ts` et le profil (`premium`), les notices `premium_moved` / `premium_ended`, le canal (`premium`)
- Test: `backend/src/lib/rcEvent.test.ts`, `backend/scripts/smoke.ts` (achat à vie sans compte qui arrive, restauration qui déplace et prévient, remboursement, transfert ne déplaçant que ce que RevenueCat dit), `backend/scripts/sync-scenarios.ts` (Premium perdu puis repris pendant qu'un téléphone écrit)

- [ ] **Step 1: Tests d'abord, écrire, verts, commit.**

### Task 4: Rejoindre avec un achat, « Reprendre mon Premium », le client effacé (serveur)

**Files:**
- Modify: `backend/src/routes/auth.ts` (jonction : transfert RevenueCat après le commit, `double` ; rattachement et jonction : `purchase_carriers` et `bought_by` suivent ou partent), `backend/src/routes/purchase.ts` (`POST /take-back-premium`), suppression de compte (`deleteCustomer`)
- Test: `backend/scripts/smoke.ts`

- [ ] **Step 1: Tests d'abord, écrire, verts, commit.**

### Task 5: Reprendre ses trackers par l'achat (serveur)

**Files:**
- Modify: `backend/src/db/schema.ts` (`purchase_offers`), `backend/src/lib/joinAccounts.ts` (la règle des doubles partagée, la copie), `backend/src/routes/purchase.ts` (`GET /offer`, `POST /take-back`, `POST /offer/decline`), la notice `purchase_taken`
- Test: `backend/src/lib/joinAccounts.test.ts` (doubles entre comptes d'origine), `backend/scripts/smoke.ts`

- [ ] **Step 1: Tests d'abord, écrire, verts, registre, commit.**

### Task 6: Les effacements automatiques et la mesure (serveur)

**Files:**
- Modify: `backend/src/lib/retention.ts`, `backend/src/routes/auth.ts` (`purged`), `backend/src/lib/accountCounts.ts` (`account.purged`, `purchase.*`), `backend/scripts/prod-accounts.sql`
- Test: `backend/src/lib/retention.test.ts` (qui part, qui reste), `backend/scripts/smoke.ts`

- [ ] **Step 1: Tests d'abord, écrire, verts, registre, commit.**

### Task 7: L'app et RevenueCat, et Premium décidé par le serveur (app)

**Files:**
- Modify: `flutter_app/lib/services/purchase_service.dart`, `flutter_app/lib/providers/premium_provider.dart`, `flutter_app/lib/main.dart`, `flutter_app/lib/services/api_service.dart` (`verify`), `flutter_app/lib/widgets/sync_outcomes_dialog.dart` (le message de validation)
- Test: `flutter_app/test/premium_provider_test.dart`, `flutter_app/test/purchase_service_test.dart` (identité, jamais anonyme, avec un faux SDK)

- [ ] **Step 1: Tests d'abord, écrire, verts, commit.**

### Task 8: Les écrans et les messages (app)

**Files:**
- Create: `flutter_app/lib/screens/after_purchase_screen.dart`, `flutter_app/lib/screens/take_back_offer_screen.dart`
- Modify: `flutter_app/lib/widgets/custom_paywall_dialog.dart`, `premium_gate_dialog.dart`, `account_section.dart` (restauration, ligne de l'offre), `flutter_app/lib/screens/page_list_screen.dart` (ligne du cas 13), `main.dart` (les notices), `language_provider.dart`
- Test: `flutter_app/test/after_purchase_test.dart`, `take_back_offer_test.dart`, `settings_account_test.dart`, `restore_messages_test.dart`, simulateur iOS (ce qui ne demande pas d'achat réel)

- [ ] **Step 1: Tests d'abord, écrire, verts, commit.**

### Task 9: La politique, les documents, la relecture, la fusion

- [ ] **Step 1: Smoke d'abord** (les phrases nouvelles de la politique : RevenueCat interrogé par le serveur, la mémoire des comptes qui ont porté un achat, la reprise, les effacements à 12 mois et 30 jours, le client RevenueCat effacé), puis la politique, le registre, les changelogs, `docs/PRICING.md` (points du chantier 0 réglés), `docs/FABLE.md` (essais en bac à sable du lot 4).
- [ ] **Step 2: Relecture neuve de toute la branche, tout corrigé (mineurs compris), fusion dans master, push.**

## Hors du lot 4

- Le retour vers le serveur de la copie d'un compte effacé (cas 61, « elle repart vers le serveur ») : lot 5 (copies restaurées).
- Les essais en bac à sable (achat, restauration, transfert, partage familial, remboursement, Android sans geste) : à la fin de la release, avec les autres essais de Charles ; la liste dans `docs/FABLE.md`.
- La pop-up Premium occasionnelle et le paywall lui-même : chantiers 6 et 2.
