# Psychoacoustics of pleasant, "round" short UI sounds (30–600 ms)

Scope: which measurable properties of a very short synthesized sound predict "pleasant / round / warm / satisfying" versus "harsh / sharp / strident / aggressive". Applied to the app's set: sine bubbles bent up an octave in about 8 ms (e.g. 520→1040 Hz), 1.5 ms attack, decay time constant about 35 ms, second harmonic at about 1/5 amplitude (−14 dB); "droplets" at about 1300 and 2000 Hz; "blubs" bent down from about 420 to 190 Hz. The owner's verdict: "a bit brutal, not round enough, often a bit strident, too loud".

Method note: some numbers below were computed during this research, not quoted. They are labelled "computed". Equal-loudness values come from the ISO 226:2003 parameter tables as published in the IoSR toolbox code. Bark positions use the Zwicker–Terhardt formula. A-weighting uses the IEC 61672 analytic formula. Everything else is quoted from the cited source. Single-practitioner claims are flagged.

---

## 1. Which psychoacoustic metrics predict annoyance and pleasantness, and what do they say about spectral content?

### Takeaway
Four metrics carry most of the variance in rated (un)pleasantness: loudness, sharpness (how far up the spectrum the loudness sits), roughness (amplitude fluctuation at about 15–300 Hz, maximum near 70 Hz) and tonality, which raises pleasantness. In plain terms, keep the energy low and centred, avoid the 2–5 kHz band, avoid fast beating, and keep it quiet. The single most replicated "bad zone" is about 2–5 kHz with slow (1–16 Hz) modulation.

