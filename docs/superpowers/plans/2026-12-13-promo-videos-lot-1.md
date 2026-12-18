# Promo videos, the rest of the first lot — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans
> to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** the eleven other videos (V2–V12), the six slideshows (D1–D6) and
the publication folder of the first lot, in English, then the French
variants, all from the chain that made V1.

**Architecture:** one scene per recording in
`flutter_app/integration_test/promo_clips_app_test.dart` (the real app on the
iPhone 18 Pro simulator, local backend), one entry per video in
`marketing/video/specs.py` (which recording, which part of it, the frame, the
captions), `marketing/video/render.py` for the master file. Slideshows are
composed by Pillow from still captures. A builder writes one folder per post.

**Tech stack:** Flutter `integration_test`, `xcrun simctl`, Python 3 +
Pillow + numpy, ffmpeg 9 (no `drawtext`).

**Spec:** `docs/superpowers/specs/2026-12-13-videos-promo-design.md`. The
first plan and what its build taught:
`docs/superpowers/plans/2026-12-13-promo-video-test.md` (« As built »,
« Second cut »).

## Global constraints

- Everything that reads as the app's screen is a real capture; no clock
  moved, no day seeded ahead; no change under `flutter_app/lib/`.
- A free account with three trackers at most (Mood, Sleep, Reading), default
  theme — except V11 (stats), on the Premium store account, said « Premium »
  in the post's caption.
- No music. The app's sounds where the app plays them; a caption that
  appears may come with `press`. An added sound punctuates the video, never
  a gesture.
- Captions: Silkscreen at multiples of 8 px, ink inside the safe box (x
  65–885, y 270–1130), words about the app, never in the name of an invented
  user, no promise about mood or health.
- A video shows more than one screen where its idea allows it and runs 12 to
  18 s (Charles found 10.9 s « un peu court », and « that's the whole app »
  wrong: the app is more than one gesture). One short by its idea is said so.
- Master: 1080×1920, H.264 High, 60 fps constant, AAC 48 kHz, fast start, no
  provenance metadata (`python3 -m marketing.video.check`).
- Trial renders go to the session scratchpad; only finished pieces go to
  `marketing/out/social/`. Passwords stay in `marketing/out/*.txt`.
- iPhone 18 Pro simulator `1470734C-1192-4FA0-BCB2-900CA62C39C0` only; never
  `dart format`; `flutter analyze` and the unit tests are the gates.
- Every rendered video is looked at by me on contact sheets before it is
  shown, and passes the master check.

## Review focus

1. A pop-up of the app opens by itself in a recording (the Premium pop-up
   after today is coloured on a free account, the reminders proposal, a tip):
   every scene starts with the prefs that silence them, and each contact
   sheet is checked for one.
2. A tap dropped while an animation plays (screen morph 420 ms, zoom 440 ms,
   dialog 300 ms): a mark that changed nothing must fail the render
   (`change_time` raises), never get a sound.
3. A text finder that matches twice during a morph or behind a dialog:
   finders are scoped (`find.descendant(of: dialog …)`) or keyed.
4. A scene run a second time on an account the first run changed (a filled
   week, a created tracker, a note): each scene names its seed and asserts
   its starting state.
5. A French caption wider than its place: `render.caption` sizes or refuses;
   the test over every caption of every video in every language stays green.

## What the app offers (reconnaissance, 2026-12-13)

- The list's year arrows have no bound: 2027 is reachable today, a tracker
  opened there shows an empty 2027 grid, and a future day fills with the
  brush like any other (no guard in `_onDay`). Arrows: `find.text('>')` /
  `find.text('<')` on the list; sound `step_next` / `step_prev`.
- Year grid cells: `Key('grid.day.<month>-<day>')`, today `grid.today`; the
  brush fills an empty day in the year view too. A filled day opens the
  editor. No drag-to-fill; a horizontal swipe on the year grid turns the year.
