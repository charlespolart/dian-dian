/**
 * The landing page (routes/landing.ts serves it): one server-rendered page,
 * its style and its script inline, nothing from a third party.
 *
 * It shows the app the way the store screenshots do: pieces of real screens
 * taped on the app's dotted paper, whole screens in a drawn phone, and at
 * the top a recording of a week being colored. All of it is cut out of the
 * app by marketing/site_assets.py (backend/public/shots/2, one folder per
 * language). The words are in landingCopy.ts.
 *
 * One thing is not a picture of the app: « How was today? », the current
 * month as empty dots that the visitor colors. It keeps nothing: no cookie,
 * no storage, no request.
 */
import { readFileSync } from 'node:fs';
import { frenchSpaces } from './frenchSpaces.js';
import { type Copy, type Lang, copy } from './landingCopy.js';
import { LANDING_ORIGIN } from './siteHosts.js';
import type { StorePlatform } from './storePlatform.js';

// The page's own address, wherever it is asked (lib/siteHosts.ts).
const ORIGIN = LANDING_ORIGIN;
const SHOTS = '/shots/2';

// The languages the phone at the top has a recording in; the others show a
// still of the year. The same list as RECORDED in marketing/site_assets.py,
// which refuses to run without those recordings.
const RECORDED: Lang[] = ['en', 'fr'];

// The pixel sizes of the images, as site_assets.py writes them (the dialog
// is 2 px taller in one language: the page reserves the common shape).
const CARD = 'width="361" height="803"';
const SCREEN = 'width="540" height="1174"';
// The app's icon, one file for every language (marketing/site_assets.py).
const ICON = `${SHOTS}/icon.webp`;
const DIALOG = 'width="640" height="780"';
const WIDGET_WIDE = 'width="695" height="325"';
const WIDGET_SMALL = 'width="325" height="325"';

// The stores are told the visitor comes from this site (its origin alone,
// never the page or its query): App Store Connect shows it as the "Web
// referrer". Only the store buttons say so — by their `referrerpolicy`
// attribute, then by the header of the redirection they lead to. The page
// itself keeps helmet's `no-referrer`, so that nothing else it loads (the
// fonts) learns which site the visitor is on.
export const REFERRER_POLICY = 'strict-origin-when-cross-origin';

// The Mood tracker's five colors and their names, as the app makes them
// (the catalogue is the app's: scripts/tracker_catalogue.py writes it).
type Mood = { color: string; labels: Record<Lang, string> };
const MOODS: Mood[] = JSON.parse(readFileSync(new URL('./trackerTemplates.json', import.meta.url), 'utf8')).templates[0].forms.new;

const APPLE_GLYPH =
  '<svg viewBox="0 0 384 512" aria-hidden="true"><path d="M318.7 268.7c-.2-36.7 16.4-64.4 50-84.8-18.8-26.9-47.2-41.7-84.7-44.6-35.5-2.8-74.3 20.7-88.5 20.7-15 0-49.4-19.7-76.4-19.7C63.3 141.2 4 184.8 4 273.5q0 39.3 14.4 81.2c12.8 36.7 59 126.7 107.2 125.2 25.2-.6 43-17.9 75.8-17.9 31.8 0 48.3 17.9 76.4 17.9 48.6-.7 90.4-82.5 102.6-119.3-65.2-30.7-61.7-90-61.7-91.9zm-56.6-164.2c27.3-32.4 24.8-61.9 24-72.5-24.1 1.4-52 16.4-67.9 34.9-17.5 19.8-27.8 44.3-25.6 71.9 26.1 2 49.9-11.4 69.5-34.3z"/></svg>';

const PLAY_GLYPH =
  '<svg viewBox="0 0 512 512" aria-hidden="true"><path d="M325.3 234.3L104.6 13l280.8 161.2-60.1 60.1zM47 0C34 6.8 25.3 19.2 25.3 35.3v441.3c0 16.1 8.7 28.5 21.7 35.3l256.6-256L47 0zm425.2 225.6l-58.9-34.1-65.7 64.5 65.7 64.5 60.1-34.1c18-14.3 18-46.5-1.2-60.8zM104.6 499l280.8-161.2-60.1-60.1L104.6 499z"/></svg>';

/** Safe between the double quotes of an attribute. */
const attr = (text: string) => text.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');

/**
 * The year that starts, during the weeks people look for a tracker for it:
 * from 15 December (the year to come) to the end of January (the year just
 * begun). Null the rest of the time. In UTC: a few hours either way do not
 * matter here.
 */
export function newYearOf(now: Date): number | null {
  const month = now.getUTCMonth();
  if (month === 11 && now.getUTCDate() >= 15) return now.getUTCFullYear() + 1;
  if (month === 0) return now.getUTCFullYear();
  return null;
}

/** The visitor's campaign, written after a `?lang=…` in one of the page's links. */
const carried = (campaign: string) => campaign.replace(/^\?/, '&').replace(/&/g, '&amp;');

