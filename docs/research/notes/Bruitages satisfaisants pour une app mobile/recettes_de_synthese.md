# Synthesis recipes for soft, satisfying UI sounds (pops, bubbles, clicks, mallets, swells, chimes) — December 2026

Context for the report writer: a cozy pixel-art mobile app synthesizes its 18 UI sounds offline in Python/NumPy and ships wav files. Today every cue is a sine "bubble": pitch bends up one octave in about 8 ms, 1.5 ms attack, 35 ms decay, plus a 2nd harmonic and two faint echoes. "Open" is three such bubbles rising over 400 ms, "close" the same falling, and a reward is a higher sine "droplet" near 1300 and 2000 Hz. The owner finds the set brutal, not round, often strident, and likes open/close least. This file collects concrete, code-ready synthesis recipes and their sources.

Evidence labels used below:
- [PAPER]: academic paper, technical report or textbook (physics, DSP, musical acoustics).
- [DOCS]: official documentation or a standard (EBU, Google, KDE, library docs).
- [PRACTITIONER]: a named tutorial, magazine article, designer blog or the patches of a sound-design book. These are one designer's habits, not physical facts.
- [FORUM]: a forum post. Anecdotal.
- [SEARCH]: seen only in a search-result summary; the page itself could not be fetched (403, 410, login wall, JS-only page or scanned PDF). Treat as unverified.
- [INFERENCE]: my own reasoning or arithmetic from the cited material. Starting values in inferences are suggestions to audition, not sourced parameters.

