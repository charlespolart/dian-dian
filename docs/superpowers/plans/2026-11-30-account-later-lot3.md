# Attacher et rejoindre (chantier 9, lot 3) — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Depuis un compte invisible, « Créer mon compte » lui donne une identité (Apple, Google, e-mail par code) sans rien déplacer, et « J'ai déjà un compte » le fait rejoindre un compte existant après l'écran « Ce compte existe déjà » ; deux comptes attachés se réunissent quand une adresse changée appartient déjà à l'un (cas 77) ; l'invitation propose le compte au 3ᵉ et au 7ᵉ jour colorié ; la mesure compte ces passages sans nommer de compte.

**Architecture:** Une preuve d'identité faite depuis le compte invisible (code ou Apple/Google) devient un **jeton de rattachement** court (15 minutes, haché, lié au compte invisible et à l'identité) : il sert soit à **attacher** (l'identité n'a pas de compte), soit à **montrer puis rejoindre** (elle en a un). Rejoindre est une seule transaction serveur : les trackers passent au compte qui reste avec de nouveaux numéros de son compteur, les doubles identiques sont écartés, l'achat et ses événements suivent, le compte absorbé disparaît (sa trace gardée, ses sessions fermées avec leur raison). La même opération sert au cas 77. Côté app, un parcours unique d'identité, l'écran « Ce compte existe déjà », le passage de la copie du téléphone au compte rejoint, l'invitation.

**Tech Stack:** Backend Node 22 / Express 4 / drizzle 0.45 / PostgreSQL 16. App Flutter 3.47.5 ; aucun paquet nouveau.

**Spec:** `docs/superpowers/specs/2026-11-25-account-later-design.md` — cas 11, 14 à 22, 77 (adresse déjà prise), règles « Rejoindre », « Limite gratuite », « Écrans demandés et écrans proposés », « Mesure ». Découpage : `docs/superpowers/plans/2026-11-27-account-later.md` (lots 1 et 2 fusionnés le 2026-11-28 et le 2026-11-30 ; « Appris au lot 1 »).

## Global Constraints

- Branche `feat/account-later`, partie de `master` (`bd3e6f6`). Pas de release.
- **Rien ne change avant « Continuer »** (cas 21) : la preuve d'identité et l'écran « Ce compte existe déjà » n'ouvrent aucune session sur le compte existant et ne touchent pas au compte invisible.
- **Rejoindre est tout ou rien**, côté serveur, et une demande rejouée (même numéro, même clé) reçoit la même réponse quelques minutes (cas 22).
- **Rien n'est effacé** : un tracker qui dépasse la limite gratuite est verrouillé, pas supprimé (cas 19) ; seul un tracker sans aucun point d'un téléphone sans aucun point n'est pas gardé, et l'écran l'a dit.
- **Le téléphone envoie ce qu'il avait en attente avant l'écran « Ce compte existe déjà »** ; si cela ne part pas, « Connexion impossible, réessayez », et rien n'a changé.
- **Les raisons de fin de session nouvelles** (`merged`, `joined`, `identity_added`) s'ajoutent à `_refusalOf` et `_doRenew` (« Appris au lot 1 »).
- Achat : au lot 3, les lignes d'achat et leurs événements suivent le compte qui reste **en base** ; RevenueCat (alias, transfert) est au lot 4.
- Textes de la spec mot pour mot en français, quatre langues ; registre et politique pour toute table ou donnée nouvelle ; jamais `dart format` ; migrations générées ; changelogs sous « Unreleased » ; après chaque tâche, toutes les suites (backend unitaires et smoke avec `OAUTH_TEST_TOKENS=on`, `sync-scenarios.ts`, app `flutter analyze && flutter test`, `integration/backend_e2e_test.dart`).

## Choix de Fable (laissés au constructeur par la spec)

