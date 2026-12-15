# How loud an app's UI sounds should be, which volume plays them on iOS and Android, and what phone speakers do to them (December 2026)

Context for the report writer: a Flutter app (iOS + Android) plays 18 short synthesized feedback sounds (30 to 615 ms, mostly sine-like tones between about 130 Hz and 1.3 kHz) through `audioplayers` 6. It uses one preloaded player per sound, low-latency mode (SoundPool) on Android, and player volume 1.0. The global context is iOS `AVAudioSessionCategory.ambient`; Android content type `sonification`, usage `assistanceSonification`, no audio focus. Files are 16-bit mono 44.1 kHz WAV, peak-normalised to -5 dBFS (main), -8 dBFS (choices) and -12 dBFS (plain tap). Testers say the sounds are "very loud"; the owner finds them a bit strident.

Evidence labels used below:
- [DOCS]: official platform documentation (Apple Developer, Android Developers, EBU).
- [CODE]: source code read directly. That means AOSP `main` on android.googlesource.com, the `audioplayers` `main` branch on GitHub, and the Flutter engine on GitHub `master`, all as of 2026-12-15.
- [MEASURED]: my own measurement of audio files, with the method given in Q7. Files: Apple's UI sounds as shipped in the **iOS 27.2 simulator runtime** on this Mac (assumed identical to the device copies, not verified); AOSP's stock `data/sounds/effects/ogg`; the app's own `flutter_app/assets/sounds/*.wav`, current branch.
- [VENDOR]: component datasheets and vendor application notes or marketing.
- [COMMENTARY]: blogs, trade press, forum posts, GitHub issues. Treat these as anecdotal unless stated otherwise.
- [SEARCH]: seen only in a search-result snippet; the page itself could not be fetched (often HTTP 403 or a JavaScript-only page) or was not read. Unverified.
- [INFERENCE]: my own reasoning from the cited material.

Pages that could not be read: Audiokinetic's "Loudness and frequency response on popular smart phones" (HTTP 403, a JavaScript shell), Material Design 2 sound pages (JavaScript-only, archive.org blocked), and the Polaris "sounds" page (it now redirects away). Claims from them are [SEARCH].

---

## Q1. What levels do guidelines and professionals recommend for UI/feedback sounds, and how loud are the built-in system sounds?

### Takeaway
No platform guideline gives a number for UI sounds. Apple's HIG, Material and Samsung One UI speak only qualitatively: follow the system volume, keep frequent sounds short and unobtrusive, and match volume to the sound's place in the hierarchy. Game audio has *program* loudness targets (-24 LUFS for console, -18 LUFS for portable; one mobile audio director uses -16, -24 or -28 LUFS depending on output and audience), but I found no sourced per-category offset for UI sounds.

The most concrete benchmark is the system's own sounds. I measured Apple's and AOSP's keyboard and touch clicks at about **-30 to -34 "LUFS-100 ms"** in the files, and AOSP plays its touch sounds a further **-6 dB** down. The app's main sounds measure **-11 to -16** on the same scale, which makes them **roughly 15–20 dB hotter in the file** than the system clicks they sit next to. Being sustained sine tones, they also have far less crest factor than clicks, so the -5 dBFS peak figure hides how dense they are.

