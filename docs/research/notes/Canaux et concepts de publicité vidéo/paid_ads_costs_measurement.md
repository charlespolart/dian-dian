# Paid user acquisition for a tiny SDK-free indie subscription app (late 2026): costs, minimum budgets, and measurement without an ad or attribution SDK

Research date: 13 December 2026. Every finding carries the date of its source where one was available. Sources from before 2025 are flagged as possibly outdated. Vendor blogs are marked as such. "SDK-free" means no third-party ad, MMP, Meta, TikTok or Firebase SDK. A one-line call to Apple's own system framework (StoreKit / AdAttributionKit) is treated separately: it is not an SDK, but it is a code change.

---

## 1. Campaign objectives per platform, and which ones need an SDK, MMP or events API (iOS SKAdNetwork / AdAttributionKit, Android, Google)

### Takeaway
For an app with no SDK and no MMP, **none of Meta, TikTok or Google offers an install-optimised iOS campaign that its documentation supports.** Meta silently falls back to optimising for link clicks. TikTok measures only traffic to the store, and its iOS 14+ SKAN campaigns need an MMP SDK. Google's iOS App campaigns rely on Firebase / on-device measurement. **Android is the exception on Google: App campaigns can optimise on Google Play installs with no code in the app.** Apple Ads is the one channel that needs nothing in the app at all. Separately, Apple's own documentation says SKAdNetwork / AdAttributionKit postbacks only exist if **the advertised app calls a conversion-value update method at least once (ideally at first launch)**. It is not automatic. So "SKAN only, no SDK" still needs that one native call.

### Cited Findings

