# Outils de synthèse procédurale (non IA) pilotables depuis un terminal pour des bruitages d'interface courts (état décembre 2026)

Contexte de mesure : les métadonnées Homebrew, PyPI et npm ci-dessous ont été lues le 2026-12-15 depuis la machine (`brew info --json=v2`, API JSON de PyPI, `npm view`). La taille des bouteilles Homebrew est la taille compressée téléchargée (la taille installée est plus grande). Mesures locales du même jour : Homebrew 7.0.20, Python 3.14.8, Node 24.18.0, 16 Gio libres sur le volume de données (plus que les ~3 Go annoncés, mais le volume est plein à 93 %, donc la prudence reste de mise). Deux essais pratiques ont été faits dans un dossier temporaire (jsfxr et ZzFX sous Node, un modèle de bulle en numpy) ; aucun son n'a été écouté, seul le format des fichiers a été contrôlé avec ffprobe.

Calcul utile : un WAV PCM 16 bits mono 44,1 kHz coûte 88 200 octets par seconde, donc 700 ms = 61 740 octets + 44 octets d'en-tête. Tout son dans la cible (40 à 700 ms) tient sous 100 Ko quel que soit l'outil, tant que la sortie est bien en 16 bits mono.

## 1. Famille sfxr (sfxr, bfxr, jsfxr, paquet npm `jsfxr`, ZzFX, ChipTone) : scriptable depuis Node ? Sons doux ou seulement 8 bits ?

### Takeaway
jsfxr et ZzFX se pilotent tous deux depuis Node.js 24 et écrivent du WAV 16 bits mono 44,1 kHz (vérifié le 2026-12-15) ; tous deux sont minuscules (30 à 50 Ko) et sous licences très permissives (Unlicense, MIT). Mais leurs générateurs « blip / pickup / select » sont pensés rétro (carré ou dent de scie par défaut, enveloppes linéaires) : on peut forcer une sinusoïde et adoucir, mais il manque des enveloppes exponentielles et un vrai filtrage, donc « doux et rond » demande d'outrepasser les préréglages. bfxr2 n'a pas d'API Node documentée, ChipTone n'est qu'une application graphique (mais ses sons sont CC0).