### Cited Findings
**Platform and design guidance (qualitative only)**
- Apple HIG, Playing audio: "People expect their volume settings to affect all sound in the system — including music and in-app sound effects — regardless of the method they use to adjust the volume. An exception is the ringer volume on iPhone, which people can adjust separately in Settings." [DOCS] — [Apple HIG: Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio)
- Apple HIG: "Adjust levels automatically when necessary — don't adjust the overall volume. Your app can adjust relative, independent volume levels to achieve a great mix of audio, but the system volume always governs the final output." [DOCS] — [Apple HIG: Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio)
- Apple HIG on silence: in silent mode people "also want to silence nonessential sounds, such as keyboard clicks, sound effects, game soundtracks, and other audible feedback." [DOCS] — [Apple HIG: Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio)
- The HIG gives no numeric level (dBFS, LUFS or relative dB) for in-app sound effects. [DOCS] — [Apple HIG: Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio)
- Material Design 2 (sound choreography): "Each sound should reflect its level of importance in the UI's hierarchy. Adjusting each sound's volume, frequency, spatial positioning, and more creates a rich, cohesive sound." [SEARCH] — [Material: Sound choreography](https://m2.material.io/design/sound/sound-choreography.html)
- Material (applying sound to UI): frequent UI sounds "should generally be shorter than hero sounds and crafted to be played multiple times". UX sounds "should be balanced to accommodate other sounds in the UI and the physical environment." The snippets show no numeric level. [SEARCH] — [Material: Applying sound to UI](https://m2.material.io/design/sound/applying-sound-to-ui.html)
- Samsung One UI sound design: "Auditory fatigue is minimized by carefully considering the frequency and length of each sound"; "The sine waveform is used to provide a soft and clean feel"; "Keyboard input sounds are played quickly and repeatedly." The page states no level and no numbers. [DOCS] — [Samsung One UI: Sound](https://developer.samsung.com/one-ui/sound-and-haptic/sound.html)
- Shopify Polaris (old sound guidance): "sounds on mobile devices should be played at lower levels than on a desktop computer or laptop". [SEARCH] — [Polaris: Sounds (now redirects)](https://polaris-react.shopify.com/design/sounds)
- Google Assistant audio loudness (conversational content): "the average loudness should be -16 LUFS" for stereo and "-19 LUFS" for mono, with a -1.5 dBTP ceiling in the ffmpeg example. The page warns that peak level "is not a good measure of loudness" and that content with "excessively high" or "excessively low" frequencies may sound inconsistent at those levels, so do an ear check. It gives no separate earcon target. [DOCS] — [Google Assistant: Audio loudness](https://developers.google.com/assistant/tools/audio-loudness?hl=en)
- Android XR / AI glasses earcon guide: no loudness figures for app earcons, only system volume floors. Critical earcons play "at a 20% minimum hardware volume floor" and camera earcons "at a 60% minimum hardware volume floor". [DOCS] — [Android Developers: Earcons (AI glasses)](https://developer.android.com/design/ui/ai-glasses/guides/interaction/earcons)

**Game audio program-loudness targets (not UI-specific)**
- ITU-R report BS.2434: typical game loudness "−24±2 LKFS for game consoles and −18±2 LKFS for portable game devices". [SEARCH] — [ITU-R BS.2434-2018](https://www.itu.int/dms_pub/itu-r/opb/rep/R-REP-BS.2434-2018-PDF-E.pdf)
- Audiokinetic (Wwise) mastering guide: mobile/portable target "-18 LUFS Integrated Loudness (+-2LU)", -1 dBTP, LRA ≤ 20. [SEARCH] — [Audiokinetic: Mastering a game with Wwise, part 1](https://audiokinetic.com/en/mastering-a-game-with-wwise-part1)
- Rob Bridgett (audio director, 2015), on mobile loudness:
  - "a single standard for mobile devices seems to make very little practical sense".
  - On the device speaker, "the iTunes 'Soundcheck' loudness of -16.2 LUFS becomes a legitimate benchmark". On headphones in a quiet setting, "-24 LUFS ... will still work great", rising to "-18 LUFS (Sony's Mobile target) or even -16" in noise.
  - For a young child's educational game, "around -28 LUFS (levels I am currently working with ... which still feel quite 'hot' for kid's ears at full device volume)".
  - [COMMENTARY, practitioner] — [Audio Media International: Mobile loudness, an adaptive approach](https://audiomediainternational.com/mobile-loudness-an-adaptive-approach/)
- Bernard Rodrigue (Audiokinetic, 2013): a mobile game "can be played using the device's internal speaker, which has a weak frequency response and can distort easily. In general, mobile games should be mixed with a lower loudness range". [COMMENTARY, practitioner] — [Designing Sound: Different loudness ranges for console and mobile games](https://designingsound.org/2013/02/20/different-loudness-ranges-for-console-and-mobile-games/)

**How Android plays its own UI sounds**
- AOSP `config_soundEffectVolumeDb` = **-6**: "The attenuation in dB applied to the sound effects played through AudioManager.playSoundEffect() when no volume is specified." `config_lockSoundVolumeDb` = **-6** for lock/unlock. [CODE] — [AOSP core/res/values/config.xml](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/res/res/values/config.xml)
- `SoundEffectsHelper` converts that to a linear gain `Math.pow(10, dB/20)`, about 0.5, and calls `mSoundPool.play(..., volFloat, volFloat, ...)` on a SoundPool built with `USAGE_ASSISTANCE_SONIFICATION` / `CONTENT_TYPE_SONIFICATION`. In other words, the system plays its own touch sounds through the same usage as this app, but 6 dB down. [CODE] — [AOSP SoundEffectsHelper.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/audio/SoundEffectsHelper.java)
- The AOSP reference volume curve for the system stream on the speaker tops out at **-6 dB** at 100 %, while the media and ring curves reach 0 dB (see Q3). [CODE] — [AOSP default_volume_tables.xml](https://android.googlesource.com/platform/frameworks/av/+/refs/heads/main/services/audiopolicy/config/default_volume_tables.xml)

**Measurements of system sounds vs the app's sounds** [MEASURED]. The method is in Q7.

`LK100` is the maximum K-weighted loudness over any 100 ms window, in LUFS-like units (not a standard meter reading). `M400` is the maximum EBU momentary loudness (400 ms window, silence-padded), which is what a standard meter shows for such short sounds. `A−U` is A-weighted minus unweighted energy in the loudest 100 ms, in dB; very negative values mean low-frequency content. Dominant frequency is the FFT peak of the loudest 100 ms.

| File | Dur. | Peak dBFS | LK100 | M400 | Dominant | A−U | Energy <400 Hz |
|---|---|---|---|---|---|---|---|
| iOS `key_press_click.caf` | 4 ms | -8.4 | -30.6 | -36.6 | 1.8 kHz | +1.0 | 1 % |
| iOS `key_press_delete.caf` | 15 ms | -8.8 | -29.7 | -35.7 | 720 Hz | -1.1 | 1 % |
| iOS `key_press_modifier.caf` | 19 ms | -8.5 | -30.3 | -36.3 | 1.34 kHz | +0.5 | 1 % |
| iOS `keyboard_press_normal.caf` | 139 ms | -20.0 | -40.0 | -46.0 | 330 Hz | -3.3 | 41 % |
| iOS `keyboard_press_delete.caf` | 217 ms | -20.0 | -34.4 | -40.4 | 440 Hz | -3.7 | 3 % |
| iOS `Tock.caf` | 22 ms | -5.6 | -25.5 | -31.6 | 2.07 kHz | +1.1 | 0 % |
| iOS `lock.caf` | 304 ms | -7.7 | -28.7 | -34.6 | 260 Hz (broadband) | -0.9 | 21 % |
| iOS `focus_change_small.caf` | 331 ms | -25.4 | -37.0 | -43.0 | 810 Hz | -0.7 | 0 % |
| iOS `navigation_push.caf` | 1048 ms | -21.7 | -30.3 | -33.3 | 200 Hz | -7.4 | 99 % |
| iOS `photoShutter.caf` | 518 ms | -10.1 | -25.0 | -28.3 | 1.88 kHz | +0.1 | 0 % |
| iOS `payment_success.caf` | 1407 ms | -11.0 | -20.8 | -25.0 | 2.35 kHz | +1.2 | 0 % |
| iOS `SentMessage.caf` | 494 ms | -7.2 | -14.7 | -20.3 | 420 Hz | -4.6 | 28 % |
| iOS `ReceivedMessage.caf` | 518 ms | -10.1 | -15.2 | -18.9 | 290 Hz | -7.0 | 100 % |
| AOSP `Effect_Tick.ogg` (touch) | 91 ms | -11.9 | -33.9 | -39.9 | 780 Hz | -2.5 | 30 % |
| AOSP `KeypressStandard.ogg` | 106 ms | -14.9 | -32.8 | -38.8 | 550 Hz | -2.1 | 2 % |
| AOSP `KeypressSpacebar.ogg` | 292 ms | -5.3 | -24.3 | -30.3 | 650 Hz | -1.2 | 7 % |
| AOSP `Lock.ogg` | 224 ms | -6.5 | -27.9 | -31.7 | 580 Hz | -0.6 | 2 % |
| AOSP `Unlock.ogg` | 186 ms | -6.9 | -26.2 | -32.0 | 880 Hz | -0.5 | 2 % |
| app `legend_add.wav` | 400 ms | -5.0 | **-11.3** | -15.9 | 1.32 kHz | +0.9 | 0 % |
| app `tracker_create.wav` | 615 ms | -5.0 | -13.3 | -15.5 | 1.0 kHz | +0.1 | 0 % |
| app `tracker_open.wav` | 395 ms | -5.0 | -13.3 | -16.6 | 1.0 kHz | +0.1 | 0 % |
| app `tracker_close.wav` | 375 ms | -5.0 | -13.7 | -17.1 | 1.0 kHz | -1.8 | 32 % |
| app `panel_open.wav` | 155 ms | -5.0 | -14.2 | -20.2 | 620 Hz | -2.5 | 3 % |
| app `dialog_open.wav` | 145 ms | -5.0 | -14.3 | -20.4 | 1.2 kHz | +0.1 | 0 % |
| app `drag_pick.wav` | 165 ms | -5.0 | -14.6 | -20.6 | 760 Hz | -1.5 | 1 % |
| app `dot_fill.wav` | 135 ms | -5.0 | -15.1 | -21.1 | 1.04 kHz | -0.3 | 0 % |
| app `tracker_delete.wav` | 195 ms | -5.0 | -15.1 | -21.0 | 130 Hz | **-12.4** | 100 % |
| app `panel_close.wav` | 155 ms | -5.0 | -15.8 | -21.8 | 210 Hz | -8.4 | 97 % |
| app `dot_erase.wav` | 155 ms | -5.0 | -15.9 | -21.9 | 200 Hz | -8.6 | 98 % |
| app `drag_drop.wav` | 155 ms | -5.0 | -15.9 | -21.9 | 170 Hz | -9.9 | 99 % |
| app `dialog_close.wav` | 145 ms | -5.0 | -16.2 | -22.2 | 250 Hz | -6.9 | 89 % |
| app `select.wav` | 65 ms | -8.0 | -19.6 | -25.6 | 960 Hz | -0.6 | 0 % |
| app `step_next.wav` / `step_prev.wav` | 60 ms | -8.0 | -20.0 / -20.2 | -26.0 / -26.2 | 1.13 kHz / 670 Hz | -0.1 / -0.7 | 0 % |
| app `press.wav` | 50 ms | -12.0 | -24.4 | -30.4 | 1.12 kHz | -0.1 | 0 % |
| app `drag_hover.wav` | 35 ms | -12.0 | -25.4 | -31.4 | 1.14 kHz | +0.4 | 0 % |

Sources for the files: [AOSP data/sounds/effects/ogg](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/data/sounds/effects/ogg/) and the iOS 27.2 simulator runtime's `/System/Library/Audio/UISounds` (local Xcode install, no URL).

- Crest factor (peak minus 100 ms RMS) [MEASURED]: iOS `key_press_click` is -8.4 dBFS peak against -32.6 dBFS RMS, about 24 dB. AOSP `Effect_Tick` is -11.9 against -33.2, about 21 dB. The app's main sounds are -5.0 against about -13.5 to -15.4, only 9–10 dB. The app's `press.wav` is -12.0 against -24.4, about 12 dB.

### Inferences
- [INFERENCE] With equal peak normalisation, the app's sustained sine tones carry about 10–15 dB more energy than a system click with a similar or slightly lower peak. Peak normalising at -5/-8/-12 dBFS therefore does not make them "quiet". On the LK100 scale the app's *quietest* sound (`drag_hover`, -25.4) is about as loud as iOS `Tock.caf` (-25.5), and the main sounds (-11 to -16) sit at the level of iOS's *message sent/received* alerts (-14.7 / -15.2). Those alerts play on the ringer volume, not as UI clicks.
- [INFERENCE] On Android the gap grows at playback. A system touch tick plays at -6 dB file gain (config) and through the system stream. If the app's sounds use the same stream at gain 1.0, they land about 25 dB above the stock tick: (-15) vs (-33.9 - 6).
- [INFERENCE] A defensible starting target, derived from the system sounds rather than from any guideline:
  - plain taps and hovers about -30 to -34 LK100;
  - choices about -26 to -30;
  - "main" confirmations about -20 to -24, i.e. no louder than iOS `payment_success` (-20.8) and well below message alerts.
  - This means roughly -10 to -15 dB on the current main set. It is a hypothesis to verify on devices, not a standard.

### Gaps
- No platform (Apple, Google/Material, Samsung) publishes a numeric level for in-app UI sounds relative to media or notifications. Material's sound pages could not be read in full (JavaScript-only).
- No sourced, typical game-mix offset for UI sounds relative to music/SFX (e.g. "UI bus at -x dB") was found. Only program loudness targets exist.
- I found no third-party *acoustic* (SPL) measurement of iOS keyboard clicks or Android touch sounds as played by phones. The table above measures the files, not the playback. iOS may apply its own gain to system sounds, which is unknown.
- Stereo system files were downmixed by averaging channels. With identical channels a BS.1770 meter would read them about 3 dB higher than the table, so the system-vs-app gap is a few dB smaller than shown if one follows BS.1770 strictly.

---

## Q2. iOS: which volume applies to `ambient`, how silent mode and Focus act, what the buttons change, and how `AudioServicesPlaySystemSound` differs

### Takeaway
With `.ambient` (and `.soloAmbient` / `.playback`) the app's sounds follow the **media volume**, the "Volume" HUD. That is the same level the user sets for videos and music, and the side buttons change it while the app's session is active. The Silent switch / Silent mode and screen lock silence `ambient` and `soloAmbient`; `playback` ignores the Silent switch.

System sounds played through `AudioServicesPlaySystemSound`, including the keyboard click Flutter uses for `SystemSound.click`, follow the **ringer/alerts** level instead. They have no programmatic volume. So the app's sounds are louder than the system clicks whenever media volume sits above ringer volume, which is common for people who watch videos. They also stay as loud as the media volume when the ringer is turned down.

### Cited Findings
- `ambient` category: "sound playback is nonprimary — that is, your app also works with the sound turned off ... audio from other apps mixes with your audio. Screen locking and the Silent switch (on iPhone, the Ring/Silent switch) silence your audio." [DOCS] — [Apple: AVAudioSession.Category.ambient](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/ambient)
- `soloAmbient` is "The default audio session category. Your audio is silenced by screen locking and by the Silent switch", and it is nonmixable. [DOCS] — [Apple: soloAmbient](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/soloambient)
- `playback`: "your app audio continues with the Silent switch set to silent or when the screen locks", and it is nonmixable unless `mixWithOthers` is set. [DOCS] — [Apple: playback](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/playback)
- HIG table: Ambient "Responds to the silence switch. Mixes with other sounds. Doesn't play in the background." Playback "Doesn't respond to the silence switch." [DOCS] — [Apple HIG: Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio)
- Which volume the buttons change, per forum user `theanalogkid` (widely known as Apple Core Audio DTS, though the page does not label the role). [COMMENTARY, Apple DTS presumed]:
  > "If there is no active audio session and nothing is playing, the ringer volume is changed (change with buttons is flipped on which most people forget), HUD will say "Ringer". If the app's audio session is active or actually playing audio we will change its media volume, HUD will say "Volume". The app needs to be in the foreground/active, or playing audio. We recommend apps explicitly use AVAudioSession."

  Source: [Apple Developer Forums thread 70451 (Jan 2017)](https://developer.apple.com/forums/thread/70451)
- `AudioServicesPlaySystemSound`: "Sounds play at the current system audio volume, with no programmatic volume control available; Sounds play immediately; Looping and stereo positioning are unavailable; Simultaneous playback is unavailable: You can play only one sound at a time; The sound is played locally on the device speakers; it does not use audio routing." Files must be ≤ 30 s, linear PCM or IMA4, in .caf/.aif/.wav. [DOCS] — [Apple: AudioServicesPlaySystemSound(_:)](https://developer.apple.com/documentation/audiotoolbox/audioservicesplaysystemsound(_:))
- A developer report that `AudioServicesPlaySystemSound` follows the ringer: "Even when the system volume is max, my app sound effect is still mute if 'ringer and alerts' sound is mute." [SEARCH, anecdotal] — [Apple Developer Forums (thread as surfaced by search)](https://developer.apple.com/forums/thread/678787)
- `AVAudioSession.outputVolume` is "The systemwide output volume set by the user" (0.0–1.0, observable via KVO). "Only the user can directly set the system volume." [DOCS] — [Apple: outputVolume](https://developer.apple.com/documentation/avfaudio/avaudiosession/outputvolume)
- Flutter's `SystemSound.play(SystemSoundType.click)` on iOS calls `AudioServicesPlaySystemSound(kKeyPressClickSoundId)` with `kKeyPressClickSoundId = 1306`. [CODE] — [Flutter engine FlutterPlatformPlugin.mm](https://github.com/flutter/flutter/blob/master/engine/src/flutter/shell/platform/darwin/ios/framework/Source/FlutterPlatformPlugin.mm)
- `audioplayers` on iOS plays through `AVPlayer` and implements `setVolume` as `player.volume = Float(volume)`. The plugin's default iOS category is `.playback`. [CODE] — [audioplayers WrappedMediaPlayer.swift](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_darwin/darwin/audioplayers_darwin/Sources/audioplayers_darwin/WrappedMediaPlayer.swift); [AudioContext.swift](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_darwin/darwin/audioplayers_darwin/Sources/audioplayers_darwin/AudioContext.swift)
- Version change: a press report on WWDC 2026 says iOS 27 adds a setting to decouple alarm volume from ringer volume, and that "Media volume has fortunately been decoupled from that." [SEARCH] — [PhoneArena: iOS 27 alarm vs ringer volume](https://phonearena.com/news/After-nearly-20-Years-Apple-lets-you-separate-alarm-and-ringer-volumes-with-iOS-27_id180996)

### Inferences
- [INFERENCE] With `.ambient`, the app's sounds scale with the media volume. Pressing the side buttons in the app does lower them, once the session is active and audio has played. The issue is the *starting point*. Users often leave media volume high for video, while iOS's own clicks (keyboard, lock) follow the separate ringer level and are about 15 dB quieter in the file (Q1). Testers hear the app at "video loudness".
- [INFERENCE] The Silent switch and Silent mode (Action button on newer iPhones) already mute `.ambient`. That matches the HIG and needs no change. `.playback` would be wrong for UI sounds, since it ignores silent mode.
- [INFERENCE] To *follow the ringer level* like system clicks, the only documented route is `AudioServicesPlaySystemSound` with app-bundled .caf/.wav files registered through `AudioServicesCreateSystemSoundID`. The costs:
  - no per-sound volume, so levels must be baked into the files;
  - one sound at a time;
  - no routing to headphones;
  - it would need a small native channel, since `audioplayers` does not use AudioServices.
  It is the closest equivalent of iOS "keyboard click" behaviour.
- [INFERENCE] `outputVolume` can be read, so an app could attenuate its UI sounds further when media volume is high. Apple's HIG allows "relative, independent volume levels" but not changing the overall volume.

### Gaps
- I found no Apple documentation of the actual dB volume curve for media or ringer steps, or of a "typical" user media-volume setting, so no figure for "expected loudness at a typical setting" exists.
- I could not verify whether Focus modes affect `.ambient` app audio. Apple's documents describe Focus as silencing notifications/calls; no source states anything about in-app audio, so presumably it is unaffected.
- Whether system sound 1306 (Flutter's click) also obeys Settings > Sounds & Haptics > Keyboard Feedback (Sound) is not documented.
- The `AudioServicesPlaySystemSound`/ringer link is documented only by developer reports, not by Apple's text ("current system audio volume").

---

## Q3. Android: which stream each usage maps to, and how silent, vibrate, DND, manufacturers and versions change it

### Takeaway
In AOSP, `USAGE_ASSISTANCE_SONIFICATION` maps to **STREAM_SYSTEM**. On phones (voice-capable platform) STREAM_SYSTEM's volume is **aliased to the ring volume**. The reference curve then attenuates it to at most **-6 dB** at 100 % ring volume. The stream is muted in **silent and vibrate** ringer modes and, by default, under **Do Not Disturb**: the system category is off in the default DND policy.

When nothing is playing, the volume keys change **media (STREAM_MUSIC)**, not ring. A tester who presses "volume down" in the app therefore changes nothing for these sounds. Their loudness depends on the ring volume, which many people keep high to hear calls.

`USAGE_MEDIA` and `USAGE_GAME` map to STREAM_MUSIC (media volume, keys work, DND allows media by default, not muted by vibrate). `USAGE_NOTIFICATION` maps to STREAM_NOTIFICATION. Samsung One UI breaks the AOSP alias with a separate **System** slider.

### Cited Findings
- `AudioAttributes.toVolumeStreamType` legacy switch: `USAGE_MEDIA`, `USAGE_GAME`, `USAGE_ASSISTANCE_NAVIGATION_GUIDANCE`, `USAGE_ASSISTANT` → `STREAM_MUSIC`; `USAGE_ASSISTANCE_SONIFICATION` → `STREAM_SYSTEM`; `USAGE_NOTIFICATION` (and the communication/event variants) → `STREAM_NOTIFICATION`; `USAGE_NOTIFICATION_RINGTONE` → `STREAM_RING`; `USAGE_ALARM` → `STREAM_ALARM`. When product strategies exist (the modern case), the mapping is delegated to `AudioProductStrategy.getLegacyStreamTypeForStrategyWithAudioAttributes`. [CODE] — [AOSP AudioAttributes.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/AudioAttributes.java)
- AOSP reference engine product strategies (phone): `AUDIO_USAGE_ASSISTANCE_SONIFICATION` → `streamType="AUDIO_STREAM_SYSTEM" volumeGroup="system"`, inside `STRATEGY_MEDIA` (routed like media). `AUDIO_USAGE_MEDIA` and `AUDIO_USAGE_GAME` → `AUDIO_STREAM_MUSIC`, `volumeGroup="music"`. `AUDIO_USAGE_NOTIFICATION` → `AUDIO_STREAM_NOTIFICATION`. [CODE] — [AOSP audio_policy_engine_product_strategies.xml (phone example)](https://android.googlesource.com/platform/frameworks/av/+/refs/heads/main/services/audiopolicy/enginedefault/config/example/phone/audio_policy_engine_product_strategies.xml)
- Stream aliases:
  - `STREAM_VOLUME_ALIAS_VOICE` (phones) maps STREAM_SYSTEM → `STREAM_RING`. `STREAM_VOLUME_ALIAS_DEFAULT` (tablets/other) also maps STREAM_SYSTEM → `STREAM_RING`. TVs map everything to `STREAM_MUSIC`.
  - With `config_handleVolumeAliasesUsingVolumeGroups` (AOSP default `false`), no aliasing applies and STREAM_SYSTEM keeps its own volume.
  - In current AOSP `main`, `mNotifAliasRing` defaults to `false`, so STREAM_NOTIFICATION is *not* aliased to ring, but STREAM_SYSTEM still is.
  - [CODE] — [AOSP AudioService.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/audio/AudioService.java); [config.xml](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/res/res/values/config.xml)
- `AudioManager.getUiSoundsStreamType()` (hidden API) Javadoc: "Get the stream type whose volume is driving the UI sounds volume. UI sounds are screen lock/unlock, camera shutter, key clicks... It is assumed that this stream type is also tied to ringer mode changes." [CODE] — [AOSP AudioManager.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/AudioManager.java)
- Ringer mode: the default `MODE_RINGER_STREAMS_AFFECTED` = RING | NOTIFICATION | SYSTEM | SYSTEM_ENFORCED, so STREAM_SYSTEM is muted in silent and vibrate modes. [CODE] — [AOSP AudioService.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/audio/AudioService.java)
- Volume keys with no playback: `DEFAULT_VOL_STREAM_NO_PLAYBACK = AudioSystem.STREAM_MUSIC`. On voice platforms, `getActiveStreamType` returns RING or NOTIFICATION only if those streams were recently active, otherwise STREAM_MUSIC. [CODE] — [AOSP AudioService.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/audio/AudioService.java)
- Do Not Disturb: `USAGE_ASSISTANCE_SONIFICATION` is `SUPPRESSIBLE_SYSTEM`. It is muted when `zenAlarmsOnly || (zenPriorityOnly && !allowSystem)` or in total silence, with vibration left untouched ("normally DND will only restrict touch sounds, not haptic feedback/vibrations"). `USAGE_MEDIA`/`USAGE_GAME` are `SUPPRESSIBLE_MEDIA`. Defaults: `DEFAULT_ALLOW_SYSTEM = false`, `DEFAULT_ALLOW_MEDIA = true`. [CODE] — [AOSP ZenModeHelper.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/notification/ZenModeHelper.java); [ZenModeConfig.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/service/notification/ZenModeConfig.java)
- AOSP reference speaker volume curves, in millibels (index % → dB):
  - `AUDIO_STREAM_SYSTEM` → `DEFAULT_SYSTEM_VOLUME_CURVE`: 1 → -24, 33 → -18, 66 → -12, 100 → **-6 dB**.
  - `AUDIO_STREAM_RING`: 1 → -29.7, 33 → -20.1, 66 → -10.2, 100 → 0 dB.
  - `AUDIO_STREAM_MUSIC` → `DEFAULT_DEVICE_CATEGORY_SPEAKER_VOLUME_CURVE`: 1 → -58, 20 → -40, 60 → -17, 100 → 0 dB.
  - [CODE] — [AOSP default_volume_tables.xml](https://android.googlesource.com/platform/frameworks/av/+/refs/heads/main/services/audiopolicy/config/default_volume_tables.xml); [audio_policy_volumes.xml](https://android.googlesource.com/platform/frameworks/av/+/refs/heads/main/services/audiopolicy/config/audio_policy_volumes.xml)
- The system's own touch sounds go through `playSoundEffect`, which "uses the UI settings to determine whether sounds are heard or not" (the Touch sounds switch), plus the -6 dB `config_soundEffectVolumeDb` (Q1). An app's own SoundPool playback with the sonification usage is not gated by that switch. The Touch sounds check lives in `playSoundEffect`, not in the stream. [CODE] — [AOSP AudioManager.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/AudioManager.java)
- Flutter's `SystemSound.play(SystemSoundType.click)` on Android calls `view.playSoundEffect(SoundEffectConstants.CLICK)`, which is the system route. [CODE] — [Flutter engine PlatformPlugin.java](https://github.com/flutter/flutter/blob/master/engine/src/flutter/shell/platform/android/io/flutter/plugin/platform/PlatformPlugin.java)
- Samsung One UI 7: "Sounds and vibration > Volume > Ringtone, Media, Notifications, System", and "The sound settings in One UI 7 operate separately from the media volume by design." (page updated 3 May 2025) [DOCS] — [Samsung support (AE)](https://www.samsung.com/ae/support/mobile-devices/why-are-media-sounds-still-audible-despite-selecting-vibrate-or-mute-in-one-ui-7/)
- Samsung says the System category covers "touch interactions, charging, changing the sound mode, Samsung Keyboard". [SEARCH] — [Samsung US support](https://www.samsung.com/us/support/answer/ANS10002549/)
- Galaxy S22 user report: a sound kept playing with one slider at zero and stopped only when ringtone volume was lowered. [SEARCH, anecdotal] — [Samsung Community](https://us.community.samsung.com/t5/Galaxy-S22/Notifications-volume-on-only-when-ringer-volume-on/td-p/3266031)

### Inferences
- [INFERENCE] With `assistanceSonification` on a Pixel-like (AOSP-aliased) phone, the app's sounds play at "ring volume minus 6 dB" per the reference curve. At ring 100 % that is -6 dB and at about 66 % it is -12 dB. Media at a typical mid setting (50 %) sits near -23 dB on the reference speaker curve. So the same file can be **about 10–17 dB louder** through the sonification usage than through the media usage, and the in-app volume keys (media) do not touch it. This is the most likely mechanical cause of "very loud" on Android, on top of the hot files (Q1).
- [INFERENCE] The same choice gives correct "respect silent/vibrate/DND" behaviour, which `USAGE_MEDIA`/`USAGE_GAME` would lose: media is not muted by vibrate and is allowed by DND by default. Switching usage is therefore a trade-off between loudness control (media keys) and silence etiquette (ringer mode).
- [INFERENCE] On Samsung One UI the System slider is independent. Its default position is unknown, but users rarely touch it, so loudness there depends on that hidden slider. Neither the ring nor the media keys used in the app will move it.
- [INFERENCE] OEMs ship their own `audio_policy_volumes.xml`. The -6 dB system ceiling is the AOSP reference, not a guarantee on every phone.

### Gaps
- I did not find in which Android release `DEFAULT_VOL_STREAM_NO_PLAYBACK` became STREAM_MUSIC on phones, or when `mNotifAliasRing` changed its default. Only the current `main` behaviour is confirmed.
- No sourced survey of OEM volume curves for STREAM_SYSTEM (Samsung, Xiaomi, Oppo and others), and no default index for Samsung's System slider.
- Whether a short STREAM_SYSTEM playback makes the next volume key press target ring/system on any OEM is not documented. In AOSP code, only RING and NOTIFICATION activity override the default.

---

## Q4. What `audioplayers` 6 actually does (volume, AudioContext, low latency, usage types), known issues, and the alternatives

### Takeaway
`audioplayers` passes the `AudioContextAndroid` usage and content type straight into `AudioAttributes`. Low-latency mode builds a shared `SoundPool` per distinct attributes. `setVolume` and the `play(volume:)` value are **linear gains (0–1)** passed to `SoundPool.play` / `setVolume` on Android and to `AVPlayer.volume` on iOS. 0.5 is therefore -6 dB, 0.25 is -12 dB and 0.1 is -20 dB, applied on top of the stream's system volume. The plugin's "respectSilence" convenience maps Android to the *ringtone* usage and iOS to `.ambient`. Open issues report volume surprises, all anecdotal. `flutter_soloud` adds runtime DSP (limiter, parametric EQ) and buses with their own volume if level shaping at runtime were wanted.

### Cited Findings
- `AudioContextAndroid` defaults: `contentType = CONTENT_TYPE_MUSIC`, `usageType = USAGE_MEDIA`, `audioFocus = AUDIOFOCUS_GAIN`, `audioMode = MODE_NORMAL`. `buildAttributes()` = `AudioAttributes.Builder().setUsage(usageType).setContentType(contentType)`. [CODE] — [audioplayers AudioContextAndroid.kt](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_android/android/src/main/kotlin/xyz/luan/audioplayers/AudioContextAndroid.kt)
- Low latency (`SoundPoolPlayer`):
  - one `SoundPool.Builder().setAudioAttributes(attrs).setMaxStreams(maxStreams)` is created per distinct `AudioAttributes` and shared;
  - start uses `soundPool.play(soundId, wrappedPlayer.volume, wrappedPlayer.volume, 0, loop, rate)`;
  - `setVolume` only applies if a stream is playing: `streamId?.let { soundPool.setVolume(it, left, right) }`.
  - [CODE] — [audioplayers SoundPoolPlayer.kt](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_android/android/src/main/kotlin/xyz/luan/audioplayers/player/SoundPoolPlayer.kt)
- `WrappedPlayer`: `volume = 1.0f` by default. Balance is applied as `left = min(1, 1 − balance) × volume`, `right = min(1, 1 + balance) × volume`. [CODE] — [audioplayers WrappedPlayer.kt](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_android/android/src/main/kotlin/xyz/luan/audioplayers/player/WrappedPlayer.kt)
- `AudioContextConfig.respectSilence`: "On Android, this will mandate the `USAGE_NOTIFICATION_RINGTONE` usage type. On iOS, setting this mandates the [AVAudioSessionCategory.ambient] category". On iOS it is "silenced by rings, ... by the Silent switch, ... by screen locking". [CODE] — [audioplayers audio_context_config.dart](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_platform_interface/lib/src/api/audio_context_config.dart)
- Plugin docs for the enum: `assistanceSonification(13)` is "Usage value to use when the usage is sonification, such as with user interface sounds". `sonification(4)` covers sounds "mostly synthesized or short Foley sounds", mirroring Android's Javadoc. [CODE] — [audioplayers audio_context.dart](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_platform_interface/lib/src/api/audio_context.dart); [AOSP AudioAttributes.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/AudioAttributes.java)
- Android `SoundPool.play`/`setVolume`: "leftVolume left volume value (range = 0.0 to 1.0)". [CODE/DOCS] — [AOSP SoundPool.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/SoundPool.java)
- `MediaPlayer.setVolume`: "the passed volume values are raw scalars in range 0.0 to 1.0. UI controls should be scaled logarithmically." The Javadoc recommends this API "for balancing the output of audio streams within an application" rather than changing stream volume. [CODE/DOCS] — [AOSP MediaPlayer.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/MediaPlayer.java)
- iOS `setVolume` → `AVPlayer.volume`, default 1.0 (Q2). [CODE] — [audioplayers WrappedMediaPlayer.swift](https://github.com/bluefireteam/audioplayers/blob/main/packages/audioplayers_darwin/darwin/audioplayers_darwin/Sources/audioplayers_darwin/WrappedMediaPlayer.swift)
- Open issues (all [COMMENTARY], anecdotal, unresolved):
  - [#1812](https://github.com/bluefireteam/audioplayers/issues/1812): "Audioplayer Does Not Respect Volume On Android ... Sound plays very loud even when the phone has been set to the lowest volume" (v5.2.1).
  - [#1849](https://github.com/bluefireteam/audioplayers/issues/1849): with `AndroidUsageType.notificationRingtone`, playback "changes with the media volume, not the ring volume" (v6.1.0).
  - [#1651](https://github.com/bluefireteam/audioplayers/issues/1651): `play(..., volume: 0)` ignored, Linux.
  - [#1801](https://github.com/bluefireteam/audioplayers/issues/1801): low volume on iOS after repeated plays.
  - [#1986](https://github.com/bluefireteam/audioplayers/issues/1986) (closed 2026): `setVolume` had no effect on mono sources in the ExoPlayer backend.
- `flutter_soloud` 5.6.0 (pub.dev, Dec 2026):
  - "Low latency, high performance audio";
  - effects include "reverb, echo, limiter, parametric equalizer, pitch shift ...";
  - mixing buses with "their own volume, filters";
  - `playClocked` for "sub-millisecond spaced playback".
  - The pub page says nothing about the iOS session category or Android audio attributes.
  - [CODE/DOCS] — [pub.dev: flutter_soloud](https://pub.dev/packages/flutter_soloud)

### Inferences
- [INFERENCE] In the app's setup, the effective Android level is file gain × player volume (1.0) × STREAM_SYSTEM index (ring-aliased) × OEM curve. The only knobs the app controls are the file and the player volume, both linear. A fixed `setVolume(0.3)` is ≈ -10.5 dB and works identically to lowering the files, at the cost of nothing except 16-bit resolution headroom (negligible at these levels). Pass it in `play(volume:)` or set it before playing in low-latency mode, since `setVolume` only reaches an already-playing stream.
- [INFERENCE] Because one SoundPool is shared per attribute set, giving a few sounds a different usage creates a second pool. That works but doubles pools.
- [INFERENCE] Issue #1849 may reflect OEM aliasing or the SoundPool path. It is not evidence that the AOSP mapping above is wrong.

### Gaps
- `just_audio` and `soundpool` (Flutter) were not researched; they are not needed for the loudness question, since any player ends up at the same stream/usage choice.
- No measured latency comparison between `audioplayers` low-latency and `flutter_soloud` was found.

---

## Q5. What phone loudspeakers do to such sounds (frequency response, resonance, limiting) and what sound designers advise

### Takeaway
Phone speakers are microspeakers in tiny closed boxes. Datasheets put the **in-box resonance (F0) around 800–1000 Hz**, and practitioner rules of thumb say output "begins to drop off around 800 Hz". Below F0 output falls steeply, so a 200 Hz tone is reproduced weakly (mostly as harmonics/distortion) while 1–2 kHz tones come through at full sensitivity, near the ear's most sensitive band. Phones also run "smart amplifiers" that model cone excursion and coil temperature and push the speaker to its limit, then attenuate (limit) when needed.

For this app, the low sounds (dot_erase, drag_drop, panel_close, tracker_delete, dialog_close: 89–100 % of energy below 400 Hz) are heavily attenuated on the speaker. The 1–1.3 kHz sounds (dot_fill, dialog_open, tracker_create/open, legend_add) are not, which explains both "loud" and "strident".

### Cited Findings
- Knowles DONAU 2403 260 00107 (11 × 15 × 3.5 mm speaker "for ... music phones and smartphones"):
  - "Low resonance frequency (800Hz) in 1cm³ closed back cavity"; f0 = 800 Hz ±7.5 % (1 cm³, 420 mW);
  - 450 Hz ±18 % open back;
  - sensitivity 73 ± 2 dB (1 W / 1 m).
  - [VENDOR datasheet] — [Knowles 2403-260-00107 (Digi-Key)](https://mm.digikey.com/Volume0/opasdata/d220001/medias/docus/533/2403-260-00107.pdf)
- Kingstate KDSG151108Q-IP8 micro speaker box: F0 = 500 Hz ±20 % (free) and **1000 Hz ±15 % in closed box**. Output SPL is 85 ± 3 dB at 0.7 W / 0.1 m, specified **at 2.0 kHz** in a closed box; rated 0.7 W, max 1.0 W. [VENDOR datasheet] — [Kingstate KDSG151108Q-IP8 (TI E2E)](https://e2e.ti.com/cfs-file/__key/communityserver-discussions-components-files/6/KDSG151108Q_2D00_IP8.pdf)
- Michael White (Waves blog, 24 May 2018):
  - "The response of many cell phone speakers begins to drop off around 800 Hz". Tablets go to about 400 Hz and laptops about 200 Hz.
  - Check mixes with high-pass points at "200 Hz, 400 Hz & 800 Hz at a 6 dB per octave slope".
  - "Attack boosts in the 700 Hz to 2 kHz range offer the best balance of important localization cues without harshness".
  - "Checking your mix in mono is critical".
  - [COMMENTARY, practitioner/vendor] — [Waves: 8 tips for great sounding mixes on small speakers](https://www.waves.com/tips-for-great-mixes-on-small-speakers)
- A US patent on smartphone audio measurement reports poor low-frequency response, and a near-field response "fairly uniform above roughly 700 Hz". [SEARCH] — [USPTO 10805754](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/10805754)
- Audiokinetic: "the built-in speaker output of industry standard mobile phones will clip when the sound sample's RMS goes above -8 dB". [SEARCH; the page returned 403, so context such as volume setting and phones is unknown] — [Audiokinetic: Loudness and frequency response on popular smart phones](https://audiokinetic.com/en/blog/loudness-and-frequency-response-on-popular-smart-phones)
- GSMArena's speaker test (4 March 2020) measures loudness in relative LUFS plus a sweep-based response on a ±30 dB chart. It notes that the loudest phone in its database (ROG Phone II, Outdoor mode) had weaker bass than the iPhone 11 Pro, "a trade-off for loudness". [COMMENTARY, consumer lab] — [GSMArena labs: new speaker test](https://m.gsmarena.com/gsmarena_labs_new_loudspeaker_test-news-41789.php)
- Smart amplifiers / speaker protection, from vendor application notes [VENDOR/SEARCH]:
  - Continuous real-time tracking of excursion and temperature from the voltage and current at the amplifier replaces a static limit — [TI: Kucic, SSZT848](https://ti.com/document-viewer/lit/html/SSZT848).
  - "once the estimated excursion exceeds the limit Xmax, the input signal is attenuated", and voice-coil temperature is estimated from dissipated power and a thermal model — [TI SLAAE48 (TAS5825M)](https://www.ti.com/document-viewer/lit/html/SLAAE48/GUID-12742138-6F6E-4E70-88E3-C9BE476D4842).
  - ADI claims "up to a 2.5× SPL increase and significantly deeper bass", and notes a micro speaker's size "confines its response to the treble frequency range, producing a tinny audio response" — [Analog Devices: Unleash the full potential of your micro speakers](https://www.analog.com/en/resources/technical-articles/unleash-the-full-potential-of-your-micro-speakers.html).
- Designer advice:
  - Bernard Rodrigue (Audiokinetic, 2013): the internal speaker "has a weak frequency response and can distort easily" — [Designing Sound](https://designingsound.org/2013/02/20/different-loudness-ranges-for-console-and-mobile-games/).
  - Sonarworks suggests a band-pass "between 400Hz and 6KHz" to imitate small speakers [SEARCH] — [Sonarworks](https://www.sonarworks.com/soundid-reference/blog/learn/make-your-mix-sound-great-on-small-speakers).
  - Mighty Bear Games: "mobile phone speakers have problems with sound effects that are heavy on bass", and simultaneous effects "stack up quickly" [SEARCH] — [Medium: Mighty Bear Games](https://medium.com/mighty-bear-games/quick-tips-for-mobile-game-audio-success-eac6b5f38bd9).
  - A sound designer's blog uses 800/400/200 Hz check filters and "if your work sounds good in mono, it will translate nicely to mobile speakers" [SEARCH] — [Oliver Smith: How to make your mobile game sound better](https://oliver-smith-zef4.squarespace.com/blog/how-to-make-your-mobile-game-sound-better).
- [MEASURED] The app's spectral split (table in Q1):
  - Five sounds have their dominant component at 130–250 Hz with 89–100 % of energy below 400 Hz: tracker_delete 130 Hz, drag_drop 170 Hz, dot_erase 200 Hz, panel_close 210 Hz, dialog_close 250 Hz.
  - The rest sit at 620 Hz–1.32 kHz with ~0 % below 400 Hz.
  - None has significant energy in 2–5 kHz (≤ 2 %), unlike iOS `Tock` (76 %) and `payment_success` (94 %).

### Inferences
- [INFERENCE, textbook closed-box behaviour, not sourced here] Below F0 a sealed microspeaker rolls off at about 12 dB/octave. Taking F0 ≈ 800–1000 Hz:
  - a 200 Hz fundamental is about 2 octaves down, roughly -20 to -26 dB relative to 1 kHz before any DSP bass boost, so on the speaker such sounds are heard mostly through their harmonics or the amplifier's distortion;
  - 500 Hz is roughly -8 to -10 dB;
  - 1 kHz is at or near the resonance peak, with full output;
  - 2 kHz sits in the specified sensitivity band (the datasheet SPL is quoted at 2 kHz) and close to the ear's most sensitive 2–5 kHz region.
- [INFERENCE] Peak-equal files therefore play very unequally: the 1 kHz sounds dominate and the 200 Hz ones nearly vanish. If the designer then raised the low sounds, the speaker or its smart-amp limiter is pushed into distortion and limiting, which adds harshness.
- [INFERENCE] The "strident" impression probably comes from the 1–1.3 kHz pure tones at -5 dBFS peak: near the speaker's resonance, high in level, sine-pure, and with fast onsets. It is unlikely to come from 2–4 kHz content, which the set barely has. "Rounder" versions should lower level and soften the attack. They could move fundamentals to about 600–900 Hz with a quiet upper harmonic, rather than adding 2–4 kHz energy.
- [INFERENCE] A sine with -5 dBFS peak has about -8 dBFS RMS in its sustained part. That is exactly the "-8 dB RMS" region where Audiokinetic reportedly saw phone speakers clip at full volume (an unverified snippet).

### Gaps
- No independent, published acoustic measurement of a current iPhone or Pixel/Galaxy loudspeaker frequency response with numeric -3 dB points was found or readable. The GSMArena charts exist per phone but no general figures were extracted, and the Audiokinetic study was blocked.
- No source documents the actual DSP (bass enhancement, multiband limiting, loudness compensation) Apple or Samsung apply to the built-in speaker, or whether it depends on the volume step.
- The 12 dB/octave figure is standard loudspeaker theory, but I did not fetch a citation for it.

---

## Q6. Practical levers an app has, and their trade-offs

### Takeaway
The biggest, safest levers are content-side: lower the set by about 10–15 dB, equalise by perceived loudness rather than peak, and move or strengthen the low sounds so they survive the speaker. A routing decision then follows. On Android, `assistanceSonification` gives correct silent/vibrate/DND behaviour but ties loudness to the ring volume and ignores the in-app volume keys. `media`/`game` gives the volume keys back but loses ringer-mode muting. On iOS, `.ambient` is correct and keeps media volume; following the ringer requires `AudioServicesPlaySystemSound`. An on/off switch is the baseline; a level setting (e.g. three steps) is cheap to add with `setVolume`.

### Cited Findings
- Apple allows relative in-app levels but not changing the system volume: "Your app can adjust relative, independent volume levels ... but the system volume always governs the final output." Apple also recommends the system volume view (`MPVolumeView`) for user adjustments. [DOCS] — [Apple HIG: Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio)
- Android recommends per-player volume "for balancing the output of audio streams within an application" (rather than `setStreamVolume`), with logarithmic UI scaling. [CODE/DOCS] — [AOSP MediaPlayer.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/media/java/android/media/MediaPlayer.java)
- The system route for clicks exists in Flutter, via `SystemSound.play(SystemSoundType.click)`:
  - Android: `playSoundEffect(CLICK)`, which obeys the Touch sounds switch, the -6 dB effect gain and the ring-aliased system volume;
  - iOS: `AudioServicesPlaySystemSound(1306)`, which follows the ringer level.
  - It plays the *system's* click sound, not the app's.
  - [CODE] — [Flutter PlatformPlugin.java](https://github.com/flutter/flutter/blob/master/engine/src/flutter/shell/platform/android/io/flutter/plugin/platform/PlatformPlugin.java); [FlutterPlatformPlugin.mm](https://github.com/flutter/flutter/blob/master/engine/src/flutter/shell/platform/darwin/ios/framework/Source/FlutterPlatformPlugin.mm)
- Usage consequences on Android (Q3):
  - `MEDIA`/`GAME` mean the media stream, adjustable with keys, not muted by vibrate, and allowed in DND by default;
  - `ASSISTANCE_SONIFICATION` means the system stream (ring-aliased), muted in silent/vibrate and blocked by default in DND priority mode;
  - `NOTIFICATION` means the notification stream, which is muted by DND.
  - [CODE] — [AOSP AudioService.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/audio/AudioService.java); [ZenModeHelper.java](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/notification/ZenModeHelper.java)
- Adaptive loudness by output route (speaker vs headphones) and ambient noise is advocated by Bridgett (Q1): use different targets per route, e.g. -16 LUFS on the speaker versus -24 on headphones. [COMMENTARY] — [Audio Media International](https://audiomediainternational.com/mobile-loudness-an-adaptive-approach/)
- Microsoft's Windows UX guide on sound suggests temporarily reducing other sounds when an app plays an informative sound. Desktop context, marginal relevance. [SEARCH] — [Microsoft: Sound (Windows UX guide)](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound)

### Inferences
Levers, roughly in order of payoff:
1. **Lower the files** by about 10–15 dB on the main sounds and less on the already quiet taps. The aim is an LK100 ladder of about -30/-26/-22 (tap/choice/main), anchored to the system sounds (Q1). This is zero-risk and portable across platforms and routes. The cost is that the sounds are quieter on headphones too, which is probably desirable for UI sounds.
2. **Equalise by perceived loudness, not peak.** Measure a short-window K- or A-weighted maximum (Q7) and match within ±1–2 dB per tier. Check that the low sounds still read on a phone speaker: either move their fundamentals up to about 400–700 Hz, or add a quiet 2nd/3rd harmonic so the pitch is perceived through the missing fundamental. Do not boost the 200 Hz content.
3. **A fixed player volume below 1.0** (e.g. 0.3 ≈ -10.5 dB) does the same as 1 in code. It is useful for a quick A/B with testers because files need not be re-rendered. In low-latency mode, set it before or with `play`.
4. **An in-app level setting** (Off / Quiet / Normal, mapped to e.g. 0 / 0.25 / 0.5 linear) is cheap. It addresses users who keep media or ring volume high. It complements, and does not replace, a sensible default.
5. **Routing on Android.**
   - Keeping `assistanceSonification` is correct etiquette, but its loudness follows ring volume (often high) with a -6 dB ceiling on the AOSP curve, and the in-app keys do not affect it. Lower files are then essential.
   - Switching to `media`/`game` would make the keys work and usually play quieter (media is mid-scale for most people), but the sounds would play in vibrate mode and in DND unless the app checks `AudioManager.getRingerMode()` itself. That is an app-side check, not sourced here as a pattern.
6. **Routing on iOS.**
   - `.ambient` is right.
   - Following the ringer like keyboard clicks requires `AudioServicesPlaySystemSound` with bundled files. That means no per-sound volume, one sound at a time and no headphone routing. It is probably not worth it once the files are at system-click levels.
   - Reading `outputVolume` to attenuate further at high media volume is possible but non-standard.
7. **Do not try to EQ around the speaker at runtime** (e.g. `flutter_soloud` filters) unless needed. Fixing the content is simpler.

### Gaps
- I did not obtain sourced descriptions of how well-known apps handle UI sound level (on/off only vs slider vs following system). No reliable source was found in the time budget, and claims from memory are excluded.
- No source quantifies user preference for UI sound levels on phones (no listening studies found).

---

## Q7. How to measure and equalise the loudness of very short sounds

### Takeaway
Standard loudness meters integrate over 400 ms (momentary) or 3 s (short-term). Integrated loudness gates on 400 ms blocks and discards incomplete blocks. Sounds of 30–300 ms therefore read low or are undefined, and the reading depends on the silence padding. Use instead a **maximum K-weighted (or A-weighted) energy over a short sliding window (about 50–100 ms)**, with a fixed rule, and compare all sounds on the same rule. For very short sounds remember that perceived loudness also grows with duration up to roughly 100–200 ms (about 3 dB per halving in the energy model), so ear-check the shortest ones. A time-varying loudness model (Glasberg–Moore type) is the rigorous option.

### Cited Findings
- EBU Tech 3341 (November 2023):
  - "The Momentary Loudness uses a sliding rectangular time window of length 0.4 s. The measurement is not gated."
  - "The Short-term Loudness uses a sliding rectangular time window of length 3 s."
  - Integrated loudness uses "400 ms blocks with a constant overlap ... of 75%", an absolute gate at -70 LUFS and a relative gate 10 LU below, and "If the end of an integrated loudness measurement lies within a gating block, the incomplete gating block shall be discarded."
  - "There may be cases where it is relevant to use other window lengths or time constants than those specified above. This is allowed ... but it should be clearly indicated".
  - BS.1771's IIR momentary meter and the EBU rectangular one "can differ by up to 2 LU".
  - [DOCS] — [EBU Tech 3341](https://tech.ebu.ch/docs/tech/tech3341.pdf)
- Google's Assistant loudness guide: peak level "is not a good measure of loudness". It suggests an ear check for content with extreme frequencies. [DOCS] — [Google Assistant: Audio loudness](https://developers.google.com/assistant/tools/audio-loudness?hl=en)
- Temporal integration of loudness [SEARCH, abstracts/snippets only, full texts not read]:
  - An energy model "predicts that loudness can be maintained if a halving of the duration is compensated for by a doubling of the intensity", so "a level difference of 3 dB must be expected for very short pulse durations" — [Loudness of tone pulses in a free field (core.ac.uk)](https://core.ac.uk/download/13720064.pdf).
  - Algom, Rubin & Cohen-Raz (1989): short-tone loudness is a power function of intensity and duration with exponents of about 0.2 and 0.3 — [Perception & Psychophysics (Springer)](https://link.springer.com/article/10.3758/BF03204975).
  - The amount of temporal integration depends on level, being largest at moderate levels, per work by Buus and colleagues on 5 kHz tones comparing 2 ms and 250 ms — [PMC (as surfaced by search)](https://pmc.ncbi.nlm.nih.gov/articles/PMC3138798).
- [MEASURED] Method used in Q1, reproducible:
  - Decode with ffmpeg to 48 kHz mono float, averaging the channels.
  - Apply the BS.1770 K-weighting biquads at 48 kHz (shelf b = [1.53512485958697, -2.69169618940638, 1.19839281085285], a = [1, -1.69065929318241, 0.73248077421585]; high-pass b = [1, -2, 1], a = [1, -1.99004745483398, 0.99007225036621]). Loudness = -0.691 + 10·log10(mean square).
  - `LK100` = max over 100 ms windows, 5 ms hop. `M400` = max over 400 ms windows, 10 ms hop, after 400 ms of silence padding.
  - A-weighting comes from the IEC analytic A(f) applied to the FFT of the loudest unweighted 100 ms.
  - Result on this set: `M400` reads 6.0 dB below `LK100` for every sound of up to about 200 ms (e.g. dot_fill -15.1 vs -21.1, drag_hover -25.4 vs -31.4). That 6 dB is simply 10·log10(400/100), the energy diluted over the longer window. The gap shrinks for 400–600 ms sounds (tracker_create -13.3 vs -15.5). So a standard momentary meter under-reads short sounds, by an amount set mostly by window length versus sound duration, not by how loud they sound.
  - Script: `/private/tmp/claude-501/s/447246582162/scratchpad/scripts/measure.py` (scratchpad, may be cleared).

### Inferences
- [INFERENCE] For a UI set, a practical recipe:
  1. Measure `LK100` (or a 50 ms variant for the 30–60 ms taps) on every file.
  2. Set tier targets (e.g. tap -30, choice -26, main -22).
  3. Gain each file to its target.
  4. Penalise low-frequency sounds by their A-weighting deficit, or better by a phone-speaker high-pass simulation (e.g. 2nd-order high-pass at 800 Hz), so they are judged as heard on the speaker.
  5. Confirm by ear on at least one iPhone and one Android phone at the user's typical volume. K-weighting barely penalises 200 Hz, while both A-weighting (-8 to -12 dB here) and the speaker (about -20 dB) penalise it heavily.
- [INFERENCE] Because the shortest sounds (35–65 ms) integrate less energy, matching them on a 100 ms window already accounts for some of the duration effect. The 3 dB-per-halving rule suggests the 35 ms hover may sound slightly quieter than its LK100 implies. That is fine for a hover cue.

### Gaps
- I did not find an off-the-shelf, documented meter or standard specifically for loudness of sub-400 ms UI sounds. ISO 532-3 (time-varying loudness) and Glasberg & Moore (2002) were not fetched here, so their exact parameters (e.g. short-term loudness time constants) are not cited.
- No published validation that `LK100`-style matching agrees with listener judgements for UI tones on phone speakers.
