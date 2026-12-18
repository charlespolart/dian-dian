# Capture and programmatic assembly of short vertical promo videos and photo slideshows from real Flutter app footage (Mac, CLI, December 2026)

Research date: 2026-12-13. Researcher notes for the report writer.

Note on sources: claims marked **[Local test, 2026-12-13]** were measured first-hand on the target machine (Apple M2, macOS 27 / Darwin 27.2, Xcode with iOS 27.0 simulators, Homebrew ffmpeg 9.0.2, Node 24.18, Python 3 + Pillow 12.2.0, 2.7 GB free disk). They have no URL because they are not web sources. Package versions and publish dates marked **[npm/PyPI registry, 2026-12-13]** were read from the public registries with `npm view` / the PyPI JSON API on that date. The session's web-search budget ran out part-way through, so a few topics (CapCut, loudness targets, Android brand rules, Reels organic limits) could not be checked online and are listed as gaps.

## 1. Capturing real app footage reproducibly (iOS simulator, Android, real iPhone, Flutter deterministic rendering, driving the app)

### Takeaway
The iOS simulator's `xcrun simctl io <device> recordVideo` is the practical primary source: on this Mac it gives native-resolution (1206×2622 on the iPhone 18 Pro simulator), ~60 fps-during-motion, very small H.264/HEVC files with no audio and a variable frame rate (frames are written only when the screen changes), tagged Display P3. It slots straight into the repo's existing integration-test harness, which already asks the host to run `simctl` over a port. Android capture is not viable on 2.7 GB of disk (no emulator or system image installed). Flutter-level deterministic frame rendering (`pumpFrames` plus golden-style `toImage`) gives perfect 60 fps frames but runs in the test renderer (Ahem font unless real fonts are loaded), so it suits isolated close-up widgets rather than whole-app footage.

### Cited Findings