### Cited Findings
**jsfxr (paquet npm `jsfxr`)**
- Version 1.4.1, modifiée le 2026-05-05, 50 Ko décompressés, fournit un exécutable `sfxr-to-wav` — [npm jsfxr](https://www.npmjs.com/package/jsfxr) (lu via `npm view`).
- Licence : Unlicense (fichier UNLICENSE dans le dépôt et dans le paquet) ; le dépôt ne dit rien du statut des sons générés — [GitHub chr15m/jsfxr](https://github.com/chr15m/jsfxr).
- API documentée : `import { sfxr } from "jsfxr"` ou `require("jsfxr").sfxr` ; `sfxr.generate(preset)`, `sfxr.toBuffer(sound)` (échantillons, 44 100 Hz par défaut), `sfxr.toWave(sound)` (objet avec `dataURI` WAV), classes de bas niveau `SoundEffect` et `Params`, `params.mutate()` — [GitHub chr15m/jsfxr](https://github.com/chr15m/jsfxr).
- Préréglages : `pickupCoin`, `laserShoot`, `explosion`, `powerUp`, `hitHurt`, `jump`, `blipSelect`, `synth`, `tone`, `click`, `random` — [GitHub chr15m/jsfxr](https://github.com/chr15m/jsfxr).
- Paramètres : `wave_type`, `sound_vol`, `sample_rate`, `sample_size`, `p_env_attack`, `p_env_sustain`, `p_env_punch`, `p_env_decay`, `p_base_freq`, `p_freq_limit`, `p_freq_ramp`, `p_freq_dramp`, `p_vib_strength`, `p_vib_speed`, `p_arp_mod`, `p_arp_speed`, `p_duty`, `p_duty_ramp`, `p_repeat_speed`, `p_pha_offset`, `p_pha_ramp`, `p_lpf_freq`, `p_lpf_ramp`, `p_lpf_resonance`, `p_hpf_freq`, `p_hpf_ramp` — [GitHub chr15m/jsfxr](https://github.com/chr15m/jsfxr).
- `sfxr-to-wav` : prend une définition base58 (celle des URL sfxr.me) ou un JSON sur l'entrée standard, un argument en `.wav` comme nom de sortie, et fixe `sample_size` à 8 bits et `sound_vol` à 0,25 ; il n'accepte pas de nom de préréglage — [sfxr-to-wav](https://github.com/chr15m/jsfxr/blob/master/sfxr-to-wav).
- Lecture du code installé (sfxr.js, 1.4.1) : formes d'onde `SQUARE = 0`, `SAWTOOTH = 1`, `SINE = 2`, `NOISE = 3` ; `Params` a `sample_size = 8` par défaut ; `blipSelect()` tire `wave_type = rnd(1)` (donc carré ou dent de scie, jamais sinus), `p_base_freq = 0.2 + frnd(0.4)`, attaque 0, sustain 0,1 à 0,2, decay 0 à 0,2, passe-haut 0,1 ; l'enveloppe est linéaire par segments (`env_vol = envf`, `1 - envf`) ; suréchantillonnage ×8 — [sfxr.js dans le dépôt](https://github.com/chr15m/jsfxr/blob/master/sfxr.js) (lu localement dans le paquet npm).
- Essai du 2026-12-15 (Node 24.18, sans aucune cale) : `const J = require('jsfxr'); const p = new J.Params(); p.blipSelect(); p.wave_type = 2; p.sample_size = 16; p.sample_rate = 44100; const w = new J.SoundEffect(p).generate();` puis écriture de `Buffer.from(w.dataURI.split(',')[1], 'base64')` → fichier `pcm_s16le`, 44 100 Hz, mono, 91 ms, 8 112 octets (contrôlé par ffprobe) — mesure locale. Attention : `SoundEffect`/`Params` sont exportés au niveau racine (`require('jsfxr').Params`), pas sous `sfxr` (`sfxr.Params` n'est pas un constructeur) — mesure locale.

**ZzFX**
- Paquet `zzfx` 1.4.0, MIT, 30 Ko, modifié le 2026-10-01 — [npm zzfx](https://www.npmjs.com/package/zzfx). README : « MIT licensed, use it anywhere! » ; concepteur web : [killedbyapixel.github.io/ZzFX](https://killedbyapixel.github.io/ZzFX) ; quelques sons d'exemple et une génération aléatoire « from presets » — [GitHub KilledByAPixel/ZzFX](https://github.com/KilledByAPixel/ZzFX).
- `ZZFX.buildSamples` (21 paramètres, dans l'ordre, avec défauts) : volume 1, randomness 0,05, frequency 220, attack 0, sustain 0, release 0,1, shape 0, shapeCurve 1, slide 0, deltaSlide 0, pitchJump 0, pitchJumpTime 0, repeatTime 0, noise 0, modulation 0, bitCrush 0, delay 0, sustainVolume 1, decay 0, tremolo 0, filter 0 ; fréquence d'échantillonnage 44 100 ; renvoie un tableau de flottants sans toucher à l'audio — [ZzFX.js](https://github.com/KilledByAPixel/ZzFX/blob/master/ZzFX.js).
- Le module instancie `audioContext: new AudioContext` à l'import, donc il plante sous Node sans cale — [ZzFX.js](https://github.com/KilledByAPixel/ZzFX/blob/master/ZzFX.js). Le `wav.js` fourni renvoie une URL de Blob (navigateur), pas un fichier — lecture du paquet installé.
- Lecture du code : `shape` 0 = sinus, 1 = triangle, 2 = dent de scie, 3 = tan écrêtée, 4 = bruit, 5 = carré à rapport cyclique (`shapeCurve`) ; enveloppe attack/decay/sustain/release linéaire ; `randomness` multiplie la fréquence par un tirage `Math.random()` à chaque rendu ; `filter` est un biquad passe-bas (positif) ou passe-haut (négatif) — [ZzFX.js](https://github.com/KilledByAPixel/ZzFX/blob/master/ZzFX.js) (lu localement).
- Essai du 2026-12-15 : `globalThis.AudioContext = class { constructor(){ this.sampleRate = 44100 } }` puis `import('…/zzfx/ZzFX.js')`, `ZZFX.buildSamples(0.8, 0, 600, 0.005, 0.02, 0.08, 0, 1, 20)` et écriture d'un en-tête WAV de 44 octets fait main → `pcm_s16le`, 44 100 Hz, mono, 105 ms, 9 304 octets — mesure locale.

**bfxr / bfxr2, sfxr d'origine, ChipTone**
- bfxr2 : dépôt sous licence MIT ; seule API documentée = bibliothèque navigateur (variable globale `bfxr`, ex. `bfxr.preset("Bfxr", "jump", 12345)`, `bfxr.play(jump)`) ; Node n'apparaît que pour la construction ; rien sur les droits des sons — [GitHub increpare/bfxr2](https://github.com/increpare/bfxr2).
- Je n'ai trouvé aucune page officielle donnant les conditions d'usage des sons du bfxr historique (bfxr.net) ; seules des banques tierces « faites avec bfxr » affichent leur propre licence — [recherche itch.io / Freesound, ex.](https://rmocci.itch.io/lazy-bfxr).
- ChipTone (Tom Vian, SFB Games) : « All sounds created using ChipTone are FREE to use for any purpose, commercial or otherwise, under the CC0 licence » ; plateformes Windows, macOS, HTML5, souris uniquement ; aucune API ni ligne de commande ; dernier billet de développement le 2021-01-04 — [itch.io ChipTone](https://sfbgames.itch.io/chiptone) ; confirmation par le développeur citée par [PC Gamer](https://pcgamer.com/create-sound-effects-for-games-or-just-for-fun-with-this-awesome-tool).

### Inferences
- jsfxr et ZzFX conviennent pour produire vite des variantes scriptées (et, pour ZzFX, une ligne de 21 nombres par son est un format compact à versionner), mais le caractère « doux » dépend de choix à contre-courant des préréglages : sinus forcé, `bitCrush 0`, `noise 0`, `randomness 0` (sinon chaque rendu diffère), petite attaque pour éviter le clic. Les enveloppes linéaires donnent une queue moins naturelle qu'une décroissance exponentielle : pour des bulles, c'est la limite principale.
- Le passe-bas de jsfxr est résonant et les deux outils n'ont ni réverbération ni enveloppe de filtre fine : on les réserve aux prototypes ou à un post-traitement ailleurs (sox, numpy).
- Statut des sons : rien n'interdit l'usage commercial des sorties de jsfxr (Unlicense) ou ZzFX (MIT), qui sont du code et non des banques d'échantillons ; ChipTone est le seul à le dire explicitement (CC0) mais il est inutilisable sans interface graphique.

### Gaps
- Licence du sfxr original (DrPetter) et du bfxr historique non revérifiées en décembre 2026 (aucune page officielle trouvée pour bfxr).
- Aucun préréglage « bubble » ou « drop » n'existe dans la famille sfxr ; je n'ai pas trouvé de recettes ZzFX publiées spécifiquement douces.

## 2. Langages de synthèse textuels en rendu hors ligne (SuperCollider, Csound, Faust, ChucK, Pure Data, Sonic Pi, sox, Tone.js sous Node) et instruments « bulle / goutte / pop » publiés

### Takeaway
Tous sauf Sonic Pi savent écrire un WAV sans périphérique audio. Les plus légers à installer sont sox (bouteille < 1 Mo), ChucK (21 Mo, sans dépendance, licence MIT ou GPL au choix) et Faust en WebAssembly via npm (35 Mo, évite les ~457 Mo compressés de LLVM qu'exige la formule Homebrew `faust`). SuperCollider (DMG de 250 Mo) et Sonic Pi (183 Mo) sont lourds. Instruments publiés : bulle de Farnell en Pd (sans licence affichée) et son portage SuperCollider sur Wikibooks (CC BY-SA 4.0), goutte d'eau PhISEM prête à l'emploi dans ChucK (`Shakers`, préréglage 4) et Csound (`dripwater`, `STKShakers`).

### Cited Findings
**SuperCollider**
- Cask `supercollider` 3.14.1, DMG universel de 250 Mo — [Homebrew cask supercollider](https://formulae.brew.sh/cask/supercollider) (taille mesurée par requête HEAD sur l'URL GitHub du DMG).
- Rendu hors ligne : `Score.recordNRT(outputFilePath: "~/nrt-help.wav".standardizePath, headerFormat: "wav", sampleFormat: "int16", options: server.options, duration: 1, action: { "done".postln })` ; `outputFilePath`, `options` (nombre de canaux via `ServerOptions`) et `duration` sont les arguments importants — [SC Guide Non-Realtime-Synthesis](https://doc.sccode.org/Guides/Non-Realtime-Synthesis.html).
- Ligne de commande du serveur : `-N cmd-filename input-filename output-filename sample-rate header-format sample-format`, ex. `scsynth -N score.osc _ out.aiff 48000 AIFF int24`, `_` = pas de fichier d'entrée, `-o 1` pour du mono ; le serveur ne se connecte à aucun pilote audio et écrit aussi vite qu'il peut — [page man scsynth](https://dyn.manpages.debian.org/testing/supercollider-server/scsynth.1) ; [Guide NRT](https://docs.supercollider.online/Guides/Non-Realtime-Synthesis.html).
- Sur macOS, `sclang` et `scsynth` sont dans `SuperCollider.app/Contents/MacOS` — [README_MACOS (fork)](https://github.com/morfant/supercollider/blob/develop/README_MACOS.md). `sclang script.scd` exécute un script ; sous Linux, `QT_QPA_PLATFORM=offscreen` permet de tourner sans affichage ; non confirmé pour macOS — [page man sclang](https://dyn.manpages.debian.org/trixie/supercollider-language/sclang.1).
- Bulle publiée (portage de Farnell, Wikibooks « Designing Sound in SuperCollider/Bubbles ») : `SynthDef(\bubblebub, { |out=0, t_trig=0, attack=0.01, decay=0.08, pitchcurvelen=0.1, freq=1000, doneAction=0, amp=0.1| … amp = amp * EnvGen.ar(Env.perc(attack, decay).delay(0.003), t_trig, doneAction: doneAction); pitch = freq * EnvGen.ar(Env.new([0,0,1],[0,1]).exprange(1, 2.718), t_trig, timeScale: pitchcurvelen); son = SinOsc.ar(pitch); son = HPF.ar(son, 500) * amp * 10; Out.ar(out, son); })` : sinus dont la hauteur monte d'un facteur e en 0,1 s, enveloppe percussive 10 ms / 80 ms, fréquences tirées entre 1 000 et 3 000 Hz ; les petites bulles sont plus aiguës, plus faibles et plus courtes ; texte sous CC BY-SA 4.0, page modifiée le 2020-04-16 — [Wikibooks, Bubbles](https://en.wikibooks.org/wiki/Designing_Sound_in_SuperCollider/Bubbles).
- Licence de SuperCollider : GPL-3.0 d'après le dépôt (non relu dans cette session) — [GitHub supercollider](https://github.com/supercollider/supercollider).

**Csound**
- Formule `csound` 7.0.0, LGPL-2.1-or-later, bouteille de 7 Mo, mais dépendances : gettext, jack, lame, liblo, libsamplerate, libsndfile, portaudio, portmidi, python@3.15 (bouteille de 20 Mo) et leurs propres dépendances (openssl@4, sqlite, etc.) — [Homebrew csound](https://formulae.brew.sh/formula/csound).
- Rendu fichier : remplacer `-odac` par `-o dripwater.wav -W` dans les options du `.csd` — [manuel Csound, dripwater](https://csound.com/docs/manual/dripwater.html).
- Opcode `dripwater` (modèle semi-physique de goutte d'eau) : `ares dripwater kamp, idettack [, inum] [, idamp] [, imaxshake] [, ifreq] [, ifreq1] [, ifreq2]` ; `inum` 10 par défaut ; amortissement = 0,996 + idamp × 0,002 ; `imaxshake` 0 à 1 ; résonances par défaut 450, 600, 750 Hz ; exemple : `adrp dripwater .1, 0.09, 10, .9, imaxshake, ifreq, ifreq1, ifreq2` avec des notes `i1 … 0.5 0.5 430 1000 800` — [manuel Csound, dripwater](https://csound.com/docs/manual/dripwater.html).
- Opcode `STKShakers` (PhISEM de Perry Cook) : maraca, sekere, cabasa, carillon de bambou, « Water Drops » (sélection d'instrument 4), tambourin, grelots, guiro — [manuel Csound, STKShakers](https://csound.com/docs/manual/STKShakers.html).

**Faust**
- Formule `faust` 2.95.5 ; Homebrew l'étiquette GPL-2.0-or-later ; dépendances libmicrohttpd, libsndfile et **llvm** (bouteille compressée de 457 Mo) — [Homebrew faust](https://formulae.brew.sh/formula/faust) ; [Homebrew llvm](https://formulae.brew.sh/formula/llvm). Le fichier COPYING du dépôt (compilateur 2.97.0) dit au contraire LGPL 2.1 ou ultérieure, sans exception écrite pour le code généré — [COPYING.txt](https://github.com/grame-cncm/faust/blob/master-dev/COPYING.txt).
- Alternative sans LLVM : `@grame/faustwasm` 0.25.1 (npm, LGPL-2.1, 34,8 Mo décompressés, mis à jour le 2026-12-13), qui embarque le compilateur WebAssembly et un système de fichiers virtuel avec les bibliothèques Faust (`stdfaust.lib`, ex. `pm.djembe`) ; rendu hors ligne : `node scripts/faust2sndfile.js test/djembe.dsp test/out/djembe.wav -c 192000 -sr 48000 -bd 24` ; options `-bs` (bloc, 64), `-bd 16|24|32` (16 par défaut), `-c` (longueur en échantillons, défaut SR×5), `-sr` (44 100 par défaut), `-in` (fichier d'entrée) — [GitHub faustwasm](https://github.com/grame-cncm/faustwasm) ; [npm @grame/faustwasm](https://www.npmjs.com/package/@grame/faustwasm) (le paquet expose `faust2sndfile-ts` en exécutable).

**ChucK**
- Formule `chuck` 1.5.5.9, bouteille de 21 Mo, aucune dépendance — [Homebrew chuck](https://formulae.brew.sh/formula/chuck). Licence : double MIT / GPL 2.0 ou ultérieure, au choix (Homebrew n'affiche que GPL-2.0-or-later) — [GitHub ccrma/chuck](https://github.com/ccrma/chuck).
- Mode `--silent` (ou `-s`) : pas d'audio temps réel, écriture directe sur disque, plus rapide que le temps réel — [liste chuck, 2004](https://lists.cs.princeton.edu/pipermail/chuck/2004-October/000083.html) ; `WvOut` a eu des fichiers vides ou silencieux autour de la 1.3.0.0, signalés par un développeur en 2014 — [liste chuck-users, 2014](https://lists.cs.princeton.edu/pipermail/chuck-users/2014-June/007651.html) ; exemple officiel d'enregistrement : [rec.ck](https://chuck.cs.princeton.edu/doc/examples/basic/rec.ck).
- UGen `Shakers` : préréglages 0 Maraca, 1 Cabasa, 2 Sekere, 3 Guiro, **4 Water Drops**, 5 Bamboo Chimes, …, 13 Next Mug, 17 Quarter + Mug, 20 Big Rocks, 21 Little Rocks, 22 Tuned Bamboo Chimes ; paramètres `energy` (0–1), `decay` (0–1), `objects` (0–128), `freq` (Hz), `preset`/`which`, `noteOn`/`noteOff`. Aussi `ModalBar` (Marimba, Vibraphone, Agogo, Wood1, Reso, Wood2, Beats, Two Fixed, Clump) et `BandedWG` (Uniform Bar, Tuned Bar, Glass Harmonica, Tibetan Bowl) — [ChucK, UGens STK](https://chuck.stanford.edu/doc/reference/ugens-stk.html).

**Pure Data**
- Cask `pd` 0.57-0 (archive zip de 14 Mo) — [Homebrew cask pd](https://formulae.brew.sh/cask/pd).
- `-batch` existe depuis Pd 0.42 et fait tourner un processus sans entrée ni sortie audio, pour traiter des fichiers depuis des scripts — [pd-list, 2009](https://lists.puredata.info/pipermail/pd-list/2009-09/072348.html) ; invocation type `pd -batch -open "test.pd" -send "RENDER 50 test.wav"`, avec un bogue connu si `; pd dsp 1` est retardé dans le patch — [bogue Pd #565](https://sourceforge.net/p/pure-data/bugs/565) ; variante `pd -nogui -open … -send …` pilotée depuis Python — [pd-python_NRT](https://github.com/zepadovani/pd-python_NRT) ; enveloppe libpd en Ruby : [pd-offline](https://github.com/mgsx-dev/pd-offline).
- Bulles de Farnell (« Practical 12: Bubbles ») : patchs `bubbles1.pd`, `bubbles2.pd`, abstractions `bubblesound`/`bubblesound2`, `expcurve~` (rampe exponentielle `vline~` + `pow~` appliquée à l'oscillateur), `adenv~`, réverbération `cmverb~`, objets `phasor~`, `cos~`, `osc~`, `hip~`, `lop~` ; fréquences de base 240 à 600 dans les exemples ; **aucune mention de licence ou de droits** sur ces pages — [MIT Press, Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html). Un cours MIT OCW renvoie à une archive `ds_pd_examples.tar.gz` (patchs refaits par Florian Hollerweger à partir du code de Farnell), non ouverte ici — [MIT OCW 21M.380](https://ocw.mit.edu/courses/21m-380-music-and-technology-sound-design-spring-2016/72a11a950f657e0c4b7a314e2be3025d_MIT21M_380S16_LecInstruct.pdf).

**Sonic Pi**
- Cask `sonic-pi` 5.0.0, DMG arm64 de 183 Mo — [Homebrew cask sonic-pi](https://formulae.brew.sh/cask/sonic-pi).
- Pas de prise en charge officielle de la ligne de commande sans interface — [forum in-thread](https://in-thread.sonic-pi.net/t/export-to-wav-with-command-line/4674) ; `sonic-pi-tool` (Rust ou Python) envoie du code au serveur mais sa commande `record` attend la touche Entrée, et certaines versions lancées sans interface n'initialisent pas le serveur OSC — [emlyn/sonic-pi-tool](https://github.com/emlyn/sonic-pi-tool) ; un rendu par lots passe par des messages OSC sur le port 4557 et un `cue :finish` dans chaque fichier, avec un serveur lancé (billets anciens) — [forum in-thread](https://in-thread.sonic-pi.net/t/recording-sonic-pi-output-into-wav-files-programatically/949).

**sox**
- Formule `sox` 14.4.2 (version inchangée), GPL-2.0-or-later et LGPL-2.1-or-later, bouteille < 1 Mo ; dépendances flac, lame, libogg, libpng, libsndfile, libvorbis, mad, opusfile — [Homebrew sox](https://formulae.brew.sh/formula/sox).
- Effet `synth` : `synth [len] {[type] [combine] [[%]freq[k][:|+|/|-[%]freq2[k]]] [off] [ph] [p1] [p2] [p3]}` ; formes sine, square, triangle, sawtooth, trapezium, exp, noise, pinknoise, brownnoise ; glissandos `:` linéaire, `+` quadratique, `/` exponentiel (demi-tons par seconde constants), `-` exponentiel par paliers ; `fade [type] fade-in-length [stop-time [fade-out-length]]` ; exemples `sox -n output.au synth 3 sine 300-3300`, `synth 0.5 sine fmod 700-100` — [page man sox (linux.die.net, version ancienne)](https://linux.die.net/man/1/sox).

**Tone.js et Web Audio sous Node**
- `node-web-audio-api` 2.3.0 (IRCAM, BSD-3-Clause, 46,8 Mo décompressés, mis à jour le 2026-11-23), implémentation Rust de Web Audio avec binaires précompilés pour macOS aarch64 ; polyfill `import 'node-web-audio-api/polyfill.js'` pour les bibliothèques qui attendent des globales de navigateur — [GitHub node-web-audio-api](https://github.com/ircam-ismm/node-web-audio-api) ; [npm](https://www.npmjs.com/package/node-web-audio-api).
- `OfflineAudioContext` est pris en charge : `const offline = new OfflineAudioContext(1, 48000, 48000); … const buffer = await offline.startRendering();` — [examples/offline.js](https://github.com/ircam-ismm/node-web-audio-api/blob/main/examples/offline.js).
- Tone.js : l'exemple fourni utilise un contexte temps réel (FMSynth et AMSynth, puis `process.exit(0)` car l'auteur ne sait pas arrêter Tone proprement) — [examples/tone.js](https://github.com/ircam-ismm/node-web-audio-api/blob/main/examples/tone.js) ; Tone doit être chargé par `import()` dynamique après le polyfill, ou via `node --import` — [README node-web-audio-api 2.1.0](https://cdn.jsdelivr.net/npm/node-web-audio-api@2.1.0/README.md). `tone` 15.1.22, MIT, 5,4 Mo, modifié le 2026-12-13 — [npm tone](https://www.npmjs.com/package/tone) ; `Tone.Offline` rend un tampon à partir des nœuds créés dans le rappel — [doc Tone r11 (ancienne)](https://tonejs.github.io/docs/r11/OfflineContext).
- Autres moteurs JS hors ligne vus dans le registre npm : `@elemaudio/offline-renderer` 4.0.3 (MIT, 1 Mo, 2025-10-22), `web-audio-engine` 0.13.4 (MIT, 2022), encodeurs `wavefile` 11.0.0 (MIT, 2022) et `audiobuffer-to-wav` 1.0.0 (MIT) — [npm @elemaudio/offline-renderer](https://www.npmjs.com/package/@elemaudio/offline-renderer) ; [npm wavefile](https://www.npmjs.com/package/wavefile).

### Inferences
- Exemples minimaux (non exécutés ici, outils non installés) pour fixer les idées :
  - sox, pop montant doux : `sox -n -r 44100 -b 16 -c 1 pop.wav synth 0.12 sine 600/1100 fade q 0.003 0.12 0.10 gain -8` (glissando exponentiel, fondu en quart de sinus).
  - ChucK, goutte PhISEM : `Shakers s => dac; dac => WvOut w => blackhole; "drop.wav" => w.wavFilename; 4 => s.preset; 0.7 => s.energy; 0.4 => s.decay; 1200 => s.freq; 1.0 => s.noteOn; 600::ms => now; w.closeFile();` puis `chuck --silent --srate:44100 drop.ck` (vérifier mono/16 bits, sinon convertir avec ffmpeg).
- Pour un agent qui écrit du texte, Pd est le moins commode : un patch est un graphe sérialisé, et les bulles de Farnell n'ont pas de licence affichée. Le portage SuperCollider est plus lisible mais coûte 250 Mo pour un seul SynthDef qu'on réécrit en 15 lignes de numpy.
- Tone.js sous Node n'apporte rien d'essentiel ici : `OfflineAudioContext` brut de `node-web-audio-api` suffit (oscillateurs, `BiquadFilterNode`, `ConvolverNode`, rampes exponentielles), pour ~47 Mo.
- Faust via npm (faustwasm) est la façon légère d'avoir les bibliothèques de modèles physiques de Faust ; la formule Homebrew, avec LLVM, est à éviter vu la place disque.

### Gaps
- `Tone.Offline` avec le polyfill `node-web-audio-api` : aucun exemple trouvé, non vérifié.
- `sclang` sans affichage sur macOS : non confirmé (seule la variable Qt pour Linux est documentée).
- Disponibilité de l'opcode `STKShakers` dans la build Homebrew de Csound 7.0.0 : non vérifiée ; syntaxe de ligne de commande de Csound 7 supposée identique à Csound 6 (`-o fichier.wav -W`), non vérifiée.
- Licence des patchs compagnons de « Designing Sound » : introuvable.
- Pas de catalogue Csound de bulles « UI » trouvé au-delà de `dripwater`/`STKShakers`. Taille installée (et non compressée) des casks et de LLVM non mesurée.

## 3. Bibliothèques Python au-delà de numpy (pyo, DawDreamer, pedalboard, scipy.signal, synthplayer, tones, pretty_midi + fluidsynth) sur Python 3.14 / macOS arm64

### Takeaway
Toutes s'installent par pip sur Python 3.14 arm64 : roues binaires cp314 pour pyo (10 Mo), DawDreamer (40 Mo), pedalboard (2,5 Mo) et scipy (20 Mo) ; roues « pure Python » pour synthplayer et tones (abandonnées depuis 2020) et pretty_midi. Pour 18 sons courts, scipy (filtres) et éventuellement pedalboard (réverbération, compression) sont les seuls ajouts utiles à numpy ; pyo et DawDreamer apportent un moteur complet ou Faust et l'hébergement de plug-ins, ce qui dépasse le besoin.

### Cited Findings
- `pyo` 1.1.0 (2026-10-10), LGPL-3.0-or-later, roue `cp314-macosx_13_0_arm64` de 10,0 Mo — [PyPI pyo](https://pypi.org/project/pyo/). Rendu hors ligne : `Server(audio='offline')` (bloquant, « as fast as possible ») ou `'offline_nb'` ; `recordOptions(dur=-1, filename=None, fileformat=0, sampletype=0, quality=0.4)` avec `fileformat` 0 = WAV et `sampletype` 0 = entier 16 bits ; `dur` obligatoire et positif en hors ligne ; puis `boot()` et `start()` — [doc pyo, Server](https://belangeo.github.io/pyo/api/classes/server.html).
- `dawdreamer` 0.9.0 (2026-08-12), roue `cp314-macosx_11_0_arm64` de 39,75 Mo — [PyPI dawdreamer](https://pypi.org/project/dawdreamer/). GPLv3 « to make it easier to comply with all of the dependent projects » ; Python 3.11–3.14 sur Apple Silicon ; processeurs Faust (`engine.make_faust_processor`), hébergement VST (instruments et effets), lecture d'échantillons ; rendu `engine.render(4.)` puis `engine.get_audio()` (forme (2, N)) et écriture via `wavfile.write` — [GitHub DawDreamer](https://github.com/DBraun/DawDreamer).
- `pedalboard` 0.9.26 (2026-10-07), GPL-3, roue `cp314-macosx_11_0_arm64` de 2,47 Mo (et une roue cp314t) — [PyPI pedalboard](https://pypi.org/project/pedalboard/). Effets intégrés (réverbération, filtres, compresseur, délai, etc.) et chargement de plug-ins VST3/AU d'après le dépôt (non relu dans cette session) — [GitHub spotify/pedalboard](https://github.com/spotify/pedalboard).
- `scipy` 1.18.1 (2026-08-21), licence BSD, roues `cp314-macosx_14_0_arm64` de 20,5 Mo et `macosx_12_0_arm64` de 28,7 Mo ; requiert Python ≥ 3.12 — [PyPI scipy](https://pypi.org/project/scipy/).
- `synthplayer` 2.5 (2020-11-29), licence « LGPL3 » selon PyPI, roue pure Python de 50 Ko — [PyPI synthplayer](https://pypi.org/project/synthplayer/). `tones` 1.2.0 (2020-11-30), Apache 2.0, 10 Ko — [PyPI tones](https://pypi.org/project/tones/).
- `pretty_midi` 0.2.11.post0 (2026-07-28), MIT, roue de 5,6 Mo — [PyPI pretty_midi](https://pypi.org/project/pretty_midi/) ; `pyfluidsynth` 1.4.0 (2026-05-30), MIT, 20 Ko, qui exige la bibliothèque native — [PyPI pyfluidsynth](https://pypi.org/project/pyfluidsynth/) ; formule `fluid-synth` 2.6.3, LGPL-2.1-or-later, dépend de libsndfile, readline, gettext, portaudio — [Homebrew fluid-synth](https://formulae.brew.sh/formula/fluid-synth).
- `soundfile` 0.14.0, BSD-3, roue arm64 de 1,1 Mo qui embarque libsndfile — [PyPI soundfile](https://pypi.org/project/soundfile/). `numpy` 2.5.5 a des roues cp314 arm64 — [PyPI numpy](https://pypi.org/project/numpy/).
- Essai du 2026-12-15 : numpy + module standard `wave` suffisent pour écrire un WAV 16 bits mono 44,1 kHz (fichier de 250 ms, 22 094 octets) — mesure locale (voir le code en section 4).

### Inferences
- Le module `wave` de la bibliothèque standard écrit déjà du PCM 16 bits : ni soundfile ni scipy ne sont nécessaires pour l'écriture. scipy n'apporte que des filtres propres (`butter`/`sosfilt`, passe-bas doux sur l'attaque) ; on peut s'en passer avec un filtre à un pôle en numpy.
- pedalboard est la façon la plus légère d'ajouter une réverbération de qualité (2,5 Mo) ; sa licence GPL ne touche que l'outil, pas les WAV produits (voir section 6).
- pretty_midi + fluidsynth suppose une SoundFont : les sons produits contiennent alors des échantillons de cette SoundFont, dont la licence devient déterminante. À écarter pour ce besoin.
- synthplayer et tones n'apportent rien qu'une dizaine de lignes de numpy ne fasse, et ne sont plus maintenus.

### Gaps
- Licence exacte de la SoundFont incluse dans pretty_midi (si elle en inclut une) : non vérifiée.
- Fonctions de pedalboard non relues en décembre 2026 ; taille installée de DawDreamer (avec ses bibliothèques Faust) non mesurée.

## 4. Modèles physiques de bulle liquide ou de goutte d'eau (Minnaert, van den Doel, STK, synthèse modale) prêts à appeler depuis un script

### Takeaway
Le modèle de van den Doel tient en trois formules (fréquence de Minnaert, amortissement, montée de fréquence) et se code en une vingtaine de lignes de numpy, testé ici. Les modèles « goutte » prêts à l'emploi sont les PhISEM de Perry Cook dans STK, accessibles sans écrire de C++ via ChucK (`Shakers`, préréglage 4) ou Csound (`dripwater`, `STKShakers`). Les modèles de simulation de fluide (Sounding Liquids, Harmonic Fluids) sont hors de proportion pour des bruitages d'interface.

### Cited Findings
- van den Doel (« Physically Based Models for Liquid Sounds », ACM TAP 2005) : chaque bulle = une sinusoïde amortie `a·sin(2πft)·e^(−dt)` ; fréquence de Minnaert `f ≈ 3/r` (r en mètres) ; amortissement `d = 0.13/r + 0.0072·r^(−3/2)` ; montée de fréquence `f(t) = f0(1 + σt)` avec `σ = ξ·d` — [Bubble Sound Bank (Doug James)](https://dougjam.github.io/demos/bubble-soundbank) ; [article, dépôt Georgia Tech](https://repository.gatech.edu/entities/publication/dcc121b6-5fdb-42db-b758-971522f01c70).
- Bubble Sound Bank : remix JavaScript/Web Audio écrit pour le cours CS 448Z (printemps 2026), « AI-assisted demo », 50 voix de bulles à rayons log-espacés, préréglages Dripping, Light Rain, Stream, Waterfall, Straw, Bubbles ; source Python dans `dougjam/demos/bubble-soundbank/python`, sans licence explicite (« as is » à but éducatif) ; l'applet Java originale (boîte à outils JASS de van den Doel) ne fonctionne plus — [Bubble Sound Bank](https://dougjam.github.io/demos/bubble-soundbank) ; [source Python](https://github.com/dougjam/demos/tree/master/bubble-soundbank/python).
- Travaux dérivés couplés à une simulation de fluide : Moss et al. 2009 — [Sounding Liquids](https://gamma.cs.unc.edu/SoundingLiquids/soundingliquids.pdf) ; Zheng et James — [Harmonic Fluids](https://www.cs.cornell.edu/projects/HarmonicFluids/).
- STK : formule `stk` 5.0.1, licence MIT, bouteille de 4 Mo, sans dépendance — [Homebrew stk](https://formulae.brew.sh/formula/stk). Ses modèles PhISEM incluent « Water Drops » (ChucK : préréglage 4 de `Shakers` ; Csound : instrument 4 de `STKShakers`) — [ChucK UGens STK](https://chuck.stanford.edu/doc/reference/ugens-stk.html) ; [Csound STKShakers](https://csound.com/docs/manual/STKShakers.html). Synthèse modale prête : `ModalBar`, `BandedWG` (ChucK) — [ChucK UGens STK](https://chuck.stanford.edu/doc/reference/ugens-stk.html).
- Le modèle de Farnell (Wikibooks) est une version simplifiée du même principe : sinus, montée exponentielle de la hauteur (×e en 0,1 s), enveloppe percussive courte, passe-haut à 500 Hz — [Wikibooks, Bubbles](https://en.wikibooks.org/wiki/Designing_Sound_in_SuperCollider/Bubbles).
- Essai du 2026-12-15 (Python 3.14.8 + numpy, aucune autre dépendance ; format contrôlé, son non écouté) — mesure locale :

```python
import wave, numpy as np
SR = 44100
def bubble(radius_m=0.003, xi=0.1, dur=0.25, amp=0.5):
    f0 = 3.0 / radius_m                                # Minnaert
    d = 0.13 / radius_m + 0.0072 * radius_m ** -1.5     # amortissement (1/s)
    sigma = xi * d                                      # pente de montée
    t = np.arange(int(dur * SR)) / SR
    phase = 2 * np.pi * f0 * (t + 0.5 * sigma * t * t)  # intégrale de f0(1 + σt)
    y = amp * np.sin(phase) * np.exp(-d * t)
    n = int(0.002 * SR); y[:n] *= np.linspace(0, 1, n)  # 2 ms d'attaque anti-clic
    return y
pcm = (np.clip(bubble(), -1, 1) * 32767).astype('<i2')
with wave.open('bubble.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
```
  Pour r = 3 mm : f0 = 1 000 Hz, d ≈ 87 s⁻¹, soit −60 dB après ~79 ms ; fichier `pcm_s16le` mono 44,1 kHz de 250 ms et 22 094 octets.

### Inferences
- Le rayon pilote d'un seul paramètre la hauteur, la durée et le caractère : r de 1 à 6 mm donne f0 ≈ 3 000 à 500 Hz et une décroissance d'autant plus lente que la bulle est grosse (d diminue avec r) ; ξ règle le « bloop » montant. C'est une base naturelle pour une famille cohérente de 18 sons (une échelle de rayons et de ξ), sans aucun outil à installer et sans question de licence (formules publiées, code écrit soi-même).
- Une bulle de van den Doel pure peut sonner « bip » sur un haut-parleur de téléphone ; ajouter quelques harmoniques faibles, un attaque de 2 à 5 ms et éventuellement une réverbération courte (pedalboard ou convolution numpy) relève du réglage, pas d'un autre outil.
- Les gouttes PhISEM (STK) sont stochastiques : chaque rendu diffère sauf si l'on fixe la graine ; pour des bruitages d'interface rejouables à l'identique, on rend une fois et on garde le fichier.

### Gaps
- Pas trouvé de bibliothèque Python maintenue et sous licence claire qui implémente van den Doel « clé en main » (le code de Doug James n'a pas de licence explicite).
- Comportement exact de la graine aléatoire des `Shakers` dans ChucK et Csound non vérifié.

## 5. Ce qu'utilisent et recommandent en 2024-2026 ceux qui conçoivent des sons d'interface de façon procédurale

### Takeaway
La pratique récente visible en open source est la synthèse Web Audio par « recettes » (oscillateur sinus, glissando bref, décroissance rapide, parfois bruit filtré et réverbération légère), décrite en JSON ou en paramètres, puis jouée en direct ou pré-rendue en fichiers ; plusieurs projets publient l'audio sous CC0. Personne parmi les sources trouvées ne recommande SuperCollider ou Pd pour ce cas précis : on retrouve les outils de la famille sfxr pour le jeu rétro et du code Web Audio maison pour l'interface.

### Cited Findings
- uisfx : 78 indices sémantiques (72 ponctuels, 6 boucles) en 13 catégories, 12 packs dont `soft` (« Rounded, warm, reassuring »), `glass`, `rubber`, `organic`, `zen` ; synthèse de « deterministic recipes » au runtime avec Web Audio, fichiers pré-rendus via `npm run generate` (Node 22.20+, Chrome ou Chromium, ffmpeg) ; code MIT, audio CC0 1.0 — [GitHub romainsimon/uisfx](https://github.com/romainsimon/uisfx).
- spanda : ~4,2 Ko sans dépendance, 11 indices (`tap`, `toggleOn`, `open`, `close`, `send`, `confirm`, `complete`, …), profils `tactile`, `crisp` (« phone-speaker friendly »), `lush` (« soft, rounded ») ; recette personnalisée décrite par `hits` (`pitch`, `gain`, `glide`, `offset`), `decay`, `reverb`, `transient`, `sub` ; licence MIT — [GitHub rittikbasu/spanda](https://github.com/rittikbasu/spanda).
- Cuelume : génère chaque son dans le navigateur au moment de le jouer, MIT — [Codrops](https://tympanus.net/codrops/discover/cuelume/). AudioBits : sons décrits en « recettes » JSON validées et versionnables — [DEV, AudioBits](https://dev.to/joacod/audiobits-turn-interactions-into-sound-2015).
- Tutoriel de novembre 2025 : sept sons d'interface (clic, succès, erreur…) faits d'oscillateurs et d'enveloppes — [ClojureCivitas, Scittle](https://clojurecivitas.github.io/scittle/audio/audio_playground.html) ; base de référence balayage + enveloppe sur sinus — [MDN, Advanced techniques](https://developer.mozilla.org/en-US/docs/Web/API/Web_Audio_API/Advanced_techniques).
- Une page « userinterface wiki » qui donnait une fonction `pop` (sinus + gain + glissando de fréquence) répond désormais HTTP 410 — [lien mort](https://www.mintlify.com/raphaelsalaja/userinterface-wiki/technical/web-audio-api).
- ChipTone, jsfxr, ZzFX et bfxr restent les outils de génération cités dans l'univers des game jams (ZzFX liste les jeux qui l'utilisent) — [GitHub ZzFX](https://github.com/KilledByAPixel/ZzFX) ; [itch.io, made with ChipTone](https://itch.io/games/made-with-chiptone).

### Inferences
- Le schéma « recette paramétrique → rendu déterministe → fichiers » des projets récents (uisfx surtout) est exactement celui d'une chaîne numpy : les recettes sont du code versionné, le rendu est reproductible, et la sortie n'emprunte aucun échantillon tiers.
- uisfx pré-rend via un Chromium piloté, ce qui coûte des centaines de Mo : sous Node, `node-web-audio-api` ferait la même chose sans navigateur.
- Les banques CC0 de uisfx peuvent servir de référence de niveau et de durée sans écoute (mesurer leurs durées, crêtes, centroïdes spectraux), mais pas d'objet à copier s'il s'agit de sons propres.

### Gaps
- Aucune conférence GDC ou billet de praticien 2024-2026 trouvé qui décrive une chaîne complète de sons d'interface générés hors ligne en ligne de commande ; les recettes chiffrées (fréquences, durées) des projets cités ne sont pas documentées dans leurs README.

## 6. Statut juridique des sons produits, comparaison et classement pour ce cas précis

### Takeaway
Avec des outils de synthèse qui ne copient aucun échantillon tiers dans leur sortie, les WAV produits n'héritent pas de la licence de l'outil (GPL comprise) : ils peuvent aller dans une app commerciale et des publicités payantes sans attribution. Le risque juridique ne vient que des contenus enregistrés embarqués (SoundFonts, banques, réponses impulsionnelles) et du code copié tel quel sous CC BY-SA. Pour 18 sons « bulle / pop / goutte » rendus sans écoute sur un Mac Apple Silicon à disque serré, le classement est : 1) Python + numpy déjà présents (modèle de van den Doel ou de Farnell écrit soi-même), 2) sox pour finir les fichiers, 3) ChucK pour les gouttes PhISEM, puis le reste.

### Cited Findings
- FAQ GPL : « The output of a program is not, in general, covered by the copyright on the code of the program » ; exception quand le programme recopie dans sa sortie une partie de lui-même (texte, art) ; et « copyright law does not give you any say in the use of the output people make » — [GNU GPL FAQ](https://www.gnu.org/licenses/gpl-faq.html#WhatCaseIsOutputGPL).
- La LGPL dit de même : « output from such a program is covered only if its contents constitute a work based on the Library » — [COPYING.txt de Faust](https://github.com/grame-cncm/faust/blob/master-dev/COPYING.txt).
- Déclarations explicites sur les sons : ChipTone, CC0 et usage commercial — [itch.io ChipTone](https://sfbgames.itch.io/chiptone) ; uisfx, audio CC0 1.0 — [GitHub uisfx](https://github.com/romainsimon/uisfx). Le code de bulle Wikibooks est sous CC BY-SA 4.0 — [Wikibooks, Bubbles](https://en.wikibooks.org/wiki/Designing_Sound_in_SuperCollider/Bubbles) ; les patchs Farnell n'affichent aucune licence — [MIT Press, Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html).
- Licences des outils (sources dans les sections 1 à 4) : jsfxr Unlicense ; ZzFX MIT ; bfxr2 MIT ; Tone.js MIT ; node-web-audio-api BSD-3 ; faustwasm LGPL-2.1 ; Faust GPL-2.0+ selon Homebrew / LGPL-2.1+ selon le dépôt (contradiction) ; ChucK MIT ou GPL-2.0+ ; STK MIT ; Csound LGPL-2.1+ ; sox GPL-2.0+ et LGPL-2.1+ ; pyo LGPL-3.0+ ; DawDreamer GPL-3 ; pedalboard GPL-3 ; scipy BSD ; numpy BSD-3 et autres permissives.

### Tableau comparatif

| Outil | Installation macOS arm64 (taille) | Rendu WAV sans périphérique | Bulle / pop / goutte disponibles | Licence outil → statut des sons | Limites pour ce besoin |
|---|---|---|---|---|---|
| Python 3.14 + numpy + `wave` | déjà présent (0 Mo) | oui, testé (16 bits mono 44,1 kHz) | à écrire : van den Doel / Farnell en ~20 lignes (testé) | BSD → sons libres | tout est à coder (filtres, réverbération) |
| + scipy / pedalboard | pip, roues cp314 : 20 Mo / 2,5 Mo | oui (traitements sur tableaux) | filtres (scipy), réverbération et compression (pedalboard) | BSD / GPL-3 → sons libres | pedalboard non relu en 2026-12 |
| sox | `brew install sox`, bouteille < 1 Mo (+ libs audio) | oui (`sox -n … synth`) | sinus avec glissando exponentiel, fondus ; pas de modèle de bulle | GPL/LGPL → sons libres | une seule enveloppe (fade) par commande ; idéal en finition |
| ChucK | `brew install chuck`, 21 Mo, sans dépendance | oui (`--silent` + `WvOut`) | `Shakers` préréglage 4 « Water Drops », `ModalBar`, `BandedWG` | MIT ou GPL-2 → sons libres | `WvOut` a eu des régressions ; stochastique |
| Csound 7 | `brew install csound`, 7 Mo + jack, python@3.15, portaudio… | oui (`-o f.wav -W`) | `dripwater`, `STKShakers` (Water Drops) | LGPL → sons libres | dépendances lourdes ; STKShakers dans la build Homebrew non vérifié |
| Faust (faustwasm) | `npm i @grame/faustwasm`, 35 Mo | oui (`faust2sndfile`, 16 bits par défaut) | bibliothèques Faust (modèles physiques `pm.*`) ; pas de bulle identifiée | LGPL-2.1 → sons libres | langage à apprendre ; formule Homebrew = LLVM 457 Mo à éviter |
| jsfxr | `npm i jsfxr`, 50 Ko | oui, testé (forcer `sample_size = 16`) | `blipSelect`, `pickupCoin`, `click`, `tone` : carré/scie par défaut | Unlicense → sons libres | son rétro, enveloppes linéaires, passe-bas sommaire |
| ZzFX | `npm i zzfx`, 30 Ko | oui, testé (cale `AudioContext` + en-tête WAV maison) | sinus + `slide`, `filter` ; aucun préréglage doux | MIT → sons libres | enveloppes linéaires ; `randomness` 0,05 par défaut |
| node-web-audio-api (+ Tone.js) | npm, 47 Mo (+ 5,4 Mo) | oui (`OfflineAudioContext`) | à écrire (oscillateurs, biquads, convolution) | BSD-3 / MIT → sons libres | `Tone.Offline` sous Node non vérifié |
| pyo | pip, roue cp314 10 Mo | oui (`Server(audio='offline')`) | générateurs et effets riches, pas de bulle | LGPL-3 → sons libres | API vaste pour 18 sons |
| DawDreamer | pip, roue cp314 40 Mo | oui (`render` + `get_audio`) | Faust depuis Python, hôte VST | GPL-3 → sons libres (sauf contenu de plug-ins tiers) | surdimensionné |
| SuperCollider | cask, DMG 250 Mo | oui (`scsynth -N`, `recordNRT`) | SynthDef `\bubblebub` (Wikibooks, CC BY-SA) | GPL-3 → sons libres | lourd ; `sclang` sans affichage non confirmé sur macOS |
| Pure Data | cask, zip 14 Mo | oui (`-batch`, `writesf~`) | bulles de Farnell (Practical 12) | licence de Pd non relue ; patchs Farnell sans licence | patchs peu commodes à écrire en texte |
| Sonic Pi | cask, DMG 183 Mo | non officiellement (serveur + OSC + `cue`) | aucun | — | pas de rendu sans interface |
| ChipTone | application graphique | non | générateurs 8/16 bits | sons CC0 explicites | non scriptable |
| pretty_midi + fluidsynth | pip + `brew install fluid-synth` + SoundFont | oui | aucun ; dépend de la SoundFont | sons soumis à la licence de la SoundFont | hors sujet pour des bulles |

### Inferences
- Classement pour ce cas (18 sons doux de 40 à 700 ms, scripts seuls, aucune écoute, disque serré) :
  1. **Python + numpy + `wave`** (déjà installés) avec le modèle de van den Doel ou de Farnell écrit soi-même : zéro installation, rendu déterministe, contrôle total des enveloppes exponentielles et des niveaux, aucune question de licence. Ajouter scipy (20 Mo) seulement pour des filtres propres et pedalboard (2,5 Mo) seulement pour une réverbération.
  2. **sox** (< 1 Mo) en finition et en contrôle : fondus, normalisation, conversion en 16 bits mono, statistiques (`stat`, `stats`) ; ffmpeg déjà présent couvre une partie de ce rôle (format, `astats`, `ebur128`).
  3. **ChucK** (21 Mo, sans dépendance, MIT possible) pour les gouttes PhISEM et les barres modales prêtes à l'emploi, si le modèle numpy ne suffit pas.
  4. **faustwasm** (35 Mo npm) si l'on veut les modèles physiques de Faust sans LLVM ; **Csound** pour `dripwater` si ses dépendances sont acceptables.
  5. **jsfxr / ZzFX** pour des essais rapides et des variantes à bas coût ; le caractère rétro et les enveloppes linéaires les écartent de la version finale de sons « doux ».
  6. **node-web-audio-api** (avec ou sans Tone.js), **pyo**, **DawDreamer** : capables, mais n'apportent rien que la solution 1 ne fasse pour ce volume, au prix de 10 à 50 Mo.
  7. **SuperCollider, Pure Data, Sonic Pi, ChipTone, pretty_midi** : à éviter ici (poids, patchs non textuels ou sans licence, absence de rendu sans interface, dépendance à des échantillons).
- Sans écoute, la qualité doit être contrôlée par des mesures : format et durée (ffprobe), crête et absence d'écrêtage, sonie relative (ffmpeg `ebur128` ou calcul RMS/LUFS en numpy), énergie sous ~300 Hz (inaudible sur haut-parleur de téléphone) et centroïde spectral pour la « douceur » ; un spectrogramme PNG (numpy + Pillow, déjà présents) permet un contrôle visuel.
- Si du code tiers est copié tel quel (SynthDef CC BY-SA de Wikibooks, code sans licence de Doug James), c'est le script qui pourrait être concerné, pas le WAV ; réécrire à partir des formules publiées évite la question.

### Gaps
- Aucune source juridique spécifique (jurisprudence, avis d'avocat) sur les sorties de synthétiseurs logiciels n'a été consultée au-delà de la FAQ GNU et du texte de la LGPL ; l'analyse « sortie libre » est une inférence solide mais non un avis juridique.
- Tailles installées (et non téléchargées) des casks, de LLVM, de DawDreamer et de node-web-audio-api non mesurées ; la taille de `node-web-audio-api` (46,8 Mo) est celle du paquet principal, sans vérifier s'il contient les binaires de toutes les plateformes.
