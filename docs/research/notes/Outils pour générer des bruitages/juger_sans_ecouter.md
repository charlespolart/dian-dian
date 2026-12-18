# Juger et imiter de courts bruitages sans les entendre, et recueillir le goût d'un seul auditeur (état au 15 décembre 2026)

Notes de lecture et de mesure pour le rédacteur du rapport. Le périmètre est volontairement étroit : l'outillage de mesure, l'imitation d'un son de référence et le protocole d'écoute pour **un seul** auditeur. Les guidelines des plateformes, les bases de la psychoacoustique (acuité, rugosité) et le niveau sur téléphone figurent déjà dans `docs/research/notes/Bruitages satisfaisants pour une app mobile/` (`psychoacoustique.md`, `niveau_et_telephones.md`, `recettes_de_synthese.md`, `guidelines_et_cas.md`). Ils ne sont pas refaits ici, seulement cités quand c'est utile.

Étiquettes de preuve :
- [DOC] : documentation officielle, norme, page PyPI ou code source.
- [PAPIER] : article lu (en entier ou dans sa partie pertinente).
- [RECHERCHE] : vu uniquement dans un résumé de moteur de recherche ; la page n'a pas été ouverte (403, délai dépassé ou PDF illisible). Non vérifié.
- [MESURÉ] : mesuré par moi le 2026-12-15 sur ce Mac, avec la méthode indiquée.
- [CALCULÉ] : arithmétique de ma part.
- [INFÉRENCE] : raisonnement de ma part à partir des éléments cités.

Banc de mesure [MESURÉ] : macOS 27.2 (Apple Silicon), Python 3.14.8, ffmpeg 9.0.2, Node 24.18. J'ai créé un venv jetable dans le scratchpad (`/private/tmp/claude-501/s/447246582162/scratchpad/venv314`, qui peut être effacé) et j'y ai installé mosqito, pyloudnorm, librosa, essentia, praat-parselmouth, puis matplotlib, cma et pypdf. Les sons d'essai, générés en numpy à 48 kHz :
- `pop_hard` : sinus avec glissando 520→1040 Hz (constante 8/3 ms), attaque linéaire de 1,5 ms, décroissance τ = 35 ms, 2ᵉ harmonique à 0,2 (−14 dB), 120 ms, coupé net à la fin.
- `pop_soft` : glissando 300→420 Hz, attaque de 8 ms, τ = 50 ms, sinus pur, 120 ms.
- `click_noise` : bruit blanc, τ = 10 ms, 50 ms.
- `tone1k_600` : 1 kHz, 600 ms, rampes de 10 ms.
- Deux fichiers de l'app, pour vérifier le comportement des fonctions sur de vrais fichiers : `press.wav` (65 ms) et `tracker_open.wav` (450 ms).

Convention d'étalonnage pour les métriques en pascals : la crête est ramenée à 0,2 Pa, soit environ 77 dB SPL crête. Ce choix est arbitraire, donc les sones ne valent qu'en relatif entre sons mesurés de la même façon.

Pages inaccessibles : l'article DRS 2022 (403), la notice de l'université de Galway sur McDermott 2010 (403), le PDF d'Özcan & van Egmond sur ijdesign.org (403) et le PDF de Wickelmaier & Umbach 2009 (délai dépassé). Les affirmations qui en viennent sont [RECHERCHE].

---

## 1. Mesures : quels descripteurs calculables prédisent « doux, léger, agréable » plutôt que « dur, lourd, terne, fort », et lesquels sont fiables entre 40 et 700 ms

### Takeaway
Cinq familles de nombres portent l'essentiel. **L'intensité perçue** : pic de sonie Zwicker variable dans le temps (N_max, en sones), ou niveau pondéré K/A maximal sur 50 à 100 ms. **La place de l'énergie dans le spectre** : acuité DIN pondérée par la sonie, centroïde spectral pondéré par l'énergie, part d'énergie au-dessus de 2 kHz. **L'attaque** : temps de montée 10–90 % et énergie large bande des 5 premières ms. **La décroissance et la durée** : τ, temps à −40 dB, centroïde temporel. **La hauteur et son glissando** : f0 de début et de fin, ampleur en demi-tons, durée du glissando.

Sur des sons aussi courts, plusieurs mesures standard sont fausses ou instables :
- la sonie intégrée BS.1770 (LUFS) ;
- la rugosité de Daniel & Weber et celle d'ECMA 418-2 ;
- la tonalité ECMA 418-1 ;
- le *maximum* de l'acuité variable dans le temps et le *maximum* du roll-off ;
- les suiveurs de f0 à fenêtre de 20 ms (pYIN, Praat), qui ne voient pas un glissando de 8 ms ;
- la « durée effective » à 40 %.

Je n'ai trouvé **aucun seuil validé** du type « agréable sous X acum » pour des sons d'interface. Les directions sont solides, les chiffres ne le sont pas.

### Cited Findings

**Sonie (loudness)**
- [DOC] La sonie momentanée EBU utilise une fenêtre rectangulaire glissante de 0,4 s. L'intégrée travaille par blocs de 400 ms, et un bloc incomplet en fin de mesure est jeté. Des fenêtres plus courtes sont permises à condition de le signaler. Cela figure déjà dans la note précédente — [EBU Tech 3341](https://tech.ebu.ch/docs/tech/tech3341.pdf), résumé dans `niveau_et_telephones.md` Q7.
- [MESURÉ] Sur `pop_hard` (120 ms), les outils donnent des « LUFS » incompatibles entre eux :

  | Outil | Résultat |
  |---|---|
  | `pyloudnorm.Meter(fs).integrated_loudness(x)` | `ValueError: Audio must have length greater than the block size` |
  | pyloudnorm, après 0,5 s de silence ajouté | −22,75 LUFS |
  | `pyloudnorm.Meter(fs, block_size=0.100)`, après 0,2 s de silence ajouté | −20,3 LUFS |
  | `essentia.standard.LoudnessEBUR128` (entrée stéréo dupliquée) | −19,7 LUFS (momentanée max = intégrée) |
  | ffmpeg `ebur128` sans remplissage | I = −70,0 LUFS (valeur plancher, mesure vide) |
  | ffmpeg `apad=pad_dur=1,ebur128` | I = −22,7 LUFS |

  Sur un même son, l'écart va donc jusqu'à 3 dB selon l'outil et le remplissage. — outils : [pyloudnorm](https://pypi.org/project/pyloudnorm/), [Essentia](https://pypi.org/project/essentia/), ffmpeg 9.0.2.
- [DOC] La sonie variable dans le temps de MoSQITo s'appelle `loudness_zwtv(signal, fs, field_type='free')`. Elle renvoie `N` (sones, taille Ntime), `N_specific` (sones/Bark), `bark_axis` et `time_axis`. Le signal est en pascals ; « The sampling frequency of the signal must be >= 48 kHz », sinon il est rééchantillonné. — [MoSQITo, loudness_zwtv](https://mosqito.readthedocs.io/en/latest/source/reference/mosqito.sq_metrics.loudness.loudness_zwtv.loudness_zwtv.html)
- [MESURÉ] Le pas temporel de `loudness_zwtv` vaut 2 ms, ce qui suffit pour des sons de 40 ms. N_max à crête égale (0,2 Pa) :

  | Son | N_max (sones) |
  |---|---|
  | `tone1k_600` | 13,1 |
  | `tracker_open` | 10,6 |
  | `pop_hard` | 9,8 |
  | `click_noise` | 8,3 |
  | `pop_soft` | 6,8 |
  | `press` | 6,7 |

  À crête égale, le pop « dur » est donc 1,4× plus fort que le pop « doux ». Un normalisateur de crête ne les égalise pas.
