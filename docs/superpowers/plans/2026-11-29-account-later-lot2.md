# L'e-mail par code (chantier 9, lot 2) — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** « Continuer avec un e-mail » ne distingue plus créer et se connecter : l'adresse reçoit un code, le code ouvre le compte ou le crée ; le mot de passe devient une option, au format et sous une limite par compte ; Apple ou Google ne se relient plus d'office à un compte de même adresse ; l'adresse d'un compte se change en prouvant les deux ; et plus aucun compte ne se crée sans adresse prouvée, quelle que soit la version de l'app.

**Architecture:** Une table de codes par adresse (6 chiffres, 10 minutes, 5 essais, hachés) remplace celle de « mot de passe oublié » ; deux routes (`/api/auth/email/code`, `/api/auth/email/verify`) font tout le parcours, les routes de l'app 1.4.0 (`/forgot-password`, `/reset-password`) restent et passent par la même table, `/register` se ferme. Une session garde la date de la dernière preuve par code (`sessions.proved_at`) : poser, changer ou retirer un mot de passe, renier un mot de passe inconnu, changer d'adresse demandent une preuve récente. Côté app, un parcours unique (adresse → code → dedans) remplace les écrans de connexion, d'inscription et de mot de passe oublié.

**Tech Stack:** Backend Node 22 / Express 4 / drizzle 0.45 / PostgreSQL 16, Resend (déjà là). App Flutter 3.47.5 ; aucun paquet nouveau.

**Spec:** `docs/superpowers/specs/2026-11-25-account-later-design.md` — cas 70 à 78, 23, 24 ; règles « Identité » ; « Ce que cela touche » (serveur : codes, mot de passe, changer d'adresse, inscription fermée pour toutes les versions, Apple ou Google plus reliés d'office, adresse non vérifiée jamais gardée). Découpage en lots : `docs/superpowers/plans/2026-11-27-account-later.md` (lot 1 fusionné le 2026-11-28, avec « Appris au lot 1 »).

## Global Constraints

- Branche `feat/account-later`, partie de `master` (lot 1 fusionné, `fa7f7f8`). Pas de release.
- **Avant le code, rien ne dit si une adresse a un compte** : même réponse, même e-mail, qu'elle en ait un ou non (cas 70, 77).
- **Le code ne remplace jamais le mot de passe** (décision 10) : se connecter par l'un ne retire pas l'autre ; un mot de passe d'aujourd'hui reste valable même hors du nouveau format (cas 78).
- **Plus aucun compte par e-mail sans code**, pour toutes les versions : `/register` refuse, avec « Mettez l'app à jour pour créer un compte par e-mail. » dans la langue demandée (`Accept-Language`), sinon en anglais. Les apps 1.4.0 gardent la connexion par mot de passe, « mot de passe oublié », Apple et Google.
- **Une identité Apple ou Google nouvelle n'est reliée à un compte de même adresse qu'après le code envoyé à cette adresse** ; les identités déjà reliées le restent ; une adresse que le fournisseur ne dit pas vérifiée n'est jamais gardée ni comparée.
- Une table nouvelle entre au registre (`registre.test.ts`) et la politique dit ce qu'elle garde, en quatre langues. E-mails et textes en quatre langues (`en`, `fr`, `zh-CN`, `zh-TW`), ceux de la spec mot pour mot en français.
- **Jamais `dart format`** ; migrations par `npx drizzle-kit generate` ; changelogs sous « Unreleased ». Après chaque tâche : backend `npx tsx --test "src/**/*.test.ts"` et smoke ; app `flutter analyze && flutter test` ; `sync-scenarios.ts` et `integration/backend_e2e_test.dart` restent verts.

## Choix de Fable (laissés au constructeur par la spec)