**Apple: what the advertised app itself must do for SKAN / AdAttributionKit postbacks (Apple developer documentation, read 2026-12-13)**
- SKAdNetwork: "The advertised app doesn't require any configuration to participate in install validation. However, to register ad attributions, the app needs to call one of the methods that update conversion values when the app first launches." The methods are `updatePostbackConversionValue(_:coarseValue:lockWindow:completionHandler:)`, `updatePostbackConversionValue(_:coarseValue:completionHandler:)` and `updatePostbackConversionValue(_:completionHandler:)`. — [Apple, Configuring an advertised app (SKAdNetwork)](https://developer.apple.com/documentation/storekit/configuring-an-advertised-app)
- AdAttributionKit: "The advertised app needs to call one of the methods that update the postback's conversion value at least once to begin the postback's conversion window. It's recommended that the app updates the conversion value when the app first launches." The methods are `updateConversionValue(_:)`, `updateConversionValue(_:coarseConversionValue:lockPostback:)` and `updateConversionValue(_:lockPostback:)`. — [Apple, Configuring an advertised app (AdAttributionKit)](https://developer.apple.com/documentation/adattributionkit/configuring-an-advertised-app)
- Apple's SKAdNetwork overview lists the advertised app's duty as: "Register an app installation by updating the conversion value when the user first launches the app by calling one of the conversion updating methods." The AdAttributionKit overview says the same: "Register a conversion by updating the conversion value when a person first launches the app." — [Apple, SKAdNetwork](https://developer.apple.com/documentation/storekit/skadnetwork); [Apple, AdAttributionKit](https://developer.apple.com/documentation/adattributionkit)
- The older `registerAppForAdNetworkAttribution()` is deprecated since iOS 15.4 ("Use updatePostbackConversionValue… instead"). Its doc says advertised apps "call this method or updateConversionValue(_:) when the app first launches. Both methods generate an install notification." — [Apple, registerAppForAdNetworkAttribution()](https://developer.apple.com/documentation/storekit/skadnetwork/registerappforadnetworkattribution())
- `updatePostbackConversionValue(_:coarseValue:lockWindow:…)`: "Call this method when the user first launches an app to register the app installation… The system automatically determines the method's behavior based on the ad's version… the app doesn't need to know the ad version." — [Apple, updatePostbackConversionValue(_:coarseValue:lockWindow:completionHandler:)](https://developer.apple.com/documentation/storekit/skadnetwork/updatepostbackconversionvalue(_:coarsevalue:lockwindow:completionhandler:))
- Interoperability: SKAdNetwork calls are mirrored into AdAttributionKit ("SKAdNetwork bridges the conversion values between the two frameworks by mirroring the call into AdAttributionKit"). "If your app doesn't have any pending postbacks — for instance because a person hasn't seen an ad for your app — the system ignores calls." So one SKAN update call at launch covers both frameworks and is a no-op for organic users. — [Apple, AdAttributionKit–SKAdNetwork interoperability](https://developer.apple.com/documentation/adattributionkit/adattributionkit-skadnetwork-interoperability)
- Timing: the minimum time between a conversion and the ad network receiving a postback is "24 to 48 hours". AdAttributionKit offers three conversion windows. Click-through attribution covers installs within 30 days of a tap. View-through attribution covers installs within 24 hours of a view (iOS 17.4+). — [Apple, Receiving ad attributions and postbacks](https://developer.apple.com/documentation/adattributionkit/receiving-ad-attributions-and-postbacks); [Apple, Ad attribution page](https://developer.apple.com/app-store/ad-attribution/)
- Developers can receive **a copy of every winning postback on their own server**:
  - SKAdNetwork: Info.plist key `NSAdvertisingAttributionReportEndpoint`, with postbacks POSTed to `https://<domain>/.well-known/skadnetwork/report-attribution/`.
  - AdAttributionKit: key `AttributionCopyEndpoint`.
  - "The postback that developers receive is an exact copy of the winning postback that the device sends to the ad network."
  - Sources: [Apple, SKAN advertised app](https://developer.apple.com/documentation/storekit/configuring-an-advertised-app); [Apple, AAK advertised app](https://developer.apple.com/documentation/adattributionkit/configuring-an-advertised-app); [Apple, Receiving postbacks](https://developer.apple.com/documentation/adattributionkit/receiving-ad-attributions-and-postbacks)
- Practitioner sources state that a postback still arrives with a *null conversion value* when privacy thresholds aren't met. None states that a postback arrives when the app never calls the update method. — [Airbridge, SKAN 3 postback considerations](https://help.airbridge.io/en/guides/skadnetwork-3-postback-considerations); [Branch SKAdNetwork FAQ](https://help.branch.io/docs/skanetwork-faq)
- A vendor blog dated 2026-10-15 claims "Meta, Google, and TikTok each ingest SKAN postbacks and show SKAN campaign data in their own dashboards," and says an MMP is optional for a single network at small spend. It doesn't describe the app-side setup. — [Farvero, Do you need an MMP for iOS, or is SKAN enough? (2026-10-15)](https://farvero.com/blog/mmp-or-skan-ios-attribution/). This conflicts with TikTok's own help page (below).

**Meta (Facebook / Instagram)**
- Meta's Business Help Center (as returned by search, undated): you don't need to register your app or implement the SDK to run app ads with the App Installs objective, but the ads will automatically optimise for **link clicks** rather than installs. Without registration and the SDK, the campaign will not track any installs from the ads. — [Meta Business Help Center, About app ads](https://www.facebook.com/business/help/mobile_app_ads) (wording from the search snippet; the page itself could not be fetched)
- Meta developer docs on SKAdNetwork campaigns (undated, current site):
  - The promoted app must have "at least v8.0 of the Meta Business SDK", and an MMP SDK must be updated if one is used.
  - Campaigns use `campaign_attribution` = `SKADNETWORK` or `AEM`.
  - Per Meta App ID on iOS 14+, advertisers "can have 9 ad campaigns, spread across up to 9 ad accounts, and 5 ad sets".
  - Deferred deep linking is not available for new iOS 14+ SKAN campaigns.
  - AEM limits apps to 8 conversion events.
  - Source: [Meta for Developers, AEM and limitations of SKAdNetwork](https://developers.facebook.com/documentation/app-ads/SKAdNetwork-aem-and-limitations)
- Meta developer overview: objectives other than App Installs need the Meta Business SDK, the Conversions API or a partner integration. App install campaigns can be run "using the Marketing API or the Ads Manager." — [Meta for Developers, App Ads overview](https://developers.facebook.com/docs/app-ads/overview)
- Marketing API: app ads accept objectives APP_INSTALLS, LINK_CLICKS or CONVERSIONS (legacy names; the current name is OUTCOME_APP_PROMOTION), and a promoted object with `application_id` and `object_store_url` is required. — [Meta Marketing API, App Ads](https://developers.facebook.com/documentation/ads-commerce/marketing-api/mobile-app-ads)
- Practitioner view (Marcus Burke, writing up the RevenueCat Meta Ads masterclass, 2026-07-07):
  - "The Facebook SDK is free and sufficient for running app promotion campaigns."
  - Web campaigns can run via AppStack or an MMP using deferred deep links.
  - AEM is click-through only, whereas web campaigns get view-through attribution.
  - Ads Manager's standard windows favour web campaigns.
  - Source: [Marcus Burke, RevenueCat Meta Ads Masterclass (2026-07-07)](https://marcuscnslt.substack.com/p/revenuecat-meta-ads-masterclass)

**TikTok**
- TikTok help (last updated April 2025): "If you do not use a third-party ad measurement service, you can still create the app," but "TikTok Ads Manager will only measure traffic to your app store, not conversion data." Partner click/impression URLs can be added later. — [TikTok Business Help, Set up app attribution](https://ads.tiktok.com/help/article/set-up-app-attribution-tiktok-ads-manager?lang=en)
- TikTok help (last updated August 2026) on iOS 14+ dedicated (SKAN) campaigns:
  - Requires you to "update your Mobile Measurement Partner SDK to a version that supports the SKAdNetwork API", with conversion values configured "in the MMP interface".
  - Up to 15 dedicated campaigns per iOS app and 5 ad groups per campaign.
  - SKAN conversions can be delayed by up to 72 hours. TikTok advises no changes for 72 h after launch or edits, then another 72 h before judging.
  - SKAN 4 has 3 windows covering up to 35 days. View-through is fixed at 24 h and counts only impressions of 3 s or more.
  - SKAN metrics have no geo, age or gender breakdowns.
  - Source: [TikTok Business Help, Performance and reporting considerations for iOS 14 dedicated campaigns (Aug 2026)](https://ads.tiktok.com/help/article/performance-reporting-considerations-ios14-dedicated-campaigns)
- The non-MMP route is TikTok's own App Events SDK, which can update the SKAN conversion value itself. — [TikTok Business Help, Integrate App Events SDK](https://ads.tiktok.com/help/article/how-to-integrate-tiktok-app-events-sdk)
- RevenueCat's TikTok guide (2024-09-17, possibly outdated):
  - Install is "the only option if you invest in an iOS app."
  - Without the iOS 14 dedicated toggle, "SKAdNetwork won't measure anything, and +99% of the audience won't be measured."
  - TikTok's native SDK at the time needed an account manager to request access.
  - Source: [RevenueCat, The essential guide to TikTok Ads for subscription apps (2024-09-17)](https://www.revenuecat.com/blog/growth/tik-tok-ads-guide-mobile-apps)

**Google (App campaigns, YouTube inventory)**
- Android: "Google Ads automatically tracks app installs from the Google Play store as conversions". With "codeless conversion tracking with Google Play, you'll track new users as installs." In-app actions need Firebase or a third-party analytics SDK. — [Google Ads Help, About mobile app conversion tracking](https://support.google.com/google-ads/answer/6100665); [Google Ads Help, Measure app conversions with Google Play](https://support.google.com/google-ads/answer/6255257)
- iOS: Google's iOS measurement page lists Google Ads modeled conversions, Integrated Conversion Measurement (through App Attribution Partners) and SKAdNetwork ("Only SKAdNetwork installs are reported in Google Ads through the dedicated SKAdNetwork report"). On-device measurement runs through the Google Analytics for Firebase SDK. Google states it does **not** currently support AdAttributionKit for attribution. Google recommends 8 or fewer install campaigns per iOS app. — [Google Ads Help, Understanding iOS App campaign measurement and reporting](https://support.google.com/google-ads/answer/16771743?hl=en); [Google Ads Help, On-device conversion measurement for iOS](https://support.google.com/google-ads/answer/12119136?hl=en); [Google Ads Help, iOS App campaign best practices](https://support.google.com/google-ads/answer/10384955)

**Apple Ads (formerly Apple Search Ads)**
- Ads run in App Store search results and on other App Store placements. Since **3 March 2026**, up to two ads can appear per search query, in the top slot or further down. Advertisers can't pick or bid for a position. The rollout started in the UK and Japan, with all markets by end of March 2026. — [MacDailyNews (2026-01-23)](https://macdailynews.com/2026/01/23/apple-to-roll-out-more-ads-in-app-store-search-results-starting-march-2026/); [AppTweak, Apple Ads search results are expanding](https://www.apptweak.com/en/aso-blog/apple-ads-search-results-are-expanding)
- Apple Ads reports installs in its own dashboard:
  - Tap-through installs are new downloads plus redownloads "within a 30-day window" of the tap.
  - View-through installs use a one-day window.
  - The AdServices attribution API is a separate API for in-app or MMP attribution.
  - Sources: [Apple Ads Help, Reporting options and definitions](https://ads.apple.com/app-store/help/reporting/0023-reporting-options-and-definitions); [Apple Ads Help, Attribution API](https://ads.apple.com/app-store/help/reporting/0028-apple-ads-attribution-api)
- Advanced campaigns are pay-per-tap with "No budget maximum" and no published minimum. Basic is pay-per-install, capped at "up to $10,000 (U.S.) per app, per month". New eligible accounts get a 100 USD credit. — [Sonar, Apple Search Ads cost (2026-09-26, citing Apple help)](https://trysonar.app/blog/apple-search-ads-cost)

**Reddit, Pinterest, Snapchat**
- Reddit (PPC Land, 2026-05-20):
  - App install campaigns report SKAN, first-party and MMP data side by side ("Dual Attribution").
  - SKAN 4 support since December 2023.
  - App Event Optimization requires connecting Reddit's pixel or SDK to app analytics.
  - Lowest-cost autobidding for App Installs since February 2024.
  - The article doesn't say an MMP is mandatory for install campaigns.
  - Source: [PPC Land, Reddit rolls out dual attribution and Max campaigns for app advertisers (2026-05-20)](https://ppc.land/reddit-rolls-out-dual-attribution-and-max-campaigns-for-app-advertisers/)
- An indie iOS developer ran Reddit ads (May 2025) with **no SDK and no MMP**, limiting ads to iOS devices and reading results in App Store Connect grouped "By App Referrer". — [Matt Corey, Rethinking my indie app advertising (2025-05-27)](https://mattcorey.substack.com/p/rethinking-my-indie-app-advertising)
- Pinterest: one Pinterest help page says SKAdNetwork applies "to app installs and the measurement of subsequent in-app events". Another Pinterest page says app install ads were deprecated in 2021. An archived 2021 page describes an App Install objective measured via MMPs. Current status is unclear. — [Pinterest Help, Preparing for iOS 14](https://help.pinterest.com/en/business/article/preparing-for-ios14); [Pinterest Help node 2541](https://help.pinterest.com/en-gb/node/2541)
- Snapchat: MMP partners (e.g. Branch) share postbacks through "Snap App Details". No source was found saying Snap app-install campaigns work without an MMP or the Snap SDK. — [Branch docs, Snap](https://help.branch.io/docs/snap)

### Inferences
- **Meta, iOS, SDK-free:** realistically you can run an "App promotion" campaign that optimises for link clicks (installs not tracked), or a Traffic campaign to a landing page or store URL. An install-optimised iOS SKAN campaign is documented as needing Meta SDK v8+ or an MMP.
- **TikTok, iOS, SDK-free:** an app campaign without an MMP measures "traffic to the app store" only, so it is in effect a click campaign. SKAN campaigns are documented as MMP-dependent. Farvero's claim that TikTok ingests SKAN with no MMP contradicts TikTok's August 2026 help page. Trust TikTok's page for planning, and treat the claim as untested.
- **Google, Android:** the only native install-optimised campaign that works with zero code in the app. Installs come from Google Play conversion data.
- **Google, iOS:** effectively needs Firebase or a partner. Without them, only SKAN installs would appear in the dedicated SKAN report, and the app would still need the Apple update call.
- **Apple Ads:** the one channel where the platform itself reports installs with nothing in the app.
- **Optional middle path, separate from the SDK-free default:** add the single native call `SKAdNetwork.updatePostbackConversionValue(0, coarseValue: .low, lockWindow: false)` (or the AdAttributionKit equivalent) at first launch, plus the `NSAdvertisingAttributionReportEndpoint` / `AttributionCopyEndpoint` key. This uses no third-party code and no advertising ID. It makes SKAN/AAK postbacks exist and sends copies to the developer's own backend. The platforms' docs still say Meta and TikTok need their SDK or an MMP to *set up* SKAN campaigns, so this mainly gives the developer a first-party, cryptographically signed count of ad-driven installs by network and campaign, not platform optimisation.
- **Full-SDK option, kept separate:** Meta SDK (free) or TikTok App Events SDK or an MMP would unlock install / trial-optimised campaigns on Meta and TikTok iOS. That contradicts the current "no tracking SDK" stance, and Meta's own SDK collects data that would need privacy-label changes (not researched here).

### Gaps
- No Apple statement was found on what happens if an advertised app never calls any update method. The docs say the call is needed "to register ad attributions" / "to begin the postback's conversion window", which implies no postback, but there is no explicit "no postback" sentence.
- Could not fetch Meta's help-center page itself, so the "optimises for link clicks without SDK" wording comes from a search snippet of that page.
- No current official Pinterest or Snapchat page confirmed whether an app-install objective exists without an MMP in 2026.
- Not verified whether TikTok's Traffic objective accepts an App Store or Play URL as the destination, as opposed to a landing page.
- Not verified whether Google iOS App campaigns can be created at all with zero conversion tracking.
- YouTube Shorts as a standalone app-promotion placement: not researched. App campaigns serve across Google inventory, but no 2025–2026 doc was read on selecting Shorts only.

---

## 2. SDK-free measurement options, their real precision, and Apple's and Google's privacy positions

### Takeaway
The SDK-free toolkit:
- App Store Connect campaign links (`pt`/`ct`): a 5-user threshold, a 24 h delay, and **a first-time download counts only if it happens within 24 h of the link tap**.
- App Store custom product pages: up to 70, each with its own URL and analytics.
- App Store Connect's "App referrer" source breakdown.
- Apple Ads' own install reporting: 30-day tap window, no SDK.
- Play Console's `utm_source` / `utm_campaign` dimensions: low-volume values get grouped into "Other".
- Google Ads' Play-install conversions.

All are aggregate and thresholded. At a few dozen installs a month, many campaigns will sit under the reporting thresholds. SKAN / AdAttributionKit is designed not to be "tracking" and does not require ATT.

### Cited Findings

**App Store Connect campaign links**
- What a link is: `pt` (provider token) identifies the developer account. `ct` (campaign token, up to 30 characters) identifies a campaign. Example: `https://apps.apple.com/app/apple-store/id123456789?pt=123456&ct=test1234&mt=8`. — [App Store Connect Analytics Help, Campaign links](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/)
- What is measured: Analytics "captures the impressions, product page views, downloads, usage, sales, and subscriptions tied to each campaign token", filterable by territory, device and page type. — [same](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/)
- Attribution rules:
  - **First-time download** counts only when a user "downloads your app for the first time within 24 hours of using your campaign link".
  - "If a user clicks more than one campaign link… only the most recent link receives credit for subsequent sales."
  - Source: [same](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/)
- Thresholds and delays:
  - "Each metric for your campaign will appear in the dashboard if the metric meets a minimum threshold of 5 in the date range selected."
  - Data appears only after "first-time downloads from at least five individual users".
  - Campaigns appear "only after a minimum of 24 hours since their launch".
  - Detailed reports may withhold or combine small rows.
  - You "can't generate a campaign link until your app has data".
  - Source: [same](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/)
- The App Store redirects every user to their local storefront regardless of the storefront in the link. Tokens also work in Smart App Banners and `SKStoreProductViewController`. — [same](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/)
- A developer forum report says "Not enough data" blocked campaign creation at 4 downloads. — [Apple Developer Forums thread 737670](https://developer.apple.com/forums/thread/737670)

**App Store Connect source types**
- **App referrer** = "Users tapped a link in an app that brought them to your product page", including StoreKit loads and Apple apps except Safari. On iOS, taps from non-Safari browsers such as Chrome are attributed to that browser as an app referrer. **Web referrer** = links from websites, credited to the last URL in a Safari redirect chain. **App Store search** includes Apple Ads search results ads. — [App Store Connect Analytics Help, Acquisition](https://developer.apple.com/help/app-store-connect-analytics/acquisition/acquisition)
- Sales, usage and subscriptions are attributed to the source recorded at first download or redownload. A manual redownload resets the source. — [same](https://developer.apple.com/help/app-store-connect-analytics/acquisition/acquisition)

**Custom product pages**
- Up to **70** custom product pages per app; the limit doubled from 35 on 2025-10-29. — [Apple, Custom product pages](https://developer.apple.com/app-store/custom-product-pages/); [MacRumors (2025-10-29)](https://www.macrumors.com/2025/10/29/apple-developer-app-store-updates/)
- Each page has a unique URL and can be made visible in App Store search by adding keywords. Performance is measured in App Analytics: product page views, downloads, conversion rate, retention. — [Apple, Custom product pages](https://developer.apple.com/app-store/custom-product-pages/)

**Apple Ads reporting**
- Installs (tap-through) are reported in the Apple Ads dashboard with a 30-day window; view-through with a 1-day window; redownloads are included. — [Apple Ads Help, Reporting definitions](https://ads.apple.com/app-store/help/reporting/0023-reporting-options-and-definitions)
- The AdServices attribution API "applies only to iOS customers who have tapped an ad and have downloaded the app within 30 days." — [Apple Ads Help, Attribution API](https://ads.apple.com/app-store/help/reporting/0028-apple-ads-attribution-api)
- One developer reports AdServices attributing more installs than Apple Ads reporting (one person's observation, not an Apple statement). — [Apple Developer Forums thread 822640](https://developer.apple.com/forums/thread/822640)

**Google Play Console**
- The store listing acquisition report breaks down by `utm_source` and `utm_campaign` (the values of those parameters in deep links to the store listing). UTM source appears only when traffic source = ads and referrals. Values "without enough visitors or acquisitions" are grouped under "Other". — [Play Console Help, store listing acquisition](https://support.google.com/googleplay/android-developer/answer/9859173?hl=en)
- "From June 2026, the primary metrics for store listing performance are based on unique clicks". Completed acquisitions remain in overview, statistics and downloadable reports. — [same](https://support.google.com/googleplay/android-developer/answer/9859173?hl=en)
- "All visits from Google Ads are attributed to the ads and referrals traffic source", and "The Play Console does not provide reporting for Google Ads impressions or conversions." — [same](https://support.google.com/googleplay/android-developer/answer/9859173?hl=en)
- Store listing acquisitions count unique users, so they run lower than installs. — [Play Console Help, acquisition and retention](https://support.google.com/googleplay/android-developer/answer/6263332)

**Web-to-app versus a direct store link**
- No published, reliable benchmark for the click loss caused by an intermediate landing page was found. Practitioner guides say to measure the "friction tax" yourself. — [Airbridge, Web-to-app funnels explained](https://www.airbridge.io/en/blog/web-to-app-funnels-explained)
- Branch advises: "If routing straight to the app store gets you faster installs with no conversion hit, keep it." — [Branch, 6 A/B tests](https://www.branch.io/resources/blog/6-a-b-tests-every-app-growth-team-should-run/)
- High-intent traffic (Apple Ads, Google App campaigns) is said to convert better going straight to the store. Cold Meta and TikTok traffic is usually sent to a landing page first. — [Airbridge](https://www.airbridge.io/en/blog/web-to-app-funnels-explained)
- The only data point found is post-install, not click loss: Adapty data cited by Airbridge gives 1.65% download-to-paid for direct-to-app versus 1.13% for web-to-app. — [Airbridge](https://www.airbridge.io/en/blog/web-to-app-funnels-explained)

**Platform clicks versus store installs: practitioner evidence**
- Matt Corey (2025-05-27) read Reddit results from App Store Connect "By App Referrer" with iOS-only targeting. Day one: Reddit had ~17,000 impressions and 59 clicks for 4 installs; Apple Ads had ~75 impressions and 6 taps for 4 installs. That is roughly a 7% click-to-install rate on Reddit, versus Apple Ads search taps converting at about two-thirds. — [Matt Corey](https://mattcorey.substack.com/p/rethinking-my-indie-app-advertising)
- He earlier integrated AppsFlyer for SKAN and found SKAN "too complex at low volume" and that it produced "nothing useful". — [Matt Corey](https://mattcorey.substack.com/p/rethinking-my-indie-app-advertising)
- Apple Ads search-results conversion rate (tap to install): 66.2% average across the top 15 categories in 2025, down from 67.2% in 2024 (SplitMetrics, cited by Singular). — [Singular, Quarterly report (Q4 2025 data)](https://www.singular.net/quarterly-report-2026-q1/)

**Privacy positions: Apple**
- Apple: AdAttributionKit lets advertisers "verify how many installations came from an ad and measure which campaigns were most effective, without tracking individual users or devices across apps owned by other companies". The postback that Apple signs "doesn't include user- or device-specific data". — [Apple, Ad attribution](https://developer.apple.com/app-store/ad-attribution/); [Apple, AdAttributionKit](https://developer.apple.com/documentation/adattributionkit)
- Apple's ATT page defines tracking as linking user or device data from your app with other companies' data for targeted ads or ad measurement. It says data linked "solely on the user's device and… not sent off the device in a way that can identify the user or device" is **not** tracking and needs no ATT permission. The same page names AdAttributionKit as Apple's "privacy-preserving" attribution technology. — [Apple, User privacy and data use](https://developer.apple.com/support/user-privacy-and-data-use/)
- ATT opt-in in Singular's data fell from 9% to 8% between Q3 and Q4 2025, which is why identifier-based iOS attribution barely works anyway. — [Singular (Q4 2025 data)](https://www.singular.net/quarterly-report-2026-q1/)

### Inferences
- **Precision ladder, best to worst:**
  1. Apple Ads dashboard installs (30-day tap window, per keyword, no code).
  2. Google Ads Android Play installs (no code).
  3. Signed SKAN/AAK postback copies on the developer's server (needs the one native call).
  4. ASC campaign links. Only installs within 24 h of the tap count, so a user who taps a TikTok ad and installs two days later is lost, and the 5-user threshold hides small campaigns.
  5. Play Console UTM: rolled into "Other" at low volume.
  6. ASC "App referrer" totals. Shows, for example, installs from the TikTok, Instagram or Reddit app, but mixes paid and organic taps from the same app.
  7. Country-level baseline versus uplift.
- **Using CPPs as campaign IDs:** a dedicated custom product page per channel (e.g. one CPP URL used only in TikTok ads, one only in Instagram ads) gives a second, independent cut of page views → downloads, on top of `ct`. With 70 CPPs available, per-channel or per-creative pages are feasible.
- **Linking the landing page:** if the landing page forwards UTMs, `pt`/`ct` and the Play `referrer`, its own first-party click counts give the denominator: ad click → landing visit → store-button tap → ASC/Play first-time download. The landing hop adds a measurable loss that should be compared against a direct-to-store ad set.
- **Incrementality at this size:** with only a few hundred users, daily installs per country are likely single digits. A simple pre/post or geo-holdout read means running ads in one country (e.g. CA or AU) for 2–3 weeks and comparing daily first-time downloads and App Store search impressions against the prior weeks and an untouched control country. Only large relative uplifts (×2 or more) will be distinguishable from noise.
- **Privacy label:** the AAK/SKAN update call sends nothing from the developer to a third party. The OS sends a crowd-anonymised postback. On Apple's definitions this is not tracking and needs no ATT prompt, so a "no tracking" label stays consistent.

### Gaps
- Apple does not state, on the pages read, whether ASC campaign metrics cover all users or only those who share analytics with developers. Download counts are generally understood to cover all users, but that was not verified here.
- No official Apple statement was found on how calling the SKAN/AAK update API (and receiving postback copies) should be declared in App Privacy "nutrition labels". The inference above rests on the ATT definition, not on label guidance.
- Play Console doesn't publish its "enough visitors" threshold for UTM values, or a data delay.
- No reliable quantified click-loss figure for landing page versus direct store link.

---

## 3. Benchmarks 2025–2026: CPM, CPC, CTR, CPI by platform and country; install-to-trial, trial-to-paid, ROAS / payback

### Takeaway
Typical 2025 costs:
- **CPMs (Gupta Media, 2025 averages):** Meta ~$8.3, TikTok ~$4.1, Pinterest ~$4.7, YouTube ~$7.1, Snapchat ~$8.8.
- **Apple Ads CPI:** US Health & Fitness ~$3.77; France ~$1.78.
- **Blended iOS CPI across networks:** ~$3.8 in Q4 2025.

Subscription funnels, median Health & Fitness (RevenueCat 2026 report, 2025 data): download → trial 6.9%, trial → paid 37.7%, download → paid 2.9% (2.1% for freemium apps overall), D60 revenue per install $0.66. A median freemium app therefore recovers well under $1 per install in its first months, well below the CPIs above.

### Cited Findings

**CPM by platform (Gupta Media tracker, data as of December 2025; global, multi-vertical, includes reach campaigns)**
- 2025 average CPM: Meta $8.32, TikTok $4.09, YouTube $7.05, Snapchat $8.78, Pinterest $4.74. — [Gupta Media, Social media ads cost](https://guptamedia.com/social-media-ads-cost)
- Monthly Meta CPM: Jan 2024 $6.05 · Oct 2024 $8.94 · Nov 2024 $9.61 · Dec 2024 $10.83 · Jan 2025 $8.27 · Oct 2025 $6.95 · Nov 2025 $9.72 · Dec 2025 $10.02. — [Gupta Media](https://guptamedia.com/social-media-ads-cost)
- Monthly TikTok CPM: Jan 2024 $2.25 · Oct 2024 $5.84 · Nov 2024 $5.11 · Dec 2024 $4.90 · Jan 2025 $2.87 · Oct 2025 $4.24 · Nov 2025 $3.27 · Dec 2025 $2.84. — [Gupta Media](https://guptamedia.com/social-media-ads-cost)
- Gupta notes inconsistent update labels on its TikTok table, and Reddit and X CPMs are not covered. — [Gupta Media](https://guptamedia.com/social-media-ads-cost)
- Instagram (Buffer dataset, February 2025): average CPC $1.36, CPM $13.66. — [Buffer, Instagram ads guide](https://buffer.com/resources/instagram-ads-guide/)
- Meta CPM by country, vendor blogs (2026 pages, e-commerce-skewed, mutually inconsistent):

  | Country | Stackmatix range | Adamigo average |
  |---|---|---|
  | US | $10.50–16.80 | $23.00 |
  | France | $6.80–11.20 | not listed |
  | Hong Kong | $6.20–10.20 | $12.50 |
  | Taiwan | $4.80–8.40 | $8.80 |

  Lebesgue gives US $16.08. — [Stackmatix, Facebook ads CPM by country 2026](https://stackmatix.com/blog/facebook-ads-cpm-by-country-2026); [Adamigo, Meta ads CPM & CPC by country 2026](https://www.adamigo.ai/blog/meta-ads-cpm-cpc-benchmarks-by-country-2026); [Lebesgue](https://lebesgue.io/facebook-ads/facebook-cpm-by-country)

**Cross-network blended (Singular, Q4 2025 vs Q3 2025, global, all verticals incl. gaming)**
- Global CPI $1.12 (+8.4%), CPM $2.88, CTR 4.50%, IPM 2.56.
- iOS CPI $3.44 → $3.83; Android CPI $0.57 → $0.66.
- Health & Fitness: 66% of installs on Android, but nearly 80% of revenue on iOS.
- Source: [Singular, Quarterly report](https://www.singular.net/quarterly-report-2026-q1/)

**Apple Ads (search results; AppTweak, published 2026-08-19, 2025 data, medians)**
- By category (US):

  | Category | CPT | CPI | TTR | CR |
  |---|---|---|---|---|
  | Health & Fitness | $1.68 | $3.77 | 7.5% | 50.3% |
  | Productivity | $1.74 | $3.58 | 8.3% | 56.5% |
  | Lifestyle | $1.18 | $2.62 | 7.4% | 54.8% |

  Source: [AppTweak, Apple Ads benchmarks 2026](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)
- By country:

  | Country | CPT | CPI |
  |---|---|---|
  | US | $1.91 | $4.06 |
  | UK | $1.35 | $2.60 |
  | Canada | $1.17 | $2.24 |
  | Australia | $1.15 | $2.19 |
  | France | $0.92 | $1.78 |

  Taiwan and Hong Kong are not given. Country and category datasets differ and are not directly comparable. — [AppTweak](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks)
- SplitMetrics 2025 (top 15 categories, 61 markets): CPT ≈ $2.25, CPA ≈ $3.76, TTR ≈ 9.7%, CR ≈ 66.2%. These are secondary citations of SplitMetrics' report. — [Sonar (2026-09-26)](https://trysonar.app/blog/apple-search-ads-cost); [Singular](https://www.singular.net/quarterly-report-2026-q1/)
- Keywords (Sonar API, US iOS, 2026-09-26): "habit tracker" popularity 57 / difficulty 67; "habit tracker widget" popularity 5 / difficulty 47. US Health & Fitness median CPT $1.59 (AppTweak, as cited by Sonar). — [Sonar](https://trysonar.app/blog/apple-search-ads-cost)
- Sonar's own worked example (hypothetical, not a campaign) for a US habit tracker: $1.59 CPT at 54% CR gives a $2.94 CPI. Assuming a $29.99/yr plan, 10% trial start and 40% trial-to-paid, revenue per install is about $1.02, below the CPI. — [Sonar](https://trysonar.app/blog/apple-search-ads-cost)

**Indie, first-hand (Matt Corey, budgeting app, iOS, April–May 2025, ~$10/day)**

| Metric | Apple Search Ads | Reddit |
|---|---|---|
| eCPM | $141.43 | $0.47 |
| CPC / CPT | $1.59 | $0.70 |
| CPA (install) | $4.36 | $0.82 |

He says the $0.82 still exceeds his ARPU. Google Ads search campaigns gave "nearly zero" impressions. — [Matt Corey (2025-05-27)](https://mattcorey.substack.com/p/rethinking-my-indie-app-advertising)

**Subscription funnel (RevenueCat State of Subscription Apps 2026, 2025 data, 115k+ apps)**
- Download → trial (D30), median: Health & Fitness 6.9%; Business 9.1%; Education and Utilities 6.5%. "Most non-Gaming categories convert between 5–6%." — [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)
- Trial → paid, median:
  - Health & Fitness 37.7% (top quartile above 51.4%, per secondary citation).
  - By region: North America 34.2%, Asia-Pacific 31.9%, Western Europe 29.7%.
  - By trial length: 5–9-day trials 37.4%, ≤4 days 25.5%.
  - Source: [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)
- Download → paid (D35), median: global 2.0%; Health & Fitness 2.9%; **freemium 2.1% vs hard paywall 10.7%**; North America 2.6–2.8% (the report is internally inconsistent). — [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)
- Revenue per install (RPI), median:
  - D14: overall $0.23, Health & Fitness $0.48.
  - D60: overall $0.34, Health & Fitness $0.66.
  - D14 by region: North America $0.38, Western Europe $0.25.
  - D60 by region: North America $0.55, Europe $0.33.
  - Source: [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)
- Year-1 realised LTV per payer: global $23, Health & Fitness $35.64, Productivity $24.95. Health & Fitness is 68% annual plans; Productivity 77% monthly. — [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)
- Median prices: yearly $34.80, monthly $8 (most common $10). — [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)
- RevenueCat's report gives **no ROAS or payback benchmarks**. Contributors only warn that discounts lengthen payback. — [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps)

### Inferences
- **Unit economics for this app** (prices $2.99 / $14.99 / $29.99, roughly 40% of RevenueCat medians):
  - Net of Apple's 15% Small Business commission, an annual subscriber yields about $12.7 in year 1 and a lifetime buyer about $25.5.
  - Assume year-1 net revenue per payer of $13–20 and a freemium download-to-paid rate of 2–3%. Year-1 revenue per install is then about **$0.26–0.60**.
  - Against benchmark CPIs (Apple Ads France $1.78, UK $2.60, US Health & Fitness $3.77; blended iOS $3.8; indie Reddit $0.82), **12-month ROAS would be roughly 7–35% for search/social installs, and around 30–70% even at Reddit-like $0.82.**
  - Paid UA will not pay back at benchmark costs. It only makes sense as (a) a capped learning or creative-testing budget, (b) a push to lift App Store keyword ranking and visibility in the January peak, or (c) if conversion turns out far above median (e.g. 5%+ download-to-paid).
- **Country choice:** France and other non-US markets have much cheaper Apple Ads CPI ($1.78 vs $4.06 US). Trial-to-paid and RPI are lower in Western Europe (29.7%, D60 $0.33) than in North America (34.2%, D60 $0.55). Net per-install value is roughly proportional, so cheap geos are not automatically better.
- **Taiwan and Hong Kong:** no cost or conversion benchmarks found. Vendor Meta CPMs for both suggest roughly France-level CPMs.

### Gaps
- No platform-specific 2025–2026 CPI for TikTok, Meta or Pinterest *for health, fitness, productivity or lifestyle apps* from a methodologically transparent source. Vendor blogs give contradictory numbers (e.g. "Meta subscription Health & Fitness CPI $7.80 iOS") with unclear provenance, so they were left out.
- No Apple Ads CPT data found for "mood tracker", "year in pixels" or "journal" keywords.
- No published ROAS or payback benchmarks for small subscription apps. Liftoff and AppsFlyer 2026 non-gaming CPI tables were not reachable in this session.
- No benchmarks for Taiwan or Hong Kong on any platform beyond vendor Meta CPM ranges.

---

## 4. Minimum viable budgets, learning phases, creative testing, and when paid ads aren't worth it

### Takeaway
Hard platform minimums:
- TikTok: >$20/day per ad group, >$50/day at campaign level if a campaign budget is set.
- Reddit: $5/day.
- Snapchat: $5/day.
- Apple Ads: none.
- Meta: no fixed minimum found.

Learning phases need about 50 optimisation events a week on Meta and TikTok, and about 100 conversions on Google before judging, with a budget of 50× target CPI. At €100 / €500 / €1,500 a month (€3 / €16 / €50 a day), only Apple Ads and click-optimised Meta, Reddit or boosted posts can run continuously. TikTok fits only at the €1,500 tier, or as short bursts. Install-optimised learning is out of reach without an SDK anyway.

### Cited Findings
- TikTok daily budget minimums (official): campaign level "Budget must exceed $50"; ad group level "Budget must exceed $20". Lifetime budget minimum = days × minimum daily budget. — [TikTok Business Help, About budgets](https://ads.tiktok.com/help/article/budget?lang=en)
- TikTok, official, on learning and scaling:
  - Scale when an ad group has "at least 50 conversions within a week".
  - Don't change targeting, bid or budget before the learning phase passes.
  - After learning, raise budgets ≤30% per adjustment, no more often than every 2 days.
  - An older TikTok article cites a 10-conversion figure instead (conflict).
  - Sources: [TikTok, Scaling auction ad spend](https://ads.tiktok.com/help/article/scaling-auction-ad-spend-solutions); [TikTok, Budget best practices](https://ads.tiktok.com/help/article/budget-best-practices); [TikTok, Bidding & budget solutions](https://ads.tiktok.com/help/article/bidding-budget-solutions-drive-tiktok-auction-ad-performance)
- Meta learning phase:
  - About 50 optimisation events within 7 days of the last significant edit, otherwise "Learning Limited". The event is whatever the ad set optimises for (50 link clicks for a link-click ad set).
  - Jon Loomer saw a test showing 10 events in 3 days but notes the official docs still say 50 in 7.
  - Source: [Jon Loomer, Is the learning phase 10 or 50 events?](https://www.jonloomer.com/learning-phase/)
- Marcus Burke (2026-07-07): Meta's 50-per-week is "arbitrary". About 20 relevant events per week is preferable to 100 irrelevant ones, and learning usually settles in about 3 days. Creative testing: 3–10 ads per ad set on a weekly cycle, with tests in a separate campaign at ~20% of business-as-usual spend. — [Marcus Burke](https://marcuscnslt.substack.com/p/revenuecat-meta-ads-masterclass)
- Google App campaigns:
  - Budget ≥50× target CPI for tCPI campaigns; 10× (install-type) or 15× (engagement-type) target CPA for tCPA.
  - Wait for at least 100 conversions before judging; avoid budget or bid changes over 20%.
  - Sources: [Google Ads Help, Best practices for App campaigns](https://support.google.com/google-ads/answer/14104492?hl=en); [Google Ads Help, Evaluate performance](https://support.google.com/google-ads/answer/7130502?hl=en)
- Apple Ads: no minimum spend or daily budget. Sonar's illustrative tiers: $5/day as a test (~$152/month), $20/day enough for one tight exact-match campaign, $50/day for "real volume" only if CPI is below LTV. — [Sonar (2026-09-26)](https://trysonar.app/blog/apple-search-ads-cost)
- Reddit: $5/day for standard campaigns; Max campaigns $20/day or $620 lifetime (vendor blog, not confirmed by Reddit). — [Stackmatix, Reddit ads minimum spend](https://www.stackmatix.com/blog/reddit-ads-minimum-spend)
- Snapchat: $5/day minimum since January 2021 (old, secondary). — [Stackmatix, Snapchat ads cost](https://www.stackmatix.com/blog/snapchat-ads-cost)
- Pinterest: no published minimum found.
- Creative volume (RevenueCat TikTok guide, 2024-09-17, aimed at larger advertisers): "at least 15 new quantity ads and five quality ads per week", "50 new ads per month", and a typical creative win rate of about 15%. — [RevenueCat](https://www.revenuecat.com/blog/growth/tik-tok-ads-guide-mobile-apps)
- An indie developer's view (2025-05-27): even a $0.82 CPA on Reddit exceeded ARPU, so he would scale only once CPA is below ARPU, which would need better tracking. — [Matt Corey](https://mattcorey.substack.com/p/rethinking-my-indie-app-advertising)

### Inferences
- **€100/month (~€3.3/day)**
  - Fits: Apple Ads on a handful of exact-match keywords in one or two countries (France has the cheapest CPI), or a few Instagram boosts / TikTok Promote bursts.
  - Doesn't fit: TikTok Ads Manager (one ad group needs >$20/day ≈ $600/month).
  - Expected volume at $1.8–4 CPI: about 25–55 installs a month, around 1 payer.
  - Result: unmeasurable as ROAS. Read it as keyword and creative learning only.
- **€500/month (~€16/day)**
  - Fits: Apple Ads (€5–10/day) plus one Meta or Reddit click-optimised test (€5–10/day), or a TikTok Ads Manager burst of one ad group at $20/day for about 3 weeks in a single month (e.g. January).
  - Meta link-click learning is reachable (50 clicks/week at ~$0.7–1.4 CPC ≈ $35–70/week). Install-optimised learning is not, and is not available without an SDK anyway.
- **€1,500/month (~€50/day)**
  - Fits: TikTok continuously (one ad group at $20–30/day with 3–6 creatives) plus Apple Ads at €10–20/day.
  - At benchmark CPIs: about 400–800 paid installs a month, about 10–20 payers.
  - Enough to clear ASC's 5-download thresholds per campaign and to see a geo-level uplift.
- **Creatives per test:** given the TikTok minimum and Marcus Burke's 3–10 ads per ad set, a small advertiser should test about 3–5 creatives per ad group and accept that each gets only $5–10/day.
- **Objective choice for an SDK-free app:** traffic / link-click (or video-view, for creative testing) objectives are the honest choice. Install objectives on Meta and TikTok silently degrade to clicks or store-traffic optimisation anyway. Apple Ads is the one place where "install" is natively measured.
- **When not to bother:** if year-1 revenue per install is about $0.3–0.6 (section 3), every channel's CPI exceeds it. Ads are worth running only as a time-boxed experiment, ideally in the January peak (section 6), with a pre-set budget cap and a written success criterion such as "≥2× uplift in daily first-time downloads in the test country".

### Gaps
- No official Meta minimum daily budget for app promotion or traffic campaigns was found.
- No official Reddit, Snapchat or Pinterest minimum-budget pages were read; figures are from vendor blogs.
- No small-budget practitioner write-up (€5–50/day) for TikTok or Meta app campaigns *without* an SDK with real numbers was found, apart from the Reddit/Apple account above. The TikTok "$50K/month indie" stories found were vendor-marketing retellings and were left out.

---

## 5. Boosting organic posts (TikTok Promote, Instagram Boost, Spark Ads)

### Takeaway
Boosts are the cheapest entry point:
- **Instagram Boost:** from about $1/day, with goals of profile visits, website visits or messages.
- **TikTok Promote:** from about $3/day, with goals of video views, website visits or followers.
- **Spark Ads:** the Ads Manager way to run an existing organic post (own or authorised creator's) as an ad. It is subject to the $20/ad group/$50 campaign minimums.

None optimise for installs without an SDK. They make sense as a first step for an SDK-free app *to find which organic video earns cheap views and link clicks*, not to buy installs.

### Cited Findings
- Instagram Boost: goals are "more profile visits", "more website visits" or "more messages"; the minimum is $1/day per Buffer and RivalIQ. Meta suggests $5/day for 6 days (cited by Shopify). Boosts can't be edited once active. — [Buffer](https://buffer.com/resources/instagram-ads-guide/); [RivalIQ](https://www.rivaliq.com/blog/boost-instagram-post/); [Shopify](https://www.shopify.com/blog/how-to-boost-instagram-post)
- TikTok Promote (third-party guides): goals are video views, website visits or followers, from about $3/day; analytics show views, likes, comments, shares and website visits. — [Sprout Social, TikTok Promote](https://sproutsocial.com/insights/tiktok-promotion/)
- Spark Ads (TikTok help): a native format that uses organic posts as ads, from your own account or an authorised creator's. Creators issue authorisation codes valid 7, 30, 60 or 365 days (per a third-party guide). — [TikTok Business Help, About Spark Ads](https://ads.tiktok.com/help/article/spark-ads-faq); [Sprout Social](https://sproutsocial.com/insights/tiktok-promotion/)
- Spark versus non-Spark costs (vendor and agency data, inconsistent):
  - Dynamoi: Spark CPM about $5–10 versus non-Spark $3–6, with CPA 25–40% lower for Spark.
  - Another roundup: Spark CPM about $11.85 versus $9.16 in-feed.
  - A scandiweb A/B test found standard single-video ads beat Spark on CPM, CPC and CTR.
  - Sources: [Dynamoi, Spark vs non-Spark](https://dynamoi.com/learn/comparisons/tiktok-spark-ads-vs-non-spark-ads); [Digital Applied, TikTok ads benchmarks 2026](https://www.digitalapplied.com/blog/tiktok-ads-benchmarks-2026-cpc-cpm-cvr-industry)
- Spark Ads in Ads Manager follow the normal budget minimums of >$20/day per ad group and >$50/day per campaign. — [TikTok Business Help, About budgets](https://ads.tiktok.com/help/article/budget?lang=en)

### Inferences
- For an SDK-free app, a sensible sequence is:
  1. Post organically.
  2. Boost the 1–2 best performers with $3–10/day for 3–7 days, using the "website visits" goal pointed at the UTM-forwarding landing page, or a profile visit with a link in bio.
  3. Read click counts on the landing page and downloads in ASC "App referrer" (TikTok or Instagram as referrer).
  4. Only then move the winning video into Spark Ads (TikTok) or a Traffic campaign (Meta).
- Boosted posts also generate engagement on the organic post itself, which can help organic reach. That is plausible but not sourced here.

### Gaps
- No official 2025–2026 TikTok page on Promote's minimum budget or its available goals in the EU was read.
- Whether TikTok Promote or Instagram Boost accept an App Store or Play URL as the "website" destination was not verified.
- No data was found on boosted-post cost per install for apps.

---

## 6. Seasonality: "Q5" (26 December to mid-January) and January for habit, self-improvement and journaling apps

### Takeaway
CPMs fall sharply from December into January on TikTok (Gupta: −41% Dec 2024 → Jan 2025), Snapchat (about −32%) and YouTube (about −65%). They fall less on Meta (−24%), and Meta's January is still pricier than its own October. Health & Fitness downloads and revenue peak every January. There is strong evidence for fitness and calorie tracking and only indirect evidence for habit and journaling apps.

### Cited Findings
- Gupta Media monthly CPM, December 2024 → January 2025:
  - Meta $10.83 → $8.27 (≈ −24%)
  - TikTok $4.90 → $2.87 (≈ −41%)
  - Snapchat $8.85 → $6.01 (≈ −32%)
  - YouTube $5.70 → $1.98 (≈ −65%)
  - Source: [Gupta Media](https://guptamedia.com/social-media-ads-cost)
- Year-on-year, Meta's January 2025 CPM ($8.27) was well above January 2024 ($6.05) and above October 2025 ($6.95). December 2025 was Meta $10.02 and TikTok $2.84. — [Gupta Media](https://guptamedia.com/social-media-ads-cost)
- Gupta Media (2023-10-24):
  - Its 2022 analysis put Meta's Q5 at 18 December – 31 January, with the second-to-last week of the year about 20% cheaper than the rest of the Q4 rush.
  - TikTok's Q5 incentives ran 26 December – 8 January.
  - "CPMs dip from December 18 through the first week of January."
  - Conclusion: Q5 value "depends" on your conversion rates.
  - Source: [Gupta Media, Q5: fact or fiction? (2023-10-24, possibly outdated)](https://guptamedia.substack.com/p/q5-fact-or-fiction)
- TikTok's own Q5 material: internal October 2025 – January 2026 data shows prices falling after November and staying lower into January, but the charts have no axis values. TikTok's Q5 window starts 1 December; Meta's 2025 guidance framed Q5 as late December to mid-January. — [PPC Land, TikTok says its CPMs drop after November](https://ppc.land/tiktok-says-its-cpms-drop-after-november-across-a-two-month-q5-window/); [TikTok, Q5 marketing](https://ads.tiktok.com/business/en/blog/q5-marketing)
- January 2025 TikTok CPMs may have been depressed by the US ban uncertainty, which is a confounder. — [Adweek, TikTok CPMs dropped during US ban extension](https://www.adweek.com/media/tiktok-cpms-dropped-ban/); [Search Engine Land](https://searchengineland.com/tiktok-meta-advertisers-q12025-454041)
- Sensor Tower (2025): January 2025 Health & Fitness downloads were the highest since January 2022, and in-app purchase revenue hit an all-time January high of $385M. — [Sensor Tower, State of mobile health and fitness 2025](https://sensortower.com/blog/state-of-mobile-health-and-fitness-in-2025)
- Adjust via Statista: on 1 January 2024, calorie tracker installs ran 159% above December's daily average and fitness tracker installs 71% above. — [Statista, Health app install change New Year](https://statista.com/statistics/1441103/health-app-install-change-new-year)
- Apptopia (2019, outdated): January cohorts of popular Health & Fitness apps had 30-day retention of 3.4–15.8%. — [Apptopia (2019-02-12)](https://apptopia.com/en/insights/we-know-you-didnt-keep-your-new-years-resolutions/)

### Inferences
- **Timing:** the cheapest test window is about 26 December – 10 January, when TikTok, Snapchat and YouTube CPMs are at their lowest and resolution intent is highest. Meta is cheaper than December but not cheaper than autumn.
- **January cohorts:** these may churn faster (Apptopia's retention data). A 7-day trial started on 1 January resolves around 8 January, so January trial-to-paid should be read separately from the rest of the year.
- **Calendar fit:** for a mood/habit tracker, 1 January is also the natural "start a new year grid" moment, so creative and custom product pages built on "start your 2027 year" fit the seasonal demand. This is an inference; no category-specific data was found.

### Gaps
- No 2025–2026 data specific to habit-tracker, mood-tracker or journaling apps (downloads or App Store search popularity in January versus other months).
- No Apple Ads CPT seasonality data for January.
- No Q5 2025/26 (December 2025 → January 2026) monthly CPM figures beyond Gupta's December 2025 row. January 2026 was not in the data read.

---

## 7. Administrative points for an EU (France-based) advertiser: VAT, DSA, Meta's EU ad model, DST surcharges, TikTok and US targeting

### Takeaway
With a valid EU VAT number, Meta, Google and TikTok (Irish entities) invoice without VAT under the reverse charge. Without one, local VAT is added. On top come jurisdiction surcharges based on **where the audience is**:
- Meta "location fees" since 2026: France 3%, UK 2%, Austria and Turkey 5%.
- Google: France 2% in 2026, rising to 3% on 1 January 2027.

DSA ad repositories show self-declared beneficiary and payer fields. Since January 2026, Meta offers EU users a less-personalised-ads choice, which can weaken targeting on EU audiences. TikTok advertising stayed with TikTok's global business after the US joint venture closed. No source says EU accounts can no longer target the US.

### Cited Findings
- **TikTok VAT:** if an EU advertiser does not provide its VAT number "you will incur local VAT taxation". With a valid VAT number "your business will not be subject to VAT charge on top of the cost of your ads purchase". TikTok assumes business use. — [TikTok Business Help, EU and UK VAT](https://ads.tiktok.com/help/article/eu-uk-vat?lang=en)
- **Google Ireland VAT:** "VAT is to be accounted for by the recipient… per Article 196 of Council Directive 2006/112/EC". — [Google Ad Manager Help, Google Ireland](https://support.google.com/admanager/answer/2731851)
- **Meta VAT (third-party, not Meta's own page):** Meta Ireland invoices VAT-registered businesses with zero VAT and the customer self-accounts through the reverse charge. If the VAT ID isn't entered or validated in VIES, VAT may be charged. — [Lilach Bullock, Does Facebook charge VAT on ad spend](https://www.lilachbullock.com/does-facebook-charge-vat-on-ad-spend/)
- **Meta location fees (announced 10 March 2026):**
  - Rates: Austria 5%, France 3%, Italy 3%, Spain 3%, Türkiye 5%, UK 2%.
  - Applied "when your ad is delivered to an audience in a jurisdiction with location-specific fees", i.e. based on audience location, even for advertisers not based there.
  - Reuters, via The Star, gives a 1 July start. A LinkedIn post mentions 1 October (weaker source; unresolved).
  - Sources: [Social Media Today (2026-03-10)](https://www.socialmediatoday.com/news/meta-hikes-ad-prices-in-6-countries/814391/); [The Star / Reuters (2026-03-11)](https://www.thestar.com.my/tech/tech-news/2026/03/11/meta-to-charge-advertisers-a-fee-to-offset-europe039s-digital-taxes)
- **Google France surcharge:** 2% "Regulatory Operating Cost" for ads served in France, rising to **3% from 1 January 2027**. This is stated on the Display & Video 360 help page; secondary sources say the same applies to Google Ads. — [Google DV360 Help, Country-specific fees](https://support.google.com/displayvideo/answer/13156165?hl=en); [Search Engine Journal](https://www.searchenginejournal.com/google-ads-surcharges-rise-to-3-in-france-and-italy-local-us-advertisers-can-be-billed-too/596938/); [Google Ads Help, Jurisdiction-specific surcharges](https://support.google.com/google-ads/answer/9750227)
- **France DST background:** the statutory rate was 3%. An amendment raising it to 6% was adopted in the Assemblée nationale's sitting on the 2026 budget bill. An October 2026 amendment on the 2027 bill states that the use of Article 49.3 on the budget led to dropping any rate increase. That is a parliamentarians' statement; the final text was not checked. — [Sénat, PLF 2026 amendment I-1373](https://www.senat.fr/enseance/2025-2026/138/Amdt_I-1373.html); [Assemblée nationale, PLF 2027 amendment CF1852](https://www.assemblee-nationale.fr/dyn/17/amendements/3210A/CION_FIN/CF1852)
- **Meta less-personalised ads (DMA):** on 2025-12-08 the European Commission said Meta committed to give EU users "a choice between fully personalised ads and a version using less personal data", presented in **January 2026**, and that it would collect evidence on uptake. Meta claims its less-personalised-ads model "use[s] almost 90% less data" and that SME direct-response ads are "no longer effective" with it (Meta's claim). — [European Commission DMA (2025-12-08)](https://digital-markets-act.ec.europa.eu/meta-commits-give-eu-users-choice-personalised-ads-under-digital-markets-act-2025-12-08_en); [TechRadar](https://www.techradar.com/pro/meta-promises-to-reduce-data-sharing-for-eu-users-by-2026-to-avoid-eu-gdpr-fines)
- **DSA ad transparency:**
  - Very large platforms must keep public, searchable ad repositories, including who paid when that differs from the promoted entity (Art. 39(2)).
  - A May 2026 policy brief says Meta, TikTok, Google and Snapchat all have payer and beneficiary fields, "self-declared" by advertisers.
  - The Commission accepted binding TikTok repository commitments on 2025-12-05, with updates within 24 h and full ad content including URLs.
  - Sources: [European Commission, TikTok DSA commitments (2025-12-05)](https://digital-strategy.ec.europa.eu/en/news/commission-accepts-tiktoks-commitments-advertising-transparency-under-digital-services-act); [ÖIAT policy brief (May 2026)](https://research.oiat.at/fileadmin/Research/Dokumente/PolicyBrief_AdWatch_AdLibraries_EN.pdf); [Make Influence, DSA ad transparency](https://www.makeinfluence.com/en/academy/eu-digital-services-act-ad-transparency-rules-and-influencer-marketing)
- **TikTok US joint venture:**
  - TikTok USDS Joint Venture LLC now controls US user data, the app and algorithm operations. Oracle, Silver Lake and MGX hold 15% each; ByteDance holds 19.9%.
  - TikTok's global business keeps advertising, marketing and e-commerce.
  - TikTok's ad network (formerly Pangle) became available for US-targeted campaigns as its 48th market.
  - Digiday noted it was unresolved whether US versus global placement would be a simple Ads Manager toggle.
  - Sources: [Wikipedia, TikTok USDS](https://en.wikipedia.org/wiki/TikTok_USDS); [Music Business Worldwide](https://www.musicbusinessworldwide.com/tiktok-brings-its-global-ad-network-to-the-us-and-unveils-agentic-ai-tools/); [Digiday](https://digiday.com/marketing/tiktoks-confirmed-u-s-deal-still-leaves-unanswered-questions/)

### Inferences
- **VAT:** for a French VAT-registered sole trader, ad spend should be invoiced without VAT and self-assessed (autoliquidation). Enter and validate the VAT number before the first charge. If the developer has no intra-EU VAT number (e.g. under the franchise en base), the platforms will add VAT. That is worth checking with an accountant; it is not researched here.
- **Location fees:** these are triggered by audience geography. US-only or Taiwan/Hong Kong campaigns avoid the Meta and Google France surcharges, while French audiences pay +3% on Meta and +2% (rising to 3% in 2027) on Google.
- **EU targeting:** Meta's less-personalised-ads option mainly affects EU *audiences*. Targeting English-speaking US, UK, CA or AU buyers from a French account is not affected by it, although UK audiences carry Meta's 2% fee.
- **DSA fields:** for a solo developer, the beneficiary and payer will both be the developer's business name. The ad will appear in the platforms' public ad libraries with that name.

### Gaps
- Meta's own billing or VAT help page for EU advertisers was not read.
- No source confirms whether, after the January 2026 US joint venture, an EU-registered TikTok ad account can still target US audiences without restriction. Secondary blogs say "continues to operate as before", but this is unverified.
- The exact current start date of Meta's location fees (1 July versus 1 October 2026) is unresolved.
- Whether the DSA imposes a direct obligation on the advertiser (as opposed to the platform) to fill payer and beneficiary correctly was not established.
- No 2026 EU targeting changes beyond Meta's less-personalised-ads model were researched, for example Google or TikTok minor-targeting rules or political-ad bans under TTPA (not relevant to app ads).
