# Consentement publicitaire (chantier 11) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Google's consent form (UMP) before the first AdMob banner where it is required, a « Choix publicitaires » row in the settings, nothing for Premium, and the register and the policy that say so.

**Architecture:** A service `AdConsent` (new, `lib/services/ad_consent.dart`) does the per-launch sequence — ask Google, show the form when required once nothing covers the screen, then start the ads SDK — behind a seam `ConsentDevice` (Google's UMP for real, a fake in tests), as the restore key of lot 6 does. The banner asks it before its first load, only for a free account whose Premium state is known (`PremiumProvider.premiumKnown`, new). `main.dart` no longer starts the ads SDK. The settings show the row from `AdConsent.choicesRequired`.

**Tech Stack:** Flutter 3.47.5, `google_mobile_ads` 9.1.0 (its `ConsentInformation`, `ConsentForm`, `ConsentDebugSettings`), provider; backend Express (`routes/legal.ts`) for the policy.

**Spec:** `docs/superpowers/specs/2026-12-07-ad-consent-design.md`

## Global Constraints

- No new dependency: the UMP SDK comes with `google_mobile_ads` 9.1.0.
- Never `dart format` in `flutter_app`; gates are `flutter analyze`, the tests, `git diff --stat`.
- App texts in four languages: French, English, Simplified Chinese (你), Traditional Chinese (你); the policy says 您 in Chinese.
- The settings row, word for word: « Choix publicitaires » / « Ad privacy choices » / « 广告隐私选择 » / « 廣告隱私選擇 ».
- Nothing for Premium: no request to Google, no form, no ads SDK while the account is Premium.
- No Apple tracking prompt (ATT), no `NSUserTrackingUsageDescription`.
- The VIP flag is never read by new code (`premiumKnown` must not look at it).
- Device tests happen at the end of the release: listed in `docs/FABLE.md`, not run now.

## Review Focus

1. A Premium account whose server answer arrives after the list appears (fresh install, new sign-in) never sees the form → Task 3, test « a Premium state not known yet asks nothing ».
2. A window already open when the list first appears (an invitation, « Nouveautés ») → the form waits under it, then shows → Task 1, test « the form waits until nothing covers the screen ».
3. The very first launch without network → no banner, no SDK, no error shown; the next launch asks → Task 1, test « offline at the first launch ».
4. The list then a tracker opened while the form is up → one form, not two → Task 1, test « once per launch ».
5. A free account opening the settings before any banner → the row appears once Google answers → Task 4, test « the settings ask Google themselves ».

---

### Task 1: The consent sequence (`AdConsent`)

**Files:**
- Create: `flutter_app/lib/services/ad_consent.dart`
- Test: `flutter_app/test/ad_consent_test.dart`

**Interfaces:**
- Consumes: `AdService().init()` (existing, `lib/services/ad_service.dart`: starts `MobileAds`).
- Produces:
  - `abstract class ConsentDevice { Future<void> update(); Future<bool> formRequired(); Future<void> showFormIfRequired(); Future<bool> canRequestAds(); Future<bool> choicesRequired(); Future<void> showChoices(); }` — `update`, `showFormIfRequired` and `showChoices` throw `ConsentUnavailable` when Google cannot answer or the form cannot load.
  - `class ConsentUnavailable implements Exception`.
  - `class GoogleConsent implements ConsentDevice` (`GoogleConsent({ConsentDebugSettings? debug})`): `ConsentInformation.instance.requestConsentInfoUpdate` (callbacks → a `Future`), `getConsentStatus() == ConsentStatus.required`, `ConsentForm.loadAndShowConsentFormIfRequired`, `canRequestAds`, `getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required`, `ConsentForm.showPrivacyOptionsForm`.
  - `ConsentDebugSettings? consentDebugSettings()`: null unless `kDebugMode` and `--dart-define=AD_CONSENT_GEOGRAPHY=eea` (or `other`); test device from `--dart-define=AD_CONSENT_TEST_DEVICE=<id>`.
  - `class AdConsent` — `static AdConsent instance` (Google's, `startAds: AdService().init`), `factory AdConsent() => instance`, `AdConsent.custom({required ConsentDevice device, required Future<void> Function() startAds, Duration onTopEvery = const Duration(milliseconds: 500)})`;
    `Future<bool> ready({required bool? Function() isOnTop})` — true when ads may load; `isOnTop`: true (nothing covers the banner's screen), false (covered: wait), null (the banner is gone: give up this attempt);
    `final ValueNotifier<bool> choicesRequired`;
    `Future<void> checkChoices()` (update only, no form, no SDK);
    `Future<bool> openChoices()` — false when the form could not open.

- [ ] **Step 1: Write the failing tests** with a `FakeConsentDevice` (records calls in order; `updateFails`, `formRequired`, `canRequest`, `choices`, `formFails`, `choicesFail`):
  - `the form comes before the ads, and only when Google requires it` — required: calls are `update, formRequired, showForm, canRequestAds` then `startAds` once, `ready` → true; not required: no `showForm`, `startAds`, true.
  - `a refusal still lets the ads load` — after the form `canRequest = true` → true (Google serves limited ads).
  - `offline at the first launch` — `updateFails`, `canRequest = false` → false, no `showForm`, no `startAds`, nothing thrown.
  - `offline later: the choice kept on the phone holds` — `updateFails`, `canRequest = true` → true, `startAds`.
  - `a form that cannot load shows no ads this launch` — `formFails` → false, no `startAds`.
  - `the form waits until nothing covers the screen` — `isOnTop` false, false, then true (fake time, `onTopEvery`) → `showForm` after the third look.
  - `a banner gone before the form gives up, the next one asks again` — `isOnTop` null → false and no `showForm`; a second `ready` → `update` asked again.
  - `once per launch` — two `ready` at once and a third after → one `update`, one `showForm`, one `startAds`; all true.
  - `the row follows Google` — `choices = true` → `choicesRequired.value` true after `ready`, and after `checkChoices` (which shows no form and starts nothing).
  - `the choices form that cannot open says so` — `choicesFail` → `openChoices()` false; otherwise true.

- [ ] **Step 2: Run** `cd flutter_app && flutter test test/ad_consent_test.dart` — Expected: FAIL (no `ad_consent.dart`).

- [ ] **Step 3: Implement** `lib/services/ad_consent.dart` with the interfaces above. `ready` is single-flight: the first caller's `isOnTop` is used; a success or a failure is kept for the launch, a give-up (null) is not. `choicesRequired` is set after every `update` that succeeds.

- [ ] **Step 4: Run** the test file — Expected: PASS; `flutter analyze` — no issues.

- [ ] **Step 5: Commit** `App: the consent sequence (chantier 11, task 1).`

### Task 2: A Premium state that is known

**Files:**
- Modify: `flutter_app/lib/providers/premium_provider.dart`
- Test: `flutter_app/test/premium_provider_test.dart`

**Interfaces:**
- Produces: `bool get premiumKnown` on `PremiumProvider` — true once the server answered for the current account in this launch (`applyServerPremium`, a verify, a take-back: every `_setServerPremium` after `onAccount`), or when the state cached on the phone is the server's answer for that account (the cache key is present and `_prefAccountKey` names it). Never reads the VIP flag. Notifies listeners when it turns true.

- [ ] **Step 1: Write the failing tests** in `premium_provider_test.dart`:
  - `a fresh phone does not know the Premium state until the server says it` — empty prefs, `onAccount('u1', serverKnows: true)` → `premiumKnown` false; `applyServerPremium(false)` → true.
  - `the state kept for this account is known at once` — prefs: premium cached, account key `u1` → after `onAccount('u1', …)` → true.
  - `the state kept for another account is not` — account key `u2` → after `onAccount('u1', …)` false, until `applyServerPremium`.

- [ ] **Step 2: Run** `flutter test test/premium_provider_test.dart` — Expected: FAIL (`premiumKnown` undefined).
- [ ] **Step 3: Implement** the getter and what feeds it.
- [ ] **Step 4: Run** the file — PASS.
- [ ] **Step 5: Commit** `App: the Premium state is known or not (chantier 11, task 2).`

### Task 3: The banner asks first; the launch no longer starts the ads

**Files:**
- Modify: `flutter_app/lib/widgets/ad_banner.dart` (`_AdBannerWidgetState`), `flutter_app/lib/main.dart:664-673` (remove `adService.init()`, keep `enable`/`disable`)
- Test: `flutter_app/test/ad_banner_consent_test.dart`

**Interfaces:**
- Consumes: `AdConsent.ready(isOnTop:)` (Task 1), `PremiumProvider.premiumKnown` (Task 2), `isPremium` (existing).
- Produces: nothing new.

- [ ] **Step 1: Write the failing widget tests** (`AdConsent.instance` replaced by an `AdConsent.custom` over a `FakeConsentDevice`, restored in `tearDown`; `AdService().enable()`; a `PremiumProvider` whose state the test sets):
  - `a free account asks Google before its first banner` — known free → the device's `update` asked once.
  - `a Premium state not known yet asks nothing` — not known → nothing asked; turns known Premium → still nothing; turns known free → asked.
  - `a Premium account asks nothing` — known Premium → nothing, ever.
  - `the form never opens over a dialog` — a dialog pushed over the screen holding the banner: `showForm` only after it is closed.
  - `nothing but the consent sequence starts the ads SDK` — reads every file under `lib/` and finds `.init(` called on `AdService` only in `lib/services/ad_consent.dart` (today `main.dart` calls it at sign-in).

- [ ] **Step 2: Run** `flutter test test/ad_banner_consent_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement**: the banner loads only when `!isPremium && premiumKnown`, after `await AdConsent().ready(isOnTop: …)` returned true (the route captured in `didChangeDependencies`; `isOnTop` is `mounted ? (route?.isCurrent ?? true) : null`); it tries again when the Premium state changes (its `build` already watches `PremiumProvider`). `main.dart` keeps `enable()`/`disable()` and drops `init()`.
- [ ] **Step 4: Run** the file, then `flutter test` (whole suite: the banner tests of `tracker_screen_test.dart`, `page_list_screen_test.dart`, `ad_banner_frame_test.dart` keep passing) — PASS; `flutter analyze` clean.
- [ ] **Step 5: Commit** `App: the banner asks for consent first; the launch no longer starts ads (chantier 11, task 3).`

### Task 4: « Choix publicitaires » in the settings

**Files:**
- Modify: `flutter_app/lib/screens/settings_screen.dart` (links section, right after « Politique de confidentialité »), `flutter_app/lib/providers/language_provider.dart` (key `settings.adChoices`, four languages, values in Global Constraints)
- Test: `flutter_app/test/settings_ad_choices_test.dart`

**Interfaces:**
- Consumes: `AdConsent.choicesRequired`, `AdConsent.checkChoices()`, `AdConsent.openChoices()` (Task 1); `PremiumProvider.isPremium`, `premiumKnown` (Task 2).

- [ ] **Step 1: Write the failing widget tests**:
  - `the row shows only where Google requires it, for a free account` — `choices` true + free → « Choix publicitaires » right after « Politique de confidentialité »; `choices` false → absent; Premium → absent.
  - `the settings ask Google themselves` — free, known, no banner yet: opening the settings calls `checkChoices` (the device's `update`), then the row appears; Premium → no `update`.
  - `the row opens Google's choices; offline it says so` — tap → `showChoices`; `choicesFail` → a SnackBar with `email.network`'s text (« Connexion impossible, réessayez »).
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement** (`ValueListenableBuilder` on `choicesRequired`; `checkChoices` unawaited when the screen opens for a known free account). **Step 4: Run** — PASS, `flutter analyze` clean.
- [ ] **Step 5: Commit** `App: « Choix publicitaires » in the settings (chantier 11, task 4).`

### Task 5: The policy, the register, the roadmap, the changelogs

**Files:**
- Modify: `backend/src/routes/legal.ts` (section 8 in four languages; `PRIVACY_UPDATED` stays `2026-12-07`, today), `backend/scripts/smoke.ts` (the policy phrases), `docs/REGISTRE.md` (fiche 9), `docs/FABLE.md` (device tests of chantier 11, the ATT note, chantier 11 marked built), `docs/ROADMAP.md` §15, `backend/CHANGELOG.md`, `flutter_app/CHANGELOG.md` (« Unreleased »)

- [ ] **Step 1: Write the failing smoke checks**: `/privacy` in each language says the new section — `Choix publicitaires` (fr), `Ad privacy choices` (en), `广告隐私选择` (zh-CN), `廣告隱私選擇` (zh-TW) — and no longer `AdMob peut collecter des identifiants d'appareil et des données d'utilisation, que Google traite`.
- [ ] **Step 2: Run** the policy part of the smoke — FAIL.
- [ ] **Step 3: Write** section 8: the French text of the spec word for word; English, Simplified and Traditional Chinese saying the same (您), the Google privacy link kept. Fiche 9: « Ce qui est fait », « Base légale », « Écart » as the spec says. `docs/FABLE.md`: the device tests of the spec (debug build with `--dart-define=AD_CONSENT_GEOGRAPHY=eea` and the test device id from the logs), the three things ATT would need, the chantier row marked built. Changelogs under « Unreleased ».
- [ ] **Step 4: Run** the smoke (`OAUTH_TEST_TOKENS=on REVENUECAT_STUB=on SMOKE_BASE=http://localhost:3002 … npx tsx scripts/smoke.ts`) — `smoke: OK`; backend unit tests pass (`registre.test.ts` included).
- [ ] **Step 5: Commit** `Policy, register and roadmap: ad consent (chantier 11, task 5).`

## Après la relecture des choix (2026-12-07)

Relu par Opus ; ce qui suit prévaut sur les tâches ci-dessus.

- **Task 1, `GoogleConsent`.** `formRequired` = `getConsentStatus() == ConsentStatus.required` seul. `loadAndShowConsentFormIfRequired` et `showPrivacyOptionsForm` ne lèvent jamais : leur `FormError?` arrive dans le rappel — un `Completer<FormError?>`, et `ConsentUnavailable` quand il n'est pas nul. `requestConsentInfoUpdate` peut ne rappeler personne (une erreur autre que `PlatformException`) : `Completer` + `.timeout(15 s)` → `ConsentUnavailable`. `choicesRequired` est relu aussi après la fermeture du formulaire.
- **Task 1, la forme de `ready`.** Remplace « l'`isOnTop` du premier appelant » (deux bannières coexistent pendant le passage liste → tracker, `ScreenStage._outgoing`) :
  - `_update` : une demande à Google par lancement, gardée et partagée avec `checkChoices` (qui n'en refait une que si celle du lancement a échoué) ;
  - chaque appelant attend ensuite **son** `isOnTop` ; le premier qui voit `true` lance `_form` (un seul à la fois), les autres l'attendent ; puis `_start` (un seul) ;
  - un abandon (`null`) ne vaut que pour son appelant ; un `ready` suivant ne redemande rien à Google. Le test devient « le formulaire vient au `ready` suivant ; toujours une seule demande ».
- **Task 3, `isOnTop`.** `null` aussi quand le compte est devenu Premium entre-temps (un achat pendant que le formulaire attend sous le paywall), et `false` tant que l'app n'est pas au premier plan (`WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed`).
- **Task 3, tous les chargements par une seule porte.** `BannerAd.load()` démarre le SDK à lui seul : `didChangeDependencies` et `didUpdateWidget` (rotation) passent par un seul `_maybeLoad()` gardé (Premium connu et faux, `ready` vrai, pas de demande en cours).
- **Task 3, le verrou `AdService().disable()`.** `main.dart` ne l'appelle plus (ni `enable`, ni `init`) : posé une fois à la connexion avec un état Premium qui peut être celui du compte d'avant, il empêchait un compte redevenu gratuit d'avoir formulaire et bannière jusqu'au lancement suivant. La bannière se garde elle-même sur `!isPremium && premiumKnown` ; `disable()` reste pour les tests.
- **Task 3, la mesure d'app de Google avant le consentement (oubli du plan).** `AndroidManifest.xml` : `<meta-data android:name="com.google.android.gms.ads.DELAY_APP_MEASUREMENT_INIT" android:value="true"/>` ; `Info.plist` : `GADDelayAppMeasurementInit` = `true` (sans effet aujourd'hui, aucun `GoogleAppMeasurement` dans `Podfile.lock`, mais il tient si une mise à jour l'amène).
- **Task 2, `premiumKnown`.** « Le serveur ou la copie du téléphone » (la spec) : `premiumKnown => _account != null && _knownFor == _account` ; `_knownFor = _account` dans `applyServerPremium` (à chaque appel, même sans changement de valeur — un compte gratuit est déjà `false`) et dans `_setServerPremium`, et dans `onAccount` quand l'état mis en cache existe et est celui de ce compte (après l'écriture de migration 1.4.0). Le test « un compte gratuit devient connu par `applyServerPremium(false)` » s'ajoute.
- **Task 4.** La ligne vit dans un petit widget à état (`SettingsScreen` est sans état) qui appelle `checkChoices()` une fois quand `premiumKnown && !isPremium`. Sans réseau : `MessageDialog.show(context, message: t('email.network'))`, comme ailleurs dans l'app — pas de SnackBar.
- **Task 3, le test des sources.** Trois assertions sur `lib/` : `MobileAds.instance` seulement dans `ad_service.dart` ; `(AdService\(\)|\badService)\s*\.init\(` seulement dans `ad_consent.dart` ; `BannerAd(` seulement dans `ad_banner.dart`.
- **Task 1, essais sur appareil.** `--dart-define=AD_CONSENT_RESET=true` (débogage seulement) appelle `ConsentInformation.instance.reset()` au lancement, pour refaire accepter puis refuser ; Task 5 le met dans la liste de `docs/FABLE.md`, avec les deux formulaires (consentement, options) nommés pour l'iPhone (présentation sous UIScene).