**`simctl io recordVideo` (iOS simulator)**
- Options in the installed Xcode: `recordVideo [--codec=<codec>] [--display=<display>] [--mask=<policy>] [--force] <file>`. Codec is `h264` or `hevc`, **default `hevc`**. `--mask` takes `ignored|alpha|black` for non-rectangular displays (alpha is "not supported… rendered black" for video). It writes `Recording started` to stderr once the first frame is processed. Stop it with SIGINT, which finalizes the file. There is **no frame-rate, resolution or audio flag**. — **[Local test, 2026-12-13]** (`xcrun simctl io` help text)
- Measured output on the iPhone 18 Pro simulator (iOS 27.0): **1206×2622**, `yuv420p`, H.264 High or HEVC Main, QuickTime `.mov` with a timebase of 600. Colour tags: `color_primaries=smpte432` (**Display P3**), `color_transfer=iec61966-2-1` (sRGB), matrix bt709. **No audio stream.** Metadata tags: creation_time, `handler_name=Core Media Video`, `encoder=H.264`. — **[Local test, 2026-12-13]**
- **Variable frame rate, frames only on screen change**: a 4-second recording of a static screen held **1 frame (0.067 s of duration)**. A 7.1 s recording containing an app-launch animation held 77 frames: 62 of the frame-to-frame intervals were ≤16.7 ms (about 60 fps during motion), 11 were 16.7–34 ms and 3 were longer. File size: 2.37 MB for 7.1 s in H.264 (≈2.6 Mbit/s on average). — **[Local test, 2026-12-13]**
- Simulator recordings have inconsistent frame rates and no audio, so App Store previews need frame-rate conversion and an added audio track (SwiftLee, Feb 2024). The article recommends the commercial RocketSim, which adds touches, bezels and audio. — [SwiftLee: App Preview Videos Capturing using the Xcode simulator](https://www.avanderlee.com/workflow/capture-ios-simulator-video-app-preview/)
- A 2020 pipeline used `--type=h264` because "other types showed artifacts", then ffmpeg `scale…force_original_aspect_ratio=decrease,pad`, `fps=30`, and `anullsrc` for a silent stereo audio track (older source; the flag is now `--codec`). — [mmazzarolo, DEV, 2020-11-19](https://dev.to/mmazzarolo/generating-ios-app-previews-for-the-app-store-k7d)
- Older reports (2018 Stack Overflow, Apple forum 2021) describe the simulator stuttering while `recordVideo` runs, and choppy recordings of smooth content. Treat these as possible but dated. — [Apple Developer Forums 690633](https://developer.apple.com/forums/thread/690633); [SO 51240625 mirror](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/51240625/simulator-stuttering-when-capturing-video-through-terminal)
- Status bar override flags available: `--time` (an ISO date also sets the date), `--dataNetwork hide|wifi|3g|4g|lte|…|5g…`, `--wifiMode`, `--wifiBars 0-3`, `--cellularMode`, `--cellularBars 0-4`, `--operatorName`, `--batteryState charging|charged|discharging`, `--batteryLevel 0-100`; `list` and `clear` also exist. — **[Local test, 2026-12-13]** (`xcrun simctl status_bar` help)
- The repo's store-screenshot integration test already asks the host, over a port (`SHOT_PORT`), to take a simulator screenshot and waits for it, with the status bar set by `xcrun simctl status_bar override`. — **[Local repo]** `flutter_app/integration_test/store_shots_app_test.dart`, lines 1–7

**Android**
- `adb shell screenrecord` caps recordings at 180 s by default. `--time-limit` changes it, and Google engineers tied the cap to the implementation. — [gist](https://gist.github.com/kaneelyster/e2416720251c5a7ee1913cfdb03a16a7); [Google issue 136633150](https://issuetracker.google.com/issues/136633150); [Maestro blog](https://maestro.dev/blog/fixing-androids-3-minute-screen-recording-limitation)
- `scrcpy --record=file.mkv` (or .mp4) records video plus audio. Audio forwarding needs Android 11+, is on by default, and on Android 11 needs the screen unlocked at start; scrcpy falls back to video-only unless `--require-audio` is set. Defaults: video 8 Mbps (`-b`), audio 128 kbps; `--time-limit` is supported. — [scrcpy audio doc](https://github.com/Genymobile/scrcpy/blob/master/doc/audio.md); [scrcpy recording doc](https://github.com/Genymobile/scrcpy/blob/master/doc/recording.md); [scrcpy video doc](https://github.com/Genymobile/scrcpy/blob/master/doc/video.md)
- On this Mac, `~/Library/Android/sdk` has platform-tools (adb, not on PATH), build-tools, the NDK and platforms, but **no `emulator` package and no `system-images`**. `scrcpy` is not installed. — **[Local test, 2026-12-13]**

**Real iPhone over USB from the command line**
- ffmpeg's avfoundation input lists devices with `ffmpeg -f avfoundation -list_devices true -i ""` and captures with `-i "<video idx>:<audio idx>"`. — [FFmpeg devices documentation](https://ffmpeg.org/ffmpeg-devices.html)
- `xrecord` captures an iPhone as a QuickTime/CoreMediaIO device over USB (`xrecord --quicktime --name="iPhone" --out=… --force`). This is an **old project** (requires OS X 10.10+ and iOS 8+), so 2026 compatibility is unverified. — [kwv/xrecord](https://github.com/kwv/xrecord)

**Flutter deterministic frame capture**
- `WidgetTester.pumpFrames(target, maxDuration, [interval = 16.683 ms])` "repeatedly pump[s] frames that render the target widget with a fixed time interval". This gives fake-clock 59.94 fps stepping. — [Flutter API: pumpFrames](https://api.flutter.dev/flutter/flutter_test/WidgetTester/pumpFrames.html)
- Golden capture uses "the rendered image of the first RepaintBoundary ancestor". "By default, the Flutter framework uses a font called 'Ahem' which shows squares instead of characters." Real fonts must be loaded with `FontLoader` (for example in `flutter_test_config.dart`), and "custom fonts may render differently across different platforms, or between different versions of Flutter". — [Flutter API: matchesGoldenFile](https://api.flutter.dev/flutter/flutter_test/matchesGoldenFile.html)
- `flutter_widget_recorder` 0.1.0 (mid-2025) records a widget through RepaintBoundary and hands frames to a platform plugin. It is iOS/Android only, and its iOS H.264 output pads to multiples of 16 with black. — [pub.dev flutter_widget_recorder](https://pub.dev/packages/flutter_widget_recorder)
- `widget_video_recorder` 0.2.1 (published about 5 years ago, MIT) is deterministic: it "take[s] a snapshot of your widget after moving its animation value for each frame". Video output (.mov, HEVC with alpha) is macOS-only; PNG output works on most platforms. — [pub.dev widget_video_recorder](https://pub.dev/packages/widget_video_recorder)

**Driving the app deterministically**
- Maestro works through Flutter's semantics tree, not widget Keys. It targets text, `semanticLabel`, `Semantics` widgets, and `Semantics(identifier:)` through the `id` selector (Flutter 3.19+, recommended for multilingual apps). Flutter Desktop is unsupported. — [Maestro docs: Flutter](https://docs.maestro.dev/platform-support/flutter)
- Maestro's `startRecording`/`stopRecording` writes `.mp4` files into the flow's artifact folder. The mechanism, fps and tap display are not documented on that page. — [Maestro docs: startRecording](https://docs.maestro.dev/api-reference/commands/startrecording)
- Neither Maestro nor Patrol is installed on this Mac. — **[Local test, 2026-12-13]**

### Inferences
- **Recommended capture path**: extend the existing integration-test harness. The test drives the app (demo account, fixed dates, scripted dot placements) and, through the same host port, asks the host to start or stop `simctl io … recordVideo --codec=h264` around each scene, after setting `simctl status_bar override` (full bars and full battery, as Apple's rules require; see §6). The result is reproducible and needs nothing new installed.
- **VFR handling is mandatory**: always normalize with `fps=60` (or 30) in ffmpeg. Use `tpad=stop_mode=clone:stop_duration=N` to keep a final static hold, because a static ending writes no frames, as the 1-frame/0.067 s file showed.
- **Colour**: convert Display P3 to BT.709 explicitly (`colorspace=all=bt709:iprimaries=smpte432:itrc=srgb:ispace=bt709`, verified to run locally) and tag the output bt709. Otherwise palette colours may shift once platforms treat the file as BT.709.
- **Audio** never comes from simctl. The test should log a timestamp each time a dot is placed; the post step then mixes the app's own sound assets at those offsets (ffmpeg `adelay` + `amix`). This is also cleaner than a live capture.
- **Resolution headroom**: 1206×2622 is only 1.12× wider than 1080. A 1:1 `crop=1080:1920` keeps pixel-exact rendering, which matters for pixel art. Deeper close-ups need nearest-neighbour upscaling (`scale=…:flags=neighbor`, fine for pixel art) or an in-app zoomed "demo" layout recorded at native resolution.
- **Android** needs an emulator plus a system image, almost certainly several GB (not measured), so it does not fit in 2.7 GB. Show iOS footage only, or for Android-specific pins use stills from a real device if one is at hand.
- **The Flutter deterministic route** (`pumpFrames` + `toImage` PNG dumps) is best kept for one or two "hero" close-ups (a dot filling with its animation at an exact 60 fps), with the app fonts loaded explicitly. Whole-app sequences are more authentic and cheaper from the simulator.

### Gaps
- No official Apple document on `recordVideo` frame pacing, max fps or colour handling was found. All figures above come from one local test on one simulator model, with only a system animation, not the Flutter app under Impeller.
- Whether `adb shell screenrecord` records audio: no source states it outright (widely believed video-only).
- No 2025–2026 source confirms a working CLI recipe for a real iPhone's screen (the CoreMediaIO "allow screen capture devices" property route). xrecord is a decade old.
- Patrol's recording abilities were not researched (search budget exhausted).
- Maestro's install footprint (it needs a Java runtime) was not verified.

## 2. Touch indicators, zoom/pan on a region, slow motion and time-lapse: capture time vs post

### Takeaway
Touch dots must be added at capture time or drawn in post: the simulator's own `ShowSingleTouches` indicator is **not** captured by `simctl` recordings. Zoom and pan are best done in post on the native 1206×2622 frames, with crops kept at or above 1:1. True slow motion needs more frames than ~60 fps, so it must be slowed inside the app at capture time; time-lapse can be done in post or by scripting a faster fill.

### Cited Findings
- `defaults write com.apple.iphonesimulator ShowSingleTouches 1` shows touches in the Simulator window, but "these indicators don't show up in the screen recording" (Maestro, 2025-08-29). Maestro's workaround injects the open-source ShowTime framework (draws a dot per touch) with `SIMCTL_CHILD_DYLD_INSERT_LIBRARIES` on `xcrun simctl launch`, or simulator-wide through `launchctl setenv` + a SpringBoard restart, with no app code change. — [Maestro blog: Showing tap indicators on iOS recordings](https://maestro.dev/blog/showing-tap-indicators-on-ios-recordings); [ShowTime](https://github.com/KaneCheshire/ShowTime)
- The 2020 pipeline confirms that simctl does not record touch indicators and used COSTouchVisualizer in the AppDelegate. — [mmazzarolo, DEV, 2020](https://dev.to/mmazzarolo/generating-ios-app-previews-for-the-app-store-k7d)
- An Apple forum thread states that simctl cannot record touches. — [Apple Developer Forums 651405](https://developer.apple.com/forums/thread/651405)
- Apple allows pan and zoom in videos "once you show an establishing shot of the entire Apple device", with "straightforward transitions such as fade or dissolve". — [Apple Marketing Resources and Identity Guidelines](https://developer.apple.com/app-store/marketing/guidelines/)
- Built-in filters in the installed ffmpeg: `zoompan`, `crop`, `scale`, `setpts`, `tpad`, `xfade`, `overlay`, `minterpolate` (motion interpolation), `framerate`, `fps`, `mpdecimate`. — **[Local test, 2026-12-13]**
- Simulator recordings reach ~60 fps at most during motion. — **[Local test, 2026-12-13]**

### Inferences
- **Touch indicator**: injecting ShowTime through `SIMCTL_CHILD_DYLD_INSERT_LIBRARIES` should work for a Flutter app, because Flutter's iOS view still receives UIKit touches. This is untested. Alternatively, since the integration test knows every tap coordinate and time, draw a soft pixel-art "finger dot" in post with an overlay at the logged coordinates. That fits the cozy style better than a system dot and needs no injection.
- **Note**: Flutter integration-test taps are synthesized inside the Flutter engine, not as UIKit touches, so a UIKit-level ShowTime overlay would probably *not* see them. That makes the post-drawn dot (or an in-app debug overlay widget enabled only for recording builds) the more reliable choice. This needs a quick test.
- **Zoom/pan**: keyframed `crop` with expressions (or `zoompan` on a CFR stream) from the 1206×2622 master. Keep the crop window at least 1080 px wide for sharpness; for closer shots use `flags=neighbor` to upscale pixel art cleanly. `zoompan` is designed for stills and works per frame; on video it needs `fps` first and `d=1`.
- **Slow motion**: halving speed of 60 fps footage gives 30 fps output, which is acceptable. Slower than that needs in-app slowing at capture time: Flutter's `timeDilation` (scheduler binding, a debug-style global; not re-verified in this pass) or a recording-only animation-speed setting. `minterpolate` produces artifacts on hard pixel edges.
- **Time-lapse** of a year grid filling: script 365 placements quickly in the test, then speed up with `setpts=PTS/N` plus `fps=30`. Or render the grid state per day as stills (`simctl io screenshot`, as the repo already does) and assemble them at 20–30 images/s. The stills approach is deterministic and needs no VFR handling.

### Gaps
- No test was run of ShowTime injection with a Flutter app, or of whether integration-test synthetic taps surface as UIKit touches.
- No source on RocketSim's 2026 price or CLI availability (it is a commercial GUI tool).

## 3. Programmatic assembly tool chains compared (ffmpeg, Remotion, Motion Canvas/Revideo, MoviePy, editly, Manim, FFCreator, cloud APIs, CapCut)

### Takeaway
On a 2.7 GB disk, the zero-install chain is **ffmpeg (already present) plus Pillow (already present)**: Pillow renders every text hook, caption card and cat sign-off as a transparent PNG (with proper CJK and pixel fonts), and ffmpeg overlays, cuts, mixes and encodes. This is needed because the installed Homebrew ffmpeg **has no `drawtext`, `subtitles` or `ass` filters**. **Remotion** is the strongest code-first alternative for templated variants: free for a solo developer, about 105 MB for the headless browser download, actively released in December 2026. Cloud render APIs work but add cost and upload steps for no quality gain.

### Cited Findings

**ffmpeg (local)**
- Installed Homebrew ffmpeg 9.0.2 is configured **without** libfreetype, libharfbuzz or libass. The `drawtext`, `subtitles` and `ass` filters are **absent**. Present: `overlay`, `xfade`, `zoompan`, `loudnorm` (EBU R128), `colorspace`, `lut3d`, `drawbox`, `minterpolate`. Encoders: `libx264`, `libx265`, `h264_videotoolbox`, `hevc_videotoolbox`, `prores_videotoolbox`, `aac`, `aac_at`. — **[Local test, 2026-12-13]**
- Homebrew's alternative `ffmpeg-full` formula (9.1, keg-only, GPL-3.0+) adds freetype, harfbuzz, libass, fontconfig and more, but pulls **47 dependencies**, including tesseract, whisper.cpp, ggml, libplacebo, rubberband and libx11. Its installed size was not measured. — **[Local test, 2026-12-13]** (`brew info ffmpeg-full`)
- Encode speed on the M2: a 7.1 s 1206×2622 VFR clip converted to 1080×1920 at 60 fps CFR (428 frames) took **2.73 s with libx264 `-preset medium -crf 18`** (757 KB output) and **2.98 s with `h264_videotoolbox -b:v 12M`** (5.9 MB). libx264 runs at about 2.6× real time here and gives far smaller files at equal or better quality. — **[Local test, 2026-12-13]**
- ffmpeg output passes the Display P3 primaries tag through unless converted. `colorspace=…:iprimaries=smpte432:itrc=srgb` followed by `-color_primaries bt709 -color_trc bt709 -colorspace bt709` produced clean BT.709 tags. — **[Local test, 2026-12-13]**

**Remotion (React → video)**
- Licence: free "for individuals and companies of up to 3 people". The Company License offers **Remotion for Automators** at $0.01/render, billed in 1,000-render blocks with a **$100/month minimum**, and **Remotion for Creators** at **$25/month per seat**. Enterprise starts at $500/month. — [Remotion: License & Pricing](https://www.remotion.dev/docs/license/pricing)
- In the upcoming 5.0 licence, "Companies with a headcount of 4 or more need a Company License". Contractors, freelancers and founders count towards headcount. Automators customers must set up usage reporting. Users can stay on 4.0. — [Remotion: 5.0 License changes](https://www.remotion.dev/docs/license/5-0-changes)
- The latest release is `remotion` **4.0.549** (registry modified 2026-12-07). 5.0 is not yet released. `@remotion/compositor-darwin-arm64` is 18.0 MB unpacked. — **[npm registry, 2026-12-13]**
- Rendering uses **Chrome Headless Shell**, downloaded into `node_modules/.remotion/chrome-headless-shell/…`; since 4.0.540 that is Chrome 158.0.8127.2. macOS arm64 is supported. Since 4.0.534, Apple Silicon builds capture frames through shared memory (no JPEG step) when parallel encoding is available. — [Remotion: Chrome Headless Shell](https://www.remotion.dev/docs/miscellaneous/chrome-headless-shell)
- The Chrome-for-Testing `chrome-headless-shell-mac-arm64.zip` for 158.0.8127.2 is **105 MB** (HTTP Content-Length). The unzipped size was not measured. — **[Local test, 2026-12-13]** (HEAD request to storage.googleapis.com/chrome-for-testing-public)
- Remotion Lambda cost examples (2048 MB, us-east-1, v4.0.381): a 1-minute video costs about $0.017–0.021 and a 10-minute HD video about $0.10. Teams of 4+ also need the Company License. — [Remotion: Lambda cost example](https://www.remotion.dev/docs/lambda/cost-example)

**Motion Canvas / Revideo**
- Revideo is MIT-licensed. It renders headlessly with `renderVideo()` or a CLI/endpoint and "runs anywhere Node and a headless browser run". It is a fork that turns Motion Canvas into a library; Motion Canvas itself needs a UI button press to render. — [Revideo GitHub](https://github.com/redotvideo/revideo); [Revideo README mirror](https://cdn.jsdelivr.net/gh/midrender/revideo@main/README.md)
- `@revideo/renderer` 0.11.0 was last modified 2026-07-10. `@motion-canvas/core` 3.17.2 was last modified **2025-02-16**. — **[npm registry, 2026-12-13]**

**MoviePy 2**
- MoviePy v2 dropped ImageMagick and uses Pillow for text and complex image work. It has breaking changes: no `moviepy.editor`, effects are classes, `with_*` methods replace `set_*`, and `TextClip(font=…, text=…, font_size=…)`. — [MoviePy: Updating from v1.X to v2.X](https://zulko.github.io/moviepy/getting_started/updating_to_v2.html)
- `moviepy` **2.2.1** (2025-05-21, MIT) is the latest release. It pulls `imageio-ffmpeg` 0.8.2, whose macOS arm64 wheel is **22.6 MB** and bundles its own ffmpeg (2026-11-27). — **[PyPI, 2026-12-13]**

**editly, FFCreator, Manim**
- editly is declarative (JSON5 specs) and built on Node + ffmpeg/ffprobe, with headless-gl for transitions. It is ESM only. — [mifi/editly](https://github.com/mifi/editly)
- `editly` 0.14.2 was last modified **2025-01-19**. `ffcreator` 7.5.8 was last modified **2024-07-27** (stale). `manim` 0.22.1 was released 2026-10-27 (MIT). — **[npm/PyPI registry, 2026-12-13]**

**Cloud render APIs (prices as shown in December 2026)**
- **Shotstack**: pay-as-you-go **$0.30/min** (with a $75 one-time purchase); subscription **$39/month for 200 credits ($0.20/min)**, rollover up to 3×, overage +30%; 1 credit = 1 minute at any resolution. Third-party pages list different, likely outdated prices. This came from a search summary of the official page, which was not fetched directly. — [Shotstack pricing](https://www.shotstack.io/pricing)
- **Creatomate**: Essential $45/month (2,000 credits; $540/year), Growth $108/month, Beyond $274/month. A 30 s 720p 25 fps vertical "Short" = 6.91 credits. The free tier gives 50 credits with previews ≤480 px. 1080p credit cost is not stated. — [Creatomate pricing](https://creatomate.com/pricing)
- **JSON2Video**: 1 credit = 1 s of video at any resolution, 4K included. Free tier: 600 credits with watermark. Hobby $199.50/year (3,000 credits/month); Professional $49.95/month (12,000); Startup $99.95/month (30,000); pre-paid $49.95 for 7,200 credits that never expire. — [JSON2Video pricing](https://json2video.com/pricing/)

### Inferences
- **Text rendering quality**: Pillow (with HarfBuzz/raqm if its build has it, otherwise basic layout) draws Latin with French accents and CJK correctly when given a font that has the glyphs. Chromium (Remotion/Revideo) handles CJK, emoji and line breaking best. ffmpeg `drawtext` is not available without reinstalling, so it is out of scope.
- **Ranking for this context:**
  1. **ffmpeg + Pillow + a Python/Node templating script.** No install, about 0 MB extra. Easy for an AI agent: plain filter graphs plus a JSON or CSV matrix (language × hook × theme). Renders at several times real time on the M2.
  2. **Remotion.** About 105 MB of browser plus npm modules (likely a few hundred MB total, not measured). Free for a solo developer. React templating suits dozens of variants and gives the best text layout. Slower than raw ffmpeg because it rasterizes through Chromium.
  3. **MoviePy 2.** About 25 MB with imageio-ffmpeg and numpy. Pythonic, but slow on 1080×1920 composites.
  4. **Revideo.** Less active and a smaller ecosystem.
  - editly, FFCreator and Motion Canvas are stale. Manim targets math animation.
- **Cost of cloud APIs** for this volume (say 4 languages × 10 hooks × 15 s = 10 minutes): Shotstack about $2–3, JSON2Video at 600 s fits almost inside the free tier but watermarked. They add no capability that local ffmpeg lacks.

### Gaps
- **CapCut** (templates, official API/CLI, commercial licence of its music and effects for ads, 2026 availability) could not be researched: the search budget was exhausted. Nothing about it is confirmed here.
- No measured Remotion or Revideo render speed on Apple Silicon, and no measured full installed footprint.
- Pillow's local build was not checked for libraqm (complex-script and bidi layout). This matters little for Latin and CJK but should be checked with `PIL.features.check('raqm')`.
- Diffusion Studio (`@diffusionstudio/core` 4.0.3, MPL-2.0, 2025-11-30 per npm) was seen but not evaluated.
- Swift/AVFoundation scripted composition was not researched with sources.

## 4. Captions and text hooks: fonts, safe zones, text size, burned-in vs native text

### Takeaway
Use an SIL OFL pixel font family that covers Latin, Simplified and Traditional Chinese: **Fusion Pixel Font** (8/10/12 px, separate per-language builds, OFL 1.1, commercial use including ads allowed by OFL). Keep hooks inside the intersection of the platforms' safe areas. Meta officially publishes 14% top / 35% bottom / 6% sides for Reels; Pinterest officially publishes pixel margins; TikTok publishes downloadable safe-zone files whose size depends on caption length, and third-party pixel figures conflict. There is **no reliable evidence** that native in-app text outperforms burned-in text.

### Cited Findings
- Fusion Pixel Font: sizes 8, 10 and 12 px, monospaced and proportional, with language-specific builds for latin, zh-Hans, zh-Hant, zh-HK, zh-TW, ja and ko. Fonts are under **SIL OFL 1.1** and the build program under MIT; upstream components are OFL-1.1, and Misaki's licence is OFL-compatible. It is based on Ark Pixel Font, which supplies the 10/12 px base glyphs. — [TakWolf/fusion-pixel-font](https://github.com/TakWolf/fusion-pixel-font)
- Fontsource packages (for example `fusion-pixel-12px-proportional-tc`, font version v2024.05.12) list OFL-1.1 and include a Latin subset. A user issue reports some level-2 GB2312/Big5 Hanzi missing from the 12 px build. — [Fontsource: Fusion Pixel 12px Proportional TC](https://fontsource.org/fonts/fusion-pixel-12px-proportional-tc/about); [GitHub issue #13](https://www.github.com/TakWolf/fusion-pixel-font/issues/13)
- **Instagram Reels (Meta official)**: "Keep at least 14% at the top, 35% at the bottom, and 6% on the sides free of text, logos, and other key ad elements." — [Meta Ads Guide: Instagram Reels](https://www.facebook.com/business/ads-guide/update/video/instagram-reels)
- **Pinterest (official)**: safe zones of 270 px top, 65 px left, 195 px right and 790 px bottom. Title up to 100 characters, text box 250. — [Pinterest Help: Review Pin specs](https://help.pinterest.com/en/article/review-pin-specs)
- **TikTok (official)**: "The safe zone depends on the dimension, caption length, and any additional formats used". Download the Standard LTR safe-zone file (RTL for Arabic), or the variant with anchors. Ad captions are displayed in white in a uniform, non-customizable font (page updated June 2026). — [TikTok Auction In-Feed Ads](https://ads.tiktok.com/help/article/video-ads-specifications?lang=en)
- **TikTok (third-party, conflicting)**: one guide gives a conservative central area of about 900×1492 px on 1080×1920 (320 px bottom, 120 px right). Another gives about 422 px bottom, 173 px right, 154 px top and 65 px left. One reports a January 2026 "Add to Playlist" button widening the right dead zone by about 20 px, leaving about 960×1386 usable, and suggests about 900×1442 for paid placements. — [TikTok safe-zone guide (zeely)](https://zeely.ai/blog/tiktok-safe-zones/); [socialync safe zones](https://www.socialync.io/tools/safe-zones/tiktok); [postplanify 2026 guide](https://postplanify.com/blog/social-media-safe-zones-2026-complete-guide)
- **Burned-in vs native text**: no controlled study was found. A Toptal creator guide claims TikTok's search reads text from in-app text tools better than text burned in with CapCut or Canva. This is unsourced. A CHI 2024 paper covers open (burned-in) captions for accessibility only. — [Toptal: TikTok SEO](https://www.toptal.com/creator/post/tiktok-seo); [McDonnell et al., CHI 2024](https://makeabilitylab.cs.washington.edu/media/publications/McDonnell_CaptionItInAnAccessibleWayThatIsAlsoEnjoyableCharacterizingUserDrivenCaptioningPracticesOnTiktok_CHI2024.pdf)

### Inferences
- Meta's percentages applied to 1080×1920 give about **269 px top, 672 px bottom and 65 px each side**. Pinterest's bottom margin (790 px) is the strictest. A single "universal" text box for all platforms is therefore roughly x 65–885 (leaving about 195 px on the right for TikTok/Pinterest icons) and y 270–1130. Put hooks in the upper-middle third.
- Pixel fonts must be scaled by **integer multiples** of their design size (for example 12 px × 6 = 72 px cap size) with nearest-neighbour rendering, or they blur. In Pillow, render at native size and upscale with `Image.NEAREST`. A 12 px pixel font at ×5–×7 (60–84 px) is in the commonly used 48–80 px range for 1080-wide hooks. That range is a rule of thumb, not sourced.
- Since the evidence on native text is absent, burned-in hooks (needed for automation and localization) are a reasonable default. Also put the hook keywords in the post caption, which is plain text and certainly indexed.
- One font per language build is needed (SC vs TC builds), so the template must select the font file by locale. French accents should be checked in the latin build (not confirmed).

### Gaps
- No official TikTok pixel values for organic posts. The official safe-zone file was not downloaded.
- No official YouTube Shorts safe-zone figures were found.
- Fusion Pixel's coverage of French accented capitals (É, À, Ç, Œ) and of every Hanzi needed by the localized hooks was not verified. Run a glyph-coverage check with fontTools or Pillow before use.
- No evidence was found on minimum readable text sizes from the platforms.

## 5. Exact export specifications per platform (late 2026)

### Takeaway
One master export satisfies everyone: **1080×1920, 9:16, H.264 High, yuv420p, BT.709, constant 30 or 60 fps, 8–12 Mbps, AAC-LC 48 kHz stereo (≥128 kbps), MP4 with faststart, no edit lists**, kept well under 500 MB. Meta recommends 1440×2560 for Reels ads; 1080×1920 is accepted. For photo slideshows, 1080×1920 serves TikTok photo mode and 1080×1350 (4:5) serves Instagram carousels (3:4 1080×1440 in the app only). Several organic limits could not be confirmed on official pages.

### Cited Findings
- **TikTok in-feed ads (Auction, non-Spark; page updated June 2026)**: vertical 9:16 recommended, minimum 540×960 (16:9 ≥960×540, 1:1 ≥640×640). Formats .mp4/.mov/.mpeg/.3gp/.avi. **Maximum 500 MB**, **up to 10 minutes**, **bitrate ≥516 kbps**. Profile photo 98×98 px under 50 KB (key element in the central 66×66). Account name up to 20 characters (10 for CJK). Spark Ads (Pull): .mp4/.mov, no duration restriction, caption pulled from the organic post, shown up to 4 lines. — [TikTok Auction In-Feed Ads](https://ads.tiktok.com/help/article/video-ads-specifications?lang=en)
- TikTok TopView requires ≥2,500 kbps (search snippet of the official page). — [TikTok TopView specs](https://ads.tiktok.com/help/article/tiktok-reservation-topview?lang=en)
- **TikTok Carousel Ads** (page updated September 2026) are image in-feed ads available as Spark and non-Spark (Standard Carousel) or non-Spark only (VSA Carousel). The image count, ratios and sizes were not on the fetched page. — [TikTok Carousel Ads](https://ads.tiktok.com/help/article/carousel-ads?lang=en)
- **TikTok photo mode (organic)**: third-party guides agree on a maximum of 35 images and recommend 9:16 at 1080×1920. Minimum (2 vs 4), allowed ratios and per-image size limits conflict. — [postfa.st](https://postfa.st/sizes/tiktok/carousel); [socialrails](https://socialrails.com/sizes/tiktok/carousel); [heyorca 2026](https://www.heyorca.com/blog/tiktok-media-specs-best-practices-2026)
- **Instagram Reels ads (Meta Ads Guide)**: 9:16 at **1440×2560** recommended. MP4/MOV up to **4 GB**, **0 s to 15 min**. **H.264, square pixels, fixed frame rate, progressive scan**. **AAC stereo ≥128 kbit/s**. Primary text 44 characters. Ads cannot include licensed music; Meta Sound Collection or original audio is recommended. — [Meta Ads Guide: Instagram Reels](https://www.facebook.com/business/ads-guide/update/video/instagram-reels)
- **Instagram feed carousel ads (Meta Ads Guide)**: 2–10 cards. Image carousels 4:5; video carousels 1:1 only (boosted posts 1:1 or 4:5); 1% tolerance. At least 1080×1080. JPG/PNG up to 30 MB; video MP4/MOV/GIF up to 4 GB, 1 s to 2 min. 3:4 is not mentioned. — [Meta Ads Guide: Instagram feed carousel](https://www.facebook.com/business/ads-guide/update/carousel/instagram-feed)
- **Instagram organic 3:4**: native 3:4 photos (1080×1440) since May 2025 for single posts and carousels; the first slide sets the carousel's ratio. Meta's publishing API (used by schedulers) reportedly caps at 4:5 (1080×1350). The profile grid crops to 3:4. These are third-party sources. — [Superprofile: Instagram carousel size](https://superprofile.bio/guides/instagram-carousel-size.md); [Stan: Instagram post size guide 2026](https://stan.store/blog/instagram-post-size-guide-2026/)
- **YouTube Shorts**: square or vertical videos up to **3 minutes**, uploaded on or after 15 October 2024, are classified as Shorts. — [YouTube Help: Understand three-minute YouTube Shorts](https://support.google.com/youtube/answer/15424877?hl=en)
- **YouTube recommended upload encoding**: MP4, **no edit lists**, **moov atom at front**. Audio AAC-LC (or Opus), **48 kHz**, stereo 384 kbps. Video **H.264 High**, progressive, 2 consecutive B-frames, **closed GOP of half the frame rate**, CABAC, VBR, **4:2:0**. Encode "in the same frame rate it was recorded". **1080p SDR at 8 Mbps (24/25/30 fps) or 12 Mbps (48/50/60 fps)**. **BT.709** for SDR. — [YouTube Help: Recommended upload encoding settings](https://support.google.com/youtube/answer/1722171?hl=en)
- **Pinterest video Pins (organic)**: .mp4/.mov/.m4v (web .mp4/.m4v). H.264 or H.265. **4 s to 5 min**. 9:16 recommended (1080×1920); 1:2, 2:3, 3:4, 4:5 and 1:1 also accepted. Images: BMP/JPEG/PNG/TIFF/WEBP up to 20 MB (web). Same safe zones as §4. Max video size is not stated on the page. — [Pinterest Help: Review Pin specs](https://help.pinterest.com/en/article/review-pin-specs)
- Pinterest paid video: up to 2 GB and up to 15 min (search snippet of the official product-specs page). — [Pinterest product specs](https://business.pinterest.com/Pinterest-product-specs)

### Inferences
- A suggested master command shape: `-c:v libx264 -profile:v high -pix_fmt yuv420p -r 30 (or 60) -g 15 (half fps) -bf 2 -crf 18 -maxrate 12M -bufsize 24M -color_primaries bt709 -color_trc bt709 -colorspace bt709 -c:a aac -ar 48000 -ac 2 -b:a 192k -movflags +faststart`. A 15 s file at about 8–12 Mbps is about 15–25 MB, far below every limit. Locally, libx264 at CRF 18 produced much smaller files than this.
- Use 60 fps for footage with smooth dot animations: YouTube accepts 60 fps at 12 Mbps, and Meta only requires a *fixed* rate. Use 30 fps if file size or upload compression artifacts matter more. This is not tested on-platform.
- For Reels ads, optionally export a 1440×2560 version (upscaled from the 1206-wide master; nearest-neighbour for pixel content) to match Meta's recommendation. Whether 1080×1920 is penalized was not found.
- Keep music licence-free and own-made (the app's sounds plus self-produced or royalty-free tracks), since Meta bans licensed music in ads.

### Gaps
- **Loudness**: no official LUFS target from TikTok, Meta, YouTube or Pinterest was found (search budget exhausted). A common unofficial practice is about −14 LUFS integrated and −1 dBTP via `loudnorm=I=-14:TP=-1:LRA=11`. This is **unsourced** and should be confirmed.
- **TikTok organic** max upload length, file size and photo-mode limits are not confirmed on an official page (support.tiktok.com redirected to a generic page).
- **Instagram organic** Reels max length and the max carousel item count (often quoted as 3 min and 20 items) are not confirmed on official pages.
- Pinterest "idea pins" were not covered by the fetched official page; they were reportedly merged into standard pins, which is not verified here.
- No official cover-image spec for Reels was fetched.

## 6. Device frames and presentation (frame vs full-bleed, Apple and Android rules, status bar)

### Takeaway
If an iPhone frame is shown, Apple's rules are strict: use Apple-provided product bezels unmodified, latest generation, real app UI, no tilting or animating of the device, copy beside but not on top of it, full status-bar icons, and an establishing shot before any zoom. Full-bleed screen footage with no device sidesteps most of these rules. No evidence was found that either style performs better.

### Cited Findings
- "Use Apple-provided product bezels in all your marketing materials… Always use the latest-generation devices." Images must be used "as is", with no reflections, shadows, cropping, tilting, obstruction, "animating, flipping, or spinning". Copy goes "beside the product images, not on top of them". Straight-on shots are preferred. The device must be at least 200 px tall onscreen. No other manufacturers' devices may appear alongside. No cases. No 3D renderings or illustrations of Apple products. — [Apple Marketing Resources and Identity Guidelines](https://developer.apple.com/app-store/marketing/guidelines/)
- Screen content: "Display your app on the screen as it appears when your app is running". Use the latest OS. Show fictional account data. "If app sequences are shortened, display a 'sequences shortened' disclaimer." "You can use the sounds that your app makes naturally… but don't use the native sounds of the Apple device." Don't show the Home Screen, except widgets "as long as no third-party content is depicted". — [Apple Marketing guidelines](https://developer.apple.com/app-store/marketing/guidelines/)
- Status bar: "should show a full network icon or product designator, a full Wi-Fi icon, and a full battery icon". The app screen may extend over the status bar if the app runs full screen. No specific time (such as 9:41) is mandated. — [Apple Marketing guidelines](https://developer.apple.com/app-store/marketing/guidelines/)
- App Store badge in video: one badge per video; not modified, angled or animated; at least 40 px tall onscreen; clear space of ¼ the badge height; never translated. Apple trademarks are always written in English. Credit lines appear at the end of the video ("… are trademarks of Apple Inc., registered in the U.S. and other countries" outside the US). The artwork licence applies only while the developer is a Developer Program member. No pre-approval is needed, but Apple may request specimens. — [Apple Marketing guidelines](https://developer.apple.com/app-store/marketing/guidelines/)
- A Remotion-based open-source generator (Appshot, MIT) ships `PhoneFrame` and `BrowserFrame` components to wrap screenshots. — [Appshot README](https://cdn.jsdelivr.net/gh/trunghaiy/appshot@main/README.md)

### Inferences
- The Home Screen widget scenes are allowed by Apple only if no third-party content is visible. Record them on a clean simulator Home Screen showing only the app's widgets, or crop to the widget alone.
- Full-bleed, cropped close-ups (dots and grid) do not show an "Apple product image" at all, so the bezel rules mainly apply to "establishing" shots. The native-looking TikTok style favours full-bleed footage anyway.
- Apple's bezels are distributed under the Marketing Agreement, accepted at download. A third-party or self-drawn iPhone frame would conflict with "use Apple-provided product bezels" and the ban on illustrations of Apple products.
- A pixel-art drawn phone is therefore risky if it resembles an iPhone. A generic, clearly non-Apple pixel device or no frame at all is safer.

### Gaps
- No A/B evidence on device frame vs full-bleed performance for short-form social ads.
- The Apple Design Resources bezel files' sizes and formats for iPhone 18-class devices were not checked.
- Android/Google Play brand guidelines for showing Android devices or the Google Play badge in videos were not researched (search budget exhausted).

## 7. Provenance metadata (C2PA) and AI-generated labels

### Takeaway
TikTok auto-labels uploads as AI-generated when they carry C2PA Content Credentials that say so. Plain ffmpeg output carries only `Lavf`/`Lavc` encoder tags, and simctl output only QuickTime/Core Media tags, so a pipeline of real screen footage plus ffmpeg/Pillow should carry nothing that triggers an AI label. Verify with `c2patool` (not installed).

### Cited Findings
- Since 9 May 2024, TikTok reads C2PA Content Credentials to auto-label AI-generated content made on other platforms; content "needs to have the Content Credentials metadata for us to identify and label it". Self-disclosure remains for realistic AI content. — [TikTok Newsroom, 2024-05-09](https://newsroom.tiktok.com/partnering-with-our-industry-to-advance-ai-transparency-and-literacy?lang=en); [Fortune, 2024-05-09](https://fortune.com/2024/05/09/tiktok-deepfakes-ai-labels-content-credentials-adobe/)
- Output metadata from local ffmpeg: format tag `encoder=Lavf63.1.102`, stream tag `encoder=Lavc63.1.102 libx264`, `handler_name=Core Media Video`. Output from simctl: creation_time, `handler_name=Core Media Video`, `encoder=H.264`, brand `qt`. Nothing C2PA-like appears in the tags. — **[Local test, 2026-12-13]**
- `c2patool` verifies MP4 manifests (`--info` for a summary, `--detailed` for the full manifest; a valid file reports "Validated, One manifest"). — [AWS MediaConvert: Verifying C2PA manifests](https://docs.aws.amazon.com/mediaconvert/latest/ug/c2pa-manifest-verification.html); [c2patool README](https://docs.rs/crate/c2patool/0.9.7/source/README.md)
- ffmpeg reportedly discards C2PA data as unknown metadata on transcode, according to a single October 2025 blog. — [mohhh-ok blog, 2025-10-14](https://mohhh-ok.github.io/blog/posts/2025/10-14-c2paffmpegで変換して署名する)

### Inferences
- The only realistic way to pick up an AI label in this pipeline is to import an asset that already carries Content Credentials (for example AI-generated music or images from a tool that signs its outputs) *and* pass it through unchanged. With ffmpeg re-encoding everything, even that is likely stripped. Remotion's final mux is done by ffmpeg too, so the same applies (not verified).
- A cheap check before posting: `exiftool -a -G1 file.mp4 | grep -i -E "c2pa|jumb|credential"`, or a one-off `c2patool file.mp4` from a release binary in the scratch folder (a few tens of MB, not measured).

### Gaps
- No 2025–2026 source on whether YouTube, Meta or Pinterest auto-label from C2PA in uploaded videos, or whether TikTok uses other signals (for example invisible watermarks) on top of C2PA.
- c2patool was not run on actual outputs.

## 8. Published reference pipelines for automated app promo videos and slideshows

### Takeaway
No public pipeline matches this exact stack (simulator capture → ffmpeg/Pillow → localized social variants). The closest are a 2020 simctl + ffmpeg App Preview recipe, Appshot (an MIT Remotion scaffold generating store and web promo videos from code or screenshots), and Maestro's 2025 touch-indicator technique. Commercial GUI tools (RocketSim, StoreCut) cover parts of it.

### Cited Findings
- **mmazzarolo (2020)**: `simctl io booted recordVideo` (h264) → ffmpeg `-c copy` to mp4 → `scale…force_original_aspect_ratio=decrease,pad=886:1920` → `fps=30` → `anullsrc` silent stereo track. It notes the App Preview constraints (15–30 s, ≤30 fps, ≤500 MB, must have audio) and the lack of touch recording. — [DEV: Generating iOS App Previews for the App Store](https://dev.to/mmazzarolo/generating-ios-app-previews-for-the-app-store-k7d)
- **Appshot (MIT)**: an AI-agent "skill" that generates Remotion `.tsx` scenes recreating the app UI with `PhoneFrame`/`BrowserFrame`, or wrapping screenshots via `staticFile()`. It previews with `npm run dev` and exports MP4 with `npm run build` at 30 fps by default. Outputs: App Store iPhone 886×1920, 15–30 s, H.264; Google Play 886×1920; web 1920×1080. It supports Flutter, React Native, Swift and Kotlin projects. It does not record real footage. — [Appshot README](https://cdn.jsdelivr.net/gh/trunghaiy/appshot@main/README.md)
- **Maestro (2025-08-29)**: ShowTime injection to get tap indicators into iOS simulator recordings. — [Maestro blog](https://maestro.dev/blog/showing-tap-indicators-on-ios-recordings)
- **SwiftLee/RocketSim (2024)**: a commercial simulator add-on producing App Preview-ready recordings with touches, bezels and audio. — [SwiftLee](https://www.avanderlee.com/workflow/capture-ios-simulator-video-app-preview/)
- A Fastlane Snapshot-based App Store preview generator exists on GitHub, last updated in 2022 (stale). StoreCut is an iPhone app that turns simulator recordings into previews. — [GitHub topic: edit-videos (Ruby)](https://github.com/topics/edit-videos?l=ruby); [StoreCut on the App Store](https://apps.apple.com/app/id6771805792)

### Inferences
- **Proposed reference pipeline A (zero install, fits 2.7 GB):**
  1. **Capture.** An integration test (demo account, fixed clock) signals the host to run `simctl status_bar override` and `simctl io recordVideo --codec=h264` per scene. It writes a JSON log of tap times and coordinates, plus `simctl io screenshot` stills for slideshows and time-lapses.
  2. **Clean.** ffmpeg normalizes each clip: `fps=60`, `tpad` hold, P3→BT.709 `colorspace`, 1:1 `crop` to 1080×1920 or a keyframed crop for close-ups. Intermediates are short H.264 CRF 18 files, a few MB each.
  3. **Text.** A Python script with Pillow renders per-locale hook PNGs, caption cards and the pixel-cat sign-off from a CSV matrix (locale × hook × theme), using Fusion Pixel SC/TC/latin builds at integer scale.
  4. **Assemble.** ffmpeg `overlay` (with `enable='between(t,a,b)'`) for hooks and the tap dot, `xfade` between scenes, the app's sound effects via `adelay`/`amix` at the logged times, music bed + `loudnorm`, then export to the §5 master spec.
  5. **Slideshows.** Pillow composes 1080×1920 (TikTok) and 1080×1350 (Instagram) slides. The same stills can be turned into a slideshow video with ffmpeg for platforms without photo mode.
  6. **QA.** `ffprobe` checks dimensions, CFR, codec and colour tags. A safe-zone overlay PNG is composited onto a preview frame, and the agent inspects it visually.
- **Pipeline B (richer motion design)**: the same capture, then Remotion compositions with `<OffthreadVideo>` clips and React text components. This costs about 105 MB+ of disk and is free for a solo developer under both the current and the 5.0 licence (headcount ≤3). It is worth it only if pipeline A's text animation proves too limited.
- **Disk budget**: simctl H.264 averages about 2.6 Mbit/s (about 20 MB/minute of capture). Final 15 s exports are about 1–25 MB each. A 100-variant run stays well under 1 GB if intermediates are deleted per batch.

### Gaps
- No indie-developer write-up from 2025–2026 describing a full localized social-ad pipeline from real Flutter footage was found.
- Appshot's maintenance status and the exact GitHub location of its repository were not verified (README read from a CDN mirror).
