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
  submission (`docs/REGISTRE.md`, « Déclarations aux stores »). Check both
  pages once 2.0.0 is out.

**Status, 10 December 2026.** The texts of 2.0.0, pasted at its submission;
its promotional text goes in on the release day. The texts live before are in
commit 0077fa8. The keywords of the four languages are set with 2.0.0.