- TODAY in the side panel opens the editor, it does not use the brush.
- Week row `week.row.<i>` (0 Monday): an empty day without a brush opens the
  editor in edit mode (legend rows, a `TextField`, Cancel / OK; OK saves and
  closes, sound `dot_fill`); a saved note shows in the row
  (`week.comment.<i>`) and as a corner dot in the year grid.
- Zoom selector `zoom.level.year|month|week`; deeper plays `panel_open`,
  wider `panel_close`; year → month opens today's month, month → week
  today's week. Month letters `grid.month.<n>`; period arrows inside
  `zoom.period`.
- Creation: `find.byIcon(Icons.add_rounded)` on the list → `CreateTrackerDialog`
  (chips by template title, scoped to the dialog) → sheet → `'Create'`
  (`tracker_create`), then the new tracker opens by itself on the list's
  year. Free limit 3: the account is seeded with two.
- Stats of a tracker: `find.byIcon(Icons.bar_chart).first` in its top bar →
  `StatsScreen`, one scroll view; a Premium account sees every card.
- Never `pumpAndSettle` (marquees loop). Taps during an animation are
  dropped silently.
- The Premium pop-up: silenced by the pref `paywall_seen_day` = today's
  midnight in ISO 8601.

## The pieces

Frame `{'top': 170, 'scale': 0.75}` unless said. English / French captions.
Seeds are options of `backend/scripts/seed-stats-local.ts promo-<lang>@example.com <lang> --replace --free`.

| Piece | Recording (scene) | Seed | What happens | Captions (en / fr) |
|---|---|---|---|---|
| V4 | `three-dots` | `--only=mood,sleep,reading` | From the list, each tracker in turn: open, choose a colour, today's dot in the year grid, back | « Mood. Sleep. Reading. » then « One dot each. » / « Humeur. Sommeil. Lecture. », « Un point chacun. » |
| V12 | `three-dots`, cut to its first tracker, last picture held | same | Open, one dot, back | « The 5-second habit. » then « Open. One dot. Done. » / « L'habitude de 5 secondes. », « Ouvrir. Un point. Fini. » (short by its idea) |
| V6 | `zoom` | same | Year → month → week with the selector, today's dot placed in the week, back to the year | « Zoom from your year to today. » then « Today. » / « Zoomez de l'année à aujourd'hui. », « Aujourd'hui. » |
| V5 | `note` | same | Week view: today's row opens the editor, a colour, a note typed, OK; then the year, where the dot keeps its mark | « Every dot can keep a note. » then « A year you can read back. » / « Chaque point peut garder une note. », « Une année à relire. » |
| V2 | `new-year` | same | Mood's 2026 grid, the period arrow to 2027 (empty), the first dot on 1 January | « January 1st. », « 365 empty dots. », « 364 to go. » / « 1er janvier. », « 365 points vides. », « Plus que 364. » |
| V7 | `template` | `--only=mood,sleep` | The list, the arrow to 2027, « + », the Reading template, Create, the new tracker's empty 2027 grid, its first dot | « Your 2027 tracker, » « ready in 10 seconds. » / « Votre tracker 2027, », « prêt en 10 secondes. » |
| V8 | `years` (each tracker's year held 6 s), Mood's part | `--only=mood,sleep,reading` | A slow move over the 2026 grid, from close to whole | « 2026, in pixels. » then « What will 2027 look like? » / « 2026, en pixels. », « À quoi ressemblera 2027 ? » |
| V9 | `years`, Sleep's part | same | A slow move the other way | « The year-in-pixels page of your bullet journal, without the markers. » / « La page “year in pixels” de votre bullet journal, sans les feutres. » |
| V3 | `year-lapse`, 6× | `--only=mood,sleep,reading --empty-from=2026-01-01` | Mood's empty 2026 fills day by day with the brush, speeded up; one fill sound kept per month; label « time-lapse » | « A whole year, » « one dot a day. » / « Toute une année, », « un point par jour. » |
| V10 | `sleep-week` | `--empty-from=<Monday>` | Sleep's week fills, then its year (V1's scene on another tracker) | « No ads. », « No account needed. », « Just dots. » / « Sans pub. », « Sans compte. », « Juste des points. » — published only once Play shows 2.0.0 without « Contains ads » |
| V11 | `stats` (`ACCOUNTS=marketing/out/store-accounts.txt`, prefix `store`) | the store account as it is | Mood's year, the stats icon, the stats page scrolled slowly | « What 365 days look like in numbers. » / « 365 jours, en chiffres. » — « Premium » in the post's caption |

