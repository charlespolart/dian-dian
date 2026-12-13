# Making and animating a consistent pixel-art cat mascot and people-free stylised backgrounds for short vertical promo videos and slideshows (state at 13 December 2026): code-driven sprite animation vs generative AI, costs, consistency, rights, labelling, audience

Scope and method notes for the report writer:
- Research done on 13 Dec 2026. The session's shared web-search budget ran out partway through. After that, only direct page fetches of known URLs were possible. Some questions therefore rest on vendor pages and fewer independent sources than planned (see each Gaps list).
- Items marked **[carried]** come from the earlier study in this repository (`docs/research/notes/Canaux et concepts de publicité vidéo/ai_people_feasibility_rules.md`, 13 Dec 2026) and were not re-fetched here. Everything else was fetched or seen in search results in this session.
- **[VENDOR]** = the seller's own page; **[SECONDARY]** = third-party summary; **[SNIPPET]** = seen only in a search-result summary, page not opened.
- No query or URL contained the app's name or the developer's identity.

---

## 1. Code-driven route: animating a pixel-art cat from a hand-made or once-generated sprite sheet

### Takeaway
A charming cat can be animated with very few frames. Commercial cat sprite packs use 1–2 frames for sleeping or sitting, 4 for a meow, 8–10 for an idle and 8 for a walk. Every step can be scripted from the command line: Aseprite (about $19.99, one-time) or the free Pixelorama/LibreSprite, Godot's Movie Maker for offline frame rendering, and ffmpeg/Pillow with nearest-neighbour scaling.
- **The main technical rule:** use one integer scale factor for all pixel elements. For 1080×1920 the clean native canvases are 270×480 (×4), 216×384 (×5), 180×320 (×6) or 135×240 (×8). Move sprites only in whole art-pixels.

### Cited Findings

**How many frames: evidence from shipped cat packs and pixel-art teaching**

