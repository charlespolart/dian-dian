# Publishing and scheduling a daily short-video and slideshow flow (TikTok, Instagram, YouTube Shorts, Pinterest), December 2026

Research date: 13 December 2026. Labels used below: **[platform doc]** official help centre or developer page; **[platform statement]** platform blog or newsroom; **[third-party]** independent or vendor guide; **[vendor]** a tool selling the thing it describes; **[practitioner]** founder or creator anecdote; **[earlier round]** a fact already gathered in this project's earlier notes (`docs/research/notes/Canaux et concepts de publicité vidéo/`), re-cited with its original source.

Session limitation, for the report writer: the shared web-search budget ran out partway through this session, so several points (TikTok hashtag limit, DSA trade-name question, YouTube Promote, Meta Business Suite specifics, Publer/Hootsuite/SocialBee prices, deleting/reposting evidence) could not be searched and are listed as gaps. Most TikTok help-centre pages are rendered by JavaScript and could not be fetched; their wording below comes from search-result extracts of those pages, marked as such.

## 1. Account set-up (TikTok Business vs personal, business verification, Instagram professional, YouTube, per-language accounts, region and VPN)

### Takeaway
A TikTok **Business** account is the right container for an app brand: it is required for Spark Ads from one's own account and is the account type TikTok expects for brand content, at the cost of being limited to the Commercial Music Library. TikTok's own help text says a clickable website link needs **1,000 followers or a Verified Business Account**, which third-party guides contradict ("no minimum for business accounts"); plan for business verification (a government business-registration document) or for no bio link at launch. TikTok distributes by the account's **registered** country, with language and country settings officially low-weight; no official source supports VPN or SIM tricks.

### Cited Findings