// The store buttons for the visitor's platform: the App Store on an iPhone,
// Google Play on Android, both when it can't be told (see storePlatform).
// `campaign` is what `campaignQuery` returns: '' or a query of cleaned
// values, safe in HTML once its `&` is written as an entity. The page's
// language goes with it, so that a tap is counted in the language the
// visitor was reading. `nofollow`: these are redirections, not pages
// (robots.txt keeps polite robots off them). No `target="_blank"`: a new tab
// that only redirects to a store stays behind, empty, and the built-in
// browsers of apps (Pinterest, Instagram) handle new tabs badly.
function storeButtons(c: Copy, lang: Lang, campaign: string, platform: StorePlatform): string {
  const query = `?lang=${lang}${carried(campaign)}`;
  const link = (store: 'apple' | 'play') => `class="btn-store" href="/go/${store}${query}" rel="nofollow noopener" referrerpolicy="${REFERRER_POLICY}"`;
  const apple = `<a ${link('apple')}>${APPLE_GLYPH}<span>${c.cta}</span></a>`;
  const play = `<a ${link('play')}>${PLAY_GLYPH}<span>${c.ctaPlay}</span></a>`;
  if (platform === 'ios') return apple;
  if (platform === 'android') return play;
  return `${apple}
          ${play}`;
}

const LANG_LABELS: Record<Lang, string> = { en: 'EN', fr: 'FR', 'zh-CN': '简', 'zh-TW': '繁' };
const LANG_NAMES: Record<Lang, string> = { en: 'English', fr: 'Français', 'zh-CN': '简体中文', 'zh-TW': '繁體中文' };
const GLOBE_SVG =
  '<svg class="globe" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10A15.3 15.3 0 0 1 12 2z"/></svg>';
const CHEVRON_SVG = '<svg class="chev" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6"/></svg>';

// The other languages keep the visitor's campaign: someone who came from a
// tagged link and changes language is still counted to that link at the
// store button.
function langPicker(lang: Lang, campaign: string): string {
  const menu = (Object.keys(LANG_NAMES) as Lang[])
    .map(
      (code) =>
        `<a href="?lang=${code}${carried(campaign)}" hreflang="${code}" role="menuitem" class="${code === lang ? 'on' : ''}"><span class="code">${LANG_LABELS[code]}</span> ${LANG_NAMES[code]}</a>`
    )
    .join('');
  return `<div class="langpick" id="langpick">
        <button class="langpick-btn" type="button" aria-haspopup="true" aria-expanded="false" aria-label="Language" onclick="var o=this.parentNode.classList.toggle('open');this.setAttribute('aria-expanded',o)">
          ${GLOBE_SVG}<span>${LANG_LABELS[lang]}</span>${CHEVRON_SVG}
        </button>
        <div class="langpick-menu" role="menu">${menu}</div>
      </div>`;
}

export type LandingOptions = {
  /** What `campaignQuery` returns: '' or `?utm_source=…[&utm_campaign=…]`. */
  campaign?: string;
  platform?: StorePlatform;
  now?: Date;
};