1. **« Réunir » et « un compte vide remplacé » (cas 77, adresse déjà prise) vont au lot 3**, qui construit la réunion de deux comptes (« réunir deux comptes » est dans son périmètre). Au lot 2, une nouvelle adresse déjà prise répond, après le code : « Cette adresse est déjà utilisée par un autre compte. » et l'adresse actuelle reste ; le lot 3 remplace cette réponse par l'écran « Ce compte existe déjà ». La release unique ne livre jamais l'entre-deux.
2. **Une table `email_codes`** (une ligne par adresse : empreinte SHA-256 du code, essais, expiration, et après usage le numéro de la demande et le compte ouvert) remplace `password_reset_tokens` ; `email_verification_tokens` (vide, jamais écrite) est supprimée. Les codes en cours au déploiement sont perdus (ils durent 10 minutes).
3. **Les adresses se comparent sans la casse** (`lower(email)`), et les adresses nouvelles s'écrivent en minuscules. Deux comptes d'aujourd'hui qui ne différeraient que par la casse : l'adresse exacte gagne, sinon le compte le plus ancien ; un index sur `lower(email)`, pas d'unicité imposée par la migration (elle échouerait au déploiement si un tel doublon existait).
4. **Une demande rejouée ouvre le même compte** (cas 22) : `/email/verify` porte un numéro de demande choisi par l'app (UUID) ; un code déjà utilisé, présenté de nouveau avec le même numéro pendant ses 10 minutes, rend une session sur le même compte ; avec un autre numéro, il est expiré.
5. **Limites des envois de code** : 5 par adresse et 20 par réseau par quart d'heure (au-delà, 429 `too_many_codes` : « Trop de codes demandés. Réessayez dans 15 minutes. ») ; « Renvoyer le code » s'offre après 30 secondes.
6. **Mot de passe** (recommandation CNIL 2022, cas 75 et 76) : un mot de passe posé ou changé a au moins 8 caractères et 3 types parmi majuscule, minuscule, chiffre et caractère spécial ; l'écran dit ce qui manque. Par compte : après 5 échecs de suite, un essai par minute ; un succès, par mot de passe ou par code, remet à zéro. Réponse 429 `too_many_attempts` : « Trop d'essais. Réessayez dans une minute, ou recevez un code par e-mail. »
7. **Preuve récente** : `sessions.proved_at` est posée quand un code ouvre la session ou est vérifié dans la session. Poser, changer ou retirer un mot de passe, « Ce n'est pas moi qui l'ai créé » et changer d'adresse acceptent une preuve de moins de 10 minutes, sinon demandent un code (envoyé à l'adresse du compte). Ajouter un mot de passe ne ferme pas les autres sessions ; le changer ou le retirer les ferme (`password_changed`).
8. **Apple ou Google sur une adresse qui a déjà un compte** (cas 24) : `/oauth` répond 409 `email_taken` avec l'adresse masquée (`m•••@exemple.fr` : la première lettre, puis le domaine) ; l'app nouvelle envoie `link: true` et le serveur envoie alors un code à cette adresse ; `POST /api/auth/oauth/link {provider, identityToken, code}` vérifie de nouveau le jeton du fournisseur et le code, relie l'identité et ouvre la session. Une app 1.4.0 (sans `link`) reçoit « Cette adresse a déjà un compte. Mettez l'app à jour pour y relier Apple. » (ou Google), sans e-mail envoyé.
9. **Changer d'adresse** (cas 77) : une seule requête finale `POST /api/auth/email/change {newEmail, newCode, proof}` où `proof` est un code de l'adresse actuelle (si elle a été vérifiée), le mot de passe (si elle ne l'a jamais été) ou un jeton Apple ou Google du compte (s'il n'a que cela). L'ancienne adresse vérifiée reçoit un e-mail avec un lien de 7 jours (`email_changes`, empreinte du jeton, purgée à l'expiration) qui ouvre une page du site : « Annuler ce changement » rétablit l'ancienne adresse et ferme toutes les sessions (`session_revoked`), sauf si l'ancienne adresse a été reprise entre-temps (la page dit alors d'écrire au support).
10. **Les e-mails sont dans la langue de l'app** (`lang` envoyé par l'app, sinon `Accept-Language`, sinon l'anglais), pour le code, le changement d'adresse et la suppression ; ceux de l'app 1.4.0 restent en anglais faute de langue.
11. **Côté app, un parcours unique** (`lib/screens/email_flow_screen.dart`) remplace `login_screen.dart`, `register_screen.dart` et `forgot_password_screen.dart` : l'adresse, puis le code, puis dedans ; « Utiliser mon mot de passe » ouvre la connexion par mot de passe, d'où « Mot de passe oublié » envoie un code puis propose un nouveau mot de passe, ce qu'on peut passer.

### Après la relecture des choix (2026-11-29)

Un agent neuf a relu les onze choix (Charles : « choisir le choix évident ») ; ses amendements, tous retenus, priment sur le texte ci-dessus et sur les tâches (détail au registre d'exécution) :

- **Adresses** : une seule `normalizeEmail` (espaces retirés, minuscules) pour toute lecture, écriture, clé de code, limite et compteur ; comparaison `lower()` des deux côtés en SQL ; l'adresse exacte d'abord, sinon le compte le plus ancien ; une création qui rencontre 23505 relit le compte.
- **`email_codes`** : clé = l'adresse normalisée ; le code gardé en HMAC (clé dérivée du secret du serveur, adresse et code), comparé en temps constant ; après usage, `request_id` (UUID v4 validé), `user_id` (cascade), `session_id`, `created`, `password_notice`, `used_at` ; les compteurs d'envoi y vivent ; la ligne part 24 h après le dernier envoi (la purge remplace celle de `password_reset_tokens`) ; `sendVerificationEmail` part avec `email_verification_tokens`.
- **Rejeu** : fenêtre de 10 minutes comptée depuis `used_at` ; il rend la première réponse gardée (`created`, `passwordNotice`), ne compte pas d'essai, et supprime d'abord la session jamais servie de la réponse perdue. Sont rendus idempotents aussi : `/oauth/link` (identité déjà reliée à ce compte = connexion), `/email/change` (le compte a déjà la nouvelle adresse = 200), `/password` (état déjà atteint = 200).
- **Envois de codes** : 5 par adresse par quart d'heure **et 10 par 24 h**, comptés en base dans `issueEmailCode` ; 429 `too_many_codes` avec `retryAfter` (« Trop de codes demandés. Réessayez dans 15 minutes. » si l'attente est de 15 minutes au plus, sinon « Trop de codes demandés. Réessayez plus tard. ») ; 20 par réseau (`addressKey`) pour `/email/code` et `/forgot-password` ensemble, comptés avant toute recherche de compte ; `authLimiter` sur `/email/verify`, `/oauth/link`, `/email/change`, `/password`, `/proof` ; `/email/code` attend l'envoi pour toute adresse, un envoi raté répond 503 `send_failed` dans tous les cas.
- **Mot de passe (CNIL 2022-100, §37 et §43)** : après 5 échecs de suite, une attente qui double à partir d'une minute jusqu'à 2 heures (au plus 22 essais par 24 h) ; un succès par mot de passe ou par code remet à zéro, 24 h sans échec aussi ; 429 `too_many_attempts` avec `retryAfter` (« Trop d'essais. Réessayez dans une minute, ou recevez un code par e-mail. », ou « … dans N minutes … »). Le compteur est par **adresse normalisée, compte ou non** (table `login_failures {address, failures, last_failed_at}`, purgée chaque heure, au registre), l'essai réservé atomiquement avant `argon2.verify`, la même règle pour les preuves par mot de passe ; argon2 contre une empreinte factice quand il n'y a ni compte ni mot de passe. Format : 8 à 128 caractères (comptés en points de code), 3 types parmi `\p{Lu}`, `\p{Ll}`, `\p{Nd}` et le reste, et pas un mot de passe courant (liste publique embarquée, « Ce mot de passe est trop courant. »).
- **Preuve** : `POST /api/auth/proof {code} | {password} | {provider, identityToken}` est son étape propre et pose `sessions.proved_at` et `proved_by` ('code' | 'password' | 'provider'), valables 10 minutes et pour l'adresse actuelle du compte. `/password` exige une preuve par code (cas 75) et un compte qui a une adresse ; il est refusé à un compte invisible ou sans adresse. `POST /password/disown` part : « Ce n'est pas moi qui l'ai créé » appelle `POST /password {password: null}`. Un jeton sans `sid` reçoit 401 (l'app renouvelle).
- **Apple et Google** : l'app nouvelle envoie `link: true` dès le premier appel, le 409 revient avec le code déjà envoyé (ou `codeSent: false` et `retryAfter` au-delà de la limite). Une adresse non vérifiée n'est jamais gardée, mais si elle a un compte, le cas 24 s'applique (le code prouve l'adresse). `/oauth/link` : le code de l'adresse du jeton seulement, 23505 et identité déjà reliée traités, `email_verified` posé, `passwordNotice` calculé avant, un code distinct pour un jeton de fournisseur expiré. Le chemin des jetons de test exige `OAUTH_TEST_TOKENS` (désactivé par défaut) **et** `NODE_ENV !== 'production'`, avec un avertissement au démarrage. L'app 1.4.0 montre ce refus par `e.toString()` (« ApiException(409): … ») : accepté.
- **Changer d'adresse** : la preuve d'abord (`/proof`), puis `POST /api/auth/email/change {newEmail, newCode}` avec une preuve récente qui convient — un code à l'adresse actuelle si elle est vérifiée et utilisable ; le mot de passe si elle ne l'a jamais été ; sinon un jeton récent (`iat` de moins de 10 minutes) d'une identité Apple ou Google reliée ; une adresse relais d'Apple (`@privaterelay.appleid.com`, `@private.icloud.com`) n'est pas utilisable et l'entrée s'appelle « Ajouter une adresse » ; refusé à un compte invisible (attacher est au lot 3). Ordre : preuve, puis code de la nouvelle adresse, puis « prise ». **L'annulation défait aussi ce que la nouvelle adresse a permis** : identités reliées et mot de passe posé ou changé depuis (`users.password_changed_at`), autres liens d'annulation en cours, toutes les sessions. **L'ancienne adresse vérifiée est tenue 7 jours** : un code qui la prouve répond « Cette adresse vient d'être remplacée sur un compte. Le lien reçu à cette adresse permet d'annuler ce changement. » au lieu de créer un compte. La page : GET montre, POST agit ; lien bâti sur l'origine publique fixe du site, avec `?lang=` ; l'adresse masquée échappée en HTML.
- **Langue** : l'app nouvelle envoie `Accept-Language` (sa langue) à chaque requête et le serveur la lit avec `detectLang` ; le champ `lang` part. Les e-mails liés à un compte retombent sur `users.language` avant l'anglais ; l'e-mail du code a un seul texte par langue demandée. L'app 1.4.0 n'envoie aucun `Accept-Language` : ses textes restent anglais.
- **App** : `ApiException` porte le `code` de la réponse et ses champs (`missing`, `maskedEmail`, `which`, `retryAfter`) ; l'app traduit les codes, ne montre jamais l'`error` du serveur. Un `requestId` par écran de code, réutilisé à chaque reprise. L'épuisement d'un code répond `code_spent` (distinct du 429 du mot de passe). Dans « Mot de passe oublié », l'avis du cas 70 passe avant la proposition d'un nouveau mot de passe. Tests en plus : le rappel des courriers indésirables, le retour système dans le parcours, `back_navigation_test.dart`.
- **Bancs de test** : plus aucun n'utilise `/register` (fermé, jamais rouvert en développement). Smoke et `sync-scenarios.ts` : comptes invisibles (le second téléphone rouvre par `/key`) quand l'e-mail n'est pas le sujet, sinon un code écrit en base puis `/email/verify` ; contre un serveur distant, les vérifications d'e-mail sont sautées. `integration/backend_e2e_test.dart` : un compte invisible. Le test sur appareil : un compte semé par un script local, passé par `--dart-define`. **Hors production, aucun e-mail ne part** (`EMAIL_SEND`, actif seulement en production) : l'e-mail est écrit au journal, le code seulement hors production.
- **App 1.4.0** : `/register` refuse (403 `update_required`) avant toute validation, le texte dans `error` ; `/forgot-password` garde son comportement (un code seulement à un compte existant), l'envoi non attendu ; `/reset-password` garde ses textes anglais, applique le nouveau format avec une phrase anglaise lisible, pose `email_verified`, remet le compteur à zéro, ferme toutes les sessions, et répond « Invalid or expired code » sans compte.
- **Compte de revue des stores** : il garde son mot de passe (« Utiliser mon mot de passe ») ; pas de code fixe sur le serveur. Écrit dans `docs/FABLE.md`.
- **Relais d'e-mail d'Apple** : sans le domaine d'envoi enregistré chez Apple (« Sign in with Apple for Email Communication », SPF et DKIM), les e-mails vers une adresse relais n'arrivent pas ; à faire par Charles, et un essai sur appareil.
- **Migrations** générées : colonnes facultatives sur `sessions` (`proved_at`, `proved_by`) et `users` (`password_changed_at`), l'index `lower(email)`, les tables `email_codes`, `email_changes`, `login_failures` (au registre) ; aucun remplissage.

