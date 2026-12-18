# Sons « bulle », « pop » et « goutte » pour une interface : physique, recettes chiffrées, produits et bibliothèques libres (état au 15 décembre 2026)

Note de lecture pour le rédacteur du rapport. Le lecteur final synthétise 18 sons d'interface pour une app mobile calme et ne peut pas les écouter : la note privilégie donc les chiffres et les fichiers de référence mesurés. Les règles générales (niveaux, guidelines Material, Apple et Microsoft, netteté, rugosité, haut-parleurs de téléphone) sont déjà dans `../Bruitages satisfaisants pour une app mobile/` et ne sont pas refaites ici. Seuls quelques renvois y sont faits.

**Étiquettes de preuve**
- [ARTICLE] : article scientifique ou rapport technique.
- [PRATICIEN] : tutoriel, patch ou preset publié par un designer nommé. Ce sont les habitudes d'une personne, pas une règle.
- [FORUM] : message de forum, anecdotique.
- [PRODUIT] : propos de designers de produits connus, rapportés par la presse ou un podcast.
- [LICENCE] : texte de licence lu à la source.
- [EXTRAIT] : vu seulement dans un résumé de moteur de recherche, page non lue. Non vérifié.
- [MESURE] : ma propre mesure d'un fichier audio, méthode ci-dessous.
- [INFÉRENCE] : mon raisonnement ou mon calcul à partir des sources. Les valeurs de départ proposées sont à vérifier, pas des valeurs sourcées.

**Méthode des mesures [MESURE].** Chaque fichier est décodé par ffmpeg en mono 48 kHz flottant.
- Enveloppe : RMS sur 0,5 ms.
- Attaque : temps entre −20 dB et −1 dB sous la crête (10–90 % en amplitude).
- Décroissance : droite ajustée sur l'enveloppe en dB entre −3 et −30 dB après la crête. On en tire la constante de temps d'amplitude τ et T60 = 6,91·τ.
- Hauteur : FFT à fenêtre de Hann de 512 échantillons (10,7 ms), pas de 1 ms, zéro-padding 32 768, interpolation parabolique du pic, trames au-dessus de −30 dB seulement.
- Parts d'énergie spectrale : calculées sur la zone au-dessus de −40 dB.
- Niveaux d'harmoniques : mesurés sur les 60 premières ms. Comme la hauteur glisse, la « fondamentale » est le pic moyen sur ces 60 ms.

Limites des mesures :
- Les ~5 premières ms de la courbe de hauteur sont lissées par la fenêtre.
- Pour un fichier à plusieurs événements, τ ne veut rien dire.
- Les sons Freesound ont été mesurés sur les aperçus MP3 publics (« hq », ~128 kbit/s), pas sur les originaux. Le téléchargement des originaux demande un compte.
- Les sons Apple viennent du runtime du simulateur iOS 27.2 (`/System/Library/Audio/UISounds/`) et de `/System/Library/Sounds/` de macOS sur ce Mac. Ce sont des fichiers propriétaires, à utiliser comme références de mesure seulement.
- Kenney : port WAV du pack sur GitHub (Calinou). OpenGameArt : fichiers originaux.

Notation : « dt » = demi-ton ; +12 dt = une octave ; rapport de fréquences = 2^(dt/12).

---

## 1. Physique : résonance de Minnaert, amortissement, montée de la hauteur, bruit d'une goutte, et ce que les designers en gardent

### Takeaway
Une bulle d'air dans l'eau sonne comme une sinusoïde amortie. Sa fréquence vaut f0 ≈ 3,28 m/s ÷ rayon (Minnaert) : une bulle de 1 mm de rayon sonne vers 3,3 kHz, une de 5 mm vers 650 Hz. Sa hauteur monte légèrement pendant la décroissance. Le « plic » d'un robinet qui goutte vient d'une minuscule bulle piégée (≈0,7 mm de diamètre) et sonne vers 8–9 kHz. Les « bulles » d'interface mesurées gardent la sinusoïde amortie et la montée pendant la décroissance, avec un Q de 20 à 75. Elles descendent en revanche de 2 à 4 octaves (500–2 000 Hz, soit des bulles « géantes » de 2–6 mm de rayon) et montent environ deux fois plus vite que le modèle physique jugé « réaliste ».

