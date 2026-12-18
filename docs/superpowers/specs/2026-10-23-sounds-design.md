# Sons — design

Date : 2026-10-23. Lot 2 du point 7 de `docs/ROADMAP.md`, à la suite des
animations (`docs/superpowers/specs/2026-10-22-animations-design.md`, branche
`feat/animations`, livraison en app 1.5.0). Brainstormé le 2026-10-23.

## Objectif

Que l'app sonne à ses moments clés, dans le même ton que les animations :
léger, jamais un spectacle. Trois palettes complètes sont montées pour être
comparées à l'oreille sur l'appareil ; une seule est livrée, avec un réglage
« Sons » qui coupe tout.

## Décisions prises en brainstorming

- Trois palettes à l'essai : **Papeterie** (Mixkit), **Interface douce**
  (Kenney, CC0), **Pixel** (synthétisée). Le choix se fait sur l'appareil.
- Dix moments, les mêmes pour chaque palette. Les deux mp3 actuels
  (`dot-tap.mp3`, `dot-erase.mp3`) ne comptent pas : chaque palette apporte
  ses propres « point posé » et « point effacé ».
- Le sélecteur de palette n'existe que sur les builds de debug. Une fois la
  palette choisie, les deux autres dossiers sont supprimés et la tuile se
  cache d'elle-même.
- Hors périmètre : son à la suppression d'un tracker, à la sélection d'une
  légende comme pinceau, réglage de volume, vibration.

## 1. Les moments : `SoundCue`

`lib/services/audio_service.dart` :

```dart
enum SoundCue {
  dotFill,       // un point posé
  dotErase,      // un point effacé
  trackerOpen,   // départ du morphing carte → tracker
  trackerClose,  // départ du morphing tracker → carte
  dialogOpen,    // un pop-up s'ouvre (showAppDialog)
  dialogClose,   // un pop-up se ferme, quelle que soit la façon
  trackerCreate, // une carte de tracker vient d'apparaître
  trackerDelete, // l'utilisateur a confirmé la suppression d'un tracker
  legendAdd,     // une légende vient d'être ajoutée
  stepNext,      // une flèche fait un pas en avant : année (liste, tracker), jour (éditeur de case)
  stepPrev,      // … ou en arrière
  press,         // un bouton ou un lien sous le doigt (PressScale)
}
```

Intention par moment, valable pour les trois palettes : poser est net et
court, effacer est plus doux et plus bas ; ouvrir monte, fermer descend, le
pop-up est une version plus légère du tracker ; créer fait un petit
« voilà » ; l'année glisse ; le bouton fait un tic, plus discret que tout le
reste.

| Moment | Point d'appel | Quand |
|---|---|---|
| `dotFill` / `dotErase` | `CellsProvider`, là où `playTap` / `playErase` sont appelés aujourd'hui | à la mise à jour locale, avant le réseau |
| `trackerOpen` / `trackerClose` | `AppShell._navigate`, quand `transitionFor` rend `morphOpen` / `morphClose` | au départ de la scène (le repli en fondu sonne pareil : même geste) |
| `dialogOpen` | `showAppDialog`, juste avant `navigator.push` | au départ de l'entrée |
| `dialogClose` | `AppDialogRoute.didPop` | au départ de la sortie, barrière, croix, bouton ou retour système confondus |
| `trackerCreate` | `PagesProvider.createPage`, à la réponse du serveur, même si le socket a inséré la page avant | le morphing qui suit dans les 250 ms se tait (`trackerOpen` cède à une création récente) |
| `trackerDelete` | `ConfirmDialog` de la liste, au tap « Supprimer » (`confirmSound`), avant la rétraction de la carte | la fermeture du pop-up se tait ; une suppression venue d'un autre appareil est muette |
| `legendAdd` | `LegendsProvider.createLegend`, quand la légende est ajoutée localement | |
| `stepNext` / `stepPrev` | `TrackerScreen._changeYear`, `PageListScreen._changeYear`, `CellEditorDialog._navigateDay` | au pas, selon le sens : même geste, même son |
| `press` | `PressScale`, au tap, avant d'appeler `onTap` / `onTapAt` | voir la règle « un son par geste » |
| `panelOpen` / `panelClose` | la flèche de la barre latérale du tracker (`_showLegendLabels`) | au tap, selon le nouvel état |
| `dragPick` | `Draggable.onDragStarted` d'une carte (liste) ou d'une légende (éditeur) | à la prise |
| `dragHover` | `DragTarget.onWillAcceptWithDetails` quand la cible accepte (elle se surligne) | à chaque entrée sur une cible valable |
| `dragDrop` | `DragTarget.onAcceptWithDetails` | au dépôt, avant le réordonnancement |
| `select` | légende prise comme pinceau (barre latérale), légende choisie dans l'éditeur de case, pastille ou couleur choisie dans l'éditeur de légendes | au tap |

