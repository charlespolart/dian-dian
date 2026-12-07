# Rappels (chantier 4) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** At most two local reminders a day (morning, evening), each only while one of its trackers still waits for today's colour, scheduled three ahead then silent, with a last message ten days after the last opening; asked for after a first day is coloured, set in Réglages › Rappels.

**Architecture:** Everything is on the phone (spec, approach 1). A pure function computes, from the clock, the account's creation day, the last opening, the trackers (their `reminder`, today's day, their last day) and the device's settings, the list of notifications to schedule; a thin service hands that list to `flutter_local_notifications` behind a seam. A scheduler recomputes it on every opening, every day set or cleared, every sync that brings days, every settings change. The account's creation date comes from the server's profile. A prompt screen, after a coloured day, precedes the system dialog.

**Tech Stack:** Flutter 3.47.5 / Dart 3.13; `flutter_local_notifications` 23.0.4, `timezone` 0.11.2, `flutter_timezone` 5.1.1 (latest on pub.dev, read 2026-12-07); Android AGP 9.1.1, compileSdk 37, `desugar_jdk_libs` 2.1.4; iOS 15, UIScene. Backend Node/Express (one field).

**Spec:** `docs/superpowers/specs/2026-11-23-reminders-design.md` (updated 2026-11-24, « Passe de confirmation du 2026-11-25 » prevails: one single release), `docs/CONFIRMATION.md` points 14–16. The per-tracker `reminder` and `cadence` already exist (chantier 5 lot 1: `pages.reminder`, `PageModel.reminder`, `PagesProvider.updateSettings`, the « Rappel » rows of the create sheet and the tracker settings).

## Global Constraints

- At most two notifications a day, one per moment; never one per tracker; a tracker on Non is never named and never triggers one.
- Hours for everyone: morning 9:00, evening 20:30 by default, changed in Réglages › Rappels; schedule with `AndroidScheduleMode.inexactAllowWhileIdle`; declare neither `SCHEDULE_EXACT_ALARM` nor `USE_EXACT_ALARM`; one Android channel « Rappels » (default importance, visibility private, category reminder); iOS alert and sound, no badge, `requestAlertPermission/Sound/Badge: false` at initialisation (the one iOS dialog is never spent by it).
- Never on the account's creation day; the next three due moments only; the last message at last opening + 10 days, at the evening hour (morning if no tracker has the evening), at most one every 60 days.
- Tone: no guilt, no « oublié », « ne cassez pas », « vous nous manquez », « dernière chance », no promotion, no streak, no reward promised. French says vous; the app's Chinese says 你.
- « Nommer mes trackers » off by default; names first, two at most, then « + N ».
- The settings (switch, hours, names) are local to the device; the moment of each tracker is synced (already).
- Four languages (en, fr, zh-CN, zh-TW), 8 to 10 texts per language for the named reminders, written in each language.
- Never `dart format`; never read or set the `vip` flag (tests included: grep the diff); never read `backend/.env`; no deploy; device tests at the end of the release.

## Review Focus

1. The day of a change of time (Europe/Paris, last Sunday of March and of October) → 9:00 and 20:30 stay the wall-clock hours → Task 2, test « a change of time keeps the hours ».
2. A tracker coloured on another device before its reminder → the next sync reschedules without it; all filled → that moment is not scheduled → Task 4, test « a sync that brings today's day takes the reminder away ».
3. Permission withdrawn in the system settings while reminders are on → detected on return to the foreground, `reminder.permission_revoked`, nothing scheduled, the settings say it in one line → Task 4 and Task 6, tests.
4. A tracker locked by the free limit, deleted, or set to Non between scheduling and the tap → never named when scheduled; a tap opens the list when the tracker to open no longer qualifies → Task 2 and Task 4, tests.
5. An account whose creation date is unknown (invisible account born offline, before its first network contact) → today counts as its creation day (no reminder today) → Task 1 and Task 2, tests.

---

### Task 1: The account's creation date