## Review Focus

1. **L'énumération** : avant le code, aucune réponse, aucun délai notable, aucun e-mail ne diffère selon que l'adresse a un compte ou non — `/email/code`, `/forgot-password` (sa limite comprise), `/email/change` (avant le code de la nouvelle adresse), `/login` (délai et 429). `/oauth` ne révèle un compte qu'à celui que le fournisseur nomme avec cette adresse, vérifiée ou non (règles « Identité », cas 24 : le code prouve l'adresse), et n'envoie aucun e-mail sans `link`.
2. **Un code, une adresse, une fois** (adresse normalisée, plafond quotidien d'envois) : 5 essais au plus même en parallèle (l'essai compté dans la même requête que la comparaison) ; expiré au bout de 10 minutes ; un code usé ne rouvre que le compte qu'il a ouvert, et seulement avec le même numéro de demande ; un code demandé pour une adresse ne prouve jamais une autre.
3. **Les comptes d'aujourd'hui** (cas 69, 78) : connexion par mot de passe inchangée, ancien format compris ; l'app 1.4.0 garde « mot de passe oublié » et ses messages, reçoit le refus traduit de `/register` ; les identités Apple et Google déjà reliées ouvrent toujours leur compte.
4. **Pas de prise de compte** : Apple ou Google n'entrent jamais dans un compte existant sans le code ; un téléphone resté connecté ne change pas l'adresse sans preuve ; le lien d'annulation rétablit, retire les identités et le mot de passe posés depuis, et déconnecte tout ; l'ancienne adresse est tenue 7 jours.
5. **L'avis du mot de passe inconnu** (cas 70) se montre une fois, la première fois qu'un code prouve l'adresse d'un compte qui a un mot de passe et dont l'adresse n'avait jamais été vérifiée, par n'importe quel chemin (connexion par code, cas 24 ; au lot 2 le cas 77 ne peut pas le déclencher, il le fera au lot 3) ; « Ce n'est pas moi qui l'ai créé » retire le mot de passe et ferme les autres sessions.

