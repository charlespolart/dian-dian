# Promo videos: the chain and the test video (V1) — Implementation Plan

> Executed inline (superpowers:executing-plans), branch `feat/promo-videos`
> (from `docs/ad-plan-research`). Charles, 2026-12-13: « je valide, fait la
> video essai ».

**Goal:** one test video, V1 « One dot a day. That's the whole app. », made
end to end by the chain the design describes, shown to Charles before
anything else of the first lot is built.

**Architecture:** an integration test drives the real app on the iPhone 18
Pro simulator against the local backend; a small server on the Mac records
the simulator's screen and keeps a journal of the gestures. A Python
package reads a raw recording at a constant 60 frames a second, composes
each frame (framing, text, end card) with Pillow and numpy, pipes them to
ffmpeg, and lays the app's own sounds at the instants where the dots change
on screen.

**Tech stack:** Flutter integration_test, `xcrun simctl io recordVideo`,
Python 3 (Pillow 12, numpy 2), ffmpeg 9 (no `drawtext`), tsx for the seed.

**Spec:** `docs/superpowers/specs/2026-12-13-videos-promo-design.md`.

**Scope:** the chain and V1 only. The eleven other videos, the slideshows,
the publication folder and the App Store promotional text come in a second
plan, written once Charles has judged V1 (look, text size, end card, sound).

## Global constraints

- Everything that reads as the app's screen is a real capture. No fake UI,
  no invented data drawn as a screen.
- Never move the Mac's clock, never seed future days. A scene shows a state
  a real user can reach on the day of the capture.
- No app code changes (`flutter_app/lib/`) for a video. The integration
  test and the marketing scripts only.
- No AI-generated content; the only audio is the app's own sounds
  (`flutter_app/assets/sounds/*.wav`).
- Text speaks of the app, never as an invented user. No promise about mood
  or health.
- Simulator: iPhone 18 Pro `1470734C-1192-4FA0-BCB2-900CA62C39C0` only.
  Never the iPad Air, never a new simulator.
- Previews and trial renders go to the session scratchpad, never to
  `marketing/out/`. Raw recordings stay in `marketing/out/social/raw/`
  (git-ignored, durable).
- The promo account's password lives only in
  `marketing/out/promo-accounts.txt` (mode 600), never in the repo or a
  reply.
- Master file: 1080×1920, H.264 High, yuv420p, BT.709, constant 60 fps,
  AAC-LC 48 kHz, faststart.
- Text: Silkscreen, at an integer multiple of 8 px, inside x 65–885,
  y 270–1130.
- Never `dart format`. `flutter analyze` is the gate for the Dart file.

## Review focus

1. A recording stopped by killing the server (not `/rec/stop`) leaves a
   file without its index: `/rec/stop` sends SIGINT and waits; the launcher
   stops a recording still running before it kills the server.
2. A mark whose point never changes on screen (a tap that did nothing):
   the render fails with the mark's label, it does not place a sound at
   the journal's time.
3. A hook too wide for the safe box at the smallest size: the render fails
   with the text, it does not clip or shrink below 8 px multiples.
4. A raw of another size than 1206×2622 (another simulator): the framing
   is refused with both sizes, not cropped out of bounds.
5. A raw whose first seconds are still (variable frame rate): frames are
   read at a constant 60 fps, so times in the journal and frame indices
   agree to one frame.

## Files

| File | Role |
|---|---|
| `backend/scripts/seed-store-accounts.ts` (modify) | optional second argument: the e-mail prefix (`store` by default, `promo` here) |
| `backend/scripts/seed-stats-local.ts` (modify) | `--only=mood,sleep,reading`, `--free` (no test subscription), `--empty-from=YYYY-MM-DD` (no day from that date on) |
| `marketing/shots/shot_server.py` (modify) | `/rec/start`, `/rec/stop`, `/mark` next to `/shot` |
| `marketing/shots/run-clips.zsh` (new) | the launcher, on `run-shots.zsh`'s model |
| `flutter_app/integration_test/promo_clips_app_test.dart` (new) | signs in, plays one scene (`CLIP`), recorded |
| `marketing/video/source.py` (new) | raw → constant-rate sRGB frames; where a mark's dot changes |
| `marketing/video/draw.py` (new) | text in Silkscreen, the end card's frames |
| `marketing/video/render.py` (new) | a spec → the master file; sounds; CLI |
| `marketing/video/specs.py` (new) | one entry per video (V1 for now) |
| `marketing/video/check.py` (new) | the master file's format, by ffprobe |
| `marketing/video/test_video.py` (new) | unittest for the pure parts |