**Files:** `backend/src/routes/auth.ts` (`ProfileUser`, `profileOf`), `backend/scripts/smoke.ts`; `flutter_app/lib/providers/auth_provider.dart` (`_applyProfile`), its test.
**Interfaces — produces:** profile field `createdAt` (ISO string) on `/me`, the session answers and the refresh answer; `AuthProvider.accountCreatedOn` (`DateTime?`, a local calendar day), cached per account in SharedPreferences `account_created_at_<userId>`; unknown → null (Task 2 treats null as today).
- [ ] Steps: smoke asserts `createdAt` on `/me` and after a sign-in; `auth_provider_test` « the account's creation day is kept, offline too » RED → GREEN.

### Task 2: The plan of the reminders (pure) and their texts

**Files:** `flutter_app/lib/data/reminder_plan.dart`, `flutter_app/lib/data/reminder_texts.dart`; tests `reminder_plan_test.dart`, `reminder_texts_test.dart`.
**Interfaces — produces:**
- `ReminderTracker {String id, String title, Reminder reminder, bool filledToday, DateTime? lastDay, DateTime createdOn, bool locked}`;
- `ReminderSettings {bool enabled, ({int h, int m}) morning, ({int h, int m}) evening, bool nameTrackers}` (defaults 9:00, 20:30, names off);
- `List<PlannedReminder> planReminders({required DateTime now, DateTime? accountCreatedOn, required DateTime lastOpen, required List<ReminderTracker> trackers, required ReminderSettings settings, DateTime? lastFinalAt, required Map<String, DateTime> textsUsed, required Language lang})` → `PlannedReminder {int id, DateTime at, ReminderMoment moment (morning|evening|finalMessage), String body, String textId}` — ids 1, 2, 3 for the three reminders in time order, 9 for the last message.
- Rules: a tracker counts when its reminder is the moment's, it is not locked, and it is not abandoned (no day in the last 14 days and created more than 14 days ago; `lastDay` is the tracker's latest coloured day ≤ today, read from the days, never `lastCellAt`); a moment of today is due if its hour is still ahead and one of its trackers is not filled today; a moment of a later day is due if it has a counting tracker; never on the creation day (null = today); the next three due moments; then the last message at `lastOpen + 10 days` at the evening hour (morning if no tracker counts in the evening), unless `lastFinalAt` is within 60 days; nothing at all when `enabled` is false or no tracker counts.
- Texts: `reminderTexts(Language)` → per language, the named texts (one tracker, two, more than two « A, B + N », a morning one, a routine one « avant de dormir », a positive fact « {n} jours coloriés ce mois-ci » used only when n ≥ 5), the two generic ones (one tracker / several, when names are off), the last message. A text is chosen per scheduled moment: never the one used the previous day, the least recently used first (`textsUsed`: textId → last day used).
- [ ] Steps: tests with the spec's examples (Sommeil morning + Humeur evening, open at 14:00 with Sommeil filled → this evening, tomorrow morning, tomorrow evening; only Humeur evening → three evenings); creation day; 14 days; locked and Non never named; names off → generic; three names → « A, B + 1 »; the last message and its 60 days; a change of time keeps the hours (DST, Europe/Paris); every text exists in four languages, fr has no tu and none of the forbidden words, the names line fits ~45 characters before « + N » — RED → GREEN.

### Task 3: The notifications on the phone

**Files:** `flutter_app/pubspec.yaml`, `flutter_app/lib/services/reminders.dart` (service + seam), `test/reminder_fakes.dart`, `test/reminders_test.dart`; native: `android/app/build.gradle.kts` (core library desugaring, `desugar_jdk_libs` 2.1.4), `android/app/src/main/AndroidManifest.xml` (`RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver`), `ios/Runner/AppDelegate.swift` (`UNUserNotificationCenter.current().delegate`).
**Interfaces — produces:** `abstract class NotificationsDevice { Future<void> init(void Function(String? payload) onTap); Future<String?> launchPayload(); Future<void> schedule(PlannedReminder r, {required String payload}); Future<void> cancel(List<int> ids); Future<NotifyPermission> status(); Future<NotifyPermission> request(); Future<void> openSettings(); }`, `enum NotifyPermission { granted, denied, unknown }`; `Reminders` (singleton with `Reminders.custom(device:, clock:)`): `apply(List<PlannedReminder>)` cancels ids 1–3 and 9 then schedules, `permission()`, `askSystem()` (Android: counts the refusals in `reminders_system_refusals`; after one, the caller shows the explanation first), `openSystemSettings()`, `tapPayloads` stream. The payload is the moment (`morning`, `evening`, `final`).
- [ ] Steps: tests on the fake (apply cancels then schedules exactly the plan; a second apply replaces; nothing scheduled when the permission is not granted); `flutter build apk --release` (R8, desugaring) and `flutter build ios --no-codesign` succeed — RED → GREEN.