---

### Task 1: Le code par e-mail (serveur)

**Files:**
- Create: `backend/src/lib/emailCodes.ts` (émettre, vérifier, rejouer), `backend/src/lib/emailTexts.ts` (textes des e-mails, quatre langues), `backend/src/lib/emailTexts.test.ts`, `backend/src/lib/passwordRules.ts` et son test (utilisé dès ici pour le refus traduit de `/register`, complété à la tâche 2)
- Modify: `backend/src/db/schema.ts` (`email_codes` ; suppression de `password_reset_tokens` et `email_verification_tokens` ; index `lower(email)`), `backend/src/routes/auth.ts` (`/email/code`, `/email/verify`, `/forgot-password` et `/reset-password` sur `email_codes`, `/register` fermé), `backend/src/lib/email.ts` (`sendCodeEmail(to, code, lang)`, `sendAccountDeletedEmail(to, lang)`), `backend/src/index.ts` (limites), `docs/REGISTRE.md`
- Test: `backend/scripts/smoke.ts`

**Interfaces:**
- Produces: `POST /api/auth/email/code {email, lang?}` → `200 {ok: true}` toujours (429 `too_many_codes` au-delà de la limite) ; `POST /api/auth/email/verify {email, code, requestId}` → `200` session + profil + `created: boolean` + `passwordNotice: boolean`, ou `400 {code: 'wrong_code' | 'too_many_attempts' | 'expired'}` ; `verifyEmailCode(tx, email, code, requestId?): Promise<{ok: true, replayOf?: string} | {ok: false, code: 'wrong_code' | 'too_many_attempts' | 'expired'}>` et `issueEmailCode(email, lang): Promise<void>` dans `emailCodes.ts` (réutilisés par les tâches 2, 3, 4) ; `findUserByEmail(email)` (comparaison sans la casse, choix 3).