export function landingPage(lang: Lang, { campaign = '', platform = 'unknown', now = new Date() }: LandingOptions = {}): string {
  const c = copy[lang];
  const shot = (name: string) => `${SHOTS}/${lang}/${name}`;
  const buttons = storeButtons(c, lang, campaign, platform);
  const newYear = newYearOf(now);
  const finalH = newYear ? c.finalNewYear.replace('{year}', String(newYear)) : c.final;

  // The phone at the top. No `autoplay`: the script starts the recording,
  // unless the visitor asked their system for less motion.
  const first = shot(RECORDED.includes(lang) ? 'hero.webp' : 'year.webp');
  // The recording loops: its button stops it (and starts it for whoever got
  // it stopped). Shown by the script, which is what makes it work.
  const hero = RECORDED.includes(lang)
    ? `<video muted playsinline loop preload="metadata" disablepictureinpicture poster="${shot('hero.webp')}" ${SCREEN} aria-label="${attr(c.heroAlt)}"><source src="${shot('hero.mp4')}" type="video/mp4"></video>
          <button type="button" class="clip-toggle paused" id="clip-toggle" hidden aria-label="${attr(c.heroPlay)}" data-pause="${attr(c.heroPause)}" data-play="${attr(c.heroPlay)}"><svg class="i-pause" viewBox="0 0 12 12" aria-hidden="true"><rect x="2" y="1.5" width="3" height="9" rx=".8"/><rect x="7" y="1.5" width="3" height="9" rx=".8"/></svg><svg class="i-play" viewBox="0 0 12 12" aria-hidden="true"><path d="M3.2 1.6v8.8L10.6 6z"/></svg></button>`
    : `<img src="${shot('year.webp')}" alt="${attr(c.heroAlt)}" ${SCREEN} fetchpriority="high">`;

  const moods = MOODS.map(
    (mood, i) =>
      `<button type="button" role="radio" aria-checked="${i === 0}" tabindex="${i === 0 ? 0 : -1}" data-color="${mood.color}" style="--c:${mood.color}"><i></i><span>${mood.labels[lang]}</span></button>`
  ).join('');

  // Six cards in a row, each taped at its own angle.
  const TILTS = [-2.5, 1.5, -1.5, 2, -1, 2.5];
  const cards = TILTS.map(
    (tilt, i) => `<div class="piece tape t${i % 4}" style="--r:${tilt}deg"><img src="${shot(`card-${i + 1}.webp`)}" alt="" ${CARD} loading="lazy"></div>`
  ).join('');

  const screen = (name: string, alt: string) => `<div class="screen"><img src="${shot(`${name}.webp`)}" alt="${attr(alt)}" ${SCREEN} loading="lazy"></div>`;
  const widget = (n: number, wide: boolean, tilt: number) =>
    `<div class="piece tape t${n % 4}${wide ? ' wide' : ''}" style="--r:${tilt}deg"><img src="${shot(`widget-${n}.webp`)}" alt="" ${wide ? WIDGET_WIDE : WIDGET_SMALL} loading="lazy"></div>`;
  const list = (items: string[]) => `<ul class="dots">${items.map((item) => `<li>${item}</li>`).join('')}</ul>`;

  // The bar that follows the page on a phone: one button, so only where the
  // device's store is known.
  const stick = platform === 'unknown' ? '' : `
  <div class="stick" id="stick"><img class="app-icon" src="${ICON}" alt="" width="36" height="36">${buttons}</div>`;

  const page = `<!DOCTYPE html>
<html lang="${lang}">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover" />
  <title>${c.title}</title>
  <meta name="description" content="${attr(c.desc)}" />
  <link rel="canonical" href="${ORIGIN}/" />
  <!-- Pinterest domain claim (Settings > Link to Pinterest > Websites). -->
  <meta name="p:domain_verify" content="4e11e9894c8ce2a874618b2cff418414" />
  <link rel="alternate" hreflang="en" href="${ORIGIN}/?lang=en" />
  <link rel="alternate" hreflang="fr" href="${ORIGIN}/?lang=fr" />
  <link rel="alternate" hreflang="zh-Hans" href="${ORIGIN}/?lang=zh-CN" />
  <link rel="alternate" hreflang="zh-Hant" href="${ORIGIN}/?lang=zh-TW" />
  <link rel="icon" type="image/png" href="/favicon.png" />
  <link rel="apple-touch-icon" href="/apple-touch-icon.png" />
  <meta name="theme-color" content="#F4EFD0" />
  <meta property="og:type" content="website" />
  <meta property="og:title" content="${attr(c.title)}" />
  <meta property="og:description" content="${attr(c.desc)}" />
  <meta property="og:image" content="${ORIGIN}${SHOTS}/og.jpg" />
  <meta property="og:image:width" content="1200" />
  <meta property="og:image:height" content="630" />
  <meta property="og:url" content="${ORIGIN}/" />
  <meta name="twitter:card" content="summary_large_image" />
  <link rel="preload" as="image" href="${first}" type="image/webp" fetchpriority="high" />
  <link href="/fonts/fonts.css" rel="stylesheet" />
  <script>document.documentElement.classList.add('js');</script>
  <style>
    *,*::before,*::after{box-sizing:border-box;margin:0;padding:0}
    :root{
      --paper:#F4EFD0; --dot:#B8C0D8; --card:#FDFBF5; --edge:#D8CDB5;
      --ink:#5C5C80; --title:#4A3F6B; --soft:#65638A; --accent:#7E7EB8; --tag:#6A6AA8;
      --night:#1E1E38; --night-dot:#34345A; --night-ink:#E8E6F5; --night-soft:#A9A7CC;
      --go:#D8E8C8; --go-edge:#8AA378; --go-ink:#33402A;
      --frame:#23232C; --rim:#4A4A58; --empty:#ECE7D6;
      --m1:#FFEC99; --m2:#FFD43B; --m3:#8CE99A; --m4:#74C0FC; --m5:#E599F7;
      --pad:24px;--bar:14px;
    }
    /* A phone held sideways: the words keep clear of its notch. */
    @supports (padding:max(0px)){:root{--pad:max(24px,env(safe-area-inset-left),env(safe-area-inset-right));--bar:max(14px,env(safe-area-inset-left),env(safe-area-inset-right))}}
    html{-webkit-text-size-adjust:100%}
    body{
      font-family:'DotGothic16','PingFang SC','Hiragino Sans GB','Noto Sans CJK SC','Microsoft YaHei',sans-serif;
      font-size:16px; line-height:1.75; color:var(--ink);
      background:var(--paper) radial-gradient(var(--dot) 1.2px, transparent 1.4px) 0 0/16px 16px;
      -webkit-font-smoothing:antialiased; overflow-x:hidden;
    }
    html[lang="zh-TW"] body{font-family:'DotGothic16','PingFang TC','Noto Sans CJK TC','Microsoft JhengHei',sans-serif}
    img,video{display:block;max-width:100%;height:auto}
    .wrap{max-width:1080px;margin:0 auto;padding-left:var(--pad);padding-right:var(--pad)}
    h1,h2{font-weight:400;color:var(--title);line-height:1.3;letter-spacing:.5px}
    h1{font-size:32px}
    h2{font-size:24px}
    p{max-width:34em}
    .pix{font-family:'Silkscreen','DotGothic16',sans-serif}

    .topbar{display:flex;align-items:center;justify-content:space-between;padding-top:18px;padding-bottom:18px}
    .brand{font-family:'Silkscreen','DotGothic16',sans-serif;font-size:22px;color:var(--accent);letter-spacing:1px;text-decoration:none;display:flex;gap:11px;align-items:center}
    .brand span{display:flex;gap:9px;align-items:baseline}
    .brand small{font-size:9px;color:var(--soft);letter-spacing:3px}
    /* The app's icon, its corners rounded as a phone rounds them. */
    .app-icon{display:block;flex:none;border-radius:22.5%;box-shadow:0 0 0 1.5px var(--edge),0 8px 14px -8px rgba(64,48,96,.55)}
    .langpick{position:relative}
    .langpick-btn{display:inline-flex;align-items:center;gap:7px;background:var(--card);border:1.5px solid var(--edge);border-radius:10px;padding:7px 12px;font-family:'Silkscreen','DotGothic16',sans-serif;font-size:11px;color:var(--ink);cursor:pointer}
    .langpick-btn:hover{border-color:var(--accent)}
    .langpick-btn .globe{width:14px;height:14px;fill:none;stroke:var(--accent);stroke-width:1.6}
    .langpick-btn .chev{width:9px;height:9px;fill:none;stroke:currentColor;stroke-width:2;transition:transform .18s}
    .langpick.open .chev{transform:rotate(180deg)}
    .langpick-menu{position:absolute;right:0;top:calc(100% + 6px);min-width:158px;background:var(--card);border:1.5px solid var(--edge);border-radius:12px;box-shadow:0 14px 30px -14px rgba(64,48,96,.45);overflow:hidden;display:none;z-index:30}
    .langpick.open .langpick-menu{display:block}
    .langpick-menu a{display:flex;align-items:center;gap:9px;padding:10px 14px;color:var(--ink);text-decoration:none;font-size:14px}
    .langpick-menu a .code{font-family:'Silkscreen','DotGothic16',sans-serif;font-size:10px;color:var(--soft);min-width:20px}
    .langpick-menu a:hover,.langpick-menu a.on{background:var(--paper)}
    .langpick-menu a.on{color:var(--title)}

    .hero{display:grid;gap:40px;padding-top:20px;padding-bottom:56px}
    .hero .sub{margin-top:16px}
    .cta{display:flex;flex-wrap:wrap;gap:12px;margin-top:26px}
    .note{margin-top:14px;color:var(--soft)}
    .hero-phone{display:flex;justify-content:center}
    .phone{position:relative;width:min(64vw,264px);border-radius:40px;padding:7px;background:var(--frame);
      box-shadow:inset 0 0 0 1.5px var(--rim),0 28px 46px -22px rgba(64,48,96,.6),0 8px 14px -8px rgba(64,48,96,.3)}
    .phone img,.phone video{width:100%;border-radius:33px;background:var(--paper)}
    .clip-toggle{position:absolute;right:-16px;bottom:8px;width:44px;height:44px;border-radius:50%;display:grid;place-items:center;cursor:pointer;
      background:var(--card);border:1.5px solid var(--edge);box-shadow:0 8px 14px -8px rgba(64,48,96,.6)}
    .clip-toggle[hidden]{display:none}
    .clip-toggle svg{width:13px;height:13px;fill:var(--ink)}
    .clip-toggle .i-play,.clip-toggle.paused .i-pause{display:none}
    .clip-toggle.paused .i-play{display:block}

    .btn-store{display:inline-flex;align-items:center;gap:11px;background:var(--go);border:2px solid var(--go-edge);border-radius:13px;padding:13px 20px;font-family:'Silkscreen','DotGothic16',sans-serif;font-size:13px;line-height:1.3;color:var(--go-ink);text-decoration:none;box-shadow:0 4px 0 rgba(112,128,96,.4);transition:transform .12s,box-shadow .12s}
    .btn-store:hover{transform:translateY(-2px);box-shadow:0 6px 0 rgba(112,128,96,.4)}
    .btn-store:active{transform:translateY(2px);box-shadow:0 2px 0 rgba(112,128,96,.4)}
    .btn-store svg{flex:none;width:17px;height:17px;fill:var(--go-ink);margin-top:-2px}

    /* A piece taped on the page: its strip of washi tape, torn at both ends. */
    .tape{position:relative}
    .tape::before{content:'';position:absolute;z-index:1;top:-11px;left:50%;width:78px;height:22px;margin-left:-39px;
      background:var(--tape,rgba(229,153,247,.62));transform:rotate(var(--tape-tilt,-3deg));
      clip-path:polygon(3% 0,0 20%,4% 38%,0 56%,4% 74%,0 92%,3% 100%,97% 100%,100% 80%,96% 62%,100% 44%,96% 26%,100% 8%,97% 0)}
    .t1{--tape:rgba(116,192,252,.62);--tape-tilt:2deg}
    .t2{--tape:rgba(255,212,59,.66);--tape-tilt:-1deg}
    .t3{--tape:rgba(140,233,154,.66);--tape-tilt:3deg}
    .piece{transform:rotate(var(--r,0deg))}
    .piece img{width:100%;filter:drop-shadow(0 10px 10px rgba(64,48,96,.22))}
    .sheet{background:var(--card);border:1.5px solid var(--edge);border-radius:18px;padding:34px 22px 28px;box-shadow:0 16px 28px -20px rgba(64,48,96,.5)}

    .block{padding-top:72px}
    .block h2+p{margin-top:12px}

    /* « How was today? »: only where the script can build the month. */
    .today{display:none;padding-top:8px}
    .js .today{display:block}
    .today-grid{display:grid;gap:28px}
    .today .hint{margin-top:10px;min-height:3.5em}
    .legend{display:flex;flex-wrap:wrap;gap:6px;margin-top:14px}
    .legend button{display:inline-flex;align-items:center;gap:8px;font:inherit;color:var(--ink);background:transparent;border:1.5px solid transparent;border-radius:11px;padding:5px 11px 5px 6px;cursor:pointer}
    .legend button i{flex:none;width:22px;height:22px;border-radius:50%;background:var(--c)}
    .legend button[aria-checked="true"]{border-color:var(--accent);background:var(--paper)}
    .month-name{font-family:'Silkscreen','DotGothic16',sans-serif;font-size:12px;letter-spacing:2px;color:var(--soft);margin-bottom:12px}
    .month{width:min(100%,320px)}
    .month .grid{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:8px}
    .wd{font-size:12px;line-height:18px;text-align:center;color:var(--soft)}
    .d{display:block;width:100%;aspect-ratio:1;border-radius:50%;border:0;padding:0;background:var(--empty)}
    @supports not (aspect-ratio:1){.d{height:0;padding-bottom:100%}}
    button.d{cursor:pointer}
    .d.now{outline:2px dashed var(--accent);outline-offset:-2px;background:var(--card)}
    .d.now.on{outline:2px solid rgba(74,63,107,.5)}
    .d.later{opacity:.45}
    .d.pop{animation:pop .3s ease-out}
    @keyframes pop{0%{transform:scale(.55)}60%{transform:scale(1.2)}100%{transform:scale(1)}}

    /* A row of pieces or screens that slides sideways on a phone. */
    .row{display:flex;align-items:flex-start;gap:20px;overflow-x:auto;scroll-snap-type:x proximity;-webkit-overflow-scrolling:touch;scrollbar-width:none;padding:38px var(--pad) 34px}
    .row::-webkit-scrollbar{display:none}
    .row>*{flex:none;scroll-snap-align:center}
    /* Centred when it fits; when it does not, an automatic margin is zero and the row starts at its first piece. */
    .row>:first-child{margin-left:auto}
    .row>:last-child{margin-right:auto}
    .row .piece{width:148px}
    .row .screen{width:200px}

    .screen{border-radius:28px;padding:5px;background:var(--frame);box-shadow:inset 0 0 0 1px var(--rim),0 22px 36px -20px rgba(64,48,96,.55)}
    .screen img{width:100%;border-radius:23px}

    .duo{display:grid;gap:36px;align-items:center}
    .art{display:flex;justify-content:center}
    .dialog{width:min(78vw,320px)}
    .widgets{display:grid;grid-template-columns:1fr 1fr;gap:22px 18px;width:min(84vw,360px)}
    .widgets .wide{grid-column:1/-1}
    .pair{display:flex;align-items:flex-start;justify-content:center;gap:16px;width:100%}
    .pair .screen{width:min(46%,220px)}
    .tag{display:inline-block;font-family:'Silkscreen','DotGothic16',sans-serif;font-size:11px;line-height:1.5;letter-spacing:1px;color:#fff;background:var(--tag);border-radius:999px;padding:2px 11px;margin-right:8px;vertical-align:2px}
    .premium-line{margin-top:16px;color:var(--soft)}

    .night{margin-top:80px;padding:68px 0 76px;color:var(--night-soft);
      background:var(--night) radial-gradient(var(--night-dot) 1.2px, transparent 1.4px) 0 0/16px 16px}
    .night h2{color:var(--night-ink)}
    .fan{display:flex;justify-content:center;align-items:flex-end;padding:44px var(--pad) 0}
    .fan .screen{width:min(36vw,210px);box-shadow:0 0 0 1.5px var(--rim),0 26px 40px -18px rgba(0,0,0,.75)}
    .fan .screen:nth-child(1){transform:rotate(-6deg) translateY(12px);margin-right:max(-7vw,-44px)}
    .fan .screen:nth-child(2){position:relative;z-index:1}
    .fan .screen:nth-child(3){transform:rotate(6deg) translateY(12px);margin-left:max(-7vw,-44px)}

    .facts{display:grid;gap:44px}
    .dots{list-style:none;margin-top:18px}
    .dots li{position:relative;padding-left:30px;margin-top:10px;max-width:32em}
    html:not([lang^="zh"]) .dots li{word-break:keep-all}
    .dots li::before{content:'';position:absolute;left:2px;top:.42em;width:14px;height:14px;border-radius:50%;background:var(--m2)}
    .dots li:nth-child(4n+2)::before{background:var(--m3)}
    .dots li:nth-child(4n+3)::before{background:var(--m4)}
    .dots li:nth-child(4n+4)::before{background:var(--m5)}
    .sheet h2{font-size:24px}

    .final{text-align:center;padding-top:88px;padding-bottom:44px}
    .final .cta{justify-content:center}
    .final .note{margin-left:auto;margin-right:auto}
    .final .app-icon{margin:0 auto 26px;box-shadow:0 0 0 1.5px var(--edge),0 16px 24px -14px rgba(64,48,96,.6)}
    .week{display:flex;justify-content:center;gap:10px;margin-bottom:28px}
    .week i{width:18px;height:18px;border-radius:50%}
    .week i:last-child{background:var(--card);outline:2px dashed var(--accent);outline-offset:-2px}

    footer{border-top:2px dashed var(--edge);margin-top:28px;padding:36px 0 96px;text-align:center}
    .foot-links{display:flex;flex-wrap:wrap;gap:8px 20px;justify-content:center;font-family:'Silkscreen','DotGothic16',sans-serif;font-size:11px;letter-spacing:1px}
    .foot-links a{color:var(--soft);text-decoration:none}
    .foot-links a:hover{color:var(--title)}
    .foot-brand{font-family:'Silkscreen','DotGothic16',sans-serif;color:var(--accent);font-size:15px;margin-top:26px;letter-spacing:1px}
    .foot-made{margin:12px auto 0;font-size:13px;color:var(--soft)}
    .foot-note{font-size:12px;display:flex;flex-wrap:wrap;justify-content:center;gap:4px 20px;max-width:none}
    .foot-note a{color:inherit}

    /* The store button that follows the page on a phone, between the two
       places where the page shows it itself. */
    .stick{position:fixed;z-index:20;left:0;right:0;bottom:0;display:flex;justify-content:center;align-items:center;gap:10px;
      padding:10px var(--bar) calc(10px + env(safe-area-inset-bottom));
      background:rgba(244,239,208,.9);-webkit-backdrop-filter:blur(8px);backdrop-filter:blur(8px);border-top:1.5px solid var(--edge);
      visibility:hidden;transform:translateY(110%);transition:transform .25s,visibility 0s .25s}
    .stick.on{visibility:visible;transform:none;transition:transform .25s}
    /* Sized so the icon and a one-line button fit a phone 360 points wide, in French too. */
    .stick .btn-store{padding:11px 14px;font-size:12px}

    /* The month's rule comes by its id: today's dot has an outline of its own. */
    a:focus-visible,button:focus-visible,#month .d:focus-visible{outline:3px solid var(--accent);outline-offset:3px}

    @media (min-width:720px){
      h1{font-size:48px}
      h2{font-size:32px}
      .sheet{padding:44px 44px 38px}
      .today-grid{grid-template-columns:1fr 320px;align-items:center;gap:48px}
      .row{gap:28px}
      .row .screen{width:230px}
    }
    @media (min-width:860px){
      .hero{grid-template-columns:minmax(0,1fr) 300px;align-items:center;gap:48px;padding-top:40px;padding-bottom:72px}
      h1{font-size:56px}
      body{font-size:18px}
      .phone{width:280px}
      .block{padding-top:104px}
      .duo{grid-template-columns:1fr 1fr;gap:56px}
      .duo .art{order:-1}
      .duo.flip .art{order:0}
      .facts{grid-template-columns:1.15fr .85fr;gap:64px;align-items:start}
      .stick{display:none}
      .brand .app-icon{width:48px;height:48px}
      .brand{gap:13px}
      .final .app-icon{width:104px;height:104px}
      footer{padding-bottom:64px}
    }
    @media (prefers-reduced-motion:reduce){
      .d.pop{animation:none}
      .stick,.stick.on,.btn-store{transition:none}
    }
  </style>
</head>
<body>
  <header class="wrap topbar">
    <a class="brand" href="/"><img class="app-icon" src="${ICON}" alt="" width="40" height="40"><span>点点 <small>DIAN DIAN</small></span></a>
    ${langPicker(lang, campaign)}
  </header>

  <main>
    <div class="wrap hero">
      <div>
        <h1>${c.h1}</h1>
        <p class="sub">${c.sub}</p>
        <div class="cta" id="cta-top">
          ${buttons}
        </div>
        <p class="note">${c.note}</p>
      </div>
      <div class="hero-phone">
        <div class="phone">${hero}</div>
      </div>
    </div>

    <section class="wrap today">
      <div class="sheet tape t1 today-grid">
        <div>
          <h2 id="today-h">${c.today.h}</h2>
          <p class="hint" id="today-hint" aria-live="polite" data-done="${attr(c.today.done)}">${c.today.hint}</p>
          <div class="legend" role="radiogroup" aria-labelledby="today-h">${moods}</div>
        </div>
        <div class="month" id="month" data-weekdays="${attr(c.today.weekdays.join(','))}" data-now="${attr(c.today.now)}"></div>
      </div>
    </section>

    <section class="block">
      <div class="wrap">
        <h2>${c.trackers.h}</h2>
        <p>${c.trackers.p}</p>
      </div>
      <div class="row cards" role="img" aria-label="${attr(c.trackers.alt)}">${cards}</div>
    </section>

    <section class="wrap block duo">
      <div>
        <h2>${c.day.h}</h2>
        <p>${c.day.p}</p>
      </div>
      <div class="art">
        <div class="piece tape t2 dialog" style="--r:2deg"><img src="${shot('dialog.webp')}" alt="${attr(c.day.alt)}" ${DIALOG} loading="lazy"></div>
      </div>
    </section>

    <section class="block">
      <div class="wrap">
        <h2>${c.zoom.h}</h2>
        <p>${c.zoom.p}</p>
      </div>
      <div class="row steps">${screen('year', c.zoom.year)}${screen('month', c.zoom.month)}${screen('week', c.zoom.week)}</div>
    </section>

    <section class="wrap block duo flip">
      <div>
        <h2>${c.widgets.h}</h2>
        <p>${c.widgets.p}</p>
      </div>
      <div class="art">
        <div class="widgets" role="img" aria-label="${attr(c.widgets.alt)}">${widget(1, true, -1.5)}${widget(2, false, 2)}${widget(3, false, -2)}${widget(4, true, 1)}</div>
      </div>
    </section>

    <section class="wrap block duo">
      <div>
        <h2>${c.stats.h}</h2>
        <p>${c.stats.p}</p>
        <p class="premium-line"><span class="tag">★ ${c.premium.tag}</span>${c.stats.premium}</p>
      </div>
      <div class="art">
        <div class="pair">${screen('stats', c.stats.stats)}${screen('links', c.stats.links)}</div>
      </div>
    </section>

    <section class="night">
      <div class="wrap">
        <h2>${c.themes.h}</h2>
        <p>${c.themes.p}</p>
      </div>
      <div class="fan">${screen('home', c.themes.home)}${screen('dark', c.themes.dark)}${screen('sakura', c.themes.sakura)}</div>
    </section>

    <section class="wrap block facts">
      <div>
        <h2>${c.way.h}</h2>
        ${list(c.way.items)}
      </div>
      <div class="sheet tape t3">
        <h2>${c.premium.h}</h2>
        ${list(c.premium.items)}
      </div>
    </section>

    <section class="wrap final">
      <img class="app-icon" src="${ICON}" alt="${attr(c.iconAlt)}" width="88" height="88" loading="lazy">
      <div class="week" aria-hidden="true"><i style="background:var(--m4)"></i><i style="background:var(--m3)"></i><i style="background:var(--m2)"></i><i style="background:var(--m2)"></i><i style="background:var(--m5)"></i><i style="background:var(--m3)"></i><i></i></div>
      <h2>${finalH}</h2>
      <div class="cta" id="cta-end">
        ${buttons}
      </div>
      <p class="note">${c.note}</p>
    </section>
  </main>

  <footer>
    <div class="wrap">
      <nav class="foot-links" aria-label="Legal">
        <a href="/privacy">${c.privacy}</a>
        <a href="/terms">${c.terms}</a>
        <a href="/legal">${c.legal}</a>
        <a href="/contact">${c.contact}</a>
      </nav>
      <div class="foot-brand">点点 Dian Dian</div>
      <p class="foot-made">${c.made}</p>
      <p class="foot-made foot-note"><a href="/privacy/audience?lang=${lang}">${c.audience}</a><a href="https://db-ip.com" target="_blank" rel="noopener">IP Geolocation by DB-IP</a></p>
    </div>
  </footer>
${stick}
  <script>
    (function () {
      var doc = document, lang = doc.documentElement.lang;
      var calm = window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches;
      var watch = 'IntersectionObserver' in window;

      // Language picker: close on outside click or Escape.
      var pick = doc.getElementById('langpick');
      if (pick) {
        var shut = function () {
          pick.classList.remove('open');
          pick.querySelector('.langpick-btn').setAttribute('aria-expanded', 'false');
        };
        doc.addEventListener('click', function (e) { if (!pick.contains(e.target)) shut(); });
        doc.addEventListener('keydown', function (e) { if (e.key === 'Escape') shut(); });
      }

      // The phone's recording: played only while it is in sight, and not at
      // all for a visitor who asked for less motion (the first frame stays).
      // Its button says what a press does, from what the recording is really
      // doing: a browser may refuse to start it (low power mode), and the
      // button then starts it.
      var clip = doc.querySelector('.phone video'), toggle = doc.getElementById('clip-toggle');
      if (clip && toggle) {
        var wanted = !calm, inSight = !watch;
        var sync = function () {
          if (wanted && inSight) { var p = clip.play(); if (p && p.catch) p.catch(function () {}); }
          else clip.pause();
        };
        var show = function () {
          toggle.classList.toggle('paused', clip.paused);
          toggle.setAttribute('aria-label', toggle.getAttribute(clip.paused ? 'data-play' : 'data-pause'));
        };
        clip.addEventListener('play', show);
        clip.addEventListener('pause', show);
        toggle.hidden = false;
        // A press is an answer in itself: it counts even with the phone half out of sight.
        toggle.addEventListener('click', function () { wanted = clip.paused; if (wanted) inSight = true; sync(); });
        if (watch) {
          new IntersectionObserver(function (entries) {
            entries.forEach(function (e) { inSight = e.isIntersecting; });
            sync();
          }, { threshold: 0.15 }).observe(clip);
        } else sync();
      }

      // « How was today? »: this month as dots, Monday first. A day up to
      // today takes the chosen color at a tap, and gives it back at the next.
      var month = doc.getElementById('month');
      // What the grid is written with goes through here: words stay words.
      var esc = function (t) { return String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;'); };
      if (month) {
        var now = new Date(), year = now.getFullYear(), m = now.getMonth(), today = now.getDate();
        var days = new Date(year, m + 1, 0).getDate(), lead = (new Date(year, m, 1).getDay() + 6) % 7;
        var name = year + '-' + (m + 1), dayName = function (d) { return String(d); };
        try {
          name = new Intl.DateTimeFormat(lang, { month: 'long', year: 'numeric' }).format(now);
          var long = new Intl.DateTimeFormat(lang, { day: 'numeric', month: 'long' });
          dayName = function (d) { return long.format(new Date(year, m, d)); };
        } catch (e) {}
        var html = '<p class="month-name">' + esc(name) + '</p><div class="grid">';
        month.getAttribute('data-weekdays').split(',').forEach(function (w) { html += '<span class="wd" aria-hidden="true">' + esc(w) + '</span>'; });
        for (var i = 0; i < lead; i++) html += '<span></span>';
        for (var d = 1; d <= days; d++) {
          if (d > today) html += '<span class="d later"></span>';
          else html += '<button type="button" class="d' + (d === today ? ' now' : '') + '" aria-pressed="false" aria-label="' + esc((d === today ? month.getAttribute('data-now') + ', ' : '') + dayName(d)) + '"></button>';
        }
        month.innerHTML = html + '</div>';

        var legend = doc.querySelector('.legend'), hint = doc.getElementById('today-hint');
        var color = legend.querySelector('[aria-checked="true"]').getAttribute('data-color');
        var choices = [].slice.call(legend.querySelectorAll('button'));
        var choose = function (b) {
          choices.forEach(function (o) { o.setAttribute('aria-checked', String(o === b)); o.tabIndex = o === b ? 0 : -1; });
          color = b.getAttribute('data-color');
        };
        legend.addEventListener('click', function (e) {
          var b = e.target.closest('button');
          if (b) choose(b);
        });
        // A radio group: the arrows move the choice, as the role promises.
        legend.addEventListener('keydown', function (e) {
          var step = e.key === 'ArrowRight' || e.key === 'ArrowDown' ? 1 : e.key === 'ArrowLeft' || e.key === 'ArrowUp' ? -1 : 0;
          if (!step) return;
          e.preventDefault();
          var next = choices[(choices.indexOf(doc.activeElement) + step + choices.length) % choices.length];
          choose(next);
          next.focus();
        });
        month.addEventListener('click', function (e) {
          var dot = e.target.closest('button.d');
          if (!dot) return;
          var same = dot.getAttribute('data-color') === color;
          dot.setAttribute('data-color', same ? '' : color);
          dot.style.background = same ? '' : color;
          dot.setAttribute('aria-pressed', String(!same));
          dot.classList.toggle('on', !same);
          dot.classList.remove('pop');
          if (!same) { void dot.offsetWidth; dot.classList.add('pop'); }
          if (!same && dot.classList.contains('now')) hint.textContent = hint.getAttribute('data-done');
        });
      }

      // The store button follows the page between the two places where the
      // page shows it itself.
      var stick = doc.getElementById('stick'), top = doc.getElementById('cta-top'), end = doc.getElementById('cta-end');
      if (stick && watch) {
        var seen = { top: true, end: false };
        var io = new IntersectionObserver(function (entries) {
          entries.forEach(function (e) { seen[e.target === top ? 'top' : 'end'] = e.isIntersecting; });
          stick.classList.toggle('on', !seen.top && !seen.end);
        });
        io.observe(top);
        io.observe(end);
      }
    })();
  </script>
</body>
</html>`;
  // A non-breaking space before « : ; ? ! », in the words only (lib/frenchSpaces.ts).
  return lang === 'fr' ? frenchSpaces(page) : page;
}