Slideshows, from still captures (`/shot`) of the same accounts, scene
`stills`: the list; each tracker's year, month and week; the editor with a
note; and, on the store account, the year of each template's tracker.

| Piece | Slides |
|---|---|
| D1 | « 5 things worth tracking in 2027 » — title, then five trackers of the app (mood, sleep, reading, exercise, habits), one a slide |
| D2 | « How a year in pixels works » — one day, one colour (the editor); a week; a year |
| D3 | « 9 tracker ideas for 2027 » — the app has nine templates, not twelve: the title follows the app |
| D4 | « One app, three ways to fill a year » — mood, sleep, reading: the same grid |
| D5 | « Your year at a glance » — year, month, week, a day's note |
| D6 | « New Year reset checklist » — a list on paper (no screen), the grid as third slide |

## Tasks

### Task 1: what every scene needs

**Files:** `flutter_app/integration_test/promo_clips_app_test.dart`,
`marketing/video/render.py`, `marketing/video/draw.py`,
`marketing/video/test_video.py`.

- [ ] The scenes' common start sets `paywall_seen_day` to today's midnight
  (`DateTime(y, m, d).toIso8601String()`), besides the prefs it already sets.
- [ ] Scene helpers: open a tracker by its card, go back, choose a legend,
  each sending its mark (label, sound) and dispatching the gesture as the
  device's; a wait that pumps frames (never `pumpAndSettle`).
- [ ] `render`: `'speed': n` reads one frame in `n` (marks and anchors in
  the video's time); a caption's `'size'` forces its size (the « time-lapse »
  label, 24 px); a mark whose `sound` is empty stays silent and unchecked.
- [ ] Tests: `speed` halves the marks' instants at 2; a forced size is used
  and still refused off the 8 px grid; the whole suite green.
- [ ] Commit.

### Tasks 2–10: one recording each

In this order: `three-dots` (V4, V12), `zoom` (V6), `note` (V5), `new-year`
(V2), `template` (V7), `years` (V8, V9), `year-lapse` (V3), `sleep-week`
(V10), `stats` (V11). For each:

- [ ] Write the scene: it asserts its starting state (today empty, two
  trackers, an empty year…) before `/rec/start`, and fails with a message
  that names the seed to run.
- [ ] `flutter analyze integration_test/promo_clips_app_test.dart` → no issue.
- [ ] Seed, then `zsh marketing/shots/run-clips.zsh <sim> en "$PWD/marketing/out/social/raw" <scene>` → « All tests passed ».
- [ ] Add the video's entry (or entries) to `specs.py`; the caption test
  runs over it.
- [ ] Render to the scratchpad, `python3 -m marketing.video.check` → « valid
  master ».
- [ ] Contact sheet (one frame in ten, every frame of one gesture, the
  passage to the end card) read by me: no pop-up, no tip, no crosshair, the
  paper seamless under a dialog's veil, captions clear of what matters.
- [ ] Commit the scene and the spec.

### Task 11: slideshows

**Files:** `marketing/video/slides.py` (new), its tests in `test_video.py`,
scene `stills` in the capture test.

- [ ] `slides.compose(piece, lang) -> list[Image]` at 1080×1920; a slide is
  a title on paper, or a real capture on paper with a caption sticker; the
  last slide is the end card's final picture. `slides.fit(image, (1080,
  1350))` for Instagram: the same slide recomposed, not cropped through text.
- [ ] `slides.video(images, path)`: each slide 2.5 s, `press` at each
  change, the master's encoding (`render.encode`).
- [ ] Tests: every slide has its text inside the safe box of its format;
  the video passes `check`.
- [ ] Read every slide myself; commit.

### Task 12: the publication folder

**Files:** `marketing/video/lot.py` (the posts: date, piece, the words for
each network, in English), `marketing/video/publish.py`, tests.

- [ ] `publish.build(posts, rendered_dir, out_dir)` writes
  `<out>/<date>-<piece>-<name>/` with the files to upload, the cover,
  `tiktok.txt`, `instagram.txt` (5 hashtags at most), `youtube.txt` (title
  ≤ 100, description with the link), `pinterest.txt` (title ≤ 100,
  description ≤ 500, link, board), and `<out>/index.csv` (date, piece, kind,
  folder, one column per network to tick).
- [ ] Links: `https://diandian.overridedev.com/?utm_source=<network>&utm_medium=social&utm_campaign=videos-<lang>`
  (one campaign per network and language, as the pins' `mood-en`; the App
  Store sees the network alone, `ct=<source>`).