### Task 4: The cycle on the phone

**Files:** `flutter_app/lib/services/reminder_scheduler.dart`, `lib/main.dart` (start, `onResume`, tap routing, `app.open`), `lib/services/sync_service.dart` (a hook after news), tests `reminder_scheduler_test.dart`.
**Interfaces — consumes:** Tasks 1–3. **Produces:** `ReminderScheduler` (listens to `PagesProvider`, `CellsProvider`, the settings; debounced 1 s; `opened()` on landing and on resume): records the last opening (`reminders_last_open`), marks the last message sent when the app opens after its time (`reminders_final_at`), builds the `ReminderTracker`s (filled today from `CellsProvider.cellsFor`, last day from the days, locked from `PremiumProvider.lockedTrackerIds`), calls `planReminders`, keeps the texts used, `Reminders.apply`. Events: `app.open` (at most once per calendar day and device), `reminder.tap.<moment>`, `reminder.open_2h`, `reminder.silence_return`, `reminder.final_open_48h`, `reminder.permission_revoked`. A tap: recompute that moment's empty trackers for today; exactly one, open and not locked → open it on today's year; otherwise the list.
- [ ] Steps: tests (a day set reschedules; a sync that brings today's day takes the reminder away; permission withdrawn → event and nothing scheduled; the opening events; a tap opens the one tracker, or the list when it was deleted, locked or filled) — RED → GREEN.

### Task 5: Asking (the prompt)

**Files:** `flutter_app/lib/widgets/reminder_prompt.dart`, `lib/main.dart` (after a coloured day, within `_proposedThisOpening`), `language_provider.dart`, tests `reminder_prompt_test.dart`.
**Produces:** after a day coloured (not cleared) in a session, when at least one tracker has a reminder and nothing else is on top (`ModalRoute.isCurrent`, app resumed, no proposal yet this opening): the screen « Un petit rappel ? » (title « Nouveau : un petit rappel » when the account has days before today), the trackers with their moment and hour, « Heures et trackers se changent dans Réglages › Rappels. », the switch « Nommer mes trackers » (off), « Oui, me le rappeler » / « Pas maintenant ». Only « Oui » asks the system; Android after one refusal: an explanation screen first; refused twice: nothing more. « Pas maintenant »: once more at a coloured day of a later opening, then never. Events `reminder.prompt_shown|prompt_yes|prompt_later`, `reminder.permission_granted|permission_denied`.
- [ ] Steps: widget tests (shown after a day, not before; not when no tracker has a reminder; not over a dialog; « Pas maintenant » then once more at a later opening, then never; « Oui » asks once; the Android explanation after a refusal; the « Nouveau » title) — RED → GREEN.

### Task 6: Réglages › Rappels

**Files:** `flutter_app/lib/widgets/reminders_settings.dart`, `lib/screens/settings_screen.dart` (after `SoundsSettings`), `language_provider.dart`, test `reminders_settings_test.dart`.
**Produces:** the switch, Matin and Soir with a time picker, « Nommer mes trackers » (« sur l'écran verrouillé aussi »), « Chaque tracker » with Non / Matin / Soir (`PagesProvider.updateSettings`), the line « Au plus deux rappels par jour, chacun seulement si un de ses trackers attend encore sa couleur du jour. »; refused by the system: one line and « Ouvrir les réglages » (on a tap only). Turning the switch on asks as the prompt's « Oui » does; off: `reminder.disabled`.
- [ ] Steps: widget tests RED → GREEN.

### Task 7: Register, policy, roadmap, changelogs

**Files:** `docs/REGISTRE.md` (fiche 3 « Sur le téléphone »: the reminders' settings and what they schedule stay on the phone; fiche 7: the new events), `backend/src/routes/legal.ts` (four languages: local reminders, names only if chosen, nothing sent but the counters), `docs/FABLE.md` (device tests: Android 13+, a refusal then the explanation, a reboot, a change of time, an iPhone with the one dialog; row 4 built), the spec (built), both changelogs.
