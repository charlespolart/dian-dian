# Premium pop-up (chantier 6) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Now and then, right after a free person colours today's day, offer Premium once per reason (`trackers`, `stats_ready`, `link_found`, `year_end_<year>`). The offer shows their own data where there is some. It is rare: at most one every two weeks, one per opening, never in the first three days, and nothing more after two refusals in a row. The server remembers it for every device and it can be tuned without a new version of the app.

**Architecture:** The server keeps the pop-ups' memory on the account (`users` columns) and its settings in environment switches. It hands both to the app in the profile as an `upsell` block, and gives each pop-up through a claim (`POST /api/auth/upsell`, the invitation's pattern). The answer is reported to `POST /api/auth/upsell/answer`. The app decides which reason is due with a pure function over its full copy (lot 2's `firstPremiumReady`, lot 3's `accountLinks`). An `UpsellProposer` (the `ReminderProposer`'s pattern) waits for a free screen, claims, shows the `UpsellDialog`, and reports the answer. The paywall it opens names the pop-up in its purchase events.

**Tech Stack:** Node/Express/drizzle (migration generated), Flutter 3.47.5 / Dart 3.13.

**Spec:** `docs/superpowers/specs/2026-11-23-premium-popup-design.md`. Its « Passe de confirmation du 2026-11-25 » and `docs/CONFIRMATION.md` (points 14, 23, decisions 3 and 5) prevail. Also read the stats spec's lot 2 and lot 3 notes (`2026-11-24-stats-design.md`), the tips spec's « Les jours des fenêtres » (`2026-11-25-feature-tips-design.md`), and the paywall plan (`2026-12-07-paywall.md`: `PaywallDialog.header` was left for this chantier).

## Global Constraints

- Triggers (spec, « Déclencheurs »), each once per account:
  - `trackers`: 3 trackers or more, and at least 5 coloured dates among the 14 last days, today included, all trackers together.
  - `stats_ready`: the first Premium card ready on the tracker just coloured.
  - `link_found`: the first link between two trackers.
  - `year_end`: 26 December to 7 January, 30 coloured dates in the year; only from the end of 2027 (Charles, 2026-11-23), event named with the year.
- Guardrails (spec, « Garde-fous »):
  - Nothing before 3 days after the account was made.
  - At most one pop-up every 14 days, and at most one per opening.
  - Never in the opening of the reminders' prompt (the prompt has priority).
  - Never on a day a Premium wall was seen.
  - Nothing after 2 refusals in a row; this stop is final, but can be reset remotely.
  - Never for a Premium account, and never offline.
- The pop-up's button reads « Essayer 7 jours gratuits » when RevenueCat says the trial is available, « Découvrir » otherwise. « Plus tard » and closing are both refusals.
- Events: `upsell.<trigger>.shown`, `.tapped`, `.dismissed`.
- Four languages: French vous, the app's Chinese 你, the policy's 您. Never `dart format`. Never read or set the `vip` flag, tests included: grep the diff. Migrations generated, never written by hand. No deploy. Device tests at the end of the release. The register and the policy follow the data.

## Decisions (mine, for the choices review)

1. **The memory lives on the account, not in `events`.** The spec computed the history from the `events` table. That table is written for nothing when the person objected (fiche 7), it is purged at 13 months, and its purpose is measurement only. The account gets four columns instead:
   - `upsell_shown text[]`: the triggers shown, `year_end_2027` with its year;
   - `upsell_last_at timestamptz`: the last pop-up;
   - `upsell_refusals smallint`: refusals in a row;
   - `upsell_refused_at timestamptz`: the last refusal.

   They are service data of the account (register fiche 2). They go with the account. A join keeps the surviving account's memory.
2. **The settings are environment switches read at start**, like `RESTORE_KEYS*`. Changing one means a restart of the backend, never a new version of the app.

   | Switch | Default | What it does |
   |---|---|---|
   | `UPSELL` | `on` | General kill switch |
   | `UPSELL_TRIGGERS` | `trackers,stats_ready,link_found,year_end` | Triggers that are on |
   | `UPSELL_AFTER_DAYS` | `3` | Days after the account was made |
   | `UPSELL_EVERY_DAYS` | `14` | Days between two pop-ups |
   | `UPSELL_REFUSALS` | `2` | Refusals in a row before the stop |
   | `UPSELL_REFUSALS_SINCE` | (none) | ISO date: refusals before it no longer count. This is the remote reset |
   | `UPSELL_TRACKERS_DAYS` | `5` | Coloured dates needed for `trackers` |
   | `UPSELL_TRACKERS_WINDOW` | `14` | Days counted back for `trackers` |
   | `UPSELL_YEAR_END_DAYS` | `30` | Coloured dates needed for `year_end` |

   Without the block (an older server), the app shows nothing: a pop-up is always claimed from the server.
3. **The profile carries `upsell`** (every answer that carries the profile):
   - `on`: the switch on, not Premium, the stop not reached;
   - `from`: ISO date, the later of the creation plus the delay and the last pop-up plus the interval;
   - `shown`: the triggers already shown;
   - `triggers`: the triggers that are on;
   - `trackers: {days, window}` and `yearEnd: {days}`.

   The claim and the answer return the same block, so the app stays current without a new fetch.
4. **The claim is one conditional `UPDATE`.**
   - **The request.** `POST /api/auth/upsell {trigger}`, where the trigger is `trackers`, `stats_ready`, `link_found` or `year_end_<yyyy>`.
   - **What the `UPDATE` checks, in its `WHERE`:**
     - the switch and the trigger are on;
     - `created_at` ≤ now − the delay;
     - `upsell_last_at` is null, or ≤ now − the interval;
     - the refusals counted are below the limit (refusals count only when `upsell_refused_at` ≥ `UPSELL_REFUSALS_SINCE`);
     - the trigger is not in `upsell_shown`.
   - **Premium.** Asked of `hasActiveSubscription` just before: a Premium account is never claimed.
   - **The answer.** `{claimed, upsell}`. Two phones claiming together: only one gets it.
   - **The person's reply.** `POST /api/auth/upsell/answer {trigger, tapped}`: `tapped` resets the refusals, otherwise one refusal more and its date. Only for a trigger already shown; any other trigger is a no-op that returns 204.
   - **Trigger names.** A `year_end_<yyyy>` older than this year, or one before 2027, is refused with 400.
5. **The moment.** It waits for a day coloured (not erased) whose date is today, on any tracker, seen from the shell's `CellsProvider.lastChange` after the reminders' prompt had its turn.
   - **The gate** is the reminders' gate:
     - landed, on the list or a tracker, nothing above, the app in front;
     - no invitation, prompt or tip busy;
     - plus: not offline, not Premium, not the web build, and no Premium wall seen today (`PaywallDialog` notes its day; the pop-up's own walls do not count).
   - **Waiting.** If the gate is closed, it retries every 300 ms, like the reminders' prompt: the day editor is usually still open.
   - **The opening.** One per opening (`OpeningSlot`, shared). The pop-up takes the opening when its claim succeeds. A claim refused, or failing offline, ends this opening's try; a later opening's coloured day tries again.
   - **Window days.** It notes `WindowDays.note('premium_popup')`, and also `stats_ready` for that trigger, so no tip comes that day. The tips' gate adds `!upsell.busy`.
6. **Which trigger** (a pure `dueUpsell`, first match). Each one only if it is in `triggers` and not yet `shown`:
   1. `year_end_<y>`: today between 26 December and 7 January; `y` is December's year and is ≥ 2027; at least `yearEnd.days` coloured dates in `y`, all trackers.
   2. `stats_ready`: `firstPremiumReady` on the tracker just coloured, for today's year.
   3. `link_found`: `accountLinks` over every tracker, locked ones counted and never returned (`locked:`), for today's year: its first link.
   4. `trackers`: 3 trackers or more, and `trackers.days` coloured dates among the last `trackers.window` days, today included.

   The year-end comes first because its window is short. Then the most personal reason, then the rarest, then the limit.
7. **The pop-up** (`UpsellDialog`, through `showAppDialog`: its sound and its morph).

   | Trigger | Title | Body |
   |---|---|---|
   | `trackers` | « Trackers illimités » | « Vous avez vos 3 trackers. Avec Premium, ajoutez-en autant que vous voulez — pour toujours avec l'achat unique. » |
   | `stats_ready` | « Nouveau pour {tracker} » | « Une stat Premium est prête : {card title}. », then the card itself on the person's data (`statsCard`, not an example, no action), then « Premium la tient à jour, avec la tendance, les jours de la semaine et les liens avec vos autres trackers. » |
   | `link_found` | « Un lien apparaît » | « Un lien apparaît entre Sommeil et Humeur. Sur 62 jours notés dans les deux. Premium vous montre lequel, avec ses comptes. » |
   | `year_end` | « Votre année {y} » | « Votre année {y} est complète — gardez-la en image avec Premium. » |

   - **Before showing**, the proposer asks for the trial's eligibility, through RevenueCat's offerings, with 8 s at most. If unknown, the button reads « Découvrir ».
   - **« Plus tard »**, the barrier or back: `dismissed`.
   - **The button**: `tapped`, then the paywall, with the pop-up's first line as its header (the card itself for `stats_ready`).
8. **The paywall names the pop-up** through three walls:
   - `Wall.upsellTrackers('upsell_trackers', 'premium.feature.trackers')`, which says the limit too (`aboutTrackers`);
   - `Wall.upsellStats('upsell_stats', 'premium.feature.stats')`;
   - `Wall.upsellExport('upsell_export', 'premium.feature.export')`.

   So `purchase.upsell_stats.yearly.done` ties a purchase to its pop-up (the spec's « relier un achat à une pop-up »).
9. **Where it's written down.**
   - The policy, four languages: the account's data (« Pop-ups Premium : lesquelles ont été montrées, quand, et combien de refus de suite ») and the events (a Premium pop-up shown, tapped, put away).
   - The register: fiche 2 (`users`) and fiche 7 (names).
   - `scripts/prod-events.sql`: names `upsell.*`, as read-only as the others.
   - FABLE: row 6 built; the switches for Charles; the device tests.

## Review Focus

1. **Two phones of one account colour today's day at the same moment.** One pop-up at most. The 14 days and the « shown once » hold across both. → Task 1 (smoke: two claims, one `claimed`).
2. **The reminders' prompt and a trigger are due at the same coloured day.** The prompt shows. No pop-up that opening, and no pop-up after the prompt is answered. → Task 5 test.
3. **The person bought Premium on another device, and this phone's profile is older.** The claim is refused and nothing shows. Offline, or the claim's answer lost: nothing shows. → Task 1 (smoke: an active subscription refuses) and Task 3 tests.
4. **Year end.**
   - 3 January 2028 counts 2027's coloured dates;
   - 26 December 2026 and 3 January 2027 propose nothing;
   - `year_end_2026` is refused by the server.

   → Task 2 and Task 1 tests.
5. **A two-year-old account, at its first coloured day after the update.**
   - It may get `stats_ready` (spec: the stats are new for everyone).
   - An account made today: nothing for 3 days, on any device.
   - After two « Plus tard », nothing more, until `UPSELL_REFUSALS_SINCE` is moved past them.

   → Task 1 and Task 3 tests.

---

### Task 1: The server's memory, settings, profile block, claim and answer

**Files:** `backend/src/db/schema.ts` (four `users` columns; migration via `npm run db:generate`), `backend/src/lib/env.ts` (the switches), create `backend/src/lib/upsell.ts` + `backend/src/lib/upsell.test.ts`, `backend/src/routes/auth.ts` (`profileOf` gains `upsell`; the two routes), `backend/.env.example`, `backend/scripts/smoke.ts`.
**Interfaces — produces:**
- `type UpsellSettings = {on, triggers: string[], afterDays, everyDays, refusals, refusalsSince: Date | null, trackersDays, trackersWindow, yearEndDays}` and `upsellSettings(env)`.
- `isTrigger(name: string, now: Date): boolean` accepts `trackers`, `stats_ready`, `link_found`, and `year_end_<yyyy>` with 2027 ≤ yyyy, where yyyy is this year or, before 8 January, last year.
- `upsellBlock(user, settings, premium: boolean, now)` returns `{on, from, shown, triggers, trackers: {days, window}, yearEnd: {days}}`.
- `refusalsCounted(user, settings)` returns the refusals in a row, counted only when `upsell_refused_at` ≥ `refusalsSince`.
- Routes `POST /api/auth/upsell` → `{claimed, upsell}` and `POST /api/auth/upsell/answer` → `{upsell}`, or 204 for a trigger never shown.
- [ ] Unit tests (RED → GREEN):
  - the block of a new account: `on` true, `from` = creation + 3 days;
  - after a pop-up: `from` = last + 14 days;
  - two refusals: `on` false;
  - refusals before `refusalsSince`: `on` true again;
  - Premium: `on` false;
  - `UPSELL=off`: `on` false;
  - `isTrigger`: `year_end_2027` on 2027-12-26 and on 2028-01-07; not `year_end_2026` on 2026-12-26; not `year_end_2027` on 2028-01-08; not `other`.
- [ ] Smoke (RED → GREEN):
  - a fresh account's claim → `claimed: false`;
  - with `created_at` moved back 4 days → `true`; the same trigger again → `false`; another trigger at once → `false` (14 days);
  - two claims sent together on an account ready → exactly one `true`;
  - `answer` `tapped: false` twice, with `upsell_last_at` moved back each time → the block's `on` is false and a new claim is `false`;
  - an account with an active subscription (the RevenueCat stub) → `false`;
  - `year_end_2026` → 400; a trigger never shown → 204;
  - `/api/auth/me` carries `upsell`.

### Task 2: Which trigger is due (pure)

**Files:** create `flutter_app/lib/data/upsell.dart` + `flutter_app/test/upsell_test.dart`.
**Interfaces — consumes:** `firstPremiumReady` (stats_cards), `accountLinks(..., locked:)` (stats_links), `TrackerDays`. **Produces:**
- `class UpsellState { bool on; DateTime? from; Set<String> shown; Set<String> triggers; int trackersDays, trackersWindow, yearEndDays; static UpsellState? fromJson(Object?) }`. It is null when the block is missing or malformed.
- `sealed class UpsellDue`, with `UpsellTrackers()`, `UpsellStatsReady(TrackerDays t, CardId card)`, `UpsellLink(TrackerLink link)` and `UpsellYearEnd(int year)`. Each has `String get trigger`.
- `UpsellDue? dueUpsell({required UpsellState s, required DateTime now, required List<TrackerDays> trackers, required Set<String> locked, required String colouredPageId})`.
- [ ] Tests (RED → GREEN):
  - **Order.** All due → `year_end_2027` on 2027-12-28. Off season, a ready card and a link → `stats_ready`. Then with `stats_ready` shown → `link_found`. Then → `trackers`.
  - **`trackers`.** 4 coloured dates in the 14 days → none; 5, one of them today → yes; the 15th day back does not count; 2 trackers → none.
  - **`stats_ready`.** Only for the tracker just coloured; another tracker's ready card → not this trigger.
  - **`link_found`.** A link with a locked tracker → none; the same link unlocked → yes.
  - **`year_end`.** 2028-01-03 counts 2027; 2026-12-28 → none; 29 dates → none.
  - **Gates.** `on` false, or `now` before `from` → null. A trigger off or shown is skipped.
  - **`fromJson`.** A missing or malformed block → null.

### Task 3: The proposer and the account's calls

**Files:** `flutter_app/lib/services/api_service.dart` (`claimUpsell`, `answerUpsell`), `flutter_app/lib/providers/auth_provider.dart` (`upsell` from the profile, `claimUpsell`, `answerUpsell` keeping the returned block), create `flutter_app/lib/data/upsell_proposer.dart` + `flutter_app/test/upsell_proposer_test.dart`.
**Interfaces — consumes:** Task 2. **Produces:**
- `class UpsellProposer({required bool Function() mayShowNow, required bool Function() openingTaken, required void Function() take, required UpsellDue? Function(String pageId) due, required Future<bool> Function(String trigger) claim, required Future<bool?> Function(UpsellDue due) show, required Future<void> Function(String trigger, bool tapped) answer, required Future<bool> Function() offline, required void Function(String event) track, DateTime Function()? clock, Duration retryEvery})`.
- Its methods: `dayColoured(String pageId)`, `busy`, `cancel()`.
- `show` returns true when tapped, false when refused, and null when the dialog went away without an answer (the session ended). A null answers nothing.
- [ ] Tests (RED → GREEN):
  - **Nothing due**: no claim.
  - **Gate closed**: it retries, then shows when open.
  - **Opening taken**: no claim.
  - **Offline**: no claim, and the opening is not taken.
  - **Claim refused**: nothing shown, the opening is not taken, and the next coloured day of this opening does not claim again.
  - **Claim accepted**: it takes the opening and tracks `upsell.<t>.shown`. It notes `premium_popup`, plus `stats_ready` for that trigger. Tapped → `answer(t, true)` and `.tapped`. Refused → `answer(t, false)` and `.dismissed`.
  - **`cancel()`** while waiting: nothing shown.
  - **`busy`** while waiting and while showing.

### Task 4: The pop-up, its walls, its words

**Files:** create `flutter_app/lib/widgets/upsell_dialog.dart` + `flutter_app/test/upsell_dialog_test.dart`; `flutter_app/lib/widgets/paywall_dialog.dart` (three walls, `aboutTrackers`, `static DateTime? shownOn` set by every other wall); `flutter_app/lib/providers/language_provider.dart` (`upsell.*`, four languages).
**Interfaces — consumes:** Task 2's `UpsellDue`, `statsCard`, `StatsWords`. **Produces:**
- `static Future<bool?> UpsellDialog.show(BuildContext, UpsellDue due, {required bool trial})`.
- `Wall.upsellTrackers`, `Wall.upsellStats`, `Wall.upsellExport`.
- `Wall forUpsell(UpsellDue)`.
- `PaywallDialog.shownOn`.
- [ ] Tests (RED → GREEN):
  - each trigger's title and lines, in French;
  - `stats_ready` shows the card's key (`stats.card.<id>`), with no « Voir ces jours » and no switch;
  - `trial` true → « Essayer 7 jours gratuits », false → « Découvrir »;
  - « Plus tard » → false; the barrier → false; the button → true;
  - `PaywallDialog.shownOn` is set by `Wall.stats` and not by `Wall.upsellStats`;
  - `aboutTrackers` holds for `upsellTrackers`;
  - every `upsell.*` key exists in the four languages, and none says « gratuit » outside the trial button.
- [ ] Render the four pop-ups to PNG (light and Midnight, 320 wide), look at them, then delete the temporary test.

### Task 5: The shell

**Files:** `flutter_app/lib/main.dart` (the proposer, wired after the reminders' prompt on a coloured day; the tips' gate; the session's end cancels it; the show: eligibility, dialog, paywall with `forUpsell`); a test file for the shell's wiring (`flutter_app/test/upsell_shell_test.dart`, on the existing shell test harness if one fits, else on `UpsellProposer` with the shell's gate functions extracted).
- [ ] Tests (RED → GREEN):
  - a free account ready, today coloured on a tracker → the pop-up shows once the day editor closes;
  - the reminders' prompt due at the same coloured day → the prompt, no pop-up;
  - a tip showing → the pop-up waits;
  - Premium → nothing;
  - a paywall seen earlier today → nothing;
  - tapped → the paywall opens on `upsell_*`.

### Task 6: Policy, register, scripts, FABLE, spec, changelogs

**Files:**
- `backend/src/routes/legal.ts` (the account's pop-up memory and the events, four languages) and `backend/scripts/smoke.ts` (its phrases);
- `docs/REGISTRE.md` (fiches 2 and 7);
- `backend/scripts/prod-events.sql` (`upsell.*`, by trigger: shown, tapped, dismissed, and purchases on `upsell_*` walls);
- `docs/FABLE.md` (row 6 built; the switches in Charles's « Avant la sortie » block; the device tests);
- the spec (« Construit le 2026-12-08 », the decisions that changed it: memory on the account, switches, walls);
- `flutter_app/CHANGELOG.md`, `backend/CHANGELOG.md` (Unreleased).
- [ ] Smoke phrases RED → GREEN; `prodScripts.test.ts` green; backend unit tests, smoke, the app suite and `flutter analyze` green; commit with the ledger line.

## Après la relecture des choix (2026-12-08)

Opus reviewed the plan against the spec and the code. What follows **prevails** over what precedes.

**The Cycle tracker is invisible to the pop-up** (Fable's call: its consent says « ne les utilisons jamais pour la publicité », and fiche 3's impact analysis says « ni statistique, ni publicité »). A tracker of template `cycle`:
- is never a `stats_ready` subject;
- is never in the pop-up's link family: `dueUpsell` computes `accountLinks` over the other trackers only, its own family, because Cycle's p-values could otherwise create or veto a link;
- does not count, nor do its days, toward `trackers` (3 trackers other than Cycle, their coloured dates) or `year_end`.

The rare cost: a link the pop-up names may not be a link on the Stats page, whose family keeps Cycle.

**Server**
- **A join or a merge merges the memory** (`backend/src/lib/joinAccounts.ts`, added to Task 1):
  - the union of `upsell_shown`;
  - the greatest `upsell_last_at`;
  - the greatest refusals, with their date;
  - `upsell_off` if either has it.

  Smoke-tested.
- **A fifth column, `upsell_off boolean`**: a person's objection (« Demandes des personnes » gives the one-line SQL), never reset by `UPSELL_REFUSALS_SINCE`.
- **`ProfileUser`** gets the five fields as required fields, so TypeScript finds every `profileOf` caller. `/refresh` and the login carry the block too (smoke).
- **`from` is a UTC instant.** The block carries `yearEnd: {days, from: 2027}`, so the server is the floor's only source.
- **The server accepts `year_end_<y>`** from 25 December y to 9 January y+1, UTC, with y ≥ the floor. The phone keeps 26 December to 7 January, local.
- **The answer route always returns 200 `{upsell}`**, and it is idempotent:
  - a refusal counts only for the last trigger shown, and only when `upsell_refused_at` is null or older than `upsell_last_at`;
  - `refusals = (upsell_refused_at < SINCE ? 0 : refusals) + 1`;
  - `tapped` sets it to 0.
- **A malformed switch, or an unknown trigger name in `UPSELL_TRIGGERS`, stops the server at start**, naming it.

**The phone**
- **The gate**, beyond the reminders' gate:
  - no other window's day (`WindowDays`: `whats_new`, `reminders`, `invitation`, `premium_popup`) is today: one window a day, across a relaunch;
  - the full copy is here (`SyncService.activated != null`, as the tips wait);
  - for an invisible account, no invitation threshold due and unclaimed (the invitation goes first), and the invitation's gate reads `!upsell.busy`;
  - no Premium wall seen today, kept in `SharedPreferences` under `paywall_seen_day` (outside `window_day_`);
  - not offline, not Premium, not the web build.
- **The moment.** A coloured day of today, then a settle time:
  - the day editor closed;
  - no brush selected in the tracker (or the tracker left);
  - 1.5 s with no cell change and no touch.
- **The waiting ends** when the app is hidden, the session ends, the calendar day changes, or 60 s pass. Nothing is claimed by then, so nothing is used up.
- **The order**: eligibility (`trial: Future<int?> Function()`, the trial's days of the preselected package, 8 s at most) → `busy` → claim → re-check the gate → show. If the gate is closed after a successful claim, the pop-up shows as soon as the screen is free, in this opening.
- **Answers.**
  - The barrier, back and « Plus tard » all return false.
  - The proposer remembers the account that claimed. After a session end or a join, it sends no answer, and the shell removes the pop-up's route.
  - `cancel()` is called at every session end and account change in the shell.
  - A failed answer is kept on the phone (`upsell_pending_answer`, with its account) and sent at the next session of that account.
- **`dueUpsell`** passes the coloured tracker as `pageId` to orient the link, and prefers a link that involves it.
- **`stats_ready`**:
  - `firstPremiumReady` and the card use the same subject (`page.rhythmLegendId`);
  - the card is drawn with `compact: true`;
  - a card that would draw a progress line is never proposed.

**Walls, texts, words**
- **Four walls, one per trigger:** `upsell_trackers` (with `aboutTrackers`), `upsell_stats_ready`, `upsell_link_found`, `upsell_year_end`.
- **Texts:**

  | Trigger | Text |
  |---|---|
  | `trackers`, none locked | « Vous avez vos 3 trackers. Avec Premium, ajoutez-en autant que vous voulez — pour toujours avec l'achat unique. » |
  | `trackers`, some locked | « Vous avez {n} trackers, dont {m} verrouillés. Avec Premium, ils rouvrent tous, et ajoutez-en autant que vous voulez — pour toujours avec l'achat unique. » |
  | `stats_ready` | ends with « Premium la tient à jour, avec toutes les autres stats de {tracker}. » |
  | `link_found` | title « Un lien apparaît »; body « Entre {a} et {b}, sur {n} jours notés dans les deux. Premium vous montre lequel, avec ses comptes. » |
  | `year_end` | « Votre année {y} : {n} jours notés. Gardez vos grilles en image avec Premium. » |

  The button reads « Essayer {days} jours gratuits » (`trialDays`), else « Découvrir ».
- **Accessibility and sizes:**
  - title as a header, the two actions as buttons;
  - rendered at 320×568 and 844×390, light and Midnight, text at 1.3×, both buttons visible.
- **Register, policy, script:**
  - **Fiche 2** gives the memory's purpose and basis: legitimate interest, choosing when to offer Premium.
  - **Fiche 3 and the policy** add the phone's reading of the trackers « pour choisir quand proposer Premium, sur le téléphone, jamais avec un tracker Cycle ».
  - **Fiche 7** names the walls.
  - **`prod-events.sql`** adds, by trigger, the share of accounts that coloured a day in the 7 days after `.shown`, against the 7 days before (Cycle excluded, read-only).
- **Task 5** extracts the shell's gate as a pure function in `lib/data` (a table test), wires it, and tests the wiring through `UpsellProposer`. No test pumps `AppShell`.
- **Kept as the spec decided:** a coloured day of **today** only, without a switch for any day.
