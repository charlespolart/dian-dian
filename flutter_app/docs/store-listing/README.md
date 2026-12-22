# Store listings

What the App Store and Google Play listings say, one file per store language:
`en-US.md`, `fr-FR.md`, `zh-Hans.md`, `zh-Hant.md` (Play's zh-CN and zh-TW).
The release notes of each version stay in `../changelogs/X.Y.Z.md`; the App
Review notes of App Store Connect are in `app-review.md`.

**Rule.** A field changed in App Store Connect or the Play Console is changed
here in the same go, and the other way round; the four languages say the same
thing. `test/store_listing_test.dart` checks the character limit written after
each heading, and that no listing sells « no ads » as a Premium benefit (there
are no ads for anyone since 2.0.0).

- Lines starting with `>` are notes, never pasted.
- The promotional text changes at any time, without review; every other App
  Store field goes with a version and its review. One written ahead of its
  date waits under `### Promotional text, next` (the test checks its limit
  too) and moves up on the day it is pasted.
- The App Store keywords are not public: they are copied from App Store
  Connect. The other fields can be checked on the public store pages.
- « Contient : Publicité » on the App Store page and « Contient des annonces »
  on Play come from the declarations, not from these texts: the age rating
  (advertising: No) and Play's « Annonces » (no ads), changed at the 2.0.0
  submission (`docs/REGISTRE.md`, « Déclarations aux stores »). Checked
  2026-12-22: both pages still showed the label. Play's « Annonces » was
  changed to no ads and sent for review that day; the App Store age rating
  still says advertising, and App Store Connect only lets it change with a
  new version (list below).

**Status, 10 December 2026.** The texts of 2.0.0, pasted at its submission;
its promotional text goes in on the release day. The texts live before are in
commit 0077fa8. The keywords of the four languages are set with 2.0.0.

## Addresses and contact shown by the stores

What the store pages link to, read on the public pages on 22 December 2026
(Play's fields as changed in the console that day). On the
App Store these fields only change with a version (the support and marketing
URLs, and the privacy policy's: « any changes to the URLs releases with your
next app version », Apple's help page on app privacy); Play's change at any
time.

| Field | Today |
|---|---|
| App Store, marketing URL | `https://diandian.overridedev.com` |
| App Store, support URL | `https://diandian.overridedev.com/contact` |
| App Store, privacy policy URL | `https://mydiandian.app/privacy?lang=en`, `fr`, `zh-CN`, `zh-TW`: **dead** |
| Both descriptions | `https://diandian.overridedev.com/terms`, and `/privacy` on Play |
| Play, website | `https://diandiantracker.com` (published 2026-12-22; before: `https://diandian.overridedev.com`) |
| Play, contact e-mail | `contact@diandiantracker.com` (published 2026-12-22; before: `diandian@overridedev.com`) |
| Play, privacy policy | `https://diandiantracker.com/privacy` (sent for review 2026-12-22; until approved: the same path at `diandian.overridedev.com`) |
| Play, data safety, account and data deletion | `https://diandiantracker.com/delete-account` (sent for review 2026-12-22 with the data safety form; until approved: the same path at `diandian.overridedev.com`) |

- The addresses at `diandian.overridedev.com` keep working whatever the next
  listing says: versions already installed and pages already indexed link to
  them. `/` is sent on to the landing page's own address, the other pages are
  served there; the smoke suite holds `/`, `/privacy`, `/terms` and `/contact`
  at that address, and the three pages at the landing page's address too,
  where Play now sends people.
- `mydiandian.app` was the app's first domain. The server stopped answering
  for it on 2026-07-06 and its registration was given up on 2026-12-22
  (Charles: no trace of it must remain): the registry releases the name about
  five weeks later, and from then on the App Store's privacy link would open
  whatever its next holder puts there. **The privacy policy URL is to be
  replaced at the next version, in the four languages.**
- The accounts given to the stores' reviewers (`premium@`, `free@`,
  `review-android@`) had their addresses at that first domain; since
  2026-12-22 they are at `diandiantracker.com`, same names, same passwords.
  The sign-in details the consoles give the reviewers follow. Play's
  (Contenu de l'application → Informations de connexion, the entry
  « Reviewer demo account ») give `review-android@diandiantracker.com`
  since 2026-12-22, sent for review with the privacy policy address; the
  App Store's change with the next version.

**At the next app version (Charles, 2026-12-22: « pense à me rappeler de
mettre à jour ces url et mail »):**

- App Store, privacy policy URL, each language: a page that answers
  (`https://diandiantracker.com/privacy?lang=…`, or the same path at
  `diandian.overridedev.com`; both serve it).
- App Store, marketing URL: `https://diandiantracker.com`.
- App Store, support URL: `https://diandiantracker.com/contact` if one domain
  is to be shown everywhere; today's keeps working either way.
- Contact e-mail wherever App Store Connect shows or asks one (App Review
  contact): `contact@diandiantracker.com`.
- App Store, App Review information, sign-in: the review account's address
  at `diandiantracker.com` (the password has not changed).
- The two descriptions' links (`/terms`, and `/privacy` on Play), if the new
  domain is to be shown there too: a text change in the four language files.
- App Store, age rating (App Information → Age Ratings): « Advertising » to
  No. Read-only while the only version is « Ready for Distribution » (seen
  2026-12-22: the questionnaire opens as « View », every answer greyed); it
  opens for editing with a new version.
- Then update the table above.