- [ ] **Step 1: Smoke d'abord** : une adresse inconnue reçoit un code (lu dans `email_codes` par le smoke : il écrit lui-même un code connu, comme pour `reset-password` au lot 1) ; `/email/verify` crée le compte (`created: true`, `kind: 'attached'`, `methods: ['email']`, adresse en minuscules) ; un code faux répond `wrong_code`, le 6ᵉ essai `too_many_attempts`, un code de plus de 10 minutes `expired` ; un compte d'aujourd'hui (créé par `/register` avant la fermeture, c'est-à-dire écrit directement en base par le smoke) avec mot de passe et adresse non vérifiée : `passwordNotice: true` la première fois, `false` la suivante, et le mot de passe marche toujours ; la même requête rejouée (même code, même `requestId`) rend une session sur le même compte, un autre `requestId` `expired` ; `/email/code` répond la même chose pour une adresse qui a un compte et une qui n'en a pas ; dix essais faux envoyés en même temps n'en comptent jamais plus de cinq, et le bon code ne passe plus après ; un compte créé avec Apple dont l'adresse reçoit un code s'ouvre par ce code (cas 23) ; une adresse tapée avec des majuscules ouvre le compte de l'adresse en minuscules ; `/register` répond 403 `update_required` avec le texte français quand `Accept-Language: fr`, anglais sans ; `/forgot-password` + `/reset-password` (app 1.4.0) marchent toujours et ferment les sessions (lot 1).
- [ ] **Step 2: Test unitaire des textes** : `emailTexts.test.ts` — chaque e-mail existe dans les quatre langues, contient le code, et une langue inconnue tombe sur l'anglais.
- [ ] **Step 3: Écrire, verts** (smoke, unitaires), registre (`email_codes` remplace `password_reset_tokens` ; `email_verification_tokens` part), **commit**.