**TikTok account types**
- TikTok help text (search-result extract of the official page): "You can add a link to a website on your TikTok profile if you have at least 1,000 followers, or if you have a Verified Business Account". The account-type page says "Business Accounts can post a website link on their profile to promote a website." TikTok also advises "against switching back and forth from a Business to a Personal Account." [platform doc, via search extract] — [TikTok Support, linking/profile](https://support.tiktok.com/en/getting-started/setting-up-your-profile/linking-another-social-media-account); [TikTok Support, switching account type](https://support.tiktok.com/en/using-tiktok/growing-your-audience/switching-to-a-creator-or-business-account)
- Conflicting third-party guides: Hootsuite (19 May 2026) says business accounts have no follower minimum for the website link and personal accounts need 1,000 [third-party] — [Hootsuite](https://blog.hootsuite.com/tiktok-business-vs-personal); Stan (updated 16 Sep 2026) says "business accounts can bypass this requirement entirely", without citing TikTok [third-party] — [Stan](https://stan.store/blog/tiktok-link-bio-requirements-2026-guide/). Guides dated October 2026 (Technobezz, Lilach Bullock) are reported to say a plain business account does not bypass the threshold and that a Verified Business Account is needed (seen in search summaries only; Technobezz returned 403) — [Technobezz](https://www.technobezz.com/how-to-add-a-link-to-your-tiktok-bio); [Lilach Bullock](https://www.lilachbullock.com/how-to-add-a-link-to-your-tiktok-bio/)
- Business registration on the web: TikTok's one-pager describes registering the business in the Web Business Suite settings, then "Head to the profile page and click on the Edit Profile button. Click on Website to add your link and hit Save" [platform doc, via search extract] — [TikTok Business registration one-pager (PDF)](https://ads.tiktok.com/business/library/TTBA_Registration_one_pager_final_ver.pdf)
- Business verification documents: "a valid business license that matches the region where the business operates. Additional documents may be required depending on your country"; started from Settings and privacy → Account → Business verification [platform doc, via search extract] — [TikTok Ads Help, verify a Business Account](https://ads.tiktok.com/help/article/how-to-register-a-business-account). TikTok's developer verification page lists accepted documents: business licences, certificates of incorporation or registration, commercial-registry extracts and tax-registration certificates, issued by the government authority of the country of registration; plus a representative's photo ID [platform doc, via search extract] — [TikTok for Developers, verify your business](https://developers.tiktok.com/doc/verify-your-business). No source found on how a French sole trader (micro-entrepreneur) is treated.
- Music: Business accounts "are limited to Commercial Sounds only" [third-party] — [Hootsuite, May 2026](https://blog.hootsuite.com/tiktok-business-vs-personal). TikTok: "If you use our General Music Library through a personal account to promote your business, you are at risk of copyright infringement"; the Commercial Music Library holds about 1M tracks [platform statement, earlier round] — [TikTok Business blog](https://ads.tiktok.com/business/en-US/blog/audio-library-royalty-free-music)
- Analytics: personal/creator analytics "cannot be exported"; business accounts can download reports [third-party] — [Hootsuite, May 2026](https://blog.hootsuite.com/tiktok-business-vs-personal)
- Reach: "TikTok has not confirmed that Business accounts receive lower organic reach than Personal accounts"; "Some users report lower organic reach after switching", possibly via the restricted sound library [third-party] — [Hootsuite, May 2026](https://blog.hootsuite.com/tiktok-business-vs-personal)
- Spark Ads from one's own account require the account to be upgraded to a Business Account (identity option "Use account owned by you"; page updated April 2026) [platform doc, earlier round] — [TikTok Ads Help, Identity](https://ads.tiktok.com/help/article/identity?lang=en)
- From January 2026 all new TikTok ad campaigns must be linked to a TikTok account (Custom Identity phased out); TikTok recommends a Business account with "Show through ads only" for ad-only posts [platform doc, earlier round] — [TikTok Ads Help, Custom Identity](https://ads.tiktok.com/help/article/about-changes-coming-to-custom-identity)
- Promote is open to both personal and business accounts (18+) [third-party] — [TokConnect, 8 Oct 2026](https://tokconnect.com/guides/does-tiktok-promote-work/); [Sprout Social, Sep 2025](https://sproutsocial.com/insights/tiktok-promotion/)

**Instagram**
- API publishing works for Instagram **professional** accounts; with "Instagram Login" (graph.instagram.com, `instagram_business_content_publish`) no Facebook Page is required; the Facebook Login path uses a Page token, and a Page with Page Publishing Authorization pending "cannot be published to until PPA has been completed" [platform doc] — [Meta, Content publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing)
- Native in-app scheduling needs a professional (creator or business) account [third-party, Oct 2024] — [Buffer](https://buffer.com/resources/how-to-schedule-instagram-posts/)
- Third-party automatic publishing works for business and creator accounts; personal profiles only get reminder notifications [vendor, Buffer pricing page, Nov 2025] — [Buffer pricing](https://buffer.com/pricing)
- A Facebook Page is required to advertise on Meta, except that a business can create Instagram ads without a Page or ad account "only when boosting an Instagram post for the first time" [platform doc, earlier round] — [Instagram Help](https://help.instagram.com/iphone-app/1338916436473267)

**Region, language, VPN, SIM**
- TikTok's own description of ranking factors: user interactions; video information ("captions, sounds, and hashtags"); device and account settings ("your language preference, country setting, and device type"), which carry "lower weight in the recommendation system relative to other data points"; "neither follower count nor whether the account has had previous high-performing videos are direct factors" (18 Jun 2020, still TikTok's main public statement) [platform statement] — [TikTok Newsroom](https://newsroom.tiktok.com/en-us/how-tiktok-recommends-videos-for-you)
- "TikTok uses the location registered in your account to apply its algorithm"; "Your IP or physical location at the time of publishing is not used"; a US-registered account posting from Spain is treated as US; API posting cannot add a visible location [vendor help page, updated ~May 2026] — [Metricool Help](https://help.metricool.com/en/article/how-location-works-on-tiktok-when-publishing-with-metricool-tlq8xn/)
- Vendor and VPN-seller claims (unverified, commercially motivated): account country cannot be changed directly; a foreign SIM "may" be taken into account over time; low-quality VPNs risk a "shadowban"; changing region alone is "rarely enough" (search-result summary of NordVPN, CyberGhost, dev.to, Medium) — [NordVPN](https://nordvpn.com/blog/how-to-change-location-on-tiktok/); [dev.to](https://dev.to/vietnam/does-changing-your-tiktok-region-help-videos-reach-the-right-country-1lep)
- A successful indie (Flowfy, Spain) runs a second phone with an always-on VPN for other countries and says this "makes virality harder" [practitioner, earlier round] — [Tap & Swipe, Jun 2026](https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows)
- Flowfy's hit rate once a format works: about 1 in 6 posts in Spain vs 1 in 30–35 in the US [practitioner, earlier round] — [Tap & Swipe](https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows)

**YouTube**
- Shorts: vertical, up to 3 minutes, max 1080p [platform doc] — [YouTube Help, upload Shorts](https://support.google.com/youtube/answer/10059070?hl=en)
- Channel profile can show up to 14 links; clickable links in long-form descriptions require "advanced features" [platform doc] — [YouTube Help, sharing links](https://support.google.com/youtube/answer/13748639?hl=en)

### Inferences
- TikTok: create the account directly as Business (avoid switching back and forth), with region set by the phone at sign-up. If the bio link matters on day one, start business verification immediately; for a French sole trader the closest documents are the INSEE/SIRENE registration notice or the RNE extract (not confirmed by TikTok for this case). Until then, the link can live in the Instagram/YouTube/Pinterest profiles and in pinned comments.
- Because TikTok keys distribution to the registered region, an account registered from France will be seeded in France first; English captions and on-screen text are the legitimate lever toward US/UK viewers. Paid Promote/Spark with country targeting is the only documented way to force US/UK impressions.
- One English-first account per platform is the defensible baseline; nothing found justifies separate FR accounts before the English account works.

### Gaps
- No official TikTok page found (or fetchable) on VPN use or on SIM/IP as distribution signals; TikTok's support pages could not be rendered.
- No evidence found, for or against, on separate per-language accounts.
- Username and bio best practice for an app brand: not researched (search budget exhausted).
- Instagram business vs creator account differences in late 2026 (music, insights): not verified.
- YouTube channel set-up specifics (brand account, handle) not researched.

## 2. New-account behaviour: warm-up, first test audience, view plateaus, judging and reposting, posting times

### Takeaway
The platforms document only that new **viewers** get a generic feed and that follower count is not a direct ranking factor; "warm-up", "200-view jail" and "test batches" are practitioner beliefs. Practitioners report most new-account videos stalling at 0–100 views and use roughly two weeks of format testing; Instagram Trial Reels give a documented non-follower test with insights after about 24 h.

### Cited Findings
- TikTok: new users who skip interest selection get "a generalized feed of popular videos"; follower count and past hits "are not direct factors" (2020) [platform statement] — [TikTok Newsroom](https://newsroom.tiktok.com/en-us/how-tiktok-recommends-videos-for-you)
- "Most videos get stuck on 0 to 100 views" (Jun 2025) [practitioner, earlier round] — [Growth Therapist](https://growththerapist.substack.com/p/the-1-tiktok-virality-hack)
- Warm-up plan: each new account gets "a 2-week warm-up with no selling", then 1 post/day from day 3, 2/day in week 2; "you warm them up first, or you get throttled" — a plan with no published outcome (12 Jul 2026) [practitioner, earlier round] — [Building While Black](https://buildingwhileblack.substack.com/p/the-tiktok-slideshow-marketing-experiment)
- Flowfy tests 5–6 formats in the first two weeks and treats a post passing 15,000 views as a signal (Jun 2026) [practitioner, earlier round] — [Tap & Swipe](https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows)
- Older baseline: about 200 targeted viewers per TikTok video and about 1% downloads (Jun 2024) [practitioner, earlier round] — [Adam Lyttle](https://adamlyttleapps.substack.com/p/free-growth-hacks-to-boost-your-app)
- Instagram Trial Reels (launched 10 Dec 2024): shown only to non-followers, not on the grid; insights after about 24 h; can be shared to followers after 72 h [platform statement, earlier round] — [Meta Newsroom](https://about.fb.com/news/2024/12/trial-reels-try-content-non-followers-first-see-what-perfo/). Through the API, trial reels "are only shared to non-followers", with graduation `MANUAL` or `SS_PERFORMANCE` (automatic on performance) [platform doc] — [Meta, Content publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing)
- Posting time: Buffer cites a 7.1-million-post study for best TikTok posting times and argues that posting when the audience is active and replying to early comments matter more than the posting tool (17 Nov 2026) [vendor] — [Buffer](https://buffer.com/resources/how-to-schedule-tiktok-posts/)
- TikTok Promote (paid) "doesn't impact the number of views that you get on your other, non-promoted videos" (TikTok help quoted by a third party, checked Oct 2026) [platform doc via third-party] — [TokConnect](https://tokconnect.com/guides/does-tiktok-promote-work/)

### Inferences
- A brand-new account posting daily from 20 December can treat the first 10–14 posts as the "format test" practitioners describe; judging single posts before about 48 h (TikTok) or 24 h (Trial Reels insights) is premature.
- Light "warm-up" browsing in the niche before the first post costs little and cannot hurt, but nothing official says it changes distribution.

### Gaps
- No platform documentation of a 200–300-view plateau or of "first test batch" sizes.
- No evidence found on deleting and re-uploading underperformers (risk of duplicate-content flags or benefit); not searchable after the budget ran out.
- Best posting times for US/UK audiences from a France-based account: Buffer's study figures were not extracted.

## 3. Publishing routes compared: by hand, native schedulers, third-party schedulers

### Takeaway
Every platform has a free native scheduler (TikTok Studio on the web, Instagram in-app, YouTube Studio, Pinterest), but each needs one upload per post. Third-party schedulers cost about $5–40/month and let the Mac-side agent queue everything; the main TikTok caveats are photo-carousel limits (Buffer: 10 images), automatic publishing restricted to business profiles on some tools, and sounds that only the app can add. No platform states, and no controlled test shows, that scheduled or API posts get less reach; the only counter-claim is one founder's fear of "over-automation" detection.

### Cited Findings

**TikTok Studio (native)**
- TikTok Studio on the web (www.tiktok.com/tiktokstudio) lets users "Upload, schedule, and edit posts" and view analytics [platform doc, via search extract] — [TikTok Support, TikTok Studio](https://support.tiktok.com/en/using-tiktok/creating-videos/tiktok-studio)
- Scheduling window conflicts. Buffer (17 Nov 2026): 15 minutes to 30 days ahead, any account, no follower minimum (the old 10,000-follower rule "no longer applies"); scheduling in the TikTok Studio mobile app too; photo posts can be scheduled like videos, up to 35 photos; scheduled posts cannot be edited (delete and re-upload); business accounts limited to commercial sounds [vendor] — [Buffer](https://buffer.com/resources/how-to-schedule-tiktok-posts/). Sked (13 Oct 2026): "15 minutes to 10 days ahead" per TikTok's announcement; photo carousels "Not documented by TikTok; check in TikTok Studio" [vendor] — [Sked Social](https://skedsocial.com/blog/schedule-tiktok-photo-carousels.md). Hootsuite (May 2026): personal accounts limited to a "10-day posting window" [third-party] — [Hootsuite](https://blog.hootsuite.com/tiktok-business-vs-personal)

**Instagram native**
- Only feed posts (images and Reels) can be scheduled natively, not Stories; Instagram documentation said 75 days but the author could not go beyond 28 days (Oct 2024) [third-party] — [Buffer](https://buffer.com/resources/how-to-schedule-instagram-posts/)

**YouTube native and API scheduling**
- API: `status.publishAt` schedules publication; "It can be set only if the video's privacy status is `private` and the video has never been published" [platform doc] — [YouTube Data API, videos resource](https://developers.google.com/youtube/v3/docs/videos)

**Pinterest native**
- "You can schedule a Pin up to 30 days in advance", from the web (business account, Create Pin) or the app; the page as read says up to 10 Pins can be scheduled at once (number as extracted, worth checking) and refers to "standard Pins", though its steps mention selecting "an image or video" [platform doc] — [Pinterest Help, schedule Pins](https://help.pinterest.com/en/business/article/schedule-pins)

**Third-party schedulers (prices as read on 13 Dec 2026)**

| Tool | Price | Limits relevant here | TikTok specifics | API / automation |
|---|---|---|---|---|
| Buffer | Free: 3 channels, 10 scheduled posts per channel; Essentials **$5 per channel/month** ($60/yr); Team $10 per channel/month (page "last updated in November 2025") | TikTok, Instagram, YouTube Shorts, Pinterest supported | TikTok auto-publishing "for business profiles"; photo posts up to **10 images** (TikTok allows 35), web app only, JPG/WebP ≤1080×1920; "Notify Me" mode to finish in the app (trending sounds) | API on all plans: 1,000 requests/channel/month free; 30,000/month Essentials |
| Metricool | Free: 1 brand, 20 posts/month, 30 days of analytics; Starter from **€16/month annual (€20 monthly)**, up to 5 brands; Advanced from €43 annual / €54 monthly; ex-VAT | Free plan covers Instagram, TikTok, YouTube, Pinterest | TikTok carousels up to 35 images, JPEG/WebP ≤20 MB; auto-publish toggle; Top-100 trending audio by country for business accounts (Jan 2026 article) | API (Zapier, Make) on Advanced only |
| Later | Starter **$18.75/month billed yearly** (8 profiles, 30 posts per profile/month); Growth $37.50 (180 posts); Scale $82.50; taxes extra | All four platforms; Pinterest analytics 3 months max | TikTok auto-publish; carousel support not stated | not stated |
| Post Bridge | Marketer **$39/month** (15 accounts, unlimited posts, 7-day trial); Operator $99 | All four platforms; carousels and reels | not stated (photo carousels, drafts) | "API included"; "Bulk video scheduling" |
| Postiz | Standard **$29/month** ($23 annual), 5 channels, unlimited posts; Team $39; Pro $49; Ultimate $99 | Instagram, YouTube, Pinterest, TikTok | carousel support not stated | "Every plan includes the MCP server, CLI and API"; open source, self-hosting possible (needs own platform app approvals) |

Sources: [Buffer pricing](https://buffer.com/pricing); [Buffer TikTok guide, Nov 2026](https://buffer.com/resources/how-to-schedule-tiktok-posts/); [Metricool pricing](https://metricool.com/pricing/); [Metricool TikTok carousels, Jan 2026](https://metricool.com/tiktok-carousels); [Later pricing](https://later.com/pricing/); [Post Bridge pricing](https://www.post-bridge.com/pricing); [Postiz pricing](https://postiz.com/pricing) [vendor pages]

- Third-party TikTok photo posts work only when the tool "publishes photo posts through TikTok's API"; in inbox (draft) mode the owner finishes in the app, "TikTok allows at most five pending inbox shares in any 24 hours", inbox carousels need sound added by hand, and images exported as a video become "a timed video that nobody can swipe" [vendor, citing TikTok docs, Oct 2026] — [Sked Social](https://skedsocial.com/blog/schedule-tiktok-photo-carousels.md)
- Third-party Instagram publishing covers feed images, carousels, Reels and Stories; notification mode lets the user add stickers and trending music in the app [vendor, Oct 2024] — [Buffer](https://buffer.com/resources/how-to-schedule-instagram-posts/)

**Reach of scheduled or API posts**
- Buffer: TikTok has not said scheduling affects reach and the author has "not seen evidence that it does" (Nov 2026) [vendor, interested party] — [Buffer](https://buffer.com/resources/how-to-schedule-tiktok-posts/)
- Counter-claim: Flowfy's founder avoids API auto-posting because "TikTok can detect over-automation", edits in the native editor and types text in the native font (Jun 2026) [practitioner, earlier round] — [Tap & Swipe](https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows)
- One developer automated TikTok slideshows at 3 posts/day for a month via a scheduler and reported just over 100 downloads (seen in an earlier round via a search summary) [vendor blog] — [Postiz blog](https://postiz.com/blog/automate-tiktok-slideshow-marketing-ai-agents-postiz)

**Moving files from the Mac to the phone (by-hand route)**
- No source was gathered; see Gaps.

### Inferences
- For this case, a scheduler with an API (Buffer at about $20/month for 4 channels, Postiz at $23–29, Post Bridge at $39) lets the coding agent push the prepared files, captions and times directly, so daily human time drops to checking and replying. Metricool Starter (about €16–20/month) is the cheapest with full TikTok carousels (35 images) but its API needs the €43+ Advanced plan.
- TikTok slideshows: if music matters, either post them by hand in the app (CML sound picked natively) or use Metricool/TikTok-API "auto music"; Buffer's 10-image cap is irrelevant for 4–8-slide carousels.
- TikTok Studio on the Mac is the zero-cost middle route: drag the week's files in one sitting; but its window (10 or 30 days) and photo-post support must be checked in the account itself.
- By-hand posting from the phone stays the safest for TikTok trends and native text, at the cost of daily minutes (section 9).

### Gaps
- Publer, Hootsuite, SocialBee 2026 prices and TikTok carousel support: not retrieved (Publer page redirect loop; search budget exhausted).
- Whether Buffer's, Post Bridge's and Postiz's APIs can create TikTok photo carousels and Instagram trial reels: not stated on their pages.
- Meta Business Suite planner specifics (Reels, carousels, trial reels, music) for late 2026: not retrieved.
- No controlled test comparing reach of native vs scheduled vs API posts on any platform.
- AirDrop / iCloud Photos / TikTok drafts workflow for moving files to the phone: not researched (practical, low-risk).

## 4. Official APIs for direct posting from scripts

### Takeaway
**YouTube** is now the easiest: since 2 November 2026 uploads from unverified API projects are no longer forced private, and uploads have their own quota bucket (default 100 per day per project). **Instagram's** Graph API publishes Reels, carousels and even trial reels to one's own professional account. **TikTok** is the hard one: without an audit, Direct Post is private-only, and TikTok's audit rules reject "a utility tool for uploading content to accounts that you or your team manage", so a solo developer's own script will not get public posting; inbox/draft mode (finish in the app) or an audited third-party tool are the realistic routes. **Pinterest** Trial access creates sandbox Pins visible only to their creator; Standard access needs a demo video and reviews reported at 2–4+ weeks, too slow for 20 December.

### Cited Findings

**TikTok Content Posting API**
- Direct Post needs the `video.publish` scope; "All content posted by unaudited clients will be restricted to private viewing mode"; photos are supported via `/v2/post/publish/content/init/`, photo URLs from a verified domain or URL prefix (`PULL_FROM_URL`) [platform doc] — [TikTok for Developers, Direct Post get started](https://developers.tiktok.com/doc/content-posting-api-get-started)
- Unaudited clients: only `SELF_ONLY`; "Unaudited API Clients can allow up to 5 users to post in a 24 hour window"; to make content public later the owner must make the account public and change each post's privacy to "Everyone"; all clients share a per-creator cap of "typically" about 15 Direct Posts per day [platform doc] — [TikTok, Content Sharing Guidelines](https://developers.tiktok.com/doc/content-sharing-guidelines)
- Audit intent: clients "must not be limited to test applications and should be intended for a wide audience"; rejected example: "a utility tool for uploading content to accounts that you or your team manage"; required UI: creator nickname, privacy chosen manually with "no default value", interaction toggles off by default, commercial-content disclosure, Music Usage Confirmation, preview, express consent [platform doc] — [TikTok, Content Sharing Guidelines](https://developers.tiktok.com/doc/content-sharing-guidelines)
- Upload (draft/inbox) mode: `video.upload` scope; `/v2/post/publish/inbox/video/init/`; users "must click on inbox notifications to continue the editing flow in TikTok"; photos supported with `post_mode: MEDIA_UPLOAD`; the page does not say whether an audit is needed [platform doc] — [TikTok, Upload get started](https://developers.tiktok.com/doc/content-posting-api-get-started-upload-content)
- Inbox mode: at most five pending inbox shares per 24 h; needs TikTok app 31.8+; photo posts up to 35 images, JPEG/WebP, max 1080p, 20 MB each; photo title up to 90 characters, description up to 4,000 (UTF-16 units) [vendor citing TikTok docs, Oct 2026] — [Sked Social](https://skedsocial.com/blog/schedule-tiktok-photo-carousels.md)
- Direct Post fields: caption `title` max "2200 in UTF-16 runes"; `video_cover_timestamp_ms` (else first frame); `brand_organic_toggle` for promoting one's own business; `is_aigc` labels the post "Creator labeled as AI-generated"; "Each user access_token is limited to 6 requests per minute" [platform doc] — [TikTok, Direct Post reference](https://developers.tiktok.com/doc/content-posting-api-reference-direct-post)
- No EU-specific restriction is stated on the get-started page [platform doc] — [TikTok for Developers](https://developers.tiktok.com/doc/content-posting-api-get-started)

**Instagram Graph API (content publishing)**
- Supports images (JPEG only), videos, Reels (`media_type=REELS`), carousels mixing images and videos (up to 20 items), Stories; shopping tags and filters not supported [platform doc] — [Meta, Content publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing)
- Rate limit conflict inside Meta's own page: "limited to 100 API-published posts within a 24-hour moving period" vs "50 published posts within a 24-hour period" in the carousel section [platform doc] — [Meta, Content publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing)
- Container parameters: caption "Maximum 2200 characters, 30 hashtags, and 20 @ tags"; `cover_url` (Reels-tab cover; overrides `thumb_offset`); `share_to_feed`; `collaborators` up to 3; `audio_name` (rename once); `trial_params` (Reels only, `MANUAL` or `SS_PERFORMANCE`); `alt_text` up to 1,000 characters for images only (added 24 Mar 2025); `is_ai_generated` self-disclosure; Reels 3 s–15 min, 300 MB max, 9:16 recommended; "Reels cannot appear in carousels" [platform doc] — [Meta, IG User Media reference](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media)
- 3 Dec 2025 API update: Trial Reels creation in the publishing API, a media-deleting endpoint, Reels skip-rate and repost metrics, collab-invite endpoints [platform statement] — [Meta for Developers blog](https://developers.facebook.com/blog/post/2025/12/03/instragram-api-updates/)

**YouTube Data API**
- `videos.insert` "uses the dedicated Video Uploads quota bucket", "default limits of 100 uploads per day and 100 per minute per project", 1 unit per call [platform doc] — [YouTube Data API, videos.insert](https://developers.google.com/youtube/v3/docs/videos/insert)
- Revision history: 1 Jun 2026, `videos.insert` and `search.list` moved to their own quota buckets; **2 Nov 2026, videos from unverified projects are "no longer restricted to private viewing mode"**, reversing the 28 Jul 2020 policy; 3 Nov 2026, `thumbnails.set` supports custom thumbnails for Shorts after processing; 16 Nov 2026, a video counts as not declared free of paid product placement if `hasPaidProductPlacement` is unset; 27 Aug 2026, Shorts views counted from playback start like other formats [platform doc] — [YouTube Data API revision history](https://developers.google.com/youtube/v3/revision_history)
- `status.containsSyntheticMedia` lets the owner disclose realistic altered or synthetic content at upload [platform doc] — [YouTube Data API, videos resource](https://developers.google.com/youtube/v3/docs/videos)
- Mid-2026 third-party guides still describe the private lock, so older tutorials are out of date [third-party] — [Codewords](https://www.codewords.ai/blog/automatic-youtube-uploader.md)

**Pinterest API v5**
- "all Pins and Boards created with Trial access are only visible to their creator as Sandbox entities"; Standard access needs "a video recording of your app completing an action using the Pinterest API" showing the OAuth flow; even a single-user app must provide it; terminal or Postman recordings accepted [platform doc] — [Pinterest Developers, access tiers](https://developers.pinterest.com/docs/key-concepts/access-tiers/)
- Developer-forum reports of Standard upgrades pending "2+ weeks", "26 days", and "since Nov 5" (2026 threads) [practitioner] — [Pinterest community, 26 days](https://community.pinterest.biz/t/upgrade-to-standard-access-pending-26-days-what-is-the-current-review-time/50445.md); [Pinterest community, pending since Nov 5](https://community.pinterest.biz/t/standard-access-upgrade-pending-since-nov-5-app-id-1634913/53383.md)
- Video Pins via API: register a media upload, upload the file, poll status, create the Pin with the media ID and a cover image; a third party says video Pins cannot be created in the sandbox (search-result summary) [platform doc + third-party] — [Pinterest media API (generated client docs)](https://github.com/pinterest/pinterest-python-generated-api-client/blob/main/docs/MediaApi.md); [Upload-Post guide](https://www.upload-post.com/pinterest-api/)

### Inferences
- Realistic for one developer by 20 December: YouTube API (now public uploads, scheduled via `publishAt`, Shorts thumbnails via API) and Instagram Graph API on his own professional account, including trial reels with automatic graduation. Not realistic: an audited TikTok Direct Post client (his use case is the rejected example) and Pinterest Standard access in under two weeks.
- TikTok via his own unaudited app gives two semi-automatic options: (a) inbox/draft upload, then finish in the app (max 5 pending per day, enough for 1 post/day); (b) private Direct Post, then flip each post to "Everyone" by hand. Whether (b) loses distribution compared with a post published public is unknown.
- For TikTok and Pinterest, an already-audited third-party tool (Buffer, Metricool, Later, Post Bridge, hosted Postiz) is the only fully automatic public route.

### Gaps
- Meta app review needs for a developer publishing only to his own account (development mode vs Advanced Access) were not verified in this session.
- Google OAuth "Testing" publishing status (refresh tokens reportedly expiring after 7 days) was not verified; it would affect an unattended YouTube uploader.
- TikTok: whether upload (inbox) mode needs an audit, and whether a post flipped from private to public is distributed normally: undocumented.
- Pinterest: whether native scheduling and API both support video Pins with destination links, verified end to end: not confirmed.

## 5. Captions, discovery and linking to the app

### Takeaway
Caption room is large everywhere (TikTok 2,200–4,000 characters, Instagram 2,200), but Instagram has capped hashtags at **5** since December 2025 and says fewer, targeted tags work better; TikTok officially reads captions, sounds and hashtags as content signals. Clickable links are scarce: TikTok bio (gated), Instagram bio, Pinterest Pin destinations; YouTube Shorts descriptions and comments are **non-clickable**, and the Shorts "related video" link can only point to one's own YouTube content.

### Cited Findings
- Instagram caps hashtags at five per post and Reel, rolled out "gradually" (announced 18 Dec 2025; earlier tests at three); Instagram: "using fewer (up to 5) more targeted hashtags, rather than many generic ones" can improve performance; Mosseri (2025): hashtags "don't improve visibility" but help "let people know what a post is about" [third-party reporting platform statements] — [Social Media Today](https://www.socialmediatoday.com/news/instagram-implements-new-limits-on-hashtag-use/808309/)
- Conflict: Meta's API reference still states "Maximum 2200 characters, 30 hashtags" for captions [platform doc] — [Meta, IG User Media](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media)
- TikTok uses "captions, sounds, and hashtags" as video-information signals [platform statement, 2020] — [TikTok Newsroom](https://newsroom.tiktok.com/en-us/how-tiktok-recommends-videos-for-you)
- TikTok caption limits: video caption 2,200 UTF-16 runes via API [platform doc] — [TikTok Direct Post reference](https://developers.tiktok.com/doc/content-posting-api-reference-direct-post); photo posts: title 90, description 4,000 [vendor citing TikTok docs] — [Sked Social](https://skedsocial.com/blog/schedule-tiktok-photo-carousels.md)
- Covers: TikTok API cover = a chosen frame (`video_cover_timestamp_ms`) [platform doc] — [TikTok Direct Post reference](https://developers.tiktok.com/doc/content-posting-api-reference-direct-post); Instagram `cover_url` image for the Reels tab [platform doc] — [Meta, IG User Media](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media); YouTube Shorts custom thumbnails via API since 3 Nov 2026 [platform doc] — [YouTube revision history](https://developers.google.com/youtube/v3/revision_history)
- Alt text: Instagram API images only, up to 1,000 characters [platform doc] — [Meta, IG User Media](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media)
- YouTube: "To reduce spam and scam attempts, URLs placed in YouTube Shorts comments and Shorts descriptions are non-clickable"; clickable: channel profile links (up to 14), the "Related Videos in Shorts" link, end screens, long-form descriptions (with advanced features) [platform doc] — [YouTube Help, sharing links](https://support.google.com/youtube/answer/13748639?hl=en). Related video points to one's own channel content (latest live, long-form, other Shorts) [platform doc, via search extract] — [YouTube Help, related video](https://support.google.com/youtube/answer/14075157?hl=en). A brand-site link on a Short exists only for "a reported brand deal campaign" and "must directly lead to the website of the brand you are partnered with" [platform doc] — [YouTube Help, brand link](https://support.google.com/youtube/answer/16722303?hl=en)
- A third-party source says the Shorts related-video link cannot be set through the public API (search-result summary) [third-party] — [Opus help](https://help.opus.pro/docs/article/link-shorts-to-original-video.md)
- TikTok bio link gating: see section 1.

### Inferences
- Write captions as searchable sentences in English ("mood tracker", "year in pixels", "habit tracker", "journaling") with 3–5 specific hashtags on every platform; keep on-screen text readable since TikTok search is built on video information.
- With Shorts links non-clickable, the YouTube channel profile link (to the UTM landing page) and a pinned comment pointing to it are the only paths from Shorts.
- Pinterest is the only one of the four where each post can carry its own clickable destination, so UTM-tagged landing-page links per Pin are worth setting.

### Gaps
- TikTok hashtag limit in late 2026 (reports of a five-hashtag cap) could not be checked.
- TikTok app-download anchors or "Mini" links for non-advertisers: not researched.
- Instagram link rules in late 2026 (bio link count, any limits for non-Meta-Verified accounts, link stickers): not verified.
- Pinterest Pin destination-link rules for video Pins: not verified.
- Whether TikTok indexes on-screen text and auto-captions for search: no official 2026 source gathered.
- TikTok pinned posts, playlists/series rules: only a series help-page title was seen ([TikTok Support, series](https://support.tiktok.com/en/business-and-creator/tiktok-series/create-and-manage-series)); content not read.

## 6. Reading results without an SDK

### Takeaway
Instagram is the best documented: Reels insights include a **skip rate** (share of views skipped within the first 3 seconds, the hook metric) and a retention chart, both also in the API since December 2025. TikTok Business accounts can export analytics (personal accounts cannot). YouTube aligned Shorts view counting with other formats in August 2026. Practitioners judge winners by view thresholds (e.g. 15,000 views) rather than by any platform benchmark.

### Cited Findings
- Instagram Reels Skip Rate: "The percentage of views where viewers skip a Reel within the first 3 seconds", added to the API in December 2025 along with repost counts and ad-driven profile visits [platform statement] — [Meta for Developers blog, 3 Dec 2025](https://developers.facebook.com/blog/post/2025/12/03/instragram-api-updates/)
- Skip rate replaces "view rate" (viewers past 3 s); the retention chart plots the percentage still watching across the video; "there is no official Instagram source (so far)" for a good skip-rate value (4 Feb 2026) [vendor] — [Metricool](https://metricool.com/instagram-reel-analytics/)
- Trial Reels insights arrive after about 24 h [platform statement, earlier round] — [Meta Newsroom](https://about.fb.com/news/2024/12/trial-reels-try-content-non-followers-first-see-what-perfo/)
- TikTok analytics live in TikTok Studio (web and app) [platform doc, via search extract] — [TikTok Support, TikTok Studio](https://support.tiktok.com/en/using-tiktok/creating-videos/tiktok-studio); business accounts can download reports, personal account data "cannot be exported" [third-party] — [Hootsuite, May 2026](https://blog.hootsuite.com/tiktok-business-vs-personal)
- YouTube: from 27 Aug 2026 Shorts public views count "the moment a video begins to play", with creator earnings still tied to "Engaged Shorts views"; co-views added 16 Nov 2026 [platform doc] — [YouTube revision history](https://developers.google.com/youtube/v3/revision_history); [YouTube videos resource](https://developers.google.com/youtube/v3/docs/videos)
- Later caps Pinterest analytics at 3 months on all plans; Metricool Free keeps 30 days, Starter "unlimited history" [vendor] — [Later pricing](https://later.com/pricing/); [Metricool pricing](https://metricool.com/pricing/)
- Practitioner thresholds: a post passing 15,000 views is a signal (Flowfy); "slideshows with millions of views but no downloads mean the CTA or app connection is weak" [practitioner, earlier round] — [Tap & Swipe](https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows)
- Store side: App Store campaign links attribute only within a 24-hour window, so later installs fall out [platform doc, earlier round] — [App Store Connect, campaign links](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/)

### Inferences
- A workable no-SDK dashboard: per post, platform views, Instagram skip rate (or TikTok's equivalent early-retention figure), profile visits and link taps; daily landing-page visits by `utm_source`; App Store Connect campaign-link installs and Play Console referrer installs by campaign. Compare posts with each other, not with external benchmarks.

### Gaps
- TikTok Studio's late-2026 metric list (retention curve, "watched full video", new viewers, search-traffic share, profile visits and link clicks per post) and when the data arrives: not retrieved (help pages not fetchable).
- YouTube Shorts "viewed vs swiped away" metric documentation: not retrieved.
- TikTok analytics API access for one's own account (Display API / Research API) and Pinterest analytics API: not researched.
- No platform-published hook benchmark for small accounts found.

## 7. Boosting the winners

### Takeaway
TikTok **Promote** is the cheapest boost: roughly $3/day for 1–7 days (guides; TikTok publishes no minimum), goals include website visits, custom targeting by location, and paying by **card** avoids the extra fees on coins bought through Apple Pay (iOS) or Google Pay (EU). Spark Ads go through Ads Manager with $50/day campaign and $20/day ad-group floors, and keep all engagement on the organic post. Instagram boosts bought inside the **iOS app** carry Apple's 30% charge (since 2024); boost from the web or prepaid web funds. Platforms must show who an EU ad is for and who paid; whether a sole trader can display a trade name was not established.

### Cited Findings

**TikTok Promote**
- Eligibility: 18+, public video, "original sounds or sounds from TikTok's Commercial Music Library", Creator or Business accounts (Sprout, Sep 2025); goals: more video views, website visits, followers, messages, profile views; minimum "$3/day, but can vary based on goals"; 1–7 days; custom targeting by gender, age, location, interests; review usually within 24 h, sometimes 48 h; "Sponsored" label; unused funds go to the Promote balance [third-party] — [Sprout Social](https://sproutsocial.com/insights/tiktok-promotion/)
- TokConnect (8 Oct 2026, TikTok pages checked Sep–Oct 2026): TikTok publishes no minimum; guides give about $3/day, up to $1,000/day, 1–7 days; goals grouped as Boost account (views, followers, profile views), Get leads, Get sales (website visits, website conversions); location targeting down to state and city; personal accounts eligible; not Duets/Stitches; payment by coins, card, Promote balance or linked Ads Manager balance; "Coins bought via Apple Pay on iOS or Google Pay in the EU carry extra fees. Card payment avoids them"; iOS users who paid via Apple Pay cannot withdraw the balance; promoted views are excluded from Creator Rewards; TikTok: promotion "doesn't impact the number of views that you get on your other, non-promoted videos" [third-party citing TikTok help] — [TokConnect](https://tokconnect.com/guides/does-tiktok-promote-work/)
- Earlier round: Boost/Promote goals are views, profile or website visits and followers, not installs; nobody verified whether a store URL is accepted as destination [earlier round] — [Sprout Social](https://sproutsocial.com/insights/tiktok-promotion/)

**TikTok Spark Ads**
- "all views, comments, shares, likes, and follows gained from boosting the video during the promotion are attributed to your organic posts"; authorisation-code duration is customisable; a video must be "un-authorized as a Spark Ad" before deletion; 10-minute max; banned posts rejected; up to 10,000 Spark Ads per ad account (page updated June 2026) [platform doc] — [TikTok Ads Help, About Spark Ads](https://ads.tiktok.com/resources/help/article/spark-ads)
- Authorisation periods of 7, 30, 60 or 365 days [third-party, earlier round] — [Lindsey Gamble](https://www.lindseygamble.com/blog/tiktok-extends-options-for-the-ad-authorization-period); own posts require a linked Business Account [platform doc, earlier round] — [TikTok Ads Help, Identity](https://ads.tiktok.com/help/article/identity?lang=en)
- Ads Manager floors: daily campaign budget above $50, daily ad-group budget above $20 [platform doc, earlier round] — [TikTok Ads Help, budget](https://ads.tiktok.com/help/article/budget?lang=en)
- Indie anecdote: "€1 ≈ 25K organic views in Tier-1 (US-heavy) traffic within a day"; "even a €20 install-objective Spark can kick-start a flood of organic views" (single anecdote, no baseline) [practitioner, earlier round] — [Growth Therapist](https://growththerapist.substack.com/p/the-1-tiktok-virality-hack)
- TikTok-reported Spark vs non-Spark: +30% completion, +142% engagement, +43% conversion rate, −4% CPM [platform statement, earlier round] — [TikTok Creative Center playbook](https://ads.tiktok.com/business/creativecenter/quicktok/online/Spark-Ads-Creative-Playbook/pc/en)
- With a valid intra-EU VAT number TikTok invoices without VAT (reverse charge); otherwise local VAT is added [platform doc, earlier round] — [TikTok Ads Help, EU/UK VAT](https://ads.tiktok.com/help/article/eu-uk-vat?lang=en)

**Instagram Boost**
- Meta passes Apple's 30% service charge to advertisers who boost in the Facebook or Instagram **iOS** app (from February 2024 in the US, other markets later in 2024); avoid it by boosting on Facebook.com/Instagram.com in a browser or by adding prepaid funds through the web; Meta: "We are required to either comply with Apple's guidelines, or remove boosted posts from our apps" [third-party reporting platform statement, 15 Feb 2024] — [TechCrunch](https://techcrunch.com/2024/02/15/meta-says-it-will-pass-on-the-apple-tax-to-advertisers-paying-to-boost-posts-on-facebook-and-instagram)
- Boost from about $1/day; goals are profile visits, website visits, messages, not installs [third-party, earlier round] — [Buffer, Instagram ads guide](https://buffer.com/resources/instagram-ads-guide/)
- Meta "location fees" by audience country: 3% for France, 2% for the UK [third-party, earlier round] — [Social Media Today](https://www.socialmediatoday.com/news/meta-hikes-ad-prices-in-6-countries/814391/)

**DSA transparency**
- DSA Art. 26(1): each ad must show the natural or legal person on whose behalf it is presented and, if different, who paid; Meta implements a "Beneficiary" field filled by the advertiser [law + third-party, earlier round] — [Springlex, DSA Art. 26](https://www.springlex.eu/en/packages/dsa/dsa-regulation/article-26/); [MakeInfluence](https://www.makeinfluence.com/en/academy/eu-digital-services-act-ad-transparency-rules-and-influencer-marketing)
- No profiling-based ads to minors in the EU [law, earlier round] — [European Commission, DSA impact](https://digital-strategy.ec.europa.eu/en/policies/dsa-impact-platforms)

### Inferences
- Pay TikTok Promote by card (ideally from the web or with a card added in settings) rather than coins bought through Apple; boost Instagram from a browser, never from the iOS app.
- Use Promote's "website visits" goal pointing to the UTM landing page (which the plan already has) rather than a store URL; this sidesteps the unverified store-URL question.
- At $3–10 per post per day, 26 December–7 January can cover several winners within €100; Spark Ads only make sense if one winner deserves $20+/day for several days.

### Gaps
- TikTok Promote availability and website-goal behaviour for an EU account targeting the US/UK: not confirmed from TikTok pages (could not be fetched).
- Whether Promote or Boost accept App Store or Google Play URLs directly: unverified.
- Apple's 30% Instagram boost charge: no 2026 confirmation of current status, EU-specific (DMA) treatment, or US post-2025 changes.
- YouTube "Promote" for Shorts (in-app campaign tool): not researched.
- DSA: how Meta and TikTok display an individual (sole-trader) advertiser and whether a trade name can replace a personal name: not found.
- Whether a Spark or Promote boost increases or depresses the post's later organic distribution: only TikTok's statement about *other* videos, plus mixed Reddit anecdotes cited by TokConnect.

## 8. Community handling and AI-content declarations

### Takeaway
All four platforms offer a self-disclosure for AI content, also exposed in the APIs (TikTok `is_aigc`, Instagram `is_ai_generated`, YouTube `containsSyntheticMedia`), but YouTube's rule targets **realistic** altered content and explicitly exempts clearly animated content. A script-assembled video of real screen recordings with a hand-animated (non-AI) mascot needs no organic AI label; the label question only arises if generative tools produced footage, and C2PA metadata from such tools can trigger automatic labels.

### Cited Findings
- TikTok API: `is_aigc` = true labels the post "Creator labeled as AI-generated" [platform doc] — [TikTok Direct Post reference](https://developers.tiktok.com/doc/content-posting-api-reference-direct-post)
- Instagram API: `is_ai_generated`, "An optional parameter to provide a self-disclosure of AI usage in the post" (not on carousel children) [platform doc] — [Meta, IG User Media](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media)
- YouTube API: `containsSyntheticMedia` discloses "realistic Altered or Synthetic (A/S) content" [platform doc] — [YouTube videos resource](https://developers.google.com/youtube/v3/docs/videos); YouTube Help: no disclosure needed for clearly unrealistic or animated content or production assistance [platform doc, earlier round] — [YouTube Help, altered or synthetic content](https://support.google.com/youtube/answer/14328491?hl=en)
- TikTok Ads Manager: an AI-generated-content toggle is required for non-Spark ads that are "completely AI-generated or significantly modified by AI"; Spark Ads follow the organic disclosure rule [platform doc, earlier round] — [TikTok Ads Help, disclaimers](https://ads.tiktok.com/resources/help/article/add-disclaimers-to-ads?lang=en)
- TikTok auto-labels content carrying C2PA Content Credentials (since May 2024) [platform statement, earlier round] — [TikTok Newsroom](https://newsroom.tiktok.com/advancing-ai-transparency-and-literacy)
- TikTok API posts must also expose the commercial-content toggle ("Your brand"), and `brand_organic_toggle` marks promotion of one's own business [platform doc] — [TikTok, Content Sharing Guidelines](https://developers.tiktok.com/doc/content-sharing-guidelines); [TikTok Direct Post reference](https://developers.tiktok.com/doc/content-posting-api-reference-direct-post)
- Replying to early comments is advised as mattering more than the posting tool (opinion, no data) [vendor] — [Buffer, Nov 2026](https://buffer.com/resources/how-to-schedule-tiktok-posts/)
- Flowfy: showing the app inside a relatable moment "drives comments asking for it"; overt selling gets swiped away [practitioner, earlier round] — [Tap & Swipe](https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows)

### Inferences
- Leave AI toggles off for screen-recording + hand-animated-mascot videos; switch them on only for clips containing generative footage, and strip or keep C2PA metadata knowingly.
- On TikTok, set the "Your brand" commercial-content disclosure for app-promotion posts, since the posts promote the developer's own product.

### Gaps
- Exact in-app location of each platform's AI toggle in late 2026 (TikTok "More options", Instagram "AI label", Pinterest): not re-verified.
- Comment-filter features (keyword filters, hidden words) and evidence that reply speed affects reach: not researched.

## 9. Time budget per route

### Takeaway
No platform or study measures posting time; estimates come from vendors and practitioners. Moving from hand posting (roughly 20–40 minutes a day for four platforms, inference) to an API-fed scheduler (roughly 10–15 minutes a day of checking and replies, inference) is the main lever; TikTok sound selection and photo-mode music are the parts that resist automation.

### Cited Findings
- Vendor estimate: about 3.5 hours for 5 posts on 3 platforms with AI, versus 10–12 hours without [vendor, earlier round] — [dev.to](https://dev.to/clamper_ai/how-to-batch-create-short-form-content-save-10-hoursweek-4a05)
- Earlier round estimate: a credible minimum of 5–7 hours a week for one post a day on TikTok and Instagram plus about 15 minutes of replies a day [inference, earlier round] — [project report](../../reports/Canaux%20et%20concepts%20de%20publicit%C3%A9%20vid%C3%A9o.md)
- A 20-account slideshow plan claimed "under an hour a day" with friends' help [practitioner, earlier round] — [Building While Black](https://buildingwhileblack.substack.com/p/the-tiktok-slideshow-marketing-experiment)
- Native TikTok scheduled posts cannot be edited, only deleted and re-uploaded [vendor] — [Buffer](https://buffer.com/resources/how-to-schedule-tiktok-posts/)
- TikTok inbox/draft mode requires the owner to open each draft in the app [platform doc] — [TikTok, Upload get started](https://developers.tiktok.com/doc/content-posting-api-get-started-upload-content)

### Inferences
Rough per-day estimates for one post per platform, files and captions already prepared by the agent (all inference, not measured):
- **All by hand from the phone** (files synced via iCloud Photos/AirDrop, captions pasted from a note): about 5–8 min per platform, so 20–30 min a day, plus 10–15 min of replies.
- **Native schedulers in a weekly batch** (TikTok Studio web, Instagram app or Business Suite, YouTube Studio, Pinterest): about 60–90 min once a week, plus daily replies; constrained by TikTok's 10-or-30-day window and Pinterest's limited number of scheduled Pins.
- **Third-party scheduler fed by the agent's API calls** (Buffer, Postiz, Post Bridge): about 5–10 min a day to check the queue, plus replies; TikTok carousels may lack music unless the tool supports it.
- **Mixed route** (likely best fit): YouTube and Instagram by API or scheduler, Pinterest via scheduler, TikTok by hand or TikTok-draft mode to pick a sound natively: about 10–15 min a day plus replies.

### Gaps
- No measured time studies for any route.
- Real-world failure rates of scheduler auto-publishing to TikTok (late or failed posts) are only illustrated by a hypothetical in a vendor article ([Sked Social](https://skedsocial.com/blog/schedule-tiktok-photo-carousels.md)).
