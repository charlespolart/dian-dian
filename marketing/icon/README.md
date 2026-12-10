# Idée de nouvelle icône (mise de côté)

2026-12-10. Charles trouve l'icône actuelle (`flutter_app/assets/images/icon.png`)
peu réussie : le chat fait « image d'IA » (généré avec ChatGPT) et les points
posés au hasard autour ne veulent rien dire. Les pistes sont dessinées en code,
en SVG. Décision du jour : **on garde l'idée de côté, on ne change pas
l'icône pour l'instant.**

## Le thème, selon Charles

- Un chat, comme les curseurs.
- Mignon, dans le style des apps chinoises.
- Des points.
- Un carnet.

## Ce qui a été tranché

- **Rejeté : la patte** dont les coussinets sont des points (`polish.py`,
  variante `1a`). Charles : « j'aime pas la patte ».
- **Retenu : trois points et la tête de chat.**
  - Une grille 2×2 dont le dernier point est la tête du chat blanc, dans le
    style des curseurs : trait fin, joues roses.
  - Le fond est le papier à points du carnet.
  - Les points sont jaune `#FFD43B`, vert `#8CE99A` et bleu `#74C0FC` (Super,
    Bien et Bof de l'Humeur). C'est mon choix : Charles me l'a laissé, et le
    rose du chat complète le trio.
- **Pas encore choisi : la tête.** Neuf versions dans `cats.py`.
  - Mon trio :
    - 2 « content » (yeux ^^) ;
    - 8 « trait brun » (plus doux) ;
    - 6 « tigré » (une tache qu'on reconnaît même en petit).
  - On peut aussi les combiner.
  - Écartées :
    - 7 : la tache violette fait penser à un bleu ;
    - la grille 3×3 : en taille réelle, le chat y devient une miette.

## Régénérer les aperçus

Il faut `rsvg-convert` (Homebrew `librsvg`) et Pillow :

```sh
cd marketing/icon
python3 cats.py     # marketing/out/icon/cats/ : sheet.png, heads.png, cat-N.svg/png
python3 polish.py   # marketing/out/icon/polished/ : la patte 1a, les 2b, faux écrans d'accueil
```

## Pour la publier un jour

1. **Icône source.** Partir du SVG choisi et exporter
   `flutter_app/assets/images/icon.png` en 1024 px, sans transparence.
2. **Android.**
   - Faire une vraie icône adaptative :
     - la couche avant (points et chat) sur fond transparent, dans la zone
       sûre de 66 % ;
     - le fond : la couleur crème, ou le papier à points.
   - Ajouter la version monochrome des icônes à thème (Android 13+).
   - Aujourd'hui, `pubspec.yaml` met l'icône entière en couche avant.
3. **iOS.**
   - Les variantes sombre et teintée, avec
     `image_path_ios_dark_transparent` et `image_path_ios_tinted_grayscale`
     de `flutter_launcher_icons` 0.14.
   - Ou bien un fichier Icon Composer en couches (fond, puis points et chat).
4. **Les autres endroits où l'icône apparaît :**
   - `flutter_app/assets/images/splash-icon.png` et `favicon.png` ;
   - `flutter_app/web` ;
   - le favicon du site, `backend/public/favicon.png` (il ne change qu'avec
     un déploiement du backend) ;
   - `marketing/header.py`.
5. **Fiche Play.** Charles téléverse l'icône 512 px dans la Play Console.