### Task 2: Le mot de passe, option (serveur)

**Files:**
- Modify: `backend/src/lib/passwordRules.ts` (`passwordProblems(password): ('length' | 'kinds')[]`), `backend/src/db/schema.ts` (`users.failed_logins`, `users.last_failed_login_at`, `sessions.proved_at`), `backend/src/routes/auth.ts` (`/login` avec la limite par compte ; `POST /api/auth/password {password | null, code?}` ; `POST /api/auth/password/disown {code?}`), `backend/src/lib/emailCodes.ts` (une vérification réussie dans une session pose `proved_at`)
- Test: `backend/src/lib/passwordRules.test.ts`, `backend/scripts/smoke.ts`

**Interfaces:**
- Consumes: `verifyEmailCode`, `closeSessions(tx, userId, {except, reason})` (lot 1).
- Produces: `POST /api/auth/password` → `200` profil (`methods` à jour) ; `400 {code: 'weak_password', missing: ('length' | 'kinds')[]}` ; `403 {code: 'proof_needed'}` sans preuve récente ni code ; `POST /api/auth/password/disown` → `200` ; `/login` → `429 {code: 'too_many_attempts'}`.

- [ ] **Step 1: Tests d'abord** : `passwordRules.test.ts` (« abcdefgh » manque de types, « Abcdef1! » passe, « Ab1! » trop court) ; smoke : après 5 échecs sur un compte, le 6ᵉ essai (même avec le bon mot de passe) répond 429 depuis une autre adresse aussi, et passe une minute plus tard (le smoke recule `last_failed_login_at` en base) ; un compte ouvert par code pose un mot de passe sans nouveau code, un autre ouvert par mot de passe doit d'abord présenter un code ; changer le mot de passe ferme les autres sessions avec `password_changed`, en ajouter un ne les ferme pas ; « Ce n'est pas moi » retire le mot de passe et ferme les autres sessions.
- [ ] **Step 2: Écrire, verts, commit.**

### Task 3: Apple et Google, reliés seulement après le code (serveur)

**Files:**
- Modify: `backend/src/routes/auth.ts` (`/oauth`, `POST /api/auth/oauth/link`), `backend/src/lib/maskEmail.ts` et son test
- Test: `backend/src/lib/maskEmail.test.ts`, `backend/scripts/smoke.ts` (avec un vérificateur de jetons de test, voir step 1)

