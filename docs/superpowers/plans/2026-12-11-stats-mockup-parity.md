# Stats page: the validated mockups, in full — Implementation Plan

> Executed inline (superpowers:executing-plans), branch `feat/stats-mockup-parity`,
> worktree `/Users/charlespolart/Documents/Coding/dian-dian-stats`.

**Goal:** the Stats page draws what the mockups validated on 2026-11-24
show, for every kind of tracker, free, trial and Premium — Premium has to
« donner envie et claquer ».

**Decision (Charles, 2026-12-11):** « On va tout faire pour cette version…
s'il y a des trucs qui avaient été faits dans les maquettes qui sont cool et
qui ne sont pas actuellement dans le code, il faut le faire. Le but des
stats c'est vraiment d'être un gros plus pour les gens qui payent premium.
Faut vraiment que ça donne envie et que ça claque. » Everything ships in
2.0.0; no later version.

**Spec:** docs/superpowers/specs/2026-11-24-stats-design.md (« Les stats »,
« Écarts avec les maquettes »). The mockups (artifact
HVMGhCrPR82sjShMxiht2e, files H1Sommeil…H9Premium) are rendered in
`/private/tmp/claude-501/s/744605000106/scratchpad/audit/png/`, their text in
`…/audit/*.txt`. Spec rules win where they decided (counts with their
denominator, no red/green/arrows, a custom tracker's sentences without
gender/number); the mockups win on layout and on what is shown.

**Other screens** (template sheet, settings sheet, reminder prompt, colours…)
are done in parallel on `feat/screens-mockup-parity` — not here.

## Global constraints

- Copy in `lib/providers/language_provider.dart`, 4 languages (en, fr, zhCN,
  zhTW); French « vous », ` ` before « : ; ? ! », ASCII apostrophes;
  English « color »; Chinese 你.
- Colours: theme-relative (mix toward the theme background), light + dark.
- Never `dart format`.
- Every changed card renders on the seeded account (gallery test
  `test/zz_stats_gallery_test.dart`, never committed; data
  `…/scratchpad/seeded.json`) and is looked at, en + fr, Premium + free.

## The page, per kind (target)

Header (all): TopBar title « STATS · {TITRE} », the shown year at the right;
under it the badge as a pill — solid border for a template, dashed for one's
own or a template left — reading « Modèle Sommeil · phrases écrites pour
lui » / « Tracker perso · phrases avec ses libellés » / « … · seulement quand
ça arrive » (only when) / « … · essai, jour 4 » (in a store trial).

Free / trial / Premium all start with the figure tiles (done, 3d9265f),
except Premium « fois » trackers (Migraine, Cycle): their hero replaces them.

**Premium**, in this order:
1. **Hero** —
   - every day · scale: « NOVEMBRE, EN MOYENNE », big « 8 h 10 » / « Bonne »,
     beside it « par nuit · sur 21 nuits » / « entre Bonne et Moyenne, plus près
     de Bonne · sur 19 jours »; a gauge of the levels (low left, high right)
     with a cursor at the average, the lowest and highest labels under its ends.
   - every day · kinds: « NOVEMBRE », big top colour, « 12 jours sur 20 notés »,
     a share bar of the colours with its key.
   - only when, in days (Lecture, Sport, Sorties): scale → « NOVEMBRE », big
     « 10 soirs », « de lecture sur 23 jours · 14 sur 31 en octobre », the
     month's dot strip; kinds → « EN MOYENNE », big « 2,8 jours », « de sport
     par semaine, depuis le 24 août (37 jours sur 92) ».
   - only when, in times (Migraine, Cycle): Cycle with its estimate on →
     « PROCHAINES RÈGLES, PROBABLEMENT » (switch in the header), « entre le
     28 nov. et le 3 déc. », « Dans 5 à 10 jours. Dernier début : le 2 nov. »;
     else « DEPUIS LA DERNIÈRE FOIS », big « 12 jours », « le 11 nov.,
     Moyenne ». Then a row of tiles: « 14 j écart habituel », « 5 j durée
     habituelle » (Cycle) / « 6 fois depuis août », « Moyenne intensité
     habituelle » (scale), and the muted note « Écart habituel : la médiane
     de vos 5 écarts, de 9 à 22 jours. Intensité : Forte 2, Moyenne 3,
     Légère 1. »
2. **« CE QUE DISENT VOS NUITS »** (Sommeil) / « CE QUE DIT VOTRE LECTURE /
   VOTRE SPORT / … » (templates) / « CE QUE DIT {TITRE} » (own): entries,
   each a headline, a muted counts line, its own « Voir ces nuits/jours dans
   la grille › », dashed separators — the trend with its counts, the weekday
   sentence, the template's own card (short nights with the last one's date,
   longest without Rest, no-spend days), how many (every day with « rien »),
   the rhythm (only when in days), each kind's favourite day (only when ·
   kinds).
   « QUAND VOUS LISEZ » (only when · scale in days): « Le plus souvent 15 min
   (17 fois), puis 30 min (16 fois), puis 1 h et + (7 fois), depuis le 24
   août. »