Les points de la grille ne passent pas par `PressScale` : un tap sur une
case ne fait sonner que `dotFill` ou `dotErase`.

**Toute interaction sonne (essai 3, 2026-10-23).** Les boutons qui n'étaient
pas des `PressScale` (flèches de retour, croix des pop-ups, icônes, liens,
rangées à choisir) le deviennent : même geste, même tic, même rétrécissement
sous le doigt ; l'œil du champ mot de passe, un `IconButton`, joue le tic
lui-même. Les choix jouent `select` par-dessus (le tic s'efface) : thème,
curseur, langue, pastille de l'éditeur de légendes dans ses deux branches.
Restent sans `PressScale` : la carte de la liste (le morphing la mesure),
les points de la grille, les flèches de `SwipeNav` (elles jouent déjà le
pas), la pastille de palette (appui long) et la bannière publicitaire.

**Le retour sonne pareil par le geste (2026-12-15).** Charles : « quand je
vais sur une page puis je retourne à la page précédente avec le geste swipe
il n'y a pas de son, alors que si je clique le bouton retour il y a un
son », puis « faire sonner geste comme btn ». Le tic du retour venait du
bouton (`PressScale`), pas du retour : un geste n'appuie sur rien. Un
retour demandé par un geste joue donc `press` lui aussi, à trois endroits :
- `BackSwipe`, le glissement depuis le bord sur les écrans que l'app échange
  elle-même (réglages, tracker) ;
- `SystemBack`, le retour d'Android sur ces mêmes écrans et dans le parcours
  e-mail (`lib/widgets/back_sound.dart`) ;
- `BackSounds`, au-dessus du `MaterialApp`, pour les pages poussées par
  `Navigator.push` (stats, « Mes stats », carnet d'astuces, écrans du
  compte) : le glissement d'iOS (la page part pendant que le geste est en
  cours) et le retour d'Android (vu avant que le navigateur y réponde).
