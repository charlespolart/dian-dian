# Promo videos and slideshows

Short videos and slideshows made from the real app: a scene plays on the
simulator and is recorded, then rendered with captions, the app's own
sounds and an end card. Nothing on screen is drawn or generated.

Design: `docs/superpowers/specs/2026-12-13-videos-promo-design.md`.

## The chain

1. **Capture** a scene (`flutter_app/integration_test/promo_clips_app_test.dart`)
   on the account its seed prepared. Needs the local backend on :3001.

   ```sh
   cd backend && npx tsx scripts/seed-stats-local.ts promo-en@example.com en --replace --free --only=mood,sleep,reading
   zsh marketing/shots/run-clips.zsh <simulator id> en "$PWD/marketing/out/social/raw" three-dots
   ```

   It writes `<lang>-<scene>.mov` and `.json` (each gesture: its instant, its
   place, the sound the app plays), or `<lang>-still-<name>.png` for the
   scene `stills`. Each scene's comment names its seed and refuses another
   starting state.

2. **Render** one piece to look at it (anywhere but `marketing/out/`):

   ```sh
   python3 -m marketing.video.render v4 --lang en --out /tmp/look
   python3 -m marketing.video.slides d1 --lang en --out /tmp/look
   python3 -m marketing.video.check /tmp/look/v4-en.mp4
   ```

3. **Publish** the lot: a folder a post under `marketing/out/social/`, with
   the files to upload, the words for each network, `index.csv` and a
   `README.txt` that says which file goes where.

   ```sh
   python3 -m marketing.video.publish                 # English, the whole lot
   python3 -m marketing.video.publish --lang fr       # adds the French files (Pinterest alone)
   python3 -m marketing.video.publish --only v1,d2    # some pieces
   python3 -m marketing.video.publish --words         # the texts and the index, nothing rendered
   ```

## Where things are

| File | What it holds |
|---|---|
| `specs.py` | each video: its recording, its cut, its frame, its captions |
| `slides.py` | each slideshow's slides, and their two layouts |
| `lot.py` | the posts: date, piece, words in English and French |
| `render.py`, `draw.py`, `source.py` | the renderer |
| `publish.py` | the publication folders |
| `check.py` | what a master file must be (1080x1920, H.264, AAC, no generator mark) |

## The scenes and their seeds

Options of `seed-stats-local.ts <account> <lang> --replace`:

| Scene | Seed | Pieces |
|---|---|---|
| `week-year-home`, `sleep-week` | `--free --only=mood,sleep,reading --empty-from=<Monday of the week>` | V1, V10 |
| `years`, `three-dots` | `--free --only=mood,sleep,reading` | V8, V9; V4, V12 |
| `zoom`, `note`, `new-year` | the same, seeded again (today empty) | V6, V5, V2 |
| `template` | `--free --only=mood,sleep` | V7 |
| `year-lapse` | `--free --only=mood,sleep,reading --empty-from=<year>-01-01` | V3 |
| `stats` | `--only=mood,sleep,reading` (Premium) | V11 |
| `stills` | no option (every template, Premium) | D1 to D6 |

Put the account back to `--free --only=mood,sleep,reading` afterwards.

## Rules

- A scene shows what someone can do in the app that day: no clock moved, no
  day seeded ahead of its date.
- No music: the app's sounds, and its small bubble where a caption appears.
- A caption stays inside the safe box (`draw.SAFE`) and is sized to its
  place; the tests run over every caption in every language.
- Look at every render before it goes out: a contact sheet, then the frames
  around each gesture.

Tests: `python3 -m unittest marketing.video.test_video` from the root.