### Cited Findings
- [ARTICLE] Fréquence de Minnaert : f = (1/(2πa))·√(3γP₀/ρ), où a est le rayon de la bulle, γ le rapport des chaleurs spécifiques du gaz, P₀ la pression statique et ρ la densité du liquide — [Phillips, Agarwal & Jordan 2018, Scientific Reports (PMC)](https://pmc.ncbi.nlm.nih.gov/articles/PMC6014985). Pour l'air dans l'eau à 1 atm, f0·r0 ≈ 3 m/s. Les rayons de 0,15 mm à 15 cm couvrent la bande audible — [Moss et al., Sounding Liquids, UNC TR09-012](https://techreports.cs.unc.edu/papers/09-012.pdf) (déjà cité dans la note précédente `recettes_de_synthese.md`).
- [ARTICLE] Réponse impulsionnelle d'une bulle : A₀·sin(2πf(t)t)·e^(−β₀t), avec β₀ = π·f0·δ_tot et δ_tot = δ_th + δ_rad. δ_rad = √(3γP₀/(ρc²)). L'amortissement visqueux devient négligeable au-dessus de 0,1 mm de rayon. Montée de hauteur f(t) = f0(1 + ξβ₀t), avec ξ ≈ 0,1, valeur retenue par l'étude d'écoute de van den Doel (2005) comme « optimale pour une montée réaliste » — [UNC TR09-012](https://techreports.cs.unc.edu/papers/09-012.pdf); [Sounding Liquids, ACM TOG](https://gamma.cs.unc.edu/SoundingLiquids/soundingliquids.pdf).
- [ARTICLE] Les termes d'amortissement adimensionnels (thermique, visqueux, rayonnement) s'additionnent, et « their sum d_tot is the reciprocal of the quality factor of the bubble ». Ces expressions ne valent qu'en émission monochromatique en champ libre — [ISVR Southampton, passive acoustic bubble spectroscopy](https://resource.isvr.soton.ac.uk/FDAG/UAUA/RESEARCH/Passive%20acoustic%20bubble%20spectroscopy/Raindrops%20inversion/Page%207%20of%20raindrops.htm). Les valeurs numériques n'y figurent qu'en image et n'ont pas pu être lues. La source primaire est Devin 1959, J. Acoust. Soc. Am. 31, 1654.
- [ARTICLE] Pourquoi la hauteur monte : les facteurs de Strasberg, pour une bulle non sphérique ou proche d'une surface plane, *augmentent* la fréquence prédite. L'article ne les chiffre pas — [Phillips et al. 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC6014985). Une bulle qui remonte vers la surface, ou qui vient de se détacher de la cavité d'impact, voit donc sa hauteur monter.
- [ARTICLE] Goutte de robinet, d'après Phillips et al. 2018 :
  - Goutte de 4,0 mm lâchée de 86 mm, impact à 1,29 m/s.
  - Bulle initiale de 0,923 × 0,675 mm, bulle stabilisée de 0,71 mm de diamètre.
  - Fréquence dominante dans l'air comme dans l'eau : **8,66 kHz** (essais 1–3 : 7,90 / 8,66 / 8,41 kHz, contre 7,57 / 7,90 / 7,71 kHz prédits par Minnaert).
  - Le son commence quand la bulle se détache de la cavité. C'est la bulle qui fait vibrer la surface comme un piston, pas l'éclaboussure ni le jet.
  - Dans l'air, le son est ~39–40 dB sous le niveau sous l'eau.
  - Pas d'entraînement régulier de bulle pour des gouttes de moins de 1 mm ou de plus de 5 mm.
  - Aucune durée de décroissance ni montée de hauteur chiffrée.
  
  — [Phillips et al. 2018 (PMC)](https://pmc.ncbi.nlm.nih.gov/articles/PMC6014985). Vulgarisation : [Université de Cambridge](https://www.cam.ac.uk/research/news/what-causes-the-sound-of-a-dripping-tap-and-how-do-you-stop-it). Ajouter du liquide vaisselle (qui change la tension de surface) peut supprimer le son — [EXTRAIT, synthèse de recherche citant ces pages].
- [EXTRAIT] Selon les travaux de laboratoire de Pumphrey et Crum, l'essentiel du son d'une goutte ne vient pas de l'impact initial mais des bulles entraînées au fond de la cavité. L'« entraînement régulier » n'a lieu que dans une plage étroite de vitesses d'impact pour une taille de goutte donnée — [Longuet-Higgins, JFM 1990](https://data-ww3.ifremer.fr/BIB/Longuet-HigginsJFM1990.pdf); [Oguz & Prosperetti, JFM 1990](https://www.cambridge.org/core/journals/journal-of-fluid-mechanics/article/bubble-entrainment-by-the-impact-of-drops-on-liquid-surfaces/AE7AD18FA59BDEFDF4305FAB5F09FBDD). Ces textes n'ont pas été lus en entier.
- [PRATICIEN] Le patch « bulles » de Farnell (*Designing Sound*, MIT Press) :
  - Oscillateur sinus.
  - Fréquence de base × `expcurve~ 100` : une montée exponentielle de ×1 à ×e (≈ +17 dt) en 100 ms.
  - Enveloppe `adenv~ 10 80` (attaque 10 ms, décroissance 80 ms), déclenchée 3 ms après.
  - Gain ×0,1, passe-haut `hip~ 40`.
  - Bases : 600 Hz pour la bulle seule ; 240/250/260/270 Hz tirées au hasard dans la « bubble factory ».
  - Variante `bubblesound2` : courbe de 200 ms et délai aléatoire de 0–49 ms.
  - « Drip factory » : passe par une réverbération `cmverb~`.
  - La page ne donne aucune explication physique.
  
  — [MIT Press, Designing Sound, Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html)
- [MESURE] Les bulles d'interface de référence décroissent avec une constante τ de 5 à 28 ms, soit un T60 de 36 à 194 ms. Leur hauteur monte de +6 à +9 dt pendant que le niveau tombe de 25–30 dB. Détail par fichier en section 4. Facteur de qualité Q = π·f·τ :
  - iOS `acknowledgment_received` : Q ≈ 31 (f ≈ 1 086 Hz, τ = 9,0 ms).
  - iOS `acknowledgment_sent` : Q ≈ 31 (f ≈ 680 Hz, τ = 14,5 ms).
  - Qvantor « UI Bubble Pop » : Q ≈ 67 (1 828 Hz, 11,6 ms).
  - arttim « Bubble_Pop » : Q ≈ 77 (872 Hz, 28 ms).
  - farfadet46 « pop » : Q ≈ 19 (1 110 Hz, 5,3 ms).
  - Kenney `drop_002` : Q ≈ 43 (800 Hz, 17 ms).
  - Kenney `drop_004` : Q ≈ 65 (899 Hz, 23 ms).
  
  Sources des fichiers : [Freesound 878245](https://freesound.org/people/Qvantor/sounds/878245/), [Freesound 733264](https://freesound.org/people/arttim/sounds/733264/), [OpenGameArt bubbles 'pop'](https://opengameart.org/content/bubbles-pop), [Kenney Interface Sounds (port GitHub)](https://github.com/Calinou/kenney-interface-sounds). Apple : fichiers système, sans URL publique.

### Inferences
- [INFÉRENCE, calcul] Constante de Minnaert avec γ = 1,4, P₀ = 101 325 Pa, ρ = 1 000 kg/m³ : (1/2π)·√(3·1,4·101 325/1 000) = **3,28 m/s**. f = 3,28/a (a en m) :

  | rayon a | 0,35 mm | 0,5 mm | 1 mm | 2 mm | 2,5 mm | 3 mm | 4 mm | 5 mm | 6,5 mm | 10 mm | 13 mm |
  |---|---|---|---|---|---|---|---|---|---|---|---|
  | f0 | 9,4 kHz | 6,6 kHz | 3,3 kHz | 1,64 kHz | 1,31 kHz | 1,09 kHz | 820 Hz | 660 Hz | 505 Hz | 330 Hz | 250 Hz |

  Les bulles d'interface mesurées (500–1 300 Hz au départ) correspondent donc à des bulles de 2,5 à 6,5 mm de rayon, de grosses bulles « rondes ». Le « plic » réel d'un robinet est à ~8–9 kHz : les designers le transposent de 2,5 à 4 octaves vers le bas.
- [INFÉRENCE, calcul] Amortissement par rayonnement seul : δ_rad = √(3·1,4·101 325/(1 000·1 481²)) ≈ **0,0139**, soit Q ≤ 72. C'est une borne : l'amortissement thermique s'y ajoute, la vraie décroissance est donc plus rapide. τ_max = 1/(π·f·δ_rad) donne environ :
  - 46 ms à 500 Hz ;
  - 23 ms à 1 kHz ;
  - 11 ms à 2 kHz.
  
  La paire iOS mesurée a Q ≈ 31, soit δ ≈ 0,032 ≈ 2,3 × δ_rad. C'est physiquement plausible.
- [INFÉRENCE] À δ constant, τ ∝ 1/f : **une bulle une octave plus basse dure deux fois plus longtemps**. La paire iOS respecte exactement cette loi : rapport des fréquences 1,60, rapport des τ 1,61. Règle de code directe : `tau = Q / (pi * f0)` avec Q constant dans toute la famille (≈30 pour du « mouillé doux », 60–75 pour du plus « tonal »).
- [INFÉRENCE, calcul] Amplitude de la montée. Avec le modèle linéaire f(t) = f0(1 + ξ·t/τ), ξ équivalent calculé à partir des points de début et de fin des fichiers mesurés :

  | fichier | ξ équivalent |
  |---|---|
  | iOS `acknowledgment_received` | 0,18 |
  | iOS `acknowledgment_sent` | 0,19 |
  | farfadet46 | 0,18 |
  | Qvantor « UI Bubble Pop » | 0,22 |
  | Kenney `drop_002` | 0,08 (proche de la physique) |
  | arttim | 0,5 |
  | Kenney `drop_004` | 0,6 |

  Les bulles « douces » de qualité se regroupent donc à **ξ ≈ 0,2, environ deux fois la valeur « réaliste » de van den Doel**. La montée totale est de +8 à +9 dt atteinte vers 3τ, quand le son est déjà 25–30 dB plus bas. À comparer à l'ancienne recette de l'app (+12 dt en 8 ms à pleine amplitude) : environ ξ ≈ 4 sur cette durée, 20 fois plus.
- [INFÉRENCE] Ce que les designers gardent de la physique : la sinusoïde pure amortie, la montée *pendant* la décroissance, un Q de quelques dizaines et, souvent, l'absence de bruit d'impact. Ce qu'ils changent : le registre (2–4 octaves plus bas), l'amplitude de la montée (environ ×2) et parfois la forme (courbe décélérante plutôt que linéaire, voir section 2). Pour une « goutte », l'impact physique est négligeable : un petit clic d'attaque, s'il y en a un, relève du choix de design, pas de la physique.

### Gaps
- Les valeurs de Devin 1959 et de Leighton (*The Acoustic Bubble*) pour δ_th en fonction du rayon n'ont pas pu être lues (pages payantes ou en image). La formule souvent attribuée à van den Doel, d = 0,13/r + 0,0072·r^(−3/2) (r en m), reste **non vérifiée**. Si elle est juste, elle donne pour r = 3 mm d ≈ 87 s⁻¹, soit τ ≈ 11,5 ms et Q ≈ 39 : du même ordre que les mesures iOS.
- Le texte du chapitre « Bubbles » de Farnell (ses explications physiques) n'est pas en ligne. Seules les valeurs du patch sont connues.
- Aucune source lue ne chiffre la montée de hauteur d'une bulle de goutte (Phillips ne la mesure pas) ni la part d'énergie du clic d'impact dans l'air.
- La page de van den Doel 2005 sur le dépôt de Georgia Tech renvoie une erreur 403.

---

## 2. Recettes de praticiens pour un « pop » ou une « bulle » de synthèse : réglages chiffrés, accords et désaccords

### Takeaway
Les recettes publiées s'accordent sur une sinusoïde (ou quasi-sinusoïde), une courbe de hauteur montante pour la bulle, une décroissance exponentielle et peu ou pas de réverbération. Elles divergent fortement sur l'ampleur et la vitesse du glissement : de +8–12 dt en 30–50 ms (presets d'interface récents, sons iOS) à +17–21 dt en ~100 ms (Farnell, forum KVR, bulle « style iPhone » sur Freesound). Elles divergent aussi sur l'attaque (1 ms contre 10 ms) et sur la couche de bruit (aucune, ou un échantillon de « punch » à −9 dB). La recette la plus complète et vérifiable est un pack CC0 de novembre 2026 dont les presets de synthé sont publics en JSON.

### Cited Findings
- [PRATICIEN] **Presets publics Chisper / Qvantor** (pack « Synthesized UI Sounds: Clicks, Hovers and Pop-ups », 20 sons : 8 clics, 5 survols, 7 pop-ups/panneaux/notifications, « short, clean and loudness matched »). Données JSON lues à `https://chisper.qvantor.org/api/presets/<id>` et `/api/packs/ui-sounds-clicks-hovers-popups`. Les sons rendus sont en CC0 sur Freesound — [pack Chisper](https://chisper.qvantor.org/?preset=27128f78-8d84-4802-8784-7a4f27503641&pack=ui-sounds-clicks-hovers-popups); [Freesound 878245](https://freesound.org/people/Qvantor/sounds/878245/).
  - **Bubble Pop** :
    - Note MIDI 84 (C6 = 1 046,5 Hz). Oscillateur « Basic Shapes », position 1 (mesuré : sinus quasi pur, H2 −57 dB, H3 −70 dB).
    - Enveloppe d'amplitude : A 1 ms, D 45 ms (courbe 3), S 0, R 20 ms.
    - Enveloppe de hauteur : attaque 40 ms (courbe 3), sustain 1, profondeur +0,25 vers la hauteur de l'oscillateur.
    - Couche de bruit « Kick Attacks/Punch » au gain 0,35. Passe-bas 7 kHz.
    - Réverbération : mix 7 %, taille 0,15, décroissance 0,3, coupe-bas 350 Hz, pré-délai 3 ms.
    - Description Freesound : « Short bubble pop rising an octave, for pop-ups, likes, chat bubbles and playful buttons ».
  - **Pop-up Open** :
    - Note 81 (A5 = 880 Hz). Oscillateur 1 : 2 voix désaccordées de 10 cents, gain 0,55. Oscillateur 2 : une octave au-dessus, gain 0,12.
    - Enveloppe de hauteur : profondeur −0,25, attaque 0, décroissance 50 ms (la hauteur part d'en dessous et remonte jusqu'à la note).
    - Amplitude : A 3 ms, D 200 ms.
    - Délai 90 ms (mix 6 %, réinjection 0,2). Réverbération : mix 8 %, taille 0,3, décroissance 0,6.
    - Description : « Rising bloop that opens something: pop-ups, menus, dialogs and drawers. Its pair is Pop-up Close ».
  - **Pop-up Close** : mêmes oscillateurs. Enveloppe de hauteur : attaque 90 ms de 0 vers −0,25 (la hauteur descend). Amplitude : A 2 ms, D 130 ms. Réverbération : mix 10 %.
  - **Click Soft Tap** : note 81 (880 Hz), sinus. Hauteur : +0,15 qui retombe en 12 ms (petite chute rapide). Amplitude : A 1 ms, D 50 ms. Bruit « Kick Attacks/Soft » au gain 0,45. Passe-bas 6 kHz.
  - **Hover Soft Tone** : note 88 (1 319 Hz), 2 voix à 8 cents + octave à 0,12. Hauteur −0,04 sur 25 ms. Amplitude : A 4 ms, D 70 ms.
  - **Toggle Switch On / Off** : deux notes à 43 ms d'écart, 79→86 (montée d'une quinte) pour On, 86→79 pour Off.
  - **Toast Notification** : trois notes à 38 ms d'écart, 84-88-91 (accord parfait majeur arpégé).
  - **Modal Open Chime** : 88 puis 95 (quinte) à 77 ms d'écart.
  - Tous les presets ont une release de 20–30 ms et un mix de réverbération de 4 à 18 %.
- [MESURE] Vérification sur le rendu Freesound du Bubble Pop :
  - Hauteur 1 270 → 2 076 Hz (+8,6 dt) en 34 ms, au-dessus de −30 dB.
  - Attaque 10–90 % : 1,5 ms. τ = 11,6 ms, T60 = 80 ms.
  - 86 % de l'énergie entre 500 Hz et 2 kHz, 14 % au-dessus de 2 kHz, centroïde 1,8 kHz.
  
  « Pop-up Open » rendu : 527 → 880 Hz en 48 ms, puis palier ; partiel d'octave à −15,6 dB ; τ = 34 ms, T60 = 237 ms — [Freesound 878253](https://freesound.org/people/Qvantor/sounds/878253/).
- [PRATICIEN] Farnell, *Designing Sound* : sinus, base 600 Hz ou 240–270 Hz, montée exponentielle ×e (≈ +17 dt) en 100 ms, puis 200 ms dans la variante ; attaque 10 ms, décroissance 80 ms ; passe-haut 40 Hz ; délai aléatoire 0–49 ms ; réverbération pour les gouttes — [MIT Press, Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html).
- [FORUM] KVR : un sinus modulé vers le haut d'environ 20 dt en ~100 ms, deux sinus à l'octave, LFO aléatoires sur la hauteur et la coupure du filtre pour que chaque goutte ait une hauteur différente — [KVR, Synthesizing water drops or bubbles](https://www.kvraudio.com/forum/viewtopic.php?p=7285687) (résumé de recherche, détaillé dans la note précédente).
- [PRATICIEN] Goutte « trap » dans Massive : sinus pur, enveloppe routée vers la hauteur de l'oscillateur avec attaque à zéro, la hauteur *descend* au rythme du decay. Pas de valeurs chiffrées — [Dubspot](https://blog.dubspot.com/trap-water-music-how-to-synthesize-a-droplet-sound-w-native-instruments-massive) [EXTRAIT : la page récupérée était une autre].
- [EXTRAIT] Goutte d'eau dans Zebra : la réverbération serait « essentielle » pour rendre la goutte crédible ; délai et filtrage optionnels — [ADSR Sounds, Zebra water drop](https://www.adsrsounds.com/zebra-tutorials/water-drop-sound-effect/).
- [EXTRAIT] Un wiki d'interface en Web Audio décrit un « Pop » comme un sinus qui *descend* de 400 à 150 Hz en 50 ms avec décroissance exponentielle — [userinterface-wiki](https://www.mintlify.com/raphaelsalaja/userinterface-wiki/technical/web-audio-api). La page renvoie désormais HTTP 410 et n'a pas été relue.
- [PRATICIEN] Fin sans clic en Web Audio : `setTargetAtTime(0, t, 0.015)` (constante de 15 ms), ou `exponentialRampToValueAtTime(0.0001, t + 0.03)` après un `setValueAtTime`. Le clic vient d'une coupure hors passage par zéro — [alemangui, Web Audio: the ugly click](https://alemangui.github.io/ramp-to-value).
- [PRATICIEN] « Message Bubble Low », CC0 : « Basic "bubble" sound for a text message, similar to the iphone message bubble sound. Created with a simple waveform synth & pitch bend/filter effect » — [Freesound 753228](https://freesound.org/people/clif_creates/sounds/753228/). [MESURE] 158 → 571 Hz (+21 dt) en ~100 ms ; attaque lente (60 ms, gonflement) ; T60 = 132 ms ; 93 % de l'énergie sous 500 Hz ; harmoniques à −21/−26 dB (forme d'onde non sinusoïdale).

### Inferences
- **Accord** :
  - sinus (harmoniques ≤ −45 dB) ;
  - hauteur montante pour « bulle » et « ouvrir », descendante pour « fermer » ;
  - décroissance exponentielle ;
  - fin par une rampe de 15–30 ms ;
  - réverbération courte et discrète (mix 0–10 %, petite pièce, coupe-bas ≥ 350 Hz) ou absente.
- **Désaccords** :
  - (a) Ampleur et durée du glissement : +8–12 dt en 30–50 ms (iOS, Qvantor) contre +17–21 dt en ~100 ms (Farnell, KVR, clif_creates). La seconde école sonne « cartoon / bloop ».
  - (b) Attaque : 1–2,5 ms (iOS, Qvantor) contre 10 ms (Farnell). Les bulles iOS les plus douces mesurées ont une attaque de 1,5–2,5 ms : la douceur vient du sinus pur, du registre et du niveau, pas d'une attaque lente.
  - (c) Couche de bruit : aucune (iOS, Kenney) ou un échantillon de « punch » au gain 0,35, filtré à 7 kHz (Qvantor).
  - (d) Direction de la « goutte » : montante (bulle) ou descendante (goutte « trap », pop de wiki).
- **Formes de courbe de hauteur mesurées (points bruts pour ajuster une courbe)** :
  - iOS `acknowledgment_received`, ms : Hz = 0 : 783, 2 : 829, 4 : 877, 6 : 923, 8 : 962, 10 : 999, 12 : 1 032, 14 : 1 063, 16 : 1 093, 18 : 1 121, 20 : 1 146, 22 : 1 170, 24 : 1 195, 26 : 1 217, 28 : 1 231, 30 : 1 249. Niveaux correspondants : −1, −2, −4, −5, −7, −7, −10, −10, −12, −14, −15, −20, −23, −25, −26, −29 dB. La pente décroît de ~23 Hz/ms à ~8 Hz/ms : courbe décélérante.
  - iOS `acknowledgment_sent` : 0 : 504, 6 : 519, 12 : 587, 18 : 645, 24 : 692, 30 : 732, 36 : 766, 42 : 798, 48 : 822 (niveau −27 dB à 45 ms).
  - Qvantor Bubble Pop : 0 : 1 270, 4 : 1 456, 8 : 1 614, 12 : 1 745, 16 : 1 842, 20 : 1 927, 24 : 1 980, 28 : 2 035, 34 : 2 076. Également décélérante.
  - Kenney `drop_004` : 0 : 607, 12 : 796, 24 : 987, 36 : 1 186, 48 : 1 377, 60 : 1 554. Linéaire en Hz (~16 Hz/ms), comme le modèle de van den Doel.
- **Fiche A — bulle montante douce (« remplir », « créer », « ouvrir un pop-up »)**, valeurs de départ dérivées des références, à vérifier :
  - sinus, f0 = 500–1 100 Hz ;
  - f(t) = f0·2^((8,5/12)·(1 − e^(−t/12 ms))) : ≈ +8,5 dt atteints aux deux tiers vers 12 ms, quasi complets vers 40 ms ;
  - amplitude : attaque cosinus surélevé de 2 ms, puis e^(−t/τ) avec τ = 30/(π·f0) (Q = 30 → 9,5 ms à 1 kHz, 19 ms à 500 Hz) ;
  - fin : rampe vers 0 à −60 dB ;
  - pas de bruit ; H2 ≤ −40 dB ;
  - durée du fichier ≈ 7τ + 10 ms (75–150 ms).
- **Fiche B — pop descendant (« fermer », « effacer », « retour »)** :
  - miroir de A : part de f0·2^(5/12) à f0·2^(12/12) et descend vers f0 en 25–90 ms (Qvantor Close : une octave en 90 ms ; pops vocaux EZduzziteh : −5 dt en ~25 ms) ;
  - décroissance plus courte que l'ouverture (Qvantor : 130 contre 200 ms) ;
  - f0 un peu plus bas que le son « positif » associé.
- **Fiche C — goutte (« sélectionner », « déposer »)**, deux options mesurées :
  - (1) sinus presque fixe (±1 dt) à 1,3–2,2 kHz, attaque 0,5–1 ms, τ 40–76 ms (Freesound LilMati) : clair et « cristallin », plus aigu ;
  - (2) sinus à ~750 Hz qui monte de +3,5 dt en 50 ms, τ 17 ms (Kenney `drop_002`) : plus feutré, mieux adapté à un usage fréquent ;
  - réverbération facultative (mix ≤ 10 %, coupe-bas 350 Hz, décroissance 0,3 s) pour l'effet « mouillé ».
- **Fiche D — tap doux (« appuyer »)**, d'après Qvantor Click Soft Tap :
  - sinus à 880 Hz, partant ~+7 dt plus haut et retombant en 12 ms ;
  - A 1 ms, D 50 ms ;
  - optionnellement un clic filtré à ≤ 6 kHz et ≥ 10 dB sous le corps.
  - iOS `keyboard_press_normal` va dans le même sens : 390 → 331 Hz (−2,9 dt), 90 ms, crête −20 dBFS.

### Gaps
- Sémantique exacte des paramètres Chisper non lue dans le code source ([github.com/qvantor/chisper](https://github.com/qvantor/chisper)). Deux points sont **déduits de la mesure** :
  - la profondeur 0,25 correspondrait à ±12 dt (Bubble Pop monte bien d'une octave, de C6 à ~C7 ; Open part bien d'une octave sous A5) ;
  - la position d'onde 1 serait un sinus.
- Pas de tutoriel vidéo avec réglages écrits trouvé pour Serum ou Vital. Le tutoriel Dubspot n'a pas été lu (la page servie était une autre).
- Aucune source ne justifie la forme décélérante de la courbe iOS. C'est une observation de mesure.

---

## 3. Ce qui sépare un pop léger et agréable d'un pop dur, lourd, « cheap » ou enfantin

### Takeaway
Sur un même corpus, les pops « calmes » (iOS, bulles CC0 bien notées, Kenney `drop_002/003`) ont :
- 0 à 14 % de leur énergie au-dessus de 2 kHz ;
- des harmoniques à −45 dB ou moins ;
- un glissement de +3 à +9 dt pendant la décroissance ;
- un T60 de 60 à 200 ms ;
- une fin qui retombe à −60 dB et plus.

Les sons « durs » des mêmes packs ont 88 à 99 % de leur énergie au-dessus de 2 kHz, des balayages jusqu'à 6–14 kHz et parfois une coupure nette à pleine amplitude. Côté produit, la seule règle chiffrable énoncée par un designer connu est qualitative : « plus c'est simple harmoniquement, plus la tolérance à la répétition est haute ». L'effet « enfantin » vient surtout des glissements très larges (+17 à +40 dt) et des registres aigus. La recherche « kawaii » associe le mignon aux fréquences hautes, sans seuil.

### Cited Findings
- [PRODUIT] Will Littlejohn (responsable du sound design de Facebook/Messenger) : « We've found that the simpler, harmonically, things are, the higher their repetitive tolerance ». Les sons de Messenger sont de « little tiny pops » au timbre et au contenu fréquentiel communs ; « in this case not being noticed is the right move » — [Twenty Thousand Hertz, épisode Facebook and Google Pixel](https://www.20k.org/episodes/facebook-and-google-pixel).
- [PRODUIT] Messenger joue un « pop-ding » aigu sur téléphone et un « pop-om » plus grave sur PC, parce que les téléphones ont une bande plus étroite. Les sons sont écoutés sur téléphone, pas sur enceintes — [CNBC, 6 juin 2021](https://www.cnbc.com/2021/06/06/sound-design-for-software-why-software-makes-noise-and-how-its-made.html).
- [PRODUIT] Conor O'Sullivan (Google Pixel) : le petit haut-parleur a « its own unique resonances that you need to work with and work around ». L'équipe évite les graves lourds, qui « get lost » dans le bruit ambiant. « You never want to play a sound just to play a sound » — [20k.org](https://www.20k.org/episodes/facebook-and-google-pixel).
- [ARTICLE] Une étude phonosémantique associe le « kawaii » aux traits [labial], [haute fréquence] et [sonante], avec des liens suggérés vers la petitesse, la « babyishness » et la rondeur — [Kumagai 2022, Frontiers in Psychology](https://www.frontiersin.org/articles/10.3389/fpsyg.2022.1040415/full). Elle porte sur des consonnes, pas sur des sons synthétiques.
- [MESURE] Corpus « calme » :

  | fichier | énergie > 2 kHz | harmoniques | glissement | T60 | autre |
  |---|---|---|---|---|---|
  | iOS `acknowledgment_received` | 0 % | H2 −52 dB | +8,1 dt | 62 ms | fin à −160 dB |
  | iOS `acknowledgment_sent` | 0 % | H2 −51 dB | +8,5 dt | 100 ms | |
  | macOS `Pop.aiff` | 0 % | | | | 86 % entre 500 Hz et 2 kHz |
  | arttim | 0 % | H2 −45 dB | | | |
  | farfadet46 | 0 % | | | | |
  | Kenney `drop_002` | 0 % | H2 −63 dB | | | fin à −84 dB |
  | Qvantor Bubble Pop | 14 % | | | | centroïde 1,8 kHz |
- [MESURE] Corpus « dur » dans les mêmes sources :
  - Kenney `open_001`–`004` et `close_001`–`004` : balayages 0,7 → 6,7 kHz et jusqu'à 13–14 kHz, 91–99 % de l'énergie au-dessus de 2 kHz. `open_001` s'arrête net à −2 dB sous sa crête.
  - Kenney `maximize_001`–`005` : 87–99 % au-dessus de 2 kHz.
  - Kenney `drop_001` : 94 % au-dessus de 2 kHz.
  - Kenney `toggle_003` : 96 %.
  - Freesound « Bubble Pop » de Mafon2 (bulle de chewing-gum enregistrée) : 88 % au-dessus de 2 kHz, centroïde 3,3 kHz, plus « claquement » que bulle.
  - Kenney normalise ses fichiers à ≈0 dBFS crête (RMS −10 à −21 dBFS sur la partie active), contre −17 dBFS crête et −27 dBFS RMS pour les bulles iOS.
  
  — [Kenney (port GitHub)](https://github.com/Calinou/kenney-interface-sounds); [Freesound 253956](https://freesound.org/people/Mafon2/sounds/253956/)
- [PRATICIEN] Fin de son : le clic de coupure se supprime avec une constante de 15 ms ou une rampe exponentielle de 30 ms vers 10⁻⁴ — [alemangui](https://alemangui.github.io/ramp-to-value). Tous les presets Qvantor ont une release de 20–30 ms — [pack Chisper](https://chisper.qvantor.org/?preset=27128f78-8d84-4802-8784-7a4f27503641&pack=ui-sounds-clicks-hovers-popups).
- [PRODUIT] Microsoft : Matthew Bennett a écarté 800 à 1 000 candidats avant de livrer un son de Windows 10 (« If I could still love it after all that, I knew it would probably age well »). Le son de message de Teams, rendu plus saillant en mars 2020, a ensuite été jugé trop perçant — [CNBC 2021](https://www.cnbc.com/2021/06/06/sound-design-for-software-why-software-makes-noise-and-how-its-made.html).

### Inferences
- Seuils pratiques tirés du corpus mesuré, sans être des normes publiées :
  - ≤ 15 % de l'énergie au-dessus de 2 kHz (idéalement ~0 %) ;
  - harmoniques ≤ −40 dB, ou un seul partiel d'octave autour de −15 dB pour un son « d'ouverture » plus présent ;
  - fondamentale de départ entre 500 et 1 300 Hz ;
  - glissement ≤ +9 dt dans la partie audible (au-dessus de −30 dB) ;
  - T60 de 60 à 250 ms ;
  - dernier échantillon ≤ −60 dB sous la crête.
  
  Au-delà de +12 dt de glissement, ou avec une fondamentale au-dessus de ~1,5 kHz, on entre dans le registre « cartoon / jouet » : Farnell +17 dt, KVR +20 dt, clif_creates +21 dt, Kenney `drop_004` +16 dt, bulles enregistrées à la paille de +26 dt.
- Le côté « lourd » vient d'une énergie sous ~300 Hz (Bottle de macOS à 185 Hz, `Message Bubble Low` à 93 % sous 500 Hz). Elle ne passe pas sur un haut-parleur de téléphone et fait monter le niveau sans gain perçu. Si un son « grave » est voulu (gros objet, suppression), le garder au-dessus de ~400 Hz et jouer plutôt sur la durée (τ ∝ 1/f) et sur un filtre plus fermé.
- Le côté « cheap » vient, dans ce corpus, de trois défauts : (1) des balayages qui montent au-delà de 4 kHz, (2) une coupure à pleine amplitude, (3) une normalisation à 0 dBFS sans travail de niveau.
- Le côté « dur » des anciens sons de l'app tient bien plus à la *vitesse* du glissement (+12 dt en 8 ms à pleine amplitude) qu'à l'attaque de 1,5 ms : les bulles iOS ont la même attaque et sont douces. La note précédente (`recettes_de_synthese.md`) proposait d'allonger l'attaque à 4–10 ms. Les références mesurées montrent que ce n'est pas nécessaire si le glissement est lent et le sinus pur. C'est à auditionner, pas à conclure.

### Gaps
- Aucune étude publiée trouvée qui chiffre des seuils propres aux « pops » (attaque minimale, part au-dessus de 2 kHz, glissement maximal) ; les seuils ci-dessus viennent de mes mesures.
- Aucune étude trouvée sur la perception « enfantine » des glissements de hauteur dans des sons non vocaux. La recherche kawaii porte sur la voix et les consonnes.
- Les mesures de niveau en LUFS et l'effet du haut-parleur relèvent de la note précédente (`niveau_et_telephones.md`).

---

## 4. Produits connus qui utilisent des bulles ou des pops : ce qui est publié et ce qui se mesure

### Takeaway
Aucun produit ne publie de recette chiffrée. Les seuls récits de fabrication sont qualitatifs : Messenger (« little tiny pops », simplicité harmonique, test sur téléphone, plusieurs mois), Slack (clic de langue et pouce sur une brosse à dents) et Pixel (éviter les graves). Les fichiers d'Apple se mesurent. Les deux sons iOS `acknowledgment_*` sont des bulles d'école : 500–1 250 Hz, +8 dt en 30–50 ms, sinus pur, T60 de 62–100 ms, crête à −17 dBFS. Les sons d'envoi et de réception de Messages sont plus graves et plus longs (280–460 Hz, 300–450 ms, attaque gonflée de ~100 ms).

### Cited Findings
- [PRODUIT] Messenger : Will Littlejohn, embauché en 2014 comme responsable du sound design (auparavant Jawbone Jambox et Guitar Hero) ; « We record source all the time » — [CNBC 2021](https://www.cnbc.com/2021/06/06/sound-design-for-software-why-software-makes-noise-and-how-its-made.html). L'équipe n'enregistre pas l'action réelle pour la rejouer ; elle s'inspire des « patterns » des sons réels. Le son de publication est déclenché à la fin de l'envoi, pas au toucher (« attached it to the completion of the post and not the action of touching the post »). Le « pop ding » a pris « months » à une équipe — [20k.org](https://www.20k.org/episodes/facebook-and-google-pixel).
- [EXTRAIT] Messenger joue un double clic à l'envoi : le premier dit « envoyé », le second « délivré » — [Icons8, UI sounds](https://icons8.com/blog/articles/ui-sounds/).
- [PRODUIT] Slack « Knock Brush », par Daniel Simmons : un clic de langue décrit par Stewart Butterfield, combiné au bruit d'un pouce passé dans une brosse à dents, « in a knocking pattern » — [CNBC 2021](https://www.cnbc.com/2021/06/06/sound-design-for-software-why-software-makes-noise-and-how-its-made.html).
- [PRODUIT] Pixel : le son de démarrage est une courte note de piano autour de sol (G). Les sons d'interface plus aigus conviennent au haut-parleur du Pixel — [20k.org](https://www.20k.org/episodes/facebook-and-google-pixel). Le résumé CNBC lu attribue la direction du sound design de Google en 2015 à « Will O'Sullivan » et cite Conor O'Sullivan chez Microsoft en 2009 ; il s'agit probablement d'une erreur du résumé (Conor O'Sullivan est cité côté Google par 20k.org).
- [EXTRAIT] Apple (App Store Story) : les sons courts et répétés doivent être « quick and simple—a bubble pop or a short chime » — [App Store story](https://apps.apple.com/story/id1488005177).
- [MESURE] Apple iOS 27.2, `/System/Library/Audio/UISounds/` (fichiers 48 kHz/24 bits stéréo pour `acknowledgment_*`) :
  - `acknowledgment_received.caf` : 275 ms de fichier, 39 ms actifs ; 783 → 1 249 Hz (+8,1 dt) en 30 ms ; attaque 1,5 ms ; τ 9,0 ms ; T60 62 ms ; H2 −52 dB, H3 −55 dB ; crête −17,3 dBFS, RMS −26,6 dBFS ; 100 % de l'énergie entre 500 Hz et 2 kHz.
  - `acknowledgment_sent.caf` : 286 ms de fichier, 65 ms actifs ; 504 → 822 Hz (+8,5 dt) en 48 ms ; attaque 2,5 ms ; τ 14,5 ms ; T60 100 ms ; crête −17,3 dBFS.
  - L'usage exact de ces deux fichiers dans iOS (réactions de Messages ? autre ?) n'est pas vérifié.
  - `ReceivedMessage.caf` (44,1 kHz/16 bits) : 392 → 282 Hz (−5,5 dt) ; gonflement de ~100 ms (10–90 %), crête à 217 ms ; T60 410 ms ; 100 % sous 500 Hz ; crête −10,1 dBFS.
  - `SentMessage.caf` : 348 → 457 Hz (+4,6 dt) ; gonflement de 98 ms ; T60 304 ms.
  - `keyboard_press_normal.caf` : 390 → 331 Hz, 90 ms actifs, crête −20 dBFS. `keyboard_press_delete.caf` : 440 Hz fixe, 93 ms.
  - `key_press_click.caf` et `PINEnterDigit.caf` : 4 ms, centrés vers 1,8 kHz.
  - `short_double_high.caf` / `short_double_low.caf` : deux impulsions identiques (0–99 ms, puis à partir de 137 ms) à 784 Hz (sol5) et à 392 Hz (sol4), exactement une octave d'écart. Le fichier s'arrête à −13 dB sous la crête, sans fondu.
  - `navigation_push` / `navigation_pop` : ~200–360 Hz, ~850–940 ms, crête −22/−23 dBFS.
- [MESURE] macOS, `/System/Library/Sounds/` :
  - `Pop.aiff` : une petite grappe d'éclats (franchissements de −20 dB à ~3, 18, 69, 92 et 136 ms), 500–725 Hz, attaque 3,5 ms ; 86 % entre 500 Hz et 2 kHz, 0 % au-dessus de 2 kHz ; crête −8,1 dBFS ; 208 ms actifs.
  - `Bottle.aiff` : bouteille soufflée, 494 → 246 → 185 Hz par paliers, 100 % sous 500 Hz.
  - `Tink.aiff` : 698 Hz fixe, 34 ms.
  - `Purr.aiff` : 532 → 795 Hz.
- [FORUM] Le « pop » CC0 de farfadet46 serait « very close to the Ubuntu's Sound volume pop sound » (commentaire d'utilisateur) — [OpenGameArt, bubbles 'pop'](https://opengameart.org/content/bubbles-pop). [MESURE] 706 → 1 176 Hz (+8,8 dt) en 20 ms ; attaque 2,5 ms ; τ 5,3 ms ; T60 36 ms ; 0 % au-dessus de 2 kHz.

### Inferences
- Le registre « bulle d'interface » d'Apple tient dans une petite fenêtre :
  - fondamentale de 500 à 1 250 Hz ;
  - +8 dt en 30–50 ms ;
  - Q ≈ 31 ;
  - T60 de 60–100 ms ;
  - −17 dBFS crête.
  
  Les sons de messages, joués moins souvent et porteurs d'un sens plus fort, sont plus graves, plus longs et ont une attaque gonflée. C'est cohérent avec « bigger = lower and longer ».
- L'écart d'une octave exacte entre les variantes « high » et « low » d'iOS suggère qu'Apple dérive ses paires par transposition d'octave plutôt que par une seconde conception. C'est une inférence sur deux fichiers.
- Pour une app calme, les références directement utiles sont les deux `acknowledgment_*` (bulle courte) et `keyboard_press_normal` (tap grave et feutré). `Pop.aiff` montre qu'un pop « système » peut être une petite grappe d'éclats plutôt qu'une bulle unique.

### Gaps
- Pas de mesure ni de récit chiffré pour le « like » de Facebook, le « pop » de tirer-pour-rafraîchir de Twitter/X, WhatsApp, ou les apps de bien-être (Calm, Headspace). Les interviews trouvées sur Headspace et Calm parlent de musique et d'ambiances, pas de sons d'interface ([Apple Developer, Sound advice](https://developer.apple.com/news/?id=k8jj66ki)).
- L'article Medium de Littlejohn « How to enhance mobile interactions with sound design » renvoie 403 ; non lu.
- Les sons d'Android (AOSP) ne sont pas mesurés ici ; voir la note `niveau_et_telephones.md`.

---

## 5. Dériver une famille cohérente à partir d'une bulle : sens, taille, doublement, version négative, nombre de sons, variations aléatoires

### Takeaway
Les sets publiés dérivent leurs paires par miroir :
- Qvantor : Open monte d'une octave vers A5 en 50 ms ; Close descend d'une octave en 90 ms avec une décroissance plus courte.
- Toggle On monte d'une quinte, Off descend d'une quinte.
- Kenney : `maximize`/`minimize` sont des trajectoires de hauteur et des enveloppes inversées, et `_006` est littéralement le fichier renversé.
- iOS : variantes haute et basse à l'octave exacte.

« Plus gros = plus grave et plus long » découle de la physique (τ = Q/(πf)) et se vérifie sur la paire iOS. Le « doublement » existe tel quel : deux impulsions à ~137 ms d'écart chez iOS, double clic envoyé/délivré chez Messenger, notes à 38–77 ms d'écart chez Qvantor. Pour la variation entre lectures, les seules valeurs publiées sont des exemples de moteurs (±x dt, ±3 dB) et un usage courant de ±5 % de hauteur (≈ ±0,9 dt).

### Cited Findings
- [PRATICIEN] Qvantor : « Pop-up Open … Its pair is Pop-up Close ». Paramètres en section 2 : même timbre, hauteur inversée, Close plus lent dans le glissement (90 ms contre 50) et plus court dans l'amplitude (130 ms contre 200). Toggle On = notes 79 → 86, Off = 86 → 79, à 43 ms d'écart — [Freesound 878253](https://freesound.org/people/Qvantor/sounds/878253/); [pack Chisper](https://chisper.qvantor.org/?preset=27128f78-8d84-4802-8784-7a4f27503641&pack=ui-sounds-clicks-hovers-popups).
- [MESURE] Kenney Interface Sounds :
  - `maximize_006` et `minimize_006` : corrélation 1,000 avec le fichier renversé. 254 ↔ 651 Hz, 364 ms, 97 % de l'énergie sous 500 Hz.
  - `maximize_008` / `minimize_008` : 256 → 455 Hz / 453 → 256 Hz, 207 ms, attaque et décroissance échangées (147 ms).
  - `maximize_009` / `minimize_009` : 1 084 → 1 630 / 1 628 → 1 046 Hz, 204 ms.
  - `question_002` et `question_004` : deux notes en quarte ou quinte descendante (784 → 523 Hz, 494 → 330 Hz).
  - `confirmation_001` : arpège 392-587-784-1 175-1 564 Hz (sol-ré-sol-ré-sol).
  
  — [Kenney (port GitHub)](https://github.com/Calinou/kenney-interface-sounds)
- [MESURE] iOS : `short_double_high` à 784 Hz, `short_double_low` à 392 Hz. `acknowledgment_received`, plus aigu et plus court (f ≈ 1 086 Hz, τ 9 ms), contre `acknowledgment_sent`, plus grave et plus long (680 Hz, 14,5 ms) : Q constant ≈ 31 (fichiers système Apple).
- [EXTRAIT] Messenger : double clic à l'envoi (envoyé puis délivré) — [Icons8](https://icons8.com/blog/articles/ui-sounds/).
- [PRATICIEN] Farnell tire ses voix de bulles dans une grappe étroite (240, 250, 260, 270 Hz, soit ±0,9 dt autour de 255 Hz) avec un délai aléatoire de 0–49 ms — [MIT Press, Practical 12](https://mitp-content-server.mit.edu/books/content/sectbyfn/books_pres_0/8375/designing_sound.zip/practical12.html).
- [EXTRAIT] Godot `AudioStreamRandomizer` : le paramètre de hauteur en demi-tons fixe l'écart aléatoire maximal (0 = aucune variation) ; le paramètre de volume, à 3,0, randomise entre −3 et +3 dB. Un post de forum Unity cite une plage de hauteur de 0,95–1,05 (≈ ±0,9 dt) pour les sons répétés comme les pas — [doc Godot](https://docs.godotengine.org/pt-br/4.x/classes/class_audiostreamrandomizer.html); [Game Developer, The power of pitch shifting](https://gamedeveloper.com/audio/the-power-of-pitch-shifting).
- [PRODUIT] Littlejohn : les sons d'une même marque doivent partager une palette, comme « painting a painting and using the same style throughout » — [20k.org](https://www.20k.org/episodes/facebook-and-google-pixel).
- [PRATICIEN] Taille d'un set d'interface complet et récent : 20 sons (8 clics, 5 survols, 7 pop-ups/panneaux/notifications) — [pack Chisper](https://chisper.qvantor.org/?preset=27128f78-8d84-4802-8784-7a4f27503641&pack=ui-sounds-clicks-hovers-popups).

### Inferences
- **Règles de dérivation codables**, à partir d'une bulle de base (f0, Q, montée de +8,5 dt) :
  - **Sens.** Positif / ouvrir / ajouter / suivant = hauteur qui monte. Négatif / fermer / retirer / précédent = miroir qui descend : partir de +5 à +12 dt au-dessus de l'arrivée, glissement 1,5 à 2 fois plus lent, amplitude plus courte (×0,65, comme Qvantor 130/200).
  - **Taille.** Pour un objet plus gros, f0 × 2^(−n/12) et τ recalculé par τ = Q/(πf0), donc plus long automatiquement. Une octave plus bas, τ double.
  - **Doublement pour « créé ».** Deux bulles, la seconde 40–80 ms après la première (Qvantor 38–77 ms ; iOS 137 ms pour un signal plus lent), une quinte (+7 dt) ou une octave au-dessus, à −3 à −6 dB.
  - **Version négative plus terne** (« supprimer »). Même f0 ou −5 dt, montée réduite à +2–3 dt ou glissement descendant, Q réduit (~20, plus mat, comme farfadet46 Q ≈ 19) et éventuellement un passe-bas à ~2 kHz. Ne pas utiliser de dissonance ni de grave sous 400 Hz.
  - **Pick up / hover / drop pendant un glisser.** Pick up = petite bulle montante (+5 dt). Survol = un « tick » très court et 10–15 dB plus bas (Qvantor Hover Soft Tone : A 4 ms, D 70 ms, glissement de −2 dt). Drop = goutte (fiche C) ou pop descendant court.
- **Variation entre lectures.** ±0,5 à ±1 dt de hauteur (grappe de Farnell ±0,9 dt ; Unity ±5 % ≈ ±0,9 dt) et ±1 à ±2 dB de niveau. Pour les cues porteuses de sens (ouvrir/fermer, suivant/précédent), ne pas dépasser ±0,5 dt, sinon la direction monte/descend se brouille. On peut aussi faire varier légèrement Q (±10 %) ou le délai de départ (0–5 ms). Ce sont des valeurs de départ, pas des normes.
- **Nombre de sons.** 18 cues peuvent reposer sur 4–6 « gestes » (bulle montante, pop descendant, goutte, tap, double bulle, survol), chacun avec 2–3 variantes de taille et de direction. Les packs cohérents publiés tournent autour de 20 sons avec un seul timbre de base.

### Gaps
- Pas de source publiée qui chiffre un « bon » nombre de sons pour une app calme. La hiérarchie Material, couverte par la note précédente, donne une structure, pas un nombre.
- Pas de valeur publiée de randomisation spécifique aux sons d'interface en dehors de visionOS (voir la note précédente) et des exemples de moteurs de jeu.
- La règle iOS « variante à l'octave » ne repose que sur deux paires de fichiers.

---

## 6. Bibliothèques libres avec des bulles, pops et gouttes : licences, attribution, usage commercial et publicitaire, téléchargement

### Takeaway
Les sources sûres pour mesurer **et** embarquer sont celles en CC0 : Kenney Interface Sounds (100 fichiers, 2020), des sons Freesound filtrés CC0 et plusieurs packs OpenGameArt CC0 de pops. CC0 n'impose ni attribution ni restriction, et les publicités sont donc permises.

Deux sets ont une licence maison permissive mais une limite de redistribution :
- le bundle GDC de Sonniss : commercial, sans attribution, pas de revente des sons, entraînement d'IA interdit ;
- Octave (Fred Showell) : commercial, attribution facultative, interdiction de vendre ou « héberger » le set.

La licence et l'emplacement des sons Material de Google n'ont pas pu être vérifiés : la page « sound resources » n'est plus routée sur m2.material.io.

### Cited Findings
- [LICENCE] **Kenney – Interface Sounds** :
  - « License: (Creative Commons Zero, CC0) … This content is free to use in personal, educational and commercial projects. Support us by crediting Kenney or www.kenney.nl (this is not mandatory) ». Version 1.0, créée le 11-02-2020.
  - 100 fichiers : `back` ×4, `bong` ×1, `click` ×5, `close` ×4, `confirmation` ×4, `drop` ×4, `error` ×8, `glass` ×6, `glitch` ×4, `maximize` ×9, `minimize` ×9, `open` ×4, `pluck` ×2, `question` ×4, `scratch` ×5, `scroll` ×5, `select` ×8, `switch` ×7, `tick` ×3, `toggle` ×4.
  - Téléchargement officiel : bouton sur [kenney.nl/assets/interface-sounds](https://kenney.nl/assets/interface-sounds) (OGG). Copie WAV : [github.com/Calinou/kenney-interface-sounds](https://github.com/Calinou/kenney-interface-sounds), dossier `addons/kenney_interface_sounds/`.
  
  — [fichier LICENSE.txt du pack](https://github.com/Calinou/kenney-interface-sounds); [page Kenney](https://kenney.nl/assets/interface-sounds)
- [MESURE] Fichiers Kenney utiles comme références :
  - `drop_002` : 746 → 913 Hz (+3,5 dt) en 48 ms ; τ 17 ms ; T60 118 ms ; sinus pur (H2 −63 dB).
  - `drop_003` : 730 Hz fixe ; τ 17,6 ms.
  - `drop_004` : 607 → 1 554 Hz (+16 dt) en 60 ms, linéaire ; τ 23 ms.
  - `bong_001` : 232 Hz fixe ; τ 17 ms ; T60 119 ms.
  - `pluck_001` / `pluck_002` : 1,32 et 1,25 kHz fixes, ~80–100 ms, ~20 % au-dessus de 2 kHz.
  - `glass_001` : 1,9 kHz, 187 ms.
  - `select_002` : 613 → 469 Hz (−4,6 dt), 43 ms.
  - `back_004` : ~530 Hz, 56 ms.
  - `maximize`/`minimize` `_006`, `_008`, `_009` : paires en miroir (section 5).
  - À éviter comme modèles de douceur : `open`/`close`/`maximize`/`minimize` `001`–`005`, `drop_001`, `toggle_003`, `select_003`/`004`/`008` (balayages et énergie au-dessus de 2–4 kHz).
  - Tous les fichiers sont normalisés à ≈0 dBFS.
  
  — [Kenney (port GitHub)](https://github.com/Calinou/kenney-interface-sounds)
- [LICENCE] **Kenney – UI Audio** : CC0, 50 fichiers, sortie le 7 octobre 2012, étiquettes « button, switch, click ». Clics et commutateurs, pas de bulles — [kenney.nl/assets/ui-audio](https://www.kenney.nl/assets/ui-audio).
- [LICENCE] **Freesound, CC0**. Texte affiché sur chaque page CC0 : « You can copy, modify, distribute and perform the sound, even for commercial purposes, all without the need of asking permission to the author ». Le téléchargement de l'original demande une connexion (« Login to download ») ; les aperçus MP3 sont publics — [exemple Freesound 878245](https://freesound.org/people/Qvantor/sounds/878245/). Sons repérés, tous en CC0 :

  **Bulles et pops**

  | son | auteur | format et durée | téléchargements | mesure |
  |---|---|---|---|---|
  | [UI Bubble Pop](https://freesound.org/people/Qvantor/sounds/878245/) | Qvantor, 7 nov. 2026 | WAV 48 kHz/24 bits stéréo, 0,242 s | 405 | +8,6 dt de 1 270 à 2 076 Hz, T60 80 ms ; preset public (section 2) |
  | [UI Pop-up Open](https://freesound.org/people/Qvantor/sounds/878253/) | Qvantor | WAV 48 kHz, 0,479 s | 392 | 527 → 880 Hz en 48 ms ; « Pop-up Close » existe dans le même pack |
  | [Bubble_Pop](https://freesound.org/people/arttim/sounds/733264/) | arttim | MP3 44,1 kHz, 0,149 s | 1,9 k | 577 → 980 Hz en 39 ms, attaque 2 ms, T60 194 ms, 0 % au-dessus de 2 kHz |
  | [Bubble pop 6](https://freesound.org/people/nomentero/sounds/744144/) | nomentero, faite à la bouche | WAV 48 kHz, 0,127 s | 514 | ~650 → 750 Hz, T60 118 ms |
  | [Bubble Pop](https://freesound.org/people/YehawSnail/sounds/683587/) | YehawSnail | WAV, 0,471 s | 1,9 k | ~1,2 kHz, deux éclats à ~0 et ~95 ms |
  | [Bubble Pop](https://freesound.org/people/TheBuilder15/sounds/411462/) | TheBuilder15 | WAV, 0,618 s | 3,4 k | clic puis ton à ~1,45 kHz, 161 ms actifs |
  | [Pop sound](https://freesound.org/people/deraj/sounds/202230/) | deraj, lèvres et bouchon | WAV, 0,650 s | 62,9 k | ~1,0–1,14 kHz, 188 ms actifs, 100 % entre 500 Hz et 2 kHz |
  | [Message Bubble Low](https://freesound.org/people/clif_creates/sounds/753228/) | clif_creates | AIFF 48 kHz, 0,165 s | 924 | +21 dt de 158 à 571 Hz |
  | [Bubble Pop UI and Game Sounds Multiple Samples](https://freesound.org/people/el_boss/sounds/669921/) | el_boss | WAV, 10,65 s, plusieurs pops espacés d'environ 0,5 s | 934 | |
  | [Bubble Pop](https://freesound.org/people/Mafon2/sounds/253956/) | Mafon2, chewing-gum | WAV, 0,223 s | 2,1 k | 88 % au-dessus de 2 kHz : contre-exemple |

  **Gouttes**

  | son | auteur | format et durée | téléchargements | mesure |
  |---|---|---|---|---|
  | [Water Drop 01](https://freesound.org/people/LilMati/sounds/348022/) | LilMati | WAV, 0,189 s | 3,7 k | ~1,35 kHz fixe, attaque 0,5 ms, τ 76 ms, T60 528 ms |
  | [Water Drop 02](https://freesound.org/people/LilMati/sounds/349873/) | LilMati | WAV, 0,122 s | 2,7 k | ~2,16 kHz, τ 41 ms |
  | [Single Water Drop](https://freesound.org/people/paespedro/sounds/174718/) | paespedro, bouche et mains | WAV, 0,471 s, 77 notes | 11,8 k | chute vers ~380 Hz puis remontée à ~770 Hz en ~150 ms (« bloop ») |
  | [water drop 1.aif](https://freesound.org/people/beskhu/sounds/273870/) | beskhu | AIFF, 0,382 s, 67 notes | 8,2 k | ~1,1 kHz avec beaucoup de grave parasite |
  | [Fine Water Drop](https://freesound.org/people/qubodup/sounds/792927/) | qubodup, thermos de thé | WAV 48 kHz, 0,393 s | 372 | marqué CC0, mais la description renvoie au profil pour « CC BY attribution requirements » |
  | [waterbloop](https://freesound.org/people/kstargio/sounds/611642/) | kstargio | MP3, 0,516 s | 717 | ~700–770 Hz |
- [LICENCE] **OpenGameArt, CC0** :
  - [bubbles 'pop'](https://opengameart.org/content/bubbles-pop), farfadet46, 2014. CC0, « Attribution Instructions: nothing to do, just use it :) ». Fichier `pop.ogg` de 8,6 Ko, 9 082 téléchargements, direct : `https://opengameart.org/sites/default/files/pop.ogg`. [MESURE] +8,8 dt en 20 ms, T60 36 ms.
  - [Pop sounds](https://opengameart.org/content/pop-sounds-0), EZduzziteh, 2024. CC0, étiquettes « pop ui casual cute vocal », `pop1.wav` à `pop9.wav`. [MESURE] `pop1` : 763 → 566 Hz (−5 dt) en ~25 ms, τ 10 ms, 54 ms actifs.
  - [Pop sounds](https://opengameart.org/content/pop-sounds), cogitollc, 2022. CC0, enregistrés sur iPhone SE avec Voice Memos, `pop1.ogg` à `pop10.ogg`, dans la collection « Good CC0 UI Sounds ». [MESURE] `pop1` : 620 → 1 194 Hz en ~30 ms.
  - [3 Pop Sounds](https://opengameart.org/content/3-pop-sounds), wubitog, 2014. CC0, « No Attribution Required », `3pops.zip` de 90,6 Ko, « I use them for bubble/dot popping ».
- [LICENCE] **Sonniss #GameAudioGDC bundle**, licence version 2.0, applicable aux téléchargements à partir du 27 août 2026 :
  - usage personnel et commercial « without attribution to the original creator » ;
  - jeux, films, vidéos, podcasts et apps expressément couverts ;
  - interdit de « distribute, publish, sub-license or otherwise supply the sound effects as sound effects », mais un projet fini contenant les sons peut être vendu ;
  - entraînement d'IA expressément interdit.
  
  La publicité n'est pas mentionnée, mais les vidéos sont couvertes — [sonniss.com/gdc-bundle-license](https://sonniss.com/gdc-bundle-license/). Un bundle GDC 2026 existe [EXTRAIT] — [rekkerd.org](https://rekkerd.org/sonniss-releases-gdc-2026-game-audio-bundle/).
- [LICENCE] **Octave**, « A free library of UI sounds, handmade for iOS » : 48 sons (taps, beeps, slides) en AIF 16 bits/44,1 kHz. Licence : « free to use … in any personal, open-source or commercial work without obligation of payment … or attribution. Do not sell the sound set, host the sound set or rent the sound set (either in existing or modified form). » Auteur nommé dans la licence : Fred Showell. Dépôt créé le 29-01-2013, dernier push le 06-11-2014 — [LICENSE.md](https://raw.githubusercontent.com/scopegate/octave/master/LICENSE.md); [github.com/scopegate/octave](https://github.com/scopegate/octave/); [fork iOSLabs](https://github.com/iOSLabs/octave).
- [EXTRAIT] **snd-lib (snd.dev)** : le README dit que tous les sons publiés sur « SND » sont utilisables gratuitement, en commercial ou non. Conditions complètes non lues — [github.com/snd-lib](https://github.com/snd-lib); [npm snd-lib](https://www.npmjs.com/package/snd-lib).
- [EXTRAIT] **Material Design (Google)** : la page « Download this set of audio files for use in your own product » (alertes et notifications, hero sounds, sons système primaires et secondaires) existait à [material.io/design/sound/sound-resources.html](https://material.io/design/sound/sound-resources.html). Le texte de licence après « Available under » est vide dans les résumés. Sur m2.material.io, la table des routes du site (`site_meta.js`) ne liste plus que 4 pages son (about-sound, applying-sound-to-ui, sound-attributes, sound-choreography), pas « sound-resources ».
- [EXTRAIT] **Meta, « Sound kit for prototypes »** : kit de sons en WAV pour prototypes — [design.facebook.com](https://design.facebook.com/toolsandresources/sound-kit-for-prototypes/); [meta.com/design-at-meta](https://www.meta.com/design-at-meta/tools/sound-kit-for-prototypes/). Licence non lue.
- [EXTRAIT] Packs CC BY 4.0 (attribution obligatoire) repérés sans les mesurer : JC Sounds UI Utility Pack Vol 1 (OpenGameArt), Universal UI/Menu Soundpack (Ellr, itch.io, 52 fichiers), GUI Sound Effects (Tagirijus, itch.io) — [OpenGameArt JC Sounds](https://opengameart.org/content/jc-sounds-ui-utility-pack-vol-1); [itch.io Ellr](https://ellr.itch.io/universal-ui-soundpack); [itch.io Tagirijus](https://tagirijus.itch.io/gui-sound-effects).

### Inferences
- Pour **embarquer** un son tiers dans une app commerciale et l'utiliser dans des publicités sans formalité, CC0 (Kenney, Freesound CC0, OpenGameArt CC0) est la voie la plus simple. Garder malgré tout une liste des sources pour la traçabilité. Pour le son de qubodup, créditer quand même : l'auteur le demande, même si CC0 ne l'impose pas.
- Sonniss et Octave conviennent pour embarquer dans un produit fini. Leurs restrictions portent sur la revente ou la mise à disposition des sons eux-mêmes. Le mot « host » de la licence Octave est ambigu pour des fichiers servis depuis un site ou un CDN : à lire prudemment.
- Les fichiers Apple (iOS, macOS) sont des références de mesure uniquement. Ce sont des actifs propriétaires, à ne pas embarquer.
- Pour un set synthétisé maison, la meilleure valeur de ces bibliothèques est de **servir de cibles numériques** : les tableaux de mesures ci-dessus donnent f, glissement, τ, T60, harmoniques et part au-dessus de 2 kHz à reproduire. Les presets JSON de Qvantor donnent en plus des réglages de synthé complets et vérifiés par la mesure.

### Gaps
- Licence, noms de fichiers et lien de téléchargement des sons Material : **non vérifiés**. La page n'est plus servie et les archives web étaient inaccessibles à l'outil.
- Licence du kit sonore de Meta et conditions complètes de snd.dev : non lues.
- Les notes moyennes Freesound (étoiles) ne sont pas lisibles dans le HTML. Seuls le nombre de votes et les téléchargements le sont.
- Aucun pack « bulle » Sonniss précis identifié : le contenu des bundles n'a pas été parcouru.
- Les durées et mesures Freesound viennent des aperçus MP3, pas des originaux WAV ou AIFF.