Fetch failures worth knowing: the Material Design sound pages (m2.material.io) are JS-rendered and returned no text, and web.archive.org is blocked for the fetcher. Medium (Google Design's "Designing Sound and Silence", "How to design a pleasant alert sound"), audiokinetic.com and Yamaha's tuning page returned 403. Chowning's 1973 FM paper (umich mirror) is a scanned PDF with no text layer. The UW FM-examples handout needs a login. I found no reliable source giving van den Doel's original numeric damping constants; see the bubbles section.

## Q1. General anatomy of a UI sound and envelope values for "soft"

### Takeaway
Practitioners describe UI cues as very short (taps/clicks 30–150 ms, most cues under 300 ms, notifications up to ~500 ms), with a fast attack and a short decay. They often layer a tiny tactile transient under a clean synthesized tone. Nobody I found publishes a numeric "soft attack" in ms for UI. The closest numeric references are Andy Farnell's bubble patch, which uses a 10 ms attack and 80 ms decay, and a Web Audio pattern that ends exponential ramps at 0.001 (−60 dB). The current 1.5 ms attack is about 7× faster than Farnell's.

### Cited Findings
- [PRACTITIONER] Durations: taps and clicks 30–150 ms. Notifications and success chimes up to about 500 ms. Most interface cues stay under 300 ms. A click is "mostly attack and almost no sustain". Releases stay short so cues do not overlap on rapid taps. No numeric attack/decay values are given — [Violet Recording, How to Design UI and App Sounds](https://violetrecording.com/how-to-design-ui-sounds/)
- [PRACTITIONER] Layering: put a tiny recorded element (a finger tap on a desk, a soft mechanical click) under the synth blip for a tactile quality. Blend the recorded transient with a clean synth tone "for realism and consistent pitch" — [Violet Recording](https://violetrecording.com/how-to-design-ui-sounds/)
- [PRACTITIONER] Farnell's bubble voice ("bubblesound.pd", *Designing Sound*, MIT Press companion patches) uses an attack-decay envelope `adenv~ 10 80`: 10 ms attack, 80 ms decay, triggered after a 3 ms delay — [MIT Press, Designing Sound, Practical 12: Bubbles](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html)
- [SEARCH] A Web Audio UI-sound reference builds its click from "a short burst of filtered noise" and its pop from "a smooth frequency glide". Because exponential ramps cannot reach zero, it uses 0.001 as the target value. It also randomizes gain and filter frequency slightly so repeats are not identical (page now returns HTTP 410) — [userinterface-wiki, Web Audio API Implementation](https://www.mintlify.com/raphaelsalaja/userinterface-wiki/technical/web-audio-api)
- [SEARCH] A third-party "UI sound design" skill listing gives clicks as 10–80 ms noise bursts, band-pass filtered, and pops as 30–80 ms sines with a pitch drop. Low authority: an AI-skill catalogue entry — [skillselion, ui-sound-design](https://skillselion.com/skills/dannyjpwilliams/ui-sound-design-skill/ui-sound-design)
- [PRACTITIONER] Bells, as a three-layer anatomy example: an enharmonic strike that "dies away quickly", a body of a handful of strong low partials, and a tail. Gordon Reid builds the strike as a separate two-operator FM layer with a shorter decay than the body. The hum layer gets "a slower attack and more extended tail" — [Sound On Sound, Synth Secrets: Synthesizing Bells](https://www.soundonsound.com/techniques/synthesizing-bells)
- [PRACTITIONER] Plugin Boutique's FM recipes use a modulator decay shorter than the carrier's, "so the highs fade first". This is the general recipe for a bright transient followed by a softer body — [Plugin Boutique, FM Synthesis Cookbook](https://www.pluginboutique.com/articles/1873-FM-Synthesis-Cookbook-Five-Classic-FM-Sounds-and-How-They-Work)

### Inferences
- [INFERENCE] Converging recipe for a soft UI sound, from the sources above: (1) a quiet, very short, band-limited transient layer (noise or a fast FM/high partial) that decays faster than the body; (2) a tonal body whose upper partials die before the fundamental; (3) a short shared tail (small room). Softness comes from three things: attacks in the ~5–10 ms range rather than ~1 ms; brightness that decays faster than level; and no strong energy left in 2–5 kHz (see Q8).
- [INFERENCE] A 1.5 ms linear attack on a pure sine starting at full pitch-bend speed makes a broadband onset. A 1.5 ms ramp has a spectral splatter of roughly 1/1.5 ms ≈ 670 Hz width, and the 8 ms octave sweep adds more. Moving the attack toward Farnell's 10 ms, or using a raised-cosine attack of 4–10 ms, is the first cheap "rounder" change to audition. These are suggested starting values, not sourced ones.
- [INFERENCE] When fading with exponential ramps, end at 0.001 (−60 dB) and then hard-zero the last samples, following the Web Audio note. That avoids end clicks.

### Gaps
- No source found that gives numeric attack/decay/release values for "soft" UI sounds as a rule. The values above are one designer's patch (Farnell) plus a durations-only guide (Violet).
- Material Design's sound pages, which likely contain anatomy and hierarchy guidance, could not be read (JS-only).

## Q2. Pops and bubbles: physics, models and parameter ranges

### Takeaway
A physical bubble is a damped sinusoid at the Minnaert frequency (f0·r0 ≈ 3 m/s, so a 3 mm radius gives about 1 kHz). Its pitch rises only slightly as it nears the surface. In van den Doel's model, f(t) = f0(1 + ξβ0t) with ξ ≈ 0.1, so the pitch rises about 10% (≈1.7 semitones) per amplitude time constant. Designer patches use larger but slow rises: Farnell about ×e (≈17 semitones) over 100 ms, a KVR recipe about 20 semitones over ~100 ms. Both are about 0.17–0.2 semitone per ms. The current app does 12 semitones in 8 ms (1.5 semitone/ms), roughly 8× faster than the designers and far beyond physics. That is the most likely source of the "zap/laser" edge.

### Cited Findings
- [PAPER] Minnaert's formula: f0 = (1/2π)·√(3γp0/(ρr0²)), with γ ≈ 1.4 for air. For air bubbles in water at one atmosphere it reduces to f0·r0 ≈ 3 m/s. The audible range 20 Hz–20 kHz corresponds to radii 0.15 mm–15 cm — [Moss et al., Sounding Liquids, UNC TR09-012](https://techreports.cs.unc.edu/papers/09-012.pdf)
- [PAPER] Equivalent rule of thumb: f ≈ 6.52/d_mm kHz, with d_mm the diameter in mm — [Langlois et al., Cornell, Toward Animating Water with Complex Acoustic Bubbles](https://research.cs.cornell.edu/Sound/bubbles/bubbles.pdf) (from search summary; the PDF was too large to fetch)
- [PAPER] Bubble impulse response: τ(t) = A0·sin(2πf(t)t)·e^(−β0t), with β0 = π·f0·δtot. The total damping is δtot = δth + δrad, where δrad = √(3γp0/(ρc²)) and the thermal term depends on a dimensionless constant G_th. Viscous damping "rapidly goes to zero for bubbles of radius greater than 0.1 mm". Pitch rise: f(t) = f0(1 + ξβ0t). "van den Doel [2005] conducted a user study and determined ξ ≈ 0.1 to be the optimal value for a realistic rise in pitch" — [UNC TR09-012](https://techreports.cs.unc.edu/papers/09-012.pdf)
- [PAPER] Non-spherical bubbles: each zonal shape mode n rings at f_n² ≈ (1/4π²)(n−1)(n+1)(n+2)σ/(ρr0³) and decays with β_n = (n+2)(2n+1)ν/(ρr0²). These modes add extra frequencies, "a more complete sound" — [UNC TR09-012](https://techreports.cs.unc.edu/papers/09-012.pdf)
- [PAPER] Later work replaces the parametric "chirp" with boundary-element computation of the pitch shift near surfaces — [Cornell bubbles paper](https://research.cs.cornell.edu/Sound/bubbles/bubbles.pdf) (search summary)
- [PRACTITIONER] Farnell's bubble patch ("bubblesound.pd"): sine oscillator (`phasor~` → `cos~`), base frequency set per voice: 600 Hz for the single bubble, and 240, 250, 260, 270 Hz picked at random in the "bubble factory". The frequency is multiplied by `expcurve~ 100`, which the fetcher read as an exponential ramp from 1 to e over 100 ms (≈ +17 semitones). Then ×0.1 gain and a 40 Hz high-pass (`hip~ 40`). Envelope 10 ms attack, 80 ms decay. A variant uses a 200 ms curve and a random 0–49 ms onset delay. The drip version goes through a reverb (`cmverb~`). The page gives no physical rationale — [MIT Press, Designing Sound, Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html)
- [FORUM] KVR user "Kwurqx", water bubble patch: two sines an octave apart, "pitch rises some 20 semitones in some 100 ms", amplitude decays to silence in "some 200 ms". It adds a 4-pole high-pass at "some 650 Hz", resonance "some 40%", whose cutoff is swept by an envelope of "some 5.5 octaves" with "some 50 ms" attack. Random LFOs on cutoff and pitch make each hit differ — [KVR forum, Synthesizing water drops or bubbles](https://www.kvraudio.com/forum/viewtopic.php?p=7285687)
- [SEARCH] Audiokinetic's "Generating rain with pure synthesis" describes a bubble or water drop as a sine with modulated pitch lasting about 10–20 ms (page returned 403) — [Audiokinetic blog](https://audiokinetic.com/en/blog/generating-rain-with-pure-synthesis)
- [SEARCH] Web Audio reference: a "pop" is "a smooth frequency glide" — [userinterface-wiki](https://www.mintlify.com/raphaelsalaja/userinterface-wiki/technical/web-audio-api)

### Inferences
- [INFERENCE] Size ↔ pitch table from f0·r0 ≈ 3 m/s: 250 Hz ↔ r ≈ 12 mm; 500 Hz ↔ 6 mm; 1 kHz ↔ 3 mm; 2 kHz ↔ 1.5 mm. "Big, round, cute" bubbles therefore live around 250–700 Hz, the range of Farnell's voices (240–600 Hz). The app's 1300/2000 Hz droplet corresponds to 1.5–2.3 mm bubbles, which read as small and sharp.
- [INFERENCE] Writing τ = 1/β0, van den Doel's rise is f(t) = f0(1 + ξ·t/τ). With ξ = 0.1, pitch is +10% (1.65 st) at t = τ (amplitude −8.7 dB), +20% (3.2 st) at 2τ (−17 dB), +30% (4.5 st) at 3τ (−26 dB), and +69% (9.1 st) only when the sound has died (−60 dB). A physically plausible "wet" bubble therefore has most of its audible energy within ~2–3 semitones of its start pitch. The upward octave of today's cue happens while the sound is at full level.
- [INFERENCE] Upper bound on ringing: with radiative damping only (γ = 1.4, p0 = 101 325 Pa, ρ = 1000 kg/m³, c = 1480 m/s; standard values I assumed), δrad ≈ 0.014. The number of cycles per e-fold is then 1/(πδ) ≈ 23, so a 1 kHz bubble has τ ≤ ~23 ms and a 500 Hz bubble τ ≤ ~46 ms. Thermal damping makes the real decay faster. In code: set the decay in cycles of the fundamental (≈10–20 cycles per e-fold) instead of a fixed 35 ms for all pitches.
- [INFERENCE] Two families of "soft pop" emerge: (a) physical, with a sine at 300–800 Hz, rise ≈ 10% per τ, τ ≈ 10–30 ms, and a few-ms raised-cosine onset; (b) cartoon, à la Farnell/KVR, with a larger rise (≈ 12–20 st) but spread over ~100 ms, 10 ms attack, 80–200 ms decay, so the bend is heard as a "bloop" glide rather than a zap. Both avoid a fast sweep at full amplitude.
- [INFERENCE] "Wet" cues from the sources: a tight random cluster of base pitches (Farnell's 240–270 Hz voices), small random onset delays, random pitch and cutoff per hit (Kwurqx), a reverb tail (Farnell's drip factory), and high-passing the lows (Farnell 40 Hz, Kwurqx 650 Hz swept). The app's octave-up 2nd harmonic matches Kwurqx's "two sines an octave apart" but lacks his swept high-pass. Moving that harmonic's level down, or giving it a faster decay than the fundamental, is consistent with the "highs fade first" principle in Q1.

### Gaps
- van den Doel's original 2005 numeric constants (commonly quoted as d = 0.13/r + 0.0072·r^(−3/2) with σ = ξd) could not be verified from a readable source. The UNC report gives the structure and ξ ≈ 0.1 but not G_th. Treat any such constants as unverified.
- Several search summaries said water-drop tutorials often use a downward pitch sweep instead. I could not attribute that to a specific readable page.
- No source quantifies the "pop as band-passed impulse" variant (impulse width, Q, centre frequency) with numbers.

## Q3. Soft clicks and taps for frequent actions

### Takeaway
Sources agree that frequent-action clicks are short (≈ 10–150 ms), quieter than other cues, and built from a filtered noise burst or a short low tone. Concrete Hz/Q values for a soft click were not found in a readable source. The usable principles are band-limiting (no 2–5 kHz peak, no rumble below ~120 Hz), a short decay, and a layer that adds tactility without brightness.

### Cited Findings
- [PRACTITIONER] Taps and clicks 30–150 ms. Click = almost all attack, almost no sustain. High-pass the rumble below about 120 Hz. Tame harsh peaks around 2–5 kHz. Error cues should not be much louder than taps. UI sounds should sit noticeably quieter than media — [Violet Recording](https://violetrecording.com/how-to-design-ui-sounds/)
- [SEARCH] Click = "a short burst of filtered noise for immediate tactile feedback" — [userinterface-wiki](https://www.mintlify.com/raphaelsalaja/userinterface-wiki/technical/web-audio-api)
- [SEARCH] Clicks 10–80 ms, noise burst, band-pass filtered (low-authority listing) — [skillselion](https://skillselion.com/skills/dannyjpwilliams/ui-sound-design-skill/ui-sound-design)
- [PRACTITIONER] Wood-like percussion (claves, cowbell) is covered in Gordon Reid's Synth Secrets as a follow-up to tuned bells. I only saw the series index, not its numeric settings — [Sound On Sound, Synthesizing Cowbells & Claves](https://www.soundonsound.com/techniques/synthesizing-cowbells-claves)
- [PAPER] Free-free bar (a plain wooden or metal bar, like a wood block or claves) has inharmonic modes at 1 : 2.756 : 5.404 (: 8.933) — [U. Rochester PHY103, Bars and Bells](https://www.pas.rochester.edu/~sybenzvi/courses/phy103/2015f/phy103_bars_and_bells.pdf); [US patent 5902945, glockenspiel 1:2.757:5.404:8.933](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/5902945) (both from search summaries)

### Inferences
- [INFERENCE] A code-level "soft tap" consistent with these principles has three parts. (1) A 5–15 ms burst of pink or white noise through a band-pass centred in the 500 Hz–2 kHz region (the phone's dominant band, Q8), kept below the 2–5 kHz harshness zone, at low level. (2) Optionally a tiny low sine "thump" or a 2–3-mode wood-bar resonator (1 : 2.756 : 5.404 with the upper modes much shorter), whose fundamental is in the shared key. (3) A total length of 30–80 ms. All numbers here are suggested starting points derived from the cited ranges.
- [INFERENCE] The most frequent cue should be the least prominent: lowest level, shortest, least tonal. That follows Violet's "errors not much louder than taps" and the hierarchy principles in Q7.

### Gaps
- No readable source gives numeric centre frequency, Q, or decay for a "soft" click, wood-block modes for UI, or a thump frequency. The SOS claves article was not read in full.

## Q4. Mallet and plucked timbres (marimba, kalimba, vibraphone, glockenspiel, music box, electric piano, harp, pizzicato)

### Takeaway
The cozy mallet palette maps to a few documented spectra:
- **Marimba**: tuned partials at 1 : 4 : 10, slightly sharp. Concert range 110–2093 Hz.
- **Xylophone**: 1 : 3 (: 6), brighter, higher range.
- **Glockenspiel and other free bars**: inharmonic 1 : 2.756 : 5.404 : 8.933, the "glassy" set.
- **Kalimba/mbira**: a strong fundamental plus one inharmonic overtone at about 5–7×, which dies quickly. Some mbira keys add a second overtone near 14×.

For soft code-synthesized versions: modal synthesis (a few damped sines with upper modes decaying faster), Karplus-Strong with the JOS loss filter for plucks, and two-operator FM with a decaying index for electric piano and bells.

### Cited Findings
**Marimba, xylophone, vibraphone, glockenspiel (bars)**
- [DOCS] Yamaha: low register of a concert marimba tuned so the first overtone is 4× and the next 10× the fundamental. Overtones usually sit slightly sharp of exact integers, and this inharmonicity is part of the character — [Yamaha, The Structure of the Marimba](https://www.yamaha.com/en/musical_instrument_guide/marimba/mechanism/mechanism003.html) (search summary; Yamaha's tuning page returned 403)
- [DOCS] HyperPhysics: marimba bars are undercut so the first overtone is the 4th harmonic, the other "close to the 10th harmonic (48/5 if just intervals are used)". Xylophone has a shallower undercut, with the first overtone at the 3rd harmonic. Marimba resonator tubes are tuned to the fundamental. Concert marimba A2–C7 (110–2093 Hz), bass marimba to C2 (65 Hz). Xylophone F3–C8 (349–4186 Hz) — [HyperPhysics, Xylophone and Marimba](https://hyperphysics.gsu.edu/hbase/Music/xylo.html)
- [PAPER] Free-free uniform bar modes 1 : 2.756 : 5.404 (inharmonic) — [U. Rochester PHY103](https://www.pas.rochester.edu/~sybenzvi/courses/phy103/2015f/phy103_bars_and_bells.pdf). A glockenspiel patent gives 1 : 2.757 : 5.404 : 8.933. It notes glockenspiel bars only control the fundamental, while vibraphone and marimba bars are recessed to target ratios such as 1:4:10 or 1:3:6 — [US 5902945](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/5902945) (search summaries)
- [PAPER] Real marimbas vary. A marimba de chonta model gave modes near 2.76, 5.00 and 5.41 — [arXiv 1802.10162](https://arxiv.org/pdf/1802.10162) (search summary). Indonesian metallophones show large variability in overtone ratios, even between bars of the same note — [BYU](https://physics.byu.edu/docs/publication/639) (search summary)

**Kalimba / mbira (lamellae)**
- [PAPER] A kalimba measurement found a single inharmonic overtone at a ratio of about 5.3–5.9. The ratio varies from note to note and decreases as the key's length ratio decreases — [Canadian Acoustics, 2006](https://jcaa.caa-aca.ca/index.php/jcaa/article/download/1805/1552/1942) (search summary)
- [PAPER] Chapman (ASA 155th meeting): strong fundamental plus a single dominant overtone at f1/f0 ≈ 5.9–6.8. The inharmonic overtones die away rapidly and are heard only at the onset, while the fundamental decays slowly. "Sharp attack with a slight discordant edge" — [Acoustics.org, The Sound of the African Thumb Piano](https://acoustics.org/pressroom/httpdocs/155th/chapman.htm)
- [PAPER] Mbira: the most prominent overtones are about 5× and 14× the lowest frequency — [McNeil & Mitran, JASA 2008, via core.ac.uk](https://core.ac.uk/download/482072956.pdf) (search summary)

**FM: bells, electric piano**
- [DOCS] FM spectrum: sidebands at C ± kM. Ratios of the form 1:N give harmonic spectra, others (e.g. 2:5, 3:7) inharmonic ones — [SFU Sonic Studio, FM tutorial](https://www.sfu.ca/sonic-studio-webdav/handbook/fmtut.html)
- [DOCS] The number of significant sidebands is roughly I + 1 (I = modulation index = peak deviation / modulator frequency). Worked example: C = M = 100 Hz, I = 8 gives about 10 harmonics. M/C = 2 removes even harmonics ("clarinet"). Irrational ratios give dense, pitchless "drums and gongs" — [CMU ICM, FM Synthesis](https://www.cs.cmu.edu/~music/icm-online/readings/fm-synthesis/index.html)
- [SEARCH] Chowning-style two-oscillator setup with separate index and amplitude envelopes. A 5:7 example (fc = 200 Hz, fm = 280 Hz, i.e. 1:1.4) with maximum index 10 and an exponential-decay envelope shared by index and amplitude. The search summary could not confirm it is labelled "bell" — [UW CSE466, FM Synthesis Examples](https://courses.cs.washington.edu/courses/cse466/10wi/pdfs/FMSynthesisExamples.pdf) (login wall). Chowning's original paper is at [umich mirror](https://web.eecs.umich.edu/%7Efessler/course/100/misc/chowning-73-tso.pdf) (scanned, unreadable)
- [PRACTITIONER] Retro digital EP (Plugin Boutique):
  - Carrier 1: sine, decay 2–4 s.
  - Modulator 1: sine at 14:1 with a shorter decay. It "brightens" the sound and sets how metallic it is.
  - Carrier 2: slightly detuned copy of carrier 1, for chorusing.
  - Modulator 2 (on carrier 2): ratio 2:1 or 3:1, decay ≈ 500 ms, for mid "honk".
- [PRACTITIONER] Inharmonic bell (Plugin Boutique): modulator at a non-integer ratio "at least 4–5 or higher". Release over 2 s on both operators, with the modulator decaying faster "so the highs fade first" — [Plugin Boutique, FM Synthesis Cookbook](https://www.pluginboutique.com/articles/1873-FM-Synthesis-Cookbook-Five-Classic-FM-Sounds-and-How-They-Work)
- [SEARCH] Other tine ratios quoted: 18.00 for a harsh tine ([Attack Magazine, FM electric piano](https://attackmagazine.com/technique/tutorials/fm-electric-piano/2)); 11 or 13 for a Rhodes-style tine ([Muzines, Practically FM](https://www.muzines.co.uk/articles/practically-fm/3945)). A Native Instruments FM8 tutorial uses modulators at 2 and 3 rather than one high ratio ([NI, What is FM synthesis](https://www.native-instruments.com/blogs/blog/what-is-fm-synthesis))
- [PRACTITIONER] Bell, additive approach (Gordon Reid):
  - The strike note's dominant partials can be tuned 2:3:4, implying a fundamental "1".
  - A subharmonic an octave below dominates the tail.
  - "Two partials of almost (but not quite) identical frequencies" beat to create the warble.
  - The body uses 6 tunable sines. The hum is two sines about an octave apart, slightly detuned, with a slower attack and longer tail.
  — [Sound On Sound, Synthesizing Bells](https://www.soundonsound.com/techniques/synthesizing-bells)

**Plucks: Karplus-Strong (harp, pizzicato, kalimba-ish)**
- [DOCS] Extended KS loop filter: H(z) = ρ[(1 − S) + S·z⁻¹], with S ∈ [0, 1] the "stretching factor" (relative decay of highs vs lows) and ρ the overall loss. Choose ρ from a target decay with ρ = 0.001^(PT/t60), i.e. in Faust `rho = pow(0.001, 1.0/(freq*t60))`. S = 1/2 is the plain two-point average with the fastest decay. The Faust "brightness" B maps to S = B/2 — [JOS / CCRMA REALSIMPLE, One-Zero String Damping Filter](https://ccrma.stanford.edu/realsimple/faust_strings/One_Zero_String_Damping_Filter.html)
- [DOCS] The KS averaging step is a one-zero low-pass, so higher frequencies lose energy faster than lower ones, as in a real string — [Ben Lynn, The Karplus-Strong Algorithm](https://theory.stanford.edu/~blynn/sound/karplusstrong.html); [JOS, PASP: Karplus-Strong](https://ccrma.stanford.edu/%7Ejos/pasp/Karplus_Strong_Algorithm.html)

### Inferences
- [INFERENCE] Soft marimba in NumPy (modal synthesis): sum of three damped sines at f, 4.0–4.05·f, 9.8–10.1·f (slightly sharp per Yamaha), with relative amplitudes falling (e.g. 1, 0.2–0.35, 0.05–0.1), and decay times shortening with mode number. Upper modes short (tens of ms), fundamental long (hundreds of ms). The "upper partials decay first" rule is sourced for kalimba (Chapman), bells and FM (Reid, Plugin Boutique) and strings (KS). I found no marimba-specific decay data. Fundamentals of ~300–600 Hz put the 4th and 10th partials at 1.2–6 kHz, so the phone's 500 Hz–4 kHz band (Q8) carries the note even if the fundamental is weak. Watch the 10th partial when f > ~300 Hz (it lands in 3–5 kHz) and keep it quiet or very short.
- [INFERENCE] Soft kalimba: fundamental plus one overtone at ~5.5–6.5·f that decays within the first few tens of ms, optionally a faint ~14·f click-like partial. The fundamental's decay is longer. The "discordant edge" (Chapman) is what gives the kalimba its pluck, so keep the overtone quiet for softness.
- [INFERENCE] Glockenspiel / music-box spectra (1 : 2.756 : 5.404 : 8.933) are inherently inharmonic and bright. That is likely what "glassy" refers to. For warmth, use them only in a lower register, with modes 3–4 attenuated or omitted.
- [INFERENCE] Soft FM EP/bell for code: two operators, sine carrier, ratio 1:1 or 1:2 for warm EP, or 1:14 (Plugin Boutique) only at very low index for the tine "ping". Make the index envelope decay faster than the amplitude (both sources above). Per CMU's "I + 1 sidebands", keeping peak I ≈ 1–2 limits the spectrum to 2–3 significant sidebands, which reads as mellow. Peak I ≈ 8–10 (Chowning-style bells) gives ~10 sidebands, which reads as bright.
- [INFERENCE] Karplus-Strong soft pluck: low-pass the initial noise excitation (or use a short smoothed burst), choose S closer to 1/2 for faster high-frequency loss, and set t60 per note with the ρ formula (e.g. 0.3–1.0 s for UI). Excitation filtering for softness is not covered by the JOS page read; it is my suggestion.

### Gaps
- No readable source gives per-mode decay times or relative amplitudes for marimba, vibraphone or glockenspiel bars, nor any numbers for music box combs, felt piano or harp.
- Chowning's original bell / wood-drum parameters could not be read (scanned paper, login-walled handout). The commonly quoted 1:1.4 / I = 10 bell is only search-summary level here.

## Q5. Opening and closing a screen or panel

### Takeaway
The documented recipe for a transition is a single gesture: band-passed or low-passed pink noise whose filter and level swell and fall, sometimes with a gentle pitch rise for "arriving" and a falling one for "leaving or settling". UI transitions are given as roughly 250–500 ms, with the peak landing on the interaction. Reversed reverb tails are a standard rising swell. No source recommends a sequence of separate notes. Three discrete bubbles over 400 ms is closer to a small melody than to these swells.

### Cited Findings
- [PRACTITIONER] Whoosh = noise oscillator (or white-noise sample) into a band-pass or low-pass filter. General whooshes last ~0.5–1 s; the starter recipe raises then lowers the cutoff over about 0.8 s. Short UI transitions: "roughly a quarter to half a second". Coloured (pink or filtered) noise is "smoother and less harsh than raw white noise". Volume swells into the centre and fades out the back. Add a gentle pitch rise for energy; a falling pitch suits something leaving or settling, and reversing the automation flips the feel. "Reversed reverb tails make excellent rising whooshes." Light, airy whooshes suit menus. Time the peak to land on the interaction and keep the whoosh under the main event — [Violet Recording, How to Make Whoosh Sounds](https://violetrecording.com/how-to-make-whoosh-sounds/)
- [PRACTITIONER] High-pass and low-pass in series gives a band-pass with "a wider range of FX" from the two settings — [MusicRadar, 10 ways to use noise](https://musicradar.com/tuition/tech/10-ways-to-use-noise-to-enhance-your-mixes-633348) (search summary); resonant low-pass noise sweeps for rises — [MusicRadar, custom sweeps with noise](https://musicradar.com/tuition/tech/how-to-create-custom-sweeps-and-fx-using-noise-611502) (search summary)
- [PRACTITIONER] Rising pitch reads as positive, falling or dissonant as negative. A major third or perfect fifth moving upward suits confirmations — [Violet Recording, UI sounds](https://violetrecording.com/how-to-design-ui-sounds/)
- [SEARCH] Material Design organizes sounds by hierarchy (hero, primary and secondary system sounds, alerts). Each sound reflects its level of importance, and sound "should create a sense of comfort and security, only calling for action when needed" — [Material Design, Applying sound to UI](https://m2.material.io/design/sound/applying-sound-to-ui.html); [About sound](https://m2.material.io/design/sound/about-sound.html) (JS pages, summary only)

### Inferences
- [INFERENCE] Open: one soft tonal note in the set's key (e.g. a marimba-like or sine body), with an upward pitch glide of a few semitones or a low-pass opening, plus a very quiet pink-noise band-pass swell under it. Total 250–400 ms, with the amplitude peak placed where the panel settles (Violet: the peak lands on the interaction). Close: the mirror, with downward glide or closing filter, lower register, slightly shorter and quieter. Durations follow Violet; the internal shape is my suggestion.
- [INFERENCE] If a two-note figure is kept for open/close, use a consonant interval (fifth or major third, per Violet). Overlap the notes as one gesture (second note starting before the first decays, single shared tail) rather than three separate attacks, so it is not heard as a melody.
- [INFERENCE] A reversed short reverb tail of the "open" note, as a 100–200 ms pre-swell into the note, is a documented way to get a soft rising onset without a hard transient. Its length is my suggestion.
- [INFERENCE] The current open/close cues stack three copies of the fast-bending bubble (Q2). Each re-triggers the harshest part of the sound (the fast sweep at full level) three times in 400 ms. That plausibly explains why these are the least liked.

### Gaps
- No readable source gives numeric start/end cutoff frequencies, Q values or pitch-glide sizes for UI open/close swells. Material's choreography page (likely the most relevant) was unreadable.

## Q6. Reward and success sounds

### Takeaway
Sources support rising, consonant figures for success: major third or perfect fifth upward, and pentatonic flourishes. Reward sounds are distinct from frequent pickup feedback and get a fuller treatment. I found no readable source giving a note count, exact timing or a "warm vs glassy" recipe in numbers. Warmth comes from the general principles above: lower register, harmonic or tuned partials, highs that decay first, low-pass, and a small reverb.

### Cited Findings
- [PRACTITIONER] Confirmations: a major third or perfect fifth moving upward. Keep cues in one key or around a shared root — [Violet Recording](https://violetrecording.com/how-to-design-ui-sounds/)
- [SEARCH] A Freesound pack of "quick flourishes of synth keys going up and down the pentatonic scale", made on a Korg MS-20 Mini with subtle filtering, echo and some reversing — [Freesound 399294](https://freesound.org/s/399294)
- [SEARCH] A Giant Bomb definition separates "reward sounds" (fanfare-like, tied to accomplishment) from frequent pickups such as Mario's coin or Sonic's ring — [Giant Bomb, Reward Sound](https://Www.giantbomb.com/reward-sound/3015-5142/)
- [DOCS] sfxr/jsfxr (the classic game-jam generator) has a `pickupCoin` preset. Parameters: waveform (square, saw, sine, noise), base frequency, signed frequency slide (−1..1), envelope attack/sustain/punch/decay (0..1), and arpeggio change — [jsfxr on GitHub](https://www.Github.com/chr15m/jsfxr); [pyfxr docs](https://pyfxr.readthedocs.io/en/latest/generating.html); [Dr Petter, sfxr](https://www.drpetter.se/project_sfxr.html) (summaries; preset numeric ranges not read)

### Inferences
- [INFERENCE] A warm reward chime consistent with the sources: 2–4 notes from the major pentatonic of the set's key, rising, ending on the root or fifth. Use soft-mallet timbre (marimba 1:4:10 or low-index FM), spacing ≈ 50–90 ms so the notes overlap into one gesture, and a shared small reverb. Low-pass the brightest partials so nothing strong remains above ~4 kHz. Note count and spacing are my suggestions, not sourced values.
- [INFERENCE] The current reward (sine droplet near 1300 and 2000 Hz plus a 2nd harmonic at 2600 and 4000 Hz) puts its strongest energy exactly in the 2–5 kHz zone Violet advises taming. Moving the figure down an octave or more and replacing the 2nd harmonic with a tuned-bar spectrum is the obvious "less glassy, less strident" move to test.
- [INFERENCE] Two tiers, frequent "pickup-like" success vs rare "fanfare-like" reward, match the Giant Bomb distinction and Material's hierarchy (Q7).

### Gaps
- No peer-reviewed study read that ties specific intervals (major third, fifth, added sixth or ninth) to perceived reward in UI earcons. Search surfaced only adjacent work on pitch contour and valence.
- No numeric recipe found for "warm vs glassy" chimes.

## Q7. Coherence of a set (key, timbre family, space, pitch map, prominence)

### Takeaway
Guidance is consistent but qualitative. Keep a small set of distinguishable sounds that feel like one family (same key or root, same timbre family, same small room). Make each cue's prominence follow its importance, keep frequent cues quiet and short, and use each sound consistently for one meaning.

### Cited Findings
- [PRACTITIONER] Keep all cues in one key or around a shared root. Match perceived loudness across the family rather than peak levels. A tiny, short room reverb. Rising = positive, falling = negative — [Violet Recording](https://violetrecording.com/how-to-design-ui-sounds/)
- [DOCS] Google conversation design (earcons): limit use to a few easily distinguishable sounds and use them in moderation. Earcons are "as brief as possible". All sounds should "feel like a coherent set" and align with the brand and persona. Use them consistently so users learn the association. "If you feel like you have to teach users what an earcon means, don't use an earcon" — [Google, Earcons](https://developers.google.com/assistant/conversation-design/earcons)
- [SEARCH] Material Design: each sound reflects its level of importance in the UI hierarchy (hero, primary, secondary, alerts) — [Material Design, Applying sound to UI](https://m2.material.io/design/sound/applying-sound-to-ui.html)
- [SEARCH] KDE's Ocean sound theme (Plasma 6) was deliberately "not modern or minimalistic", inspired by KDE 3 and Windows Vista sounds. It follows the XDG sound naming spec, and its repository ships an LMMS project file and an Audacity trimming macro — [Ocean sound theme README (Debian mirror)](https://sources.debian.org/src/ocean-sound-theme/6.3.4-1/README.md); [lxr.kde.org README](https://lxr.kde.org/source/plasma/ocean-sound-theme/README.md); [Plasma 6 proposal #40](https://invent.kde.org/plasma/plasma-workspace/-/issues/40)

### Inferences
- [INFERENCE] Pitch map for the app (suggested): frequent, small actions (tap, toggle) sit low-mid, short and quiet. Navigation (open/close) sits mid, with open rising and close falling. Success and reward sit higher but still under ~2 kHz fundamentals, with the rare reward the longest and fullest. All fundamentals come from one key's major pentatonic, so any two cues sound consonant when they overlap.
- [INFERENCE] One shared space: run every cue through the same short reverb or the same 2–3 early-reflection taps (same delays and gains). The current "two faint echoes" can serve as that shared signature if they are identical for every cue and low-passed.
- [INFERENCE] One shared timbre family: pick one body (e.g. marimba-like modal or low-index FM) plus one soft transient and vary only pitch, length and envelope across the 18 cues.

### Gaps
- No readable source gives numeric prominence ratios (e.g. dB offsets between frequent and rare sounds) for UI sound sets.

## Q8. Finishing: filters for phone speakers, saturation, randomization, fades, mono, loudness matching

### Takeaway
Phone speakers emphasize roughly 500 Hz–4 kHz and cannot reproduce sub-bass. Designers high-pass the lows, tame 2–5 kHz harshness, check in mono, and add harmonics (gentle distortion) when a low element must be heard. Loudness standards' momentary window is 400 ms, longer than most UI cues, so matching very short sounds is done by ear and by perceived loudness rather than standard meters. Small random variations of pitch, gain and filter between plays are documented but without published ranges.

### Cited Findings
- [PRACTITIONER] "A frequency range of approximately 500Hz to 4kHz dominates our perception". "Small speakers can't reproduce true sub-bass". Use "distortion or a dedicated processor to add harmonics" so bass is perceptible on small speakers, and lean on a kick's beater click over its low end. The playback system "may well be mono" — [Sound On Sound, Mixing For Mobile (Justin Sheriff, July 2026)](https://www.soundonsound.com/techniques/mixing-mobile)
- [PRACTITIONER] High-pass rumble below about 120 Hz. Tame peaks around 2–5 kHz. Audition on the cheapest phone and laptop at low and normal volume, in mono and in a noisy room. Export uncompressed WAV at 44.1 or 48 kHz, mono unless stereo adds real value. Trim silence so the file starts at the first transient — [Violet Recording](https://violetrecording.com/how-to-design-ui-sounds/)
- [PRACTITIONER] One mobile sound designer monitors through a master-bus high-pass switched between ~800, 400 and 200 Hz to simulate phone playback, and bypasses it for final renders. Many phone speakers are mono or effectively mono — [Oliver Smith, How to make your mobile game sound better](https://oliver-smith-zef4.squarespace.com/blog/how-to-make-your-mobile-game-sound-better) (search summary)
- [FORUM] A developer reports that a 100–200 Hz high-pass plus ~17 kHz low-pass did not cure distortion on phone speakers — [GameDev.net, distorted sounds on phone speakers](https://comic.gamedev.net/forums/topic/652502-distorted-sounds-on-phone-speakers) (search summary)
- [SEARCH] Audiokinetic reports Android devices rolling off highs from around 10 kHz, and gives listening-based (not lab) low-frequency estimates of ~30–60 Hz that are not reliable — [Audiokinetic, Loudness and frequency response on popular smart phones](https://audiokinetic.com/en/blog/loudness-and-frequency-response-on-popular-smart-phones) (403)
- [DOCS] EBU Tech 3341: momentary loudness uses a sliding rectangular 0.4 s window, ungated — [EBU Tech 3341](https://tech.ebu.ch/docs/tech/tech3341.pdf); Audacity computes it in 400 ms blocks every 100 ms — [Audacity manual, Perceived Loudness](https://manual.audacityteam.org/man/perceived_loudness_ebu_r_128.html) (search summaries)
- [FORUM] For assets under 0.4 s, momentary loudness "isn't working"; posters suggest normalizing game assets differently and relying on peak limits — [FFmpeg-user, LUFS measurement for short length audio](https://ffmpeg.org/pipermail/ffmpeg-user/2020-September/050052.html) (search summary)
- [DOCS] KDE's Ocean theme normalized its files with ReplayGain in Audacity (16-bit, 48 kHz .oga) — [Plasma 6 proposal #40](https://invent.kde.org/plasma/plasma-workspace/-/issues/40) (search summary)
- [SEARCH] Randomization: slight random gain and filter frequency per play (userinterface-wiki). Random LFOs on pitch and cutoff (KVR Kwurqx). Random pitch-cluster and onset delay (Farnell) — [userinterface-wiki](https://www.mintlify.com/raphaelsalaja/userinterface-wiki/technical/web-audio-api); [KVR](https://www.kvraudio.com/forum/viewtopic.php?p=7285687); [Farnell Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html)

### Inferences
- [INFERENCE] Offline chain per cue, in order: synthesis → gentle high-pass (~100–150 Hz, from Violet's ~120 Hz) → gentle low-pass or high-shelf cut above ~4–6 kHz plus a check for peaks in 2–5 kHz → optional very light soft-clip (e.g. tanh at low drive) only on low cues that need harmonics (SOS) → shared short reverb → fade-in of a few ms and a fade-out to −60 dB (0.001) then zero → trim leading silence. Cutoff and drive values are my suggestions.
- [INFERENCE] Because the wavs are rendered offline, per-play variation has to happen at playback (small random playback-rate and gain offsets), or by shipping 2–3 rendered variants per frequent cue. No source gave numeric ranges. Something like ±1 semitone or less and ±1–2 dB would need to be validated by ear.
- [INFERENCE] Loudness matching for cues shorter than 400 ms: pad each cue with silence to a fixed window (e.g. 400 ms) and compare K-weighted energy (BS.1770 integrated over that fixed window), or RMS over the audible part, then adjust by ear on a phone. Standard momentary/short-term meters do not apply directly.
- [INFERENCE] Mono: synthesize in mono and keep any reverb mono or near-mono. Phase-decorrelated stereo reverbs can thin out on a mono phone speaker.

### Gaps
- No lab-measured, citable frequency response of current iPhone/Android loudspeakers was found (GSMArena's test exists but its numbers were not read).
- No published numeric ranges for per-play pitch or gain randomization in UI sounds.

## Q9. Well-documented examples to learn from

### Takeaway
The best openly described synthesis material found is: Farnell's *Designing Sound* companion patches (bubbles, with readable parameters), the JOS/CCRMA pages for Karplus-Strong, the UNC/Cornell bubble papers, Gordon Reid's Synth Secrets bells article, Plugin Boutique's FM cookbook, and sfxr/jsfxr as a reference parameter space for game-jam blips. On the open UI-set side: Material's sound resources (license unconfirmed), KDE's Ocean theme (LMMS project in the repo), Meta's prototype sound kit, and CC-licensed packs on OpenGameArt/itch.io.

### Cited Findings
- [PRACTITIONER] Andy Farnell, *Designing Sound* (MIT Press): Pure Data patches for bubbles (bubbles1.pd, bubblepattern.pd, bubblesound2.pd) with explicit envelopes and pitch curves — [Practical 12: Bubbles](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html). MIT OCW 21M.380 points to the book's Pd example archive — [MIT OCW 21M.380 slides](https://ocw.mit.edu/ans7870/21m/21m.380/s16/MIT21M_380S16_lec_slides.pdf) (search summary)
- [DOCS] Julius O. Smith, Physical Audio Signal Processing: Karplus-Strong and extended KS — [JOS PASP](https://ccrma.stanford.edu/%7Ejos/pasp/Karplus_Strong_Algorithm.html); [REALSIMPLE damping filter](https://ccrma.stanford.edu/realsimple/faust_strings/One_Zero_String_Damping_Filter.html)
- [PAPER] Bubble physics for synthesis — [UNC TR09-012](https://techreports.cs.unc.edu/papers/09-012.pdf); [Cornell, complex acoustic bubbles](https://research.cs.cornell.edu/Sound/bubbles/bubbles.pdf); [Sound synthesis survey, arXiv 2011.05538](https://arxiv.org/pdf/2011.05538)
- [PRACTITIONER] Gordon Reid, Synth Secrets (bells, cowbells/claves, FM) — [SOS Synthesizing Bells](https://www.soundonsound.com/techniques/synthesizing-bells); [series index](https://www.soundonsound.com/series/synth-secrets-sound-sound); text archive on GitHub — [rupa/synth-secrets](https://github.com/rupa/synth-secrets)
- [SEARCH] Material Design sound resources: downloadable files for alerts and notifications, hero sounds, and primary and secondary system sounds "for use in your own product". The license line was cut off, and the CC BY 4.0 found applies to Material icons, not confirmed for sounds — [Material sound resources](https://material.io/design/sound/sound-resources.html); [icons README, CC BY 4.0](https://flutter.googlesource.com/mirrors/engine/+/2042a0f0adbde9a16ccd9ff9a414e70bc7871386/sky/packages/material_design_icons/README.md)
- [SEARCH] Meta's "Sound kit for prototypes", with softer files meant for mobile playback — [Meta, Sound kit for prototypes](https://www.meta.com/au/design-at-meta/tools/sound-kit-for-prototypes/)
- [SEARCH] KDE Ocean sound theme: repository includes an LMMS project file — [lxr.kde.org README](https://lxr.kde.org/source/plasma/ocean-sound-theme/README.md)
- [DOCS] sfxr / jsfxr / pyfxr parameter spaces and presets (pickupCoin, powerUp, blipSelect) — [jsfxr](https://www.Github.com/chr15m/jsfxr); [sfxr.me](https://sfxr.me); [Tuts+ bfxr tip: lock all but attack/sustain/decay to get same-family sounds of different lengths](https://code.tutsplus.com/quick-tip-make-retro-low-fi-game-sound-effects-with-bfxr--gamedev-11579t) (search summaries)
- [SEARCH] CC-licensed UI packs (useful as listening references, methods not published): [OpenGameArt, UI sounds](https://opengameart.org/content/ui-sounds-0); [itch.io GUI sound effects](https://tagirijus.itch.io/gui-sound-effects); [Universal UI/Menu Soundpack](https://ellr.itch.io/universal-ui-soundpack)
- [PRACTITIONER] Val Head's list of resources for sound design in interfaces — [valhead.com](https://valhead.com/?p=3206) (not read)

### Inferences
- [INFERENCE] For a NumPy pipeline, the directly portable pieces are: van den Doel's chirped damped sine (Q2), Farnell's envelope and pitch-curve values, the JOS ρ/S formulas, the bar and tine mode ratios (Q4), and two-operator FM with separate index and amplitude envelopes. sfxr's parameter set (base freq, slide, attack/sustain/punch/decay, arpeggio) is a good minimal schema for a per-cue config.

### Gaps
- No open UI sound set was found with published per-sound synthesis parameters (e.g. "this tap = X Hz, Y ms"). KDE Ocean's LMMS project would be the closest, but it was not opened.
- No named UI sound designer's tutorial with on-screen synth settings could be read (Medium and several blogs returned 403).