Un retour qui a son propre son le garde seul, `press` s'efface : un tracker
qui se ferme (`trackerClose`), un pop-up (`dialogClose`). Une page qui se
ferme toute seule (après un achat, une fusion de comptes) reste muette, un
pop-up sans son à lui aussi (le sélecteur d'heure de Material). Sur Android
avec la barre à trois boutons, le bouton retour du système peut jouer en
plus le clic du système si « sons des touches » est activé : pas vérifié
sur appareil.

## 2. Palettes et fichiers

### Disposition

```
assets/sounds/
  gentle/   dot_fill.wav dot_erase.wav tracker_open.wav tracker_close.wav
            dialog_open.wav dialog_close.wav tracker_create.wav legend_add.wav
            step_next.wav step_prev.wav press.wav panel_open.wav panel_close.wav
            drag_pick.wav drag_hover.wav drag_drop.wav select.wav
  cute/     (les dix-sept mêmes noms)
```

(État à l'essai 5 ; la disposition initiale était `paper/`, `interface/`,
`pixel/` avec dix noms.) `pubspec.yaml` liste les trois dossiers
(`assets/sounds/gentle/`, …) : une
entrée de dossier n'inclut pas ses sous-dossiers. L'entrée `assets/sounds/`
et les deux mp3 disparaissent. Le nom de fichier d'un moment est son nom en
`snake_case` ; l'identifiant de palette est le nom du dossier
(`SoundPalette.paper` / `.interface` / `.pixel`).

### Format

wav PCM 16 bits, mono, 44,1 kHz (lu nativement sur iOS et Android, sans
latence de décodage ni silence d'amorce). Pas de silence de tête au-delà de
5 ms : le son part avec l'animation. Crête normalisée à −3 dBFS pour tous,
−10 dBFS pour `press`. Durée ≤ 400 ms, sauf `trackerOpen`, `trackerClose` et
`trackerCreate` ≤ 700 ms. Dix fichiers par palette, moins de 100 Ko chacun.

Les conversions (ogg et mp3 → wav, rognage, normalisation) se font avec
`ffmpeg`, par un script commité dans `tools/sounds/` pour que l'import se
rejoue.

### Sources

- **Papeterie** — Mixkit, catégories papier et crayon (page qui tourne,
  papier glissé, crayon qui écrit, tampon, trombone, carton). Licence
  « Sound Effects Free License » : usage personnel et commercial, pas
  d'attribution, interdiction de redistribuer les fichiers tels quels ; les
  embarquer dans une app est l'usage prévu. Les fichiers se téléchargent
  sans compte (`assets.mixkit.co/active_storage/sfx/<id>/<id>-preview.mp3`).
  À confirmer sur la page licence au moment de l'import et noter dans les
  crédits.
- **Interface douce** — Kenney, packs *Interface Sounds* (100 sons : open,
  close, drop, pluck, confirmation, select, tick, toggle, click, switch,
  scroll, back, minimize, maximize…) et *UI Audio* (click, switch,
  rollover). CC0, aucune attribution requise. Déjà téléchargés.
- **Pixel** — synthétisée par `tools/sounds/pixel_palette.py` (numpy) :
  ondes carrées et triangulaires adoucies par un passe-bas, enveloppes
  courtes, une note pour poser et effacer, un arpège de trois notes qui
  monte pour ouvrir et qui descend pour fermer, deux notes pour les pop-ups
  et la légende, quatre pour la création, un balayage pour l'année, un tic
  grave et bref pour le bouton. Le script est la source : on règle les notes
  dedans et on régénère.

`flutter_app/docs/SOUNDS.md` liste, par palette et par fichier, la source,
l'identifiant d'origine et la licence, même quand elle n'exige rien.

### Choix

La comparaison se fait sur iPhone et Android avec la tuile de debug (§4),
chaque palette sur les dix moments, en usage réel pendant quelques minutes.
Une palette gagne ; les deux autres dossiers sont supprimés, l'enum garde
une valeur, `pubspec.yaml` et `SOUNDS.md` suivent. Si Pixel ne gagne pas,
le script de synthèse est supprimé avec elle.

**Essai 1 (2026-10-23, simulateur).** Aucune des trois ne convient : Pixel
est écartée (« horrible »), Interface aussi ; Papeterie est la meilleure
parce que la plus douce et légère, mais « trop papier ». Nouvelle
direction : des sons simples, légers, satisfaisants, comme dans un jeu
chill. Deux palettes la remplacent à l'essai, Papeterie restant la
référence : **Pop** (Mixkit : bulles, pops, petites tonalités de jeu) et
**Soft** (synthèse `tools/sounds/soft_palette.py` : notes de kalimba
pentatoniques, bulles, un souffle, rien de carré). `SoundPalette { paper,
soft, pop }`.

**Ajout (2026-10-23, essai 2).** Six moments de plus demandés à l'essai :
`panelOpen`, `panelClose`, `dragPick`, `dragHover`, `dragDrop`, `select`
(table du §1). `dragHover` et `select` sont plus discrets (−10 et −6 dBFS).
Dix-sept fichiers par palette (les pas d'année et de jour fusionnés en `stepNext` / `stepPrev` à l'essai 3 : même geste, même son).

**Essai 2 (2026-10-23).** Dans Soft, le style des bulles des pop-ups plaît ;
le reste doit être aussi simple, « comme des clics satisfaisants ». Soft
devient tout bulles : une par moment, deux ou trois pour le tracker et la
création, le tap sourd pour le bouton ; les notes de kalimba partent.

**Essai 3 (2026-10-23).** Soft tout bulles plaît (« pas mal ! »). Gardée
telle quelle, et deux variantes du même script la rejoignent à l'essai,
« plus soft, plus léger » : **softer** (plus grave, glissés plus étroits,
attaque plus lente, moins d'écho, −4 dB) et **lighter** (plus aigu, plus
court, sans écho, −6 dB). Papier et pop sortent. `SoundPalette { soft,
softer, lighter }` ; `tools/sounds/build.py` ne fait plus que de la
synthèse (numpy seul), plus aucune source tierce.

**Essai 4 (2026-10-23).** Soft est retenue ; softer et lighter sortent.
Deux nouvelles à l'essai à côté d'elle : **gentle**, encore plus douce
que soft mais autrement que softer (mêmes hauteurs, attaque lente,
passe-bas, moins de glissé et d'écho, −3 dB), et **cute**, une synthèse
différente « vraiment chill, mini-jeu mignon » (plings d'onde
triangulaire, motifs pentatoniques, boing et plop,
`tools/sounds/cute_palette.py`). `SoundPalette { soft, gentle, cute }`.

**Essai 5 (2026-10-23).** Gentle est retenue, soft sort. Cute est à
retravailler dans l'esprit de Minecraft, Tiny Wings et Stardew Valley :
clics en bois, pop de ramassage, plop, marimba, ding de cloche
(`tools/sounds/cute_palette.py`, réécrit). `SoundPalette { gentle, cute }`.

**Essai 6 (2026-10-23) — choix.** Cute, sans le clic sous le marimba des
pop-ups, est retenue (« magnifique »). Il n'y aura qu'un seul jeu de sons :
`SoundPalette` et le sélecteur de debug disparaissent, les fichiers vivent
à plat dans `assets/sounds/`, `tools/sounds/build.py` ne construit que
`cute_palette.py`. Le réglage « Sons » reste.

## 3. Le service : `AudioService`

```dart
enum SoundPalette { paper, interface, pixel }

/// Un son préchargé, rejouable. L'implémentation réelle enveloppe
/// `AudioPlayer` ; les tests en injectent une fausse qui enregistre.
abstract class SoundPlayer {
  Future<void> load(String assetPath);   // 'sounds/paper/dot_fill.wav'
  Future<void> play();                   // depuis le début, même en cours
  Future<void> dispose();
}

class AudioService extends ChangeNotifier {
  factory AudioService();                              // singleton de l'app
  AudioService.custom({required SoundPlayer Function() players});  // tests
  AudioService.silent();                               // rien ne joue, rien ne charge

  bool get enabled;
  Future<void> setEnabled(bool value);                 // persiste
  SoundPalette get palette;
  Future<void> setPalette(SoundPalette value);         // persiste, recharge (debug)
  void play(SoundCue cue);                             // ne lève jamais

  static const prefEnabled = 'sounds_enabled';         // défaut : true
  static const prefPalette = 'sounds_palette';         // défaut : paper
}
```

**Chargement.** Au démarrage (`_init`, comme `PremiumProvider`) : lecture
des deux préférences, puis un `SoundPlayer` par moment, chargé avec le
fichier de la palette active. `setPalette` jette les dix lecteurs et en
recharge dix. Un `play` avant la fin du chargement ne fait rien.

**Lecture.** `play(cue)` : si `enabled` est faux, rien. Sinon le lecteur du
moment rejoue depuis le début (un son en cours est coupé : deux points posés
vite font deux sons). Toute erreur est avalée avec un `debugPrint`, comme
aujourd'hui : un son qui échoue ne remonte jamais d'un tap.

**Lecteur réel** (`lib/services/audioplayers_sound_player.dart`) :
`AudioPlayer` avec `ReleaseMode.stop` (la source reste chargée après un
stop) et `PlayerMode.lowLatency` (SoundPool sur Android ; sans effet sur
iOS). `load` = `setSourceAsset` ; `play` = `stop` puis `resume`. À la
première construction, le contexte audio global est posé une fois :
iOS `AVAudioSessionCategory.ambient` (l'interrupteur silence est respecté,
la musique en cours continue), Android `contentType: sonification`,
`usageType: assistanceSonification`, `audioFocus: none`.

**Un son par geste.** Deux moments sont *faibles* : `press` et
`dialogClose`. Un moment faible ne joue pas tout de suite : il est mis en
attente et joué dans une microtâche ; si un moment fort est joué d'ici là,
dans le même tour d'événement, il est abandonné (un bouton qui ouvre un
pop-up, change l'année ou ouvre un tracker ne fait sonner que ça) ; entre
deux faibles du même tour, la fermeture l'emporte sur le tic. Et pendant
250 ms après un moment fort autre que `dialogOpen` (`AudioService.yieldWindow` ;
ouvrir puis fermer aussitôt reste deux gestes), les faibles sont
abandonnés : une case remplie puis son éditeur refermé une fois le serveur
revenu ne fait sonner que le remplissage (révision du 2026-10-23, essai 3,
où les deux sonnaient ensemble). Un moment fort qui arrive plus tard (une
création après la réponse du serveur) sonne en plus : ce sont deux
instants.

**Haptique (2026-10-23).** Chaque moment porte une vibration ou aucune,
déclenchée avec le son par le même `play`, soumise aux mêmes règles d'un
seul retour par geste, et coupée par son propre réglage (`haptics_enabled`,
défaut `true`), indépendant du réglage « Sons ». Retenu « ciblé » : vibrer
pour ce qui change quelque chose, rien pour un simple bouton, un pop-up ou
l'ouverture du tracker.

| Vibration | Moments |
|---|---|
| impact moyen | `dotFill`, `dotErase`, `panelOpen`, `panelClose` |
| impact fort | `dragPick`, `dragDrop`, `trackerCreate`, `trackerDelete` |
| impact léger | `select`, `stepNext`, `stepPrev` |
| clic de sélection | `dragHover` |
| aucune | `press`, `dialogOpen`, `dialogClose`, `trackerOpen`, `trackerClose`, `legendAdd` |

Révision du 2026-10-28 (premier passage sur l'iPhone) : « un tout petit peu
trop léger », tout monte d'un cran (léger → moyen, moyen → fort, le clic de
sélection → léger, sauf le survol qui reste un clic puisqu'il se répète à
chaque case). L'aperçu du réglage sent l'impact moyen, celui d'un point.

Mise en œuvre : `HapticFeedback` de Flutter (`lib/services/flutter_haptics.dart`),
sans dépendance. iPhone : Taptic Engine (impact léger / moyen, clic de
sélection des molettes). Android : les constantes haptiques du système, qui
suivent le réglage « vibration au toucher » du téléphone et dont le rendu
dépend du moteur ; un appareil sans moteur ne sent rien et rien ne casse.
Un `HapticSink` injectable (fausse en test). `AudioService.feel(haptic)`
pour un aperçu seul.

**Mode « réduire les animations ».** Sans effet sur les sons : ce n'est pas
du mouvement. Seul le réglage « Sons » les coupe.

**Fourniture.** `main.dart` ajoute `ChangeNotifierProvider.value(value:
AudioService())` au `MultiProvider` ; `CellsProvider`, `PagesProvider` et
`LegendsProvider` prennent `AudioService? audio` en construction (défaut :
le singleton), comme `CellsProvider` aujourd'hui. Les widgets (`PressScale`,
les écrans pour l'année, `showAppDialog`) lisent
`context.read<AudioService?>()` : absent dans un test qui ne le fournit pas,
le widget ne sonne pas et ne casse pas.

## 4. Réglages

Section « Sons » dans `SettingsScreen`, entre « Curseur » et les liens, sur
le modèle des sections existantes (`_buildSectionTitle` + `_buildLinkTile`) :

- une tuile dont le libellé est `settings.soundsOn` ou `settings.soundsOff`
  selon l'état ; un tap bascule `setEnabled`, et joue `press` quand on
  réactive, comme aperçu ;
- (le sélecteur de palette, debug seulement, a existé le temps des essais et
  a été retiré avec le choix d'un seul jeu de sons) ;
- une section « Vibrations » juste dessous, même tuile, `settings.haptics` /
  `settings.hapticsOn` / `settings.hapticsOff` (fr « Vibrations » / « Activées »
  / « Coupées », en « Vibrations » / « On » / « Off », zh « 震动 » / « 开启 » /
  « 关闭 », zh-Hant « 震動 » / « 開啟 » / « 關閉 ») ; un tap bascule
  `setHapticsEnabled` et fait sentir un impact léger quand on réactive.

Clés de traduction, dans les quatre locales de `LanguageProvider` (fr, en,
zh simplifié, zh traditionnel) : `settings.sounds` (« Sons » / « Sounds » /
« 音效 » / « 音效 »), `settings.soundsOn` (« Activés » / « On » / « 开启 » /
« 開啟 »), `settings.soundsOff` (« Coupés » / « Off » / « 关闭 » / « 關閉 »).

## 5. Tests

- `audio_service_test.dart`, avec une fausse fabrique de lecteurs et
  `SharedPreferences.setMockInitialValues` : dix lecteurs chargés avec
  `sounds/<palette>/<fichier>.wav` ; `play` rejoue le bon lecteur ; coupé →
  rien ; `press` abandonné quand un autre moment joue dans le même tour,
  joué sinon ; `setEnabled` et `setPalette` persistent, `setPalette`
  recharge ; un lecteur qui lève ne fait pas lever `play`.
- `sound_assets_test.dart` : pour chaque palette et chaque moment, le wav
  existe sous `assets/sounds/`, commence par `RIFF`, pèse moins de 100 Ko ;
  `pubspec.yaml` liste le dossier de chaque palette.
- `app_dialog_test.dart` : `dialogOpen` à l'ouverture, `dialogClose` à la
  fermeture par la barrière et par `pop`.
- `press_scale_test.dart` : `press` enregistré au tap ; rien sans service.
- `cells_provider_test.dart`, `pages_provider_test.dart`,
  `legends_provider_test.dart` : le bon moment enregistré à la pose, à
  l'effacement, à la création.
- Les harnais existants (`ListHarness`, `TrackerHarness`) fournissent
  `AudioService.silent()`.

Sur l'appareil : iPhone avec l'interrupteur silence, puis avec une musique
en cours ; Android ; latence ressentie sur un point posé ; les trois
palettes sur les dix moments.

## 6. Livraison

Avec les animations, en app 1.5.0 : `CHANGELOG.md` (Unreleased, « Added » :
sons, réglage « Sons »), `docs/changelogs/1.5.0.md` en quatre langues,
entrée `whats_new.dart`. Pas de changement backend. Avant de taguer : une
seule palette dans `assets/sounds`, `SOUNDS.md` à jour, tuile de debug sans
objet.

## Essai 7 (2026-10-28, iPhone)

- `trackerDelete`, nouveau moment : le plop de l'effacement, plus grave et
  plus lourd (330 → 120 Hz ; l'utilisateur a refusé une bouffée d'air, « trop
  différent » du point effacé, il faut rester dans la même famille),
  joué au tap « Supprimer » du pop-up de confirmation (`ConfirmDialog.show(
  confirmSound:)`), avant la rétraction de la carte ; la fermeture du pop-up
  se tait. Avant, seule la fermeture du pop-up sonnait.
- Création : le son jouait selon une course entre la réponse HTTP et le
  `page:created` du socket (si le socket insérait la page d'abord, rien, et
  la fermeture du pop-up sonnait) ; puis le morphing jouait `trackerOpen`
  par-dessus. Désormais `trackerCreate` sonne toujours à la réponse, et un
  `trackerOpen` dans les 250 ms d'une création se tait : un seul son, celui
  de la création (l'arpège de l'ouverture plus un ding).
- `trackerOpen` / `trackerClose` « un petit peu longs » : notes espacées de
  70 ms au lieu de 90, queues plus courtes (τ 0,10 / 0,13 s), fichiers
  ≤ 520 ms (`trackerCreate` ≤ 650 ms).
- `press` : le clic en bois ne plaît pas (« le clic de base, par exemple
  l'icône des réglages ») ; quatre candidats rendus (tic, tape sourde, bulle,
  note de bois), la bulle (`pop` 700 → 1150 Hz, 50 ms, −12 dBFS) retenue par
  défaut : la plus légère, et la famille des bulles avait déjà plu lors de
  l'essai 3. Le script ressème le bruit par moment, pour qu'un moment édité ne
  change plus les fichiers des autres. La bulle plaît ; le clic en bois restait
  sur le survol d'un glisser, la sélection et les flèches (« le bruit moche »)
  : ces quatre moments sont des bulles aussi (survol : la plus petite et la
  plus aiguë ; sélection : plus ronde que le bouton ; flèches : montante vers
  l'avant, descendante vers l'arrière) et la voix `knock` est supprimée du
  script, elle ne peut plus revenir.

**Nouveau jeu (2026-12-15).** Charles, le 14 puis le 15 décembre : « les
sons ils sont un peu brutal, pas assez rond, et un peu trop fort », puis
« je suis pas satisfait des sons actuels, surtout ouvrir/fermer tracker.
Les autres sont juste OK, mais pas incroyable non plus, souvent un peu
strident. Quand quelqu'un teste sur son téléphone, le son est très fort
aussi ». Deux variantes adoucies des bulles n'ont pas suffi. Une recherche
(`docs/research/reports/Bruitages satisfaisants pour une app mobile.md`) a
donné les règles, et les mesures ont montré où les bulles les enfreignaient
: un départ en 1,5 ms (un claquement), une octave franchie en 8 ms (un
« zap »), des sons principaux 16 dB au-dessus du clic de clavier d'iOS, des
sons descendants sans harmonique que le haut-parleur d'un téléphone ne rend
presque pas, et un arpège de trois notes pour une navigation fréquente.

`tools/sounds/round_palette.py` remplace `bubble_palette.py` : un départ qui
gonfle, un glissé lent de quelques demi-tons, une seule tonalité (do majeur
pentatonique) plus grave, des harmoniques sur les sons graves, un seul
geste pour ouvrir et fermer un tracker, des niveaux réglés sur ce que
l'oreille reçoit, environ 10 dB sous les bulles (`flutter_app/docs/SOUNDS.md`).
Validé par Charles sur une page de comparaison avant / après le 2026-12-15
(« Je valide les sons »), avec la première des trois formes proposées pour
ouvrir et fermer (une note qui gonfle ; les deux autres, un souffle et deux
notes liées, restent en profils) et le niveau du milieu. Les fichiers
changent, pas le code : mêmes dix-huit moments, mêmes règles de `AudioService`.

**Jeu léger (2026-12-18).** Entendu dans l'app, le jeu rond n'a plu que
« moyen » à Charles, alors qu'il l'avait validé sur la page : « on va
retravailler sur les sons, car j'aime moyen. Repars de zéro et recrée 100 %
des nouveaux sons. Faut que ça soit simple, léger, style bubble »
(2026-12-15). Une seconde recherche
(`docs/research/reports/Outils pour générer des bruitages.md`) a mesuré des
bulles de référence : un sinus pur, environ 8 demi-tons parcourus pendant
que le son s'éteint, un départ en 2 ms, une dizaine de périodes par
décroissance. Elle corrige la première sur un point : pour ce style, la
douceur vient de la note pure, du registre et du niveau, pas d'un départ
lent. Elle conclut aussi qu'il n'y a rien à installer : ni générateur par
IA ni bibliothèque de sons, la synthèse en numpy déjà en place suffit.

`tools/sounds/light_palette.py` remplace `round_palette.py` : chaque son est
une seule bulle (deux pour ce qui est créé), qui monte ou descend selon le
sens du geste, sans harmonique, écho ni accord. Charles a écouté sept voix
de cette bulle sur une page, à niveau égal entre elles et avec les sons de
la 2.0.0, en a gardé deux le 15, et a choisi la plus grave le 18 (« mets
l'option A »). Les niveaux sont ceux du jeu rond, son pour son, en sonie.
Les fichiers changent, pas le code. Le jeu rond n'est jamais sorti ; il est
gardé dans `tools/sounds/aside/round/`.

Une page ne prédit pas l'app, le jeu rond l'a montré : le verdict se rend
dans l'app, sur un téléphone, avant toute fusion.

Restent ouverts, à décider par Charles : sur Android l'usage
`assistanceSonification` fait suivre aux sons le volume de la sonnerie, que
les touches de volume ne règlent pas dans l'app (il coupe en revanche les
sons en mode silencieux et vibreur) ; un réglage de niveau dans l'app ; de
légères variations d'un son à l'autre quand il se répète.
