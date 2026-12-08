# Charles's open points (2026-12-08) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the release's open points as recommended to Charles on 2026-12-08 (« fais selon tes recommandations, et pas de on fera plus tard ») — explicit consent before a Cycle tracker is made, its record on the server, a short impact analysis; the restore key for accounts without an identity turned on in this release with a server-side switch; the register's stale rows and Cloudflare's line closed; Charles's console steps written out.

**Architecture:** The consent travels like `fillConfirmedAt` (chantier 5 lot 2): a `healthConsent: true` flag on `page.create`, a `health_consent_at` timestamp set by the server, carried by the pull, the phone's copy, joins and take-backs. The restore key for invisible accounts is on in the app; the server decides per account kind through the `restoreKey` field it already sends, and refuses an invisible restore when `RESTORE_KEYS_INVISIBLE=off`.

**Tech Stack:** Flutter 3.47 / Dart 3.13 (provider, sqflite), Node/Express/drizzle/PostgreSQL.

**Spec:** no new spec — the decisions are Charles's of 2026-12-08 on the points listed in `docs/REGISTRE.md` (« Écarts connus », Cycle row; fiche 3 « Risque résiduel ») and `docs/FABLE.md` (`RestoreKey.forInvisible`, « C'est à Charles de décider »), and the account spec `docs/superpowers/specs/2026-11-25-account-later-design.md` (principle 7, cases 84, 85, 89; the non-goal « Entre deux Android… il faut un compte attaché »).

## Global Constraints

- Four languages (en, fr, zhCN, zhTW); the app's Chinese says 你, the policy's says 您; French says « vous ».
- Never `dart format`; `flutter analyze` + tests + `git diff --stat` are the gates.
- Migrations generated (`npx drizzle-kit generate`), never hand-written.
- A sync must never fail because of the consent: the server stores what it gets, it does not reject a Cycle without the flag.
- No product event names a template (register, fiche 3): the consent sends no event.
- Never touch the VIP flag (grep the diff for `vip` before each commit).
- Register + policy updated for the new column and the new key holders; `PRIVACY_UPDATED` stays 2026-12-08 (today).
- Changelogs under « Unreleased » (app and backend).

## Review Focus

1. A Cycle made offline, then synced: the server records the consent at the sync (its own clock) — the app's queue carries the flag.
2. A Cycle that reaches another account (join's « added », settle's template, take-back, a copy restored): its consent date follows it; never a Cycle row without it.
3. « Annuler » on the consent: nothing is created, the sheet stays as it was (name, cadence, estimate), « Créer » works again.
4. `RESTORE_KEYS_INVISIBLE=off`: an invisible account's phone is told nothing (makes no key) and a restore into an invisible account is refused like `not_here` (the copy's path, case 85) — attached accounts unchanged.
5. An app built with `forInvisible = true` against a server with the switch off, and an app of the previous lots (`forInvisible = false`) against a server with it on: nothing breaks either way.

---

### Task 1: The consent on the server

