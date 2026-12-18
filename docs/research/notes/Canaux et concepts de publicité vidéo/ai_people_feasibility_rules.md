# AI-generated people and AI-generated video in app advertising (late 2026): feasibility, reception, platform rules and law (US, EU, France, UK)

Research date: 13 December 2026. Every claim carries a date where the source gives one.

**Tags used throughout:**

| Tag | Meaning |
|---|---|
| [LAW] | Binding legal text or regulator decision |
| [REG-GUIDANCE] | Regulator guidance or FAQ; not binding but signals enforcement |
| [SELF-REG] | Industry self-regulation (ARPP, ASA/CAP, ISBA) |
| [PLATFORM] | Platform rule |
| [VENDOR] | Claim by a party selling the product |
| [SECONDARY] | Seen only through a law-firm, blog or press summary, not the primary page |
| [SINGLE] | Single-source claim |
| [OPINION] | Commentator's view |

Not legal advice: this reports what texts and regulators say and flags where interpretation is uncertain.

Notes on method:
- Sections 1–3, 10 (music, vendor terms) and 11 merge findings from two parallel research passes run the same day.
- Spot-checks were done directly on the most surprising claims: Sora shutdown, Veo 3.1 Preview shutdown, the YouGov UK survey and the Synthesia acceptable use policy (AUP).

---

## 1. Feasibility in late 2026: what current video models and AI-UGC/avatar services can reliably do for a 15–30 s vertical app ad

### Takeaway
A solo developer can now produce a realistic lip-synced talking "creator" for a few dollars per render, in many languages. Three things remain weak or unverified:
- showing the *real* app screen inside a generated phone (it still needs compositing of a screen recording onto a blank phone);
- Mandarin/French lip-sync quality;
- the true cost per *usable* video once re-rolls are counted.

The model landscape changed sharply in 2026: OpenAI shut down Sora, and Veo 3.1 Preview left the Gemini API. The long-clip leaders (about 30 s with audio) are now ByteDance Seedance 2.5, Kling 4.0 and Alibaba Wan 3.0.

### Cited findings