**Interfaces:**
- Consumes: `issueEmailCode`, `verifyEmailCode`, `findUserByEmail`.
- Produces: `/oauth {provider, identityToken, link?}` → `409 {code: 'email_taken', maskedEmail}` quand l'adresse vérifiée du fournisseur a déjà un compte sans cette identité ; `POST /api/auth/oauth/link {provider, identityToken, code}` → session + profil (+ `passwordNotice`) ; `maskEmail('moi@exemple.fr') === 'm•••@exemple.fr'`.

- [ ] **Step 1: Tests d'abord** : `maskEmail.test.ts` ; smoke — les jetons Apple et Google ne se fabriquent pas en local : la vérification passe par une fonction injectable, et en développement seulement (`NODE_ENV !== 'production'`) un jeton `test:<provider>:<subject>:<email>:<verified>` est accepté, ce que le smoke utilise. Cas : un sujet déjà relié ouvre son compte ; une adresse vérifiée qui a un compte → 409 `email_taken`, `maskedEmail`, un code envoyé seulement avec `link: true`, le message 1.4.0 traduit sans `link` ; `/oauth/link` avec le bon code relie et ouvre le compte (avec `passwordNotice` si ce compte a un mot de passe et une adresse jamais vérifiée), avec un mauvais rien n'est relié ; une adresse non vérifiée n'est ni gardée ni comparée (compte créé sans adresse, `methods: ['apple']`).
- [ ] **Step 2: Écrire, verts, commit.** Le chemin de test est refusé en production (test unitaire de la fonction de vérification avec `NODE_ENV=production`).

### Task 4: Changer d'adresse (serveur)