- [ ] Calendar: 22 December to 7 January, one post a day; V2, V7, V8, D1,
  D3, D6 between 26 December and 3 January; V10 last and marked « waits for
  Google Play ».
- [ ] Tests: limits refused with the post's name; a missing rendered file
  is an error, not an empty folder.
- [ ] Build the lot into `marketing/out/social/`; commit the code.

### Task 13: French

- [ ] Each scene captured on `promo-fr` (`store-fr` for stats), each video
  rendered with `--lang fr`, each read on its contact sheet (French words
  are wider: placements may differ). Slideshows in French. They go to the
  French Pinterest board only.

### Task 14: closing

- [ ] `python3 -m unittest marketing.video.test_video`, `flutter analyze`,
  `flutter test test/store_listing_test.dart`, `npx tsc --noEmit` in backend.
- [ ] A fresh reviewer reads the branch (`feat/promo-videos` against
  master); findings fixed, Minor ones too.
- [ ] Memory and the handoff updated; Charles is asked before the merge and
  the push.

## As built (2026-12-14)

Where the build left the tasks above, and why. The design's « Tel que
construit » has what changed for the pieces themselves.

- **V11** is filmed on the promo account seeded without `--free` (Premium
  by the local test subscription), then put back to free — not on the store
  account: the same three trackers as the other videos, and `ACCOUNTS` stays
  the promo file for every scene.
- **Scenes refuse another start** (review): each checks the account before
  it records (its trackers, free or Premium, no hole at the end of the
  year), the lot's year (`_lotYear`: after 2026 only `years` plays, on
  2026), and a Sunday for `note` and `stills`. The time-lapse reads the
  server's copy again once recorded: every day must hold the colour it was
  given. `REHEARSAL=1` plays a scene on any day into `rehearsal/`.
- **The launcher** exits with the test's code, refuses a port already taken,
  and replaces a recording only when its scene ended well.
- **Names**: no `slides.fit`. `slides.compose(piece, lang, kind)` lays each
  format out by itself (`'tall'` 1080×1920, `'feed'` 1080×1350), and
  `slides.publish(piece, lang, directory, photos=…)` writes a piece's files.
  `publish.build(posts, out_dir, lang)` renders each piece itself, in a
  folder of its own inside `out_dir`, and replaces the piece's former files
  only once it is whole; the index is written first.
- **Pinterest** takes a slideshow as its video (the `.mp4`, first slide as
  cover): a carousel there holds five images at most.
- **French** goes to the French Pinterest board alone: a video's `.mp4`, a
  slideshow's `.mp4` and its cover. No Instagram slides in French.
- **Calendar**: eighteen posts, 22 December to 8 January; V10 last.
- **Text**: an accent over a capital and a comma's tail are part of a
  caption (the first French slides showed them cut): the sticker makes room
  for them.
- **Tests**: every mark a video names is one its scene notes, read from the
  scenes' source; the renderer end to end on a recording the test makes.