### Cited Findings
- Fastl and Zwicker describe "sensory pleasantness" as closely related to sharpness, but inversely: it falls as sharpness rises. It also depends on roughness, loudness and tonalness — [Fastl & Zwicker, "Sharpness and Sensory Pleasantness", Psychoacoustics ch. 9](https://rd.springer.com/content/pdf/10.1007%2F978-3-540-68888-4_9.pdf) (search-snippet level; the chapter is paywalled).
- The Aures model computes sensory pleasantness from roughness, sharpness, tonality and loudness. Higher roughness, sharpness and loudness lower pleasantness; more tonality raises it — [JAIST paper on Aures model](https://dspace.jaist.ac.jp/dspace/bitstream/10119/18909/4/paper.pdf). Primary references are Aures 1985, *Acustica* 58: 282–290 and *Acustica* 59: 130–141 — [Terhardt, "Sensory consonance"](https://terhardt.userweb.mwn.de/ter/top/senscons.html).
- Caution on the Aures model's predictive power: in one listening test the correlation between Aures pleasantness outputs and listener ratings was only 0.2346 — [JAIST](https://dspace.jaist.ac.jp/dspace/bitstream/10119/18909/4/paper.pdf).
- **Sharpness (DIN 45692:2009-08).** 1 acum is the sharpness of a narrowband noise centred at 1 kHz, 160 Hz wide (one critical band), at 60 dB — [HEAD acoustics application note](https://cdn.head-acoustics.com/fileadmin/data/de/Application-Notes/Psychoakustische-Analysen-I-02.2018.pdf); [DIN 45692 record](https://www.dinmedia.de/en/standard/din-45692/117635111).
  - It is computed as the g(z)-weighted first moment (centroid) of the specific-loudness pattern N′(z) along the Bark scale — [DAGA 2017](https://pub.dega-akustik.de/DAGA_2017/data/articles/000299.pdf).
  - The weighting is g(z) = 1 for z ≤ 16 Bark and 0.066·e^(0.171z) above 16 Bark, which is about 4 at 24 Bark. A calibration constant of about 0.11 converts the result to acum — [MetricGate](https://metricgate.com/docs/sharpness-acum-din45692/) (secondary). Software documentation gives that constant as 0.105 ≤ k < 0.115 — [Ansys DPF docs](https://devdocs.ansys.com/dpf/dpf-framework/operator-specifications/sound/compute_sharpness_din45692).
- **Zwicker's "psychoacoustic annoyance".** PA = N5·[1 + √(wS² + wFR²)]. The sharpness term is wS = 0.25·(S − 1.75)·log10(N5 + 10), applied only when S > 1.75 acum. The modulation term is wFR = 2.18/N5^0.4·(0.4F + 0.6R). Here N5 is the loudness exceeded 5 % of the time, F is fluctuation strength and R is roughness — [patent reproducing the Zwicker/Fastl model, US 10872616](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/10872616) (secondary; consistent with the Fastl & Zwicker textbook).
- **Roughness.** It is heard for amplitude fluctuations at about 15–300 Hz. For a 1 kHz tone at 100 % amplitude modulation, roughness peaks near a 70 Hz modulation rate — [Fastl & Zwicker ch. 11](https://rd.springer.com/chapter/10.1007/978-3-540-68888-4_11) (snippet). McDermott's review gives about 20–200 Hz. Slower fluctuations are heard individually rather than as timbre. "In general, the rougher a sound, the less pleasant it tends to be" — [McDermott 2011, Auditory preferences chapter](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- **The "unpleasant region".** 50 listeners rated 74 sounds. Unpleasantness mapped onto an auditory-model region at spectral frequencies of 2500–5500 Hz combined with temporal modulations of 1–16 Hz — [Kumar et al. 2008, JASA 124: 3810–3817](https://pubmed.ncbi.nlm.nih.gov/19206807/). The press release rounds this to about 2,000–5,000 Hz — [Newcastle University 2012](https://www.ncl.ac.uk/press/articles/archive/2012/10/nastynoiseswhydowerecoilatunpleasantsounds.html).
- **The chalkboard screech.** It becomes less aversive when the 2–4 kHz range is filtered out, but not when frequencies above that range are removed (Halpern, Blake & Hillenbrand 1986). Ear-canal resonance boosts 2–4 kHz by "as much as 30 dB" (Henoch & Chesky 1999). "Most highly unpleasant sounds are much less aversive at low volume" — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- Annoyance ratings of large sets of real-world sounds agree considerably across listeners, and "a fair bit of the variance" is explained by loudness, sharpness and roughness — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- **Pleasant natural sounds** (rain, waves) usually have more energy at low than at high frequencies, and slow temporal modulations rather than modulations in the roughness range — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- A product-sound summary: listeners find sounds less pleasant as they become sharper, rougher, louder and noisier — [Altinsoy, push-button sounds (TU Dresden)](https://fis.tu-dresden.de/portal/en/publications/perceptual-features-of-everyday-push-button-sounds-and-audiotactile-interaction(5bdaf8bb-9993-4480-85c0-5576373a73cd).html) (search snippet).

### Inferences
- **Computed: Bark positions and a crude sharpness estimate (0.11 × Bark position) for pure tones.** The estimate ignores the upward spread of excitation, which raises real values slightly. As a check, the method gives 0.94 at 1 kHz, close to the 1 acum reference.

  | Tone | Bark position | Approx. sharpness |
  |---|---|---|
  | 190 Hz | 1.9 Bark | about 0.2 acum |
  | 420 Hz | 4.0 | about 0.45 |
  | 520 Hz | 4.9 | about 0.55 |
  | 1040 Hz | 8.8 | about 0.95 |
  | 1300 Hz | 10.2 | about 1.1 |
  | 2000 Hz | 13.1 | about 1.45 |
  | 3150 Hz | 15.9 | about 1.75 |
  | 4000 Hz | 17.3 | about 1.9 |

- On this estimate, a pure tone stays below Zwicker's 1.75 acum annoyance knee up to about 3 kHz. So steady-state pitch alone does not make the bubbles "sharp" by the textbook metric. The stridency more plausibly comes from four other causes:
  - Energy pushed into 2–5 kHz by the second harmonic. The droplets' 2600 Hz and 4000 Hz harmonics sit inside Kumar's 2500–5500 Hz band.
  - The broadband splatter of a 1.5 ms onset and an 8 ms octave sweep (sections 3 and 6).
  - Level.
  - The ear's peak sensitivity in that same band (section 2).
- Practical direction:
  - Lower the spectral centroid by adding low partials rather than high ones; adding low-frequency loudness lowers the DIN centroid, by the definition of the metric.
  - Keep partials out of 2.5–5.5 kHz or well below the fundamental.
  - Avoid any 15–300 Hz amplitude fluctuation, such as close partials or fast tremolo.
  - Keep tonality high, i.e. clean partials and little noise.

### Gaps
- The exact Aures pleasantness equation and its coefficients could not be verified (paywalled Springer chapter and 1985 *Acustica* papers). A commonly reproduced form is P/P0 = e^(−0.7R/R0)·e^(−1.08S/S0)·(1.24 − e^(−2.43T/T0))·e^(−(0.023N/N0)²). It is recalled from the literature, NOT verified in this session, and should not be used without checking.
- No published table of DIN 45692 sharpness for pure tones versus frequency was found. The estimates above are computed approximations; a MoSQITo or ArtemiS run on the actual WAV files would replace them.
- Fluctuation strength (the textbook peak at about 4 Hz modulation) was not verified from a primary source in this session.
- These metrics were built for stationary or long sounds. No source validates them for 30–600 ms tonal cues.

---

## 2. Frequency: where is the ear most sensitive, and what does that imply for 1–5 kHz versus 200–800 Hz tones? What pitch ranges are recommended?

### Takeaway
The ear is most sensitive at about 2–5 kHz, with a deepest point near 3–4 kHz, because of the ear-canal resonance. At the same SPL, a 3 kHz tone is about 15 phon louder than a 200 Hz tone, and it also sits in the documented "unpleasant" band. Pleasant-UI guidance converges on fundamentals of roughly 150–1000 Hz, with most energy below about 2 kHz. Very low fundamentals, below about 300 Hz, lose loudness on the ear's side and are poorly reproduced by phone speakers.

### Cited Findings
- The ear is most sensitive between 2 and 5 kHz, mainly because of ear-canal resonance and the middle-ear transfer function. ISO 226:2023 uses the same data as the 2003 edition, with changes of −0.6 to +0.3 dB. The contours apply only to pure tones — [Wikipedia, Equal-loudness contour](https://en.wikipedia.org/wiki/Equal-loudness_contour).
- **Computed from the ISO 226:2003 parameter tables** ([IoSR toolbox iso226.m](https://github.com/IoSR-Surrey/MatlabToolbox)): the SPL needed to reach a given loudness level.

  | Loudness level | 200 Hz | 400 Hz | 500 Hz | 800 Hz | 1000 Hz | 1250 Hz | 1600 Hz | 2000 Hz | 2500 Hz | 3150 Hz | 4000 Hz | 5000 Hz | 6300 Hz | 8000 Hz |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
  | 60 phon | 69.9 | 63.5 | 62.1 | 59.9 | 60.0 | 62.2 | 63.2 | 60.0 | 57.3 | 56.4 | 57.6 | 60.9 | 66.4 | 71.7 |
  | 40 phon | 53.4 | 45.0 | 43.1 | 40.1 | 40.0 | 41.8 | 42.5 | 39.2 | 36.5 | 35.6 | 36.6 | 40.0 | 45.8 | 51.8 |

  All values in dB SPL. Note the small insensitivity bump at 1.25–1.6 kHz, then the most sensitive zone at 2.5–4 kHz.
- **Computed: loudness level of a 60 dB SPL tone at the app's frequencies.** Inverse of the same tables, log-frequency interpolated.

  | Tone | Loudness level |
  |---|---|
  | 190 Hz | about 47 phon |
  | 420 Hz | about 57 phon |
  | 520 Hz | about 58 phon |
  | 1040 Hz | about 60 phon |
  | 1300 Hz | about 58 phon |
  | 2000 Hz | about 60 phon |
  | 2600 Hz | about 63 phon |
  | 3150 Hz | about 63.5 phon |

  A-weighting (IEC 61672 formula, computed) is −11.4 dB at 190 Hz, −3.0 dB at 520 Hz, 0 dB at 1 kHz and +1.2 dB at 2–3.15 kHz.
- A 2–4 kHz sensitivity peak, with up to 30 dB of canal resonance gain, is proposed as the root of sharpness aversion: "they sound the loudest, and are potentially the most dangerous" — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- **Microsoft Windows UX guidelines.** Desirable UI sounds are "mid to high frequency (600 Hertz [Hz] to 2 kilohertz [kHz])", "short (less than one second)" and "soft or moderate in volume". The guidelines say "Don't use low frequencies because they travel farther, are harder to locate, and can be alarming." Windows sounds use "light, pure tones … with a soft fade-in and fade-out (soft 'edges') to prevent abrupt, jarring, percussive effects" — [Microsoft Learn, Sound (Win32 UX guide)](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound) (industry guideline, not research).
- **Patterson 1982** (UK CAA Paper 82017, auditory warnings). The fundamental should be 150–1000 Hz. Prominent components should stay within 0.5–5.0 kHz, with most of them in 1.0–4.0 kHz. That range is chosen for audibility over cockpit noise, not for pleasantness — [Patterson, CAA 82017](https://www.pdn.cam.ac.uk/system/files/documents/AuditoryWarningSystems_CAA82017.pdf).
- **Higher pitch helps recognition.** In studies with 967 online participants, high-pitched notifications were identified more accurately than low ones — [WPI HCI write-up](https://medium.com/wpihci/tempo-pitch-and-melody-can-affect-how-quickly-you-respond-to-audio-notifications-53a4306a6655) (secondary blog about a study).
- **Low frequencies preferred among warning sounds.** Of 36 Windows warning sounds, a 60 dB low-frequency "boost-type" sound was the most preferred affectively — [Japanese Journal of Ergonomics 2004, 40 Suppl. 84–87](https://www.jstage.jst.go.jp/article/jje1965/40/Supplement/40_Supplement_84/_article/-char/ja) (abstract only).
- **Phone speakers.** They weaken bass and emphasize mid-high frequencies; test on target hardware — [Toptal UX sounds guide](https://www.toptal.com/designers/ux/ux-sounds-guide) (practitioner). Bass can distort on small phone speakers — [Futurice](https://www.futurice.com/blog/designing-notification-sounds) (practitioner).
- **Low pitch in ASMR.** ASMR intensity tracked amplitude, spectral centroid and bandwidth, indicating that "low-pitched sounds with dark timbre trigger the ASMR" — [Koumura et al., bioRxiv 2019/2020](https://www.biorxiv.org/content/10.1101/2019.12.28.889907.full.pdf) (preprint).

### Inferences
- The bubble's end point (1040 Hz) is fine. Its second harmonic (2080 Hz) and the droplets (2000 Hz, with harmonics at 2600 and 4000 Hz) put energy right at the ear's most sensitive and most "unpleasant" band. At equal peak level the droplets will be heard as the loudest and sharpest cues in the set.
- The blub's end (190 Hz) is about 13 phon quieter than a 1 kHz tone at the same SPL, and small speakers will barely reproduce it. In practice the listener mostly hears its upper part and any harmonics. To make it "round" on a phone, carry the low feel with harmonics in 400–1000 Hz rather than relying on a 190 Hz fundamental.
- An evidence-consistent target: fundamentals around 300–900 Hz for most cues, rewards no higher than about 1–1.5 kHz, and little energy above about 2.5 kHz.

### Gaps
- No controlled study was found that rates pleasantness of short UI tones as a function of fundamental frequency. Microsoft's 600 Hz–2 kHz range is guidance with no cited data.
- The ISO 226 values are for steady pure tones in a free field, not for phone speakers or for 30–600 ms tones.

---

## 3. Onset: how do attack time and onset shape change hardness, clickiness and loudness? What reads as "soft", and when does it feel late?

### Takeaway
A fast attack makes a sound brighter, harder and more "transient". When the level rises faster than about 10 dB/ms the sound "seems to come on instantaneously". Below about 1 dB/ms the rise itself is audible. An abrupt gate spreads energy across the spectrum, heard as "a gentle click to a loud bang". Warning-design research recommends 20–30 ms rounded, concave-down ramps to avoid startle. Perceived timing shifts later as rise time grows: a few ms for crisp sounds, 50–100 ms for slow bowed onsets. For a UI tap sound the practical "soft" zone probably lies between about 5 and 20 ms. That window is inferred and was not found stated in any source.

### Cited Findings
- **Patterson 1982.** "When the onset of a sound rises faster than 10 dB/ms, the sound seems to come on instantaneously … When the onset rises slower than 1 dB/ms the listener can actually hear the sound level rising." He continues: "each line component in the short-term power spectrum broadens momentarily. When a sound is gated abruptly, the dispersed energy dominates the perception and it is heard as a transient, varying from a gentle click to a loud bang, depending primarily on the overall energy." Recommendations:
  - Onsets and offsets of 20–30 ms; "the gating function should be rounded and concave down".
  - A quarter-sine onset rising over 25 ms, so the slope is lowest near the top.
  - No overshoot.
  - Pulses of 100–150 ms.

  [Patterson, CAA 82017](https://www.pdn.cam.ac.uk/system/files/documents/AuditoryWarningSystems_CAA82017.pdf).
- Patterson also notes that the change in level is what captures attention ("the greater the rate of change the more demanding the sound"), but that capturing attention does not require a startling onset — [same](https://www.pdn.cam.ac.uk/system/files/documents/AuditoryWarningSystems_CAA82017.pdf).
- A rectangular gate creates discontinuities that cause audible clicks and "spectral splatter", i.e. power outside the original band — [PMC2787075](https://pmc.ncbi.nlm.nih.gov/articles/PMC2787075). Smoother transitions reduce splatter — [Wikipedia, Spectral splatter](https://en.wikipedia.org/wiki/Spectral_splatter).
- **Attack time and timbre.** Log attack time and spectral centroid are the two most robust acoustic correlates of timbre dissimilarity — [McAdams 2019, timbre chapter](https://www.mcgill.ca/mpcl/files/mpcl/mcadams_2019_timbreacoustperceptcogn_ch2.pdf). At similar spectral centroid, faster attacks are heard as brighter, probably through an interaction with centroid — [Univ. Vienna brightness studies](https://muwidb.univie.ac.at/brightness-studies/index.htm).
- **Perceptual attack time (PAT)** is a few ms for a closed hi-hat and about 50–100 ms after physical onset for a slowly bowed violin — [Wikipedia, Perceptual attack time](https://en.wikipedia.org/wiki/Perceptual_attack_time). Longer rise times move PAT and the P-centre later (Gordon 1987; Vos & Rasch 1981) — [Jyväskylä thesis](https://jyx.jyu.fi/bitstream/handle/123456789/63979/where%20is%20the%20beataccepted.pdf?sequence=1). For saxophone, rise time correlated only weakly with PAT (r = 0.143) — [Bechtold & Senn 2018, Frontiers in Psychology](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2018.01692/pdf).
- **Rise-time discrimination.** The JND is about 25 % of the rise/decay time. The Weber fraction is smallest near 80 ms and rises significantly below 20 ms — [Leiden University thesis](https://scholarlypublications.universiteitleiden.nl/access/item%3A2723023/view).
- **Practitioner reports.** One notification-sound designer reported that "lowering the attack" helped reach a sound that wasn't grating — [Rovensky, Medium](https://medium.com/@fivepointseven/how-to-design-a-pleasant-alert-sound-2ddf7a9724de) (single practitioner, page not readable; search snippet only). Another designer layers a sharp-attack element on a soft base to stay audible — [Futurice](https://www.futurice.com/blog/designing-notification-sounds) (single practitioner).
- **Button and switch research.** Switch sounds with a short decay and strong high-frequency loudness were rated most "intelligible", i.e. clearly confirming the click — [Miyairi et al. 2022, JAMDSM](https://www.jstage.jst.go.jp/article/jamdsm/16/5/16_2022jamdsm0053/_article/-char/en). For rotary switches, sharpness of the operating sound had the strongest influence on how people described the touch-and-sound experience — [Miyairi 2024, AST](https://www.jstage.jst.go.jp/article/ast/45/5/45_e24.31/_article/-char/en).

### Inferences
- The app's 1.5 ms attack climbs well over 10 dB/ms. Reaching even 40 dB above threshold in 1.5 ms is about 27 dB/ms. In Patterson's terms it "comes on instantaneously", and its splatter is part of what is heard.
- By the usual time–bandwidth reasoning, a 1.5 ms onset spreads energy over roughly 1/1.5 ms ≈ 0.7 kHz around each partial. For the 2 kHz droplet that reaches into the 2.5–5.5 kHz "unpleasant" band. This is the most likely physical cause of "brutal" and "a bit strident".
- Proposed onset targets, inferred rather than sourced:
  - About 4–8 ms raised-cosine or quarter-sine (concave-down) attacks for tap/bubble cues, which keeps the PAT short.
  - About 8–15 ms for rewards and chimes.
  - Reserve 20–30 ms (Patterson) for longer cues of 200 ms and up, where a later perceived onset does not matter.
- There is a trade-off with tactile "confirmation". Switch research links short decay and high-frequency content to crispness and "intelligibility". A soft cue can keep crispness by using a short decay rather than a hard attack.

### Gaps
- No study was found that measures "hardness" or "softness" ratings of tonal UI sounds against attack time in milliseconds. The 4–15 ms window above is an inference.
- No source states the attack time at which a feedback sound starts to feel late. PAT data come from musical tones; for a tap, audio–touch synchrony thresholds would be needed, and they were not researched here.

---

## 4. Decay and duration: which envelopes sound natural and pleasing? Why are struck or plucked "physical" sounds liked? What does research say about "satisfying" sounds?

### Takeaway
Physical resonators (bubbles, struck bars, plucks) ring with an exponential decay, and real bubbles bend their pitch only slightly: about 10 % per decay time constant. Research on "satisfying" sounds is thin. What exists points to three things. Product sounds are judged on pleasantness versus irritation and on how clearly they confirm the action. Natural "pleasant" sounds have low-frequency energy and slow modulations. "Deep, soft, dark" sounds drive ASMR.

### Cited Findings
- **Bubble physics (Minnaert).** For air bubbles in water, f0·r0 ≈ 3 m/s. A bubble rings as a damped oscillator p(t) = A0·sin(2πf(t)t)·e^(−β0 t), with β0 = π·f0·δtot. Its pitch rises as f(t) = f0(1 + ξβ0t), and "van den Doel [2005] conducted a user study and determined ξ ≈ 0.1 to be the optimal value for a realistic rise in pitch" — [Moss et al. 2010, "Sounding Liquids", ACM TOG](https://gamma.cs.unc.edu/SoundingLiquids/soundingliquids.pdf); [van den Doel 2005, "Physically based models for liquid sounds"](https://repository.gatech.edu/entities/publication/dcc121b6-5fdb-42db-b758-971522f01c70).
- The radiative damping term is δrad = √(3γp0/(ρc²)), plus a thermal term. Damping makes every bubble sound an exponentially decaying sine — [Moss et al.](https://gamma.cs.unc.edu/SoundingLiquids/soundingliquids.pdf).
- **Push-button sounds.** Everyday vocabulary for them reduced to five factors: pleasantness, confirmation, alerting, irritation and quality. Listening tests tied these to signal properties such as frequency and damping. The sound also changed how strong a tactile click felt — [Altinsoy 2020, TU Dresden](https://fis.tu-dresden.de/portal/en/publications/perceptual-features-of-everyday-push-button-sounds-and-audiotactile-interaction(5bdaf8bb-9993-4480-85c0-5576373a73cd).html) (abstract level).
- For switches, a short decay with high-frequency loudness gave the clearest ("most intelligible") click feedback, but sound level and actuation force must be balanced — [Miyairi et al. 2022](https://www.jstage.jst.go.jp/article/jamdsm/16/5/16_2022jamdsm0053/_article/-char/en).
- **Natural relaxing sounds** (ocean, rain) have more low- than high-frequency energy and slow temporal modulations. Very little research addresses the pleasantness of environmental sounds — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- **Source associations.** Knowing what made a sound changes how it is rated. A vomiting sound was rated most awful without being sharp or rough. White noise is judged less objectionable when paired with a waterfall image — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- **ASMR.** In binaural tapping and brushing sounds, ASMR estimates tracked amplitude, spectral centroid and bandwidth: "low-pitched sounds with dark timbre trigger the ASMR". Peak response came about 2 s after the feature change — [Koumura et al.](https://www.biorxiv.org/content/10.1101/2019.12.28.889907.full.pdf) (preprint).
- **Windows sounds** use echo, reverb and EQ to get "a natural, ambient feel" and "feel subtle, gentle, and consonant" — [Microsoft](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound).

### Inferences
- **The app's decay.** A time constant of 35 ms means about −8.7 dB per 35 ms, a 60 dB decay in about 240 ms (computed: T60 ≈ 6.9τ). That is a plausible small-resonator ring. Making higher partials decay faster than the fundamental, as in struck bars and plucked strings, would make the tail darken, which reads as "rounder".
- **The app's glide versus a real bubble.** The app rises 100 % (an octave) in 8 ms, about 0.23 τ, which is roughly 40× the relative glide rate of van den Doel's "realistic" ξ = 0.1. A physically plausible bubble with τ = 35 ms would rise only about 10 % (≈1.7 semitones) by 35 ms and about 30 % (≈4.5 semitones) by 105 ms. This is the strongest evidence-based lever for "less brutal".
- Why physical sounds tend to please, synthesised from the sources:
  - Their envelopes are exponential and have no edges.
  - Their spectra darken over time.
  - Their pitch movement is small.
  - They carry a benign source association (water, wood).

  All of these line up with the low-sharpness, low-roughness, high-tonality profile.

### Gaps
- No peer-reviewed study of "oddly satisfying" sounds as a category was found, and no study of "satisfying" ratings for camera shutters or car doors with numeric results.
- No experiment was found that compares envelope shapes (exponential versus linear versus hold-then-release) for UI-cue pleasantness.
- The thermal damping constant Gth was not retrieved, so a realistic τ for a 500 Hz–1 kHz bubble was not computed.

---

## 5. Harmonic content: pure sine, a few harmonics, inharmonic partials; even/odd harmonics, sub-octave, detuning, onset noise

### Takeaway
Harmonic spectra are preferred over inharmonic ones; that preference is what drives the liking of consonance. Concentrating energy in the first five harmonics sounds "smooth, sonorous, full", while energy in harmonics 6–10 adds "edge". A few inharmonic partials make a tone "harsher or shriller". Close partials that beat at about 15–300 Hz add roughness. A lone sine is clean but timbrally anonymous. No solid evidence was found on even versus odd harmonics, on a sub-octave, or on onset noise for pleasantness.

### Cited Findings
- **Patterson 1982 on harmonics.** "If the first five harmonics have a significant proportion of the energy, the note will sound 'smooth', 'sonorous', and 'full'. As the energy shifts to higher harmonics the note sounds 'sharper' and it has more 'edge'." He recommends that low-priority sounds put relatively more energy in harmonics 1–5. He also notes: "If a multi-component stimulus is essentially harmonic, but incorporates a small number of inharmonic components, it still sounds like a musical note, but with a harsher or shriller timbre". "Sets of exclusively high harmonics produce a thin, buzzy sound." "Single-component sounds (sinusoids) all have the same sound quality or timbre" — [Patterson, CAA 82017](https://www.pdn.cam.ac.uk/system/files/documents/AuditoryWarningSystems_CAA82017.pdf).
- **McDermott, Lehr & Oxenham 2010** (more than 250 subjects). Listeners preferred stimuli without beats and with harmonic spectra, but only the harmonicity preference correlated with consonance preference. Inharmonic test tones were made by small perturbations of harmonic frequencies; beating pairs were 0.75 or 1.5 semitones apart. Harmonicity preference grew with years of instrument playing — [McDermott, Lehr & Oxenham 2010, Current Biology](https://mcdermottlab.mit.edu/papers/McDermott_Lehr_Oxenham_2010_consonance_individual_differences.pdf).
- **Plomp & Levelt 1965.** Two pure tones are consonant when they are more than a critical bandwidth apart. Dissonance is greatest at about 1/4 of a critical bandwidth — [Plomp & Levelt 1965, JASA (PubMed)](https://pubmed.ncbi.nlm.nih.gov/5831012/); [PDF](https://www.math.miami.edu/~armstrong/592sp15/Plomp_Levelt_1965.pdf).
- **Urgency (Edworthy, Loxley & Dennis 1991).** Fundamental frequency, harmonic series, amplitude envelope shape and delayed harmonics all have clear and consistent effects on perceived urgency — [Plymouth research portal](https://researchportal.plymouth.ac.uk/en/publications/improving-auditory-warning-design-relationship-between-warning-so/). Hellier, Edworthy & Dennis 1993 scaled speed, f0, repetition units and inharmonicity as urgency contributors under Stevens's power law — [Plymouth](https://researchportal.plymouth.ac.uk/en/publications/improving-auditory-warning-design-quantifying-and-predicting-the-/).
- **Timbre semantics.** Across languages, "texture" related to how energy is distributed across harmonic partials. "Thickness" related to inharmonicity and spectral-centroid variation — [Zacharakis, Pastiadis & Reiss 2014, Music Perception](https://joshreiss.github.io/documents/2014/Zacharakis%20Pastiadis%20Reiss%20-%20Music%20Perception.pdf) (search-snippet level).
- **Industry descriptions.** Samsung's One UI guidelines describe the sine waveform as giving a soft, clean feel — [Samsung One UI sound](https://developer.samsung.com/one-ui/sound-and-haptic/sound.html) (search snippet). Microsoft favours "light, pure tones" — [Microsoft](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound).

### Inferences
- The app's second harmonic at −14 dB is a reasonable "warming" choice when the fundamental is low, because it adds body. It becomes a liability when the fundamental is 1–2 kHz, since the harmonic lands at 2–4 kHz.
  - Scale harmonic level with pitch: more harmonics for low cues, fewer or none for high cues.
  - Or let harmonics decay faster than the fundamental.
- The urgency literature suggests that inharmonic partials, or a "delayed harmonic" entering after the onset, push a cue toward "alarm". Keep reward cues strictly harmonic.
- A sub-octave or extra low partial lowers the spectral centroid and therefore the computed sharpness, by the DIN definition. On a phone speaker, though, a sub-octave below about 300 Hz will mostly not be reproduced.
- **Detuning and chorus.** At 1 kHz, a 0.5 % detune gives 5 Hz beats. That is slow fluctuation, not roughness, but it falls inside Kumar's unpleasant 1–16 Hz modulation band if the energy sits at 2.5–5.5 kHz. Detuning larger than about 15 Hz enters the roughness range. For short cues the recommendation is no detuning on high partials.

### Gaps
- No peer-reviewed evidence was found that even versus odd harmonics differ in pleasantness. "Hollow/clarinet-like odd harmonics" is common practitioner lore, not found sourced.
- No study was found on adding a short noise burst at onset (the "breathy" attack) to short tonal UI cues.
- No study was found on sub-octave reinforcement and perceived warmth for short tones.

---

## 6. Pitch movement: how are fast glides and wide intervals in a few milliseconds perceived?

### Takeaway
In warning design a brief frequency glide is an explicit tool to *raise* perceived urgency. Real bubbles bend only about 10 % per decay time constant. Faster pitch velocity also distorts perceived pitch change and duration. An octave in 8 ms is far outside the "natural" bubble range and in the "urgency/zap" range.

### Cited Findings
- Patterson recommends that for immediate-action warnings "the sounds might contain a few quasi-harmonic components and/or a brief frequency glide to increase the perceived urgency of the sounds" — [Patterson, CAA 82017](https://www.pdn.cam.ac.uk/system/files/documents/AuditoryWarningSystems_CAA82017.pdf).
- Realistic bubble pitch rise: f(t) = f0(1 + ξβ0t), with ξ ≈ 0.1 chosen by user study as "optimal … for a realistic rise in pitch" — [Moss et al. citing van den Doel 2005](https://gamma.cs.unc.edu/SoundingLiquids/soundingliquids.pdf).
- Judgments of glide pitch change and duration are pulled toward an expected value derived from pitch velocity, with larger distortions at faster velocities — [Henry & McAuley 2013, PLOS ONE (PMC3735601)](https://pmc.ncbi.nlm.nih.gov/articles/PMC3735601). Glides with faster pitch change are perceived as longer (Henry 2011, cited by [Brugos & Barnes 2014](https://blogs.bu.edu/prosodylab/files/2014/06/brugos-barnes-2014.pdf)).
- Higher f0 and faster temporal patterns increase perceived urgency — [Edworthy et al. 1991 via Plymouth portal](https://researchportal.plymouth.ac.uk/en/publications/improving-auditory-warning-design-relationship-between-warning-so/).

### Inferences
- An octave in 8 ms is 1.5 semitones per ms. Its instantaneous frequency sweeps about 520 Hz in 8 ms, so the onset is effectively a broadband chirp: a "zap" or "laser" percept stacked on the 1.5 ms attack splatter.
- To keep the "bubble" identity without brutality:
  - Shrink the bend to about 2–5 semitones.
  - Stretch it over 30–80 ms, following the bubble law with ξ around 0.1–0.3.
  - Or start the bend under a softer attack so the fastest part of the sweep is at low level.
- Blubs falling from 420 to 190 Hz (about 14 semitones) also cross from audible to poorly reproduced on phone speakers. A smaller drop (about 5–7 semitones) ending around 250–300 Hz would keep the "falling" gesture audible.

### Gaps
- No study was found that rates the pleasantness of very fast (under 20 ms) pitch glides against slower ones, nor any study of the pitch heard at the end of a short glide. The classical work (Nábělek et al., d'Alessandro & Castellengo) was not retrieved.

---

## 7. Consonance: which intervals and scales sound pleasant and resolved for 2–3 note cues; what makes a figure feel finished rather than nagging?

### Takeaway
Consonant intervals (octave, fifth, fourth, major third and sixth, major triad) are rated more pleasant than dissonant ones (seconds, sevenths, tritone, augmented triad). The preference is tied to harmonicity and is stronger in people with musical experience. Melody and mode measurably change how notification patterns are perceived. No research was found that defines "finished versus nagging" for a two- or three-note UI cue.

### Cited Findings
- **McDermott et al. 2010.** Ratings were taken for the 12 chromatic intervals and for triads. The interval consonance score was the mean of the five highest-rated minus the five lowest-rated intervals; the triad score was the major triad minus the augmented triad. The minor second is dissonant because it contains many close but non-identical partial pairs that beat; the fifth's partials are near-harmonic. Test–retest reliability of consonance measures was 0.60–0.75 (intervals) — [McDermott, Lehr & Oxenham 2010](https://mcdermottlab.mit.edu/papers/McDermott_Lehr_Oxenham_2010_consonance_individual_differences.pdf).
- **Plomp & Levelt 1965.** Pure-tone pairs are consonant beyond one critical bandwidth and most dissonant at about 1/4 of one — [PubMed](https://pubmed.ncbi.nlm.nih.gov/5831012/).
- **Bowling, Purves & Gill 2018.** Ratings of all 12 dyads, 66 triads and 220 tetrads were predicted by similarity to voiced speech — [PNAS 115: 216–221 (PubMed)](https://www.pubmed.gov/29255031/). This is contested by [Goffinet 2018](https://jackgoffinet.github.io/pdfs/little_evidence.pdf).
- **Melody and mode in notifications.** In a CHI 2020 study (n = 39), melody and mode had significant effects on how notification sound patterns were perceived (trust in a system); pitch showed only tendencies — [Schmidmaier et al. 2020](https://www.medien.ifi.lmu.de/pubdb/publications/pub/schmidmaier2020chi/schmidmaier2020chi.pdf) (search snippet).
- To make a custom version of an existing system sound, Microsoft says to "preserve the same pitch and interval, but change the orchestration or timbre", and to make sounds "related variations on a theme" — [Microsoft](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound).

### Inferences
- For success and reward figures, use consonant steps (major third, fourth, fifth, octave) inside a major pentatonic or major triad. Avoid seconds sounding simultaneously; overlapping decays of adjacent notes create beating.
- A figure that lands on the tonic or the fifth of an implied major chord should read as resolved, and one ending on the second or seventh as open. This rests on general music-theory convention, not on found UI research.
- Overlapping tails of successive notes matter. Two decaying notes a second apart (for example 1300 and 1460 Hz) beat at about 160 Hz, which is inside the roughness range.

### Gaps
- The exact per-interval mean ratings in McDermott 2010 were not extractable (figure only).
- No research was found on what makes a short rising or falling UI figure feel "finished" rather than "nagging". The rising = positive, falling = negative convention was not verified in a primary source in this session.

---

## 8. Loudness of short sounds: temporal integration; comparing cues of different length and spectrum

### Takeaway
Below roughly 100–300 ms the ear integrates energy. At threshold the integration is close to perfect: about 8–10 dB per tenfold duration change, up to about 200–250 ms. For loudness it is level-dependent: a 5 ms tone must be about 10–19 dB more intense than a 200 ms tone to sound equally loud, most at moderate levels. LUFS meters use a 400 ms window (momentary) or a 3 s window (short-term), so they only roughly reflect this. A-weighting or a Zwicker/Moore loudness model is needed to account for spectrum.

### Cited Findings
- For mid-frequency tones between 10 and about 100–200 ms, detection thresholds closely approximate perfect energy integration (about 8–10 dB per decade of duration) — [Springer, Perception & Psychophysics](https://link.springer.com/content/pdf/10.3758/BF03204975.pdf) (search snippet). A critical duration of about 250 ms is also reported — same search set.
- Patterson: "up to 50 ms detection of a tone in noise improves 3 dB per doubling of signal duration, and … beyond 300 ms increasing signal duration has little effect". The more recent research puts the integration time under 50 ms — [Patterson, CAA 82017](https://www.pdn.cam.ac.uk/system/files/documents/AuditoryWarningSystems_CAA82017.pdf).
- **Florentine, Buus & Poulsen.** The level difference between equally loud 5 ms and 200 ms tones varies non-monotonically with level: about 10–12 dB near threshold, a maximum of 18–19 dB when the 5 ms tone is about 56 dB SPL, and about 10 dB near 100 dB SPL — [ASA 1995 abstract](https://auditory.org/asamtgs/asa95wsh/2pPP/2pPP35.html). A related 1 kHz study with a masker found a peak of 27 dB — same source set (abstract level).
- Across many studies, the slope of loudness integration is generally less than 10 dB per decade and depends strongly on frequency — [search-set summary, Perception & Psychophysics](https://link.springer.com/content/pdf/10.3758/BF03212223.pdf) (snippet; attribution uncertain).
- **EBU Tech 3341.** Momentary loudness uses a 0.4 s sliding rectangular window and short-term loudness a 3 s window, neither gated, based on ITU-R BS.1770 K-weighting — [EBU Tech 3341](https://tech.ebu.ch/docs/tech/tech3341.pdf). ITU-R BS.1771 instead defines momentary loudness with a first-order IIR filter of 400 ms time constant — [ITU-R BS.1771-1](https://www.itu.int/dms_pubrec/itu-r/rec/bs/R-REC-BS.1771-1-201201-I!!MSW-E.docx).
- Zwicker loudness is standardised as ISO 532-1:2017 and feeds the DIN 45692 sharpness computation — [search summary](https://mediatum.ub.tum.de/doc/1138536/1138536.pdf); [Ansys docs](https://devdocs.ansys.com/dpf/dpf-framework/operator-specifications/sound/compute_sharpness_din45692).
- **Microsoft on relative levels.** Keep sounds "roughly the same volume as the typical Windows sound". Set frequently occurring sounds "slightly softer". "Sounds don't have to be loud or harsh to attract attention" — [Microsoft](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound).
- Highly unpleasant sounds are much less aversive at low volume — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).

### Inferences
- With the app's τ = 35 ms decay, the effective (energy) duration is only about 17 ms (τ/2 for power). Its loudness is therefore driven mostly by the peak and the attack. Two cues with the same peak level can differ in loudness by several dB depending on τ, and a cue with a longer tail will sound louder.
- For leveling the set, a practical approach:
  - Measure each cue's K-weighted or A-weighted energy over a fixed 400 ms window that contains the whole cue (LUFS-M peak). That window is close to the integration ceiling and penalises longer tails appropriately.
  - Then check by ear, because LUFS ignores the 2–4 kHz sharpness component.
  - A Zwicker time-varying loudness (ISO 532-1) or a Moore–Glasberg model would be the evidence-based alternative.
- High cues (2 kHz) get +1.2 dB of A-weighting and about 63 phon at 60 dB SPL near 2.6–3.15 kHz, while low cues lose up to −11 dB. Equal peak amplitude in the files therefore means very unequal perceived loudness: the droplets will dominate.

### Gaps
- No source gave target LUFS values for mobile UI sounds; none was searched in depth.
- No study was found validating LUFS or ISO 532 against perceived loudness for 30–600 ms tonal UI cues.

---

## 9. Repetition: habituation and annoyance for sounds heard dozens of times a day

### Takeaway
Habituation to sounds is only partial. Annoyance has both a perceptual component (the sound itself) and an interruption component (when and how often it plays). Liking rises with the first exposures, often plateauing after about 10, but for simple stimuli further repetition lowers pleasingness. Guidance converges: the more often a sound plays, the softer and less obtrusive it should be.

### Cited Findings
- **Mere exposure.** Liking increases with repeated exposure "at least up to a point (Zajonc, 1968), often plateauing after about 10 exposures (Bornstein …)". Smith & Cuddy 1986 found that repetition decreased pleasingness for harmonically simple melodies and increased it for complex ones. Under focused listening, liking rose then fell with repetition — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).
- **Partial habituation.** Interference from sound may be stable and hard to habituate; prolonged exposure produces some habituation, but short quiet periods drive rapid recovery — [review, PMC8916232](https://pmc.ncbi.nlm.nih.gov/articles/PMC8916232) (search-snippet level).
- **Two kinds of alarm annoyance.** Bottom-up perceptual annoyance is separate from top-down interruption annoyance, and sounds "may be well designed but poorly positioned within the workflow" — same search set ([PMC7986449](https://pmc.ncbi.nlm.nih.gov/articles/PMC7986449), attribution approximate).
- **Microsoft.** "The more often a sound is played, the less obtrusive it should be." "Don't repeat a sound more than two times consecutively." "For a consecutive sequence of related sound events, play a sound only on the first event." "Consider not assigning sounds to frequently occurring events by default." "Users will turn off their sound completely if they become annoyed by frequent, repetitive, jarring … sounds" — [Microsoft](https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-sound).
- Earcon guidance: keep all earcons within a narrow volume range, since intensity is the main cause of annoyance — [Brewster, Wright & Edwards summary (Dalhousie course notes)](https://web.cs.dal.ca/~jamie/teach/SimonCrowle/MultimodalInteraction/Earcons_4_.html) (secondary).
- Participants sometimes chose notification sounds that fit their environment — [DFKI 2017](https://dfki.de/fileadmin/user_upload/import/10571_auditory_notifications2017.pdf) (search snippet).

### Inferences
- Frequent cues (tap bubbles) should be the quietest and simplest in the set, with no glide drama. Rarer cues (rewards) can be slightly louder and more musical.
- Small random variation (pitch ±1–2 semitones within a consonant set, slight level jitter) may slow the "simple stimulus wears out" effect of Smith & Cuddy. That is an inference; no UI study was found.
- Because the aversion to sharp, loud sounds falls off steeply at low level (McDermott), lowering the overall level is probably the single cheapest fix for "too loud" and partly for "strident".

### Gaps
- No longitudinal study was found of pleasantness or annoyance of a specific UI sound over days or weeks of real use.
- No study was found on the effect of random variation (round-robin samples) on habituation to UI sounds.

---

### Summary of evidence-based levers for the app's set (inferences, for the report writer)
1. **Attack.** Go from 1.5 ms to about 4–8 ms concave-down (raised-cosine or quarter-sine) for taps and about 8–15 ms for rewards. Sources: Patterson's 1–10 dB/ms rule and 20–30 ms warning ramps; splatter.
2. **Glide.** Go from an octave in 8 ms to about 2–5 semitones over 30–80 ms. Sources: bubble law with ξ ≈ 0.1; glides raise urgency.
3. **Spectrum.** Keep partials out of 2.5–5.5 kHz. Lower the droplets (for example 2000 → 1000–1300 Hz) and drop their second harmonic, or decay it faster. Sources: Kumar, Halpern, ISO 226, DIN sharpness centroid.
4. **Harmonics.** Keep strictly harmonic content, concentrated in harmonics 1–5. Avoid detuned or beating partials and overlapping seconds. Sources: Patterson; McDermott 2010; Plomp–Levelt.
5. **Level.** Bring the set down and level it by energy over a 400 ms window, with the most frequent cues the quietest. Sources: temporal integration, EBU 3341, Microsoft, McDermott.
6. **Low cues.** End the blubs at about 250–300 Hz and carry them with harmonics at 400–1000 Hz, given the ISO 226 loss and phone speakers.