My call, against the design's letter: the free account's data comes from
flags on `seed-stats-local.ts`, not from a new script. Its « one life »
model already gives the three trackers coherent days; a copy would drift.

---

### Task 1: the promo account (free, three trackers, the week to fill left empty)

**Files:** `backend/scripts/seed-store-accounts.ts`, `backend/scripts/seed-stats-local.ts`

**Produces:** `marketing/out/promo-accounts.txt` with lines
`<lang> promo-<lang>@example.com <password>`; the `promo-en` account with
Mood, Sleep, Reading filled from 2025-01-01 up to the day before
`--empty-from`, no subscription.

- [ ] `seed-store-accounts.ts <out file> [prefix]`: `prefix` defaults to
  `store`; e-mails become `<prefix>-<lang>@example.com`.
- [ ] `seed-stats-local.ts`: `--only=<template ids>` keeps those template
  plans, in the catalogue's order, and drops the own trackers; `--free`
  skips the subscription block and sets an existing `local_test`
  subscription of the account inactive; `--empty-from=<date>` caps `last`
  at the day before. Without the flags, nothing changes (the store
  accounts' days stay the same).
- [ ] Run: start the backend's database check (`:5433`), then
  `npx tsx scripts/seed-store-accounts.ts ../marketing/out/promo-accounts.txt promo`
  and `npx tsx scripts/seed-stats-local.ts promo-en@example.com en --replace --free --only=mood,sleep,reading --empty-from=<Monday of the week to fill>`.
  Expected: `Mood: … days`, `Sleep: …`, `Reading: …`, three lines.
- [ ] `npx tsc --noEmit` in `backend/`. Commit.

The week to fill: the latest Monday-to-Sunday week whose seven days are
today or earlier (on a Sunday, the current week; otherwise the one before).

### Task 2: recording and the gesture journal

**Files:** `marketing/shots/shot_server.py`, `marketing/shots/run-clips.zsh`

**Produces (HTTP, port 3999):**
- `GET /rec/start?name=<n>` → starts `xcrun simctl io <sim> recordVideo --codec=h264 --force <out>/<n>.mov`, answers 200 once simctl has printed « Recording started »; 409 if one is running.
- `GET /mark?label=<l>&x=<px>&y=<px>&sound=<cue>` → appends `{t, label, x, y, sound}`, `t` in seconds since the recording started; `x`, `y` in video pixels; 409 if none is running.
- `GET /rec/stop` → SIGINT, waits for simctl to exit, writes `<out>/<n>.json` (`{"name", "marks": [...]}`), 200.
- `/shot` unchanged.

- [ ] Implement the three routes; one recording at a time; the server
  stops a running recording when it receives SIGTERM.
- [ ] `run-clips.zsh <simulator id> <lang> <out dir> <clip> [flutter test args]`:
  as `run-shots.zsh`, with `ACCOUNTS` defaulting to
  `marketing/out/promo-accounts.txt`, and `--dart-define=CLIP=<clip>`.
- [ ] Check by hand: start the server on the booted simulator, `curl`
  start / mark / stop, `ffprobe` the file (1206×2622, h264), read the JSON.
  Commit.

### Task 3: the capture test and the first raw

**Files:** `flutter_app/integration_test/promo_clips_app_test.dart`

**Consumes:** Task 1's account, Task 2's routes.
**Produces:** `marketing/out/social/raw/en-week-fill.mov` + `.json`.

- [ ] The test signs in as `store_shots_app_test.dart` does (what's-new
  and tips seen, English), skipped without `SHOT_EMAIL`. `CLIP=week-fill`:
  open Mood, week level, the week to fill (one step back unless today is a
  Sunday); `/rec/start`; hold 1 s; for each of the seven days: choose the
  legend in the side panel when it differs from the brush in hand (mark,
  sound `select`), touch the day's row (mark at the centre of
  `week.dot.<i>`, sound `dot_fill`), wait 650 ms; hold 1.5 s; `/rec/stop`.
  Moods, Monday to Sunday: Meh, Okay, Good, Good, Low, Okay, Great — the
  header's row of dots, its last one filled today.