- [DOC] ISO 532-3:2023 (méthode Moore-Glasberg-Schlittenlacher) couvre les sons stationnaires et variables. Une 2ᵉ édition est au stade *committee draft* — [ISO 532-3:2023](https://www.iso.org/standard/69856.html), [ISO CD (2e éd.)](https://www.iso.org/standard/90816.html). [RECHERCHE] Le code source fourni avec la norme est « entirely informative ». Le calcul d'une valeur globale pour un signal de plus de 5 s sort du champ de la norme. La sonie de sons allant jusqu'à 2–3 s serait bien prédite par le maximum de la sonie — [iTeh, ISO 532-3:2023](https://standards.iteh.ai/catalog/standards/iso/9071eb5a-01ef-4f5c-8690-3c4d8c837568/iso-532-3-2023).
- [RECHERCHE] Le modèle de Glasberg & Moore (2002) calcule une sonie « court terme » et une « long terme » par deux moyennages temporels. Le goulot de calcul est le motif d'excitation cochléaire. Une implémentation accélérée a été publiée en MATLAB — [BYU, JASA 2019](https://physics.byu.edu/docs/publication/3423). MATLAB `acousticLoudness` implémente ISO 532-1 et 532-2 — [MathWorks](https://uk.mathworks.com/help/audio/ref/acousticloudness.html). Je n'ai trouvé **aucun portage Python** d'ISO 532-3.

**Acuité (sharpness, DIN 45692)**
- [DOC] MoSQITo expose ces fonctions (signatures lues dans le paquet installé) :
  - `sharpness_din_st(signal, fs, weighting='din', field_type='free')`
  - `sharpness_din_tv(signal, fs, weighting='din', field_type='free', skip=0)`
  - `sharpness_din_from_loudness(N, N_specific, weighting='din')`
  - `sharpness_din_perseg(...)` et `sharpness_din_freq(spectrum, freqs, ...)`

  — [MoSQITo sq_metrics](https://mosqito.readthedocs.io/en/latest/source/reference/mosqito.sq_metrics.html)
- [MESURÉ] Le *maximum* de l'acuité variable dans le temps n'a pas de sens sur un son court. Aux bords du son, la sonie tend vers zéro et le rapport s'emballe : max de 16,7 acum pour `pop_hard`, 31,5 pour `click_noise`, 7,1 pour le sinus de 1 kHz. Il varie aussi avec le niveau (16,7 contre 9,2 acum pour une crête 10× plus faible).
- [MESURÉ] L'acuité **pondérée par la sonie** est stable avec le niveau. On la calcule ainsi : S_N = Σ N(t)·S(t) / Σ N(t), sur les instants où N > 10 % de N_max.

  | Son | S_N (acum), crête 0,2 Pa | S_N (acum), crête 0,02 Pa |
  |---|---|---|
  | `tone1k_600` | 1,05 | 1,02 |
  | `pop_hard` | 1,20 | 1,18 |
  | `pop_soft` | 0,61 | 0,57 |
  | `press.wav` | 0,87 | 0,86 |
  | `tracker_open.wav` | 0,82 | 0,73 |
  | `click_noise` | 2,97 | 3,34 |

  `sharpness_din_st` donne des valeurs proches : 1,05 / 0,55 / 2,77 / 0,78 / 0,76. Le sinus de 1 kHz qui tombe à ≈ 1 acum est cohérent avec la définition de l'unité, rappelée dans `psychoacoustique.md`. Ces mesures remplacent l'estimation « 0,11 × Bark » que proposait cette note.
- [PAPIER, via note précédente] La « gêne psychoacoustique » de Zwicker ne fait intervenir l'acuité qu'au-delà de 1,75 acum — `psychoacoustique.md` §1 (formule PA). Sur les sons ci-dessus, seul le bruit blanc dépasse ce coude.
- [RECHERCHE] Le chapitre de McDermott sur la préférence auditive retient l'acuité et la rugosité comme les deux propriétés acoustiques qui pèsent le plus après la sonie. Les sons plus aigus en énergie y sont « generally found to be less pleasant » — [McDermott 2011](https://mcdermottlab.mit.edu/papers/McDermott_2011_Auditory_Preference_chapter.pdf).

**Rugosité et tonalité : inutilisables tels quels sous ~500 ms**
- [DOC] Signatures MoSQITo : `roughness_dw(signal, fs, overlap=0.5)`, `roughness_ecma(signal, fs)`, `tnr_ecma_st(signal, fs, prominence=True)`, `pr_ecma_st(signal, fs, prominence=True)`, `loudness_ecma(signal, fs, sb=2048, sh=1024)` — paquet [mosqito 1.2.1](https://pypi.org/project/mosqito/).
- [MESURÉ] Sur des sons sans aucune modulation d'amplitude, `roughness_dw` renvoie environ **1 asper** dans la fenêtre qui contient l'attaque : 1,03 pour `pop_hard` et `press.wav`, 1,74 pour le clic de bruit. Il renvoie 0,56 asper dans la fenêtre qui contient la fin du sinus de 1 kHz, alors qu'il donne 0,001 à 0,006 sur sa partie stable. C'est un artefact de transitoire : la valeur mesure le bord de la fenêtre, pas une rugosité. `roughness_ecma` donne 0 à 0,07 partout.
- [MESURÉ] `tnr_ecma_st` ne détecte aucune composante tonale dans les pops (TNR = 0, liste vide), alors qu'ils sont presque sinusoïdaux. `pr_ecma_st` en trouve une dans `pop_hard` (18,3 dB) mais aucune dans `pop_soft`. Le sinus de 600 ms est bien détecté (TNR 12,2 dB, PR 51,7 dB). Ces métriques supposent un signal stationnaire.

**Descripteurs spectraux et temporels (« timbre »)**
- [PAPIER/RECHERCHE] La Timbre Toolbox (Peeters et al., JASA 2011) calcule des descripteurs spectraux, temporels, spectro-temporels et d'intensité. Une analyse de corrélation suivie d'un regroupement hiérarchique dégage **environ dix classes de descripteurs relativement indépendants**. Une table secondaire définit la durée effective comme le temps passé au-dessus de 40 % de l'enveloppe, seuil à vérifier dans l'original — [Peeters et al. 2011](https://www.mcgill.ca/mpcl/files/mpcl/peeters_2011_jasa.pdf).
- [RECHERCHE] Une évaluation de 2017 relève des bogues dans la version 1.2 de la Timbre Toolbox. Le temps d'attaque y est estimé par la méthode « weakest effort », et la détection robuste des instants de début et de fin d'attaque conditionne tous les descripteurs d'attaque, LAT compris — [Kazazis et al., ISMA 2017](https://www.mcgill.ca/mpcl/files/mpcl/kazazis_2017_isma.pdf).
- [RECHERCHE] La revue de McAdams note que le flux spectral « s'effondre » comme dimension dès que le centroïde et le temps d'attaque varient eux aussi. Attaque et centroïde y sont décrits comme les propriétés de timbre les plus saillantes — [McAdams 2017](https://mcgill.ca/mpcl/files/mpcl/mcadams_2017_routledgecompmuscog.pdf). Une réanalyse de 17 jeux de données de timbre ne réplique qu'en partie les corrélats d'origine : il y a des corrélats génériques et d'autres propres à chaque expérience — [Thoret et al., Nature Human Behaviour](https://link.springer.com/article/10.1038/s41562-020-00987-5).
- [PAPIER] Sur 599 sons d'interface étiquetés par paires d'adjectifs (BiSAID), avec 66 descripteurs Essentia, ce sont le **flux spectral** et la **complexité spectrale** qui séparent le mieux brillant/sombre et correct/incorrect. Les sons « dark » montrent une complexité spectrale plus élevée que les « bright » — [Cao, Pinto & Bernardes, SMC 2024](https://smcnetwork.org/smc2024/papers/SMC2024_paper_id184.pdf). Ce sont des étiquettes de banques de sons, pas des jugements d'auditeurs.
- [MESURÉ] Résultats d'Essentia sur les sons d'essai (enveloppe `Envelope(attackTime=1, releaseTime=10)`) :

  | Descripteur | pop_hard | pop_soft | press.wav | tracker_open.wav |
  |---|---|---|---|---|
  | `LogAttackTime` (log10 s) | −2,58 | −2,21 | −2,32 | −1,56 |
  | `TCToTotal` | 0,28 | 0,36 | 0,34 | 0,25 |
  | `EffectiveDuration` (seuil 40 %) | 15,9 ms | 27,3 ms | 9,6 ms | 53 ms |

  Pour le pop de 120 ms à τ = 35 ms, une durée effective de 16 ms est très loin de la durée entendue : ce descripteur dépend trop du seuil pour une décroissance exponentielle.
- [MESURÉ] Le roll-off 85 % *maximal* (librosa, n_fft 1024) vaut 4,7 kHz pour `pop_soft`, qui est pourtant un sinus pur à 420 Hz, et 14 kHz pour `tracker_open`. Les trames de bord, presque silencieuses, dominent ce maximum. Il ne faut l'utiliser que pondéré par l'énergie. Centroïde pondéré par l'énergie (librosa) : `pop_hard` 1173 Hz, `pop_soft` 431 Hz, `press` 688 Hz, `tracker_open` 639 Hz, `click_noise` 12,0 kHz.

**Hauteur et glissando**
- [MESURÉ] Ni `librosa.pyin(fmin=80, fmax=2000, frame_length=1024, hop_length=128)` ni Praat via parselmouth (`to_pitch(time_step=0.005, pitch_floor=100, pitch_ceiling=2000)`) ne voient le glissando de 8 ms de `pop_hard`. pYIN commence à 953 Hz, Praat à 1032 Hz, alors que le son part de 520 Hz. Le **signal analytique** (transformée de Hilbert par FFT, en numpy pur), appliqué après un passe-bas à 1,5 × f0, retrouve la montée : 703 → 902 → 991 → 1022 Hz entre 1 et 8 ms. Il reste bruité pendant les 2 premières ms.
- [MESURÉ] `parselmouth...to_intensity(minimum_pitch=100)` échoue sur un son de 50 ms (« Sound: shorter than window length »). La fenêtre d'intensité de Praat dépend de `minimum_pitch`.

**« Léger » contre « lourd »**
- [PAPIER] Dans la littérature sur les bruits de pas, « heavier bodies produce lower spectral mode sounds than lighter bodies ». Décaler en temps réel le spectre des pas d'une personne modifie le poids qu'elle se perçoit et sa démarche — [Tajadura-Jiménez et al., CHI 2015](https://discovery.ucl.ac.uk/id/eprint/1464800/2/Tajadura-Jimenez_As%20Light%20as%20your%20Footsteps_CHI-2015.pdf).
- [RECHERCHE] Dans les études de sémantique du timbre (grec et anglais), la « masse » (épaisseur, plénitude) est liée à la f0 et à l'inharmonicité, la « luminance » au centroïde spectral et à sa variation. La « masse » ne montre pas de forte corrélation perceptive dans l'étude de suivi — [Zacharakis, Pastiadis & Reiss 2014](https://joshreiss.github.io/documents/2014/Zacharakis%20Pastiadis%20Reiss%20-%20Music%20Perception.pdf), [2015](https://joshreiss.github.io/documents/2015/Zacharakis%20Pastiadis%20Reiss%20-%20Music%20Perception%202015.pdf).

### Inferences
- [INFÉRENCE] La **fiche** à calculer pour chaque candidat (tout est réalisable ; la méthode suit en Q2) :
  1. N_max en sones (`loudness_zwtv`, étalonnage fixe) et LK100 (méthode de `niveau_et_telephones.md` Q7), pour le niveau ;
  2. S_N en acum, l'acuité pondérée par la sonie (jamais le maximum) ;
  3. le centroïde pondéré par l'énergie et le rapport d'énergie au-dessus de 2 kHz, en dB. Les deux sont à calculer aussi après un filtre « haut-parleur de téléphone » (passe-haut d'ordre 2 à environ 800 Hz, comme dans la note précédente) ;
  4. l'attaque 10–90 % en ms, sur l'enveloppe de Hilbert lissée à 1 ms, et l'énergie au-dessus de 4 kHz dans les 5 premières ms (le « clic ») ;
  5. τ de décroissance par ajustement log-linéaire, le temps à −40 dB et le centroïde temporel en ms ;
  6. f0 de début et de fin, ampleur du glissando en demi-tons (12·log2(f_fin/f_début)) et durée du glissando, par signal analytique ;
  7. les partiels (fréquences, amortissements, niveaux relatifs H2…H5) par *matrix pencil*. Deux partiels proches de moins de 20–70 Hz signalent un battement, donc une rugosité. Des rapports non entiers signalent un son métallique ou en cloche ;
  8. la crête en dBFS et le facteur de crête.
- [INFÉRENCE] Lecture des directions, sans seuil validé :
  - « fort » : N_max ou LK100 élevé ;
  - « dur, strident » : attaque < 2 ms avec énergie large bande au début, S_N au-dessus d'environ 1,2–1,5 acum, ou énergie notable entre 2 et 5 kHz ;
  - « terne, étouffé » : centroïde très bas (en dessous d'environ 300–400 Hz), pas d'harmoniques, attaque lente ;
  - « lourd » : f0 basse, énergie sous 200 Hz, décroissance longue ;
  - « léger » : f0 plus haute, durée courte, peu d'énergie basse ;
  - « doux, rond » : attaque de quelques ms, S_N bas, harmoniques 2 à 5 faibles mais présents, pas de partiels inharmoniques.

  Le compromis central est que « doux » et « terne » sont deux extrémités du même axe d'acuité et de centroïde. Le bon point se situe entre les deux et seul l'auditeur peut le fixer.
- [INFÉRENCE] Le *pré-filtre haut-parleur* change le classement : un son « doux » parce que grave perd sur haut-parleur de téléphone la part de sa sonie qui venait du grave. Il faut calculer la fiche deux fois, à plat et filtrée.
- [INFÉRENCE] Ne pas utiliser sur ces sons : LUFS intégrée ou momentanée sans règle écrite, `roughness_dw` et `roughness_ecma`, `tnr_ecma_st` et `pr_ecma_st`, le maximum de `sharpness_din_tv`, le maximum du roll-off, pYIN et Praat pour un glissando de moins de 20 ms, `EffectiveDuration` à 40 %. Le flux spectral est lui aussi douteux sur des sons très courts : la seule attaque le domine.

### Gaps
- Je n'ai trouvé aucune étude publiée qui donne des plages de valeurs (acum, sones, ms d'attaque) pour des sons d'interface jugés agréables ou désagréables. Les études existantes portent sur des bruits de produits (véhicules, électroménager), plus longs et stationnaires.
- Pas de portage Python d'ISO 532-3 ni de la sonie court terme de Glasberg & Moore. La seule sonie variable dans le temps disponible en Python est celle de Zwicker (ISO 532-1), via MoSQITo.
- Je n'ai pas lu le texte complet de Peeters 2011. La liste des dix classes de descripteurs et le seuil de 40 % viennent de sources secondaires.
- Je n'ai pas vérifié si le choix `field_type='free'` ou `'diffuse'` change le classement des sons courts.

---

## 2. Outils sur macOS arm64 avec Python 3.14 : ce qui s'installe, les noms exacts des fonctions, et ce que numpy seul suffit à faire

### Takeaway
Au 15 décembre 2026, **tout s'installe sur Python 3.14 arm64 depuis des roues** : MoSQITo (pur Python), pyloudnorm (pur Python), librosa 1.1.0 (pur Python, avec numba et llvmlite en roues cp314), Essentia (roue cp314 pour macOS ≥ 15) et parselmouth. Le venv complet occupe **458 Mo**, plus matplotlib.

Il y a deux pièges. D'abord, **`import mosqito` échoue sans matplotlib**, une dépendance non déclarée. Ensuite, MoSQITo n'a plus de commit depuis avril 2024. sms-tools, timbral_models, ddsp et Syntheon sont inutilisables sur 3.14.

ffmpeg 9 suffit pour les crêtes, le RMS, les statistiques spectrales par trame et les images de spectrogramme. Numpy seul couvre tout le reste sauf la sonie de Zwicker.

### Cited Findings
**État des paquets, lu sur PyPI le 2026-12-15 [DOC]**

| Paquet | Version (date) | Roue cp314 arm64 | Remarques |
|---|---|---|---|
| [numpy](https://pypi.org/project/numpy/) | 2.5.5 (2026-11-15) | oui | déjà présent |
| [scipy](https://pypi.org/project/scipy/) | 1.18.1 (2026-08-21) | oui | absent aujourd'hui ; MoSQITo, pyloudnorm et librosa l'exigent |
| [mosqito](https://pypi.org/project/mosqito/) | 1.2.1 (2024-04-22) | pur Python | dépend de numpy, scipy et pyuff ; il faut aussi matplotlib (voir plus bas) |
| [pyloudnorm](https://pypi.org/project/pyloudnorm/) | 0.2.0 (2026-01-04) | pur Python | dépend de scipy et numpy |
| [librosa](https://pypi.org/project/librosa/) | 1.1.0 (2026-12-14) | pur Python | exige numba ≥ 0.61 (0.68.1 a une roue cp314), scikit-learn, soxr, soundfile et pooch |
| [essentia](https://pypi.org/project/essentia/) | 2.1b6.dev1438 (2026-05-19) | oui (`macosx_15_0_arm64`) | dépend de numpy, pyyaml et six ; 14 à 20 Mo |
| [praat-parselmouth](https://pypi.org/project/praat-parselmouth/) | 0.4.7 (2025-11-27) | oui | dépend de numpy |
| [timbral-models](https://pypi.org/project/timbral-models/) | 0.4.0 (2019) | sdist seul | échoue, voir plus bas |
| [sms-tools](https://pypi.org/project/sms-tools/) | 1.2 (2026-03-19) | non | exige `numpy<2.0.0` |
| [ddsp](https://pypi.org/project/ddsp/) | 3.7.0 (2023-05-25) | pur Python | dépendances épinglées anciennes (crepe ≤ 0.0.12, hmmlearn ≤ 0.2.7, etc.) |
| [syntheon](https://pypi.org/project/syntheon/) | 0.1.0 (2023) | pur Python | épingle `torch==1.12.1` et `librosa==0.9.1` |
| [cma](https://pypi.org/project/cma/) | 4.6.0 (2026-11-15) | pur Python | dépend de numpy seul |
| [torch](https://pypi.org/project/torch/) | 2.15.0 (2026-10-28) | oui | pour une synthèse différentiable, si nécessaire |

**Installation réelle [MESURÉ]**
- `python3 -m venv venv314 && venv314/bin/pip install mosqito pyloudnorm librosa essentia praat-parselmouth` réussit sans compilation. Le venv pèse 458 Mo, numba et llvmlite compris.
- `import mosqito` lève alors `ModuleNotFoundError: No module named 'matplotlib'`, depuis `roughness_ecma/_noise_reduction.py`. Le correctif est `pip install matplotlib`. Ce défaut est ouvert sur GitHub depuis août 2026 (issue #100), et une issue #101 « Keep Matplotlib optional » a été ouverte le 2026-11-24. Le dernier commit du dépôt date du 2024-04-22 et le dépôt n'est pas archivé — [GitHub Eomys/MoSQITo](https://github.com/Eomys/MoSQITo), [issue #100](https://github.com/Eomys/MoSQITo/issues/100), [issue #101](https://github.com/Eomys/MoSQITo/issues/101).
- `pip install --dry-run sms-tools` résout vers `numpy-1.26.4`, qui n'a pas de roue cp314 : il faudrait la compiler depuis les sources et rétrograder numpy. Je ne l'ai pas tenté.
- `pip install --dry-run timbral_models` échoue : « Failed to build 'sklearn' », un nom de paquet abandonné.
- Les temps de calcul sont négligeables : `loudness_zwtv` prend 0,3 à 0,8 s par son, `roughness_ecma` environ 0,5 s.

**Noms exacts des fonctions**
- MoSQITo 1.2.1 [DOC, lu dans le paquet installé] : `loudness_zwtv`, `loudness_zwst`, `loudness_zwst_perseg`, `loudness_zwst_freq`, `loudness_ecma`, `sharpness_din_tv`, `sharpness_din_st`, `sharpness_din_perseg`, `sharpness_din_freq`, `sharpness_din_from_loudness`, `roughness_dw`, `roughness_dw_freq`, `roughness_ecma`, `tnr_ecma_st`, `tnr_ecma_perseg`, `tnr_ecma_freq`, `pr_ecma_st`, `pr_ecma_perseg`, `pr_ecma_freq`, `sii_ansi`, `load(file, wav_calib=None)`, `comp_spectrum`, `noct_spectrum`, `spectrum2dBA(spectrum, fs)`, `equal_loudness_contours(phones)`, `sone_to_phon`. Les modules documentés : sonie ISO 532-1 stationnaire et variable, sonie ECMA, acuité DIN 45692, rugosité Daniel & Weber et ECMA 418-2, tonalité (TNR et PR, ECMA 418-1), SII — [MoSQITo sq_metrics](https://mosqito.readthedocs.io/en/latest/source/reference/mosqito.sq_metrics.html).
- pyloudnorm [DOC/MESURÉ] : `pyln.Meter(rate, block_size=0.400)` puis `.integrated_loudness(x)`. Le paramètre `block_size` est réglable, ce qui permet une mesure documentée « 100 ms » (−20,3 LUFS sur `pop_hard`).
- Essentia [MESURÉ, 251 algorithmes présents] : `LogAttackTime`, `TCToTotal`, `EffectiveDuration`, `StrongDecay`, `FlatnessSFX`, `DerivativeSFX`, `MaxToTotal`, `MinToTotal`, `Envelope`, `Centroid`, `SpectralCentroidTime`, `Flux`, `SpectralComplexity`, `HFC`, `Loudness` (loi de Stevens sur l'énergie), `LoudnessEBUR128`, `LoudnessVickers`, `Dissonance`, `Inharmonicity`, `OddToEvenHarmonicEnergyRatio`, `Tristimulus`, `HarmonicPeaks`, `SpectralPeaks`, `PitchYin`, `PitchYinFFT`, `PitchYinProbabilistic`, `SineModelAnal`, `SineModelSynth`, `SineSubtraction`, `HarmonicModelAnal`, `BarkBands`, `ERBBands`, `EqualLoudness`. Tous dans `essentia.standard`.
- librosa [MESURÉ] : `librosa.feature.spectral_centroid`, `spectral_rolloff(roll_percent=0.85)`, `spectral_bandwidth`, `spectral_flatness`, `rms`, `librosa.onset.onset_strength`, `librosa.pyin`.
- parselmouth [MESURÉ] : `parselmouth.Sound(x, sampling_frequency=fs)`, `.to_pitch(time_step, pitch_floor, pitch_ceiling)`, `.to_intensity(minimum_pitch)`. Ce dernier exige une durée minimale.
- ffmpeg 9.0.2 [MESURÉ] :
  - `astats=measure_overall=Peak_level+RMS_level+Crest_factor:measure_perchannel=none` donne crête et RMS (`pop_hard` : −6,02 dBFS crête, −17,6 dBFS RMS).
  - `aspectralstats=win_size=1024:overlap=0.5,ametadata=print:file=-` imprime par trame `mean, variance, centroid, spread, skewness, kurtosis, entropy, flatness, crest, flux, slope, decrease, rolloff`.
  - `ebur128` exige `apad`.
  - `showspectrumpic=s=800x400:legend=1:scale=log:fscale=log:start=50:stop=12000:drange=90` produit un PNG lisible.
  - `showwavespic=s=800x200` donne la forme d'onde.
- [MESURÉ, image regardée] Sur le PNG de `showspectrumpic`, on voit le glissando initial, le 2ᵉ harmonique et la bande large bande de l'attaque de 1,5 ms. On voit aussi le **clic de troncature** à la fin, car `pop_hard` est coupé net à −30 dB. La résolution temporelle reste grossière : environ 10 ms de bavure aux transitoires.

**Ce que numpy seul suffit à faire [MESURÉ sauf mention]**
- Pondération K et LK100 : coefficients des biquads BS.1770 à 48 kHz déjà donnés dans `niveau_et_telephones.md` Q7. La pondération A s'applique par FFT avec la formule analytique de la CEI 61672.
- Signal analytique par FFT (`h[1:N/2]=2`), d'où l'enveloppe (module) et la fréquence instantanée (dérivée de la phase dépliée). Sur `pop_hard`, on retrouve attaque 10–90 % = 1,33 ms (une rampe linéaire de 1,5 ms donne 1,2 ms en théorie), τ = 35,0 ms et H2 = −14,7 dB, pour une vérité de 35 ms et −14 dB.
- **Matrix pencil** (une SVD et des valeurs propres) sur la queue du son, décimée par 4 : `pop_hard` donne 1040 Hz / τ 35,0 ms et 2080 Hz / τ 34,9 ms ; `pop_soft` donne 420 Hz / τ 50,0 ms. Les deux résultats sont exacts.
- Centroïde, roll-off, flux et planéité spectrale : quelques lignes sur une STFT numpy. Pour les détails de moins de 10 ms, il faut tracer soi-même un spectrogramme (fenêtre de 128 à 256 échantillons, pas de 16) avec Pillow, déjà présent.
- La sonie de Zwicker et l'acuité DIN ne se refont **pas** raisonnablement en numpy, car les tables et filtres d'ISO 532-1 sont longs. MoSQITo, et donc scipy, reste nécessaire pour elles.

### Inferences
- [INFÉRENCE] Installation minimale recommandée dans un venv dédié hors du projet : `python3 -m venv ~/venvs/sonmetrics && ~/venvs/sonmetrics/bin/pip install mosqito matplotlib cma`. Elle tire numpy, scipy, pyuff et matplotlib, nettement moins que les 458 Mo du venv complet ; je n'ai pas mesuré la taille exacte de cet ensemble réduit. On n'ajoute Essentia (environ 20 Mo pour la roue) que si l'on veut ses descripteurs prêts à l'emploi. librosa n'apporte presque rien ici qui ne se fasse en numpy, et numba et llvmlite pèsent lourd.
- [INFÉRENCE] Comme l'opérateur peut **regarder des images**, chaque candidat devrait produire une planche PNG unique : enveloppe en dB, piste de f0, spectrogramme à fenêtre courte, barres des métriques de la fiche Q1. Les défauts invisibles dans les nombres se voient alors, comme le clic de troncature.

### Gaps
- Je n'ai pas tenté la compilation de numpy 1.26 pour sms-tools. L'échec est probable, mais non vérifié.
- Je n'ai pas trouvé de date de prochaine version de MoSQITo ni de déclaration officielle de maintenance. Les recherches mentionnent un soutien de « Green Forge Coop » sans détail.
- Je n'ai pas vérifié si une option de taille de fenêtre existe pour `showspectrumpic`. Son aide n'en liste pas parmi les options que j'ai filtrées.

---

## 3. Imiter un son de référence : extraire une recette compacte et resynthétiser une famille à son image

### Takeaway
Pour un « pop » ou une « bulle » de 40 à 300 ms, presque toujours un ou quelques partiels amortis plus une attaque, la voie réaliste n'utilise ni apprentissage ni DDSP. Elle tient en trois étapes, toutes en numpy :
1. **Mesurer directement** l'enveloppe et la fréquence instantanée par signal analytique, et les partiels amortis par *matrix pencil* ou ESPRIT. On obtient fréquences, τ et amplitudes.
2. **Écrire la recette** avec un petit nombre de paramètres : f0 de départ et d'arrivée, forme et durée du glissando, attaque, τ, niveaux des harmoniques, bruit d'attaque.
3. **Affiner** par optimisation boîte noire (CMA-ES, paquet `cma` en pur Python) contre une distance mixte : spectres multi-résolution plus enveloppe temporelle.

Mon essai montre l'écueil principal. Une perte purement spectrale (STFT ≥ 256 échantillons) **n'identifie pas** les traits de moins de 5 ms, comme la direction du glissando ou une attaque de 1,5 ms. Il faut initialiser avec les mesures directes et ajouter un terme d'enveloppe dans le domaine temporel.

Les outils publiés « audio vers préréglage de synthé » existent (InverSynth, Sound2Synth, DiffMoog, Syntheon), mais aucun n'est utilisable sur Python 3.14. Je n'ai trouvé aucun outil d'ajustement de paramètres sfxr.

### Cited Findings
- [RECHERCHE] Les sons d'impact se modélisent comme une somme de sinusoïdes amorties. Sirdey, Derrien, Kronland-Martinet et Aramaki appliquent ESPRIT dans des sous-bandes d'une transformée de Gabor, parce que la longueur du signal impose une décomposition en sous-bandes. Ils rapportent une resynthèse perceptivement proche — [HAL, Modal Analysis of Impact Sounds with ESPRIT in Gabor Transforms](https://hal.archives-ouvertes.fr/hal-00881725).
- [RECHERCHE] Reissel et Pai affinent par moindres carrés une solution initiale donnée par un ESPRIT modifié. Les moindres carrés seuls souffrent de mauvais conditionnement et de minima parasites — [Georgia Tech, High-Resolution Analysis and Resynthesis of Environmental Impact Sounds](https://repository.gatech.edu/entities/publication/13209b31-967f-4430-aad7-040b891cac4a).
- [RECHERCHE] Ren et al. (UNC) estiment l'amortissement des matériaux à partir de plusieurs impacts enregistrés, avec un modèle probabiliste — [UNC, Audio-Material Reconstruction](https://gamma.cs.unc.edu/ProbDampModel/data/pdm.pdf). Un article de l'université de Milan estime les paramètres modaux à partir d'un **seul** exemple audio, par analyse spectrale, et compare avec l'estimateur du Sound Design Toolkit — [CIM 2022](https://air.unimi.it/retrieve/d3087f74-d073-4f9d-b48f-62c02c448966/XXIII_CIM_2022_paper_5979.pdf).
- [RECHERCHE] Outils « audio vers paramètres » :
  - InverSynth (apprentissage profond, synthé JSyn) — [arXiv 1812.06349](https://arxiv.org/pdf/1812.06349) ;
  - Sound2Synth, synthé FM, surtout Dexed — [IJCAI 2022](https://ijcai.org/proceedings/2022/682.md) ;
  - DiffMoog, synthé modulaire différentiable avec cadre de *sound matching* — [arXiv 2401.12570](https://arxiv.org/pdf/2401.12570.pdf) ;
  - Syntheon, prédiction de préréglages, références DX7 — [PyPI](https://pypi.org/project/syntheon) ;
  - « Instrumental » (2026), synthé soustractif différentiable à 28 paramètres optimisé par CMA-ES, système de recherche sans outil publié trouvé — [arXiv 2603.15905](https://arxiv.org/abs/2603.15905) ;
  - une recherche en boîte blanche sur les paramètres de synthé, évaluée sur Mechanical Turk — [ISMIR 2023](https://archives.ismir.net/ismir2023/paper/000021.pdf).
- [RECHERCHE] Les estimateurs classiques ne donnent qu'**une** solution parmi beaucoup de configurations possibles. Un article DAFx 2025 propose d'estimer plutôt des distributions de paramètres — [DAFx25 paper 19](https://dafx25.dii.univpm.it/wp-content/uploads/2025/09/DAFx25_paper_19.pdf). Une étude compare des distances de similarité sonore pour le *sound matching* différentiable itératif : différences de paramètres, distances de spectrogramme, notes d'écoute — [arXiv 2506.22628](https://arxiv.org/html/2506.22628v2).
- [DOC] jsfxr, le portage JavaScript de sfxr, exporte les paramètres d'un son en JSON (bouton « serialize », champs du type `p_lpf_freq`, `p_pha_ramp`), sans aucune méthode d'estimation — [GitHub chr15m/jsfxr](https://github.com/chr15m/jsfxr).
- [DOC] Les outils d'apprentissage ne s'installent pas sur 3.14 : Syntheon épingle torch 1.12.1 et ddsp n'a pas été publié depuis 2023 avec des dépendances épinglées anciennes — [PyPI syntheon](https://pypi.org/project/syntheon/), [PyPI ddsp](https://pypi.org/project/ddsp/) (voir le tableau de Q2).
- [MESURÉ] **Essai d'imitation par CMA-ES**, modèle à 6 paramètres (f0 départ, f0 arrivée, durée du glissando, attaque, τ, niveau H2). Perte : somme, sur des STFT de 256, 512 et 1024 points, de l'écart moyen des log-modules et de l'erreur relative des modules. 3000 évaluations prennent **6 s**.
  - Cible `pop_soft` : 298,8 → 420,0 Hz, glissando 8,0 ms, attaque 8,1 ms, τ 50,1 ms, H2 0,0. C'est quasi exact (vérité : 300 → 420 Hz, 8 ms, 8 ms, 50 ms, 0).
  - Cible `pop_hard` : τ 33 ms et H2 0,21 sont bien retrouvés. Mais le départ du glissando est faux (1994 Hz au lieu de 520 Hz, donc une descente au lieu d'une montée), ainsi que l'attaque (6,7 ms au lieu de 1,5). Des événements de 2 à 8 ms tombent sous la résolution de fenêtres de 5 à 21 ms.
- [MESURÉ] À l'inverse, la mesure directe par signal analytique et matrix pencil (Q2) retrouve correctement la montée, l'attaque, τ et H2 de `pop_hard`.

### Inferences
- [INFÉRENCE] Chaîne recommandée pour « analyser un son aimé, puis en faire une famille » :
  1. Lire le WAV de référence, mono, à 48 kHz.
  2. Mesurer l'enveloppe de Hilbert : départ, crête, attaque 10–90 %, τ par ajustement log-linéaire de la crête à −40 dB, et éventuellement un double τ si la pente casse.
  3. Mesurer la fréquence instantanée sur le partiel dominant (passe-bas ou passe-bande autour du pic) : f0(t) et ampleur du glissando en demi-tons.
  4. Lancer un matrix pencil sur la queue pour obtenir les fréquences, les τ et les amplitudes des 2 à 6 partiels principaux, d'où le caractère harmonique ou non.
  5. Extraire le résidu (signal moins resynthèse sinusoïdale) dans les 10 premières ms. Son énergie et son centroïde décrivent le « clic » ou le souffle d'attaque, à modéliser par un bruit filtré court.
  6. Écrire la recette en JSON.
  7. N'affiner par CMA-ES qu'à partir de cette initialisation, avec une perte qui inclut l'enveloppe temporelle en dB à pas de 1 ms et des fenêtres courtes (64 à 128 points).
  8. Vérifier l'imitation par la fiche de Q1 (écarts de N_max, S_N, centroïde, attaque, τ) et par une planche PNG côte à côte.
- [INFÉRENCE] La « famille à son image » se construit **dans l'espace de la recette**, pas dans celui du signal : transposition de f0 par intervalles consonants, τ mis à l'échelle avec la hauteur, même rapport d'harmoniques, même forme d'attaque. Chaque variante est ensuite ramenée au niveau cible par N_max ou LK100.
- [INFÉRENCE] La DDSP et les modèles appris ne valent pas la peine pour un son de 100 ms : il faudrait un corpus, des dépendances lourdes, et le modèle explicite est déjà presque parfait. torch 2.15 a une roue cp314, ce qui permet une synthèse différentiable maison si besoin, mais CMA-ES sur 6 à 12 paramètres converge en quelques secondes.
- [INFÉRENCE] L'outil « sfxr inverse » n'existe pas, mais la même méthode s'applique : générer avec un moteur sfxr porté en Python ou appelé via Node (jsfxr) et optimiser les paramètres JSON par CMA-ES. Les paramètres sfxr sont plus nombreux et moins identifiables que ceux d'un modèle de bulle.

### Gaps
- Je n'ai pas lu en entier les articles ESPRIT et modal ci-dessus ; leurs performances précises sur des sons de moins de 100 ms ne sont pas vérifiées.
- Pas d'étude trouvée qui mesure si une imitation fidèle par les métriques est jugée « pareille » par un auditeur pour des sons de cette durée. Il faudrait le vérifier par un test triangulaire (voir Q4).

---

## 4. Protocole d'écoute pour UN auditeur non entraîné : converger en deux ou trois courts tours via une page web

### Takeaway
Les références convergent sur quelques règles :
- comparer plutôt que noter (le MUSHRA lui-même devient un classement puis une note) ;
- au plus **12 stimuli** par écran (BS.1534-3), en pratique beaucoup moins pour un non-expert ;
- **égaliser le niveau avant le test**, sans quoi le plus fort gagne ;
- contrebalancer l'ordre de présentation, car l'erreur d'ordre temporel existe en jugement de préférence ;
- les méthodes bayésiennes à comparaisons par paires trouvent un réglage préféré de **jusqu'à 4 paramètres en 10 à 20 comparaisons (5 à 10 min)** ;
- une **recherche par curseur** sur une ligne de l'espace des paramètres (*sequential line search*) converge plus vite que les choix par paires : en photo, l'essentiel du gain arrive en 4 à 5 itérations.

Pour un seul propriétaire de l'app, cela donne trois tours :
1. **Exploration** : 6 à 8 candidats égalisés, joués en contexte, avec élimination et un mot.
2. **Affinage** : un ou deux curseurs « morph » le long des axes désignés.
3. **Confirmation** : A/B aveugle répété contre le son actuel, sur le téléphone.

### Cited Findings
**Normes et pratiques de test**
- [DOC] BS.1534-3 (MUSHRA) :
  - « no more than 12 signals (e.g. 9 systems under test, 1 hidden low anchor, 1 hidden mid anchor and 1 hidden reference) should be included in any trial » ;
  - séquences d'environ 10 s, de préférence pas plus de 12 s, « to avoid fatiguing of listeners » ;
  - boucle minimale de 500 ms, fondus en cosinus surélevé de 5 ms ;
  - l'entraînement des auditeurs est « mandatory » ;
  - les auditeurs « begin a session with a rough estimation of the quality. This is followed by a sorting or ranking process. After that the subject performs the grading process » ;
  - la sonie de chaque extrait est ajustée subjectivement à l'avance par un groupe d'auditeurs experts, pour qu'on puisse ensuite jouer à gain fixe ;
  - l'auditeur peut régler son niveau d'écoute dans une plage de 4 dB autour de la référence pendant une session, mais pas au sein d'un item ;
  - pas de mélange casque et haut-parleurs dans une même session ;
  - « no more than 20 assessors are often sufficient ».

  — [ITU-R BS.1534-3](https://www.itu.int/dms_pubrec/itu-r/rec/bs/R-REC-BS.1534-3-201510-I!!PDF-E.pdf)
- [RECHERCHE] Dans les tests de haut-parleurs, la sonie est « generally matched by ear by the experimenter or by some expert listeners », et c'est une des grandes différences avec les comparaisons de la vie réelle. La procédure de réglage du niveau change les notes de préférence — [Koehl & Paquier, HAL](https://hal.univ-brest.fr/hal-00612877), [HAL 00842647](https://hal.univ-brest.fr/hal-00842647/document).
- [RECHERCHE] L'erreur d'ordre temporel (Fechner) apparaît quand la discriminabilité d'une paire dépend de l'ordre de présentation. Dans une étude de préférence esthétique, les erreurs moyennes étaient négatives, le premier stimulus étant sous-estimé par rapport au second — [Hellström](https://psychologie.lw.uni-leipzig.de/fechner/generalinfo/PDFs/AHellstrom.pdf). Leur ampleur diminue quand l'intervalle entre stimuli augmente (Jamieson & Petrusic, d'après le résumé) — [Springer, Perception & Psychophysics](https://link.springer.com/content/pdf/10.3758/BF03204147.pdf).
- [RECHERCHE] Pour la mise à l'échelle de sons, Wickelmaier & Umbach comparent comparaisons par paires et classement. Le principal défaut des paires est le temps qu'elles demandent. Leur plan était équilibré : chaque condition apparaît aussi souvent en position 1 qu'en position 2 — [Wickelmaier & Umbach, AES 2009](https://www.mathpsy.uni-tuebingen.de/wickelmaier/pubs/WickelmaierUmbach2009AES.pdf).

**Optimisation par préférence (humain dans la boucle)**
- [RECHERCHE] Personnalisation d'aides auditives par processus gaussiens et apprentissage actif, avec 10 sujets malentendants : « ten to twenty pairwise user assessments between different settings – equivalent to 5–10 min – is sufficient for personalization of up to four hearing-aid parameters » — [Nielsen, Nielsen & Larsen, IEEE/ACM TASLP (OpenAlex)](https://api.openalex.org/works/doi:10.1109%2FTASLP.2014.2377581), [thèse DTU](https://backend.orbit.dtu.dk/ws/portalfiles/portal/108304925/phd325_Nielsen_JB.pdf).
- [RECHERCHE] L'optimisation bayésienne séquentielle à comparaisons par paires modélise la préférence comme une fonction paramétrique unimodale, avec une incertitude additive de l'utilisateur. L'étude utilisateur, qui porte sur le réglage d'aides auditives, montre une convergence rapide — [arXiv 2103.13192](https://arxiv.org/abs/2103.13192).
- [PAPIER] *Sequential Line Search* (Koyama et al., SIGGRAPH 2017) :
  - le problème à n dimensions devient une suite de recherches sur une ligne, faites en déplaçant **un seul curseur** ;
  - un curseur apporte plus d'information qu'une comparaison de deux échantillons discrets ;
  - en retouche photo à 6 dimensions, tous les résultats sont obtenus en 15 itérations, et la distance perceptive « become small rapidly in the first 4 or 5 iterations » ;
  - dans un test synthétique (2, 6 et 20 dimensions), le curseur converge plus vite que le choix entre 2 options (Brochu et al. 2007) ou entre 4. Les approches par galerie restent « plates » au début, parce qu'elles explorent les bords de l'espace.

  — [Koyama et al. 2017, page du projet](https://koyama.xyz/project/sequential_line_search/) (préprint lu)
- [DOC] *Sequential Gallery* (2020) étend la méthode à des sous-espaces à 2 dimensions présentés en grille et trouve des solutions satisfaisantes en moins d'itérations que les méthodes de référence, en simulation — [arXiv 2005.04107](https://arxiv.org/abs/2005.04107).
- [DOC] Une étude sur 360 participants compare six interfaces de mesure d'opinion pour l'optimisation avec humain dans la boucle, en résumé de texte et en couleur d'image. Elle relève des problèmes de calibration des échelles de notes absolues et d'expression incomplète des préférences par simple choix, et recommande une approche **par liste**, c'est-à-dire un classement de plusieurs options. Les chiffres ne figurent pas dans le résumé — [Ou et al., arXiv 2610.14757](https://arxiv.org/abs/2610.14757).
- [RECHERCHE] En design sonore, un article DRS 2022 applique l'optimisation bayésienne avec génération des sons en ligne pendant le test, dans un espace de paramètres compressé, pour contourner la « malédiction de la dimension » qui fait exploser le nombre d'essais. C'était un pilote à N = 33 — [DRS 2022, Listening tests for sound design](https://dl.designresearchsociety.org/drs-conference-papers/drs2022/researchpapers/274).
- [RECHERCHE] Huang et al. (IUI 2014) apprennent par processus gaussiens et apprentissage actif des « boutons » de haut niveau pour des synthés, par exemple « effrayant ». Les sons à faire écouter sont choisis selon l'incertitude, et l'apprentissage est plus rapide que les méthodes de référence en simulation — [Harvard](https://www.eecs.harvard.edu/~kgajos/papers/2014/huang14active.shtml).
- [RECHERCHE] Le principal frein du calcul évolutionnaire interactif appliqué au timbre est le goulot de l'évaluation humaine : il impose de petites populations et fatigue l'utilisateur (McDermott et al., *Evolutionary Computation* 18(2), 2010) — [Galway](https://research.universityofgalway.ie/en/publications/interactive-ec-control-of-synthesized-timbre-3/). Un brevet affirme 3 à 7 fois moins d'évaluations quand on y ajoute une fonction de fitness synthétique — [USPTO 7979365](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/7979365). Une étude sur des sons de véhicules électriques tire des recommandations de conception d'expériences d'algorithme génétique interactif — [Cambridge, Design Society 2021](https://www.cambridge.org/core/services/aop-cambridge-core/content/view/C89D1F1B94C1910914CE334FDDA51D0F/S2732527X21004181a.pdf/extracting-design-recommendations-from-interactive-genetic-algorithm-experiments-application-to-the-design-of-sounds-for-electric-vehicles.pdf).

**Contexte d'écoute**
- [RECHERCHE] Sons de véhicules sur le terrain et en laboratoire : « contextual aspects are effective moderators of sound quality evaluation », et le transfert « unreflected » des résultats de laboratoire au réel est déconseillé — [Acta Acustica united with Acustica 105(2), 2019](https://www.ingentaconnect.com/contentone/dav/aaua/2019/00000105/00000002/art00019). Pour des roulettes de chaise de bureau en revanche, aucune différence significative n'apparaît entre contexte réel, laboratoire et simulation — [Politecnico di Torino](https://iris.polito.it/retrieve/e384c434-edc5-d4b2-e053-9f05fe0a1d67/Revised%20manuscript.pdf). Une comparaison laboratoire / salon existe pour des aspirateurs (EuroNoise 2015), conclusions non lues — [EuroNoise 2015](https://www.conforg.fr/euronoise2015/proceedings/data/articles/000200.pdf).

**Seuils binomiaux pour un seul auditeur [CALCULÉ]**
- A/B forcé ou ABX (hasard = 1/2) : 5/5 donne p = 0,031 ; 6/6 p = 0,016 ; 7/8 p = 0,035 ; 8/10 p = 0,055, non significatif ; 9/10 p = 0,011.
- Test triangulaire (hasard = 1/3) : 3/3 donne p = 0,037 ; 4/4 p = 0,012 ; 4/6 p = 0,100, non significatif ; 5/6 p = 0,018 ; 6/9 p = 0,042.
- Nombre de comparaisons pour N candidats :

  | N | Toutes les paires | Tournoi à élimination | Tri par fusion (borne) |
  |---|---|---|---|
  | 6 | 15 | 5 | 11 |
  | 8 | 28 | 7 | 17 |
  | 12 | 66 | 11 | 33 |

### Inferences
- [INFÉRENCE] **Protocole proposé (environ 10 à 12 min au total)**, tout piloté par une page web qui journalise en JSON.

  **Tour 0, réglage (1 min).** Sur le téléphone, au volume habituel, faire jouer le son actuel de l'app et un son système de référence. La question : « Tu entends les deux confortablement ? Règle le volume comme d'habitude, puis ne le touche plus. »

  **Tour 1, exploration (3 à 4 min).**
  - Préparation : 6 à 8 candidats conçus pour couvrir 2 axes perceptifs, par exemple registre (grave/aigu) × attaque (sèche/douce), ou résonance (courte/longue). Tous sont égalisés sur N_max, ou LK100 si MoSQITo n'est pas installé, à environ 0,5 dB près.
  - Ajouts : le son actuel, caché, et un doublon caché pour mesurer la cohérence.
  - Lecture **en contexte** : chaque candidat est joué dans une courte séquence réaliste (par exemple 3 tapotements puis une ouverture et une fermeture, au rythme réel).
  - Tâche : « garde les 2 ou 3 que tu préfères, élimine les autres », puis, pour le gagnant, un mot facultatif tiré d'une liste fermée (voir Q5).
  - Positions aléatoires, réécoute libre et comptée.

  **Tour 2, affinage (3 à 4 min).** Pour chacun des 1 ou 2 axes désignés par les mots, un **curseur morph** interpole la recette entre le gagnant et une variante poussée dans la direction indiquée. La question : « Place le curseur là où c'est le mieux. » C'est le principe de *sequential line search*. En variante discrète, on présente 5 points le long de la ligne, à classer. Chaque position est rejouée en contexte.

  **Tour 3, confirmation (2 à 3 min).** A/B aveugle entre le finaliste et le son actuel, ou entre les deux finalistes, en 6 essais contrebalancés (3 fois A en premier, 3 fois B), en contexte et sur le téléphone. On retient la préférence si elle atteint 5/6 ou 6/6. Si l'auditeur hésite, un test triangulaire de 4 à 6 essais vérifie si les deux sons se distinguent seulement.
- [INFÉRENCE] Ce budget de 15 à 25 décisions reste dans l'ordre de grandeur des 10 à 20 comparaisons de l'étude sur les aides auditives, qui réglait jusqu'à 4 paramètres. Il faut donc limiter chaque tour à 2 axes au plus, et ne pas laisser 6 paramètres libres.
- [INFÉRENCE] **Contre le biais du plus fort** : égaliser avant le test par N_max ou LK100 (Q1), sur la version « haut-parleur filtré » si le test se fait sur téléphone. Interdire tout réglage de volume par candidat. Comme MUSHRA ajuste les niveaux à l'oreille d'experts et qu'il n'y en a pas ici, on peut ajouter au tour 1 une paire identique jouée à ±1 dB. Si le plus fort gagne systématiquement, le biais existe chez cet auditeur.
- [INFÉRENCE] **Fatigue et ordre** : sons courts, donc peu de fatigue par exposition, mais une lassitude par répétition. Trois tours de 3 à 4 min, séparés par une pause, éventuellement à des moments différents de la journée. On contrebalance A/B, on randomise les positions et on laisse au moins environ 0,5 à 1 s de silence entre deux candidats (l'erreur d'ordre diminue avec l'intervalle). On n'affiche jamais le son actuel en première position.
- [INFÉRENCE] **Pourquoi le contexte change le verdict** : un son jugé seul est écouté comme un objet, alors qu'en usage il accompagne un geste répété. La répétition fait ressortir l'acuité et la longueur, et le haut-parleur du téléphone retire le grave qui rendait « rond » le son écouté au casque. Les études de terrain et de laboratoire montrent que l'effet du contexte dépend du produit, donc on ne peut pas le présumer nul. Le tour 3 doit avoir lieu sur l'appareil, dans la séquence d'actions.
- [INFÉRENCE] **Analyse côté opérateur** : un simple décompte suffit au tour 1. Avec 15 à 30 décisions, on peut ajuster un modèle de Bradley-Terry en numpy pour classer, mais les écarts restent incertains avec un seul auditeur. Le doublon caché et la paire identique à ±1 dB donnent la fiabilité de cet auditeur. Les rejets cohérents (« trop aigu » sur tous les sons au centroïde au-dessus de X) indiquent une frontière dans l'espace des métriques de Q1.

### Gaps
- Aucune étude trouvée qui mesure le nombre de tours nécessaires pour un **son d'interface** avec un **seul** auditeur non entraîné. Les chiffres viennent d'aides auditives (préférence par paires) et de retouche photo (curseur, avec des foules).
- Pas de tolérance chiffrée et sourcée pour l'égalisation de niveau en test de préférence ; la valeur de 0,5 dB ci-dessus est une hypothèse de travail.
- Les pages de Wickelmaier & Umbach, de McDermott 2010 et de l'article DRS n'ont pas pu être ouvertes. Leurs méthodes et chiffres détaillés manquent.
- Une étude sur les bruits de portière, où le contexte réel aurait un effet « very strong », est apparue dans un résumé sans source identifiable. Je ne l'ai pas retenue.

---

## 5. Décrire les sons avec des mots : vocabulaires utiles à un non-spécialiste et échelles validées

### Takeaway
Trois axes sémantiques reviennent dans toutes les langues étudiées : **luminance** (brillant / sombre), **texture** (rugueux / doux) et **masse** (plein / mince). Les mots les plus partagés par des non-experts sont « warm » (chaud), « bright » (brillant), « tinny » (métallique, de casserole) et « dark » (sombre). Pour les sons de produits, Özcan et van Egmond trouvent 8 facteurs, dont l'attention, la rugosité, la douceur et le désagrément.

Pour un propriétaire non audio, le plus utile est une **liste fermée de défauts unipolaires**, chacun relié à une mesure de Q1, plutôt que des échelles bipolaires à noter.

### Cited Findings
- [RECHERCHE] Des locuteurs grecs et anglais ont noté 23 timbres instrumentaux. Trois dimensions sémantiques communes en ressortent : luminance, texture et masse. La texture est associée à la distribution d'énergie des partiels, l'épaisseur et la brillance à l'inharmonicité et à la variation du centroïde — [Zacharakis et al. 2014](https://joshreiss.github.io/documents/2014/Zacharakis%20Pastiadis%20Reiss%20-%20Music%20Perception.pdf). Dans l'étude de suivi, « texture » et « luminance » sont les mieux liées aux dimensions perceptives dans les deux langues ; « masse » non — [Zacharakis et al. 2015](https://joshreiss.github.io/documents/2015/Zacharakis%20Pastiadis%20Reiss%20-%20Music%20Perception%202015.pdf).
- [RECHERCHE] SocialEQ a appris 324 mots distincts en 731 sessions. « tinny » a le meilleur score d'accord (0,294) et « warm » le plus de sessions (64) — [Cartwright & Pardo, ISMIR 2013](https://archives.ismir.net/ismir2013/paper/000173.pdf). Une interface antérieure utilisait 4 mots, « bright », « warm », « tinny » et « dark ». Dans une étude sur 432 non-experts, la carte de mots d'Audealize a été préférée aux interfaces classiques — [Seetharaman & Pardo, JAES](https://pseeth.github.io/public/papers/seetharaman_pardo_audealize_jaes.pdf).
- [PAPIER] Le jeu de données BiSAID couvre 5 dimensions bipolaires pour les sons d'interface : froid/chaud, brillant/sombre, aigu-tranchant/sourd (« sharp vs dull »), courbe/plat et correct/incorrect. Les auteurs mettent en garde : les échelles bipolaires peuvent présenter « a false dichotomy », et des échelles unipolaires sont une alternative — [SMC 2024](https://smcnetwork.org/smc2024/papers/SMC2024_paper_id184.pdf).
- [RECHERCHE] Özcan et van Egmond (2012) ont mené deux expériences de différentiel sémantique avec analyse factorielle sur des sons de produits. Ils obtiennent 8 facteurs : attention, roughness, smoothness, temporal constancy, (un)familiarity, unpleasantness, machinery et power. Les facteurs perceptifs (les quatre premiers) structurent les facteurs cognitifs et émotionnels, et la sémantique dépend du type de son — [International Journal of Design 6(2)](https://ijdesign.org/index.php/IJDesign/article/view/957). Les paires d'adjectifs exactes n'ont pas été lues (403).
- [PAPIER, via note précédente] Patterson : quand les cinq premiers harmoniques portent l'essentiel de l'énergie, le son est « smooth, sonorous, full ». Quand elle monte vers les harmoniques supérieurs, il devient « sharper » avec plus de « edge » — `psychoacoustique.md` §5.
- [PAPIER] Le poids perçu suit le registre spectral : plus grave, plus lourd — [Tajadura-Jiménez et al. 2015](https://discovery.ucl.ac.uk/id/eprint/1464800/2/Tajadura-Jimenez_As%20Light%20as%20your%20Footsteps_CHI-2015.pdf).

### Inferences
- [INFÉRENCE] **Liste fermée de défauts** à proposer après chaque choix (cocher 0 à 2), chacun relié à son correctif mesurable :

  | Mot proposé | Mesure à bouger (Q1) | Sens du correctif |
  |---|---|---|
  | trop aigu | f0, centroïde | descendre f0 ou le centroïde |
  | trop grave / trop sourd | f0, centroïde, énergie au-dessus de 1 kHz | monter |
  | trop brillant / strident | S_N, énergie 2–5 kHz, harmoniques au-delà de H3 | réduire |
  | trop terne / étouffé | S_N, H2–H3 | ajouter un peu d'harmoniques |
  | trop « clic » / trop sec à l'attaque | attaque 10–90 %, énergie large bande des 5 premières ms | allonger l'attaque, filtrer le transitoire |
  | trop mou / en retard | attaque, centroïde temporel | raccourcir l'attaque |
  | trop long / ça traîne | τ, temps à −40 dB | raccourcir |
  | trop court / sec | τ | allonger |
  | trop lourd | f0, énergie sous 200 Hz, τ | monter f0, raccourcir |
  | trop fin / maigre | énergie sous 400 Hz, H1 dominant | ajouter du corps |
  | métallique / « tinny » | partiels inharmoniques (matrix pencil), pic 2–4 kHz | harmoniser ou adoucir |
  | ça grésille / vibre | partiels proches qui battent | désaccord à supprimer |
  | trop fort / trop faible | N_max / LK100 | ±dB |

- [INFÉRENCE] Utiliser des mots courants en français et **unipolaires** (« trop X »), comme le suggère la mise en garde de BiSAID. Pas plus de 10 à 13 mots, toujours dans le même ordre, et une case « rien à redire ». On garde « tinny » traduit par « métallique, de casserole », puisque c'est le mot le plus consensuel de SocialEQ.

### Gaps
- Aucune échelle sémantique validée **en français** pour des sons d'interface n'a été trouvée.
- Les adjectifs exacts d'Özcan et van Egmond n'ont pas été lus.

---

## 6. Faits pratiques sur la lecture dans une page web qui pèsent sur un tel test

### Takeaway
Sur iPhone, Safari range par défaut l'audio web dans une session de type ambient-like : **le bouton silence coupe le test**. `navigator.audioSession.type = "playback"` le contourne. L'API est expérimentale, propre à WebKit, s'applique à toute la page et interrompt la musique en cours.

L'`AudioContext` doit être créé ou repris dans un geste de l'utilisateur. `AudioWorklet` exige un contexte sécurisé (HTTPS ou localhost), alors que `AudioBufferSourceNode` suffit pour jouer des WAV décodés et marche en HTTP simple sur le réseau local, selon mon inférence.

Pour une latence stable, il faut décoder tous les fichiers à l'avance (`decodeAudioData`) puis jouer des buffers. `outputLatency` n'existe dans Safari que depuis 18.4. Les différences de niveau entre appareils sont traitées dans `niveau_et_telephones.md`.

### Cited Findings
- [DOC] Types d'`AudioSession` :
  - `auto` (défaut, choisi selon les API utilisées) ;
  - `playback` (« exclusive type that will pause other playback audio ») ;
  - `transient` ;
  - `transient-solo` ;
  - `ambient` (« can mix with other types of audio ») ;
  - `play-and-record`.

  La fonctionnalité est « Experimental » et « not Baseline » — [MDN, AudioSession.type](https://developer.mozilla.org/en-US/docs/Web/API/AudioSession/type), [W3C Audio Session](https://w3c.github.io/audio-session/).
- [RECHERCHE] D'après un ingénieur WebKit, le type par défaut se comporte comme ambient, donc l'audio est coupé quand le téléphone est en silencieux. `playback` évite cela — [liste webkit-unassigned, sept. 2024](https://lists.webkit.org/pipermail/webkit-unassigned/2024-September/1186593.html), [WebKit 251532](https://bugs.webkit.org/show_bug.cgi?id=251532).
- [RECHERCHE] Problèmes connus :
  - l'`AudioContext` se suspend en arrière-plan même avec `playback` — [WebKit 261554](https://bugs.webkit.org/show_bug.cgi?id=261554) ;
  - sur iOS 18, `transient` ou `transient-solo` laissaient l'audio muet avec le bouton silence activé — [WebKit 264473](https://bugs.webkit.org/show_bug.cgi?id=264473) ;
  - le réglage vaut pour toute la page, et les autres navigateurs ne l'implémentent pas — [gist](https://gist.github.com/silvb/5a7504828b4e84afec867d9c7bbe1568).

  Il existe des bibliothèques de contournement plus anciennes — [swevans/unmute](https://github.com/swevans/unmute), [feross/unmute-ios-audio](https://github.com/feross/unmute-ios-audio).
- [DOC] `BaseAudioContext.audioWorklet` n'est disponible qu'en contexte sécurisé, même si l'interface existe ailleurs — [MDN, audioWorklet](https://developer.mozilla.org/en-US/docs/Web/API/BaseAudioContext/audioWorklet).
- [RECHERCHE] Un ancien bug WebKit impose de créer le contexte audio en réponse à un événement utilisateur sur iOS — [résultats WebKit Bugzilla](https://bugs.webkit.org/show_bug.cgi?id=122560) (lien exact non vérifié).
- [DOC] Prise en charge d'`AudioContext.outputLatency` dans Safari à partir de 18.4. La valeur est une estimation instantanée qui fluctue — [web.dev](https://web.dev/articles/audio-output-latency), [MDN](https://developer.mozilla.org/docs/Web/API/AudioContext/outputLatency).
- [RECHERCHE] Je n'ai trouvé aucune mesure publiée de la latence entre `start()` et le son sur iPhone Safari. Un rapport signale jusqu'à environ 1500 ms de retard dans Chrome sur iOS, un cas pathologique — [Apple Developer Forums](https://developer.apple.com/forums/thread/699192).
- [PAPIER, via note précédente] Effet des haut-parleurs de téléphone (coupure du grave, résonances, limiteurs), volumes iOS et Android et catégories audio de l'app — `niveau_et_telephones.md` Q2, Q3 et Q5.

### Inferences
- [INFÉRENCE] Servir la page au téléphone : sur le Mac, `python3 -m http.server 8000 --bind 0.0.0.0` dans le dossier de la page, puis ouvrir `http://<IP-du-Mac>:8000` sur le téléphone, sur le même Wi-Fi. macOS peut demander d'autoriser les connexions entrantes. Ce n'est pas un contexte sécurisé, ce qui suffit si l'on se limite à `AudioContext`, `decodeAudioData` et `AudioBufferSourceNode`, sans AudioWorklet. Pour du HTTPS, il faudrait un certificat de confiance installé sur le téléphone ; non testé ici.
- [INFÉRENCE] Code de lecture :
  - au premier toucher « Commencer », créer l'`AudioContext`, poser `navigator.audioSession.type = "playback"` s'il existe et appeler `ctx.resume()` ;
  - décoder tous les WAV d'avance ;
  - jouer chaque son par un nouvel `AudioBufferSourceNode`, sans `<audio>` (latence et décodage variables) ;
  - programmer les séquences « en contexte » avec `start(ctx.currentTime + t)` pour un rythme exact ;
  - n'appliquer aucun gain dans la page : les fichiers sont déjà égalisés ;
  - garder la même fréquence d'échantillonnage que les fichiers de l'app, pour éviter des différences de rééchantillonnage.
- [INFÉRENCE] La page **ne peut pas lire le volume système**. Il faut demander de ne pas toucher au volume pendant le test et noter l'appareil (`navigator.userAgent`) dans le journal.
- [INFÉRENCE, non vérifié] Sur Android, l'audio web passe probablement par le volume « média », alors que l'app joue en `assistanceSonification` (lié au volume de sonnerie, d'après la note précédente). Le niveau absolu du test peut donc différer de celui de l'app. Cela ne change pas les comparaisons *relatives* entre candidats, mais il faut confirmer le gagnant dans l'app elle-même.
- [INFÉRENCE] Pour récupérer les réponses : `fetch` en POST vers un petit serveur local (Node 24 est disponible), ou un bouton « copier le résultat » qui met le JSON dans le presse-papiers. L'opérateur lit ensuite le JSON : choix, positions, réécoutes, durées, mots cochés.

### Gaps
- Je n'ai pas vérifié l'état exact de `navigator.audioSession` dans Safari sur iOS 27 ni la version d'apparition de l'API, car la table de compatibilité MDN ne s'est pas affichée.
- Pas de mesure de la latence de Web Audio sur iPhone. À mesurer si le test « en contexte » doit coller au geste, par exemple en filmant au ralenti le doigt et le son.
- Je n'ai pas vérifié que `decodeAudioData` sur iOS conserve un WAV 44,1 kHz sans rééchantillonnage audible quand le contexte tourne à 48 kHz.
