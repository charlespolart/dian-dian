# Astuces, lot 1 (chantier 8) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show the app's hidden features one at a time, in context, each ending when the person does the gesture: tips 1, 2, 3, 4, 8 and 9 of the path, the notebook (Réglages › Astuces) with the four gestures off the path, and the three events per tip.

**Architecture:** Everything is on the phone. A pure module (`lib/data/tips.dart`) holds the tips, the usage names, the per-account record (« le relevé ») and the rules: which tip, if any, may show now. A per-account journal (`lib/services/tip_journal.dart`, an app provider like `ReminderScheduler`) keeps the record in SharedPreferences, counts usage days and openings, notes usages, sends the events. A host widget (`lib/widgets/tip_host.dart`) on each screen that has tips watches the screen's touches (idle 1.5 s, a gesture in progress, a touch elsewhere) and draws the tip above the content (`Overlay`): a blinking dashed frame, a one-sentence bubble, a ghost finger for a swipe, then the success. Screens register their targets by key or rect.

**Tech Stack:** Flutter 3.47.5 / Dart 3.13, provider, shared_preferences. No backend change (see « Decisions », 1).

**Spec:** `docs/superpowers/specs/2026-11-25-feature-tips-design.md` (« Passe de confirmation du 2026-11-25 » prevails: single release, tip 8 aims at the settings wheel, tip 4 says « vue Mois »); mock-ups https://claude.ai/artifact/3HsujtgXLrre5FbtaViGmE (they prevail for the look); `docs/CONFIRMATION.md` points 30–32; `docs/FABLE.md` row 8. Already built: the day editor's real-day navigation (`stepDay`, chantier 2, point 27); the tracker settings wheel (`Icons.tune`, `TrackerSettingsSheet`, chantier 5 lot 1); `Cadence` on pages (null = daily); the reminders prompt (`ReminderProposer`, chantier 4); the full copy of every year on the phone (chantier 10).

## Global Constraints