- [ ] `flutter analyze integration_test/promo_clips_app_test.dart`: no issue.
- [ ] Run the launcher; `exit=0`. Extract a contact sheet of the raw to the
  scratchpad and look at it: seven fills, no dialog, no tip, no Apple
  Account sheet over the screen.
- [ ] Smoothness (the design's first check): count the distinct frames
  during a dot's pop; under ~30 a second, fall back to still captures for
  that scene and say so. Commit.

### Task 4: the renderer

**Files:** `marketing/video/{__init__,source,draw,render,specs,check,test_video}.py`

**Interfaces:**
- `source.frames(path) -> Iterator[np.ndarray]` — uint8 RGB (H, W, 3), sRGB values (Display P3 primaries converted), constant 60 fps.
- `source.change_time(frames, x, y, after) -> float` — the time of the first frame after `after` whose 9×9 patch at (x, y) differs from the patch at `after`; raises `ValueError(label)` when none does.
- `draw.text_image(text, px, fill, font=FONT_PIXEL) -> PIL.Image` — RGBA; `px` must be a multiple of 8, else `ValueError`.
- `draw.fit_text(text, max_width, sizes=(72, 64, 56, 48, 40)) -> PIL.Image` — the largest size that fits; `ValueError(text)` when none does.
- `draw.end_card(t) -> PIL.Image` — 1080×1920, the header lockup (点点, « Dian Dian », seven mood dots filling one by one, the last one last, the icon small) at time `t` seconds into the card.
- `render.render(spec, lang, out_path) -> None`; CLI `python3 -m marketing.video.render <id> [--lang en] --out <dir>`.
- `check.check(path) -> list[str]` — problems found, empty when the file is a valid master; CLI exits 1 when not empty.

- [ ] Tests first (`python3 -m unittest marketing.video.test_video`):
  `change_time` on synthetic frames (a patch that changes at frame 30 →
  0.5 s; one that never changes → `ValueError`); `text_image` refuses 60 px;
  `fit_text` returns a width ≤ `max_width` and raises on a line no size
  fits; `end_card(0)` shows no filled dot and `end_card(1.0)` seven (count
  by the pixel colour at each dot's centre); framing refuses a 100×100
  source with both sizes in the message.
- [ ] Implement. Frames out go to ffmpeg as raw RGB on a pipe; sounds are
  mixed by ffmpeg (`adelay` + `amix`, `normalize=0`), then `loudnorm`; the
  video is tagged BT.709.
- [ ] `check.py`: width 1080, height 1920, codec h264 / profile High,
  pix_fmt yuv420p, `r_frame_rate` = `avg_frame_rate` = 60/1, colour tags
  bt709, one AAC stream at 48 kHz, `moov` before `mdat`, no metadata key or
  value naming a generator (c2pa, « generated », « ai »). A test renders one
  second of a solid colour with a beep and expects `[]`.
- [ ] All tests pass. Commit.

### Task 5: V1

**Files:** `marketing/video/specs.py`

- [ ] Decide the framing on the raw itself (left to the builder by the
  design): try the candidates as still frames in the scratchpad, keep the
  one where the seven rows, the tracker's name and the hook all read at
  phone size with nothing important under the platforms' buttons.
- [ ] V1's spec: source `en-week-fill`, the framing, the hook « One dot a
  day. » then « That's the whole app. » (French: « Un point par jour. » /
  « C'est toute l'app. »), sounds from the journal, the end card.
- [ ] Render to the scratchpad; `check` → no problem; look at one frame in
  ten, and at every frame around each fill and the cut to the end card.
- [ ] Show Charles the file's path, with what was decided and what is his
  to judge. Commit.

---

## As built (2026-12-13)

All five tasks done; V1 rendered in English and shown to Charles. What
differs from the plan above, and why:

- **Colours.** `source.frames` yields the recording's values as they are.
  The file is tagged Display P3, but the values in it are the app's sRGB
  colours (#FFD43B reads 252, 209, 55): converting them would oversaturate.
  The master is tagged BT.709.
- **Sound.** No `loudnorm`: on a track of sparse short cues it would pump
  the silence. One gain brings the track's peak to -1.5 dBFS, the cues keep
  the balance the app gives them. Both channels are written by the mix
  (ffmpeg's mono-to-stereo lowers the level by 3 dB).
- **Gestures.** `tester.tapAt` draws the live binding's crosshair on the
  screen, so in the recording: the scene's gestures are dispatched as the
  device's own (`shouldPropagateDevicePointerEvents`).
- **Smoothness.** About 50 frames a second during a dot's pop (largest gap
  35 ms): no fall-back to still captures.
- **Framing.** The whole screen under its status bar at 0.75, on the app's
  own paper continued around it (one period of its dot grid, cut from the
  recording). Sunday's line stays above the platforms' captions. Not the
  close-up the design named: the week view's seven lines fill the screen's
  height, a closer frame loses days or needs a moving camera.
- **Captions.** The hook stays for as long as the week fills, in the empty
  band under Thursday's line (it hides nothing); the second line then takes
  Thursday's line whole. The end card's last dot wears today's ring: pale
  yellow alone is lost on the paper.
- **A language is its own recording** (the app's words are on the screen):
  the French V1 needs `run-clips.zsh … fr … week-year-home` on the
  `promo-fr` account; not captured yet.
- **Before each capture of `week-year-home`** the account is seeded again
  (the scene fills the week); the test refuses a week that is not empty.

### Second cut (2026-12-13, after Charles saw the first)

His words: « "that's the whole app", humm nan? Y a pas que ça dans l'app,
comprend pas la phrase. Un peu court la vidéo aussi. » (the first cut: the
week alone, 10.9 s).

- **The scene goes on** (`week-year-home`, in place of `week-fill`): after
  the week, the selector's YEAR (the app's `panel_close`), 3.6 s on the
  year, the top bar's arrow (`tracker_close`), then the list of the three
  trackers. 17.3 s with the end card.
- **The words** are the App Store listing's: « One dot a day. » while the
  week fills, « Your year in colors. » on the year, « Track anything. » on
  the list (French: « Un point par jour. », « Votre année en couleurs. »,
  « Suivez ce que vous voulez. »). Nothing says the app is only this.
- **Framing from y 170** (just under the Dynamic Island) instead of 215:
  the list's header keeps its logo whole. Where the screen's edge is not
  paper (that header, a band across the screen), the edge's colour goes on
  to the frame's sides (`render.framed`).
- **A caption is sized to its place**: off the frame's centre it has less
  room in the safe box and takes a smaller size; above or below the box it
  is refused (`render.caption`). A test runs every caption of every video,
  in every language.
- The year's caption covers three lines of the grid (days 14 to 16): the
  card has no empty place at that level, and under it is the platforms'.

Commands, from the repository's root:

    (cd backend && npx tsx scripts/seed-stats-local.ts promo-en@example.com en --replace --free --only=mood,sleep,reading --empty-from=<Monday>)
    zsh marketing/shots/run-clips.zsh <simulator> en "$PWD/marketing/out/social/raw" week-year-home
    python3 -m marketing.video.render v1 --lang en --out <dir>
    python3 -m marketing.video.check <dir>/v1-en.mp4
    python3 -m unittest marketing.video.test_video