**Files:**
- Modify: `backend/src/db/schema.ts` (pages: `healthConsentAt: timestamp('health_consent_at', { withTimezone: true })`), generated migration `backend/drizzle/0047_*.sql`
- Modify: `backend/src/sync/mutations.ts` (`page.create`: `healthConsent: z.literal(true).optional()`), `backend/src/sync/apply.ts` (creation: `healthConsentAt: d.healthConsent === true ? new Date() : null`), `backend/src/routes/sync.ts` (pull: `healthConsentAt`), `backend/src/lib/copies.ts` (a copy's page: `healthConsentAt: p.healthConsent ? now : null`), `backend/src/lib/joinAccounts.ts` (Tracker type + select + settle: the consent follows the template it takes), `backend/src/lib/offers.ts` (take-back insert)
- Test: `backend/src/sync/mutations.test.ts`, `backend/src/sync/apply.test.ts` (or the file that tests page.create apply), `backend/src/lib/copies.test.ts`, `backend/src/lib/joinAccounts.test.ts`, `backend/src/lib/offers.test.ts`, `backend/scripts/sync-scenarios.ts` only if a scenario lists page fields

**Interfaces:**
- Produces: wire `page.create.data.healthConsent?: true`; pull page field `healthConsentAt: string | null`; copy page field `healthConsent?: true`.

- [ ] Step 1: failing tests — parse accepts `healthConsent: true`, rejects `false`/`'yes'`; apply of a `page.create` with the flag sets a date ≤ now, without it null; the pull carries `healthConsentAt`; a copy page with `healthConsent: true` is inserted with a date; join settle onto a never-asked twin copies `healthConsentAt` with `template`; a take-back keeps it.
- [ ] Step 2: run backend tests, see them fail. Expected: FAIL on the new assertions.
- [ ] Step 3: implement; `npx drizzle-kit generate` → `0047_*.sql` adds one nullable column.
- [ ] Step 4: `cd backend && npx tsx --test "src/**/*.test.ts"` → all pass; typecheck `npx tsc --noEmit`.
- [ ] Step 5: commit « The consent of a Cycle tracker on the server (open points, task 1). »

### Task 2: The consent in the app

**Files:**
- Modify: `flutter_app/lib/models/page_model.dart` (`healthConsentAt`), `flutter_app/lib/data/local_store.dart` (column `health_consent_at TEXT`, set at a local `page.create` carrying the flag, from server rows, the copy export says `healthConsent: true`), `flutter_app/lib/data/new_tracker.dart` (`healthConsent` field; `NewTrackerSettings.template(t, …, healthConsent: false)`; wire `'healthConsent': true`), `flutter_app/lib/providers/pages_provider.dart` (`createFirstTracker`/`createPage`: a template `cycle` without `healthConsent` creates nothing and returns null — the invariant), `flutter_app/lib/widgets/create_tracker_dialog.dart` (`_createTemplate`: for `cycle`, `HealthConsentDialog.show` first; « Annuler » → back to the sheet, `_busy` false), Create: `flutter_app/lib/widgets/health_consent_dialog.dart`, `flutter_app/lib/providers/language_provider.dart` (keys `healthConsent.title/body/accept/cancel/policy`, four languages)
- Test: `flutter_app/test/create_tracker_dialog_test.dart`, `flutter_app/test/pages_provider_test.dart` (or the provider's existing test file), `flutter_app/test/local_store_test.dart`, `flutter_app/test/health_consent_dialog_test.dart`

**Interfaces:**
- Consumes: Task 1's wire.
- Produces: `HealthConsentDialog.show(BuildContext) → Future<bool>` (true only on « J'accepte »); `PageModel.healthConsentAt: String?`.

The dialog's words (French; the three others say the same):
- title « Données de santé »
- body « Un tracker Cycle garde des données de santé : les jours de vos règles et leur intensité. Elles sont gardées avec votre compte, sur notre serveur en France, pour les retrouver sur vos appareils. Elles ne sont jamais partagées ni utilisées pour la publicité, et supprimer le tracker les efface. »
- a link « Politique de confidentialité » (the policy's page, as the paywall opens it)
- buttons « Annuler » / « J'accepte »

- [ ] Step 1: failing tests — Cycle sheet « Créer » shows the dialog and creates nothing yet; « Annuler » creates nothing, the sheet keeps its name and « Créer » shows the dialog again; « J'accepte » creates the tracker and its `page.create` carries `healthConsent: true` and the local row a date; another template (Sommeil) shows no dialog and sends no flag; `createFirstTracker` with template cycle and no consent returns null and records nothing; a server row's `healthConsentAt` is kept locally and exported in the copy; the four languages have the five keys.
- [ ] Step 2: run, see them fail.
- [ ] Step 3: implement.
- [ ] Step 4: `cd flutter_app && flutter analyze && flutter test` → all pass. PNG check of the dialog at 320 px, light and Noir (temporary render test, deleted after the look).
- [ ] Step 5: commit « The consent before a Cycle tracker (open points, task 2). »

### Task 3: The restore key for accounts without an identity

**Files:**
- Modify: `backend/src/env.ts` (or where `RESTORE_KEYS` is read: `RESTORE_KEYS_INVISIBLE`, default on, `off` turns it off), `backend/src/routes/auth.ts` (`restoreKeyField(req, sessionId, kind)`: nothing said to an invisible account when the switch is off; `/restore`: an invisible account refused `not_here` when off), its 7 callers pass the account's kind, `set-prod-env.sh` comment if it lists switches
- Modify: `flutter_app/lib/services/restore_key.dart` (`forInvisible = true`, its doc: decided 2026-12-08, the server's switch)
- Test: `backend/src/routes/auth.restore.test.ts` (or the file that tests `/restore` and `restoreKey`), `flutter_app/test/` files that build `ApiService.custom` without `restoreInvisible` and expect the old default

**Interfaces:**
- Produces: env `RESTORE_KEYS_INVISIBLE`; unchanged wire otherwise (an absent `restoreKey` already means « make none »).

- [ ] Step 1: failing tests — with the switch off: an invisible account's session answer and refresh carry no `restoreKey`; `/restore` into an invisible account → 409 `not_here`, counted `account.restore.refused.not_here`; attached accounts unchanged; with the switch on (default) both work as today's « constant on » tests. App: the default `ApiService` makes a key for an invisible profile carrying `restoreKey: false`, none for one without the field.
- [ ] Step 2: run, see them fail.
- [ ] Step 3: implement.
- [ ] Step 4: backend tests, smoke (`SMOKE_BASE=http://localhost:3001 … npx tsx scripts/smoke.ts`), 20 sync scenarios, app suite, e2e (`flutter test integration/backend_e2e_test.dart`).
- [ ] Step 5: commit « The restore key for accounts without an identity, on (open points, task 3). »

### Task 4: Policy, register, FABLE, changelogs

**Files:**
- Modify: `backend/src/routes/legal.ts` (four languages: section 2's restore key no longer « when you are signed in to an account » — also an account without an address; a health paragraph: Cycle data are health data, kept on the explicit consent given when the tracker is made, the date kept with it, used only to show it and compute its stats on the phone, never shared nor used for ads, withdrawn by deleting the tracker), `backend/scripts/smoke.ts` (checks the two new sentences), `docs/REGISTRE.md` (fiche 3: decision, legal basis art. 9(2)(a), `health_consent_at`, the short impact analysis — data, purposes, necessity, risks incl. two Androids on one invisible account, measures, conclusion, why Humeur and Sommeil are not treated as health data; the restore key fiche: invisible accounts too; « Écarts connus »: Cycle row closed, ad-consent row and « L'inscription dit si une adresse… » row updated to what the release did, Cloudflare row closed from its DPA Annex 1 and the Email Routing docs), `docs/FABLE.md` (forInvisible decided + switch; Charles's console steps before the release: Play « Health apps » declaration — Period Tracking, Sleep management, Activity and fitness; Play Data safety « Health info » and « Fitness info », optional, App functionality, not shared; App Store privacy « Health » and « Fitness », linked to the user, App Functionality; device tests for the consent and the invisible restore), `docs/superpowers/specs/2026-11-25-account-later-design.md` (a dated note under the Android non-goal), `flutter_app/CHANGELOG.md`, `backend/CHANGELOG.md`
- [ ] Step 1: smoke checks first (fail against the old policy).
- [ ] Step 2: write; restart the local backend; smoke passes.
- [ ] Step 3: commit « Policy, register and FABLE for the open points (open points, task 4). »

---

## Après la relecture des choix (prevails over the tasks above)

Opus read the plan against the code (2026-12-08). On `forInvisible`: turning it on needs no other gate — the signed assertion over a fresh challenge, against the public half of a live session, is the door; `holds` only carries principle 7's second clause (« jamais sans que la personne l'ait demandé sur l'appareil qui la trouve »), at the same trust level as on iPhone. What changes is privacy: a shared Google account or backup gives a live shared invisible account — the impact analysis says so.

Decided (each a ruling in the ledger):

1. **Every path carries the consent** (I1, I2, I3). The page.create wire takes `healthConsent: true` and, when the phone already holds one, `healthConsentAt` (ISO); the server keeps a valid given date not in the future, else its clock. A fresh creation sends only the flag (the server's clock). `LocalStore._pageSettingsOf` gives both (so the copy export and the rejoin carry the date); the copy import (`copies.ts`) keeps the date the same way. `SyncService.sendAbsorbed` (H25) builds its `page.create` from the absorbed copy's row — template, settings, legends' settings, rhythm subject, consent — and its confirmed filling follows as `page.settings fillConfirmed` (a chantier 5 bug, fixed here: such a tracker came back as a plain one).
2. **The dialog** (I4, I7), French (the three others alike): title « Données de santé »; body « Un tracker Cycle note des données de santé : les jours de vos règles et leur intensité. Pour vous les montrer sur vos appareils, nous les gardons sur notre serveur en France, avec ou sans compte. Nous ne les partageons avec personne et ne les utilisons jamais pour la publicité. Vous pouvez retirer votre accord à tout moment en supprimant le tracker : ses données sont alors effacées. Sans votre accord, le tracker n'est pas créé ; rien d'autre ne change. Si vous avez moins de 15 ans, demandez à un parent avant d'accepter. »; the question « Acceptez-vous que Dian Dian garde ces données ? »; the link « Politique de confidentialité »; buttons « Annuler » / « J'accepte ».
3. **No count of Cycle** (I5): a Cycle tracker is never counted by template — `tracker.created.template.cycle` is not counted, and `prod-trackers.sql` folds `cycle` out of its totals. Health data serve only the person. Only a defect is counted: a `page.create` of template cycle without the flag → `tracker.cycle_without_consent` (M7), so a missed path shows in the prod numbers.
4. **The impact analysis** (I6, I7, I8, I9, M9) in fiche 3: WP248 criteria (sensitive data yes; vulnerable people possible — minors; large scale no; no profiling, no automated decision, no innovative technology) → a short analysis, no full AIPD, no prior consultation; risks: a server breach, a phone in other hands, two Androids sharing an invisible account (restore key), a shared Google account or backup restored on someone else's phone, the take-back of a purchase giving a copy to whoever holds the same store account (kept: it is the recovery path of a lost key — documented), copies left in another account and 30 days of backups after a deletion; remedies (an identity, then « Déconnecter mes autres appareils »; deleting the tracker); minors (under 15 in France: with a parent — the dialog and the policy say it); Vultr's data processing addendum still to be signed (Charles, a ticket — before the release); Humeur, Sommeil, Émotions (Fatigue, Stress, Tristesse) and Sport's « Malade » are a residual risk accepted with free text: self-described states or a day's reason, no condition inferred, nothing computed about health — no dialog for them.
5. **The switch** (M1, M2, M3): `RESTORE_KEYS_INVISIBLE` in `backend/src/lib/env.ts`; `restoreKeyField` takes the kind its 6 callers already compute through `profileOf`; with the switch off, an invisible account is told nothing, `/restore-key/options` and `/restore-key` refuse it, `/restore` answers `not_here` and counts `account.restore.refused.invisible_off`.
6. **Policy** (M4, M5): section 2's restore key without « when you are signed in », and what makes the server forget it for an account without an identity (deleting the data, an identity added elsewhere, the session running out); the health paragraph says that a deletion does not reach the copies other accounts hold (the original of a provisional account, a take-back) and that backups keep it 30 days; a minors line.
7. **Register rows** (M6): the Écarts row's Cycle half closed, its free-text half restated as an accepted residual risk; ad consent and sign-up rows updated to what the release did; Cloudflare's row closed with what its docs say; the AdMob boxes confirmed by Charles.
8. **Charles's steps before the release** (M8, I8), in FABLE: Vultr's DPA ticket; Play « Health apps » (Period Tracking, Sleep Management, Activity and Fitness); Data safety « Health info » and « Fitness info » (optional, App functionality, not shared); App Store privacy « Health » and « Fitness » (linked, App Functionality, no tracking); Apple's age-rating answer on « Health or Wellness Topics »; if the App Store category is Health & Fitness, « regulated medical device: No »; the Play offer's tags without `rc-ignore-offer`.