- One tip at a time; at most one per opening of the app (a launch, or a return to the foreground after 30 minutes or more in the background); the brush's two steps count as one; tips tried in the path's order: 1 `other_day`, 2 `today_button`, 3 `brush`, 4 `comment`, 8 `tracker_settings`, 9 `second_tracker` (5, 6, 7 are lot 2).
- Never a tip whose final usage is in the record; never on the calendar day another window showed (what's new, the reminders prompt; later the Premium pop-up and « stats prêtes »), except tip 1 on the account's first day; never during a gesture, never over another window (tip 4 lives in the day's window), never on the paywall; never a Premium feature.
- After 1.5 s without a touch once the arrival animations end; at once for tip 4 (the day's window opens) and tip 9 (arrival on the list).
- A touch elsewhere than the target or the bubble makes it leave, and that touch acts normally; leaving the screen or the app makes it leave: « ignored », back once at the earliest two calendar days later, never after two showings. « Compris » puts it away for good.
- Tips 1, 2, 3 only on trackers « tous les jours » (cadence daily or never asked).
- Look (mock-ups prevail): frame dashed 2 pt, accent, 3 pt around the target, target corners + 3 pt, halo 3 pt of the accent mixed toward the theme's background (never white or black); blinks 0.66 s shown, 0.44 s at 22 %, no fade; at most three frames. Bubble: `shell` background, accent border 1.5 pt, corners 11 pt, at most 230 pt wide; « ASTUCE » in pixel font with the step (« 1/2 »); one sentence in dot font 14 pt; « COMPRIS » bottom right; a 9 pt square arrow rotated toward the frame; on the tip's side, flips when room lacks, never covers the target, 8 pt from the edges. Arrival: fade, bubble 0.9 → 1, `AppMotion.quick`. Success: frame filled `okText` (new theme colour, mixed toward the background, checked on the seven themes), « ✓ C'EST ÇA ! » plus the success sentence if any, 1.2 s (2.5 s with a sentence), then 200 ms out; `SoundCue.select` sound and vibration if enabled. Reduce motion: no blink, ghost finger still mid-gesture, no growth.
- Events (existing route, `EventsService.track`): `tip.shown.<id>`, `tip.done.<id>`, `tip.dismissed.<id>` (« Compris »); from the notebook the same names + `.notebook`. Nothing else sent.
- Texts in four languages under `tip.`; French and English say vous / you; the app's Chinese says 你.
- Never `dart format`; never read or set the `vip` flag (tests included: grep the diff; `TrackerHarness(vip:)` is a trap); never read `backend/.env`; no deploy; device tests at the end of the release.

## Decisions (mine, for the choices review)

1. **No backend.** The spec's `cells_total` and `has_comment` in the bootstrap assumed one year on the phone; since chantier 10 the app no longer reads the bootstrap and holds every year of every tracker. Both are computed on the phone (`CellsProvider`, all years). Tips wait until the phone has its full copy (`SyncService.hasFullCopy`), as the reminders do.
2. « In this tracker » conditions read every year of the copy, not only the loaded one.
3. The old-accounts rule runs once per account on this phone: when its record is first made, with the full copy there (a comment → `comment` known; two trackers or more → `second_tracker`; more than 30 cells → `other_day`, `today_button`, `brush`, `tracker_settings`).
4. A shared « day a window showed » record, `lib/data/window_days.dart` (`WindowDays.note(name)`, `WindowDays.lastExcept(...)`), written by what's new and the reminders prompt (replacing `reminders_prompt_shown`, unreleased); chantiers 6 and 5 lot 2 will write theirs.
5. Tip 1's first-day exception: the reminders prompt shown on the account's creation day (`AuthProvider.accountCreatedAt`, local day) does not block tip 1; tip 1 waits for it to close.
6. A tip's « opening » is its own (launch, or ≥ 30 min hidden), not the proposals' day slot (`OpeningSlot`).
7. Tip 3's success sentence names the legend's label; an empty label says « cette couleur ».
8. The one-finger ghost swipe is built here (the notebook's `date_swipe` and `back_edge`); the pinch fingers are lot 2.
9. The notebook lists the six tips built (« x sur 6 ») and the four gestures; lot 2 brings the three zoom tips and « x sur 9 ».
10. The record lives in SharedPreferences per account (`features_used_<id>`, `tips_<id>`, `usage_days_<id>`, `tips_last_tracker_<id>`) and goes with a deleted account (as `account_created_at_<id>`).
11. `fill.grid` is noted when a colour is set in a day's window opened by touching that day; the window opened by Aujourd'hui (`fill.today` at the touch) or by a reminder notes neither.

## Review Focus

1. The person touches the very target while the tip shows (a cell for tip 1, the colour for tip 3) → the touch acts and the tip succeeds; nothing is swallowed → Task 4, tests « the target's touch acts and succeeds ».
2. A second window opens over the tracker while a tip shows (the day's window, the settings sheet) → the tip leaves as ignored, never drawn over the window → Task 4, test.
3. An account whose full copy is not on the phone yet (offline first launch, a new phone) → no tip, and the old-accounts rule waits for the copy → Task 2, test.
4. Two accounts on one phone, or a sign-out mid-tip → each account its own record; the tip leaves at the session's end → Task 2, test.
5. A small phone in landscape, a target near an edge → the bubble flips, never covers the target, stays 8 pt from the edges → Task 3, placement tests.

---

### Task 1: The tips, the record and the rules (pure)

**Files:** create `flutter_app/lib/data/tips.dart`, `flutter_app/test/tips_test.dart`.
**Interfaces — produces:** `enum TipId { otherDay, todayButton, brush, comment, trackerSettings, secondTracker, dateSwipe, reorder, rename, backEdge }` with `wire` (`other_day`, …), `path` (the six in order), `finalUsages` (the usages that end it: `fill.grid|fill.brush`, `fill.today`, `fill.brush`, `comment.add`, `tracker.settings`, `tracker.create`; gestures `editor.date_swipe`, `tracker.reorder`, `tracker.rename`, `nav.back_edge`); `class Usage` (the name constants of the spec's table that lot 1 notes); `class TipRecord { Map<String,int> used (≤ 99); Map<TipId, TipState> tips; int usageDays; DateTime? lastUsageDay; toJson/fromJson }`, `class TipState { int shows; DateTime? lastShown; TipEnd? end }` (`done`, `dismissed`); `class TipFacts` (the screen: `screen` list / tracker / dayWindow; the tracker: `daily`, `emptyRecent` (the empty days of the last seven, yesterday first, after its first point), `colouredDays`, `todayEmpty`, `lastColour`; the account: `cellsTotal`, `hasComment`, `trackers`; the window: `existingCell`); `TipId? nextTip({TipFacts facts, TipRecord record, DateTime now, bool openingTaken, DateTime? otherWindowOn, bool firstDayException})`; `TipRecord seedOldAccount(TipRecord r, {int cellsTotal, bool hasComment, int trackers})`; `bool known(TipRecord r, TipId id)`.
- [ ] Tests (RED → GREEN): each tip's conditions as the spec's table (1: an empty day among the last seven, ends with grid or brush; 2: from the 2nd usage day, today empty; 3: two empty recent days after the first point, or three `fill.grid`; 4: ≥ 5 cells, no comment in the account; 8: ≥ 10 coloured days in this tracker, ≥ 4 usage days; 9: list, ≥ 3 usage days, ≥ 5 cells, one tracker); the order (the first that qualifies); never if known; never twice in an opening; never the day of another window, except tip 1 under the first-day exception; ignored → back once ≥ 2 calendar days later, never after two showings; done or dismissed → never; occasional trackers → no tip 1–3; old account seeds (30 / 31 cells, a comment, two trackers); usage counts capped at 99; the record round-trips JSON.

### Task 2: The journal (per account, on the phone)

**Files:** create `flutter_app/lib/services/tip_journal.dart`, `flutter_app/lib/data/window_days.dart`; modify `lib/data/reminder_proposer.dart` (note `WindowDays`), `lib/main.dart` (provider, session start/end, opening on show, what's new notes `WindowDays`), `lib/providers/auth_provider.dart` (a deleted account takes its tip keys); tests `test/tip_journal_test.dart`, `test/window_days_test.dart`, `test/reminder_proposer_test.dart`.
**Interfaces — produces:** `class TipJournal extends ChangeNotifier` (ctor: cells, pages, sync-ready getter, track, clock, `accountCreatedAt` getter); `sessionStarted(userId)`, `sessionEnded()`, `opened()` / `hidden()` (the 30-minute rule), `note(String usage)` (ends a showing tip in success), `TipId? propose(TipFacts facts)` (asks Task 1 with the record, the opening and `WindowDays`; marks shown, sends `tip.shown.<id>`), `succeeded(id)`, `dismissed(id)` (« Compris »), `ignored(id)`, `notebookShown(id)` (no rhythm, `.notebook` events), `showing` (the tip now, for the host), `known(id)`, `cellsTotal`, `hasComment` (from the copy, every year), `ready` (session, full copy); `WindowDays.note(String window, {DateTime? at})`, `WindowDays.last({Set<String> except})`.
- [ ] Tests (RED → GREEN): the record per account persists and reloads; two accounts apart; a usage day counted once per calendar day; an opening is a launch or a return after ≥ 30 min (29 min is not); a usage while a tip shows → `tip.done.<id>` and done; before it → known, never shown; « Compris » → `tip.dismissed.<id>`; ignored → no event; notebook → `.notebook` names and no rhythm; not ready (no full copy) → nothing proposed and no old-account seed; the seed once the copy is there; the session's end leaves the tip; a deleted account loses its keys; the reminders prompt and what's new write `WindowDays`.

### Task 3: The look (frame, bubble, finger, success)

**Files:** modify `flutter_app/lib/theme/app_theme.dart` (`okText` on the seven themes); create `flutter_app/lib/widgets/tip_overlay.dart`; tests `test/tip_overlay_test.dart`, `test/app_theme_test.dart` (or the theme test that exists).
**Interfaces — produces:** `AppColors.okText`; `Rect placeBubble({required List<Rect> targets, required Size bubble, required Size screen, required EdgeInsets safe, required AxisDirection side})` (pure); `class TipOverlay extends StatefulWidget` (targets, sentence, step, side, `finger: TipFinger?` (`swipe` from → to), `success: String?`, `onUnderstood`, `onSuccessShown`); `TipOverlay` blinks with a `Ticker`-free `AnimationController` in two steps, respects `AppMotion.reduced`.
- [ ] Tests (RED → GREEN): placement (preferred side, flips when room lacks, never overlaps a target, 8 pt from the edges, at most 230 wide) at 360×640, 390×844 and 844×390; three frames at most; the blink's two states and reduce motion (no blink, finger mid-gesture); « COMPRIS » calls back; success shows « ✓ C'EST ÇA ! » and the sentence, then leaves after 1.2 s / 2.5 s; `okText` differs from the background and from the accent on every theme and is mixed toward the background; render once to PNG and look at it (light and dark), then delete the temporary test.

### Task 4: The host and the tracker screen (tips 1, 2, 3, 8)

**Files:** create `flutter_app/lib/widgets/tip_host.dart`; modify `lib/screens/tracker_screen.dart` (targets: a cell's rect from `TrackerGridGeometry`, Aujourd'hui, the legend chips, the wheel; usages `fill.brush`, `fill.today`, `legend.editor`, `tracker.settings`, `tracker.rename`), `lib/widgets/cell_editor_dialog.dart` (`fromDay` flag → `fill.grid` when a colour is set), `lib/widgets/tracker_settings_sheet.dart` (« Modifier la légende › » notes `legend.editor`), `lib/providers/language_provider.dart` (`tip.*`); tests `test/tip_host_test.dart`, `test/tracker_screen_test.dart`.
**Interfaces — consumes:** Task 2's journal, Task 3's overlay. **Produces:** `TipHost({child, screen, facts: TipFacts Function(), targets: List<Rect> Function(TipId, int step), sideOf})`, wrapping a screen's content; a `Listener` (never absorbing) for idle and touches; leaves on a route pushed above (`ModalRoute.of(context).isCurrent`), on hide, on dispose.
- [ ] Tests (RED → GREEN): tip 1 shows after 1.5 s still on a fresh daily tracker with yesterday empty, not before, not during a touch; touching the framed cell opens the day's window and, once coloured, the tip succeeds (Review Focus 1); a window over the screen → ignored, not drawn (Review Focus 2); tip 2 on the 2nd usage day frames Aujourd'hui, its touch succeeds; tip 3 step 1 frames the last colour, its touch passes to step 2 with up to three empty days framed, a brushed cell succeeds with the colour's sentence, putting the brush away ignores it; tip 8 frames the wheel; an occasional tracker shows none of 1–3; a touch elsewhere leaves and acts.

### Task 5: The day's window and the list (tips 4 and 9)

**Files:** modify `lib/widgets/cell_editor_dialog.dart` (tip 4 at opening: the comment field or « + commentaire », the bubble under the buttons; usages `comment.add`, `editor.date_swipe`), `lib/screens/page_list_screen.dart` (tip 9 on the + button at arrival; usages `tracker.create`, `tracker.reorder`), `lib/main.dart` (`nav.back_edge` from `BackSwipe`, `tips_last_tracker_<id>`); tests `test/cell_editor_dialog_test.dart` (or the editor's test that exists), `test/page_list_screen_test.dart`.
- [ ] Tests (RED → GREEN): tip 4 at once when the window opens with ≥ 5 cells and no comment, on the field (new day) or « + commentaire » (coloured day); a comment saved succeeds; « vue Mois » sentence; tip 9 at arrival on the list with one tracker, ≥ 3 usage days, ≥ 5 cells; creating a tracker succeeds and never leads to the paywall; a second tracker present → never; the usages noted (date swipe, reorder, create).

### Task 6: The notebook (Réglages › Astuces)

**Files:** create `lib/screens/tips_notebook_screen.dart`; modify `lib/screens/settings_screen.dart` (the line « Astuces » with « x sur 6 »), `lib/main.dart` (« Montrer » routes: the last opened tracker on this year, the list, today's window, then plays the tip without rhythm), `lib/providers/language_provider.dart`; test `test/tips_notebook_test.dart`.
- [ ] Tests (RED → GREEN): the six tips in order with ✓ for known ones and « MONTRER » otherwise, the progress bar, the four gestures with « MONTRER »; « Montrer » closes the settings and plays the tip at its place with `.notebook` events, its success ticks the line; the gestures' finger (date swipe, back edge); no tracker yet → « Montrer » of a tracker tip opens the list.

### Task 7: Register, policy, FABLE, changelogs

**Files:** `docs/REGISTRE.md` (fiche 3: the record's keys on the phone; fiche 7: `tip.shown|done|dismissed.<id>[.notebook]`), `backend/src/routes/legal.ts` (four languages: the tips' events), `backend/scripts/prod-events.sql` (comment), `docs/FABLE.md` (row 8 lot 1 built; device tests), the spec (built note), `flutter_app/CHANGELOG.md`, `backend/CHANGELOG.md` (policy).
- [ ] Backend unit tests (the register's test) and the app suite green; commit with the ledger line.

## Après la relecture des choix (2026-12-07)

Relecture Opus du plan, du code et des maquettes. Ce qui suit **prévaut** sur
les tâches ci-dessus quand ils diffèrent.

**Lecture et compte**
- Prêt = `SyncService.activated != null` (la copie complète appliquée ; un compte neuf l'est tout de suite), revu à chaque notification de `CellsProvider` ; pas de `hasFullCopy`. `cellsTotal` = `CellsProvider.totalDots` ; `hasComment` = un nouveau getter sur toutes les années.
- Astuce 1 : les jours vides d'hier à sept jours avant, visibles dans l'année affichée (jour 0 compris : la seule case est celle du jour). Astuce 3 : les jours vides d'aujourd'hui et des six d'avant, après le premier point (la maquette encadre le jour même). Astuces 1 et 2 : seulement si le tracker a au moins une légende.
- La graine des comptes anciens : en « tenues pour connues » (jamais en faux usages), une fois `activated != null`, pour le compte de la session.

**Fenêtres et rythme**
- `WindowDays.note(window)` / `WindowDays.last()` ; l'invitation note aussi la sienne ; le journal garde le dernier jour en mémoire (lu au début de session, mis à jour à chaque note). Les chantiers 5 (lots 2–3) et 6 noteront « stats prêtes » et la pop-up : une ligne dans FABLE.
- Exception du premier jour : `ReminderProposer.busy` (en attente ou affichée) ; l'astuce 1 attend qu'elle soit fausse.
- Une ouverture : un lancement, ou un retour après 30 min ou plus **cachée** (`onHide`, pas `inactive`). Un jour d'usage se compte aussi au changement de jour sans nouvelle ouverture.
- La porte des astuces (`mayShow`, donnée par le shell) : `_landed`, rien au-dessus (`Navigator.canPop` faux ; l'astuce 4 vit dans sa fenêtre), `_invitation.busy` faux, `ReminderProposer.busy` faux, app au premier plan. Inversement, la proposition des rappels attend qu'aucune astuce ne soit affichée ni en réussite.
- Une fenêtre que l'app ouvre d'elle-même pendant une astuce l'**interrompt** : elle part sans compter de sortie (le relevé revient à l'avant).
- Arrivée finie : l'écran du tracker attend la fin de son `_reveal` ; la liste, la fin de son entrée ; l'astuce 4, la fin de l'animation de la route de la fenêtre. Le minuteur des 1,5 s repart quand la porte s'ouvre ou que le journal devient prêt.
- Saisie : un champ de texte avec le focus, ou un clavier ouvert (`viewInsets.bottom > 0`), compte comme un geste en cours.

**L'état armé et la réussite**
- Un appui sur la cible (son rect gonflé à 44 pt au moins) **arme** l'astuce : cadre et bulle se cachent. Si aucune fenêtre ne s'ouvre et aucun usage n'arrive, elle revient au relâcher. Si une fenêtre s'ouvre, elle attend : l'usage final la termine (relevé et `tip.done` aussitôt) ; la fenêtre refermée sans l'usage → « ignorée ».
- La réussite (cadre plein `okText` — trait plein, `okText` poussé **loin** du fond, comme le code de la tâche 3 —, « C'EST ÇA ! », le son et la vibration de `SoundCue.select` quand l'aspect de réussite commence) se joue quand l'écran de la cible redevient l'écran courant ; elle est sautée si l'écran est parti (astuce 9 vers le nouveau tracker, bord de retour).
- Le pinceau : `TrackerScreen` signale le changement de `_selectedLegendId` ; une couleur touchée (l'encadrée ou une autre) → étape 2 avec elle ; cibles de l'étape 2 = ses jours (trois au plus), sinon le premier jour vide d'avant aujourd'hui visible ; pinceau rangé sans case → ignorée ; réussite : le cadre passe sur la puce de la couleur du pinceau, la phrase la nomme (étiquette vide : « cette couleur ») ; une sortie, un `tip.shown.brush`. Un pinceau déjà actif quand l'astuce 3 se qualifie : étape 2 d'emblée.
- Astuce 4 : dans sa fenêtre, les lignes de couleur et le champ commentaire sont neutres (ne la font pas partir) ; Annuler, les flèches ou le glissement de date, la barrière : ailleurs.
- Le dessin : dans une `Stack` de l'écran (jamais l'`Overlay` racine, qui resterait au-dessus des fenêtres poussées ensuite) ; pour l'astuce 4, autour de l'`AppDialog` dans la route de la fenêtre. Un `Listener` translucide à la racine de l'hôte ; seuls la bulle et « COMPRIS » prennent les touchers ; le succès se décide par l'usage, jamais par le toucher.
- Les cibles sont remesurées à chaque reconstruction et toutes les 300 ms tant que l'astuce est là ; une cible hors de l'écran → pas d'astuce. Clés globales par `State` seulement, jamais dans `TrackerGrid` (la case se calcule par `TrackerGridGeometry`).
- Le clignotement : deux états menés par un `Timer` (pas un contrôleur qui redessine chaque image). Réduire les animations : sortie à zéro aussi.
- Les bords : la bannière pub (`AdBannerWidget.reservedHeight`) s'ajoute au bas protégé ; la barre d'annulation et le toast de synchro, passagers, sont acceptés.
- Astuce 8 : la bulle sous la roue en portrait.
- Accessibilité : la bulle est une région annoncée (`Semantics(liveRegion)`), « COMPRIS » un bouton.

**Usages, précisions**
- `fill.today` dans le `onTap` du bouton Aujourd'hui seulement (pas le chemin du rappel) ; `fromDay` sur les ouvertures de la grille ; seul le OK du mode saisie note `fill.grid` (pas le OK du commentaire en mode vue).
- `tracker.rename` : le titre et le `_saveName` des réglages, seulement si le nom change.
- `legend.editor` : pas à la création (`page_list_screen.dart:221`), pas sur « du plus au moins » (`verifyOrder`).
- `nav.back_edge` : les deux `BackSwipe` et le retour système d'Android (`PopScope`).
- `editor.date_swipe` : `SwipeNav` distingue le glissement des flèches (un rappel à part).

**Le carnet**
- « x sur N » se calcule sur la liste des astuces du chemin. « Compris » depuis le carnet range aussi l'astuce du chemin.
- `tips_last_tracker_<id>` vérifié à l'usage : supprimé ou verrouillé → le premier tracker libre, sinon la liste. Repli des cibles : astuce 1 → le jour vide le plus récent avant aujourd'hui dans l'année, sinon la case du jour ; astuce 3 → la puce de la première couleur ; un tracker sans légende → la liste ; `comment` sur un jour déjà commenté → son commentaire ; `reorder` avec un seul tracker : joué quand même.

**Tests et autres**
- Les téléphones sont en portrait (`orientation_policy.dart`) : tailles d'essai 320×568, 390×844, 834×1194, 1194×834 ; une tablette qui tourne replace l'astuce.
- `TipHost` lit le journal en option : absent, il ne fait rien (les tests existants restent tels quels ; ceux des astuces l'activent).
- Le journal vient après `SyncService` dans les fournisseurs (ou le lit tard).
- Un test que toutes les clés `tip.*` existent dans les quatre langues ; la relecture du français et de l'anglais par Charles dans la liste de fin de release (FABLE).
- `tip.shown` part quand l'astuce paraît ; hors ligne, les événements se perdent (documenté).
- Tâche 7 : « pas de logique serveur » ; le texte de la politique part avec la release du backend ; FABLE ligne 8, `CONFIRMATION.md` et la spec corrigés (plus de champs du bootstrap).