3. **« PROCHAINE FOIS »** (only when, not the Cycle hero): its switch in the
   card header, the text under it, the mention.
4. **« LES 60 DERNIERS JOURS ET LA SUITE »** band (only when, times).
5. **« LES DERNIÈRES FOIS »** (only when, times): a table — date, one dot per
   day of the episode (Cycle) or the episode's dot + its intensity, the gap
   at the right, « en cours », an ignored gap greyed « 59 j · ignoré » with
   « Le compter ».
6. **« AVEC VOS AUTRES TRACKERS »**: each link as an entry (headline, counts,
   « Voir ces jours »); a pair on its way as « Lien avec Sommeil  5 / 10
   jours de Migraine » + bar + « Jours de Migraine notés aussi dans Sommeil.
   Il en faut 10. »; the trackers without a clear link in one muted line.
7. **Month chart**: Sommeil « NUITS NOTÉES PAR MOIS, PAR DURÉE » (stacked
   counts, not average bars); « JOURS NOTÉS PAR MOIS, PAR NIVEAU » (scale),
   « … PAR COULEUR » (kinds), « SOIRS DE LECTURE PAR MOIS », « JOURS DE SPORT
   PAR MOIS » (template nouns).
8. **Weekday chart**: Sommeil « PAR JOUR DE LA SEMAINE (DURÉE MOYENNE) »,
   one bar per day at its average duration, in its nearest level's colour;
   every chart shows each day's count under its letter.
9. **« CHAQUE COULEUR »** as a table: dot, label, « 15 j », « surtout le
   dim. » / its rhythm, « (7) »; a colour seen too rarely says so.
10. The free cards left (Depuis la dernière fois, Ce mois-ci comparé, Ce
    jour-là) as in the free view.

A Premium card under its threshold: « Prête dès 7 nuits dans le mois  4 / 7
nuits » + bar; under it its example in a dashed frame, the « EXEMPLE » pill
on its top edge, titled « À QUOI ELLE RESSEMBLERA » (« À QUOI IL
RESSEMBLERA » for a link).

**Free**: tiles; « DEPUIS LA DERNIÈRE FOIS » as a table (dot, label, « il y a
8 jours » right-aligned; colours never used hidden; one sentence for an only
when in times: « Migraine : il y a 12 jours, le 11 nov. (Moyenne). »);
**« CE MOIS-CI COMPARÉ AU MOIS DERNIER »** highlighted (accent border and
title): the sentence, then per month a strip of its days' dots (scale) or
its colour chips with counts (kinds), then « Qu'est-ce qui a changé depuis
octobre ? »; before 7 days in the month: « AOÛT » « 4 nuits notées : 8 h une
fois, 7 h trois fois. » + the dots, and « BIENTÔT, EN GRATUIT » with the
progress and « Dès 7 nuits en août, puis 7 en septembre. »; the link's
news with a lock, no title; « Ce jour-là, l'an dernier »; **« AVEC PREMIUM,
SUR VOS PROPRES NUITS »**: per card a lock, its title in the tracker's words
(« Votre nuit moyenne, mois par mois ») and a muted line (its progress, or
what it tells: « en heures, depuis le 24 août »); « VOIR TOUTES MES STATS »;
« Avec Premium · 7 jours gratuits sur l'abonnement » when the store offers a
trial.

Sommeil words: « 8 h ou plus » for the top half of hours (« 9 h et + ou
8 h »), in the comparisons, links and weekday sentences — any template whose
levels carry minutes.

## Tasks

1. Parts: `lib/widgets/stats_parts.dart` — the card frame (title, accent,
   example pill + dashed frame, header trailing), entry, table row, dot
   strip, chip, lock item, gauge, hero value. Header: TopBar title + year;
   badge pill (+ trial day: `SdkInfo.trialSince` from RevenueCat's
   `periodType == trial`, `PremiumProvider.trialDay`).
2. Free cards: since-last table, month comparison (highlight, strips/chips,
   question), first days + « Bientôt, en gratuit », link news with a lock.
3. Free Premium list with locks + trial line.
4. Hero per kind (+ data: gauge position, per week since start, month strip).
5. Sentences card per tracker (+ counts lines, short nights' last date,
   « 8 h ou plus »), « Quand vous lisez ».
6. Links card; estimate card header switch; « Les dernières fois » table;
   band unchanged.
7. Charts: Sommeil stacked counts + weekday durations; counts under letters;
   titles per template.
8. Chaque couleur table; page order per kind; not-ready + example frame;
   paywall strip still compact.
9. Docs (CHANGELOG, VERIFICATIONS, spec « Écarts » note), seed script, full
   suite, gallery checked for all 11 trackers.

Final: fresh whole-branch review, fix, merge `--no-ff`, push, integration
tests (Charles stops `make back`), then the re-cut green light.