**Market changes in 2026 (verified on primary pages 13 Dec 2026)**
- **OpenAI Sora is discontinued.**
  - OpenAI announced on 24 Mar 2026 that it would "discontinue Sora in the consumer app and API" — [NPR, 25 Mar 2026](https://npr.org/2026/03/25/g-s1-115055/openai-pulls-the-plug-on-sora-the-viral-ai-video-app-that-sparked-deepfake-concerns).
  - OpenAI's deprecations page lists the Videos API and `sora-2` / `sora-2-pro`: notice "Mar 24, 2026", shutdown "Sep 24, 2026", replacement "No one-to-one replacement" — [OpenAI deprecations](https://developers.openai.com/api/docs/deprecations).
  - The Sora "cameo" consistent-character feature disappears with it.
- **Google Veo 3.1 Preview has been shut down in the Gemini API.**
  - Google's docs: "The Veo 3.1 Preview in the Gemini API has been shut down" (22 Oct 2026).
  - Recommended replacement: **Gemini Omni Flash** (`gemini-omni-1.2-flash`), "3 to 15 second videos with native audio" with multi-turn refinement.
  - GA Veo models remain on Google's enterprise platform — [Google AI Studio docs](https://aistudio.google.com/docs/video).
- **Gemini app** [VENDOR]:
  - runs "Gemini Omni 1.1 Flash" (replacing Veo 3.1), producing 10 s videos with native audio;
  - requires a paid Google AI subscription and age 18+; features "vary by subscription and region";
  - every video carries SynthID — [Gemini video generation page](https://gemini.google/overview/video-generation/).
  - Flow reportedly retired Veo 3.1 Fast/Quality on 5 Dec 2026 [SECONDARY] — [WaveSpeed, updated Nov 2026](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/).

**Text/image-to-video models (state late 2026)**
- **Kling 4.0** (Kuaishou), released to all users 15 Oct 2026 [SECONDARY]:
  - 3–30 s clips with stereo audio;
  - up to 15 reference assets (≤10 images, ≤5 videos, ≤7 "elements") and up to 10 keyframes;
  - "Creative Recreation" swaps products or characters in existing footage;
  - lip-sync in "more than ten languages" (DE/EN/JA/KO/ES named; Mandarin and French not named in the launch report);
  - 4K HDR and API described as "coming soon" on 19 Oct;
  - independent view: Kling 4.0 "holds its own but doesn't pull ahead" of Wan 3.0 / Seedance 2.5 and is weaker on "natural-sounding dialogue";
  - [The Decoder, 19 Oct 2026](https://the-decoder.com/kling-ai-drops-version-4-0-with-stereo-audio-multilingual-lip-sync-and-a-lighter-flash-variant/).
  - Hosted API prices by mid-Nov: $0.157/s at 720p, $0.235/s at 1080p [SECONDARY] — [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/).
  - A third-party guide warns "lip sync quality varies by language" — [fal.ai](https://fal.ai/learn/tools/what-is-kling-4-0).
- **ByteDance Seedance 2.5**:
  - announced 23 Jun 2026: native 4K, 10-bit, 30 s clips, up to 50 multimodal reference inputs, native audio; "No timeline has been offered" for the US at that date — [TNW, 23 Jun 2026](https://thenextweb.com/news/bytedance-seedance-2-5-ai-video-4k-30-seconds);
  - launched 31 Jul 2026 in Dreamina/CapCut for subscribers 16+ in "Europe, Asia, the Middle East and South America" — [CapCut newsroom](https://www.capcut.com/newsroom/giving-creators-more-control-with-dreamina-seedance-2-5-and-dola-seedream-5-0-pro);
  - 4–30 s; $0.36/s at 720p, $0.90/s at 1080p; 2.5 Flash $0.24/s at 720p [SECONDARY] — [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/);
  - Seedance 2.0 shipped with face-blocking filters and C2PA watermarks (TNW); whether 2.5 keeps them is unconfirmed.
- **Alibaba Wan 3.0** (Aug 2026): 2–30 s, 1080p, optional audio; API only, no open weights (Wan 2.2 is the last Apache-2.0 open release); about $0.10/s at 720p [SECONDARY] — [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/).
- **MiniMax Hailuo H3**: 4–15 s, 2K, stereo audio, open 33B weights, but the licence requires a separate application for the USA, EU, UK and South Korea; $0.10–0.14/s [SECONDARY] — [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/).
- **Runway** [VENDOR] — [Runway pricing](https://runway.com/pricing):
  - Standard $15/mo (625 credits), Pro $35 (2,250), Max $95 (9,500);
  - "Gen-4.5 uses 12 credits per second"; Aleph 2.0 uses 28 credits/s; Kling 4.0 is hosted at about 23.6 credits/s;
  - "No watermarks" from Standard up.
- **Luma Ray and Pika**: not researched; current versions and prices unknown (see Gaps).

**Avatar / AI-UGC services** (all [VENDOR] pricing pages, seen 13 Dec 2026)

| Service | Free tier | Entry paid tier | Higher tiers | Main features |
|---|---|---|---|---|
| [HeyGen](https://www.heygen.com/pricing) | "3 videos a month, watermarked", ≤1 min | Creator $29/mo ($24 annual), 600 credits, 1080p | Pro $49 (4K); Business $149 | "175+ languages and dialects"; custom video avatar; engines "Avatar 6 Turbo / Avatar 6 Pro / Avatar Lipsync"; "Product Placement" listed |
| Arcads | 3-day trial, 1,000 credits (card required) | Prices only after sign-up; Starter reportedly $110/mo for 8,000 credits [SECONDARY] ([Enrich Labs, Nov 2026](https://www.enrichlabs.ai/blog/ai-ugc)) | — | "Arcads 1.0 talking-actor video of up to two minutes costs 800 credits"; actors speak 74 languages; dubbing in 176; formats include product-in-hand, unboxing POV and "App demo"; integrates Seedance 2.5, Veo 3.1, Kling 3.0 ([Arcads blog, 21 Oct 2026](https://www.arcads.ai/blog/ai-ugc-video-generator)) |
| [Creatify](https://creatify.ai/pricing) | 10 credits, watermarked | Standard $15/mo ($10 annual), 55 credits, videos up to 2 min | Pro $55 ($33 annual), 280 credits, 3 custom avatars | "Playable ads" for app installs; API from $99/mo |
| [MakeUGC](https://www.makeugc.ai/pricing) | $1 trial that auto-converts | Starter $59/mo, 1,500 credits, 300+ actors, export 480p/720p only | Growth $79 (up to 4K); Pro $149 (1,000+ actors) | "Product in Hand" and custom avatars on all plans; 50+ languages |
| Captions / Mirage | — | AI actors from the Max plan, $24.99/mo for 500 credits [SECONDARY] | — | Ad Studio "powered by Mirage" ([Captions help](https://help.captions.ai/docs/project/ad-studio)) |
| Synthesia | 9 avatars, watermark | Starter $19/mo ($14 annual) [SECONDARY] | — | **Stock avatars are barred from paid social ads without written consent** (see §10) |

- **TikTok Symphony avatars** [VENDOR]:
  - stock avatars are "based on paid actors licensed for commercial use"; custom avatars represent a specific person or brand;
  - later additions: Voiceover Avatars (30+ languages) and Product Avatars;
  - Symphony Creative Studio output is automatically labelled "AI-generated" and watermarked;
  - [TikTok newsroom, 17 Jun 2024](https://newsroom.tiktok.com/en-us/announcing-symphony-avatars); [TikTok newsroom, 16 Jun 2025 update](https://newsroom.tiktok.com/tiktok-symphony-updates); [TechCrunch, 17 Jun 2024](https://techcrunch.com/2024/06/17/tiktok-ads-and-branded-content-will-now-include-ai-avatars-of-creators-and-stock-actors).
  - No 2026-specific Symphony product update was confirmed.
- **Meta Advantage+ generative creative**:
  - "Video Generation 2.0" turns static images into multi-scene ads with music and text — [Search Engine Land](https://searchengineland.com/meta-generative-ai-tools-automated-video-branding-creative-ads-457221);
  - AI-generated music for ads — [Retail Dive](https://www.retaildive.com/news/meta-streamlines-ai-use-brands-new-business-agent-creative-tools/802255);
  - UGC-style videos with voiceovers and avatars announced for agencies, rollout timing unclear — [eMarketer](https://www.emarketer.com/content/meta-ramps-up-genai-powered-ad-creation-marketers-weigh-consumer-trust).

**Reliability for app ads specifically**
- **Real app screen in a generated phone.** The consensus method (vendor and industry guides) is to generate the actor or hands holding a blank, dark or solid-colour phone, then composite the real screen recording in an editor.
  - Sprites.ai: "Keep the center empty for a screen recording overlay"; use AI footage "only for short background or problem shots, never for the app itself" [VENDOR] — [Sprites.ai, Dec 2026](https://www.sprites.ai/how-to/make-ai-ugc-video-ads-for-mobile-app).
- **Generated UI is unreliable.** "Generated screens drift, invent buttons and promise features you do not have" — [Sprites.ai](https://www.sprites.ai/how-to/make-ai-ugc-video-ads-for-mobile-app). The same warning appears in [Versely](https://www.versely.studio/blog/ugc-for-apps-2026) and [SmartUGC](https://smartugc.ai/for/mobile-apps) [VENDOR].
- **Built-in "screen replacement" claims are unverified.**
  - One vendor claims it can drop real app footage into the actor's phone [VENDOR, unverified] — [videoai.me](https://videoai.me/blog/ai-ugc-playbook-for-mobile-apps-2026).
  - Arcads lists an "App demo" format with no detail.
  - None of these is independently shown to render legible, accurate UI.
- **Consistent character across many videos** is now a standard feature:
  - HeyGen custom avatar (1 on Free, 5 on Business);
  - Creatify (3 custom avatars on Pro);
  - MakeUGC (custom avatars on all plans);
  - Kling 4.0 reference "elements" (up to 7);
  - Seedance 2.5 (up to 50 references).
  - Sources: vendor pages above.
- **Lip-sync failure is costly.** In a practitioner case study, a 0.2-second lip-sync delay on one key word caused a 68% drop in CTR [SINGLE] — [RevenueCat blog, 6 May 2026](https://www.revenuecat.com/blog/growth/ad-generated-ads-ugc).

**Costs per finished 15–30 s video** (render cost only; re-rolls excluded)

| Option | Approximate cost per render | Basis |
|---|---|---|
| Creatify 15 s "Aurora" avatar | about $1.00–1.40 | About 5 credits per 15 s video (11 per month on Standard); researcher's calculation from [Creatify pricing](https://creatify.ai/pricing) |
| Arcads talking-actor video | about $11 | At the reported Starter price; the vendor says "about ten finished actor videos a month before variations" |
| MakeUGC 10 s Seedance 2.5 clip | about $3.90 (about $12 for 30 s) | About 100 credits per clip on monthly Starter |
| HeyGen 30 s clip, Avatar V | about $1.20 (uncertain) | Help centre gives Avatar IV at 16–31 credits/min and Avatar V at 48 credits/min, with an older conflicting figure — [HeyGen help](https://help.heygen.com/en/articles/15125761) |

Raw model rates for one render (researcher's multiplication of [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/) rates [SECONDARY]):

| Model | Rate | 15 s | 30 s |
|---|---|---|---|
| Seedance 2.5, 720p | $0.36/s | $5.40 | $10.80 |
| Seedance 2.5, 1080p | $0.90/s | $13.50 | $27 |
| Kling 4.0, 1080p | $0.235/s | $3.50 | $7 |
| Wan 3.0, 720p | $0.10/s | $1.50 | $3 |

- Runway Gen-4.5 on Standard works out to about $0.29/s, so about 52 s of video a month for $15.
- Affiliate and comparison reviews give wide, conflicting ranges: about $1–11 per video for Creatify and $7–12 for MakeUGC/Arcads — [Marketsplash](https://marketsplash.com/best-ai-ugc-ad-generators/); [aivideopicks](https://aivideopicks.com/posts/arcads-vs-creatify-vs-makeugc.html).
- Enrich Labs notes "Re-rolls also use credits" and calls 55 credits "small" for testing — [Enrich Labs](https://www.enrichlabs.ai/blog/ai-ugc).
- **Time per video** (practitioner case study [SINGLE]): five human creators took $2,500 and three weeks; five AI variants took $100 and two hours. A custom "digital twin" asset cost $20 against $500 for a human creator — [RevenueCat blog, 6 May 2026](https://www.revenuecat.com/blog/growth/ad-generated-ads-ugc).

### Inferences
- **Lowest-risk technical path.** An AI actor or hands with a blank phone, plus a composited real screen recording. Generated UI should never be shown as the app: it is also a misleading-claims risk (see §9).
- **Real cost per usable ad.** Expect several renders per keeper plus subscription minimums. A realistic floor is one $15–60/mo plan plus editing time. Whether "a few dollars per video" holds depends on the re-roll rate, which no source measures.
- **Market volatility is itself a risk.** Two flagship models disappeared within 2026, so a workflow should not depend on a single model's "character cameo" or API.

### Gaps
- No independent tests of French or Mandarin lip-sync quality for any tool. Kling's launch coverage does not name either language.
- No independent failure-rate data for hands tapping phones, screen glare, warped on-screen text or finger/screen sync.
- No independently evaluated "screen replacement" feature.
- No time-per-video figure for a non-specialist from a neutral source.
- No re-roll or acceptance-rate data.
- Luma Ray and Pika not researched.
- EU availability confirmed only for Dreamina Seedance 2.5. Not checked for Kling, HeyGen, Arcads, Creatify or MakeUGC; the Gemini app says only that it "varies by region".
- Kling 4.0 maximum resolution is conflicting (4K per WaveSpeed vs "4K HDR coming soon" per The Decoder).
- General availability of AI avatars inside Meta Ads Manager in 2026 is not confirmed.

---

## 2. Performance evidence: AI UGC / avatars vs human UGC vs plain product demos in paid social (2025–2026)

### Takeaway
No independent study compares AI-avatar *video* with human UGC on app installs (CPI, CPA, retention). The rigorous evidence covers *static display images* and CTR:
- AI images do as well as or better than human images **when they don't look like AI**;
- labelling an ad as AI-generated cut CTR by 31.5% in one academic study.

Agency and vendor tests suggest AI wins on cost and speed per variant (hook testing, localisation). Human UGC tends to win where trust drives the decision, and one practitioner reports AI avatars failing in France and Germany.

### Cited findings

**Academic studies**
- **Taboola / academic "AI in disguise"** (working paper 14 Jan 2025; Exner and Hartmann, TUM; Netzer, Columbia; Zhang, Harvard) — [working paper PDF](https://www.columbia.edu/~on2110/Papers/AI_in_disguise.pdf):
  - Data: 305,121 ads, 7,000+ advertisers, 16.4 bn impressions, 116 m clicks (average CTR 0.71%), on one native/display platform.
  - Raw CTR: AI images 0.76% vs human-made 0.65%.
  - In 1,186 matched quasi-experiments there was "the lack of an average treatment effect".
  - Raters judged 58.92% of AI images as "not sure / likely / definitely human-made". CTR by perception:

    | Group | CTR |
    |---|---|
    | AI images that pass as human | 0.79% |
    | Human-made images that don't look like AI | 0.67% |
    | AI images that look like AI | 0.62% |
    | Human-made images that look like AI | 0.55% |

  - Intense colour saturation was the main "AI tell".
  - Peer-reviewed version: *Marketing Science*, doi 10.1287/mksc.2025.0547 (page not accessible) — [INFORMS](https://pubsonline.informs.org/doi/10.1287/mksc.2025.0547).
  - Taboola's 28 Jan 2026 release [VENDOR] repeats 0.76% vs 0.65% — [Taboola](https://www.taboola.com/press-releases/genai-ads-study-2026/).
  - Caveat: static images, not short video, avatars or app installs.
- **NYU Stern / Emory** (Ghose, Lee, Todri, Adamopoulos; SSRN, Nov 2025):
  - fully AI-made ads raised CTR by up to 19% vs ads by human experts;
  - human ads edited by AI showed "no significant improvement";
  - telling viewers an ad was AI-generated cut CTR by **31.5%**;
  - [NYU Stern, 6 Nov 2025](https://www.stern.nyu.edu/experience-stern/faculty-research/ai-advertising-paradox); [The Decoder, 20 Dec 2025](https://the-decoder.com/telling-consumers-an-ad-is-ai-generated-cuts-clicks-by-31-percent-study-finds/).
  - Platform and sample size unconfirmed; the field test was reportedly on Google Display Network [SECONDARY].

**Platform figures** (all [VENDOR])
- **Meta**: campaigns using its generative AI features got +11% CTR and +7.6% conversion rate vs non-AI ads; no method published — [Social Media Today](https://www.socialmediatoday.com/news/meta-shares-tips-on-best-performing-ad-approaches-ai/749897/); [Inc.](https://www.inc.com/ben-sherry/meta-just-announced-2-new-ai-video-features-for-advertisers/90985843).
  - Independent check, one advertiser: Jon Loomer found cost per conversion "nearly identical" with Meta AI image backgrounds — [Jon Loomer](https://www.jonloomer.com/qvt/ai-generated-ad-images/).
- **TikTok Symphony case studies** (TikTok disclaims they predict results) — [TikTok Symphony blog](https://ads.tiktok.com/business/en/blog/tiktok-symphony-ai-creative-suite):
  - Meoky: 1.8x purchases and +13% ROAS;
  - VOGGSMEDIA: Spanish dubbing doubled conversions and cut CPA by 50%;
  - one campaign: 24% lower cost per lead than branded assets.
  - No figure on the effect of the automatic AI label.

**Mobile-app data**
- **AppsFlyer Creative Optimization 2025** (29 Apr 2025) [VENDOR] — [AppsFlyer](https://www.appsflyer.com/company/newsroom/pr/ai-emotion-creative-trends/):
  - 1.1 m video creatives, 1,300 apps, $2.4 bn spend; does **not** split AI-made from human-made creative;
  - human UGC formats won on retention: social apps' UGC tutorials +45% IPM and +17% day-7 retention; finance tutorials +37% retention; GenAI apps' UGC testimonials +36% retention.
- **AppsFlyer State of Gaming 2026** (14 Jan 2026) [VENDOR]: AI is "flooding" channels; creative output rose 25–30% and impressions 20% in 2025, which raises the cost of standing out — [AppsFlyer](https://www.appsflyer.com/company/newsroom/pr/gaming-marketing/).
- **Liftoff Mobile Ad Creative Index 2025** [VENDOR]: "UGC is a key differentiator for top apps"; no AI-vs-human split — [Newswire](https://www.newswire.ca/news-releases/liftoff-s-2025-mobile-ad-creative-index-reveals-ugc-is-a-key-differentiator-for-top-apps-837345804.html).

**Practitioner and agency tests**
- **RevenueCat blog, subscription-app case** (6 May 2026) [SINGLE; no significance tests] — [RevenueCat](https://www.revenuecat.com/blog/growth/ad-generated-ads-ugc):
  - generic AI avatars "failed almost immediately";
  - a custom digital twin of the presenter reached 87% of the human conversion rate;
  - avatar + ElevenLabs voice in Brazil: CPA $8 (31% below the human control), CTR 4.5%;
  - the same approach **failed in France and Germany** (no numbers given).
- **Admiral Media** (4 May 2026) [VENDOR: agency selling AI creative] — [Admiral Media](https://admiral.media/ai-characters-vs-ugc-performance-ads/):
  - AI "matched or beat UGC" on conversion rate in 9 of 13 paired Meta/TikTok tests; CPA 17–29% lower in the top 3;
  - conversion rates: fitness app 2.0% UGC vs 2.4% AI; neobank 1.7% vs 1.4%;
  - AI lost "in every test" in high-trust finance;
  - 10 AI variants in 48 h vs 2–3 weeks for UGC.
- **Blog-reported A/B figures** [VENDOR/agency blogs, unverified methods]:
  - human UGC 2.4% CTR vs AI 1.9%, but AI ROAS 2.8x vs 2.3x thanks to cheaper variants;
  - TikTok CTR 1.8% human vs 1.5% AI;
  - [inBeat](https://inbeat.agency/blog/ai-ugc-ads-vs-real-ugc); [Buttercut](https://www.buttercut.ai/blog/ai-ugc-vs-human-ugc-meta).

### Inferences
- **Where AI wins:**
  - cost and speed per variant ($20–100 vs $500–2,500 per human creator video, per the cases above);
  - hook testing in volume;
  - localisation into tolerant markets;
  - visuals that do not read as AI.
- **Where AI loses:**
  - visible "AI tells" (lip-sync, saturation);
  - mandatory AI labels (−31.5% CTR in one study);
  - high-trust categories;
  - possibly French and German audiences;
  - a feed saturated with AI volume.
- **What a mood/wellbeing app likely needs.** Trust and authenticity matter, so the evidence leans toward AI for *volume testing of hooks and b-roll*, and real people, or the app's own screen, for the trust-carrying message. This is inference, not a measured result for this category.

### Gaps
- No independent, peer-reviewed comparison of AI-avatar video vs human UGC on CPI, CPA or retention for apps.
- No hook-rate or thumb-stop data from any source.
- Sensor Tower and Moloco: nothing found.
- The final *Marketing Science* numbers could not be checked.
- Meta's +11% / +7.6% has no published method.

---

## 3. Audience reception: trust in AI-generated ads and synthetic people, reactions to detection, age and country, backlash cases, detection rates

### Takeaway
Consumers are markedly more negative than advertisers think. Most people say AI actors make them trust a brand less, and almost all want disclosure.
- Young adults are *more* negative, not less: UK 18–34s 83% vs over-55s 74%; Gen Z more negative than Millennials in the US.
- Health claims are the least accepted use of AI actors (6% in the UK), which matters for a wellbeing app.
- Yet people detect AI video only modestly above chance (about 52–75% depending on study and clip length), and AI images often pass as human.

### Cited findings

**Surveys**
- **YouGov UK** (published 15 Jul 2026; 2,012 adults; fieldwork 6–7 Jul 2026; verified on the page) — [YouGov](https://yougov.com/en-gb/articles/55180-half-of-britons-have-seen-ai-generated-actors-in-ads-and-they-dont-like-them):
  - 69% have seen online ads with AI actors (49% "very or fairly often");
  - of those, 76% dislike them and 68% find them less convincing than human actors;
  - 78% would trust a brand less (83% of 18–34s, 74% of over-55s);
  - 94% say companies should disclose AI actors (2% say they should not).
  - Share saying AI actors are acceptable, by use:

    | Use | Acceptable |
    |---|---|
    | Humour | 45% |
    | Background characters | 44% |
    | Entertainment or storytelling | 38% |
    | Explaining services | 30% |
    | Product demonstrations | 23% |
    | Financial claims | 7% |
    | Health claims | 6% |

- **IAB + Sonata, "The AI Ad Gap Widens"** (around Jan 2026; 505 US consumers aged 16–43, 104 executives) — [IAB](https://www.iab.com/insights/the-ai-ad-gap-widens/); [Tubefilter, 15 Jan 2026](https://www.tubefilter.com/2026/01/15/iab-generative-ai-protocol-consumer-study):
  - 82% of ad executives think Gen Z/Millennials feel positive about AI ads; only 45% of those consumers do;
  - negative sentiment: Gen Z 39% vs Millennials 20%;
  - consumers vs executives: "manipulative" 20% vs 10%; "unethical" 16% vs 7%.
- **Other national surveys:**
  - YouGov Australia (May 2026): 45% would trust a brand less if its ads were mainly AI-made — [YouGov](https://yougov.com/articles/54818-45-of-australians-say-ai-generated-ads-would-make-them-trust-a-brand-less);
  - Bentley-Gallup (2026): 62% of Americans call fully AI-made ads unacceptable *even with disclosure* [SECONDARY] — [Gallup](https://news.gallup.com/poll/713222/americans-aren-sold-businesses-using-ai-advertising.aspx);
  - Gartner (via NewsNation): 65% say there are too many AI ads; 57% trust such brands less [SECONDARY] — [NewsNation](https://www.newsnationnow.com/business/ai-generated-ads-consumer-trust-survey/amp/).
- **NielsenIQ neuroscience** (12 Dec 2024; 2,000+ participants, about 150 on EEG) [VENDOR research arm] — [NIQ](https://nielseniq.com/global/en/news-center/2024/niq-research-uncovers-hidden-consumer-attitudes-toward-ai-generated-ads/):
  - viewers spotted most AI ads and rated them more "annoying", "boring" and "confusing";
  - weaker memory activation even for high-quality AI ads;
  - NIQ warns of a possible negative halo on the brand.
- **Getty VisualGPS** (Apr 2024; 7,500 adults per survey, 25 countries) [VENDOR: sells human imagery]: about 90% want to know if an image is AI-made — [Getty](https://newsroom.gettyimages.com/en/getty-images/nearly-90-of-consumers-want-transparency-on-ai-images-finds-getty-images-report).

**Backlash cases**
- **McDonald's Netherlands** (Dec 2025): a 45 s AI Christmas spot posted 6 Dec; comments disabled, then pulled around 9–10 Dec after being called "creepy" and "soulless"; McDonald's called it "an important learning" — [NBC News](https://www.nbcnews.com/world/europe/mcdonalds-ai-generated-christmas-advert-social-media-backlash-rcna248590); [SiliconANGLE, 10 Dec 2025](https://siliconangle.com/2025/12/10/not-ready-mcdonalds-ai-generated-ad-taken-public-backlash/).
- **Coca-Cola** AI holiday ads were criticised in 2024 and 2025 [SECONDARY] — [McGraw Hill blog, May 2026](https://www.mheducation.com/highered/blog/2026/05/ai-slop-backfires-in-ads).
- **Guess ad in Vogue** (Aug 2025): AI models; calls for a boycott — [TechCrunch, 3 Aug 2025](https://techcrunch.com/2025/08/03/the-uproar-over-vogues-ai-generated-ad-isnt-just-about-fashion).
- **J.Crew, Shein, Skechers** (2025): flawed AI visuals found by users — [eMarketer](https://www.emarketer.com/content/j-crew--shein--skechers-slammed-flawed-ai-ad-campaigns).
- **Duolingo "AI-first" memo** (Apr 2025): all posts removed from TikTok (16.8 m followers) and Instagram by 18 May 2025 after floods of negative comments; the CEO later conceded he had not given enough context — [Fast Company](https://www.fastcompany.com/91338068); [Fortune, 18 Aug 2025](https://fortune.com/2025/08/18/duolingo-ceo-admits-controversial-ai-memo-did-not-give-enough-context-insists-company-never-laid-off-full-time-employees/).
- **Valentino** (2026): visuals pulled after being called cheap and unsettling [SINGLE, SECONDARY] — [McGraw Hill blog](https://www.mheducation.com/highered/blog/2026/05/ai-slop-backfires-in-ads).
- **Stock-avatar actors** have publicly regretted seeing their AI likeness in ads they did not foresee — [PetaPixel, Apr 2025](https://petapixel.com/2025/04/23/actors-are-regretting-licensing-their-likeness-to-ai-companies).

**Detection rates**
- **Faces**: Miller et al., *Psychological Science* (2023, N=124). White AI faces were judged human *more often* than real faces (about 2 in 3 AI faces called human); the least accurate participants were the most confident; the effect held only for White faces — [APS](https://www.psychologicalscience.org/journals/psychological-science/09567976231207095/).
- **Video**:
  - Berkeley/Farid lab (CVPR workshop 2026; 480 clips from Veo 3.1, Sora 2 and Seedance Pro 1): detection of AI clips rose with clip length from 58% to 75%; accuracy on real clips stayed around 60%; Sora was least detectable [SECONDARY summary] — [PDF](https://farid.berkeley.edu/downloads/publications/cvprw26a.pdf);
  - "Synthetic Realities" preprint (Veo 3, LTX, Wan): 60% overall accuracy, text-to-video clips spotted only 43% of the time — [arXiv 2611.01990](https://arxiv.org/pdf/2611.01990);
  - Maastricht student study: 52.4% accuracy (n=109) — [PDF](https://excellence-edlab.maastrichtuniversity.nl/sites/excellenceedlab/files/2026-05/2025-2026%2C%20Media-Steffen%20Kuenn.pdf);
  - Runway "Turing Reel" [VENDOR]: 57.1% accuracy — [Runway](https://runwayml.com/research/theturingreel).
- **Ads**: 58.92% of AI ad images were not identified as AI (Taboola study, §2).

### Inferences
- **Disclosure is required, yet the label itself carries a penalty.** Legally and on platforms a realistic AI person must be disclosed (§4–8); audiences say they want disclosure, yet in one study the label cut CTR by 31.5%. Undisclosed use that is later discovered (comments, "AI slop" call-outs) is the worst case for a small brand whose pitch is cosiness and authenticity.
- **The most negative group is the most likely target.** Young adults are the likely core audience of a cosy tracker app and are the most negative about AI actors (UK 18–34: 83% trust less).
- **What audiences accept.** Humour, background roles and stylised or entertainment uses (45%, 44%, 38% acceptable) fare far better than product demonstrations (23%) or health claims (6%). That points toward stylised or mascot-led creative rather than realistic fake users.

### Gaps
- No country data found for France, Taiwan or Hong Kong on AI ads or AI actors. The only European performance signal is the RevenueCat case's France/Germany failure.
- Kantar, Pew, Edelman: not checked.
- No study of backlash specifically for avatars in app-install ads.

---

## 4. Platform rules in force (TikTok, Meta/Instagram, YouTube, Pinterest)

### Takeaway
All four platforms require or apply labels for *realistic* AI content.
- **TikTok** is the strictest for ads: a mandatory "This ad contains AI-generated content" toggle for non-Spark ads; Spark ads fall under the organic rule; undisclosed AI ads "will be rejected or restricted".
- **Meta**: for ordinary (non-political) ads it relies mainly on its own labels and on automated detection of third-party AI via C2PA/IPTC. Self-disclosure is mandatory only for political and social-issue ads, plus some regional cases. For organic posts, users must disclose photorealistic synthetic video or realistic audio.
- **YouTube and Pinterest**: label realistic synthetic content, with penalties for repeated non-disclosure (YouTube).
- **C2PA metadata** from generators triggers automatic labels on TikTok, Meta, YouTube and Pinterest, so "not labelling" is increasingly not an option.

### Cited findings

**TikTok**
- **Ads policy** "Misleading and false content" (last updated Nov 2026) [PLATFORM] — [TikTok Ads policy](https://ads.tiktok.com/help/article/tiktok-ads-policy-misleading-and-false-content):
  - "Significantly edited media and AIGC content is allowed if the following requirements are met". Disclosure is by applying the AIGC label "or by adding a clear disclaimer, caption, watermark, or sticker of your own".
  - It covers "Content that contains images, video, or audio that are completely AI-generated", and real footage altered "substantially with AI". Examples: "Showing the primary subject doing something they didn't actually do", and "Making the primary subject say something they didn't actually say, using AI voice-cloning".
  - "If you are uncertain whether your content falls under these categories, it's best to use caution and label it accordingly."
  - "If we identify AI-generated content that has not been disclosed, your ad will be rejected or restricted."
  - Likeness: no content that misuses "the likeness … of a public figure without their permission, particularly in misleading contexts"; "When we become aware of likeness of private figures used without permission, we will remove such content as well."
  - Lists a public figure "making a false endorsement, or being endorsed".
- **Ads Manager AI toggle** ("Last updated: September 2025") [PLATFORM] — [TikTok Ads help](https://ads.tiktok.com/resources/help/article/add-disclaimers-to-ads?lang=en):
  - Required when the ad "Is a TikTok ad", "Is not a Spark ad", and its content "is either completely AI-generated or significantly modified by AI".
  - Advertisers check "This ad contains AI-generated content". It cannot be unselected after submission unless the media changes, and it resets on new or duplicated campaigns.
  - Spark ads "must follow the TikTok Community Guidelines policy for AI-generated content disclosure".
- **Community Guidelines** (released 25 Aug 2026, "Effective September 24, 2026") [PLATFORM] — [TikTok Community Guidelines, Integrity & Authenticity](https://www.tiktok.com/community-guidelines/en/integrity-authenticity):
  - "we require creators to label AI-generated or significantly edited content that shows realistic-looking scenes or people";
  - "Unlabeled content may be removed, restricted, or labeled by our team, depending on the harm it could cause";
  - "Even with labels, some edited or AI-generated content can still be harmful."
- **Automatic labelling** [PLATFORM]:
  - TikTok auto-labels AI content carrying C2PA Content Credentials since May 2024 — [TikTok newsroom](https://newsroom.tiktok.com/advancing-ai-transparency-and-literacy);
  - in March 2026 it announced invisible watermarks on content uploaded with C2PA credentials — [TikTok newsroom, 10 Mar 2026](https://newsroom.tiktok.com/tiktok-ssa-shares-more-ways-to-spot-shape-and-understand-ai-generated-content?lang=en-ZA);
  - it joined the C2PA Steering Committee in September 2026 — [TikTok newsroom, 15 Sep 2026](https://newsroom.tiktok.com/helping-people-spot-and-understand-ai-generated-content-on-tiktok-ca?lang=en-CA).
- **Symphony avatars**: Symphony Creative Studio output is automatically labelled "AI-generated" [PLATFORM] — [TikTok newsroom 2025](https://newsroom.tiktok.com/tiktok-symphony-updates).
- **Third-party claims (unconfirmed):**
  - a blog says TikTok updated its ads policy on 21 Jul 2026 to require labels on all AI ad content and banned political AI content in ads [SECONDARY, not found on TikTok's pages] — [Common Thread Collective](https://commonthreadco.com/blogs/coachs-corner/tiktok-ai-ad-disclosure-rules-ecommerce-2026);
  - Hootsuite says generic text-to-speech voiceovers and AI-written scripts do not need a label [SECONDARY] — [Hootsuite](https://blog.hootsuite.com/ai-disclosure-policy-for-tiktok/).

**Meta (Facebook / Instagram)**
- **Ads made with Meta's own generative tools** [PLATFORM] — [Meta newsroom, 3 Feb 2025, updated 1 Jun 2026](https://about.fb.com/news/2025/02/gen-ai-transparency-metas-ads-products/):
  - Meta shows "AI info" labels in "About this ad" on ads "created or significantly edited with our generative AI creative tools";
  - "When these tools result in the inclusion of an AI-generated photorealistic human", the label appears "next to the Sponsored label (not behind the three-dot menu)".
- **Ads made with third-party AI tools** [PLATFORM]:
  - the 1 Jun 2026 update adds "automatically detecting ads created or edited using third-party AI tools through industry-standard signals";
  - "This experience may vary in certain regions due to legal requirements." Same source.
- **No general self-disclosure toggle** [SECONDARY]:
  - for ordinary ads, a guide reading Meta's Business Help Center (updated 3 Dec 2026) found no general self-disclosure toggle;
  - advertisers "will have the opportunity to self-disclose" in "some cases" for the European Region, California, New York, India and Taiwan;
  - for Taiwan, Meta "may also automatically apply an AI info label" to AI photorealistic humans — [adtestbench](https://adtestbench.com/guides/meta-ai-disclosure/), citing [Meta Business Help Center](https://www.facebook.com/business/help/1010479435004531?locale=en_US).
  - The Meta page itself did not load in this session.
- **Political and social-issue ads** [PLATFORM] — [Meta SIEP policy](https://transparency.meta.com/policies/ad-standards/SIEP-advertising/SIEP/):
  - mandatory disclosure when media is "digitally created or altered, including through the use of third-party AI tools";
  - "beginning June 1, 2026" Meta also uses automated detection for these ads.
- **Organic posts** [PLATFORM] — [Meta newsroom, 6 Feb 2024 / updated 1 Apr 2025](https://about.fb.com/news/2024/02/labeling-ai-generated-images-on-facebook-instagram-and-threads/):
  - users are required to disclose "a photorealistic video or realistic-sounding audio that was digitally created or altered", and "we may apply penalties if they fail to do so";
  - detection uses C2PA/IPTC metadata and invisible watermarks.

**YouTube** [PLATFORM] — [YouTube Help, altered or synthetic content](https://support.google.com/youtube/answer/14328491?hl=en)
- **Must disclose** realistic AI content, including when it "Makes a real person appear to say or do something they didn't do", or "Generates a realistic scene that didn't actually occur".
- **No disclosure needed** for clearly unrealistic or animated content, beauty filters, or production assistance such as AI scripts.
- **Labels applied by YouTube**: for content from its own AI tools, content with C2PA metadata, or content its systems detect.
- **Penalties**: creators who consistently don't disclose "may be subject to manual application of a label, or penalties".
- The page does not address Google Ads.

**Pinterest** [PLATFORM] — [Pinterest Help, Gen AI labels](https://help.pinterest.com/en/article/gen-ai-labels); [Pinterest newsroom, Apr 2025](https://newsroom.pinterest.com/news/introducing-gen-ai-labels)
- Labels are based on metadata and on content-owner declarations, including that a Pin "contains an AI-generated person".
- For ads, the label is shown via the ellipsis menu.
- An appeals process exists. No 2026 ads-policy change found.

### Inferences
- **The platform-side status of a realistic AI "creator" ad:**
  - on TikTok, ad toggle or own label mandatory; on Spark ads the organic AIGC label is mandatory;
  - on Meta, likely auto-labelled if the file carries C2PA;
  - on YouTube, disclosure required;
  - stripping metadata to avoid labels would breach TikTok's and YouTube's disclosure duties and the law in several jurisdictions (§5–8).
- **What is outside the label rules.** A non-photorealistic, clearly animated mascot falls outside the "realistic" triggers on TikTok and YouTube.
- **Avoid the toggle reset trap.** TikTok's toggle reset on duplicated campaigns is an operational trap: labels must be re-checked at every campaign copy.

### Gaps
- Meta's Business Help Center page on AI info could not be read directly. The regional self-disclosure list (EU, California, New York, India, Taiwan) comes from a secondary reading.
- No official TikTok text found on what happens to *accounts* (as opposed to individual ads) after repeated non-disclosure.
- Meta Advertising Standards text on fake testimonials was not checked. TikTok's ads page does not explicitly mention fake testimonials beyond public-figure endorsements.

---

## 5. United States law: FTC reviews and testimonials rule, Endorsement Guides, state synthetic-performer laws

### Takeaway
There is no blanket US ban on AI avatars in ads, but three layers apply:
- **FTC Endorsement Guides**: ads that present "actual consumers" must use actual consumers or clearly disclose that they are not.
- **FTC Consumer Reviews and Testimonials Rule (16 CFR Part 465, effective 21 Oct 2024)**: bans testimonials that misrepresent that the testimonialist exists or used the product, with civil penalties for knowing violations. FTC staff say AI avatars are not banned as such, but are prohibited if the underlying testimonial is fake.
- **New York (from 9 Jun 2026) and California (from 1 Jan 2027)**: conspicuous disclosure of "synthetic performers" in ads.

### Cited findings
- **Rule adoption.** The FTC finalised the rule in Aug 2024 (Federal Register 22 Aug 2024; effective 21 Oct 2024). The press release explicitly targets reviews and testimonials "by someone who does not exist, such as AI-generated fake reviews" [LAW] — [FTC press release, Aug 2024](https://www.ftc.gov/news-events/news/press-releases/2024/08/federal-trade-commission-announces-final-rule-banning-fake-reviews-testimonials); [Federal Register](https://www.federalregister.gov/documents/2024/08/22/2024-18519/trade-regulation-rule-on-the-use-of-consumer-reviews-and-testimonials).
  - The rule has no AI-specific requirements, but applies to AI-generated reviews — [Mintz, 21 Aug 2024](https://www.mintz.com/insights-center/viewpoints/2191/2024-08-21-ftc-cracks-down-ai-generated-fake-reviews-ai-washington).
- **16 CFR 465.2** [LAW] — [LII, 16 CFR 465.2](https://www.law.cornell.edu/cfr/text/16/465.2):
  - (a) it is unfair or deceptive to write or create a consumer review, consumer testimonial or celebrity testimonial that materially misrepresents that the reviewer or testimonialist exists, that they used or had experience with the product, or what that experience was;
  - (b) disseminating such a testimonial is prohibited when the business knew or should have known.
- **FTC staff Q&A** (Nov 2024) [REG-GUIDANCE] — [FTC Q&A](https://www.ftc.gov/business-guidance/resources/consumer-reviews-testimonials-rule-questions-answers):
  - Q "How does Section 465.2 apply to marketing that uses AI stock avatars (like TikTok's Symphony Avatars)?" Staff answer:
    - "The rule has no blanket prohibition on the use of AI-generated avatars in marketing."
    - "Section 465.2 of the rule is drafted specifically so as to not prohibit companies from using virtual influencers."
    - "AI-generated 'stock avatars' would not be giving 'consumer reviews' as that term is defined in the rule."
    - "It's possible that a company's use of such an avatar might be considered a 'testimonial' under the rule. That would be prohibited under the rule only if the underlying testimonials were fake or false."
    - "The use of avatars could also be deceptive in violation of the FTC Act", citing Endorsement Guides 16 CFR 255.1(g) and 255.2(c).
    - "It would also violate the rule for someone to use a celebrity avatar without the celebrity's permission", if reasonable consumers would think the celebrity actually gave the testimonial.
  - On actors portraying testimonialists: "not covered by the rule unless the underlying testimonials were fake or false. But using actors to portray testimonialists could be deceptive in violation of the FTC Act."
  - On dramatisations: "If the television commercial is an obviously fictional dramatization, then the actors are not giving testimonials."
- **Endorsement Guides, 16 CFR 255.2(c)** [REG-GUIDANCE interpreting FTC Act §5] — [LII, 16 CFR 255.2](https://www.law.cornell.edu/cfr/text/16/255.2):
  - ads presenting endorsements by people represented, directly or by implication, as "actual consumers" must use actual consumers or clearly and conspicuously disclose that the people are not actual consumers;
  - Example 6 (hidden-camera ad): even unidentified patrons give the "net impression … that these are actual customers"; if actors were used, "this fact should be clearly and conspicuously disclosed".
- **"Clearly and conspicuously"** means "difficult to miss (i.e., easily noticeable) and easily understandable by ordinary consumers"; in interactive media "the disclosure should be unavoidable" — [LII, 16 CFR 255.0](https://www.law.cornell.edu/cfr/text/16/255.0).
  - The definition of endorsement covers messages reflecting "the opinions, beliefs, findings, or experiences of a party other than the sponsoring advertiser". The text does not mention virtual influencers explicitly; the Q&A above does.
- **Enforcement 2025–2026:**
  - the FTC moved from warning letters (late 2025) to complaints citing the rule in Apr–May 2026, e.g. FTC and Illinois AG v. Premium Home Service (11 May 2026; fabricated five-star reviews) [SECONDARY] — [Legal 500](https://www.legal500.com/intelligence/united-states/consumer-protection/five-stars-zero-tolerance-ftc-turns-up-enforcement-under-consumer-review-rule); [Lexology](https://www.lexology.com/library/detail.aspx?g=fed34164-a617-49a6-8ec2-cc33ed476e04);
  - GovAssist and Digital Forensics (Oct 2026) were brought under FTC Act §5 — [DLA Piper, Nov 2026](https://www.dlapiper.com/en/insights/publications/2026/11/ftcs-actions-against-fake-reviews);
  - TruHeight: final order 15 Jul 2026; $4 m judgment suspended to $750,000; included bot-run fake profiles posting "software-generated comments" [SECONDARY, SINGLE] — [Deynix](https://www.deynix.com/news/ftc-fake-review-rule-ai-testimonials);
  - no FTC case was found that turns specifically on AI-avatar ads.
- **Civil penalty per violation**: commonly cited as $53,088 in 2026 (inflation-adjusted) [SECONDARY; not verified on ftc.gov] — [Felukaa](https://felukaa.com/community/blog/ftc-fake-reviews-enforcement-2026).
- **New York, GBL § 396-b** (S.8420-A/A.8887-B; signed 11 Dec 2025; effective **9 Jun 2026**) [LAW] — [Cooley, 29 Jan 2026](https://www.cooley.com/news/insight/2026/2026-01-29-new-york-enacts-synthetic-performer-disclosure-law-for-advertisements-including-those-using-generative-ai); [Crowell](https://www.crowell.com/en/insights/client-alerts/synthetic-performers-real-consequences-implications-of-trailblazing-new-york-ai-ad-law); [Reed Smith](https://www.reedsmith.com/our-insights/blogs/viewpoints/102n129/fake-performer-real-penalty-what-advertisers-need-to-know-before-june-9/):
  - **Who and what**: a person who for a commercial purpose creates an advertisement must "conspicuously disclose" that a "synthetic performer is in such advertisement", where it has "actual knowledge";
  - **Definition**: a synthetic performer is a "digitally created asset", made with generative AI or other software, that gives the impression of a human performance and is "not recognizable as any identifiable natural performer";
  - **Penalties**: $1,000 for a first violation, $5,000 for each later one; no express private right of action;
  - **Exemptions**: audio-only ads, AI used solely for translation of a human performer, and ads for expressive works consistent with the work;
  - **Liability and reach**: media and platforms are excluded, so liability sits with the advertiser; it applies to ads shown to New York audiences regardless of where the advertiser is based [SECONDARY] — [Lexology](https://www.lexology.com/library/detail.aspx?g=e31ec9fd-1471-48bd-a523-dad0c0bb1eb8);
  - **Open points**: "conspicuous" is undefined; Cooley notes it may reach digital "extras" and advises inventorying "digital humans" and "avatars".
- **California, SB 1050** (signed **16 Sep 2026**; effective **1 Jan 2027** per most firms, one source says immediately) [LAW] — [Governor of California, 16 Sep 2026](https://www.gov.ca.gov/2026/09/16/governor-newsom-signs-new-law-to-protect-workers-require-disclosures-on-ai-generated-advertising/); [Manatt](https://www.manatt.com/insights/newsletters/client-alert/california-joins-new-york-in-requiring-disclosure-of-synthetic-performers-in-advertising); [NatLawReview](https://natlawreview.com/article/california-enacts-sb-1050-new-disclosure-requirement-synthetic-digital-performers):
  - **Scope**: audio, video and audiovisual ads that "prominently" feature a synthetic performer, defined as a "digital figure, voice, or representation created in whole or in part using generative artificial intelligence" giving the realistic impression of a human who is not identifiable;
  - **"Prominently"** means in the foreground, demonstrating the product, "providing or voicing the narration", or reacting;
  - **Wording**: substantially similar to "This performance features a synthetic performer" or "No human performer is depicted";
  - **Enforcement**: under the False Advertising Law; no actual-knowledge qualifier; digital replicas of real people fall under separate laws.

### Inferences
- **Unlabelled AI "user" testimonial.** An unlabelled realistic AI "user" saying "I've used this app for months and love it" sits on three risks:
  - FTC Act deception per 255.2(c), since it is presented as an actual consumer without disclosure;
  - 465.2, since the testimonialist does not exist and has no experience: the FTC Q&A's "underlying testimonials were fake";
  - NY § 396-b for New York viewers.
  - It is the highest-risk configuration in the US.
- **Two configurations the FTC texts point to as tolerable:**
  - a disclosed AI presenter describing features in the third person (no consumer-experience claim);
  - an AI avatar voicing a *real* user's genuine testimonial with clear disclosure.
  - No regulator decision tests these.
- **US campaigns reach New York.** A US-targeted TikTok/Meta campaign will reach New York, so NY's disclosure duty is effectively unavoidable for realistic AI people, and California's follows from 2027. California also reaches AI voices narrating an ad, which matters for an "AI voice-over on screen recording" approach.

### Gaps
- The FTC per-violation penalty amount was not verified on ftc.gov.
- Whether a fully synthetic presenter making only product-description statements needs FTC disclosure (beyond NY/CA) is not addressed by the FTC texts found.
- State digital-replica and right-of-publicity laws (e.g. Tennessee ELVIS Act 2024, NY digital-replica provisions) and the federal NO FAKES Act status were not researched in this pass.

---

## 6. European Union law: AI Act Article 50, Digital Omnibus, Code of Practice, UCPD, DSA, Digital Fairness Act proposal

### Takeaway
Article 50(4) of the AI Act has applied since **2 August 2026** and was *not* postponed by the Digital Omnibus (Regulation (EU) 2026/1744); only the providers' machine-readable marking duty got a grace period to 2 Dec 2026 for systems already on the market.
- **Deployers**, including any business using AI for its ads, must disclose "deep fakes". The Commission reads that to include realistic people who "can plausibly exist", and the disclosure must come at first exposure.
- **Advertising gets no artistic exception** (ARPP, citing the Commission guidelines).
- **Separately, the UCPD blacklist** bans falsely representing oneself as a consumer and false consumer endorsements, whatever the AI label.
- **The Digital Fairness Act**, proposed 11 Nov 2026, would replace the UCPD, but not before about mid-2028.

### Cited findings

**Article 50 text** [LAW] — [AI Act Service Desk, Article 50](https://ai-act-service-desk.ec.europa.eu/en/ai-act/article-50)
- **50(4)**: "Deployers of an AI system that generates or manipulates image, audio or video content constituting a deep fake, shall disclose that the content has been artificially generated or manipulated."
- **Fictional-work proviso (50(4))**: "Where the content forms part of an evidently artistic, creative, satirical, fictional or analogous work or programme", the duty is "limited to disclosure of the existence of such generated or manipulated content in an appropriate manner that does not hamper the display or enjoyment of the work".
- **50(5)**: information "in a clear and distinguishable manner at the latest at the time of the first interaction or exposure", conforming to accessibility requirements.
- **50(6)**: Article 50 is "without prejudice to other transparency obligations laid down in Union or national law".
- **50(2)** (providers): outputs "marked in a machine-readable format and detectable as artificially generated or manipulated".

**Commission FAQ on Article 50** (last updated 24 Jul 2026) [REG-GUIDANCE] — [European Commission FAQ](https://digital-strategy.ec.europa.eu/en/faqs/transparency-obligations-under-article-50-ai-act)
- **Deep fake definition**: "AI-generated or manipulated image, audio or video content that resembles existing persons, objects, places, entities or events and would falsely appear to a person to be authentic or truthful".
- **Invented but realistic people**: the simulated subject can count if it "can plausibly exist or could have plausibly existed in reality".
- **Deployers**: those "using AI systems under their authority, excluding use for personal, non-professional activities". The FAQ's example is "an advertising company"; a legal person stays the deployer even when freelancers operate the tool.
- **How to disclose**: "upon first exposure at the latest", "clear and distinguishable", e.g. "visible or audible labels". Deployers "cannot simply rely on the machine-readable marking embedded in the content by the provider".
- **Dates**: Article 50 "applies as from 2 August 2026". Providers of systems placed on the market before that date must meet 50(2) "only as from 2 December 2026".
- **Enforcement**: by national market surveillance authorities; fines "up to 15 million euros or 3% of total worldwide turnover", with proportionality for SMEs.
- **Fantastical content**: clearly fantastical or physically impossible content (e.g. dragons, humans flying unaided) falls outside the deep-fake definition, according to the draft guidelines [SECONDARY] — [artificialintelligenceact.eu](https://artificialintelligenceact.eu/transparency-rules-article-50/).

**Digital Omnibus**
- Political agreement 7 May 2026; the AI Omnibus postponed high-risk obligations (Annex III to 2 Dec 2027, Annex I to 2 Aug 2028) — [Winston Taylor](https://www.winstontaylor.com/insights/ai-act-rules-on-high-risk-ai-delayed-as-ai-digital-omnibus-agreed).
- It kept the Article 50 date: "Article 50 transparency obligations apply save that Article 50(2) does not apply to systems already on the market at that date", and the legacy systems' 50(2) date became 2 Dec 2026. Same source.
- Identified as Regulation (EU) 2026/1744, published in the Official Journal 24 Jul 2026, in force 27 Jul 2026 [SECONDARY; OJ not checked directly] — [Praxikon](https://www.praxikon.com/en/ai-act/artikel/50).

**Commission guidelines on Article 50** [SECONDARY]
- Content approved 20 Jul 2026 (C(2026) 5054 final); formally adopted 5 Nov 2026 (C(2026) 7702 final); Official Journal 12 Nov 2026 (C/2026/6005) — [Praxikon](https://www.praxikon.com/en/ai-act/artikel/50).
- Sources conflict on which date is "the" publication.
- SMEs: "the lower of the two" fine ceilings applies (Art. 99(6)). Same source.

**Code of Practice on Transparency of AI-generated content** (final published **10 Jun 2026**; voluntary) — [European Commission](https://digital-strategy.ec.europa.eu/en/news/commission-publishes-code-practice-marking-and-labelling-ai-generated-content)
- Adequacy assessed by the Commission on 8 Jul 2026 and by the AI Board on 9 Jul 2026 for Art. 50(2), (4) and (5) [SECONDARY] — [Praxikon](https://www.praxikon.com/en/ai-act/artikel/50).
- **Three EU icons**: fully AI-generated, AI-modified, and a basic icon with an interactive second layer. "Use of the EU icon remains voluntary": deployers may use an equivalent icon or label meeting the design and placement specifications — [Freshfields, Jun 2026](https://www.freshfields.com/en/our-thinking/blogs/technology-quotient/eu-ai-act-unpacked-33-the-final-code-of-practice-on-transparency-of-ai-generate-102n4yx).
- **Placement**: labels must "ensure immediate recognition without requiring user interaction", be "clearly perceivable at the latest at the time of first exposure", remain visible for a sufficient duration, and be embedded in the content. Same source.
- **Providers**: at least two layers of machine-readable marking; signed metadata; free detection tools; interoperable watermark detection by 2 Feb 2027. Same source.

**Territorial reach** (interpretation)
- The AI Act applies to "deployers of AI systems that have their place of establishment or are located within the Union" (Art. 2(1)(b)) and to non-EU deployers where the output is used in the Union (Art. 2(1)(c)) [LAW] — [Regulation (EU) 2024/1689 on EUR-Lex](https://eur-lex.europa.eu/eli/reg/2024/1689/oj). Article text not re-fetched in this session.
- Applied here: a France-based developer is an EU deployer for all his AI-generated ads, including those targeting the US or Taiwan.
- The ARPP agrees deployer status can attach to an advertiser or agency "situé dans ou hors de l'union européenne, dès lors que le contenu … est diffusé dans l'Union" — [ARPP fiche pratique, 3 Aug 2026](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf).

**Unfair Commercial Practices Directive (UCPD) 2005/29/EC, Annex I blacklist** (practices "in all circumstances" unfair) [LAW]
- **Point 22**: falsely claiming or creating the impression that the trader is not acting for trade purposes, "or falsely representing oneself as a consumer".
- **Point 23c** (added by Omnibus Directive 2019/2161): "Submitting or commissioning another legal or natural person to submit false consumer reviews or endorsements, or misrepresenting consumer reviews or social endorsements, in order to promote products" — [MakeInfluence summary](https://www.makeinfluence.com/en/academy/fake-and-manipulated-reviews-what-the-eu-omnibus-directive-bans); [Commission UCPD Guidance 2021](https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX%3A52021XC1229%2805%29).
- The Commission guidance reads "endorsements" broadly and notes that a digital influencer can be a trader. Same sources.
- No source found applying point 23c specifically to AI personas.

**Digital Fairness Act (DFA) proposal**
- Adopted by the Commission **11 Nov 2026**, COM(2026) 1100, procedure 2026/0356 (COD) [SECONDARY] — [Legal 500](https://www.legal500.com/intelligence/european-union/consumer-protection/european-commission-proposes-digital-fairness-act-to-update-eu-consumer-protection-law); [Commission DFA annexes](https://commission.europa.eu/document/download/a0539d90-2758-48e5-9010-1e856030d166_en?filename=Annexes+to+the+Proposal+for+a+Digital+Fairness+Act.pdf).
- It would "repeal and replace" the UCPD with a harmonising act applying 12 months after entry into force. Latham does "not expect it to apply before mid-2028" — [Latham & Watkins](https://www.lw.com/en/insights/eu-digital-fairness-act-consumer-focused-expansion-of-the-technology-regulation-landscape).
- Influencer content must be "explicitly flagged", e.g. "advertisement" or "commercial collaboration", and traders must ensure influencers comply. Same source.
- The Annex I blacklist, including 23c, is reproduced. No AI-influencer-specific rule was found in the summaries.

**Digital Services Act (DSA), Regulation (EU) 2022/2065** [LAW] — [EUR-Lex](https://eur-lex.europa.eu/eli/reg/2022/2065/oj); article text not re-fetched in this session
- **Art. 26**: online platforms must make ads identifiable and give users "a functionality to declare whether the content they provide is or contains commercial communications" (26(2)).
- **Art. 35(1)(k)**: very large platforms' risk-mitigation measures include making generated or manipulated images, audio or video that appreciably resemble existing persons and falsely appear authentic "distinguishable through prominent markings".
- These are platform duties. They explain the platforms' labelling tools; they do not bind the advertiser directly.

### Inferences
- **Realistic AI "user" or "creator" ads need a label under Art. 50(4).** Under the Commission's "plausibly exist" reading, a photorealistic AI "user" or "creator" is very likely a deep fake. A clearly visible label from the first second, e.g. the EU "AI" icon or the text "AI-generated character", is a legal requirement for an EU-based advertiser.
- **The label does not address the UCPD problem.** An avatar speaking as a real customer risks points 22 and 23c independently of the label (§9).
- **A stylised, non-realistic cartoon mascot** is likely outside the deep-fake definition; an evidently fictional framing reduces the duty further. This rests on the FAQ and draft guidelines, not a ruling.

### Gaps
- The text of the final Commission guidelines (Nov 2026) was not read directly. In particular, its treatment of advertising and of "AI presenters" could not be quoted from the primary source; the ARPP is the source for "no exception for advertising".
- The Official Journal references for Regulation 2026/1744 and the guidelines were not checked on EUR-Lex.
- The DFA's official text was not read; any AI-specific advertising provisions are unconfirmed.

---

## 7. France: loi influence (2023-451 as amended), Code de la consommation, ARPP, DGCCRF, Code pénal

### Takeaway
- **Loi influence (as rewritten by ordonnance n° 2024-978 of 6 Nov 2024)**: content by *persons exercising commercial influence* that includes AI-produced faces or silhouettes must carry « Images virtuelles », on pain of 1 year in prison and a €4,500 fine. It targets influencers; its application to a brand's own ads is uncertain.
- **Code de la consommation**: blacklists falsely presenting oneself as a consumer (L121-4 21°) and fake consumer reviews or recommendations (L121-4 28°), with criminal penalties (L132-2: 2 years and €300,000 base).
- **ARPP practical sheet of 3 Aug 2026**: the most concrete guidance available. An ad featuring a realistic AI-generated person in a role that shapes the consumer's perception must be labelled (e.g. « Personnage généré par IA », shown from the start of the video), and labelling never cures a misleading message.
- **AI Act authorities** in France were still not formally designated (PJL DDADUE pending).

### Cited findings

**Loi n° 2023-451 (influence commerciale), as rewritten by ordonnance n° 2024-978 of 6 Nov 2024 (JO 7 Nov 2024)** [LAW] — [official EN translation, EU TRIS notification 2024/0379/FR](https://technical-regulation-information-system.ec.europa.eu/en/notification/26042/text/F/EN)
- **Art. 1 (who is covered)**: "Natural or legal persons who, for consideration, use their reputation among their audience to communicate … content promoting … goods, services or any cause, exercise the activity of commercial influence by electronic means."
- **Art. 5 I (image mentions)**: content communicated by those persons comprising images subjected to:
  - "Modification by any image processing process to refine or thicken the silhouette or to alter the appearance of the face" must carry "Edited images" (French: « Images retouchées »);
  - "Production by any artificial intelligence process to represent a face or silhouette" must carry "Virtual images" (French: « Images virtuelles »; the French wording was not seen directly in this session).
  - The terms "shall be clear, legible and comprehensible on any medium used" and "may be replaced by an equivalent term adapted to the characteristics of the influence activity and the format of the communication medium".
- **Art. 5 III (penalty)**: "one year's imprisonment and a fine of EUR 4 500".
- **Art. 5 IV**: detailed rules by decree in Conseil d'État.
- **Art. 5-2**: failing to indicate commercial intent "in a clear, legible and comprehensible manner" is a misleading commercial practice (L. 121-3); the mention may be "advertising" or "commercial collaboration" (« publicité », « collaboration commerciale »).
- **Art. 5-1 (country of origin)**: Articles 4 and 5 do not apply to persons established in another EEA state, subject to the e-commerce directive derogation procedure.
- The Assemblée nationale's application tracker lists the Art. 5 rules on retouched and virtual images as handled by this ordinance — [Assemblée nationale](https://www.assemblee-nationale.fr/dyn/taux-application-lois/DLR5L16N47074).

**Code de la consommation** [LAW]
- **L121-4 21°**: misleading in all circumstances to falsely claim not to act for trade purposes "ou se présenter faussement comme un consommateur" — [Légifrance L121-4](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044563107) (page returned 403 to the fetcher; content per search extract).
- **L121-4 27° and 28°**, added by ordonnance n° 2021-1734 (22 Dec 2021, transposing the Omnibus Directive):
  - 27°: claiming reviews come from real users without verification;
  - 28°: disseminating or having another person disseminate false consumer reviews or recommendations, or altering reviews, to promote products;
  - [Sénat written question, 8 May 2025](https://www.senat.fr/questions/base/2025/qSEQ250504537.html); [Dalloz, ord. 2021-1734](https://www.dalloz-actualite.fr/document/ord-n-2021-1734-du-22-dec-2021-jo-23-dec).
  - An earlier search summary placed the fake-review item at 26°; the Légifrance extract and the Sénat question say 27°/28°.
- **L132-2 (penalty)**: misleading practices are punishable by 2 years' imprisonment and €300,000, with ceilings that can rise with the cost of the practice — [DGCCRF fiche faux avis](https://www.economie.gouv.fr/dgccrf/Publications/Vie-pratique/Fiches-pratiques/faux-avis-consommateurs-sur-internet); [french-business-law.com](https://french-business-law.com/rench-legislation-art/article-l132-2-of-the-french-consumer-code).
  - CMS reports higher ceilings for practices committed online after a 2024 reform [SECONDARY; exact figures unverified] — [CMS](https://cms.law/en/fra/news-information/les-nouvelles-sanctions-pour-les-pratiques-commerciales-trompeuses-commises-en-ligne).

**DGCCRF positions**
- The DGCCRF uses AI to detect fake reviews — [Europe 1](https://www.europe1.fr/technologies/pour-mieux-proteger-les-consommateurs-la-dgccrf-utilise-lintelligence-artificielle-3983150).
- It created a data/AI unit — [DGCCRF activity report 2025](https://www.economie.gouv.fr/files/files/directions_services/dgccrf/media-document/Rapport-activite-2025-DGCCRF_0.pdf).
- An AI-written review posted while posing as a customer is a pratique commerciale trompeuse under L121-2 to L121-4 [SECONDARY, attributed to DGCCRF 2026] — [EconomieMatin](https://www.economiematin.fr/pourquoi-lia-rend-elle-la-detection-des-faux-avis-plus-juridique).
- The same article reports 2024 controls: anomalies in nearly a third of 397 establishments checked for fake reviews, and 40% of 260+ influencers checked [SECONDARY]. Same source.
- No DGCCRF doctrine specific to virtual influencers or AI avatars in ads was found.

**ARPP practical sheet "Étiquetage des contenus publicitaires générés ou manipulés par l'intelligence artificielle" (3 Aug 2026)** [SELF-REG] — [ARPP PDF, text read in full](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf); [CB News](https://www.cbnews.fr/conseil/arpp-publie-fiche-pratique-etiquetage-contenus-publicitaires-generes-ia)
- **Status**:
  - Article 50 obligations apply to deployers from 2 Aug 2026 "pour les contenus générés ou manipulés à partir de cette date";
  - the ARPP and JDP are not the competent AI Act authorities, and "les autorités compétentes … ne sont pas encore formellement désignées" (PJL DDADUE pending);
  - the sheet follows the Commission guidelines and the EASA approach.
- **General principle**: "Le recours à l'intelligence artificielle n'emporte pas, en lui-même, d'obligation d'information du public". Preparatory uses (ideation, script, storyboard, translation, retouching) need no mention.
- **When labelling is required**: when the diffused ad "est généré ou manipulé par IA et est susceptible d'être perçu comme authentique ou véridique".
- **No exception for advertising**: "L'obligation de transparence est allégée pour les œuvres manifestement artistiques, créatives, satiriques ou fictives. Toutefois, aucune exception n'est prévue pour la publicité."
  - "lorsqu'un contenu combine une dimension créative et une dimension informative, la dimension informative prévaut et le bénéfice de l'exception ne peut pas s'appliquer."
- **Three criteria** (EASA approach), none sufficient alone:
  1. level of AI intervention;
  2. degree of realism ("univers fictif, stylisé, irréel → faible enjeu"; "représentation réaliste de personnes … → enjeu élevé");
  3. impact on perceived authenticity.
- **No label needed**, per the ARPP examples:
  - "Voix irréalistes, personnages ou animaux fantastiques";
  - "Univers graphiques ou illustratifs non réalistes";
  - "Mentions légales prononcées par une IA";
  - AI-generated background extras or crowds "sans rôle déterminant";
  - a real product in an AI-generated setting that does not alter its perception;
  - AI used only for drafting or translation.
- **Label needed**, per the ARPP examples:
  - "Vidéo représentant une célébrité influenceuse générée par IA dans un contexte publicitaire";
  - realistic reconstitutions of events;
  - a product shown better than it really is.
- **Box 5**: "Une communication trompeuse demeure trompeuse, même en présence d'un étiquetage relatif à l'utilisation de l'intelligence artificielle."
- **Real persons (section VI)**: reproducing or simulating a real person's image, voice or attributes requires prior authorisation and GDPR compliance. "L'obligation de transparence de l'article 50 … n'autorise pas, à elle seule, l'utilisation de l'image ou de la voix d'une personne."
- **Label format (section VII)**:
  - "Visible ou audible", clear, distinct, legible "pendant une durée suffisante", accessible;
  - for video "présenté dès le début du message";
  - it may be an on-screen overlay, accompanying text that stays when the content is shared, or a pictogram.
- **Example mentions**: « Image générée par IA », « Voix générée par IA », « Personnage généré par IA », « Vidéo générée par IA », « Publicité générée par IA ». "Aucune formulation et aucun pictogramme normalisés ne sont imposés".
- **Legibility**: labels must meet the ARPP Recommandation « Mentions et renvois ».

**AI Act authorities in France**
- The draft designation scheme of 9 Sep 2025 gives the DGCCRF the coordination role. Transparency duties and prohibited practices would be concentrated with the DGCCRF, Arcom and the CNIL — [DGE/DGCCRF press release](https://www.entreprises.gouv.fr/espace-presse/la-dge-et-la-dgccrf-publient-le-projet-de-designation-des-autorites-nationales-en); [Banque des Territoires](https://www.banquedesterritoires.fr/le-senat-valide-une-regulation-de-lia-en-mode-puzzle).
- The PJL DDADUE was voted by the Sénat on 18 Feb 2026. No source confirms final adoption by Dec 2026 [SECONDARY] — [Opsio](https://opsiocloud.com/fr/knowledge-base/ai-act-france-autorites-controle/).

**Code pénal art. 226-8 (as amended by loi SREN n° 2024-449 of 21 May 2024)** [LAW, SECONDARY reading]
- It extends the montage offence to "contenu visuel ou sonore généré par un traitement algorithmique" depicting a person's image or words without consent, unless it is obvious or expressly mentioned that it is AI-generated.
- Penalties rise to €45,000 and 2 years when an online public communication service is used — [donneespersonnelles.fr](https://donneespersonnelles.fr/deepfakes-cadre-juridique); [Seban Avocats](https://www.seban-associes.avocat.fr/?p=120991).
- Relevant only if a generated face or voice reproduces a real, identifiable person.

### Inferences
- **Loi influence**:
  - The « Images virtuelles » mention is a criminal-law duty for *influencers*. If the developer hires a France-based human creator who adds AI-generated faces, or runs an AI "influencer" persona account that builds an audience and promotes for consideration, the mention plausibly applies.
  - Whether a brand posting its own ads on its own account is a "person exercising commercial influence" is doubtful: the text targets persons using *their* reputation for consideration. This is unresolved interpretation.
  - Adding « Images virtuelles » alongside the AI Act label costs nothing and covers both readings.
- **ARPP grid applied to the candidate formats:**

  | Format | ARPP reading |
  |---|---|
  | Realistic AI "user" or "creator" | Label needed |
  | Cartoon cat mascot | No label needed |
  | Real screen recording with AI b-roll of unrealistic or stylised scenes | Generally no label |
  | Realistic AI voice-over | Grey zone: ARPP exempts only "voix irréalistes" and legal mentions; « Voix générée par IA » is the suggested label if the voice could pass as a human testimonial |

- **Fake-user testimonials stay unlawful with a label.** A realistic AI "user" claiming personal use falls within L121-4 21°/28°, a criminal offence category. The ARPP says labelling does not cure a misleading message.

### Gaps
- The consolidated French text of Art. 5 (exact « Images virtuelles » wording) and the implementing decree were not seen on Légifrance (403). Whether a decree on display modalities exists is unconfirmed.
- No DGCCRF or JDP decision on AI avatars or AI testimonials in ads was found.
- The exact current L132-2 ceilings for online practices are unverified.
- The status of the PJL DDADUE at 13 Dec 2026 is unconfirmed.

---

## 8. United Kingdom: ASA/CAP guidance on AI in ads and testimonials; DMCC Act

### Takeaway
- **No blanket UK legal duty to label AI in ads.** The test is whether omitting the disclosure would materially mislead.
- **Testimonials must be genuine** (CAP 3.47, unless "obviously fictitious"), and marketers must not pose as consumers (CAP 2.3).
- **The ASA flags AI personas as a particular fake-review risk** under the April 2025 rules.
- **The DMCC Act** makes fake consumer reviews, including verbal opinions in videos, a banned practice since 6 Apr 2025, enforceable by the CMA with fines up to 10% of turnover.

### Cited findings
- **CAP News "Disclosure of AI in Advertising"** (29 May 2025) [SELF-REG] — [ASA](https://www.asa.org.uk/news/disclosure-of-ai-in-advertising-striking-the-balance-between-creativity-and-responsibility.html):
  - "There is no blanket legal requirement in the UK to disclose the use of AI in ads";
  - test: "Is the audience likely to be misled if the use of AI is not disclosed?" and "If there is a danger of the audience being misled, is the disclosure clarifying the ad's message or contradicting it?";
  - making clear "that an influencer is AI-generated, could well help to negate an otherwise misleading impression";
  - "disclosure alone is very unlikely to mitigate the harm caused by a fundamentally misleading message".
- **ASA generative AI advice page** [SELF-REG, SECONDARY snippet] — [ASA advice](https://www.asa.org.uk/advice-online/use-of-generative-artificial-intelligence-ai.html):
  - AI material is judged as part of the ad overall;
  - the ASA would be unlikely to require disclosure "unless the omission of this fact alone would be likely to materially mislead".
- **ASA "AI and Deepfakes: Four Things Advertisers Need to Know"** (11 Jun 2026) [SELF-REG] — [ASA](https://www.asa.org.uk/news/ai-and-deepfakes-four-things-advertisers-need-to-know-before-they-hit-run.html):
  - "The CAP Code is media‑neutral - no exceptions, no escape keys";
  - "Deepfakes don't get a free pass on misleadingness or endorsements";
  - "Automated campaigns don't remove responsibility": in Stripe & Stare (A22-1179196), made with Google's automated tools, "the advertiser was still primarily responsible".
- **ASA "Five-Star Fiction: The New Rules on Fake Reviews"** (26 Nov 2026) [SELF-REG] — [ASA](https://www.asa.org.uk/news/five-star-fiction-the-new-rules-on-fake-reviews.html):
  - rules added to the Advertising Codes in April 2025: "Consumer reviews must be based on a person's genuine experience"; no misleading publication of reviews; incentivised reviews must be flagged;
  - "Virtual influencers (i.e. AI-generated personas on social media)" may pose a particular risk under the fake-review rule because they cannot review products themselves;
  - the ASA has not yet ruled on such an ad; it cites a Chinese case where the AI character "Fang Taozi" was removed after a misleading contact-lens ad;
  - rule 3.49: testimonial claims likely to be read as factual must not mislead.
- **ASA advice "Testimonials and endorsements"** (21 Sep 2026) [SELF-REG] — [ASA](https://www.asa.org.uk/advice-online/testimonials-and-endorsements.html):
  - **3.47**: "Marketers must hold documentary evidence to show that a testimonial or endorsement used in a marketing communication is genuine, unless it is obviously fictitious", plus contact details;
  - **3.48**: testimonials must relate to the product advertised;
  - **3.49**: claims must not mislead;
  - **3.50**: no testimonial "without permission";
  - **2.3**: marketing communications must not falsely claim or imply that the marketer is acting as a consumer;
  - genuineness means the quote comes from a real person and reflects what they actually said;
  - stock images were accepted in one ruling where the testimony itself was genuine.
- **Virtual influencers are influencers.** The ASA's influencer guide defines an influencer to include any "human, animal or virtually produced persona" — [ASA influencer guide PDF](https://www.asa.org.uk/static/17cf70a4-f904-4684-a68c8310ba7700e1/Influencers-guide-to-making-clear-that-ads-are-ads.pdf).
- **ISBA/IMTB Influencer Marketing Code of Conduct v4** (Nov 2024) [SELF-REG, non-binding]: it has a section on the ethical use of virtual influencers and AI — [ISBA](https://www.isba.org.uk/article/isba-and-imtb-launch-refreshed-and-comprehensive-influencer-marketing-code-conduct); [Lewis Silkin, 4 Dec 2024](https://www.lewissilkin.com/insights/2024/12/04/updated-marketing-code-of-conduct-for-influencers-issued-by-isba-and-imtb-102jpuc).
- **DMCC Act 2024, Schedule 20 para 13** (in force 6 Apr 2025) [LAW] — [CMA208 fake reviews guidance, 4 Apr 2025](https://assets.publishing.service.gov.uk/media/67eeb64fe9c76fa33048c790/CMA208_-_Fake_reviews_guidance.pdf):
  - a consumer review "does not have to be written by a consumer to fall within the definition. It is a broad concept";
  - reviews include "speech (for example, a verbal opinion expressed in a video on a sharing platform)";
  - "A fake review is a consumer review that purports to be, but is not, based on a person's genuine experience";
  - the ban applies "regardless of the form they take (text, speech, image etc.)";
  - one banned example: reviews that look individual "but have in fact been generated by software applications (such as bots)".
  - The CMA can impose penalties up to 10% of global turnover [SECONDARY] — [CMS](https://cms.law/en/gbr/legal-updates/no-more-faux-five-stars-the-dmcc-act-bans-fake-reviews).
- **AI rulings so far.** The ASA's AI-related rulings concern harm or offence (Polyverse A23-1212046, Cosmos Oyun, Stripe & Stare), not AI testimonials — [ASA, 11 Jun 2026](https://www.asa.org.uk/news/ai-and-deepfakes-four-things-advertisers-need-to-know-before-they-hit-run.html).

### Inferences
- **Fake users breach the rules with or without a label.** A UK-targeted ad with an AI person presented as a real user ("I use it every day") is caught by CAP 2.3 and 3.47 (not genuine, not "obviously fictitious" if realistic). Arguably it is also a DMCC "fake consumer review", since CMA208 says reviews include verbal opinions in videos and need not be written by a consumer. An AI label may move it toward "obviously fictitious", but the ASA says a disclosure that contradicts the ad's core message does not cure it.
- **Lower-risk UK formats:**
  - an AI presenter describing features (not personal experience), with disclosure where omission would mislead;
  - an AI avatar quoting a real, documented user review with permission (CAP 3.47 and 3.50), disclosed as AI.

### Gaps
- No ASA ruling yet on AI avatars or virtual influencers in testimonial ads (as of the 26 Nov 2026 ASA article).
- The CAP rule renumbering (3.45 in older sources vs 3.47 on the 2026 ASA page) was not cross-checked against the current Code text.
- The contents of the ISBA code's virtual-influencer section were not read.

---

## 9. Concretely: is an ad with an AI-generated "person" who says she uses and loves the app lawful (labelled / unlabelled)? Which wording differences matter, and which lower-risk alternatives exist?

### Takeaway
Across all four jurisdictions, the decisive variable is **whether the AI person makes a first-person consumer-experience claim**, more than whether there is a label.
- **Unlabelled AI "user" testimonial**: unlawful or a breach almost everywhere.
- **Labelled AI "user" testimonial**: still high risk. The label satisfies the AI Act and NY/CA disclosure, but not the fake-testimonial and posing-as-a-consumer bans, which regulators say a label does not cure. No regulator ruling tests this case.
- **Labelled AI presenter describing the app in the third person**: lower risk.
- **Clearly fictional or stylised character** (e.g. a cartoon mascot): lowest risk, generally outside deep-fake and synthetic-performer rules.

### Cited findings

**Matrix of the main configurations**

| Configuration | US | EU / France | UK |
|---|---|---|---|
| **A. Unlabelled realistic AI person: "I've been using this app for 3 months, it changed my mornings"** | Presented as an actual consumer without disclosure → deceptive per 16 CFR 255.2(c) ([LII](https://www.law.cornell.edu/cfr/text/16/255.2)). Non-existent testimonialist → 465.2 ([LII](https://www.law.cornell.edu/cfr/text/16/465.2); [FTC Q&A](https://www.ftc.gov/business-guidance/resources/consumer-reviews-testimonials-rule-questions-answers)). No synthetic-performer disclosure → NY GBL § 396-b ([Cooley](https://www.cooley.com/news/insight/2026/2026-01-29-new-york-enacts-synthetic-performer-disclosure-law-for-advertisements-including-those-using-generative-ai)) and, from 2027, CA SB 1050 ([Manatt](https://www.manatt.com/insights/newsletters/client-alert/california-joins-new-york-in-requiring-disclosure-of-synthetic-performers-in-advertising)) | Art. 50(4) deep-fake disclosure missing ([Commission FAQ](https://digital-strategy.ec.europa.eu/en/faqs/transparency-obligations-under-article-50-ai-act)). UCPD Annex I 22 and 23c / Code conso L121-4 21° and 28° ([Légifrance](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044563107)). Likely « Images virtuelles » if influencer law applies ([ordinance](https://technical-regulation-information-system.ec.europa.eu/en/notification/26042/text/F/EN)) | CAP 2.3, 3.47 ([ASA](https://www.asa.org.uk/advice-online/testimonials-and-endorsements.html)); DMCC Sch. 20 para 13 fake review ([CMA208](https://assets.publishing.service.gov.uk/media/67eeb64fe9c76fa33048c790/CMA208_-_Fake_reviews_guidance.pdf)) |
| **B. Same testimonial with a clear "AI-generated character" label** | Synthetic-performer duty met. FTC: avatar testimonials prohibited "only if the underlying testimonials were fake or false", and "could also be deceptive" under the FTC Act ([FTC Q&A](https://www.ftc.gov/business-guidance/resources/consumer-reviews-testimonials-rule-questions-answers)). An invented experience is a fake underlying testimonial | Art. 50 met. Misleading content "demeure trompeuse, même en présence d'un étiquetage" ([ARPP](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf)). Annex I risk remains if viewers read it as a consumer's real experience | Disclosure "very unlikely to mitigate the harm caused by a fundamentally misleading message" ([CAP, 29 May 2025](https://www.asa.org.uk/news/disclosure-of-ai-in-advertising-striking-the-balance-between-creativity-and-responsibility.html)). AI personas "cannot review products" ([ASA, 26 Nov 2026](https://www.asa.org.uk/news/five-star-fiction-the-new-rules-on-fake-reviews.html)) |
| **C. Labelled AI avatar voicing a *real* user's genuine review**, quoted accurately with permission | Not a fake testimonial (underlying testimonial genuine, per [FTC Q&A](https://www.ftc.gov/business-guidance/resources/consumer-reviews-testimonials-rule-questions-answers)). Disclosure that it is not the actual consumer per 255.2(c). NY/CA label | Art. 50 label. Genuine review; avoid implying the avatar *is* the reviewer | CAP 3.47 documentary evidence and 3.50 permission ([ASA](https://www.asa.org.uk/advice-online/testimonials-and-endorsements.html)) |
| **D. Labelled realistic AI presenter / "host" describing features in the third person** ("This app lets you colour each day by mood…") | Not a testimonial if no personal-experience claim. NY/CA disclosure required ("prominently" features, so CA covers it) | Art. 50 label (realistic person; advertising has no artistic exception per [ARPP](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf)). Claims must be accurate | Disclosure if omission would mislead; claims must be substantiated |
| **E. Obviously fictional dramatisation / stylised character, e.g. the cartoon cat mascot talking** | "obviously fictional dramatization, then the actors are not giving testimonials" ([FTC Q&A](https://www.ftc.gov/business-guidance/resources/consumer-reviews-testimonials-rule-questions-answers)). NY/CA definitions require a realistic human impression ([Manatt](https://www.manatt.com/insights/newsletters/client-alert/california-joins-new-york-in-requiring-disclosure-of-synthetic-performers-in-advertising)) | ARPP: "personnages ou animaux fantastiques", "univers graphiques … non réalistes" → label not necessary ([ARPP](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf)). Fantastical content outside the deep-fake definition ([artificialintelligenceact.eu](https://artificialintelligenceact.eu/transparency-rules-article-50/)) | CAP 3.47 exception for "obviously fictitious" testimonials ([ASA](https://www.asa.org.uk/advice-online/testimonials-and-endorsements.html)) |
| **F. AI voice-over on real screen recordings** | NY excludes audio-only ads; CA covers a synthetic voice "providing or voicing the narration" from 2027 ([Manatt](https://www.manatt.com/insights/newsletters/client-alert/california-joins-new-york-in-requiring-disclosure-of-synthetic-performers-in-advertising)) | ARPP: "voix irréalistes" and AI-read legal mentions need no label; « Voix générée par IA » suggested otherwise ([ARPP](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf)). An audio deep fake needs resemblance to existing or plausible persons (Art. 3(60)) | Disclosure only if omission misleads |

**Platform layer on top of all configurations**
- TikTok and YouTube require labels for realistic AI people (A–D, possibly F if the voice is realistic and the scene presented as real), not for clearly animated content (E) — [TikTok CG](https://www.tiktok.com/community-guidelines/en/integrity-authenticity); [YouTube Help](https://support.google.com/youtube/answer/14328491?hl=en).
- TikTok's ads toggle applies to "completely AI-generated or significantly modified" ads, which includes an AI-animated mascot. Its scope is broader than "realistic", so even E should be toggled on TikTok paid ads — [TikTok Ads help](https://ads.tiktok.com/resources/help/article/add-disclaimers-to-ads?lang=en).

### Inferences
- **The wording rule of thumb that emerges.** Avoid first-person consumer claims ("I use", "I've been tracking for months", "it helped my anxiety") from any non-real person. Prefer:
  - third-person feature description by a disclosed AI presenter;
  - genuine quoted reviews with permission and disclosure;
  - an evidently fictional mascot voice.
- **Health claims are a separate risk.** "Helped my anxiety"-type claims are the least accepted use of AI actors (6% acceptable in the UK) and raise separate health-claim issues.
- **Lower-risk alternatives, ranked by combined legal, platform and audience risk** (inference from §1–8):
  1. **Real screen recordings with text overlays plus the cartoon mascot.** No deep-fake or synthetic-performer issue; TikTok paid ads still need the AIGC toggle if AI-animated.
  2. **The same with an AI voice-over.** Label as « Voix générée par IA » / "AI voice" to be safe in the EU and California.
  3. **Generated b-roll of stylised or clearly non-realistic scenes.** Realistic b-roll of people needs a label.
  4. **Paid human UGC creators.** No AI issue, but influencer-law labelling (« publicité »/"ad") applies, along with usage-rights costs (§11).
  5. **A disclosed realistic AI presenter making no personal-experience claims.**
  6. **A labelled AI "user" testimonial.** High risk.
  7. **An unlabelled AI "user" testimonial.** Likely unlawful in all four jurisdictions and against TikTok, Meta and YouTube rules.

### Gaps
- No regulator decision, court case or ASA/JDP ruling found on configuration B (labelled AI first-person testimonial). Its status is interpretation only.
- Whether a cartoon mascot that is clearly fictional but *speaks as a user of the app* ("I log my mood every night") could be read as a testimonial is not addressed by any source. It falls within the "obviously fictitious" logic, but this is untested.
- Taiwan and Hong Kong advertising law on AI or synthetic endorsers was not researched. The only Taiwan-specific signal is Meta's regional AI-label behaviour (§4).

---

## 10. Likeness and rights: faces resembling real people, voice cloning consent, commercial-use terms of generators, music for ads

### Takeaway
- **Stock avatars** come from consenting, paid actors; the same face can appear in anyone's ads and the actors may object publicly.
- **Synthesia** bans its stock avatars in paid or boosted social ads without written consent.
- **Voice cloning** requires the person's explicit consent (ElevenLabs).
- **Fully generated new faces** carry an unquantified risk of resembling a real person. In France, publishing AI content depicting a real person without consent is a criminal offence unless it is clearly flagged.
- **Music** must come from platform commercial libraries (TikTok CML, Meta Sound Collection, platform-bound) or properly licensed sources. Suno's free tier is non-commercial, and Udio is effectively unusable for ads.

### Cited findings

**Generator terms**
- **Synthesia AUP** (last updated 19 Nov 2026, verified) — [Synthesia AUP](https://www.synthesia.io/legal/acceptable-use-policy):
  - prohibits, "absent written express consent from Synthesia", "Incorporating a Stock Avatar in content for 'promoted', 'boosted', or 'paid' advertising";
  - on non-enterprise plans, forbids making viewers "think the real-life actor personally holds, endorses, or actually has your stated opinions";
  - forbids removing provenance "watermarks".
- **Arcads FAQ**: "all AI versions of our actors are developed with full consent and cooperation"; actors are compensated; since they are "based on the image of real actors … you need to be careful with what you make them say" [VENDOR] — [Arcads FAQ](https://intercom.help/arcads/en/articles/9259143-common-q-a-about-arcads).
- **TikTok Symphony** stock avatars are "based on paid actors licensed for commercial use" [VENDOR] — [TikTok newsroom 2024](https://newsroom.tiktok.com/en-us/announcing-symphony-avatars).
- **Stock-avatar exclusivity**: no source found offering it; assume the same AI actor can appear in competitors' ads (inference).
- **HeyGen Moderation Policy** (effective 25 Jul 2024) [VENDOR] — [HeyGen moderation](https://www.heygen.com/moderation-policy):
  - "Unless explicit consent has been provided, creating avatars of other individuals is strictly prohibited";
  - "Do not use a voice for deceptive impersonation, fraud, false endorsement".
- **HeyGen privacy policy** (updated 15 Oct 2026): biometric consent is collected "through a clear affirmative action during the avatar creation process" [VENDOR] — [HeyGen privacy](https://www.heygen.com/policy).
- **Commercial-use statements** [VENDOR]:
  - Creatify: "You own all of your creatives, even after your plan ends"; free exports are watermarked — [Creatify pricing FAQ](https://creatify.ai/pricing);
  - MakeUGC: "Every video and image you generate is yours to use commercially on any platform, with no watermarks" — [MakeUGC pricing FAQ](https://www.makeugc.ai/pricing);
  - Captions: Mirage actors are "original and not subject to licensing restrictions" — [Captions help](https://help.captions.ai/docs/project/ad-studio);
  - Runway: "No watermarks" from Standard up — [Runway pricing](https://runway.com/pricing);
  - HeyGen: paid plans "Remove HeyGen branding" — [HeyGen pricing](https://www.heygen.com/pricing).

**Voice cloning**
- **ElevenLabs Prohibited Use Policy** (updated 9 Oct 2026) [VENDOR] — [ElevenLabs](https://elevenlabs.io/use-policy). It bans:
  - "Cloning, synthesizing, or impersonating the voice, identity, or likeness of any living individual" without "explicit and informed consent or other valid authorization";
  - voices of minors;
  - "creating deceptive advertisements, or falsely implying endorsement";
  - removing watermarks.
  - It requires AI disclosure where the law requires it or where omission "would materially mislead".

**Real-person likeness, legal side**
- FTC: using a celebrity avatar without permission violates the rule if consumers would think the celebrity gave the testimonial [REG-GUIDANCE] — [FTC Q&A](https://www.ftc.gov/business-guidance/resources/consumer-reviews-testimonials-rule-questions-answers).
- TikTok ads remove unauthorised likeness of public and private figures [PLATFORM] — [TikTok Ads policy](https://ads.tiktok.com/help/article/tiktok-ads-policy-misleading-and-false-content).
- ARPP: the Art. 50 label does not authorise using a real person's image or voice; prior authorisation and GDPR apply [SELF-REG] — [ARPP](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf).
- French Code pénal 226-8 (loi SREN 2024) [LAW, SECONDARY] — [donneespersonnelles.fr](https://donneespersonnelles.fr/deepfakes-cadre-juridique).
- NY and CA synthetic-performer laws apply only to performers "not recognizable as any identifiable natural performer". Recognisable digital replicas fall under separate right-of-publicity and digital-replica laws — [Cooley](https://www.cooley.com/news/insight/2026/2026-01-29-new-york-enacts-synthetic-performer-disclosure-law-for-advertisements-including-those-using-generative-ai); [Manatt](https://www.manatt.com/insights/newsletters/client-alert/california-joins-new-york-in-requiring-disclosure-of-synthetic-performers-in-advertising).

**Watermarks and provenance**
- The Gemini app embeds SynthID in all videos [VENDOR] — [Gemini](https://gemini.google/overview/video-generation/).
- Seedance 2.0 shipped with C2PA watermarks — [TNW](https://thenextweb.com/news/bytedance-seedance-2-5-ai-video-4k-30-seconds).
- From 2 Aug 2026, EU-market providers must machine-mark outputs (Art. 50(2)); legacy systems from 2 Dec 2026 — [Commission FAQ](https://digital-strategy.ec.europa.eu/en/faqs/transparency-obligations-under-article-50-ai-act).

**Music for ads**
- **TikTok**: "Businesses cannot use the general music library for commercial usage". The Commercial Music Library is free for organic brand posts and paid ads on TikTok only [PLATFORM] — [TikTok Business Help](https://ads.tiktok.com/help/article/commercial-music-library).
- **Meta Sound Collection**: "can be used for commercial purposes like ads", within Meta products only [PLATFORM] — [Instagram Help](https://help.instagram.com/ipad-app/402084904469945).
- **Suno** (terms revised 10 Aug 2026, effective 3 Sep 2026) [VENDOR] — [Suno terms](https://suno.com/terms):
  - free tier: "only use such Outputs for your lawful, personal and non-commercial purposes";
  - paid tiers: Suno "assigns to you all of its right, title and interest", but not for output "not … downloaded by you through an approved channel";
  - no warranty that copyright subsists.
- **Udio**: downloads disabled after the Oct 2025 UMG settlement; a licensed "walled garden" relaunch announced for 2026; current terms reportedly limit output to personal, non-commercial use [SECONDARY] — [Digital Music News, 31 Oct 2025](https://www.digitalmusicnews.com/2025/10/31/udio-downloads-disabled-umg-deal/).

### Inferences
- **A cross-posting workflow needs separate audio.** CML and Sound Collection are platform-bound, so an ad cut must use the CML track on TikTok and a Sound Collection track on Meta, or a royalty-free library licence covering paid social on all platforms. One audio bed cannot be reused across platforms.
- **Stock AI actors carry three risks for a brand whose identity rests on a distinctive mascot:** shared faces across advertisers, actors' later objections, and AUP limits on endorsements. The mascot avoids all three.

### Gaps
- The terms of service of HeyGen, Arcads, Kling and Dreamina/Seedance were not read for commercial-use or testimonial clauses.
- Whether Arcads, HeyGen, Creatify or MakeUGC exports carry C2PA (which would trigger automatic platform labels) is unconfirmed.
- No data or vendor indemnity found on generated faces resembling real people.
- The current Meta Sound Collection terms (2026 version) and Udio's current terms were not read.
- US state right-of-publicity, the Tennessee ELVIS Act and the federal NO FAKES Act status were not researched.

---

## 11. Baseline alternative: buying human UGC videos for an app in 2026 (cost, turnaround, rights)

### Takeaway
Human UGC for a 15–30 s vertical video typically costs about $100–300 in the US market (averages about $150–200) and €150–500 in France. Paid-ads usage rights cost extra (+25–100%), or are included on some platforms (Insense: perpetual digital rights). Turnaround is about 1–3 weeks. TikTok Spark Ads authorisation runs 7–365 days. Supply of Mandarin and especially Cantonese creators is thinly documented.

### Cited findings

**Platforms**
- **Billo** (page dated 1 Dec 2026) [VENDOR] — [Billo pricing](https://billo.app/pricing/):
  - videos "start at $99" for a 15 s video from a regular creator; extras (hooks, captions, partnership ads) cost more;
  - prepaid packs: $1,000 (10 videos), $2,500 ($2,800 balance), $5,000 ($5,700 balance); balance expires after 12 months;
  - usage-rights term and creator languages not stated.
- **Insense** [VENDOR] — [Insense pricing](https://insense.pro/pricing):
  - subscription required: Trial $650 for one month (auto-upgrades); Brand plan from $500/mo billed quarterly;
  - marketplace fee 20% / 10% / 7% depending on plan; creators paid separately, UGC "starts at $100 per video";
  - brands get **perpetual digital rights** (creators keep copyright);
  - TikTok Spark codes and Meta Partnership Ads supported;
  - applications in 1–3 business days, content in 7–10 business days, up to 3 revisions.
- **Collabstr 2026 data** (primary page returned 403) [SECONDARY] — [Collabstr blog](https://collabstr.com/blog/ugc-campaign); [Knowlify](https://knowlify.com/articles/ugc-creator-rates):
  - average UGC asking price $180, average paid $154, across 21,000+ collaborations;
  - campaigns with usage rights averaged $307 vs $221 without (2025 report).
- **Market rule of thumb** [SECONDARY]: most UGC videos under $500; average about $150–200 — [hoo.be](https://hoo.be/blog/ugc-creator-rates-2026).

**France** (all [VENDOR] agencies or platforms)
- Takema Studio — [Takema](https://takema-studio.com/marques/prix-video-ugc-en-france-le-guide-complet-pour-2026):
  - €150–320 per video, beginners €75–100;
  - paid-ads rights +30–100%; example: a €200 video plus 3 months of ad rights comes to €260–300.
- Plateya: €150–500 per 15–30 s vertical video — [Plateya](https://www.plateya.fr/blog/detail/couts-moyens-createur-ugc-2026-grille-tarifaire-plateya).
- Influee: paid-ads rights +25–40% for 6 months, +30–50% for 1 year — [Influee](https://influee.co/fr/blog/ugc-usage-rights).

**Ad-rights mechanics**
- **TikTok Spark Ads** [PLATFORM] — [TikTok Ads help](https://ads.tiktok.com/help/article/how-to-use-content-suite-to-create-and-launch-spark-ads); [Lindsey Gamble](https://www.lindseygamble.com/blog/tiktok-extends-options-for-the-ad-authorization-period):
  - authorisation periods of 7, 30, 60 or 365 days;
  - Content Suite video-level requests default to 365 days;
  - account-level authorisation lasts until the creator revokes it.
  - Spark ads fall under the organic AIGC disclosure rule, not the ads toggle (§4).
- **TikTok One (Creator Marketplace)**: "No minimum ad spend" per TikTok help snippet — [TikTok help](https://ads.tiktok.com/help/article/types-of-tiktok-one-solutions).
  - "TikTok One Pay" (Sep 2026) pays creators within 30 days — [Tubefilter, 29 Sep 2026](https://tubefilter.com/2026/09/29/tiktok-one-pay-creator-brand-deal-compensation).
  - Creators reportedly must be 18+ with 1,000+ followers [SECONDARY, unverified].

**Practitioner comparison** [SINGLE]
- Five human creator videos cost $2,500 and took three weeks, vs $100 and two hours for five AI variants — [RevenueCat](https://www.revenuecat.com/blog/growth/ad-generated-ads-ugc).

**Taiwan / Hong Kong**
- Starngage has a 2026 Taiwan creator-rate guide (figures not extracted) — [Starngage](https://starngage.com/plus/is/blog/taiwan-creator-rates-by-platform-instagram-tiktok-and-youtube).
- Collabstr lists 24 Taiwan creators — [Collabstr](https://collabstr.com/top-influencers/in/taiwan).
- Fiverr has Chinese-speaking UGC gigs — [Fiverr](https://fiverr.com/mxuann_c/chinese-speaking-ugc-creator).
- Taiwan began requiring influencers to report social-media income for tax in 2026 — [TaiwanPlus, May 2026](https://www.taiwanplus.com/news/taiwan-news/economy/260501015/influencers-in-taiwan-now-required-to-report-social-media-earnings-for-tax).

### Inferences
- **A minimal human-UGC test budget.** For example, five videos with ad rights is roughly $500–1,500 in the US/UK and €750–2,000 in France, plus platform subscriptions (Insense) or packs (Billo). That is one to two orders of magnitude above AI render costs, but carries no AI-disclosure penalty and no fake-testimonial exposure: a real user's genuine opinion, with the commercial relationship disclosed.
- **Influencer-law labels still apply.** Human creators in France must label commercial intent (« publicité » / « collaboration commerciale », loi 2023-451 Art. 5-2) and add « Images virtuelles » if they include AI faces — [ordinance translation](https://technical-regulation-information-system.ec.europa.eu/en/notification/26042/text/F/EN).

### Gaps
- No verified pricing for Fiverr, Upwork, JoinBrands or Backstage.
- No Taiwan figures extracted; nothing on Hong Kong or Cantonese UGC rates or supply.
- Billo's licensing term and language pools are unconfirmed.
- No official TikTok One fee schedule.
- The Collabstr primary report was unreadable (403).
- The default duration of Meta Partnership Ads permissions was not documented.