| Source (date) | Sprite size | Frame counts |
|---|---|---|
| "Pet Cat Pack", itch.io, CC0 [VENDOR] — [luizmelo.itch.io](https://luizmelo.itch.io/pet-cat-pack) | 20×14 px (22×15 for one cat) | Idle 10, Walk 8, Run 8, Meow 4, Lying Down 8, Itch 2, Sleeping1 1, Sleeping2 1, Sitting 1, Licking 5 + 5, Stretching 13 |
| "Pixel Cat Animation Set", itch.io, CC BY 4.0 [VENDOR] — [bragorn.itch.io](https://bragorn.itch.io/pixel-cat-animation-set) | not stated | Idle standing 8, Idle sitting 8, Walk 32 (three variants), Trot 6, Sprint 5, Jump 5–8, Standing→Sitting transition 8; 12 animations in the premium pack |
| "Animated Pixel Cats", itch.io, $12+ [VENDOR] — [pixelmia.itch.io](https://pixelmia.itch.io/pixel-cats-collection) | 32×32 px, 10 cats | 7 animations × 4 directions; frame counts not stated. A devlog notes idle files were changed "6 frames instead of 4" [SNIPPET] — [pixelmia devlog](https://pixelmia.itch.io/pixel-cats-collection/devlog/638421/fixed-idle-and-walk-animations) |

- **Idle and run cycles (Raymond Schlitter, "Pixelblog 8 – Intro to Animation", Aug 2018)** — [Slynyrd](https://www.slynyrd.com/blog/2018/8/19/pixelblog-8-intro-to-animation):
  - 8-bit JRPGs often reused "the same 2-frame walk cycle for the idle animation"; "the most common idle cycles come in the bouncy breathing variety";
  - run cycles of 3, 4, 6 or 8 frames, with "6-frame cycles work well in most cases";
  - timing: "each pose in the 8-frame cycle is shown for 80 milliseconds", versus 160 ms per pose for a 4-frame version;
  - "Too many in-between frames can make your motion look sluggish."
- **Idle with one-pixel offsets (JIK-A-4, itch.io blog, 12 Jul 2023)**: three frames ("hands go up one pixel and the head goes down one pixel", then "the body … goes down one pixel"), with the last frame replacing the second to create "this looping feel" — [itch.io](https://itch.io/blog/559673/pixel-art-idle-cycle-animation-tutorial).
- **Pedro Medeiros (Saint11)** publishes free 512×512 GIF tutorials on character idle, walk, a four-legged walk, squash and stretch, and sub-pixel animation. The index page carries no frame counts — [saint11.art](https://saint11.art/blog/pixel-art-tutorials/).
- No source gave frame counts for a blink (see Gaps).

**Editors and their command-line hooks**
- **Aseprite**:
  - Price: $19.99 on Steam, per trackers dated Jun–Jul 2026; lowest recorded $9.99 [SECONDARY] — [Steambase](https://steambase.io/games/aseprite/price); [SteamDB](https://steamdb.info/app/431730). The official buy page shows Windows/macOS/Ubuntu and "+ a Steam key", but no price rendered — [aseprite.org/buy](https://www.aseprite.org/buy/).
  - Version: v1.3.18 released 22 Jul 2026 [SNIPPET] — [Aseprite blog](https://blog.aseprite.org/).
  - Licence: the EULA allows compiling the source "for your own personal purpose" but forbids distributing copies. It contains no restriction on the commercial use of art you make — [EULA](https://github.com/aseprite/aseprite/blob/main/EULA.txt).
- **Aseprite CLI on macOS** — [Aseprite CLI docs](https://www.aseprite.org/docs/cli/):
  - Binary: `/Applications/Aseprite.app/Contents/MacOS/aseprite`; a Steam path is also given.
  - `--batch` runs without the UI. `--scale FACTOR` resizes.
  - `--sheet` plus `--sheet-type` (`horizontal`/`vertical`/`rows`/`columns`/`packed`) and `--data FILE.json` export sprite sheets.
  - `--split-tags` and `--tag NAME` export per animation.
  - `--save-as frame-{frame1}.png` gives a PNG sequence; a `.gif` name gives a GIF.
  - `--palette FILE` applies a palette; `--color-mode indexed` converts.
  - `--script FILE` with `--script-param` runs Lua.
- **Aseprite Lua scripting**: `app.command.ExportSpriteSheet` can be called from scripts. In batch mode it fails unless a sprite is opened first [SNIPPET, forum] — [Aseprite community](https://community.aseprite.org/t/batch-scripting-and-exportspritesheet/17395).
- **LibreSprite**:
  - fork of "the last GPLv2 commit of Aseprite" (before Aseprite went proprietary in Aug 2016);
  - GPL-2.0; Linux/macOS/Windows/Android;
  - the README did not state CLI batch export or the scripting language — [GitHub](https://github.com/LibreSprite/LibreSprite).
- **Pixelorama** (Godot-based, free) — [Pixelorama CLI docs](https://pixelorama.org/user_manual/cli/):
  - documented CLI: `--export`, `--spritesheet`, `--output`, integer `--scale`, `--frames a-b`, `--json`, `--split-layers`;
  - Godot system options `--headless` and `--quit`;
  - licence not stated on that page.
- **Piskel**: free browser editor with GIF, sheet and frame exports — [Cinevva, updated 8 Nov 2026](https://app.cinevva.com/guides/ai-pixel-art-generators). Its CLI repository URL returned 404, so CLI status is unconfirmed.

**Rendering frames by code**
- **Godot Movie Maker** — [Godot docs](https://docs.godotengine.org/en/stable/tutorials/animation/creating_movies.html):
  - records "non-real-time (offline)" video;
  - CLI: `godot --path <project> --write-movie output.avi --fixed-fps 30 --resolution WxH --quit-after N`;
  - output formats: OGV, AVI (MJPEG) or a **PNG sequence plus WAV**; the PNG sequence keeps transparency when the root viewport's `transparent_bg` is on;
  - an AnimationPlayer's "Movie Quit On Finish" ends the recording.
- **Godot pixel-art scaling advice** — [Godot docs, multiple resolutions](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html):
  - "Set the stretch scale mode to `integer`. This prevents uneven pixel scaling from occurring, which makes pixel art not display as intended";
  - fractional scaling "will lead to uneven pixel scaling which results in incorrect appearance of pixel art";
  - sprites may otherwise "move or rotate in 'sub-pixel' positions".
- **ffmpeg scaling**: nearest neighbour is "Point sampling (AKA nearest neighbor)". The older `neighbor` flag name is marked "(Deprecated)" in favour of the `scaler` option — [ffmpeg scaler docs](https://ffmpeg.org/ffmpeg-scaler.html).
- **Rive** — [Rive pricing](https://rive.app/pricing):
  - Free $0, with a splash screen on free exports; Cadet $9/seat/mo; Voyager $32;
  - MIT runtimes, "No revenue share, no runtime fees";
  - the page lists only .riv and web exports via the CLI, no video, GIF or PNG-sequence export.

**Ready-made cat sprites (licences)**
- luizmelo "Pet Cat Pack": "can be used freely and commercially - CC0"; credit not required; tagged "No generative AI was used" — [itch.io](https://luizmelo.itch.io/pet-cat-pack).
- bragorn: CC BY 4.0 (attribution required) — [itch.io](https://bragorn.itch.io/pixel-cat-animation-set).
- pixelmia — [itch.io](https://pixelmia.itch.io/pixel-cats-collection):
  - allowed: commercial use and modification;
  - forbidden: redistributing or selling the pack, claiming the assets "as your own", and any crypto/NFT use;
  - silent on advertising.

### Inferences
- **A full 8–12 animation set is about 50–90 frames at 32–64 px.** Plausible split: idle-breathe 4, blink 3, tail flick 4–6, look-at-dot 3–4 plus hold, sleep loop 2–4, wake/stretch 8–13, sit-down 8, walk 6–8, meow/react 4, happy hop 5–8, sign-off pose 4–6. This follows the pack frame counts above; the blink and tail numbers are a judgement, not sourced.
- **Integer scales that fit 1080×1920 exactly.** gcd(1080, 1920) = 120, so a full-frame pixel scene must be one of:

  | Scale | Native canvas |
  |---|---|
  | ×3 | 360×640 |
  | ×4 | 270×480 |
  | ×5 | 216×384 |
  | ×6 | 180×320 |
  | ×8 | 135×240 |
  | ×10 | 108×192 |
  | ×12 | 90×160 |

  - A 32-px cat at ×8 is 256 px tall on screen, about a quarter of the width: a good sign-off size. At ×4 (128 px) it suits a corner reaction over a screen recording.
- **Mixed pixel sizes are the biggest pitfall.** Keep one art-pixel size per video (e.g. cat and pixel props all ×8). Never scale a sprite by a non-integer factor, never rotate it, and keep it off sub-pixel coordinates. Overlay positions should be multiples of the scale factor. These follow from Godot's "uneven pixel scaling" warning.
- **Tweening and easing.** Programmatic tweening (slide-in, hop arc, bounce) should be computed in art-pixel units and rounded before multiplying by the scale. Squash and stretch at 32 px means redrawing a 1-px-shorter/wider frame, not applying a scale transform.
- **Encoding.** H.264 with yuv420p halves colour resolution in 2×2 blocks. At ×4 or more each art-pixel spans at least 4×4 video pixels, so edges survive. Use a low CRF (high quality) to avoid ringing on hard edges. This is general video-encoding knowledge, not verified in this session.
- **Simplest agent pipeline.**
  - Aseprite (or Pixelorama) `--batch` exports the PNG frames per tag.
  - Python/Pillow or ffmpeg scales them ×N nearest-neighbour.
  - ffmpeg overlays them on the screen recording or a background at integer positions, with an alpha PNG sequence.
  - Godot Movie Maker is only worth it for multi-character skits with cameras and tweens. Rive and Lottie are vector-first and add little for pixel art.
- **A stock cat is not a mascot.** Using one as the signature character gives no exclusivity: others can use the same CC0 cat. That conflicts with a brand built on the app-icon cat. Packs are useful as reference or for props, not as the mascot.

### Gaps
- No source found with frame counts or timing for a pixel-art blink or tail flick. No 2026 tutorial on cat-specific idle animation was opened.
- The Aseprite price comes from Steam trackers (Jun–Jul 2026), not the official store page, which did not render a price.
- Not verified this session: LibreSprite's CLI and scripting, Piskel CLI status, Pixelorama's licence, Lottie tooling for pixel art, a Flutter/Flame offline frame-capture route, and Pillow's nearest-neighbour API.
- Not verified: Godot headless rendering on macOS, and disk sizes of Godot/Aseprite/Pixelorama. They are believed small relative to 3 GB, but this is unconfirmed.

---

## 2. Generative route for pixel art (Dec 2026): dedicated pixel tools vs general image models

### Takeaway
**Dedicated pixel tools give true-grid output; general image models give "pixel-looking" output.**
- **Dedicated tools.** Retro Diffusion and PixelLab both produce true-grid sprites with transparency, palette locking and built-in 4–16-frame animation. Both have REST APIs and hosted MCP servers. Cost is cents per call.
  - Retro Diffusion: $0.05–0.18 per image, $0.10–0.25 per animation.
  - PixelLab: about $0.007–0.15 per call.
- **General models.** GPT Image 2.x, Nano Banana 2.1/3, Seedream, Flux, Recraft and Midjourney produce images that are not on a grid. They need a "snap to grid" pass, e.g. the MIT tools proper-pixel-art or unfake, or Retro Diffusion's $0.002 Pixel Art Fixer.
- **Local ComfyUI is not workable at 3 GB.** The SDXL base checkpoint alone is 6.94 GB, so local pixel LoRAs for SDXL cannot run on this disk.

### Cited Findings

**Retro Diffusion** [VENDOR, page fetched 13 Dec 2026, footer © 2026] — [retrodiffusion.ai](https://www.retrodiffusion.ai/)
- **Models and prices:**

  | Model | Price | Notes |
  |---|---|---|
  | RD Lite | $0.05/image | about 6 s, 12–512 px |
  | RD Core (default, "NEW") | $0.10/image | up to 512 px per side, any aspect ratio, 16 styles, up to 9 reference images |
  | RD Pro | $0.18/image | "highest-quality", up to 256 px |
  | My Styles | $0.18/image | style trained on a handful of your images |

  General scene range: "16×16 icons up to 384×384 scenes" depending on style.
- **Animation**:
  - "From $0.10", most moves $0.14, Subtle Motion and Custom Action $0.25;
  - presets: Walking, Idle, Attack, Jump, Crouch, Destroy, Rotate, Subtle Motion, Custom Action;
  - output 4–16 looping frames, transparent background, sheet export, starting from a single still image.
- **Palette and pixel tools**: palette locking; free Palette Converter (Lospec palettes) and Extractor (.gpl/.hex/.ase); free Color Reducer and K-Centroid downscale; Background Remover $0.01; Pixel Art Fixer "$0.002 per image in bulk on the API".
- **Editing**: Image Edit, Inpainting, Outpainting, Seam Tiling $0.12 each; Color Style Transfer $0.01.
- **API**: REST API v2 plus a hosted MCP server with 41 tools (`mcp.retrodiffusion.ai/mcp`); "Same prices as the website"; free cost dry-runs and async batches.
- **Terms**: "You own your outputs and can use them in personal and commercial projects alike."
- **Other channels**:
  - Replicate hosts rd-fast, rd-plus, rd-tile and rd-animation (walking/idle sheets, small sprites, strict input palette); prices not shown there — [Replicate](https://replicate.com/retro-diffusion/rd-animation);
  - the local Aseprite extension costs $65 (Lite $20) and is "being phased out in favor of a native editor"; it uses different models from the cloud — [Cinevva, 8 Nov 2026](https://app.cinevva.com/guides/ai-pixel-art-generators).

**PixelLab** [VENDOR, API page fetched 13 Dec 2026; "All prices are estimates"] — [PixelLab API](https://pixellab.ai/pixellab-api); [llms.txt](https://www.pixellab.ai/llms.txt)
- **Access**: REST API `api.pixellab.ai/v2` (OpenAPI spec), Python (`pip install pixellab`) and JS SDKs, and a hosted MCP server at `api.pixellab.ai/mcp`. An Aseprite plugin exists — [PixelLab FAQ](https://www.pixellab.ai/docs/faq). There are also endpoints exporting characters and objects as Aseprite files.
- **Image generation** (per call):

  | Endpoint | Max size | Price |
  |---|---|---|
  | Pixflux | 400×400 | about $0.008–0.013 |
  | Pixen | 512×512 | $0.007–0.017 |
  | Bitforge (style from reference images) | 200×200 | $0.007–0.013 |
  | "Create S-XL image (Pro)" | 16–512 px | $0.08–0.15 |
  | Pro Flash | up to 256 px (beta) | $0.024–0.033 |

  Transparent-background variants are listed for several endpoints.
- **Animation** (per call):

  | Endpoint | Frames | Max size | Price |
  |---|---|---|---|
  | Animate with text v3 | up to 16 | 256×256 | $0.022–0.042; accepts a start frame and an optional end frame |
  | PixMiniMax (beta) | 4–40, multiples of 4 | 256×256 | $0.018–0.079; "requires Tier 1 subscription or higher" |
  | Animate with skeleton v3 | 3–15 | 256×256 | $0.044–0.062 |
  | Animate with text (Pro) | 4, 9 or 16 | 256×256 | $0.08–0.15 |
  | Interpolate, Edit animation, Transfer outfit (Pro) | — | — | $0.08–0.15 |

- **Characters**: 4/8-direction characters from $0.0105 (48 px) to $0.15 (Pro, up to 168 px). "Create character state" costs $0.08–0.15. Endpoints exist to add or duplicate states and add animations on an existing character.
- **Conversion**: "Image to pixel art" $0.006–0.012 (output up to 320 px); a Pro Flash version takes sources up to 2048 px.
- **Terms**: commercial use "Yes, we only ask that you do not train new models with the images"; Steam use allowed with disclosure — [PixelLab FAQ](https://www.pixellab.ai/docs/faq). Cinevva (8 Nov 2026) reads the terms the same way.
- **Subscriptions**: not published on the pages fetched. A third-party review mentions about $12/mo and a free tier of 40 fast plus 5 slow generations per day [SNIPPET, unverified] — [Knowara](https://knowara.com/ai-tools/image/pixellab-review/).

**Other dedicated sprite tools** (all from [Cinevva, updated 8 Nov 2026](https://app.cinevva.com/guides/ai-pixel-art-generators) unless noted; Cinevva calls it "a workflow comparison, not a same-prompt benchmark")

| Tool | Price | Key features | Commercial terms |
|---|---|---|---|
| Ludo | Indie $20/mo ($15 annual); 30-credit trial | sprite animation with engine export | nonexclusive commercial licence; never-paid accounts with under 30 credits get watermarked sheets and locked GIF/ZIP/JSON/video export |
| Scenario | free 50 daily credits; Starter $15/mo (1,500 credits); Pro $45 (5,000) with custom-model training; Max $75 ([Scenario pricing](https://www.scenario.com/pricing)) | style models need 10–30 images, character models 5–15; "API-first"; no pixel-art model named | paid plans own outputs with a commercial licence; free plan "personal and evaluation use" |
| Layer | usage-based "Creative Units" | custom style training | commercial licensing in the studio subscription |
| God Mode AI | $29/mo for up to 200 public generations; credits $32/30 or $100/125 ([godmodeai.co](https://www.godmodeai.co/)) | sprites and "combat animations from a single image"; side, isometric 8-dir, top-down; exports sprite sheets, MP4, Spine; REST API and MCP pages linked, no details | "Commercial licensing included" with the subscription |
| Sprite-AI | Creator $8/mo for 100 tokens | exports PNG, SVG, GIF, frame ZIP, sheet+JSON | paid plans include commercial rights |
| Sprixen | $10/mo | GIF and sprite-sheet export | paid plan lists commercial use |
| Leonardo | free 150 tokens/day, creations public | — | free output carries a nonexclusive commercial licence; Leonardo retains rights |

- Cinevva's cautions: "a pixel-art prompt does not guarantee a sprite grid, animation frames, or a seamless tileset"; don't promise "character consistency from a seed alone".

**General image models: price, transparency and consistency (Dec 2026)**
- **OpenAI** [VENDOR] — [OpenAI pricing](https://developers.openai.com/api/docs/pricing); [Image generation guide](https://developers.openai.com/api/docs/guides/image-generation):
  - current models: `gpt-image-2.6-sunburst` / `-flare`, `gpt-image-2.5-*` and `gpt-image-2`, all at $8/M image input and $30/M image output tokens. Sunburst is for "editing precision", Flare for "fast, high-quality everyday image generation".
  - historical GPT-Image-2 per-image estimates: portrait 1024×1536 at $0.005 (low), $0.041 (medium), $0.165 (high). No per-image figure is given for 2.5/2.6.
  - transparency: `background: "transparent"` with PNG/WebP.
  - custom sizes in multiples of 16, aspect 1:3–3:1, edge ≤3840 px.
  - multiple reference images are accepted.
  - the guide itself warns the model "may occasionally struggle to maintain visual consistency for recurring characters or brand elements across multiple generations".
- **Google** [VENDOR] — [Google AI Studio pricing](https://aistudio.google.com/docs/pricing):
  - prices per image, no free tier for these:

    | Model ID | Price per image |
    |---|---|
    | `gemini-nano-banana-3` | $0.0336 (1K), $0.0504 (2K), $0.113 (4K), $0.3402 (8K) |
    | `gemini-nano-banana-2.1` | $0.0336 (1K) |
    | `gemini-3.1-flash-image` | $0.067 (1K) |
    | `gemini-3.1-flash-lite-image` | $0.0336 (1K) |
    | `gemini-3-pro-image` | $0.134 (1K/2K) |

  - batch is about half price;
  - `gemini-2.5-flash-image` "will be shut down on March 15, 2027";
  - a June 2026 launch post says Nano Banana 2 Lite and Gemini Omni Flash apply "C2PA and SynthID by default", with no API setting to disable them [SECONDARY] — [WaveSpeed, 23 Jun 2026](https://wavespeed.ai/blog/ai-models/nano-banana-2-lite-gemini-omni-flash-launch/).
- **Hosted on fal** (Dec 2026) [VENDOR] — [fal pricing](https://fal.ai/pricing):
  - FLUX 2 $0.012/MP; FLUX 2 Flash $0.005/MP; FLUX.1 [dev] with LoRAs $0.035/MP; FLUX 3 Image Edit $0.048/image;
  - Seedream V4.5 $0.04/image; Seedream 5.0 Pro "$0.0675 per unit";
  - Nano Banana $0.0398, Nano Banana 2 $0.08, Nano Banana Pro $0.15.
- **Recraft API** [VENDOR] — [Recraft API pricing](https://www.recraft.ai/docs/api-reference/pricing):
  - raster: V4.1 $0.035; V4.1 Flash V2 $0.007; V4 Styles $0.035;
  - vector: $0.08;
  - style creation $0.005; style-reference surcharge $0.005 per request;
  - background removal $0.01; crisp upscale $0.004;
  - "You own the images you create with the API and can use them commercially, except to train AI models";
  - pixel art is not mentioned on the pricing page.
- **Midjourney**:
  - no official public API (a May 2026 source says limited rollout; an Aug 2026 source says none). Third-party wrappers are unofficial and risk the account [SNIPPET] — [Tech-Insider](https://tech-insider.org/how-to-use-midjourney-v8-2-2026/); [Unifically](https://unifically.com/blogs/midjourney-api);
  - plans: Basic $10, Standard $30, Pro $60, Mega $120 per month;
  - paid plans are commercial; the free trial is CC BY-NC; companies over $1M gross revenue need Pro or Mega;
  - Stealth mode (private generations) only on Pro/Mega; no copyright indemnity [SECONDARY, 19 Mar 2026] — [terms.law](https://terms.law/2026/01/15/midjourney-commercial-use-rights-complete-2026-guide/).
  - Whether V8.x supports Omni Reference is contested between sources [SNIPPET].

**"Pixel-looking" → true-grid converters (code, CLI)**
- **proper-pixel-art** (MIT; `pip install proper-pixel-art`; CLI `ppa in -o out -c <palette_size> -s <scale> --transparent`) — [GitHub](https://github.com/KennethJAllen/proper-pixel-art):
  - detects the grid (Canny edges, line clustering, pixel-width estimate) and maps each cell to its dominant colour;
  - handles video and GIF "with one grid and palette shared across frames to prevent flicker";
  - limits: works best on roughly grid-aligned input; round subjects are harder.
- **unfake.js** (MIT; Rust core; native CLI `unfake detect/snap/downscale/quantize`) — [GitHub](https://github.com/jenissimo/unfake.js).
- **Pixel Art XL LoRA** (SDXL; CreativeML OpenRAIL-M): "Downscale 8 times to get pixel perfect images", so raw outputs are not on a grid — [Hugging Face](https://huggingface.co/nerijs/pixel-art-xl).
- **Disk**: the SDXL base checkpoint `sd_xl_base_1.0.safetensors` is 6.94 GB — [Hugging Face](https://huggingface.co/stabilityai/stable-diffusion-xl-base-1.0/tree/main).

### Inferences
- **For the cat itself, Retro Diffusion or PixelLab is the only generative route that gives clean, editable sprites.** Output is a native-resolution PNG sheet with alpha, ready for Aseprite and the integer-scale pipeline in §1. General models are better suited to one-off concept art: feed the existing app-icon cat head as a reference, then snap to grid and hand-clean.
- **Best hybrid: draw the key pose, let AI help with in-betweens.** Draw or clean one master sprite by hand from the icon. Then use PixelLab's "Animate with text v3" (start plus optional end frame) or Retro Diffusion's "Subtle Motion"/"Custom Action" to propose frames, and correct them in Aseprite. This keeps the character on-model and keeps human authorship (§6).
- **Agent operation favours these two tools.** Both expose REST, MCP and free cost estimates, which suits command-line use. Midjourney cannot be automated legitimately.
- **Local generation is ruled out by disk.** ComfyUI with SDXL plus a pixel LoRA needs 7 GB or more and will not fit in 3 GB free. SD 1.5-class models are smaller, but no current pixel-art result for them was checked. Hosted APIs avoid the disk problem.

### Gaps
- PixelLab's subscription tiers, and whether API calls need a subscription, could not be confirmed (pricing page 404; terms URL 404).
- No independent same-prompt benchmark of Retro Diffusion vs PixelLab vs general models for a small cat sprite was found. Cinevva explicitly declines to name a winner.
- No 2026 per-image prices for GPT-Image-2.5/2.6 (token-based only), and no confirmed Ideogram, Seedream-direct or BFL-direct API prices.
- OpenAI's and Google's output-ownership terms were not re-read this session.
- Layer and Ludo terms were not read first-hand.

---

## 3. Generative video for a stylised pixel character (image-to-video, Dec 2026)

### Takeaway
No video model has a pixel mode. Kling's own guide (11 Jul 2026) says "There's no special pixel mode" and "big, fast motion smears the crisp edges". Video models suit slow ambient loops on backgrounds (window rain, lamp flicker, falling leaves), not a crisp, re-usable, transparent cat sprite.
- **Current line-up:**
  - Sora is gone: API shut down 24 Sep 2026.
  - Veo 3.1 Preview left the Gemini API on 22 Oct 2026, replaced by Gemini Omni Flash (`gemini-omni-1.2-flash`, 3–15 s). GA Veo 3.1 remains on Google's enterprise platform and on fal.
  - Hosted image-to-video prices run from about $0.005/s to $0.15/s (fal, Dec 2026).

### Cited Findings

**Status of the big names**
- **Sora**: OpenAI's deprecations page lists `sora-2` / `sora-2-pro` with shutdown "Sep 24, 2026", "No one-to-one replacement" [carried] — [OpenAI deprecations](https://developers.openai.com/api/docs/deprecations); [NPR, 25 Mar 2026](https://npr.org/2026/03/25/g-s1-115055/openai-pulls-the-plug-on-sora-the-viral-ai-video-app-that-sparked-deepfake-concerns). The OpenAI API pricing page fetched on 13 Dec 2026 lists no video-generation model — [OpenAI pricing](https://developers.openai.com/api/docs/pricing).
- **Veo / Gemini** — [Google AI Studio video docs](https://aistudio.google.com/docs/video):
  - Veo 3.1 Preview (`veo-3.1-generate-preview`, `-fast-`, `-lite-`) "was shut down" on 22 Oct 2026;
  - the replacement is Gemini Omni Flash `gemini-omni-1.2-flash`: "text prompts and reference images into 3 to 15 second videos with native audio", with multi-turn refinement;
  - GA Veo 3.1 models are on the Gemini Enterprise Agent Platform.
- **Gemini Omni 1.2 Flash pricing**: about $0.07/s at 720p, $0.023/s at 360p, $0.104/s at 1080p (upsampled), $0.209/s at 4K; "generally available … on the paid tier"; no free tier — [Google AI Studio pricing](https://aistudio.google.com/docs/pricing).
- **Genie 4** (`genie-4`) streams interactive 16:9 worlds; it is not a clip generator — [Google AI Studio video docs](https://aistudio.google.com/docs/video).

**Hosted image-to-video prices on fal (Dec 2026)** [VENDOR] — [fal pricing](https://fal.ai/pricing)

| Model | Price |
|---|---|
| Kling Video v3 (Pro/Standard), Kling O3 | $0.14/s |
| Kling v2.6, v2.5-turbo Pro | $0.07/s |
| Wan 3.0 / Wan 3.0 Prime | $0.05/s |
| MiniMax H3 Max / H3 Max Turbo | $0.05/s / $0.025/s |
| Veo 3.1 Fast | $0.15/s |
| Grok Imagine Video / 1.5 | $0.05/s / $0.01/s |
| PixVerse V6 | $0.005/s |
| FLUX 3 Max i2v | $0.085/s |
| Seedance 2.5 / 2.0 Fast / 2.0 Mini | $0.0214 / $0.0112 / $0.007 per 1,000 tokens |

**Other vendors**
- **Kling 4.0** (released 15 Oct 2026): 3–30 s; up to 10 keyframes; reference "elements"; about $0.235/s at 1080p via a reseller [carried, SECONDARY] — [The Decoder](https://the-decoder.com/kling-ai-drops-version-4-0-with-stereo-audio-multilingual-lip-sync-and-a-lighter-flash-variant/); [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/).
- **Seedance 2.5**:
  - 4–30 s; up to 50 multimodal references "including … style references" [carried] — [TNW, 23 Jun 2026](https://thenextweb.com/news/bytedance-seedance-2-5-ai-video-4k-30-seconds);
  - the Seedance 2.0 rollout had "C2PA watermarks, and copyrighted character detection in place" (same TNW article);
  - **Pika** now sells Seedance 2.5 [VENDOR, updated 28 Oct 2026] — [Pika pricing](https://pika.art/pricing):
    - a 5 s 720p clip is "about 116 credits, around $1.93 on Starter" ($10/mo for 600 credits);
    - paid plans include a commercial licence and no watermark;
    - API availability not stated.
- **Luma** (Ray3.2 / Ray3.14) [VENDOR] — [Luma pricing](https://lumalabs.ai/pricing):
  - credits per clip: 100 for 5 s at 720p; 400 for 5 s at 1080p;
  - plans: Plus $30/mo for 10,000 credits, with "Commercial use"; Pro $90; Ultra $300;
  - clips 5–10 s, with Extend in 5 s segments;
  - no loop feature or API pricing shown on the page.
- **Runway**: Standard $15/mo (625 credits); Gen-4.5 12 credits/s; "No watermarks" from Standard [carried] — [Runway pricing](https://runway.com/pricing).
- **Wan 3.0**: API only, no open weights; Wan 2.2 is the last Apache-2.0 open release [carried, SECONDARY] — [WaveSpeed](https://wavespeed.ai/blog/posts/ai-video-generation-models-2026/).
- **MiniMax H3**: open weights, but the licence needs a separate application for the EU [carried, SECONDARY] — same source.

**Pixel-art behaviour**
- Kling's guide "Animate pixel art" (11 Jul 2026) [VENDOR] — [kling.ai](https://kling.ai/topics/animate-pixel-art-ai):
  - uses "Kling's normal image-to-video" ("There's no special pixel mode");
  - "Ask for small, repeatable movements" (flickering lanterns, drifting fireflies, idle bobs, falling leaves);
  - "Big, fast motion smears the crisp edges that make pixel art read as pixel art";
  - loops: prompt for "subtle, continuous ambient motion with nothing that ends in a very different pose", then "trim or crossfade the ends in a video editor";
  - its demo is "Four real, unedited seconds".
- Kling's Motion Brush can animate up to six elements while a Static Brush keeps the background fixed [SNIPPET] — [kling.ai](https://kling.ai/quickstart/image-to-video-guide).
- No independent 2026 test of video models on true pixel art was found. A search found only general image-to-video comparisons and vendor template pages, e.g. Magic Hour pixel templates on Kling 2.5/3.0 and Seedance 1.5, and Dreamina's pixel generator on Seedance 2.0 [SNIPPET] — [Magic Hour](https://magichour.ai/templates/details/cmpkvmdps03144s0zahczxk0y-16-bit-anime-pixel-world); [Dreamina](https://dreamina.capcut.com/create/pixel-ai-video-generator).
- **Post-fix**: proper-pixel-art's `pixelate_video()` snaps video frames to one shared grid and palette "to prevent flicker" — [GitHub](https://github.com/KennethJAllen/proper-pixel-art).

### Inferences
- **Why video models fail on a crisp sprite:**
  - they generate at 720p/1080p on a continuous canvas at 24 fps, so the character's art-pixels drift off-grid, blur and "boil" between frames;
  - pixel art is usually animated at 8–12 fps on a fixed grid;
  - output is opaque MP4 (no alpha), so a generated clip cannot be overlaid cleanly on a screen recording;
  - re-snapping with proper-pixel-art helps, but frame-to-frame jitter of edges is likely.
  - This is reasoning from the sources above, not a tested result.
- **Where video models fit:**
  - slow ambient background loops for slideshows, generated from a hand-made or RD-generated still: rain on a window, a steaming mug, snow, a desk lamp;
  - possibly a one-off "cinematic" skit where smearing is acceptable.
- **Cost:**
  - background loops: a 5 s loop costs about $0.25 (Wan 3.0), $0.35 (Gemini Omni 720p), $0.70 (Kling v3) or $1.93 (Seedance 2.5 via Pika); with ×3–5 re-rolls, $1–10 per usable loop;
  - the cat: a code-animated sprite costs nothing per video.
- **Labelling cost.** A fully generated video clip used as an ad is "completely AI-generated" under TikTok's ad wording (§7). A code-animated sprite is not.

### Gaps
- No independent, dated test of Kling 4.0, Seedance 2.5, Wan 3.0, Gemini Omni Flash or Luma Ray3.x on pixel-art inputs.
- Clip-length limits for Kling v3 on fal, and Gemini Omni Flash's 9:16 support, were not confirmed. The Google video page mentions only 16:9 for Genie 4.
- Commercial terms of Kling, Wan (Alibaba) and MiniMax for paid API output were not read this session.
- No source on native loop or first/last-frame features for Luma Ray3.x or Gemini Omni Flash. PixelLab's start/end-frame option is the only confirmed "loop by construction" feature found.

---

## 4. Keeping one character identical across dozens of videos

### Takeaway
The only method that guarantees identity is a fixed, hand-checked sprite sheet replayed by code. Every generative method (reference images, style training, character endpoints, video references) only approximates, and vendors themselves warn about it. Generation should happen once, upstream, and the approved frames should then be frozen as the canonical asset.

### Cited Findings
- **OpenAI**: its own guide warns GPT Image models "may occasionally struggle to maintain visual consistency for recurring characters or brand elements across multiple generations" [VENDOR] — [OpenAI image guide](https://developers.openai.com/api/docs/guides/image-generation).
- **Cinevva**: "Don't promise character consistency from a seed alone" — [Cinevva, 8 Nov 2026](https://app.cinevva.com/guides/ai-pixel-art-generators).
- **Retro Diffusion** [VENDOR] — [retrodiffusion.ai](https://www.retrodiffusion.ai/):
  - up to 9 reference images (RD Core/Pro); "My Styles" style training at $0.18/image;
  - palette locking "keeps a whole set visually consistent";
  - on Replicate, rd-animation's image references "are not used as direct initial images", but each style is meant "to keep positioning and action consistent" — [Replicate](https://replicate.com/retro-diffusion/rd-animation).
- **PixelLab** [VENDOR] — [PixelLab API](https://pixellab.ai/pixellab-api):
  - persistent "characters" with states and per-direction animations;
  - skeleton v3 "draws every frame from one reference image";
  - text-animation v3 takes a start frame and an optional end frame;
  - Pro Flash can "reuse a saved or uploaded first direction without charging for it again".
- **Scenario**: character models need 5–15 images and style models 10–30, at 1024×1024; training takes about 30 min to a few hours; Pro plan ($45/mo) and up [VENDOR] — [Scenario pricing](https://www.scenario.com/pricing).
- **fal FLUX LoRA fast training**: "$2 per training run" scaling linearly with steps; "at least 4 images" [VENDOR] — [fal](https://fal.ai/models/fal-ai/flux-lora-fast-training).
- **Video references**:
  - Kling 4.0 up to 7 "elements" and Seedance 2.5 up to 50 references [carried];
  - Gemini Omni Flash "maintains character and object consistency across edits" [SECONDARY, launch post] — [WaveSpeed](https://wavespeed.ai/blog/ai-models/nano-banana-2-lite-gemini-omni-flash-launch/).
- **One palette per animation**: proper-pixel-art uses one grid and palette across frames — [GitHub](https://github.com/KennethJAllen/proper-pixel-art).

### Inferences
- **Practical rule: generate once, freeze, then animate by code.**
  - A "bible" of the cat: master sprite at native size, fixed palette (.gpl/.ase), per-animation tags in one .aseprite file, and the integer scale per placement.
  - Every video reuses these files, so identity across 50 videos costs nothing.
- **What breaks with generation:**
  - palette drift: new shades appear, fixable with palette lock or Aseprite `--palette`;
  - size and proportion drift: the head-to-body ratio changes;
  - feature drift: ear shape, eye spacing, whisker count, tail thickness;
  - off-grid pixels and anti-aliasing;
  - on video models, also smearing and morphing mid-clip.
  - These are reasoned from the vendor caveats above, not measured.
- **Use the icon as the source of truth.** The cat head in the app icon is already the brand mark. Drawing the body sprite to match it by hand, with AI only as a sketch aid, gives the strongest consistency and the strongest rights position (§6).
- **When generation is worth it.** A LoRA or style model ($2 on fal; Scenario Pro $45/mo) is only worth it if many new poses or scenes are needed later, e.g. skits. For 8–12 fixed animations it is overkill.

### Gaps
- No quantitative study of identity drift across generations for any 2026 tool was found.
- PixelLab's character-consistency quality and Retro Diffusion's reference-image fidelity have no independent reviews in the sources reached.

---

## 5. Backgrounds and calm illustrations without people (desk, notebook, window, seasons)

### Takeaway
Three routes exist for calm, people-free backgrounds.
- **Pixel-art backgrounds matching the cat:** Retro Diffusion's RD Core can output any aspect ratio up to 512 px per side. That allows a native 270×480 canvas, exactly 1080×1920 at ×4. Its "My Styles", palette lock and 9 reference images hold a series together, at $0.10–0.18 per image.
- **Soft illustrated (non-pixel) backgrounds:** Recraft (styles API, $0.035 plus $0.005 per style reference), GPT Image 2.x (portrait 1024×1536; custom multiples of 16) or Nano Banana 2.1/3 ($0.034 per 1K image). Expect labelling metadata from OpenAI and Google (§7).
- **Stock:** Kenney is CC0 but mostly game tiles. itch.io cozy packs vary by licence and rarely address advertising.

### Cited Findings
- **Retro Diffusion** [VENDOR] — [retrodiffusion.ai](https://www.retrodiffusion.ai/):
  - RD Core: "up to 512 px per side, any aspect ratio", 16 styles, 9 references, $0.10;
  - scenes up to 384×384 depending on style;
  - tilesets from $0.06; Seam Tiling $0.12; Outpainting $0.12; "My Styles" $0.18.
- **PixelLab** [VENDOR] — [PixelLab API](https://pixellab.ai/pixellab-api): Pixen up to 512×512 ($0.007–0.017); Create S-XL (Pro) 16–512 px with style images ($0.08–0.15); tilesets, map objects ($0.0099 each), isometric tiles.
- **OpenAI** — [OpenAI image guide](https://developers.openai.com/api/docs/guides/image-generation):
  - portrait `1024x1536`; custom sizes in multiples of 16, aspect 1:3–3:1;
  - "can still struggle with precise text placement and clarity".
- **Recraft** — [Recraft API pricing](https://www.recraft.ai/docs/api-reference/pricing): V4 Styles $0.035 raster; style creation $0.005; crisp upscale $0.004; creative upscale $0.25.
- **Google** — [Google AI Studio pricing](https://aistudio.google.com/docs/pricing): Nano Banana 3 / 2.1 at $0.0336 (1K) and $0.0504 (2K).
- **fal** — [fal pricing](https://fal.ai/pricing): Seedream V4.5 $0.04/image; FLUX 2 $0.012/MP.
- **Stock and asset licences:**
  - **Kenney**: "all game assets on the asset pages are public domain licensed (CC0)"; "free to use them, even in commercial projects"; "Attribution is not required"; don't use the Kenney logo separately — [Kenney support](https://kenney.nl/support).
  - **itch.io examples**: CC0 (luizmelo), CC BY 4.0 (bragorn) and custom licences (pixelmia: no redistribution, no NFT). None of the three mentions advertising explicitly — [luizmelo](https://luizmelo.itch.io/pet-cat-pack); [bragorn](https://bragorn.itch.io/pixel-cat-animation-set); [pixelmia](https://pixelmia.itch.io/pixel-cats-collection).
  - **itch.io AI tags**: all three cat-pack pages carry a "No generative AI was used" tag (same sources), so asset buyers can filter on provenance.
  - **OpenGameArt**: the FAQ page returned 403 (not read).

### Inferences
- **Recommended native size: 270×480 at ×4.**
  - It scales exactly to 1080×1920 and leaves room for a ×4 cat of 32–48 px.
  - Use ×8 (135×240) for a chunkier, more "icon-like" look. Don't mix the two in one frame.
- **Series consistency for backgrounds:**
  - one fixed palette derived from the app's colour themes, enforced with RD palette lock or Aseprite `--palette`;
  - one trained style or 3–9 reference images;
  - a fixed prompt skeleton: "[scene], no people, no text, no letters, soft light, [season]";
  - store the seed and prompt per asset.
- **Text-free output:**
  - general models still struggle with text, and stray letters are a known failure;
  - generate at the target pixel size, reject any frame with glyphs, and keep all on-screen text in code (the app's pixel font).
- **Upscaling:**
  - pixel art: only integer nearest-neighbour (Aseprite `--scale`, ffmpeg point sampling);
  - soft illustrations: Recraft crisp upscale at $0.004 or simply generating at 2K.
- **Hand-made alternative.** Simple cozy backgrounds (desk edge, dotted notebook, window with a seasonal tree) are mostly flat shapes. At 135×240 they can be built by script from rectangles and a palette, the same way the app's dotted notebook already is.
- **CC BY assets in ads.** Attribution must be given where the ad allows (caption or description); that is awkward in paid placements, so CC0 is simpler.
- **Advertising use of itch.io packs.** "Commercial projects" wording plausibly covers ads, but it is not explicit; ask the author before using a pack in paid ads.

### Gaps
- No 2026 comparison of style consistency across a series of illustrated backgrounds for any model.
- Nano Banana's 9:16 aspect support was not confirmed on a Google page this session.
- OpenGameArt licence guidance was not read (403). No cozy-background pack licences beyond the three cat packs were checked.

---

## 6. Rights and terms: ownership, protection of an AI-assisted mascot, resemblance and training disputes

### Takeaway
**US: copyright needs a human author.** The Supreme Court declined *Thaler v. Perlmutter* (cert denied 2 Mar 2026), so purely AI-generated images cannot be registered, while human selection, arrangement and modification can be protected.
- **EU:** the key CJEU case (*Like Company v Google*, C-250/25) had only an Advocate General opinion (3 Nov 2026); judgment pending.
- **Trade marks:** they do not depend on human authorship (WIPO), so the cat head can be protected as a trade mark either way.
- **Tool terms:** most pixel tools grant ownership or commercial use on paid plans but forbid using outputs to train models, and none of those checked offers IP indemnity.
- **Safest position:** a mascot drawn or substantially hand-edited by the developer from his own icon.

### Cited Findings
- **US**:
  - the Supreme Court denied certiorari in *Thaler v. Perlmutter* (No. 25-449) on **2 Mar 2026**. "works created solely by AI are not eligible for registration under the current rules"; protection requires that "a human exercises ultimate creative control" — [Morgan Lewis, Mar 2026](https://www.morganlewis.com/pubs/2026/03/us-supreme-court-declines-to-consider-whether-ai-alone-can-create-copyrighted-works);
  - the firm advises keeping prompts and documenting the timing and scope of AI use;
  - *Allen v. Perlmutter* (D. Colo., filed 26 Sep 2024) is pending on how much prompting or post-editing suffices (same source);
  - the Copyright Office requires disclosure of AI-generated portions, and human modifications can make AI-assisted material eligible [SNIPPET] — [PC Gamer](https://www.pcgamer.com/software/ai/ai-generated-images-still-cant-be-copyrighted-as-us-supreme-court-declines-to-hear-case/).
- **EU / CJEU**:
  - *Like Company v Google Ireland* (C-250/25): first CJEU hearing on generative AI and copyright on 10 Mar 2026; AG Szpunar's opinion delivered **3 Nov 2026**; "The judgment of the CJEU is pending" [SNIPPET] — [CMS case tracker](https://cms.law/en/int/publication/artificial-intelligence-and-copyright-case-tracker/hungary-like-company-v-google-ireland-limited-3-november-2026);
  - summaries say the AG considers the text-and-data-mining exception in principle applicable to training, and applies the usual copying-plus-recognisability test to outputs [SNIPPET, SECONDARY];
  - sources disagree on whether the referring court is Hungarian or Slovak.
- **National cases listed by CMS without detail**: Czech Republic, *S. Š. v TAUBEL LEGAL* (11 Oct 2023: authorship of an AI image where the author must be a "natural person"); Germany, "Anonymous creator of AI-generated logos v Anonymous user of the claimant's logos" (13 Feb 2026); China, *Li v Liu* (27 Nov 2023) — [CMS tracker](https://cms.law/en/int/publication/artificial-intelligence-and-copyright-case-tracker). Outcomes were not shown on the page fetched.
- **Trade marks vs copyright (WIPO factsheet, 2024)**:
  - ownership uncertainty "may not be an issue for some IP rights, like trademarks, but there is widespread concern for copyright";
  - mitigations: "involving human creativity in modifying or creating new versions of the outputs", "Document the role of humans", review tool terms on who owns outputs;
  - "Advise against prompts referencing third-party business names, trademarks, copyright works, or specific authors/artists";
  - check outputs for infringement before use — [WIPO, Generative AI: Navigating IP](https://www.wipo.int/export/sites/www/about-ip/en/frontier_technologies/pdf/generative-ai-factsheet.pdf).
- **Resemblance and output litigation**:
  - Disney and Universal v. Midjourney (C.D. Cal., filed 11 Jun 2025, "unauthorized images of copyrighted characters"; DreamWorks joined); early stage, no trial date as of Mar 2026 [SECONDARY] — [terms.law](https://terms.law/2026/01/15/midjourney-commercial-use-rights-complete-2026-guide/);
  - ByteDance shipped Seedance 2.0 with "copyrighted character detection" — [TNW](https://thenextweb.com/news/bytedance-seedance-2-5-ai-video-4k-30-seconds);
  - Getty v Stability AI (UK): CMS headlines "Getty unsuccessful in secondary copyright infringement claim" and "Getty's narrow win in trade mark infringement claim"; GEMA v OpenAI (Germany, 11 Nov 2025) listed — [CMS tracker](https://cms.law/en/int/publication/artificial-intelligence-and-copyright-case-tracker).
- **Tool terms checked:**

  | Tool | Ownership / commercial use | Restriction | Indemnity |
  |---|---|---|---|
  | Retro Diffusion | "You own your outputs", personal and commercial ([site](https://www.retrodiffusion.ai/)) | — | none stated |
  | PixelLab | commercial use allowed ([FAQ](https://www.pixellab.ai/docs/faq)) | no training new models | none stated |
  | Recraft API | "You own the images … can use them commercially" ([pricing](https://www.recraft.ai/docs/api-reference/pricing)) | not to train AI models; the free Studio plan differs | none stated |
  | Scenario | paid plans own outputs, commercial licence; free = personal/evaluation ([pricing](https://www.scenario.com/pricing)) | — | none stated |
  | Midjourney | "own all Assets … to the fullest extent possible under applicable law"; paid plans commercial; >$1M revenue needs Pro/Mega ([terms.law](https://terms.law/2026/01/15/midjourney-commercial-use-rights-complete-2026-guide/)) | default public gallery except Pro/Mega stealth | **no IP indemnity** |
  | Leonardo (free) | nonexclusive commercial licence; Leonardo retains rights ([Cinevva](https://app.cinevva.com/guides/ai-pixel-art-generators)) | creations public | — |
  | Ludo / God Mode AI / Sprite-AI / Sprixen | commercial licence on paid plans (Cinevva; [God Mode AI](https://www.godmodeai.co/)) | Ludo watermarks never-paid low-credit accounts | — |
  | Pika (Starter+), Luma (Plus+) | commercial licence ([Pika](https://pika.art/pricing); [Luma](https://lumalabs.ai/pricing)) | — | — |
  | Aseprite | EULA silent on the art you make ([EULA](https://github.com/aseprite/aseprite/blob/main/EULA.txt)) | — | — |

### Inferences
- **Rights position by route:**
  - **Hand-drawn or code-animated from the developer's own icon:** full copyright for the developer, and the cat head can be filed as a figurative trade mark (EUIPO/INPI) if distinctive.
  - **Once-generated, then hand-edited:** protection likely covers the human edits, selection and arrangement. Keep the prompt, the raw output and the edited layers as evidence (Morgan Lewis and WIPO both advise documenting).
  - **Purely generated sprites or video:** usable under the tool's licence but probably unprotectable by copyright in the US. In the EU and France this is likely too, but unconfirmed. Anyone could then copy the frames, though the trade mark still protects the brand use.
- **Resemblance risk** is mostly a prompt-hygiene issue for a generic cat. Don't name Hello Kitty, Pusheen, Neko Atsume or any game cat. Start from the existing icon, and check the output against well-known cat mascots before adoption.
- **Training disputes:**
  - they mainly expose providers, not small users, but no tool here indemnifies;
  - the CJEU judgment in C-250/25 may land in 2027 and could shift EU training legality;
  - a hand-made mascot is insulated from all of this.
- **"No training" clauses:** PixelLab and Recraft forbid using outputs to train AI models. This matters if a LoRA is later trained on the mascot: train only on hand-made frames, or check terms first.

### Gaps
- **France**: no 2026 French court decision or INPI/CPI guidance on AI-generated images or logos was retrieved. The usual originality test (a human author's "empreinte de la personnalité") is believed to exclude purely machine output, but no source was read this session.
- The outcomes of the German AI-logo case (13 Feb 2026) and the Czech case were not available from the page fetched.
- The status of Disney/Universal v. Midjourney after Mar 2026, and of Warner Bros v. Midjourney, was not confirmed.
- No EUIPO or INPI guidance on registering AI-generated figurative marks was read. WIPO's general statement is the only source.
- OpenAI, Google, Kling, Alibaba and ByteDance output-ownership clauses were not re-read.

---

## 7. Labelling consequences, tool by tool

### Takeaway
**A non-realistic pixel cat needs no AI label in organic posts or under French/EU rules.** This covers a hand-drawn or code-animated cat and a once-generated-then-edited one: YouTube exempts "clearly unrealistic or animated content", TikTok's organic rule targets "realistic-looking scenes or people", and the ARPP exempts "personnages ou animaux fantastiques" and "univers graphiques … non réalistes".
- **Two exceptions:**
  1. **TikTok non-Spark ads:** a video that is "completely AI-generated" (e.g. a fully generated pixel skit) must be declared, realistic or not.
  2. **Auto-labels from metadata:** files from C2PA-signing generators (OpenAI, Google, Runway, Luma, Stability API, Scenario, LTX, Runware, Magnific) can trigger automatic "AI" labels on Meta, TikTok, YouTube and Pinterest if the metadata survives.
- **Compositing usually drops the C2PA metadata.** A sprite or background composited into an ffmpeg-rendered video normally loses it, though invisible watermarks (SynthID) may partly survive.

### Cited Findings

**Which generators sign C2PA (official C2PA conforming-products list, downloaded 13 Dec 2026, last modified 12 Dec 2026)** — [C2PA list (JSON)](https://github.com/c2pa-org/conformance-public/blob/main/conforming-products/conforming-products-list.json); [Conformance Explorer](https://spec.c2pa.org/conformance-explorer/)

| Vendor | Conformant product (date) | Signs |
|---|---|---|
| OpenAI | "OpenAI Media Service" (28 Jan 2026) | image, video, audio, docs |
| Google | "Google Media Processing Services" (many entries 2025–Dec 2026), Google Flow, YouTube Create, Pixel Studio and others | image, video, audio |
| Runway | "Runway" (15 Sep 2026) | PNG/GIF images, MP4/MOV video |
| Luma AI | "Luma" (8 Oct 2026) | image, video, audio |
| Stability AI | "Brand Studio, Stable Audio and Developer Platform API" (26 Aug 2026) | image, video, audio |
| Scenario | "Scenario" (17 Nov 2026) | image incl. SVG/GIF, video |
| Lightricks | "LTX" (6 Nov 2026) | video |
| HeyGen | "HeyGen" (12 Oct 2026) | video |
| Runware | "Runware" (4 Dec 2026) | image, video |
| Magnific AI | "Magnific AI Suite" (4 Dec 2026) | image, video |
| Meshy, Mistral AI | Nov 2026 | image (+ video for Meshy) |

- **Not on the list** (13 Dec 2026): ByteDance/Seedance, Kuaishou/Kling, Alibaba/Wan, MiniMax, Midjourney, Black Forest Labs, Recraft, Ideogram, PixelLab, Retro Diffusion, fal, Replicate and Adobe Firefly (Adobe lists only Experience Manager and its Inspect validator). The list covers formal conformance, not every product that writes C2PA metadata: TNW reported Seedance 2.0 shipped with "C2PA watermarks" — [TNW](https://thenextweb.com/news/bytedance-seedance-2-5-ai-video-4k-30-seconds).
- **OpenAI** — [OpenAI Help](https://help.openai.com/en/articles/8912793-c2pa-in-chatgpt-images):
  - "Images generated with ChatGPT or the OpenAI API include both signals": Content Credentials and SynthID;
  - Content Credentials "can be lost through everyday actions, such as taking a screenshot or converting a file";
  - SynthID is "designed to withstand common changes", but "heavy cropping, file compression, or format conversion" can make it undetectable.
- **Google**: Nano Banana 2 Lite and Gemini Omni Flash apply C2PA and SynthID by default, with no API switch [SECONDARY] — [WaveSpeed](https://wavespeed.ai/blog/ai-models/nano-banana-2-lite-gemini-omni-flash-launch/).

**Platform rules (refined from the earlier study) [carried]**
- **TikTok ads**:
  - the Ads Manager toggle is required when an ad "Is not a Spark ad" and its content "is either completely AI-generated or significantly modified by AI" — [TikTok Ads help](https://ads.tiktok.com/resources/help/article/add-disclaimers-to-ads?lang=en);
  - the ads policy covers "images, video, or audio that are completely AI-generated" and real footage altered "substantially with AI";
  - "If you are uncertain … it's best to use caution and label it accordingly" — [TikTok Ads policy](https://ads.tiktok.com/help/article/tiktok-ads-policy-misleading-and-false-content).
- **TikTok organic** — [Community Guidelines](https://www.tiktok.com/community-guidelines/en/integrity-authenticity); [TikTok newsroom](https://newsroom.tiktok.com/advancing-ai-transparency-and-literacy):
  - label AI content "that shows realistic-looking scenes or people";
  - auto-labels content carrying C2PA since May 2024.
- **Meta**:
  - since 1 Jun 2026 it detects ads made with third-party AI tools "through industry-standard signals" — [Meta newsroom](https://about.fb.com/news/2025/02/gen-ai-transparency-metas-ads-products/);
  - organic users must disclose "photorealistic video or realistic-sounding audio"; detection uses C2PA/IPTC and invisible watermarks — [Meta newsroom](https://about.fb.com/news/2024/02/labeling-ai-generated-images-on-facebook-instagram-and-threads/).
- **YouTube**: disclosure for realistic content; none for "clearly unrealistic or animated content"; YouTube labels C2PA content itself — [YouTube Help](https://support.google.com/youtube/answer/14328491?hl=en).
- **Pinterest**: labels from metadata and owner declarations — [Pinterest Help](https://help.pinterest.com/en/article/gen-ai-labels).

**Law and self-regulation [carried]**
- **ARPP practical sheet (3 Aug 2026)** — [ARPP](https://www.arpp.org/wp-content/uploads/2026/08/030826-FICHE-PRATIQUE-ETIQUETAGE-IA-VF.pdf):
  - "Le recours à l'intelligence artificielle n'emporte pas, en lui-même, d'obligation d'information";
  - label when content "est susceptible d'être perçu comme authentique ou véridique";
  - no label for "personnages ou animaux fantastiques" or "Univers graphiques ou illustratifs non réalistes";
  - no artistic exception for advertising.
- **EU AI Act Art. 50** — [Commission FAQ](https://digital-strategy.ec.europa.eu/en/faqs/transparency-obligations-under-article-50-ai-act):
  - deep fake = content that "resembles existing persons, objects, places, entities or events and would falsely appear … authentic";
  - deployers' duty applies since 2 Aug 2026;
  - providers' machine-readable marking (50(2)) applies to systems already on the market from **2 Dec 2026**, so more generators serving the EU are now marking output;
  - clearly fantastical content falls outside the deep-fake definition per the draft guidelines [SECONDARY] — [artificialintelligenceact.eu](https://artificialintelligenceact.eu/transparency-rules-article-50/).

### Inferences
- **Verdict per production route:**

| Route | Organic TikTok / Reels / Shorts / Pinterest | TikTok non-Spark ad toggle | Meta ads | EU Art. 50 / ARPP |
|---|---|---|---|---|
| Hand-drawn sprite, code-animated over real screen recording | No label | Not needed (no AI) | Nothing to detect | Not concerned |
| Sprite generated once (RD/PixelLab), hand-cleaned, then code-animated over real footage | No label needed (non-realistic). These two tools are not C2PA signers, so auto-labels are unlikely | Arguably not "completely AI-generated" nor footage "substantially altered with AI". Grey zone; TikTok says label if uncertain | Auto-label unlikely without signals | No label: fantastical animal, non-realistic style |
| Background generated by OpenAI/Google/Runway/Luma, composited into the video | No label needed (non-realistic), but an auto-label is possible if C2PA survives (it usually won't after re-encoding) or if SynthID is detected | Probably not "completely AI-generated" when the core is real app footage. Grey zone if the background dominates | May auto-label via "industry-standard signals" | No label if stylised |
| Fully generated pixel skit (image-to-video), used as an ad | No label for organic non-realistic content (TikTok/YouTube) | **Required**: "completely AI-generated" | Likely auto-labelled if from a C2PA signer | No label under ARPP if clearly fantastical |

- **Don't strip provenance to dodge a label.** For non-realistic content no label is legally or contractually required on most surfaces, so there is little to gain. Simply re-encoding the final video (which drops C2PA from the inputs) is normal production, not evasion.
- **TikTok's ad toggle is the one rule not limited to realism.** Keep the cat code-animated, and the bulk of each ad real app footage, so the toggle is not triggered. Voluntary disclosure on fully generated skits costs little, given the audience data in §8.
- **Pixel-art processing probably defeats invisible watermarks.** Downscaling to native resolution, palette quantisation and grid snapping are far heavier transforms than those SynthID is designed for. This is not verified; do not rely on it either way.

### Gaps
- Kling's, Seedance 2.5's, Wan's and Midjourney's current metadata or watermark practices were not confirmed from vendor pages.
- Meta's Business Help Center page on AI info for ads was not readable (as in the earlier study). Whether Meta treats a small AI-generated element in a real-footage ad as "AI-edited" is unknown.
- No platform text addresses "an AI-generated sprite composited into real footage" directly. The grey-zone readings above are interpretation.
- Whether TikTok's or Meta's classifiers flag stylised pixel art without metadata is unknown.

---

## 8. Audience side: reactions to AI-generated stylised mascots vs hand-made

### Takeaway
No study isolates AI-generated cartoon or pixel mascots, but the indirect evidence is consistent.
- **Surveys:** audiences dislike AI in ads overall, yet accept stylised, humorous or storytelling uses more than realistic ones.
- **Gaming and indie communities (2025–2026):** these communities, which overlap with pixel art, punish discovered gen-AI art. Cases include revoked awards, apologies with asset replacement, and false accusations that hurt even human-made work.
- **"No generative AI was used" as a label:** it is now an explicit marketplace tag on itch.io asset pages.
- **Implication for a cozy, hand-made-feeling brand:** a visibly hand-made, code-animated cat is the low-risk choice. Keeping process evidence (layers, timelapses) is useful insurance.

### Cited Findings
- **YouGov UK (Jul 2026)** [carried] — [YouGov](https://yougov.com/en-gb/articles/55180-half-of-britons-have-seen-ai-generated-actors-in-ads-and-they-dont-like-them):
  - 78% would trust a brand less for using AI actors (83% of 18–34s);
  - acceptance by use: humour 45%, background characters 44%, entertainment/storytelling 38%, product demos 23%, health claims 6%.
  - This is about AI *actors*, not cartoon mascots.
- **Indie mascot experiment** [carried]: a solo indie app introduced with two AI-illustrated mascots got 3,590 views and 0 day-2 returns in a month. The author blames retention more than the mascots — [HackerNoon](https://hackernoon.com/i-gave-my-indie-app-two-ai-spokespersons-3590-views-later-nobody-came-back).
- **Games: discovered AI art punished**:
  - *Clair Obscur: Expedition 33* lost its Indie Game Awards nominations (Dec 2025) after the developer confirmed gen-AI use in production. Reportedly these were placeholder textures briefly present at launch; the studio then said "everything will be made by humans" [SNIPPET] — [Push Square, Dec 2025](https://www.pushsquare.com/news/2025/12/everything-will-be-made-by-humans-expedition-33-dev-says-no-more-ai-after-post-awards-heat); [Windows Central](https://www.windowscentral.com/gaming/the-indie-game-awards-disqualifies-expedition-33-for-ai-usage).
  - *1666: Amsterdam* (Panache Digital Games): players found gen-AI "in-game portraits and external marketing assets" in the Steam prologue. The studio apologised on 9 Jun 2026 and promised "Human made versions" — [Kotaku, 11 Jun 2026](https://kotaku.com/1666-amsterdam-apology-ai-assets-panache-genai-2000705525).
  - Strategy publisher Hooded Horse keeps a strict ban on gen-AI art [SNIPPET] — [Kotaku](https://kotaku.com/hooded-horse-gen-ai-art-ban-4x-strategy-steam-2000658179). A survey found 64% of game workers think gen-AI harms creativity [SNIPPET, survey not opened].
- **Marketing materials scrutinised too**: the "Games Without AI" Steam event (25 Nov–6 Dec 2026) was attacked by indie creators and PR firms because its organiser had used AI images (via Canva) for newsletter covers; co-organisers distanced themselves — [Kotaku, 7 Dec 2026](https://kotaku.com/games-without-ai-co-organizers-steam-event-pirate-pr-canva-2001005493).
- **False accusations**:
  - Crime Scene Cleaner (President Studio, Apr 2026) got negative Steam reviews accusing it of AI assets, including a human-made logo. It replaced some purchased assets and posted a policy statement, which "seems to have quelled much of the backlash". Lesson: "Being honest and proactive is really the only weapon that human creators have left" — [Plagiarism Today, 7 Apr 2026](https://www.plagiarismtoday.com/2026/04/07/game-developer-falsely-accused-of-using-ai/).
  - Creative Bloq (2 Feb 2026): "Indie devs need to be ready to defend their work". It reports a small team refused press coverage over "AI slop" accusations against non-AI trailers [SNIPPET for the latter] — [Creative Bloq](https://www.creativebloq.com/3d/video-game-design/how-should-game-developers-respond-to-ai-art-accusations).
- **Marketplace signal**: itch.io cat-pack pages display "No generative AI was used" — [luizmelo](https://luizmelo.itch.io/pet-cat-pack); [pixelmia](https://pixelmia.itch.io/pixel-cats-collection). Steam requires developers to disclose AI use, per PixelLab's FAQ — [PixelLab FAQ](https://www.pixellab.ai/docs/faq).

### Inferences
- **Pixel-art fans and gamers are the likeliest to notice.** The audience most attuned to pixel art overlaps with the communities that react most strongly to discovered AI art. A cozy brand selling "hand-made notebook" feelings has more to lose from an "AI slop" comment thread than from slightly simpler animation.
- **Keep process evidence.** The .aseprite files, a short timelapse of drawing the cat, and dated commits are proof if accused. A behind-the-scenes "drawing the mascot" post is itself plausible organic content.
- **AI on backgrounds draws less scrutiny than AI on the mascot.** Discovered AI on the face of the brand (the mascot) is likely judged more harshly than on incidental background art. The YouGov acceptance pattern points the same way: background 44% vs product demos 23%. This analogy is drawn from survey data on actors, not mascots.

### Gaps
- No survey or experiment specifically compares AI-generated vs hand-made cartoon or pixel mascots in ads.
- The rules of pixel-art and bullet-journal communities (e.g. r/PixelArt, r/bulletjournal) could not be read: reddit was unreachable from this environment. Their stance on AI art and on app self-promotion is therefore unconfirmed.
- The 64% game-worker figure and the Hooded Horse policy were seen only in search snippets.

---

## 9. Time and cost for a non-artist to get a usable 8–12 animation set

### Takeaway
Cash cost is small on every route; the real difference is time and risk.
- **Hand or code route:** about $0–20 in software and roughly 15–30 hours of a non-artist's time (an estimate, not a sourced figure). It gives the best consistency, rights and audience fit.
- **Dedicated pixel AI (PixelLab or Retro Diffusion) plus hand clean-up:** about $5–15 in API calls and a few hours of clean-up. This is the fastest route to a good set.
- **Video-model route:** cheap per clip ($0.25–2 per 5 s) but does not give re-usable, transparent, on-grid frames. It suits background loops only.

### Cited Findings
- **Software prices**: Aseprite about $19.99 one-time [SECONDARY] — [Steambase](https://steambase.io/games/aseprite/price). Pixelorama, LibreSprite (GPL-2.0) and Piskel are free — [Pixelorama](https://pixelorama.org/user_manual/cli/); [LibreSprite](https://github.com/LibreSprite/LibreSprite); [Cinevva](https://app.cinevva.com/guides/ai-pixel-art-generators).
- **Generation prices** (per call, Dec 2026):
  - PixelLab text animation v3 $0.022–0.042; Pro $0.08–0.15; 8-direction character $0.013–0.15 — [PixelLab API](https://pixellab.ai/pixellab-api);
  - Retro Diffusion animation $0.10–0.25; RD Core image $0.10; RD Lite about 6 s per image — [retrodiffusion.ai](https://www.retrodiffusion.ai/).
- **Video prices**: Wan 3.0 $0.05/s, Kling v3 $0.14/s (fal); Gemini Omni Flash 720p about $0.07/s; Seedance 2.5 via Pika about $1.93 per 5 s — [fal](https://fal.ai/pricing); [Google AI Studio pricing](https://aistudio.google.com/docs/pricing); [Pika](https://pika.art/pricing).
- **Training**: FLUX LoRA $2 per run (fal); Scenario custom training from the $45/mo Pro plan — [fal](https://fal.ai/models/fal-ai/flux-lora-fast-training); [Scenario](https://www.scenario.com/pricing).
- **Animation economy**: "Too many in-between frames can make your motion look sluggish"; 2-frame idles were standard in 8-bit games — [Slynyrd](https://www.slynyrd.com/blog/2018/8/19/pixelblog-8-intro-to-animation). Shipped cat packs use 1–13 frames per animation (§1).

### Inferences

**Estimated budgets per route** (researcher's estimates; times are not sourced)

| Route | Cash | Time for a non-artist (8–12 animations, ~60–80 frames) | Consistency | Rights | Labelling | Audience risk |
|---|---|---|---|---|---|---|
| A. Hand-drawn in Aseprite/Pixelorama from the icon, code-animated | $0–20 | ~15–30 h: master sprite 2–4 h, then roughly 1–2 h per simple animation. Learning is the main cost | Perfect | Full copyright + trade mark | None | Lowest |
| B. PixelLab/RD generates base and animations; hand clean-up in Aseprite; code-animated | ~$5–15 (e.g. 10 animations × 5 re-rolls × $0.04–0.25 = $2–12.50, plus base sprite and conversions) | ~4–10 h: prompting, selecting, palette fix, pixel clean-up | High after clean-up (frozen sheet) | Edits protectable; raw output weak; no-training clauses | None needed organically; TikTok-ads grey zone only if not hand-edited | Low–medium if disclosed honestly; medium if "discovered" |
| C. Stock CC0/CC-BY cat pack, recoloured | $0–12 | ~2–5 h | Good, but not *the* brand cat | No exclusivity; CC BY needs credit | None | Low, but generic |
| D. Image-to-video (Kling, Wan, Seedance, Gemini Omni) from a cat still | ~$0.25–2 per 5 s clip; ~$15–50 for a set with re-rolls | ~3–8 h of prompting and re-rolls, plus re-pixelation | Low: drift, smearing, no alpha | Weak (fully generated) | TikTok-ads toggle required; auto-labels likely from C2PA signers | Highest |

- **Fastest credible plan before 26 Dec 2026:**
  1. Day 1: hand-trace or generate-and-clean a 32–48 px full-body cat matching the icon head, and fix the palette.
  2. Days 1–2: make 4 animations first (idle-breathe, blink, tail flick, sign-off), using PixelLab or RD in-betweens where they help.
  3. Day 2: write the ffmpeg/Python compositor (integer scale, integer positions, alpha overlay).
  4. Add sleep, look-at-dot and walk later.
  - The first videos then need only the sign-off plus one reaction.
- **Backgrounds for slideshows:**
  - 6–10 RD Core scenes at 270×480 with a locked palette: about $1–2 plus re-rolls;
  - or Recraft/GPT/Nano Banana soft illustrations at $0.03–0.17 each.
  - Optional Wan/Kling ambient loops at $0.25–0.70 each for "living" slides.

### Gaps
- No published time-tracking data for non-artists producing pixel animation sets, by hand or with AI assistance, was found. All hour figures above are estimates.
- Re-roll rates (how many generations per usable animation) for PixelLab and Retro Diffusion are not documented anywhere reached. The ×5 factor is an assumption.
- Whether PixelLab's per-call API prices need a subscription on top is unknown (§2).