**Files:**
- Modify: `backend/src/db/schema.ts` (`email_changes {id, user_id, old_email, new_email, token_hash, expires_at, used_at}`), `backend/src/routes/auth.ts` (`POST /api/auth/email/change`), `backend/src/routes/legal.ts` ou une route du site (`GET` et `POST /account/email-undo`, quatre langues), `backend/src/lib/email.ts` (`sendEmailChangedEmail(to, maskedNew, link, lang)`), `backend/src/lib/retention.ts` (purge à l'expiration), `docs/REGISTRE.md`
- Test: `backend/scripts/smoke.ts`

**Interfaces:**
- Consumes: `verifyEmailCode`, `findUserByEmail`, `maskEmail`, `closeSessions`.
- Produces: `POST /api/auth/email/change {newEmail, newCode, proof: {code} | {password} | {provider, identityToken}}` → `200` profil, ou `400 {code: 'wrong_code' | 'expired' | 'too_many_attempts', which: 'new' | 'proof'}`, `403 {code: 'proof_needed'}`, `409 {code: 'email_taken'}` (choix 1 : le lot 3 le remplace).

- [ ] **Step 1: Smoke d'abord** : sans preuve, rien ne change ; avec le code de l'adresse actuelle (vérifiée) et celui de la nouvelle, l'adresse change, l'ancienne reçoit le lien (lu en base) ; l'adresse jamais vérifiée se prouve par le mot de passe et ne reçoit rien ; « Annuler ce changement » rétablit l'ancienne adresse et ferme toutes les sessions ; le lien ne vaut plus après 7 jours, ni si l'ancienne adresse a été reprise ; une nouvelle adresse déjà prise répond 409 après le code, et rien ne change.
- [ ] **Step 2: Écrire, verts, registre, commit.**

### Task 5: Le parcours par code (app)

**Files:**
- Create: `flutter_app/lib/screens/email_flow_screen.dart` (adresse → code → dedans ; mot de passe ; mot de passe oublié ; avis du mot de passe inconnu)
- Delete: `flutter_app/lib/screens/login_screen.dart`, `register_screen.dart`, `forgot_password_screen.dart`
- Modify: `flutter_app/lib/services/api_service.dart` (`requestEmailCode`, `verifyEmailCode`, `setPassword`, `disownPassword` ; `register` et `resetPassword` partent), `flutter_app/lib/providers/auth_provider.dart`, `flutter_app/lib/main.dart` (`AppScreen.login`, `register`, `forgotPassword` → `AppScreen.email`), `language_provider.dart`
- Test: `flutter_app/test/email_flow_test.dart`, `flutter_app/integration_test/offline_sync_app_test.dart` (la connexion passe par « Utiliser mon mot de passe »)

**Interfaces:**
- Consumes: les routes des tâches 1 et 2.
- Produces: `AuthProvider.signInWithCode(email, code) → Future<CodeSignIn>` (`created`, `passwordNotice`), `AuthProvider.setPassword(String? password)`, `AuthProvider.disownPassword()`.

- [ ] **Step 1: Tests d'abord** (faux serveur) : « Nous avons envoyé un code à 6 chiffres à moi@exemple.fr. » ; un compte créé dit « Nouveau compte créé pour moi@exemple.fr. Si vous aviez déjà un compte, il est peut-être à une autre adresse. » ; l'avis « Ce compte a aussi un mot de passe : vous pouvez vous connecter avec le code ou avec lui. » avec « OK » et « Ce n'est pas moi qui l'ai créé » ; « Renvoyer le code » absent avant 30 secondes, présent après ; « Changer d'adresse » ramène à la saisie ; les trois erreurs du cas 73 et celle du cas 72 ; « Utiliser mon mot de passe », puis le message du cas 76 ; « Mot de passe oublié » → code → dedans → proposition d'un nouveau mot de passe, « Plus tard » la passe ; un mot de passe trop faible dit ce qui manque ; une réponse perdue reprend la même demande (même numéro).
- [ ] **Step 2: Écrire, verts, simulateur iOS (la connexion par mot de passe du test existant), commit.**

### Task 6: Relier Apple ou Google, le mot de passe et l'adresse dans les réglages (app)

**Files:**
- Modify: `flutter_app/lib/widgets/oauth_buttons.dart` (409 `email_taken` → écran du code, cas 24), `flutter_app/lib/widgets/account_section.dart` (« Ajouter un mot de passe » / « Changer le mot de passe » / « Retirer le mot de passe », « Changer d'adresse » / « Ajouter une adresse »), `flutter_app/lib/services/api_service.dart` (`linkProvider`, `changeEmail`), `language_provider.dart`
- Test: `flutter_app/test/welcome_screen_test.dart`, `flutter_app/test/settings_account_test.dart`

- [ ] **Step 1: Tests d'abord** : Apple sur une adresse qui a un compte → « Cette adresse a déjà un compte. Pour y relier Apple, saisissez le code que nous venons d'envoyer à m•••@exemple.fr. », « Annuler » revient sans rien créer, le bon code entre dans le compte ; réglages d'un compte avec adresse : poser un mot de passe demande un code si la preuve date de plus de 10 minutes ; changer d'adresse : la preuve (code, mot de passe ou Apple/Google selon le compte), la nouvelle adresse, son code, « Adresse changée. » ; une adresse déjà prise dit « Cette adresse est déjà utilisée par un autre compte. » (choix 1).
- [ ] **Step 2: Écrire, verts, commit.**

### Task 7: La politique, les documents, la relecture, la fusion

**Files:**
- Modify: `backend/src/routes/legal.ts` (politique et `/delete-account`, quatre langues : l'adresse prouvée par un code, le mot de passe facultatif, les essais limités par compte, le lien d'annulation de 7 jours), `docs/REGISTRE.md`, `backend/CHANGELOG.md`, `flutter_app/CHANGELOG.md`, `docs/FABLE.md` (essais sur appareil du lot 2 : un vrai e-mail reçu dans chaque langue, Apple relié par code sur un iPhone, le lien d'annulation ouvert depuis une boîte mail), `README.md`
- Test: `backend/scripts/smoke.ts` (les phrases de la politique par langue)

- [ ] **Step 1: Smoke d'abord, puis les textes et documents.**
- [ ] **Step 2: Relecture neuve de toute la branche, tout corrigé (mineurs compris), fusion dans master, push.**

## Hors du lot 2

- Les issues de l'adresse déjà prise au cas 77 (« Réunir », le compte vide remplacé), « Créer mon compte » et « J'ai déjà un compte » depuis un compte invisible : lot 3. Le lot 3 doit alors : annuler le lien d'annulation quand un changement a réuni deux comptes (l'e-mail dit seulement d'écrire au support), montrer l'avis du cas 70 avant « Réunir », et compter les mesures du code (« Mesure » : comptes créés et connexions par code, codes jamais saisis — la purge de `email_codes` peut compter les lignes jamais utilisées).
- La clé de restauration Android que « Ce n'est pas moi » doit aussi fermer (cas 89) : lot 6, qui l'ajoute à la fermeture des sessions.