1. **Un jeton de rattachement porte la preuve** : `POST /api/auth/identity/prove` (session d'un compte invisible) prend un code d'e-mail ou un jeton Apple/Google, et rend `{token, exists, summary?}` ; le jeton (32 octets, haché, 15 minutes, lié au compte invisible et à l'identité) sert à `POST /api/auth/attach` (cas 14, 17 « Créer mon compte avec elle ») ou à `POST /api/auth/join` (cas 18). Aucune des deux portes n'ouvre de session sur le compte existant avant « Continuer ».
2. **« Créer mon compte » sur un compte invisible pas encore créé** (cas 5, 6) : l'app crée d'abord le compte invisible (`/invisible`, comme au premier réseau) puis l'attache ; la copie part par la file comme toujours. Plus simple que « créer directement le compte attaché et y envoyer la copie » de la spec, même résultat.
3. **Attacher** : le compte invisible garde son identifiant, reçoit l'adresse (vérifiée) ou l'identité Apple/Google, perd sa clé (`account_keys`) ; ses autres sessions éventuelles (lot 5) finissent avec `identity_added`. Message : « Compte créé. Vos trackers sont maintenant liés à ce compte. »
4. **Identique** (cas 18) : même nom, mêmes légendes (couleur, libellé, ordre) et mêmes points (date, couleur, commentaire). **Sans point** : aucune case coloriée dans aucun tracker du compte invisible. Ces deux jugements se font côté serveur, au moment de « Continuer », et le résumé de l'écran les calcule de la même façon.
5. **Rejoindre** : les trackers ajoutés passent au compte qui reste avec de nouveaux numéros (`rev`, `edit_rev`, `content_rev`) pris à son compteur, à la suite de son ordre ; l'achat (`subscriptions`, `subscription_events`) suit ; le compte absorbé est supprimé, gardé dans `deleted_accounts` avec la raison `merged` et l'identifiant du compte qui l'a absorbé (`merged_into`) ; ses sessions finissent avec `joined`. La réponse ouvre une session sur le compte qui reste pour le téléphone qui a rejoint. Les autres téléphones du compte qui reste reçoivent `trackers:added {count}` et le disent une fois.
6. **Après avoir rejoint, le téléphone change de compte** : sa copie de l'ancien compte est effacée (tout était parti avant l'écran), celle du compte rejoint se fait par une lecture complète ; l'app prend le thème, la langue et le curseur du compte rejoint. Si le compte, gratuit, dépasse 3 trackers, le choix des trackers ouverts s'ouvre juste après (cas 19).
7. **Cas 77, adresse déjà prise** : après le code de la nouvelle adresse, un compte **vide** (aucun point, aucun achat) à cette adresse est absorbé par celui qui change d'adresse (« Adresse changée. Un compte vide existait à cette adresse : il a été remplacé. ») ; un compte **avec des données** mène à l'écran « Ce compte existe déjà » avec « Réunir », précédé de l'avis du cas 70 si ce compte a un mot de passe et une adresse jamais vérifiée. Réunir : la même opération que rejoindre, le compte qui change d'adresse reste ; les identités Apple/Google de l'autre passent dessus, son mot de passe est abandonné ; ses téléphones finissent avec `merged` (« Ce compte a été réuni avec un autre. Reconnectez-vous. ») ; le lien d'annulation du changement ne vaut plus.
8. **L'invitation** (cas 11) : l'app compte les jours coloriés sur sa copie ; le serveur retient les invitations montrées (`users.invitations_shown`, les seuils 3 et 7 déjà montrés), par `POST /api/account/invitation {threshold}`. Une par ouverture au plus, après les nouveautés de la version et avant tout autre écran proposé (les rappels et la pop-up Premium viendront après, chantiers suivants).
9. **La mesure** : une table `weekly_counts {week (lundi UTC), metric, count}` sans aucun identifiant, incrémentée au moment de chaque fait (comptes invisibles créés, attachés directement, invisibles attachés ensuite, comptes rejoints, réunis, créations et connexions par code, codes jamais saisis à la purge, comptes supprimés à la demande). Les événements produit nouveaux (invitation montrée, passée, acceptée ; « Ce compte existe déjà » continué ou annulé) passent par `events` comme les autres.
10. **Le cas 55 à deux appareils** (clé partagée) attend le lot 5 : au lot 3, attacher ou rejoindre ferme les autres sessions du compte invisible avec leur raison, sans l'écran du cas 55.

### Après la relecture des choix (2026-11-30)

Un agent neuf a relu les dix choix (Charles : « choisir le choix évident ») ; ses amendements, tous retenus, priment sur le texte ci-dessus et sur les tâches :

- **Jeton de preuve (1)** : `identity_proofs` lie la preuve au compte invisible et à sa session, à l'identité, et au compte trouvé (`target_user_id`) ; `/attach`, `/join`, `/merge` revérifient dans leur transaction que l'identité mène toujours à ce compte (sinon `identity_moved`). Une preuve vivante par session ; la première opération réussie la dépense, l'aperçu jamais. Réponse `{token, exists, passwordNotice, maskedEmail?}`, sans résumé (calculé seulement après l'envoi de la file) ; aperçu en `POST /api/auth/join/preview {token}`. Apple/Google dont l'adresse vérifiée a un compte sans cette identité : `409 email_taken` et un code (cas 24), puis `{provider, identityToken, code}` ; l'identité n'est reliée qu'à la jonction. Adresse tenue : `held_address` ; session attachée : `not_invisible` ; sous `authLimiter`. Seule écriture permise avant « Continuer » : `email_verified` et `passwordNotice` sur le compte existant. `POST /api/auth/identity/disown {token}` (« Ce n'est pas moi », sans session sur le compte existant ; sert aussi au cas 77). `from_user_id` sans cascade ; la ligne garde l'empreinte de la clé, le résultat et `used_at` ; purge une heure après l'expiration ; registre et politique.
- **Compte pas encore créé (2)** : si `/invisible` est refusé pour la limite (cas 6), `/identity/prove` accepte `{id, key}` et crée ce compte dans la même transaction une fois la preuve tenue. Pour « J'ai déjà un compte », toute la file part avant l'aperçu.
- **Attacher (3)** : rejoué (identité déjà là) = 200 ; revérifié dans la transaction (adresse prise entre-temps : `account_exists`, jeton toujours bon pour l'aperçu ; tenue : `held_address` ; Apple/Google sans adresse vérifiée, libre et non tenue : attaché sans adresse) ; la session qui attache est prouvée ; `/key` sur un compte attaché depuis répond `401 identity_added` (l'app n'efface la clé qu'après cette réponse confirmée) ; autres sessions closes avec `identity_added`.
- **Identique / sans point (4)** : même palette aussi ; commentaire vide = absent ; légendes en listes ordonnées (couleur, libellé) ; chaque tracker du téléphone comparé aux trackers du compte à « Continuer » seulement ; « sans point » = aucune ligne `cells`, lue après le verrou des deux comptes ; le jumeau du compte gardé reçoit `content_rev = rev = R` (une suppression attendue ailleurs est mise de côté, H21).
- **Rejoindre (5)** : pas de renumérotation de `edit_rev`, `content_rev`, `legends_order_rev` ; `users.rev` du compte qui reste monté à `greatest(A, B) + 1` = R, et `rev = R` sur chaque page, légende et case déplacée ; `pages_order_rev`, `keep_free_rev` intouchés. Suivent aussi : `deletions` (numéros gardés), `sync_mutations` (`INSERT … SELECT … ON CONFLICT DO NOTHING`), `subscriptions`, `subscription_events`, `events` (sauf `events_opt_out` du compte qui reste). Pages déplacées : `keep_free` et `client_id` remis à zéro. Verrou des deux `users` en ordre d'identifiant, un nouvel essai sur 40P01/40001. `deleted_accounts` : raison `joined` (jonction) ou `merged` (cas 77), `merged_into` sans clé étrangère, chaînes aplaties. `/key` et `/invisible` répondent `joined` pour un compte absorbé (jamais `account_deleted`, qui efface la copie). Rejeu : `/join {token, requestId, key}`, et sans session `{requestId, id, key}` vérifié contre la ligne de preuve, dix minutes. Webhook : un identifiant absorbé se résout par `merged_into`. `notifySync(A, R)` en plus. VIP ne bouge jamais.
- **Changer de compte (6)** : avant l'aperçu et juste avant `/join`, les suppressions dans leurs 8 secondes sont validées, la file envoyée (`pendingCount() == 0`, sinon « Connexion impossible, réessayez »), l'écriture bloquée pendant l'écran. Après : la file de B envoyée sous la session de A si elle n'est pas vide, ses issues montrées, la clé de B effacée, puis `SyncService.clear()` + `start(A)` en lecture complète (un chemin à part de `_onAuthChange`). Le `joined` reçu par le téléphone qui rejoint rejoue la jonction (comme `_deleting` au lot 1), `/join` et `/merge` hors de la gestion des 401 d'`apiFetch`. L'avertissement H25 ne vise pas une copie absorbée par le compte qui s'ouvre. Cas 19 : le choix des trackers ouverts après l'arrivée s'il y en a plus de 3 en gratuit.
- **Cas 77 (7)** : « vide » = aucune ligne `cells` ni `subscriptions`, jugé dans la transaction de `/email/change`, deux comptes verrouillés. Après une réunion avec données : aucun `email_changes`, l'ancienne adresse vérifiée reçoit un e-mail sans lien qui dit d'écrire au support (`emailUndo.ts` inchangé). Après un remplacement vide : le lien vaut, et il retire aussi les identités venues de B (marquées, ou comparées en `>=`). `409 account_exists {token, passwordNotice}` lié à la session de A, à B et à la nouvelle adresse ; `/merge {token, requestId}` exige cette session et revérifie ; `/email/change` prend un `requestId`. L'adresse de B effacée avant de poser celle de A ; ses identités passent, son mot de passe est abandonné. Le téléphone qui réunit : « Adresse changée. » avec le compte, et le choix des trackers s'il dépasse.
- **Invitation (8)** : une seule proposition par ouverture parmi les quatre (nouveautés, rappels, invitation, pop-up Premium) ; si les nouveautés se montrent, l'invitation attend. `POST …/invitation {threshold}` réserve atomiquement (`… WHERE invitations_shown < threshold RETURNING`) et dit si cet appel l'a eu ; montrée seulement alors ; hors ligne ou compte pas encore créé : à la prochaine ouverture. `invitations_shown` = le plus haut seuil montré (0, 3, 7) ; jours coloriés comptés sur la copie complète, toutes années, seulement quand le serveur dit le compte invisible.
- **Mesure (9) — remplacé** : `sync_stats {week, kind, count}` (déjà là, sans compte) avec des genres `account.*`, lus par un `prod-accounts.sql` ; les attachements ensuite par tranches d'âge du compte (0, 1–2, 3–6, 7–29, 30+ jours) et avec ou sans achat ; comptés dans la transaction du fait, jamais sur un rejeu ; codes jamais saisis comptés à la purge (`RETURNING used_at`), par adresse et par jour.
- **Cas 55 (10)** : lot 3 protège déjà les données (deux appareils peuvent partager la clé par un transfert direct) : `SessionEnd` `identityAdded`, `joined`, `merged` (copie gardée), dans `_refusalOf`, renvoyés tels quels par `_doRenew` ; « Ce compte a maintenant un identifiant, créé depuis un autre appareil. » avec « Me connecter à ce compte » ; le second bouton et l'avertissement avant d'attacher au lot 5. « Créer mon compte avec elle » attache avec le même jeton, sans second code ; « Essayer autrement » n'attache rien.
- **Files en retard des comptes absorbés** (pas de tâche avant) : `POST /api/auth/absorbed {ids}` rend ceux dont `merged_into` aplati est l'appelant ; à l'ouverture d'une session, au lieu de l'avertissement H25, l'app envoie la file de chaque copie absorbée sous la nouvelle session, en montre les issues, puis l'efface ; une écriture dans un tracker non gardé (vide ou identique) renvoie d'abord un `page.create` depuis la copie. Test : un téléphone de B (cas 77) colorie hors ligne dans un tracker déplacé et dans un vide, puis rejoint A : les deux gardés.
- **Message qui dure** : `account_notices {id, user_id cascade, rev, kind, count, origin_session_id}` rendu par `GET /api/sync` aux lectures incrémentales (`rev > since`), sauf à la session qui l'a causé ; purge à 90 jours, registre ; `trackers:added` sur le canal en direct ne fait que pousser une lecture. Le lot 4 le réutilise (cas 38, 43, 44, 47).
- **Limite gratuite au smoke** : 2 des 5 trackers verrouillés comme `lockedPageIds` le calcule ; aucun `keep_free` écrit par la jonction ; rien d'effacé ; l'app ouvre le choix. `overFree` et les verrous calculés après le commit (`premium.ts` lit hors transaction).
- **Tests en plus** : `/key` et `/invisible` sur un absorbé (`joined`) et un attaché depuis (`identity_added`) avec la copie gardée ; l'autre téléphone de A reçoit pages, légendes et cases à une lecture incrémentale, et le message une fois ; une réponse perdue de B rendue sous A, un changement attendu de B appliqué sous A ; une écriture vers B pendant la jonction ; un webhook qui nomme B met A à jour ; une identité déplacée entre preuve et jonction refusée ; `/join` rejoué sans session par la clé ; l'e-mail de réunion sans lien ; l'annulation après un remplacement vide retire les identités de B ; un scénario de jonction dans `sync-scenarios.ts`.
- **Migrations, registre, politique, types** : `identity_proofs` (unique sur l'empreinte, index sur l'expiration et `(from_user_id, request_id)`), `deleted_accounts.merged_into` (index), `users.invitations_shown`, `account_notices` ; registre (tables nouvelles, `deleted_accounts`, `users`, `sync_stats`, une phrase sur ce qui suit un compte absorbé) ; politique (réunion de comptes, preuve gardée 15 minutes, invitations retenues, comptes sans identifiant) ; `EndReason`, le type de `closeSessions` et le commentaire d'`ended_sessions` gagnent `identity_added`, `joined`, `merged`.
- **Notes pour le lot 4** : le cas 44 voudra savoir si l'identité a été attachée depuis l'appareil qui a acheté ; RevenueCat nomme encore B après une jonction jusqu'au lot 4 (seul le serveur décide de couper Premium).

## Review Focus

1. **Rien ne change avant « Continuer »** : prouver une identité ou montrer l'écran n'ouvre aucune session sur le compte existant, ne touche pas au compte invisible, et « Annuler » laisse tout intact ; un jeton de rattachement ne sert qu'au compte invisible qui l'a obtenu, une fois, 15 minutes.
2. **Rejoindre est tout ou rien et ne perd rien** : trackers, légendes, points, commentaires, ordre, achat ; doubles identiques écartés et comptés ; mêmes noms gardés côte à côte ; limite gratuite par verrou ; une demande rejouée rend la même réponse ; une écriture hors ligne arrivée après n'est pas perdue.
3. **Les autres téléphones** : ceux du compte qui reste voient les trackers arriver et le disent une fois ; ceux du compte absorbé finissent avec leur raison et le disent.
4. **Cas 77** : un compte vide n'est absorbé que s'il est vraiment vide ; un compte avec des données n'est jamais réuni sans l'écran et « Réunir » ; le lien d'annulation ne fait pas revivre un compte réuni.
5. **L'invitation** se montre une fois par seuil, jamais deux après une réinstallation, et jamais au-dessus d'un autre écran.

---

### Task 1: La preuve d'identité et le rattachement (serveur)

**Files:**
- Modify: `backend/src/db/schema.ts` (`identity_proofs {token_hash, user_id, kind, address|provider+subject, expires_at, used_at}`), `backend/src/routes/auth.ts` (`/identity/prove`, `/attach`), `backend/src/lib/accountKind.ts` si besoin, `docs/REGISTRE.md`
- Test: `backend/scripts/smoke.ts`

**Interfaces:**
- Produces: `POST /api/auth/identity/prove {code, email, requestId} | {provider, identityToken}` (session d'un compte invisible) → `{token, exists}` ; `POST /api/auth/attach {token}` → profil (`kind: 'attached'`) ; refus `no_account` n'existe pas ici (c'est `exists: false`), `account_exists` si `attach` est appelé avec une identité qui a un compte.

- [ ] **Step 1: Smoke d'abord** : un compte invisible prouve une adresse neuve → `exists: false` → `attach` → même identifiant, adresse vérifiée, plus de clé, `kind: 'attached'` ; un jeton ne sert qu'une fois et qu'au compte qui l'a obtenu ; une adresse qui a un compte → `exists: true`, et `attach` avec ce jeton est refusé ; rien ne change sur le compte existant (aucune session nouvelle).
- [ ] **Step 2: Écrire, verts, registre, commit.**

### Task 2: Rejoindre (serveur)

**Files:**
- Create: `backend/src/lib/joinAccounts.ts` (le résumé et l'opération, partagés avec la tâche 3)
- Modify: `backend/src/db/schema.ts` (`deleted_accounts.merged_into`), `backend/src/routes/auth.ts` (`GET /api/auth/join/preview`, `POST /api/auth/join {token, requestId}`), `backend/src/lib/sessions.ts` (raisons `joined`, `merged`, `identity_added`), `backend/src/lib/ws.ts` (`trackers:added`)
- Test: `backend/src/lib/joinAccounts.test.ts` (identique, sans point), `backend/scripts/smoke.ts`

**Interfaces:**
- Produces: `summarize(phoneUserId, accountUserId) → {phone: {trackers, points, premium}, account: {trackers, points}, added, identical, sameName, emptyNotKept, overFree, settingsDiffer}` ; `join(tx, {from, into, reason}) → {added: number}` ; `/join/preview?token` → ce résumé ; `/join` → session sur le compte qui reste + `added`.

- [ ] **Step 1: Tests d'abord** (unitaires : les jugements « identique » et « sans point » ; smoke : deux trackers avec points ajoutés à la suite, un identique écarté, un homonyme gardé, des points et commentaires intacts, un compte gratuit à 5 trackers verrouille les 2 derniers ajoutés, l'achat suit, les autres sessions du compte invisible finissent avec `joined` et sa clé ne rouvre plus rien, la même demande rejouée rend la même réponse, un téléphone vide n'ajoute rien, les autres téléphones reçoivent `trackers:added`).
- [ ] **Step 2: Écrire, verts, commit.**

### Task 3: Le cas 77 quand l'adresse est prise (serveur)

**Files:**
- Modify: `backend/src/routes/auth.ts` (`/email/change` : compte vide absorbé ; compte avec données → `409 {code: 'account_exists', token}` puis `GET /join/preview` et `POST /api/auth/merge {token}`), `backend/src/routes/emailUndo.ts` (un changement réuni ne s'annule plus : la page dit d'écrire au support)
- Test: `backend/scripts/smoke.ts`

- [ ] **Step 1: Smoke d'abord** : vers l'adresse d'un compte vide → « remplacé », ses identités passent, ses téléphones finissent avec `merged` ; vers celle d'un compte avec des points → `account_exists`, rien ne change tant que `merge` n'est pas appelé ; `merge` réunit (trackers, achat, identités Apple/Google), le mot de passe de l'autre ne vaut plus, `passwordNotice` dit l'avis du cas 70 quand il le faut ; le lien d'annulation de ce changement répond « écrivez au support ».
- [ ] **Step 2: Écrire, verts, commit.**

### Task 4: L'invitation et la mesure (serveur)

**Files:**
- Modify: `backend/src/db/schema.ts` (`users.invitations_shown smallint`, `weekly_counts`), `backend/src/routes/` (`POST /api/account/invitation {threshold}`, le profil dit les seuils montrés), `backend/src/lib/weeklyCounts.ts` (incrément), les points de mesure (création invisible, attachement, jonction, réunion, création et connexion par code, purge des codes, suppression), `backend/src/routes/events.ts` (noms d'événements nouveaux), `docs/REGISTRE.md`, `backend/scripts/prod-*.sql` (un script de lecture de `weekly_counts`)
- Test: `backend/src/lib/weeklyCounts.test.ts` (la semaine d'une date), `backend/scripts/smoke.ts`

- [ ] **Step 1: Tests d'abord, écrire, verts, registre, commit.**

### Task 5: Créer mon compte, J'ai déjà un compte (app)

**Files:**
- Create: `flutter_app/lib/screens/identity_flow.dart` (le choix Apple / Google / e-mail par code, les deux portes, « Aucun compte trouvé avec cette identité. » avec « Créer mon compte avec elle » et « Essayer autrement »)
- Modify: `flutter_app/lib/widgets/account_section.dart` (les deux boutons du cas 10), `flutter_app/lib/services/api_service.dart`, `flutter_app/lib/providers/auth_provider.dart`, `flutter_app/lib/services/api_service.dart` (`_refusalOf`, `_doRenew` : `merged`, `joined`, `identity_added`), `language_provider.dart`
- Test: `flutter_app/test/identity_flow_test.dart`

- [ ] **Step 1: Tests d'abord, écrire, verts, commit.**

### Task 6: « Ce compte existe déjà » et le passage au compte rejoint (app)

**Files:**
- Create: `flutter_app/lib/screens/account_exists_screen.dart`
- Modify: `flutter_app/lib/services/sync_service.dart` (envoyer la file d'abord ; changer de compte : la copie de l'ancien effacée, celle du nouveau lue en entier), `flutter_app/lib/main.dart` (le choix des trackers ouverts après une jonction qui dépasse, cas 19 ; le message des autres téléphones sur `trackers:added`), `language_provider.dart`
- Test: `flutter_app/test/account_exists_test.dart`, `flutter_app/integration/backend_e2e_test.dart` (un compte invisible rejoint un compte : les deux téléphones), le simulateur iOS (le parcours complet)

- [ ] **Step 1: Tests d'abord, écrire, verts, simulateur, commit.**

### Task 7: L'invitation, la réunion du cas 77 et les messages (app)

**Files:**
- Create: `flutter_app/lib/widgets/invitation_screen.dart`
- Modify: `flutter_app/lib/main.dart` (l'invitation à l'ouverture, une seule proposition par ouverture), `flutter_app/lib/widgets/account_section.dart` (cas 77 : compte remplacé, « Ce compte existe déjà » avec « Réunir »), `flutter_app/lib/widgets/session_dialogs.dart` (`merged`, `joined`), `language_provider.dart`
- Test: `flutter_app/test/invitation_test.dart`, `flutter_app/test/settings_account_test.dart`, `flutter_app/test/session_end_test.dart`

- [ ] **Step 1: Tests d'abord, écrire, verts, commit.**

### Task 8: La politique, les documents, la relecture, la fusion

- [ ] **Step 1: Smoke d'abord** (les phrases nouvelles de la politique : la réunion de comptes, la mesure sans identifiant, les invitations retenues), puis la politique, le registre, les changelogs, `docs/FABLE.md` (essais sur appareil du lot 3).
- [ ] **Step 2: Relecture neuve de toute la branche, tout corrigé (mineurs compris), fusion dans master, push.**

## Hors du lot 3

- RevenueCat (l'achat qui suit dans le store, l'écran d'après-achat, la ligne du payeur, cas 12, 13, 25, 26) : lot 4.
- La clé partagée entre appareils, le cas 55 complet, réunir deux comptes invisibles par la clé (cas 81, 82) : lot 5.
