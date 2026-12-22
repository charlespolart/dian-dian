# Dian Dian (点点)

A visual year tracker where you color-code each day of the year on a 12-month × 31-day grid. Built with a pixel art aesthetic and a cozy book-style design.

**Live:** [App Store](https://apps.apple.com/app/id6761432329) · [diandiantracker.com](https://diandiantracker.com) (landing page) · [diandian.overridedev.com](https://diandian.overridedev.com/privacy) (API + legal pages, the address the apps call)

## Features

- **Year grid** — 12 months × 31 days, color each day with a pastel palette + custom colors
- **Multi-year trackers** — One tracker carries from year to year; swipe to navigate years without recreating anything
- **Legends** — Label colors with custom descriptions, drag-to-reorder
- **Quick fill** — Select a legend from the sidebar, then tap cells to fill instantly
- **Cell editor** — Tap a cell to assign a legend color and add a comment
- **Today highlight** — The current day gets a subtle accent ring on the grid
- **Resume where you left off** — App reopens on the last viewed tracker after kill/relaunch
- **Stats** — Days filled, best streak, yearly percentage, distribution, monthly progress, day-of-week breakdown
- **Global stats** — Cross-tracker overview with "this year / all time" toggle
- **Export** — Share any tracker as a PNG image
- **Themes** — 7 themes including Sakura, Forest, Midnight dark mode, and more
- **Animated cursors** — Fun cursor companions (premium)
- **Premium** — Custom pixel-art paywall backed by RevenueCat (monthly / yearly / lifetime + free trial); no ads since 2.0.0
- **Onboarding** — Interactive walkthrough for new users
- **Real-time sync** — WebSocket-based, changes sync instantly across devices
- **Start without an account** — Apple, Google, email or no account at all on the welcome screen; an account without an identity is created on the server and reopened by a key kept on the phone
- **Multi-language** — French, English, Simplified Chinese, Traditional Chinese (auto-detects device language)
- **Cross-platform** — iOS, Android, web via Flutter
- **Responsive** — Adapts to phone, tablet, and desktop in portrait and landscape

## Tech Stack

| Layer | Tech |
|-------|------|
| Frontend | Flutter (Dart) |
| Backend | Express, TypeScript |
| Database | PostgreSQL, Drizzle ORM |
| Auth | JWT (access + refresh rotation), argon2id, Sign in with Apple/Google |
| Real-time | WebSocket (ws) |
| In-app purchases | RevenueCat (`purchases_flutter` + webhook → backend) |
| Email | Sent by Resend from `contact@diandian.overridedev.com` (`MAIL_SENDER`); received by Cloudflare Email Routing at `contact@diandiantracker.com` (`CONTACT_EMAIL`, what the pages show) and at the older address — both in `backend/src/lib/siteHosts.ts` |
| Fonts | Silkscreen, DotGothic16 (bundled) |
| Container runtime | Docker Compose (postgres + backend + Caddy reverse proxy) |
| CI / Deploy | GitHub Actions → GHCR image → SSH pull (manual trigger via `gh workflow run`) |
| TLS | Caddy (automatic Let's Encrypt) |

## Project Structure

```
dian-dian/
├── backend/
│   ├── src/
│   │   ├── db/          # Drizzle schema + connection
│   │   ├── lib/         # JWT, env, OAuth verifiers, WebSocket (heartbeat), email, dates
│   │   ├── middleware/  # Auth, validation
│   │   └── routes/      # auth, bootstrap (one-shot app state), pages, cells, legends,
│   │                    # stats (all-time days), purchase (RC webhook), legal
│   ├── drizzle/         # Generated SQL migrations
│   ├── scripts/         # seed-demo-local, smoke (end-to-end against a running backend),
│   │                    # sync-scenarios (the two-phone offline cases H17–H29 against a running backend),
│   │                    # prod-*.sql (read-only stats: accounts, trackers, activation, events, purchases,
│   │                    # and landing: the site's visits, taps on the store buttons, origins and robots),
│   │                    # fetch-fonts (brings the site's fonts into public/fonts; run only to change one)
│   └── Dockerfile       # Multi-stage: builder / runtime / development
├── flutter_app/
│   ├── lib/
│   │   ├── models/      # PageModel, CellModel, LegendModel, YearCells (immutable store entry)
│   │   ├── providers/   # Auth, Pages, Cells, Legends (state only), Language, Premium, Theme
│   │   ├── screens/     # Login, Register, PageList, Tracker, Settings
│   │   ├── services/    # API (keep-alive client, single-flight refresh), Sync (bootstrap,
│   │   │                # disk snapshot, resume/reconnect resync), WebSocket, Purchase (RC),
│   │   │                # StoreLinks, Storage
│   │   ├── theme/       # Colors, fonts, theme
│   │   └── widgets/     # Grid, custom paywall, dialogs, shared components
│   ├── test/            # Unit tests (hermetic, MockClient)
│   └── integration/     # backend_e2e_test.dart — real data layer vs a running local backend
│   ├── ios/             # Apple-specific config (Profile.xcconfig, Podfile…)
│   ├── android/
│   └── pubspec.yaml
├── ops/
│   ├── docker-compose.yml          # Env-neutral base (services, healthchecks)
│   ├── docker-compose.dev.yml      # Local overlay (build target=development, ports)
│   ├── docker-compose.prod.yml     # Prod overlay (GHCR image, /srv bind mounts)
│   ├── Caddyfile                   # Reverse proxy + cache headers
│   ├── scripts/                    # VPS-side backup/restore helpers (synced at deploy)
│   └── VPS_MIGRATION_RUNBOOK.md    # One-time legacy-to-/srv migration
├── release-backend.sh              # Cut backend-vX.Y.Z (checks, tag, push)
├── release-app.sh                  # Cut app-vX.Y.Z (analyze + tests, tag, push)
├── deploy-prod.sh                  # Install the latest backend release on the VPS (asks twice)
├── rollback-prod.sh                # One backend version back (asks twice)
├── set-prod-env.sh                 # Set one backend env var on the VPS and restart the backend
├── .github/workflows/release.yml       # backend-v* tag: checks, smoke, image, GitHub Release — never deploys
├── .github/workflows/release-app.yml   # app-v* tag: analyze, tests, GitHub Release
├── Makefile                        # `make run/back/db/test/prod-ios/prod-android/version`
└── MULTIYEAR_REFACTOR_PLAN.md      # Plan for the year-agnostic tracker refactor
```

## Development

### Prerequisites

- Node.js 22+
- Flutter SDK
- Docker (for Postgres)

### Quick start

```bash
make db        # Start Postgres in Docker (port 127.0.0.1:5433) — or any local Postgres on 5433
make back      # Run backend with tsx watch on http://localhost:3001
make run       # Run Flutter (prompts device if multiple)
make test      # Flutter analyze + tests, backend typecheck
make version   # App version (build number) and backend version
make help      # List all targets
```

### Tests

```bash
cd flutter_app && flutter analyze && flutter test            # hermetic unit tests
cd backend && npx tsx scripts/smoke.ts                        # backend end-to-end (needs `make back`, with REVENUECAT_STUB=on)
                                                              # webhook checks need the same REVENUECAT_WEBHOOK_SECRET on the server and here
                                                              # and only run when the server and the database are on this machine
cd backend && npx tsx scripts/sync-scenarios.ts                # offline sync, two phones, H17–H29 (needs `make back`)
cd flutter_app && flutter test integration/backend_e2e_test.dart   # real client data layer (two phones' copies) vs local backend
cd flutter_app && flutter test integration_test/offline_sync_app_test.dart -d <simulator> $(cd ../backend && npx tsx scripts/seed-device-account.ts)  # the real app on a simulator vs local backend
cd flutter_app && flutter test integration_test/welcome_app_test.dart -d <simulator>      # « Continue without an account » end to end
                                                              # (iOS keeps the session in the keychain: `xcrun simctl keychain <sim> reset` for a clean run)
cd backend && npx tsx scripts/seed-demo-local.ts              # demo@diandian.app / password with 9 trackers
```

In development the backend logs one line per `/api` call (method, path,
status, duration, size) — the quickest way to see what a screen costs.

### Testing Premium locally

Real purchases need a device and an App Store sandbox tester (or
TestFlight), and RevenueCat's webhook only reaches the production backend.
Against the local backend, grant or revoke a subscription straight in the
local database — the app re-reads `/api/purchase/status` at every session
start, both ways:

```sql
-- grant 30 days to a local account
INSERT INTO subscriptions (user_id, store, product_id, original_transaction_id, expires_at, active)
VALUES ((SELECT id FROM users WHERE email = 'you@example.com'), 'apple', 'local_test', 'local-test-1', now() + interval '30 days', true);
-- revoke (the trackers over the free limit lock, the app asks which 3 to keep)
UPDATE subscriptions SET active = false WHERE original_transaction_id = 'local-test-1';
```

Never use the `vip` flag for this: VIP is a manual, permanent status excluded
from every stat.

To exercise the paywall itself on the simulator, `flutter_app/ios/Configuration.storekit`
is wired into the Runner scheme's Run action (StoreKit local testing: fake
products, no App Store account). Its product identifiers must match the ones
in App Store Connect / RevenueCat (`dian_dian_premium_yearly` is confirmed;
check the monthly and lifetime ids) and RevenueCat must have the StoreKit
test certificate uploaded (Xcode → Editor → Save Public Certificate, then
RevenueCat → project settings → Apple → StoreKit testing) for purchases made
this way to unlock the entitlement. Without that, purchases "succeed" in
StoreKit but RevenueCat rejects the receipt — use the SQL above instead.

### Data loading (1.3.0+)

The app makes **one** `GET /api/bootstrap?year=` per year (pages + legends +
compact cells for every page) instead of a request per tracker. Providers
hold immutable per-year stores; `SyncService` owns loading, keeps a disk
snapshot for an instant first paint, and silently re-fetches on app resume
and WebSocket reconnection. Opening a tracker or switching to a loaded year
costs zero requests.

First time on the backend:

```bash
cd backend
cp .env.example .env   # Fill in DATABASE_URL, JWT_SECRET, etc.
npm install
npx drizzle-kit migrate
```

### First tracker (1.4.0+)

`GET /api/bootstrap` says whether the account has any cell (`activated`).
When it does not (new or dormant account), and the device has not already
finished or skipped it for this account, the app shows the first-tracker
flow instead of the page list: six templates (`lib/data/first_tracker_templates.dart`,
labels in `language_provider.dart`), one `POST /api/pages` with `legends`
(and `replaces` when an empty page exists), then today's cell through the
usual cell route. The decision is `shouldShowFirstTracker` in
`lib/data/first_tracker_decision.dart`; the server never creates a page at
signup. Activation by signup cohort: `backend/scripts/prod-activation.sql`.

### Environment Variables

Listed in `backend/.env.example`. Required:

| Variable | Description |
|---|---|
| `DATABASE_URL` | PostgreSQL connection string |
| `JWT_SECRET` | Secret for signing access tokens |
| `RESEND_API_KEY` | Resend API key (transactional email) |
| `APP_URL` | Public origin used in verification email links |
| `CORS_ORIGIN` | Allowed frontend origin |
| `APPLE_BUNDLE_IDS` | Comma-separated bundle ids accepted as Apple identity-token `aud` |
| `GOOGLE_CLIENT_IDS` | Comma-separated Google OAuth client ids accepted as ID-token `aud` |
| `REVENUECAT_WEBHOOK_SECRET` | Static value RC echoes in the `Authorization` header for webhook calls |
| `REVENUECAT_API_KEY` | Optional. RevenueCat secret API key (v2, « Customer information: Read & write »): the server asks RevenueCat who holds which purchase. Without it, purchases follow the webhook alone |
| `REVENUECAT_PROJECT_ID` | Optional. RevenueCat project id (default `projf19b75b4`) |
| `RESTORE_KEYS` | Optional. `off` switches the Android restore key off on the server (no key kept, none honoured, the app no longer told to make one). Default: on |
| `RESTORE_KEYS_INVISIBLE` | Optional. `off` switches it off for accounts without an identity only (told nothing, no new key made, the keys made before kept but none honoured while off: a new Android makes a provisional account of the phone's copy). Default: on |
| `ANDROID_CERT_SHA256` | Optional. Comma-separated SHA-256 fingerprints of the certificates the Android app is signed with, as the Play Console shows them (`AB:CD:…`). Empty: every Android app's origin is accepted for a restore key; set: only these |
| `RESTORE_KEY_RP_ID` | Never set in production: the name restore keys are made under (default `diandian.overridedev.com`). A key made under one name is refused under another |
| `REVENUECAT_STUB` | Test suites only. `on`: RevenueCat is a stub in memory, set through `/api/test/revenuecat`; the server refuses to start with it in production |
| `APPLE_CAMPAIGN_PT` | Optional. App Store campaign provider token: with it, the site's App Store button carries `pt` and `ct=<utm_source>` |
| `AUDIENCE_TAG_FALLBACK` | Optional. `off` stops the site's audience counter from reading a known `utm_source` as the site of origin when there is no Referer |
| `AUDIENCE_DOWNLOADS` | Optional. `on` / `off`: whether the audience counter downloads the robots' IP ranges and the country database. Default: on in production only |

## Deployment

Single VPS running Docker Compose (`/srv/dian-dian`). The backend is released
in versions, like the app, and **nothing deploys automatically**: GitHub only
tests and builds; production changes only through a script you run, which asks
twice.

### Versions

| | Backend | Mobile app |
|---|---|---|
| Source of truth | `backend/package.json` | `flutter_app/pubspec.yaml` (`version: X.Y.Z`, no build number) |
| Build number | — | commit count (`git rev-list --count HEAD`), same on iOS and Android |
| Changelog | `backend/CHANGELOG.md` | `flutter_app/CHANGELOG.md` |
| Released by | `./release-backend.sh` → tag `backend-vX.Y.Z` | `./release-app.sh` → tag `app-vX.Y.Z` |
| CI on the tag | tests + smoke, image, GitHub Release | analyze + tests, GitHub Release |
| Delivered by | `./deploy-prod.sh` | `make prod-ios` / `make prod-android` from the tag, then store submission |

The two move independently; the only rule between them is compatibility: the
backend keeps working for every installed app, and an app version states the
backend version it needs in the changelog.

### Backend: release, deploy, roll back

```bash
./release-backend.sh minor   # on a clean, pushed master: bumps backend/package.json,
                             # dates CHANGELOG "Unreleased", tags backend-vX.Y.Z, pushes
./deploy-prod.sh             # latest released tag → production (SSH), asks twice
./rollback-prod.sh           # one version back, asks twice
./set-prod-env.sh [--yes] KEY=VALUE  # change one env var in /srv/dian-dian/.env, restart the backend only
```

1. `./release-backend.sh` refuses to run unless master is
   clean and identical to origin, the changelog has notes under
   `## [Unreleased]` and the typecheck passes. It then commits
   "Release backend-vX.Y.Z", tags and pushes atomically.
2. The tag push runs the **Release (backend)** workflow: checks the tag
   against `backend/package.json` and master, `npm ci`, typecheck, build,
   migrations on a throwaway Postgres, the smoke suite against the built
   server, then the image `ghcr.io/charlespolart/dian-dian-backend:backend-vX.Y.Z`
   and a GitHub Release with the changelog section. It never touches the VPS.
   The release script follows that run in the terminal by itself
   (`gh run watch`) and ends by saying whether it is green: exit 0 when it
   is, 1 when the workflow failed, 2 when it could not be followed to its
   end. Ctrl-C stops following, never the workflow.
3. `./deploy-prod.sh` takes the newest tag, refuses it
   unless its workflow is green and the GitHub Release exists, shows
   "production: vA → vB", asks for `y` then for the version typed back. Over
   SSH it syncs `ops/` as of the tag (compose files, Caddyfile by `cat >` to
   keep the bind-mount inode, pgBackRest context, host scripts), pins
   `IMAGE_TAG` in `/srv/dian-dian/.env` (the previous one goes to
   `PREVIOUS_IMAGE_TAG`), pulls, brings postgres up, runs the migrations with
   3 attempts, brings the stack up, validates and reloads Caddy, appends to
   `deploy.log` — and checks from here that this line was written, since a
   server-side part cut short ends without an error — then waits for
   `/api/health` to report the new version, at the app's address and then at
   the landing page's own.
4. `./rollback-prod.sh` goes back to
   `PREVIOUS_IMAGE_TAG` — one step, never two in a row — with the same
   confirmations and health check. Migrations are forward-only: a version must
   never drop or rename what the previous one needs.

Needs the GitHub CLI logged in and SSH as root to the VPS
(`DIAN_DIAN_PROD_HOST`, default `root@45.76.44.34`).

### Changelogs

Two logs accompany every version, both committed with it:

| | Backend | App |
|---|---|---|
| Technical, English, Keep a Changelog | `backend/CHANGELOG.md` | `flutter_app/CHANGELOG.md` |
| What users read | — (GitHub Release) | `flutter_app/docs/changelogs/X.Y.Z.md` (store notes) |

The technical log is filled as work lands, under `## [Unreleased]`; the
release script dates that section. Each app version starts with the backend
it needs (`Requires backend ≥ 1.1.0.`).

The store notes are what gets pasted, as-is, in App Store Connect and the Play
Console. One file per version, always the same shape, to the letter:

```markdown
# What's new — 1.3.0 (2026-10-14)

## en-US
- What the user sees or can do, one bullet per point.
- Fixed: …

## fr-FR
- Les mêmes puces, en vouvoyant.

## zh-Hans
- …

## zh-Hant
- …
```

Rules: title with the version and the release date; the four store locales
in that order, same bullets in every language; 500 characters at most per
block (the Play Console limit; App Store Connect allows 4000). `./release-app.sh`
and the Release (app) workflow refuse a version whose file is missing, has an
empty locale, or exceeds the limit.

### App: release, then store builds

```bash
./release-app.sh minor   # on a clean, pushed master: bumps flutter_app/pubspec.yaml,
                         # dates flutter_app/CHANGELOG.md, tags app-vX.Y.Z, pushes
git checkout app-vX.Y.Z  # (already there right after the release)
make prod-ios            # .ipa for App Store Connect (Transporter / Xcode)
make prod-android        # .aab for the Play Console (needs flutter_app/android/key.properties)
```

`./release-app.sh` checks the store notes of the version (see "Changelogs")
and runs `flutter analyze` and `flutter test` before writing anything; the tag push runs the **Release (app)** workflow (same checks in CI
+ GitHub Release), which the script follows in the terminal to its end, as
`./release-backend.sh` does. Store builds refuse to run unless the working tree is
clean, HEAD is the `app-vX.Y.Z` tag of the pubspec version, and the
production API answers. The build number is never typed: it is the commit
count of HEAD, identical for iOS and Android, so a binary always identifies
a commit (`make version` shows both).

### First-time VPS setup

See [`ops/VPS_MIGRATION_RUNBOOK.md`](ops/VPS_MIGRATION_RUNBOOK.md) — covers GHCR PAT, `/srv/dian-dian/` layout, postgres bind-mount UID, secrets in `.env`.

## License

All rights reserved.
