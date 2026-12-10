import express, { Router, Request } from 'express';
import { OPT_OUT_COOKIE, objection } from '../audience/index.js';

const router = Router();

export type Lang = 'en' | 'fr' | 'zh-CN' | 'zh-TW';
const SUPPORTED: Lang[] = ['en', 'fr', 'zh-CN', 'zh-TW'];

/** The first language of an `Accept-Language` the site has, or null. */
function langOfAccept(accept: string): Lang | null {
  for (const part of accept.split(',')) {
    const tag = part.split(';')[0].trim();
    if (tag.startsWith('zh-Hans') || tag === 'zh-CN') return 'zh-CN';
    if (tag.startsWith('zh-Hant') || tag === 'zh-TW') return 'zh-TW';
    if (tag.startsWith('fr')) return 'fr';
    if (tag.startsWith('en')) return 'en';
  }
  return null;
}

/**
 * The language a request asks for by its `Accept-Language`, or null when it
 * asks none the site has (app 1.4.0 sends none): e-mails then fall back on
 * the account's (chantier 9, lot 2).
 */
export function askedLang(req: Request): Lang | null {
  return langOfAccept(req.headers['accept-language'] || '');
}

export function detectLang(req: Request): Lang {
  // Only a plain string: `?lang[toString]=x` gives an object that cannot be converted to text.
  const q = typeof req.query.lang === 'string' ? req.query.lang : '';
  if (SUPPORTED.includes(q as Lang)) return q as Lang;
  return askedLang(req) ?? 'en';
}

const ui = {
  footer: { en: 'Dian Dian (点点) — diandian.overridedev.com', fr: 'Dian Dian (点点) — diandian.overridedev.com', 'zh-CN': '点点 — diandian.overridedev.com', 'zh-TW': '點點 — diandian.overridedev.com' },
  sendMessage: { en: 'Send message', fr: 'Envoyer', 'zh-CN': '发送消息', 'zh-TW': '發送訊息' },
  sending: { en: 'Sending...', fr: 'Envoi...', 'zh-CN': '发送中...', 'zh-TW': '發送中...' },
  sent: { en: 'Message sent! We will get back to you soon.', fr: 'Message envoyé\u00A0! Nous reviendrons vers vous rapidement.', 'zh-CN': '消息已发送！我们会尽快回复。', 'zh-TW': '訊息已發送！我們會盡快回覆。' },
  sendFailed: { en: 'Failed to send. Please try again or email us directly.', fr: 'Envoi échoué. Réessayez ou écrivez-nous directement.', 'zh-CN': '发送失败，请重试或直接发邮件。', 'zh-TW': '發送失敗，請重試或直接發郵件。' },
  networkError: { en: 'Network error. Please try again.', fr: 'Erreur réseau. Réessayez.', 'zh-CN': '网络错误，请重试。', 'zh-TW': '網路錯誤，請重試。' },
  orEmail: { en: 'Or email us directly at', fr: 'Ou écrivez-nous directement à', 'zh-CN': '或直接发邮件至', 'zh-TW': '或直接發郵件至' },
  name: { en: 'Name', fr: 'Nom', 'zh-CN': '姓名', 'zh-TW': '姓名' },
  email: { en: 'Email', fr: 'Email', 'zh-CN': '邮箱', 'zh-TW': '電子郵件' },
  message: { en: 'Message', fr: 'Message', 'zh-CN': '消息', 'zh-TW': '訊息' },
};

function jsEscape(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/'/g, "\\'");
}

const notFound = {
  title: { en: 'Page not found', fr: 'Page introuvable', 'zh-CN': '找不到页面', 'zh-TW': '找不到頁面' },
  text: { en: 'There is nothing at this address.', fr: 'Il n’y a rien à cette adresse.', 'zh-CN': '此地址没有内容。', 'zh-TW': '此網址沒有內容。' },
  home: { en: 'Back to Dian Dian', fr: 'Retour à l’accueil', 'zh-CN': '返回首页', 'zh-TW': '返回首頁' },
};

/** The <title> of each page, in each language (zh-TW in Traditional characters). */
const titles: Record<'privacy' | 'terms' | 'about' | 'contact' | 'legal' | 'deleteAccount', Record<Lang, string>> = {
  privacy: { en: 'Privacy Policy', fr: 'Politique de confidentialité', 'zh-CN': '隐私政策', 'zh-TW': '隱私權政策' },
  terms: { en: 'Terms of Use', fr: "Conditions d'utilisation", 'zh-CN': '使用条款', 'zh-TW': '使用條款' },
  about: { en: 'About', fr: 'À propos', 'zh-CN': '关于', 'zh-TW': '關於' },
  contact: { en: 'Contact', fr: 'Contact', 'zh-CN': '联系我们', 'zh-TW': '聯絡我們' },
  legal: { en: 'Legal Notice', fr: 'Mentions légales', 'zh-CN': '法律声明', 'zh-TW': '法律聲明' },
  deleteAccount: { en: 'Delete Account', fr: 'Suppression du compte', 'zh-CN': '删除账户', 'zh-TW': '刪除帳戶' },
};

/** What an unknown path gets (see index.ts): a 404 in the site's layout, with a way back. */
export function notFoundPage(lang: Lang): string {
  return layout(notFound.title[lang], `<h1>${notFound.title[lang]}</h1>
    <p>${notFound.text[lang]}</p>
    <p><a href="/">${notFound.home[lang]}</a></p>`, lang);
}

/**
 * French typography on a French page: a non-breaking space before « : ; ? ! %
 * » and after «, in the words only (never inside a tag, a script or a
 * style), so that no mark falls alone at the start of a line. The texts keep
 * plain spaces in this file; the app's copy follows the same rule.
 */
function frenchSpaces(html: string): string {
  return html
    .split(/(<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>|<[^>]*>)/)
    .map((part, i) => (i % 2 === 1 ? part : part.replace(/(^|[^\s]) ([:;?!%»])/g, '$1\u00A0$2').replace(/« /g, '«\u00A0')))
    .join('');
}

export function layout(title: string, content: string, lang: Lang): string {
  const page = pageHtml(title, content, lang);
  return lang === 'fr' ? frenchSpaces(page) : page;
}

function pageHtml(title: string, content: string, lang: Lang): string {
  return `<!DOCTYPE html>
<html lang="${lang}">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${title} — Dian Dian</title>
  <link href="/fonts/fonts.css" rel="stylesheet" />
  <style>
    *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
    html { height: auto; overflow: auto; }
    body {
      background: #f5f0d0;
      color: #5c4a2a;
      font-family: 'DotGothic16', 'Silkscreen', monospace;
      font-size: 15px;
      line-height: 1.7;
      min-height: 100vh;
      padding: 24px 16px 64px;
      overflow-y: auto;
      -webkit-overflow-scrolling: touch;
    }
    .container { max-width: 640px; margin: 0 auto; position: relative; }
    .back-link {
      display: inline-block; margin-bottom: 24px; color: #a0855b;
      text-decoration: none; font-family: 'Silkscreen', monospace; font-size: 13px;
      border: 2px solid #a0855b; padding: 4px 12px; transition: background 0.15s, color 0.15s;
    }
    .back-link:hover { background: #a0855b; color: #f5f0d0; }
    h1 { font-family: 'Silkscreen', monospace; font-size: 26px; color: #3b2e14; margin-bottom: 8px; }
    .subtitle { font-size: 13px; color: #a0855b; margin-bottom: 32px; }
    h2 { font-family: 'Silkscreen', monospace; font-size: 17px; color: #3b2e14; margin-top: 28px; margin-bottom: 8px; }
    p, li { margin-bottom: 10px; }
    ul { padding-left: 24px; margin-bottom: 12px; }
    a { color: #7a6240; text-decoration: underline; }
    a:hover { color: #3b2e14; }
    hr { border: none; border-top: 2px dashed #d4c99a; margin: 32px 0; }
    .footer { margin-top: 48px; font-size: 12px; color: #a0855b; text-align: center; }
    .lang-select {
      position: absolute; top: 0; right: 0; display: inline-block;
      font-family: 'Silkscreen', monospace; font-size: 11px;
    }
    .lang-menu-wrap { position: relative; }
    .lang-btn {
      display: flex; align-items: center; gap: 4px; padding: 5px 10px;
      background: #ebe5c5; border: 1.5px solid #d4c99a; border-radius: 8px;
      color: #a0855b; cursor: pointer; font-family: inherit; font-size: inherit;
      transition: border-color 0.15s;
    }
    .lang-btn:hover { border-color: #a0855b; }
    .lang-btn svg { width: 14px; height: 14px; fill: none; stroke: #a0855b; stroke-width: 1.5; }
    .lang-menu {
      display: none; position: absolute; right: 0; top: calc(100% + 4px);
      background: #faf6e8; border: 1.5px solid #d4c99a; border-radius: 8px;
      overflow: hidden; z-index: 10; min-width: 100%;
    }
    .lang-select.open .lang-menu { display: block; }
    .lang-menu a {
      display: block; padding: 6px 12px; color: #5c4a2a; text-decoration: none;
      font-family: 'Silkscreen', monospace; font-size: 11px;
    }
    .lang-menu a:hover { background: #ebe5c5; }
    .lang-menu a.active { color: #3b2e14; font-weight: bold; }
  </style>
</head>
<body>
  <div class="container">
    <div class="lang-select" id="langSelect">
      <div class="lang-menu-wrap">
        <button class="lang-btn" onclick="document.getElementById('langSelect').classList.toggle('open')">
          <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10A15.3 15.3 0 0 1 12 2z"/></svg>
          ${{ en: 'EN', fr: 'FR', 'zh-CN': '简', 'zh-TW': '繁' }[lang]}
        </button>
        <div class="lang-menu">
          <a href="?lang=en" class="${lang === 'en' ? 'active' : ''}">EN</a>
          <a href="?lang=fr" class="${lang === 'fr' ? 'active' : ''}">FR</a>
          <a href="?lang=zh-CN" class="${lang === 'zh-CN' ? 'active' : ''}">简</a>
          <a href="?lang=zh-TW" class="${lang === 'zh-TW' ? 'active' : ''}">繁</a>
        </div>
      </div>
    </div>
    ${content}
    <div class="footer">${ui.footer[lang]}</div>
  </div>
</body>
</html>`;
}

// ── Privacy Policy ──

// The day the policy's text last changed, written out in each language. One
// date for the four: change it with the text, nowhere else.
export const PRIVACY_UPDATED = '2026-12-09';
const updatedOn = (locale: string) => new Intl.DateTimeFormat(locale, { dateStyle: 'long', timeZone: 'UTC' }).format(new Date(`${PRIVACY_UPDATED}T00:00:00Z`));

// What it says is what docs/REGISTRE.md records: a change to one is a change
// to the other, in the four languages.
const privacy: Record<Lang, string> = {
  en: `
    <h1>Privacy Policy</h1>
    <p class="subtitle">Last updated: ${updatedOn('en-US')}</p>
    <h2>1. Introduction</h2>
    <p>Dian Dian is published by OVERRIDE, SASU with a capital of 1 euro, registered under SIREN 953 122 868, which is the controller of your data. This Privacy Policy explains which data we process, why, who it is entrusted to and how long we keep it. Any question: <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>.</p>
    <h2>2. Data We Process</h2>
    <ul>
      <li><strong>Account:</strong> your email address and, if you chose a password, its hash (the password itself is never kept). If you sign in with Apple or Google, we keep only your email address and an identifier that service gives us for you: nothing else from your profile.</li>
      <li><strong>Account without an address:</strong> if you start without an account, an account is created without an email address or a password. It is reopened by a key made by your phone and kept in its secure storage; we keep only its fingerprint, never the key itself. On an iPhone or an iPad the key is also kept in iCloud Keychain: if you turned it on, Apple copies it, end-to-end encrypted, to your other Apple devices, where the app can offer to find these trackers again. An account has several keys once two accounts without an address were joined. For every account, we also keep the date the app last contacted it.</li>
      <li><strong>Connected devices:</strong> for each device signed in to your account, its kind (iPhone, iPad, Android or browser — never its model or its name) and the date it last contacted us, which the app shows you in “My data”.</li>
      <li><strong>Restore key (Android):</strong> on Android 9 or later, Google Play services make a restore key for the app, which Google copies to your next phone — by a direct transfer, or in the end-to-end encrypted Android backup if you turned it on — so that the app opens there already in your account, with or without an address. This key carries neither an address nor an account identifier. We keep only its public half and a random identifier, for as long as that phone's session is open: signing out, deleting your data, closing that session from another device (giving an account without an address an address or an Apple or Google sign-in from another device closes it too), or that session going unused for 18 months makes us forget it, and it then opens nothing. An account without an address is opened this way only on a phone that holds its copy.</li>
      <li><strong>Address and password:</strong> an address is proved by a 6-digit code sent to it, which opens its account or creates it; a password is optional. To limit guessing, we count failed sign-ins per address, whether or not it has an account. When the address of an account changes, its old, proved address receives a link that can undo it for 7 days.</li>
      <li><strong>Joining accounts:</strong> when you join an account from a phone without one, or take an address that belongs to another of your accounts, the two become one: the trackers, the purchases and their events, and the ways to sign in of one move to the other. Of the account that disappears, we keep only its identifier and that of the account that took it in, 24 months, so that a phone still holding its copy sends it to the right place. Two accounts without an address are joined in the same way when the app finds on your device the key of another of your accounts without an address and you ask for it.</li>
      <li><strong>Invitation:</strong> which invitation to create an account was shown (after 3, then 7 colored days), so that it is never shown again.</li>
      <li><strong>Premium offer:</strong> which of the occasional Premium offers were shown, when the last one was, how many times in a row you answered “Later” and when, and whether you asked us to show you none, so that each one comes once at most, not too often, and no more after you put several off in a row. To choose when to offer one, your phone reads your trackers (how many there are, the days colored, a Premium stat ready, a link between two trackers), on your phone only, never a Cycle tracker; our server learns only which offer was shown and your answer.</li>
      <li><strong>Account counts:</strong> every week, with no identifier at all, how many accounts were created, attached, joined, deleted or erased, how many sign-in codes were never typed, how many purchases were made without an account and how many Premium were taken back.</li>
      <li><strong>Tracker content:</strong> the trackers, colored days, legend entries and comments you create, and each tracker's settings (how you color it, whether its colors go from more to less, its reminder, the template it was made from, the color its Stats page's rhythm card follows). You choose what you write in them. To give the settings of a template to a tracker made before they existed, the server compares its legend's labels with the templates' once.</li>
      <li><strong>Health data (Cycle tracker):</strong> a Cycle tracker records the days of your periods and how heavy they are: health data. We keep them only with your explicit consent, asked before the tracker is made, and we keep the date of that consent with the tracker. They serve only to show them to you on your devices and, on your phone, to compute the Stats pages (its own, and its links with your other trackers) and the estimate of your next periods. They are never shared nor used for advertising, and a Cycle tracker is never counted in our statistics, except a technical check, without the account, that none was made without your consent. You withdraw your consent by deleting the tracker: its data are then erased, and gone from our backups 30 days later. That deletion does not reach a copy of the tracker another account holds: the account that a copy restored from a backup comes from (section 9), or an account that took a copy with a purchase (“Purchase made without an account” above). If you are under 15, ask a parent before accepting.</li>
      <li><strong>Reminders:</strong> if you turn them on, your phone itself shows them, at most twice a day. Their settings (on or off, the hours, whether to name your trackers) and what was scheduled stay on your phone; nothing about them is sent to our server, except the counters of section 7. They name your trackers only if you choose "Name my trackers" — and then on the lock screen too.</li>
      <li><strong>Widgets:</strong> while you are signed in, the app writes for its widgets, on your phone, a summary of your trackers that are not locked (their names, their colors and their labels, the days from December 25 of last year to January 31 of next year, and whether today and yesterday have a comment, never the comment itself), your theme, the app's language and your account's identifier; and, if you use reminders, their plan (when each comes and for which trackers, never its text), so that a widget can cancel the one it makes pointless. The summary and the plan are deleted when you sign out. A day you color from a widget waits on your phone (the tracker, the day, the color) until the app opens and takes it like a day colored in the app; it is deleted with the copy of your trackers on the phone. On Android, what the widgets read and the days waiting for the app are not in the app's Google backup, but what the app keeps once it has taken them is, like the rest of its data; on iPhone it can all be in your iCloud backup, like the rest of the app's data. Nothing about it is sent to our server, except the counters of section 7 and the days the app takes like its own. A widget shows your trackers on your home screen to whoever sees your phone unlocked; on iPhone the system can also show your widgets on the locked screen (Today View, StandBy), depending on your settings, and the app asks for the phone to be unlocked before a day is colored from one there; the lock screen widget shows only how many are colored. A Cycle tracker appears only in a widget where you choose it.</li>
      <li><strong>Settings:</strong> the theme, language and cursor you chose.</li>
      <li><strong>Purchases:</strong> the plan you bought, the store, the dates, the price and the store's country, whether it was a trial or a test purchase, why a subscription ended, the store's and RevenueCat's identifiers of the purchase, and the account it was bought under. We never have access to your payment information.</li>
      <li><strong>Purchase made without an account:</strong> we remember which accounts without an address carried each purchase, and which account made it. If that purchase then arrives on another phone (by restoring the purchases of the same Apple or Google account), that phone can take a copy of the trackers of those accounts without an address; it can neither change nor erase them. This memory goes with the account without an address, and when it gets an address or an Apple or Google sign-in. A purchase shared through Apple's Family Sharing never gives one.</li>
      <li><strong>Product events:</strong> see section 7.</li>
      <li><strong>Technical data:</strong> your IP address is used to limit abuse (counted in memory for 15 minutes) and is written to the server's log when a sign-in or a session token is refused.</li>
      <li><strong>Messages:</strong> what you write to us through the contact form or by email.</li>
    </ul>
    <h2>3. Why, and on What Basis</h2>
    <ul>
      <li><strong>To provide the service</strong> (performance of the contract): create your account, sign you in, keep your trackers and sync them across your devices, give you Premium when you buy it, and send you the service's emails (reset code, deletion confirmation).</li>
      <li><strong>To keep a Cycle tracker</strong> (your explicit consent, Article 9(2)(a) GDPR): the health data of section 2, for you alone.</li>
      <li><strong>To protect the service</strong> (legitimate interest): limit abuse and be able to notice an attack.</li>
      <li><strong>To improve the app</strong> (legitimate interest): the product events and usage statistics of section 7, the website audience measurement of section 6, and the measurement of sales.</li>
      <li><strong>To answer you</strong> (legitimate interest) when you write to us.</li>
      <li><strong>To offer Premium now and then</strong> (legitimate interest): the Premium offer of section 2. Write to us (section 13) and we show you none any more.</li>
      <li><strong>To fund the free version</strong> (your consent, where it is required): the banner ads of section 8. Google's advertising partners may also rely on their legitimate interest for some purposes; Google's form shows them, and you can refuse them one by one.</li>
    </ul>
    <p>We do <strong>not</strong> sell your data, draw no advertising profile from it and make no automated decision about you; only the moment of the Premium offer depends on how you use the app, and that is worked out on your phone (section 2). We send no marketing email.</p>
    <h2>4. Who Your Data Is Entrusted To</h2>
    <p>Nobody but us reads your data. These companies host or carry it on our behalf:</p>
    <ul>
      <li><strong>Vultr:</strong> the server, in France.</li>
      <li><strong>Cloudflare:</strong> the backups of the database, encrypted before they leave our server and stored in the European Union; and the forwarding of the emails you write to us.</li>
      <li><strong>Resend:</strong> the sending of our emails. Resend receives your address and the content of the email, and keeps them 30 days.</li>
      <li><strong>RevenueCat:</strong> keeping track of purchases. RevenueCat receives your account's identifier, your purchase receipts and technical information about your device, never your email address. Our server also asks it which purchases your account holds, to give you Premium, to move it when you restore a purchase on another account, or to give it back to you; when your account is deleted or erased, we ask RevenueCat to delete its customer.</li>
      <li><strong>Microsoft:</strong> the mailbox where the messages you write to us arrive.</li>
    </ul>
    <p>Resend and RevenueCat are in the United States: these transfers are covered by the European Commission's standard contractual clauses.</p>
    <p><strong>Apple and Google</strong> process on their own account what you entrust to them: signing in through them, if you choose to, your purchases (App Store or Google Play, depending on your device), and, if you turned them on, iCloud Keychain and your phone's backup (sections 2 and 9), as well as the restore key Android makes for the app (section 2). See <a href="https://www.apple.com/legal/privacy/" target="_blank">Apple's Privacy Policy</a> and <a href="https://policies.google.com/privacy" target="_blank">Google's Privacy Policy</a>.</p>
    <p>We use <strong>no third-party analytics tool</strong> or tracking script. Apart from these companies and the advertising described in section 8, your data is disclosed to no one.</p>
    <h2>5. Cookies</h2>
    <p>We use cookies for two things only: <strong>authentication</strong> (session tokens) and, if you refuse the website's audience measurement, remembering that choice (<code>dd_noaudience</code>, kept 13 months). No tracking or advertising cookies are used on the website.</p>
    <h2>6. Website Audience Measurement</h2>
    <p>We count the visits to this website ourselves, to know how many people come, from which site, and how many tap a store button. This measurement uses <strong>no cookie and no third-party tool</strong>. The site loads nothing from a third party: its fonts and images come from our own server.</p>
    <ul>
      <li><strong>What is counted:</strong> page views and taps on the store buttons, per day, with the site you came from (its domain name only, as your browser gives it or as the link you followed names it), whether that link carried a campaign tag (not the tag itself), the type of device and browser, the page language and the country.</li>
      <li><strong>What is not kept:</strong> your IP address and your browser's full identification are never written anywhere. They are used to find the country and, mixed with a random value that changes every day, to tell the visitors of one day apart; that mix stays in the server's memory until the end of the day at the latest. Nothing is linked to an account, and no visitor can be followed from one day to the next.</li>
      <li><strong>How long:</strong> daily counts are kept 25 months at most; after that only monthly totals remain.</li>
      <li><strong>Where:</strong> on our server, in France, and in the encrypted backups of its database. These figures are for Dian Dian only and are never shared.</li>
    </ul>
    <p>You can <a href="/privacy/audience?lang=en">refuse to be counted</a>. If your browser sends the "Global Privacy Control" or "Do Not Track" signal, you are not counted at all. The country is found with the database <a href="https://db-ip.com" target="_blank" rel="noopener">IP Geolocation by DB-IP</a>.</p>
    <h2 id="events">7. Product Events and Usage Statistics</h2>
    <p>To know where the app stops its users, it reports a few events to us, linked to your account.</p>
    <ul>
      <li><strong>What is reported:</strong> the name of a screen or an action — for example a limit of the free version being shown, the Premium screen opened, the formula chosen on the Premium screen, a purchase started then completed, cancelled, pending or failed, what the app says after a purchase or a restore, the invitation to create an account, the occasional Premium offers (shown, tapped, put off), the app being opened (once a day), how the reminders are answered (offered, accepted, tapped), the tips (shown, done, put away), the widgets on your home screen (which kinds, once a day), the app opened from one and the days colored from a widget (the day, never the color), the Stats page opened (free or Premium) or how its questions are answered (how a tracker is colored, the order of its colors, what an empty day means) —, the platform (iOS, Android), the app's version and the date. Never the content of your trackers.</li>
      <li><strong>Why:</strong> to adjust the limits of the free version and the Premium screen, and fix what gets in the way.</li>
      <li><strong>How long:</strong> 13 months at most, then they are deleted. They are deleted with your account if you delete it.</li>
      <li><strong>For whom:</strong> Dian Dian only. They are never shared.</li>
      <li><strong>Objecting:</strong> write to us at <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>. We then stop recording them for your account and delete those already received.</li>
    </ul>
    <p>We also compute statistics over all accounts together (number of accounts, of trackers, of days filled in, most common tracker titles, how many trackers are made from each template, counted without the account) to decide how the app evolves. They describe no one in particular, and a Cycle tracker is never counted in them.</p>
    <h2>8. Advertising</h2>
    <p>The free version of the app displays banner ads via <strong>Google AdMob</strong>. In the European Economic Area, the United Kingdom and Switzerland, the app asks for your consent before the first banner, with Google's form: you can accept, refuse, or choose purpose by purpose. If you refuse, Google shows only limited or non-personalized ads, depending on what you accepted. You can change your mind at any time in the app's settings, “Ad privacy choices”. Your choice is kept on your phone, not on our server. AdMob may collect your IP address (from which an approximate location is derived), device identifiers, usage data (the ads seen, your interactions with the app) and diagnostic data (crash logs, performance), within the limits of your choice where it is asked, which Google processes on its own account according to <a href="https://policies.google.com/privacy" target="_blank">Google's Privacy Policy</a>. On iPhone and iPad, the app does not ask for Apple's tracking permission: the device's advertising identifier is not read there. Premium users are not shown ads, and the app makes no ad request to Google for them.</p>
    <h2>9. Data Storage &amp; Security</h2>
    <p>Your data is stored on our server, hosted by Vultr in France. Passwords are hashed using Argon2. All connections are encrypted via HTTPS. The database is backed up every day; the backups are encrypted, stored in the European Union and kept 30 days. The app also keeps on your phone a full copy of your account (every tracker, colored day, legend and comment, of every year), and the changes you made offline until they reach our server. It is deleted when you sign out; if our server closes your session, it stays on the phone, hidden, until you sign in again to that account (signing in to another one deletes it). Like the rest of the app's data, it can be included in your phone's backups (iCloud, Google); on Android, only the app's databases (this copy among them) and its preferences go into the Google backup, never the key or the session. Android's restore key (section 2) is not in that backup of the app: Google Play services carry it apart. If the app finds such a copy without the key of its account (a phone restored from a backup), it sends it to our server, which makes an account without an address of it again; that account remembers which account it comes from, so that going back to it doubles nothing. If its account has received an identity meanwhile, the copy becomes an account without an address only at your request. Data deleted at your request never comes back this way: the copy is then erased from the phone.</p>
    <h2>10. Data Retention &amp; Deletion</h2>
    <ul>
      <li><strong>Account and content:</strong> as long as your account exists. You can <strong>delete your account and all data</strong> at any time from the app ("Delete my data" for an account created without an address, "Delete my account and my data" otherwise); the deletion is immediate. After it, the identifier of a deleted account (nothing else) is kept 24 months, so that a key or a copy restored on a phone does not bring it back.</li>
      <li><strong>Account without an address, unused:</strong> an account created without an address or an Apple or Google sign-in, that the app has not opened for 12 months, is erased with its trackers; with not a single coloured day, after 30 days. The delay runs from the later of its last opening and the end of the last purchase it carried, and never while such a purchase runs.</li>
      <li><strong>Backups:</strong> 30 days. A deleted account is therefore gone from the backups 30 days later.</li>
      <li><strong>Offline sync:</strong> the changes a phone sends, with our answer, 90 days (so that a change sent twice is never applied twice); the trace of a deleted tracker, legend or day (its identifier, none of its content), 24 months; both go with your account. When an account is deleted, joined with another one or given a sign-in from another device, when its password is changed or its other devices are logged out, a fingerprint of the closed sessions' tokens, with the reason and linked to no account, is kept 548 days so that those phones learn why.</li>
      <li><strong>Sign-in codes:</strong> the address, the fingerprint of the code and its tries, kept 24 hours after the last one sent; failed sign-ins per address, 24 hours after the last one; an address change and its undo link, 7 days.</li>
      <li><strong>Proof of an identity:</strong> 15 minutes, erased an hour later; the note that trackers were added from another device, 90 days.</li>
      <li><strong>Product events:</strong> 13 months at most.</li>
      <li><strong>Website audience measurement:</strong> daily counts for 25 months at most, then monthly totals only.</li>
      <li><strong>Server log:</strong> the IP address of a refused sign-in or session token stays there 6 months at most.</li>
      <li><strong>Messages you write to us:</strong> 3 years at most after the last exchange.</li>
      <li><strong>Purchases:</strong> as long as your account exists. A store subscription keeps renewing until you cancel it with Apple or Google, even after your account is deleted: the purchase events that then reach us are kept 13 months at most, linked to no account. Apple and Google keep their own record of your purchases, under their own rules; when your account is deleted or erased, we ask RevenueCat to delete its customer.</li>
    </ul>
    <h2>11. Your Rights</h2>
    <p>You can access your data, have it corrected or deleted, receive a copy of it, have its processing restricted, and object to the processing based on our legitimate interest (sections 6 and 7). Write to us at <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>: we answer within one month. If our answer does not satisfy you, you can lodge a complaint with the French data protection authority, the <a href="https://www.cnil.fr/fr/plaintes" target="_blank" rel="noopener">CNIL</a>, or with the authority of your country.</p>
    <h2>12. Changes</h2>
    <p>We may update this policy. Material changes will be communicated via email.</p>
    <h2>13. Contact</h2>
    <p>Questions? <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
  fr: `
    <h1>Politique de confidentialité</h1>
    <p class="subtitle">Dernière mise à jour : ${updatedOn('fr-FR')}</p>
    <h2>1. Introduction</h2>
    <p>Dian Dian est édité par OVERRIDE, SASU au capital de 1 euro, immatriculée sous le SIREN 953 122 868, qui est responsable du traitement de vos données. Cette politique explique quelles données nous traitons, pourquoi, à qui elles sont confiées et combien de temps nous les gardons. Pour toute question : <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>.</p>
    <h2>2. Données que nous traitons</h2>
    <ul>
      <li><strong>Compte :</strong> votre adresse e-mail et, si vous avez choisi un mot de passe, son empreinte (le mot de passe lui-même n'est jamais gardé). Si vous vous connectez avec Apple ou Google, nous ne gardons que votre adresse e-mail et un identifiant que ce service nous donne pour vous : rien d'autre de votre profil.</li>
      <li><strong>Compte sans adresse :</strong> si vous commencez sans compte, un compte est créé sans adresse e-mail ni mot de passe. Il est rouvert par une clé faite par votre téléphone et rangée dans son stockage sécurisé ; nous ne gardons que son empreinte, jamais la clé elle-même. Sur iPhone et iPad, la clé est aussi rangée dans le trousseau iCloud : si vous l'avez activé, Apple la recopie, chiffrée de bout en bout, sur vos autres appareils Apple, où l'app peut vous proposer de retrouver ces trackers. Un compte a plusieurs clés quand deux comptes sans adresse ont été réunis. Pour tous les comptes, nous gardons aussi la date du dernier contact de l'app.</li>
      <li><strong>Appareils connectés :</strong> pour chaque appareil connecté à votre compte, son type (iPhone, iPad, Android ou navigateur — jamais son modèle ni son nom) et la date de son dernier contact, que l'app vous montre dans « Mes données ».</li>
      <li><strong>Clé de restauration (Android) :</strong> sur Android 9 ou plus récent, les services Google Play créent pour l'app une clé de restauration, que Google recopie vers votre téléphone suivant — par transfert direct, ou dans la sauvegarde Android chiffrée de bout en bout si vous l'avez activée — pour que l'app s'y ouvre déjà dans votre compte, avec ou sans adresse. Cette clé ne porte ni adresse ni identifiant de compte. Nous n'en gardons que la moitié publique et un identifiant tiré au hasard, tant que la session de ce téléphone est ouverte : vous déconnecter, supprimer vos données, fermer cette session depuis un autre appareil (donner depuis un autre appareil une adresse ou une connexion Apple ou Google à un compte sans adresse la ferme aussi), ou ne plus utiliser cette session pendant 18 mois nous la fait oublier, et elle n'ouvre alors plus rien. Un compte sans adresse ne s'ouvre ainsi que sur un téléphone qui en garde la copie.</li>
      <li><strong>Adresse et mot de passe :</strong> une adresse est prouvée par un code à 6 chiffres qui lui est envoyé, qui ouvre son compte ou le crée ; le mot de passe est facultatif. Pour limiter les essais au hasard, nous comptons les connexions échouées par adresse, qu'elle ait un compte ou non. Quand l'adresse d'un compte change, son ancienne adresse prouvée reçoit un lien qui permet de l'annuler pendant 7 jours.</li>
      <li><strong>Réunir des comptes :</strong> quand vous rejoignez un compte depuis un téléphone sans compte, ou que vous prenez une adresse qui appartient à un autre de vos comptes, les deux n'en font plus qu'un : les trackers, les achats et leurs événements, et les façons de se connecter de l'un passent sur l'autre. Du compte qui disparaît, nous ne gardons que son identifiant et celui du compte qui l'a absorbé, 24 mois, pour qu'un téléphone qui en garde la copie l'envoie au bon endroit. Deux comptes sans adresse se réunissent de la même façon quand l'app trouve sur votre appareil la clé d'un autre de vos comptes sans adresse et que vous le demandez.</li>
      <li><strong>Invitation :</strong> laquelle des invitations à créer un compte a été montrée (après 3, puis 7 jours coloriés), pour ne jamais la remontrer.</li>
      <li><strong>Proposition Premium :</strong> lesquelles des propositions Premium occasionnelles ont été montrées, quand la dernière l'a été, combien de fois de suite vous avez répondu « Plus tard » et quand, et si vous nous avez demandé de ne plus en montrer, pour que chacune vienne une fois au plus, pas trop souvent, et plus du tout après plusieurs refus de suite. Pour choisir quand en proposer une, votre téléphone lit vos trackers (combien il y en a, les jours coloriés, une stat Premium prête, un lien entre deux trackers), sur le téléphone seulement, jamais avec un tracker Cycle ; notre serveur n'apprend que la proposition montrée et votre réponse.</li>
      <li><strong>Comptage des comptes :</strong> chaque semaine, sans aucun identifiant, combien de comptes ont été créés, rattachés, réunis, supprimés ou effacés, combien de codes de connexion n'ont jamais été saisis, combien d'achats ont été faits sans compte et combien de Premium ont été repris.</li>
      <li><strong>Contenu de vos trackers :</strong> les trackers, les jours coloriés, les légendes et les commentaires que vous créez, et les réglages de chaque tracker (comment vous le coloriez, si ses couleurs vont du plus au moins, son rappel, le modèle dont il vient, la couleur que suit la carte du rythme de sa page Stats). Vous choisissez ce que vous y notez. Pour donner les réglages d'un modèle à un tracker créé avant qu'ils existent, le serveur compare une fois les libellés de sa légende à ceux des modèles.</li>
      <li><strong>Données de santé (tracker Cycle) :</strong> un tracker Cycle note les jours de vos règles et leur intensité : des données de santé. Nous ne les gardons qu'avec votre consentement explicite, demandé avant de créer le tracker, et nous gardons avec le tracker la date de ce consentement. Elles servent seulement à vous les montrer sur vos appareils et, sur votre téléphone, à calculer les pages Stats (la sienne, et ses liens avec vos autres trackers) et l'estimation de vos prochaines règles. Elles ne sont jamais partagées ni utilisées pour la publicité, et un tracker Cycle n'est jamais compté dans nos statistiques, sauf une vérification technique, sans le compte, qu'aucun n'a été créé sans votre consentement. Vous retirez votre consentement en supprimant le tracker : ses données sont alors effacées, et disparaissent de nos sauvegardes 30 jours plus tard. Cette suppression n'atteint pas une copie du tracker qu'un autre compte détient : le compte d'où vient une copie restaurée depuis une sauvegarde (section 9), ou un compte qui a pris une copie avec un achat (« Achat fait sans compte » ci-dessus). Si vous avez moins de 15 ans, demandez à un parent avant d'accepter.</li>
      <li><strong>Rappels :</strong> si vous les activez, c'est votre téléphone lui-même qui les affiche, deux fois par jour au plus. Leurs réglages (activés ou non, les heures, nommer vos trackers ou non) et ce qui a été programmé restent sur votre téléphone ; rien n'en est envoyé à notre serveur, sauf les compteurs de la section 7. Ils ne nomment vos trackers que si vous choisissez « Nommer mes trackers » — et alors sur l'écran verrouillé aussi.</li>
      <li><strong>Widgets :</strong> tant que vous êtes connecté, l'app écrit pour ses widgets, sur votre téléphone, un résumé de vos trackers non verrouillés (leurs noms, leurs couleurs et leurs libellés, les jours du 25 décembre de l'an passé au 31 janvier de l'an prochain, et si aujourd'hui et hier ont un commentaire, jamais le commentaire lui-même), votre thème, la langue de l'app et l'identifiant de votre compte ; et, si vous utilisez les rappels, leur programme (quand chacun arrive et pour quels trackers, jamais son texte), pour qu'un widget puisse annuler celui qu'il rend inutile. Le résumé et le programme sont effacés quand vous vous déconnectez. Un jour que vous coloriez depuis un widget attend sur votre téléphone (le tracker, le jour, la couleur) jusqu'à ce que l'app s'ouvre et le prenne comme un jour colorié dans l'app ; il est effacé avec la copie de vos trackers sur le téléphone. Sur Android, ce que lisent les widgets et les jours qui attendent l'app ne sont pas dans la sauvegarde Google de l'app, mais ce que l'app en garde une fois qu'elle les a pris y est, comme le reste de ses données ; sur iPhone, tout cela peut être dans votre sauvegarde iCloud, comme le reste des données de l'app. Rien n'en est envoyé à notre serveur, sauf les compteurs de la section 7 et les jours que l'app prend comme les siens. Un widget montre vos trackers sur votre écran d'accueil à qui voit votre téléphone déverrouillé ; sur iPhone, le système peut aussi montrer vos widgets sur l'écran verrouillé (affichage du jour, mode En veille), selon vos réglages, et l'app demande que le téléphone soit déverrouillé avant qu'un jour y soit colorié depuis un widget ; celui de l'écran verrouillé ne montre que combien sont coloriés. Un tracker Cycle n'apparaît que dans un widget où vous le choisissez.</li>
      <li><strong>Réglages :</strong> le thème, la langue et le curseur choisis.</li>
      <li><strong>Achats :</strong> la formule achetée, le store, les dates, le prix et le pays du store, s'il s'agissait d'un essai ou d'un achat de test, pourquoi un abonnement a pris fin, les identifiants de l'achat chez le store et chez RevenueCat, et le compte sous lequel il a été fait. Nous n'avons jamais accès à votre moyen de paiement.</li>
      <li><strong>Achat fait sans compte :</strong> nous retenons quels comptes sans adresse ont porté chaque achat, et quel compte l'a fait. Si cet achat arrive ensuite sur un autre téléphone (en restaurant les achats du même compte Apple ou Google), celui-ci peut prendre une copie des trackers de ces comptes sans adresse ; il ne peut ni les modifier ni les effacer. Ce souvenir part avec le compte sans adresse, et quand il reçoit une adresse ou une connexion Apple ou Google. Un achat partagé par le Partage familial d'Apple n'en donne jamais.</li>
      <li><strong>Événements produit :</strong> voir la section 7.</li>
      <li><strong>Données techniques :</strong> votre adresse IP sert à limiter les abus (elle est comptée en mémoire pendant 15 minutes) et est écrite dans le journal du serveur quand une connexion ou un jeton de session est refusé.</li>
      <li><strong>Messages :</strong> ce que vous nous écrivez par le formulaire de contact ou par e-mail.</li>
    </ul>
    <h2>3. Pourquoi, et sur quelle base</h2>
    <ul>
      <li><strong>Pour fournir le service</strong> (exécution du contrat) : créer votre compte, vous y connecter, garder vos trackers et les synchroniser entre vos appareils, vous donner Premium quand vous l'achetez, et vous envoyer les e-mails du service (code de réinitialisation, confirmation de suppression).</li>
      <li><strong>Pour garder un tracker Cycle</strong> (votre consentement explicite, article 9, paragraphe 2, a) du RGPD) : les données de santé de la section 2, qui ne servent qu'à vous.</li>
      <li><strong>Pour protéger le service</strong> (intérêt légitime) : limiter les abus et pouvoir constater une attaque.</li>
      <li><strong>Pour améliorer l'app</strong> (intérêt légitime) : les événements produit et les statistiques d'usage de la section 7, la mesure d'audience du site de la section 6, et la mesure des ventes.</li>
      <li><strong>Pour vous répondre</strong> (intérêt légitime) quand vous nous écrivez.</li>
      <li><strong>Pour proposer Premium de temps en temps</strong> (intérêt légitime) : la proposition Premium de la section 2. Écrivez-nous (section 13) et nous ne vous en montrons plus.</li>
      <li><strong>Pour financer la version gratuite</strong> (votre consentement, là où il est requis) : les bannières publicitaires de la section 8. Les partenaires publicitaires de Google peuvent aussi invoquer leur intérêt légitime pour certaines finalités ; le formulaire de Google les affiche, et vous pouvez les refuser une à une.</li>
    </ul>
    <p>Nous ne <strong>vendons pas</strong> vos données, n'en tirons aucun profil publicitaire et ne prenons aucune décision automatisée qui vous concerne ; seul le moment de la proposition Premium dépend de votre usage de l'app, et ce calcul se fait sur votre téléphone (section 2). Nous n'envoyons aucun e-mail publicitaire.</p>
    <h2>4. À qui vos données sont confiées</h2>
    <p>Personne d'autre que nous ne lit vos données. Ces sociétés les hébergent ou les transportent pour notre compte :</p>
    <ul>
      <li><strong>Vultr :</strong> le serveur, en France.</li>
      <li><strong>Cloudflare :</strong> les sauvegardes de la base, chiffrées avant de quitter notre serveur et stockées dans l'Union européenne ; et l'acheminement des e-mails que vous nous écrivez.</li>
      <li><strong>Resend :</strong> l'envoi de nos e-mails. Resend reçoit votre adresse et le contenu de l'e-mail, et les garde 30 jours.</li>
      <li><strong>RevenueCat :</strong> le suivi des achats. RevenueCat reçoit l'identifiant de votre compte, vos reçus d'achat et des informations techniques sur votre appareil, jamais votre adresse e-mail. Notre serveur lui demande aussi quels achats porte votre compte, pour vous donner Premium, le déplacer quand vous restaurez un achat sur un autre compte, ou vous le rendre ; quand votre compte est supprimé ou effacé, nous demandons à RevenueCat d'effacer le client correspondant.</li>
      <li><strong>Microsoft :</strong> la boîte où arrivent les messages que vous nous écrivez.</li>
    </ul>
    <p>Resend et RevenueCat sont aux États-Unis : ces transferts sont encadrés par les clauses contractuelles types de la Commission européenne.</p>
    <p><strong>Apple et Google</strong> traitent pour leur propre compte ce que vous leur confiez : la connexion par leur service, si vous la choisissez, vos achats (App Store ou Google Play, selon votre appareil), et, si vous les avez activés, le trousseau iCloud et la sauvegarde de votre téléphone (sections 2 et 9), ainsi que la clé de restauration qu'Android crée pour l'app (section 2). Voir la <a href="https://www.apple.com/legal/privacy/" target="_blank">Politique de confidentialité d'Apple</a> et la <a href="https://policies.google.com/privacy" target="_blank">Politique de confidentialité de Google</a>.</p>
    <p>Nous n'utilisons <strong>aucun outil d'analyse tiers</strong> ni script de suivi. En dehors de ces sociétés et de la publicité décrite en section 8, vos données ne sont communiquées à personne.</p>
    <h2>5. Cookies</h2>
    <p>Nous utilisons des cookies pour deux choses seulement : <strong>l'authentification</strong> (jetons de session) et, si vous refusez la mesure d'audience du site, retenir ce choix (<code>dd_noaudience</code>, gardé 13 mois). Aucun cookie de suivi ou publicitaire n'est utilisé sur le site web.</p>
    <h2>6. Mesure d'audience du site</h2>
    <p>Nous comptons nous-mêmes les visites de ce site, pour savoir combien de personnes viennent, depuis quel site, et combien touchent un bouton vers un store. Cette mesure n'utilise <strong>aucun cookie ni outil tiers</strong>. Le site ne charge rien chez un tiers : ses polices et ses images viennent de notre serveur.</p>
    <ul>
      <li><strong>Ce qui est compté :</strong> les affichages de la page et les clics vers les stores, par jour, avec le site d'où vous venez (son nom de domaine seulement, tel que votre navigateur le donne ou que le lien suivi le désigne), le fait que ce lien portait ou non un marquage de campagne (pas le marquage lui-même), le type d'appareil et de navigateur, la langue de la page et le pays.</li>
      <li><strong>Ce qui n'est pas gardé :</strong> votre adresse IP et l'identification complète de votre navigateur ne sont jamais écrites nulle part. Elles servent à trouver le pays et, mêlées à une valeur tirée au hasard qui change chaque jour, à distinguer les visiteurs d'une même journée ; ce mélange reste dans la mémoire du serveur jusqu'à la fin de la journée au plus tard. Rien n'est relié à un compte, et aucun visiteur ne peut être suivi d'un jour à l'autre.</li>
      <li><strong>Combien de temps :</strong> les comptes par jour sont gardés 25 mois au plus ; ensuite il ne reste que des totaux par mois.</li>
      <li><strong>Où :</strong> sur notre serveur, en France, et dans les sauvegardes chiffrées de sa base de données. Ces chiffres ne servent qu'à Dian Dian et ne sont jamais partagés.</li>
    </ul>
    <p>Vous pouvez <a href="/privacy/audience?lang=fr">refuser d'être compté</a>. Si votre navigateur envoie le signal « Global Privacy Control » ou « Do Not Track », vous n'êtes pas compté du tout. Le pays est trouvé avec la base <a href="https://db-ip.com" target="_blank" rel="noopener">IP Geolocation by DB-IP</a>.</p>
    <h2 id="events">7. Événements produit et statistiques d'usage</h2>
    <p>Pour savoir où l'app arrête ses utilisateurs, elle nous signale quelques événements, liés à votre compte.</p>
    <ul>
      <li><strong>Ce qui est signalé :</strong> le nom d'un écran ou d'une action — par exemple une limite de la version gratuite affichée, l'écran Premium ouvert, la formule choisie dans l'écran Premium, un achat lancé puis réussi, annulé, en attente ou en échec, ce que dit l'app après un achat ou une restauration, l'invitation à créer un compte, les propositions Premium occasionnelles (montrées, touchées, remises à plus tard), l'ouverture de l'app (une fois par jour), la réponse aux rappels (proposés, acceptés, touchés), les astuces (montrées, réussies, rangées), les widgets posés sur votre écran d'accueil (quelles sortes, une fois par jour), l'app ouverte depuis l'un d'eux et les jours coloriés depuis un widget (le jour, jamais la couleur), la page Stats ouverte (gratuite ou Premium) ou la réponse à ses questions (comment un tracker se colorie, l'ordre de ses couleurs, ce que veut dire un jour vide) —, la plateforme (iOS, Android), la version de l'app et la date. Jamais le contenu de vos trackers.</li>
      <li><strong>Pourquoi :</strong> régler les limites de la version gratuite et l'écran Premium, et corriger ce qui gêne.</li>
      <li><strong>Combien de temps :</strong> 13 mois au plus, puis ils sont effacés. Ils sont effacés avec votre compte si vous le supprimez.</li>
      <li><strong>Pour qui :</strong> Dian Dian seulement. Ils ne sont jamais partagés.</li>
      <li><strong>Vous y opposer :</strong> écrivez-nous à <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>. Nous arrêtons alors de les enregistrer pour votre compte et effaçons ceux déjà reçus.</li>
    </ul>
    <p>Nous calculons aussi des statistiques sur l'ensemble des comptes (nombre de comptes, de trackers, de jours remplis, titres de trackers les plus fréquents, nombre de trackers créés depuis chaque modèle, comptés sans le compte) pour décider de l'évolution de l'app. Elles ne décrivent personne en particulier, et un tracker Cycle n'y est jamais compté.</p>
    <h2>8. Publicité</h2>
    <p>La version gratuite de l'application affiche des bannières publicitaires via <strong>Google AdMob</strong>. Dans l'Espace économique européen, au Royaume-Uni et en Suisse, l'application vous demande votre accord avant la première bannière, avec le formulaire de Google : vous pouvez accepter, refuser, ou choisir finalité par finalité. Si vous refusez, Google n'affiche que des annonces limitées ou non personnalisées, selon ce que vous avez accepté. Vous pouvez changer d'avis à tout moment dans les réglages de l'application, « Choix publicitaires ». Votre choix est gardé sur votre téléphone, pas sur notre serveur. AdMob peut collecter votre adresse IP (dont se déduit une position approximative), des identifiants d'appareil, des données d'utilisation (les annonces vues, vos interactions avec l'application) et des données de diagnostic (plantages, performances), dans les limites de votre choix là où il est demandé, que Google traite pour son propre compte conformément à la <a href="https://policies.google.com/privacy" target="_blank">Politique de confidentialité de Google</a>. Sur iPhone et iPad, l'application ne demande pas l'autorisation de suivi d'Apple : l'identifiant publicitaire de l'appareil n'y est pas lu. Les utilisateurs Premium ne voient pas de publicités, et l'application ne fait pour eux aucune demande publicitaire à Google.</p>
    <h2>9. Stockage et sécurité</h2>
    <p>Vos données sont stockées sur notre serveur, hébergé par Vultr en France. Les mots de passe sont hachés avec Argon2. Toutes les connexions sont chiffrées via HTTPS. La base est sauvegardée chaque jour ; les sauvegardes sont chiffrées, stockées dans l'Union européenne et gardées 30 jours. L'app garde aussi sur votre téléphone une copie complète de votre compte (tous vos trackers, jours coloriés, légendes et commentaires, de toutes les années), et les modifications faites hors ligne jusqu'à ce qu'elles atteignent notre serveur. Elle est effacée quand vous vous déconnectez ; si notre serveur ferme votre session, elle reste sur le téléphone, cachée, jusqu'à ce que vous vous reconnectiez à ce compte (se connecter à un autre l'efface). Comme le reste des données de l'app, elle peut être incluse dans les sauvegardes de votre téléphone (iCloud, Google) ; sur Android, seules les bases de données de l'app (dont cette copie) et ses préférences entrent dans la sauvegarde Google, jamais la clé ni la session. La clé de restauration d'Android (section 2) n'est pas dans cette sauvegarde de l'app : les services Google Play la portent à part. Si l'app retrouve une telle copie sans la clé de son compte (un téléphone restauré depuis une sauvegarde), elle l'envoie à notre serveur, qui en refait un compte sans adresse ; ce compte retient de quel compte il vient, pour y revenir sans rien doubler. Si son compte a reçu une identité entre-temps, la copie ne devient un compte sans adresse qu'à votre demande. Des données supprimées à votre demande ne reviennent jamais ainsi : la copie est alors effacée du téléphone.</p>
    <h2>10. Conservation et suppression</h2>
    <ul>
      <li><strong>Compte et contenu :</strong> tant que votre compte existe. Vous pouvez <strong>supprimer votre compte et toutes vos données</strong> à tout moment depuis l'application (« Supprimer mes données » pour un compte créé sans adresse, « Supprimer mon compte et mes données » sinon) ; la suppression est immédiate. Ensuite, l'identifiant d'un compte supprimé (rien d'autre) est gardé 24 mois, pour qu'une clé ou une copie restaurée sur un téléphone ne le fasse pas revivre.</li>
      <li><strong>Compte sans adresse inutilisé :</strong> un compte créé sans adresse ni connexion Apple ou Google, que l'app n'a pas rouvert depuis 12 mois, est effacé avec ses trackers ; sans un seul jour colorié, après 30 jours. Le délai part du plus tardif de sa dernière ouverture et de la fin du dernier achat qu'il a porté, et ne court jamais tant qu'un tel achat est en cours.</li>
      <li><strong>Sauvegardes :</strong> 30 jours. Un compte supprimé a donc disparu des sauvegardes 30 jours plus tard.</li>
      <li><strong>Synchronisation hors ligne :</strong> les modifications qu'un téléphone envoie, avec notre réponse, 90 jours (pour qu'une modification envoyée deux fois ne soit jamais appliquée deux fois) ; la trace d'un tracker, d'une légende ou d'un jour supprimés (son identifiant, rien de son contenu), 24 mois ; les deux partent avec votre compte. À la suppression d'un compte, quand il est réuni avec un autre ou reçoit un identifiant depuis un autre appareil, quand son mot de passe change ou que ses autres appareils sont déconnectés, une empreinte des jetons des sessions fermées, avec la raison et sans lien avec un compte, est gardée 548 jours pour que ces téléphones sachent pourquoi.</li>
      <li><strong>Codes de connexion :</strong> l'adresse, l'empreinte du code et ses essais, gardés 24 heures après le dernier envoi ; les connexions échouées par adresse, 24 heures après la dernière ; un changement d'adresse et son lien d'annulation, 7 jours.</li>
      <li><strong>Preuve d'une identité :</strong> 15 minutes, effacée une heure après ; l'avis que des trackers ont été ajoutés depuis un autre appareil, 90 jours.</li>
      <li><strong>Événements produit :</strong> 13 mois au plus.</li>
      <li><strong>Mesure d'audience du site :</strong> les comptes par jour pendant 25 mois au plus, puis seulement des totaux par mois.</li>
      <li><strong>Journal du serveur :</strong> l'adresse IP d'une connexion ou d'un jeton de session refusés y reste 6 mois au plus.</li>
      <li><strong>Messages que vous nous écrivez :</strong> 3 ans au plus après le dernier échange.</li>
      <li><strong>Achats :</strong> tant que votre compte existe. Un abonnement continue de se renouveler tant que vous ne l'annulez pas chez Apple ou Google, même après la suppression de votre compte : les événements d'achat qui nous parviennent alors sont gardés 13 mois au plus, sans lien avec un compte. Apple et Google gardent leur propre historique de vos achats, selon leurs règles ; quand votre compte est supprimé ou effacé, nous demandons à RevenueCat d'effacer le client correspondant.</li>
    </ul>
    <h2>11. Vos droits</h2>
    <p>Vous pouvez accéder à vos données, les faire corriger ou effacer, en recevoir une copie, en faire limiter le traitement, et vous opposer aux traitements fondés sur notre intérêt légitime (sections 6 et 7). Écrivez-nous à <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a> : nous répondons sous un mois. Si notre réponse ne vous convient pas, vous pouvez saisir la <a href="https://www.cnil.fr/fr/plaintes" target="_blank" rel="noopener">CNIL</a> ou l'autorité de protection des données de votre pays.</p>
    <h2>12. Modifications</h2>
    <p>Nous pouvons mettre à jour cette politique. Les changements importants seront communiqués par e-mail.</p>
    <h2>13. Contact</h2>
    <p>Questions ? <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
  'zh-CN': `
    <h1>隐私政策</h1>
    <p class="subtitle">最后更新：${updatedOn('zh-CN')}</p>
    <h2>1. 简介</h2>
    <p>点点由 OVERRIDE 公司（SASU，注册资本1欧元，SIREN 953 122 868）发布，该公司是您数据的控制者。本隐私政策说明我们处理哪些数据、为什么处理、交给谁保管以及保留多久。如有疑问，请联系 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>。</p>
    <h2>2. 我们处理的数据</h2>
    <ul>
      <li><strong>账户：</strong>您的电子邮箱；如果您设置了密码，我们只保存其哈希值（密码本身从不保存）。如果您使用 Apple 或 Google 登录，我们只保存您的电子邮箱以及该服务为您提供的一个标识符，不保存您个人资料中的其他内容。</li>
      <li><strong>无邮箱的账户：</strong>如果您不使用账户直接开始，我们会创建一个无需电子邮箱、也没有密码的账户。它由您的手机生成并保存在其安全存储中的密钥重新打开；我们只保存它的指纹，从不保存密钥本身。在 iPhone 和 iPad 上，密钥还会保存在 iCloud 钥匙串中：如果您已开启它，Apple 会以端到端加密的方式把密钥复制到您的其他 Apple 设备上，应用可以在那里提议找回这些追踪器。两个无邮箱的账户合并后，一个账户会有多个密钥。对于所有账户，我们还会保存应用最后一次联系该账户的日期。</li>
      <li><strong>已连接的设备：</strong>对于登录您账户的每台设备，我们保存它的类型（iPhone、iPad、Android 或浏览器——绝不保存型号或名称）和它最后一次联系我们的日期，应用会在“我的数据”中向您显示。</li>
      <li><strong>恢复密钥（Android）：</strong>在 Android 9 或更高版本上，Google Play 服务会为应用创建一个恢复密钥，Google 会将它复制到您的下一部手机——通过直接传输，或者（如果您已开启）通过端到端加密的 Android 备份——这样应用在新手机上打开时已进入您的账户，无论该账户是否有邮箱。该密钥不包含任何邮箱地址或账户标识符。我们只保存它的公开部分和一个随机标识符，且仅在该手机的会话保持打开期间保存：您退出登录、删除您的数据、从其他设备关闭该会话（从其他设备为无邮箱的账户添加邮箱或 Apple、Google 登录也会关闭它），或该会话连续 18 个月未被使用后，我们即将其删除，它便无法再打开任何账户。无邮箱的账户只会在保存着它的副本的手机上通过这种方式打开。</li>
      <li><strong>邮箱与密码：</strong>邮箱通过发送到该邮箱的 6 位验证码证明，该验证码会打开或创建对应账户；密码是可选的。为限制随意猜测，我们会记录每个邮箱的登录失败次数，无论该邮箱是否有账户。账户更换邮箱时，旧的已验证邮箱会收到一封 7 天内可撤销该更改的链接。</li>
      <li><strong>合并账户：</strong>当您在没有账户的手机上加入一个账户，或使用一个属于您另一个账户的邮箱时，两个账户会合二为一：一个账户的追踪器、购买记录及其事件、登录方式都会转到另一个账户。对于消失的账户，我们只保留它的标识符和吸收它的账户的标识符，保留 24 个月，以便仍保有其副本的手机把它发送到正确的地方。当应用在您的设备上找到您另一个无邮箱账户的密钥，并且您提出要求时，两个无邮箱的账户也会以同样的方式合并。</li>
      <li><strong>邀请：</strong>已显示过哪一次创建账户的邀请（在 3 个、然后 7 个上色日之后），以便不再重复显示。</li>
      <li><strong>高级版推荐：</strong>已显示过哪些偶尔的高级版推荐、最近一次的时间、您连续几次选择“以后再说”及其时间，以及您是否要求我们不再显示，以便每一种最多显示一次、不会太频繁，并在您连续多次拒绝后不再显示。为了决定何时推荐，您的手机会读取您的追踪器（数量、上色的日子、一项已就绪的高级版统计、两个追踪器之间的关联），仅在您的手机上，绝不读取“生理期”追踪器；我们的服务器只知道显示了哪一项推荐以及您的回应。</li>
      <li><strong>账户计数：</strong>每周统计，不含任何标识符：创建、关联、合并、删除或清除了多少账户，多少登录验证码从未被输入，多少购买是在没有账户的情况下进行的，以及多少高级版被取回。</li>
      <li><strong>追踪器内容：</strong>您创建的追踪器、上色的日期、图例和备注，以及每个追踪器的设置（上色方式、颜色是否从多到少、提醒、来自哪个模板、统计页面的节奏卡片跟随的颜色）。记录什么由您决定。为了把模板的设置赋予在设置出现之前创建的追踪器，服务器会将其图例的标签与模板比对一次。</li>
      <li><strong>健康数据（“生理期”追踪器）：</strong>“生理期”追踪器记录您的经期日子和经量：这是健康数据。我们只在您明确同意后才保存这些数据——创建追踪器之前会征求您的同意——并将同意的日期与追踪器一起保存。这些数据只用于在您的设备上向您显示，以及在您的手机上计算统计页面（它自己的，以及它与您其他追踪器之间的关联）和对下次经期的估算。它们绝不会被分享，也绝不会用于广告，“生理期”追踪器也绝不会计入我们的统计；唯一的例外是一项不关联账户的技术检查，用于确认没有追踪器在未经您同意的情况下被创建。您删除该追踪器即撤回同意：其数据随即被删除，30 天后也会从我们的备份中消失。该删除不会影响其他账户持有的该追踪器副本：从备份恢复的副本所来自的账户（第 9 节），或通过购买获得副本的账户（上文的“未使用账户进行的购买”）。如果您未满 15 岁，请在同意前先询问父母。</li>
      <li><strong>提醒：</strong>如果您开启提醒，由您的手机自己显示，每天最多两次。提醒的设置（是否开启、时间、是否显示追踪器名称）和已安排的内容都只保存在您的手机上；除了第 7 节的计数之外，不会发送到我们的服务器。只有当您选择“显示追踪器名称”时，提醒才会显示您的追踪器名称，锁屏上也会显示。</li>
      <li><strong>小组件：</strong>在您登录期间，应用会在您的手机上为小组件写入一份摘要，包括您未锁定的追踪器（名称、颜色及其标签、从去年12月25日到明年1月31日的日子，以及今天和昨天是否有评论，从不包括评论本身）、您的主题、应用语言和您账户的标识符；如果您使用提醒，还会写入提醒的安排（每条提醒何时到来、针对哪些追踪器，从不包括提醒的文字），以便小组件取消它让变得多余的提醒。您退出登录时，摘要和提醒安排会被删除。您通过小组件上色的日子会留在您的手机上（追踪器、日期、颜色），直到应用打开，并像在应用里上色的日子一样接收它；它会随手机上的追踪器副本一起被删除。在 Android 上，小组件读取的内容和等待应用接收的日子不在应用的 Google 备份中，但应用接收之后保留的内容与其他数据一样在备份中；在 iPhone 上，这些都可能与应用的其他数据一样包含在您的 iCloud 备份中。除了第 7 节的计数和应用像自己的数据一样接收的日子之外，不会发送到我们的服务器。小组件会在主屏幕上向看到您已解锁手机的人显示您的追踪器；在 iPhone 上，系统还可以根据您的设置在锁定的屏幕上（“今天”视图、“待机显示”）显示您的小组件，应用会要求先解锁手机，才能在那里通过小组件上色；锁屏小组件只显示已上色的数量。“生理期”追踪器只会出现在您选择了它的小组件中。</li>
      <li><strong>设置：</strong>您选择的主题、语言和光标。</li>
      <li><strong>购买：</strong>所购方案、应用商店、日期、价格和商店所在的国家/地区，是否为试用或测试购买，订阅结束的原因，该购买在商店和 RevenueCat 的标识符，以及进行购买的账户。我们无法获取您的支付信息。</li>
      <li><strong>未使用账户进行的购买：</strong>我们会记住哪些没有地址的账户承载过每一笔购买，以及由哪个账户进行了购买。如果这笔购买之后出现在另一部手机上（通过恢复同一 Apple 或 Google 账号的购买），那部手机可以获取这些没有地址的账户中追踪器的副本，但不能修改或删除它们。这份记录会随没有地址的账户一同删除，也会在该账户获得地址或 Apple、Google 登录方式时删除。通过 Apple 家人共享分享的购买绝不会提供副本。</li>
      <li><strong>产品事件：</strong>见第 7 节。</li>
      <li><strong>技术数据：</strong>您的 IP 地址用于限制滥用（在内存中统计 15 分钟），并在登录或会话令牌被拒绝时写入服务器日志。</li>
      <li><strong>消息：</strong>您通过联系表单或电子邮件写给我们的内容。</li>
    </ul>
    <h2>3. 处理目的与依据</h2>
    <ul>
      <li><strong>提供服务</strong>（履行合同）：创建账户、登录、保存您的追踪器并在您的设备间同步、在您购买后提供高级版，以及发送服务邮件（重置验证码、删除确认）。</li>
      <li><strong>保存“生理期”追踪器</strong>（您的明确同意，GDPR 第 9 条第 2 款 (a) 项）：第 2 节所述的健康数据，只为您所用。</li>
      <li><strong>保护服务</strong>（正当利益）：限制滥用并能够发现攻击。</li>
      <li><strong>改进应用</strong>（正当利益）：第 7 节所述的产品事件和使用统计、第 6 节所述的网站访问统计，以及销售统计。</li>
      <li><strong>回复您</strong>（正当利益）：当您写信给我们时。</li>
      <li><strong>不时向您推荐高级版</strong>（正当利益）：第 2 节所述的高级版推荐。写信给我们（第 13 节），我们就不再向您显示。</li>
      <li><strong>为免费版提供资金</strong>（在需要时，基于您的同意）：第 8 节所述的横幅广告。Google 的广告合作伙伴也可能基于其正当利益处理某些用途；Google 的表单会列出这些用途，您可以逐项拒绝。</li>
    </ul>
    <p>我们<strong>不会</strong>出售您的数据，不会据此建立广告画像，也不会对您做出任何自动化决定；只有高级版推荐出现的时机取决于您使用应用的情况，而这在您的手机上计算（第 2 节）。我们不发送任何广告邮件。</p>
    <h2>4. 数据交给谁保管</h2>
    <p>除我们之外，没有人会查看您的数据。以下公司代我们托管或传输数据：</p>
    <ul>
      <li><strong>Vultr：</strong>服务器，位于法国。</li>
      <li><strong>Cloudflare：</strong>数据库备份（离开我们的服务器前已加密，存储在欧盟境内）；以及转发您写给我们的电子邮件。</li>
      <li><strong>Resend：</strong>发送我们的电子邮件。Resend 会收到您的邮箱地址和邮件内容，并保留 30 天。</li>
      <li><strong>RevenueCat：</strong>跟踪购买状态。RevenueCat 会收到您的账户标识符、购买凭证以及您设备的技术信息，绝不会收到您的电子邮箱。我们的服务器也会向它查询您的账户持有哪些购买，以便为您开通高级版、在您于另一个账户恢复购买时转移它，或把它还给您；当您的账户被删除或清除时，我们会要求 RevenueCat 删除对应的客户记录。</li>
      <li><strong>Microsoft：</strong>接收您写给我们的消息的邮箱。</li>
    </ul>
    <p>Resend 和 RevenueCat 位于美国：这些数据传输受欧盟委员会标准合同条款的约束。</p>
    <p><strong>Apple 和 Google</strong> 自行负责处理您交给它们的数据：通过它们登录（如果您选择这样做）、您的购买（App Store 或 Google Play，取决于您的设备），以及您已开启的 iCloud 钥匙串和手机备份（第 2 节和第 9 节），还有 Android 为应用创建的恢复密钥（第 2 节）。请参阅 <a href="https://www.apple.com/legal/privacy/" target="_blank">Apple 隐私政策</a>和 <a href="https://policies.google.com/privacy" target="_blank">Google 隐私政策</a>。</p>
    <p>我们<strong>不使用任何第三方分析工具</strong>或追踪脚本。除上述公司和第 8 节所述的广告外，您的数据不会提供给任何人。</p>
    <h2>5. Cookie</h2>
    <p>我们仅将 Cookie 用于两个用途：<strong>身份验证</strong>（会话令牌），以及在您拒绝网站访问统计时记住该选择（<code>dd_noaudience</code>，保留 13 个月）。网站上不使用追踪或广告 Cookie。</p>
    <h2>6. 网站访问统计</h2>
    <p>我们自行统计本网站的访问量，以了解有多少人访问、来自哪个网站，以及有多少人点击了应用商店按钮。此统计<strong>不使用任何 Cookie 或第三方工具</strong>。本网站不从任何第三方加载内容：字体和图片均来自我们自己的服务器。</p>
    <ul>
      <li><strong>统计内容：</strong>每天的页面浏览次数和应用商店按钮点击次数，以及来源网站（仅域名，由您的浏览器提供或由您点击的链接指明）、该链接是否带有推广标记（不记录标记本身）、设备和浏览器类型、页面语言和国家/地区。</li>
      <li><strong>不保留的内容：</strong>您的 IP 地址和浏览器的完整标识不会被写入任何地方。它们用于确定国家/地区，并与一个每天更换的随机值混合后，用于区分同一天的访客；该混合值最迟在当天结束时从服务器内存中清除。任何数据都不会与账户关联，也无法跨天追踪任何访客。</li>
      <li><strong>保留期限：</strong>每日统计最多保留 25 个月，之后仅保留每月总数。</li>
      <li><strong>存储位置：</strong>我们位于法国的服务器，以及其数据库的加密备份。这些数据仅供点点使用，绝不与他人分享。</li>
    </ul>
    <p>您可以<a href="/privacy/audience?lang=zh-CN">拒绝被统计</a>。如果您的浏览器发送“Global Privacy Control”或“Do Not Track”信号，您将完全不被统计。国家/地区查询使用 <a href="https://db-ip.com" target="_blank" rel="noopener">IP Geolocation by DB-IP</a> 数据库。</p>
    <h2 id="events">7. 产品事件与使用统计</h2>
    <p>为了解应用在哪些地方让用户受阻，应用会向我们报告少量与您账户关联的事件。</p>
    <ul>
      <li><strong>报告的内容：</strong>某个界面或操作的名称（例如：显示免费版的某项限制、打开高级版页面、在高级版页面选择的方案、发起的购买及其结果（完成、取消、待确认或失败）、购买或恢复后应用显示的内容、创建账户的邀请、偶尔的高级版推荐（显示、点按、以后再说）、打开应用（每天一次）、对提醒的回应（提出、接受、点开）、小提示（显示、完成、收起）、主屏幕上的小组件（哪几种，每天一次）、从小组件打开应用以及通过小组件上色的日期（只有日期，绝不包含颜色）、打开统计页面（免费版或高级版）或对其问题的回答（追踪器如何涂色、颜色的顺序、空格的含义））、平台（iOS、Android）、应用版本和日期。绝不包含您追踪器的内容。</li>
      <li><strong>目的：</strong>调整免费版的限制和高级版页面，并修复造成阻碍的问题。</li>
      <li><strong>保留期限：</strong>最多 13 个月，之后删除。如果您删除账户，它们会随账户一并删除。</li>
      <li><strong>接收方：</strong>仅限点点，绝不与他人分享。</li>
      <li><strong>提出反对：</strong>请写信至 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>。我们将停止为您的账户记录这些事件，并删除已收到的事件。</li>
    </ul>
    <p>我们还会对全体账户进行统计（账户数、追踪器数、已填写的天数、最常见的追踪器标题、由每个模板创建的追踪器数量，统计时不关联账户），以决定应用的发展方向。这些统计不描述任何特定个人，也绝不计入“生理期”追踪器。</p>
    <h2>8. 广告</h2>
    <p>免费版应用通过 <strong>Google AdMob</strong> 显示横幅广告。在欧洲经济区、英国和瑞士，应用会在第一条横幅广告出现之前，通过 Google 的表单征求您的同意：您可以接受、拒绝，或按用途逐项选择。如果您拒绝，Google 只会根据您接受的内容显示有限广告或非个性化广告。您可以随时在应用设置的“广告隐私选择”中改变主意。您的选择保存在您的手机上，而不是我们的服务器上。在需要征求同意的地区，以您的选择为限，AdMob 可能收集您的 IP 地址（可据此推断大致位置）、设备标识符、使用数据（看过的广告、您与应用的互动）和诊断数据（崩溃日志、性能），由 Google 根据 <a href="https://policies.google.com/privacy" target="_blank">Google 隐私政策</a>自行处理。在 iPhone 和 iPad 上，应用不会请求 Apple 的跟踪授权：设备的广告标识符不会被读取。高级用户不会看到广告，应用也不会为他们向 Google 发出任何广告请求。</p>
    <h2>9. 数据存储与安全</h2>
    <p>您的数据存储在我们位于法国、由 Vultr 托管的服务器上。密码使用 Argon2 进行哈希处理。所有连接通过 HTTPS 加密。数据库每天备份；备份经过加密，存储在欧盟境内，保留 30 天。应用还会在您的手机上保存您账户的完整副本（所有年份的全部追踪器、上色的日期、图例和备注），以及离线时所做、尚未送达我们服务器的更改。您退出登录时它会被删除；如果我们的服务器关闭了您的会话，它会隐藏保留在手机上，直到您重新登录该账户（登录其他账户则会删除它）。与应用的其他数据一样，它可能包含在您手机的备份中（iCloud、Google）；在 Android 上，Google 备份只包含应用的数据库（其中有这份副本）和偏好设置，绝不包含密钥和会话。Android 的恢复密钥（第 2 节）不在应用的这份备份中：它由 Google Play 服务另行携带。如果应用找到这样一份副本却没有其账户的密钥（从备份恢复的手机），它会把副本发送到我们的服务器，由服务器用它重新建立一个无邮箱的账户；该账户会记住它来自哪个账户，以便回到那个账户时不产生任何重复。如果它的账户在此期间有了登录身份，只有在您提出要求时，这份副本才会成为一个无邮箱的账户。应您的要求删除的数据绝不会以这种方式恢复：这份副本会随即从手机上删除。</p>
    <h2>10. 数据保留与删除</h2>
    <ul>
      <li><strong>账户和内容：</strong>账户存在期间一直保留。您可以随时从应用中<strong>删除账户和所有数据</strong>（未使用邮箱创建的账户为“删除我的数据”，其他为“删除我的账号和数据”），删除立即生效。删除后，已删除账户的标识符（仅此而已）保留 24 个月，以免手机上的密钥或恢复的副本让它重新出现。</li>
      <li><strong>未使用的无地址账户：</strong>在没有地址也没有 Apple 或 Google 登录方式的情况下创建的账户，如果 12 个月未打开应用，会连同其追踪器一起被清除；如果一个着色的日子都没有，则在 30 天后清除。期限从最后一次打开和它承载过的最后一笔购买结束这两者中较晚的那天开始计算，只要这样的购买仍在进行中就不会开始计算。</li>
      <li><strong>备份：</strong>30 天。因此，已删除的账户会在 30 天后从备份中消失。</li>
      <li><strong>离线同步：</strong>手机发送的更改及我们的答复保留 90 天（以免同一更改被应用两次）；已删除的追踪器、图例或日期的痕迹（仅其标识符，不含任何内容）保留 24 个月；两者都会随账户一起删除。账户删除、与另一个账户合并或在另一台设备上获得登录方式、密码更改或其他设备被退出时，被关闭会话的令牌指纹连同原因（不与任何账户关联）保留 548 天，以便这些手机得知原因。</li>
      <li><strong>登录验证码：</strong>邮箱、验证码的指纹及其尝试次数，在最后一次发送后保留 24 小时；每个邮箱的登录失败次数，在最后一次失败后保留 24 小时；邮箱更改及其撤销链接，保留 7 天。</li>
      <li><strong>身份证明：</strong>15 分钟，一小时后删除；“另一台设备加入了追踪器”的通知，90 天。</li>
      <li><strong>产品事件：</strong>最多 13 个月。</li>
      <li><strong>网站访问统计：</strong>每日统计最多保留 25 个月，之后仅保留每月总数。</li>
      <li><strong>服务器日志：</strong>登录或会话令牌被拒绝时记录的 IP 地址最多保留 6 个月。</li>
      <li><strong>您写给我们的消息：</strong>最后一次往来后最多 3 年。</li>
      <li><strong>购买：</strong>账户存在期间一直保留。即使您删除了账户，应用商店的订阅仍会续订，直到您在 Apple 或 Google 处取消：届时我们收到的购买事件最多保留 13 个月，不与任何账户关联。Apple 和 Google 会按各自的规则保留它们自己的购买记录；当您的账户被删除或清除时，我们会要求 RevenueCat 删除对应的客户记录。</li>
    </ul>
    <h2>11. 您的权利</h2>
    <p>您可以查阅、更正或删除您的数据，获取其副本，要求限制处理，并反对基于我们正当利益的处理（第 6 节和第 7 节）。请写信至 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>：我们会在一个月内答复。如果您对我们的答复不满意，可以向法国数据保护机构 <a href="https://www.cnil.fr/fr/plaintes" target="_blank" rel="noopener">CNIL</a> 或您所在国家/地区的数据保护机构投诉。</p>
    <h2>12. 变更</h2>
    <p>我们可能会更新本政策。重大变更将通过电子邮件通知。</p>
    <h2>13. 联系</h2>
    <p>有问题？<a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
  'zh-TW': `
    <h1>隱私權政策</h1>
    <p class="subtitle">最後更新：${updatedOn('zh-TW')}</p>
    <h2>1. 簡介</h2>
    <p>點點由 OVERRIDE 公司（SASU，註冊資本1歐元，SIREN 953 122 868）發布，該公司是您資料的控管者。本隱私權政策說明我們處理哪些資料、為什麼處理、交給誰保管以及保留多久。如有疑問，請聯繫 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>。</p>
    <h2>2. 我們處理的資料</h2>
    <ul>
      <li><strong>帳戶：</strong>您的電子郵件；如果您設定了密碼，我們只儲存其雜湊值（密碼本身從不儲存）。如果您使用 Apple 或 Google 登入，我們只儲存您的電子郵件以及該服務為您提供的一個識別碼，不儲存您個人檔案中的其他內容。</li>
      <li><strong>無電子郵件的帳戶：</strong>如果您不使用帳戶直接開始，我們會建立一個無需電子郵件、也沒有密碼的帳戶。它由您的手機產生並存放在其安全儲存空間中的金鑰重新開啟；我們只儲存它的指紋，從不儲存金鑰本身。在 iPhone 和 iPad 上，金鑰也會存放在 iCloud 鑰匙圈中：如果您已開啟它，Apple 會以端對端加密的方式把金鑰複製到您的其他 Apple 裝置上，App 可以在那裡提議找回這些追蹤器。兩個無電子郵件的帳戶合併後，一個帳戶會有多個金鑰。對於所有帳戶，我們也會儲存 App 最後一次聯繫該帳戶的日期。</li>
      <li><strong>已連線的裝置：</strong>對於登入您帳戶的每台裝置，我們儲存它的類型（iPhone、iPad、Android 或瀏覽器——絕不儲存型號或名稱）和它最後一次聯繫我們的日期，App 會在「我的資料」中向您顯示。</li>
      <li><strong>還原金鑰（Android）：</strong>在 Android 9 或更新版本上，Google Play 服務會為 App 建立一組還原金鑰，Google 會將它複製到您的下一支手機——透過直接傳輸，或（若您已開啟）透過端對端加密的 Android 備份——讓 App 在新手機上開啟時已進入您的帳戶，無論該帳戶是否有電子郵件。這組金鑰不含任何電子郵件地址或帳戶識別碼。我們只儲存它的公開部分和一個隨機識別碼，且僅在該手機的工作階段保持開啟期間儲存：您登出、刪除您的資料、從其他裝置關閉該工作階段（從其他裝置為無電子郵件的帳戶新增電子郵件或 Apple、Google 登入，也會關閉它），或該工作階段連續 18 個月未使用後，我們即將其刪除，它便無法再開啟任何帳戶。無電子郵件的帳戶只會在保存著它的副本的手機上以這種方式開啟。</li>
      <li><strong>電子郵件與密碼：</strong>電子郵件透過寄到該電子郵件的 6 位數驗證碼證明，該驗證碼會開啟或建立對應帳戶；密碼是選填的。為限制隨意猜測，我們會記錄每個電子郵件的登入失敗次數，無論該電子郵件是否有帳戶。帳戶更換電子郵件時，舊的已驗證電子郵件會收到一封 7 天內可撤銷該變更的連結。</li>
      <li><strong>合併帳戶：</strong>當您在沒有帳戶的手機上加入一個帳戶，或使用一個屬於您另一個帳戶的電子郵件時，兩個帳戶會合而為一：一個帳戶的追蹤器、購買記錄及其事件、登入方式都會轉到另一個帳戶。對於消失的帳戶，我們只保留它的識別碼和吸收它的帳戶的識別碼，保留 24 個月，以便仍保有其副本的手機把它傳送到正確的地方。當 App 在您的裝置上找到您另一個無電子郵件帳戶的金鑰，並且您提出要求時，兩個無電子郵件的帳戶也會以同樣的方式合併。</li>
      <li><strong>邀請：</strong>已顯示過哪一次建立帳戶的邀請（在 3 個、然後 7 個上色日之後），以便不再重複顯示。</li>
      <li><strong>進階版推薦：</strong>已顯示過哪些偶爾的進階版推薦、最近一次的時間、您連續幾次選擇「以後再說」及其時間，以及您是否要求我們不再顯示，以便每一種最多顯示一次、不會太頻繁，並在您連續多次拒絕後不再顯示。為了決定何時推薦，您的手機會讀取您的追蹤器（數量、上色的日子、一項已就緒的進階版統計、兩個追蹤器之間的關聯），僅在您的手機上，絕不讀取「生理期」追蹤器；我們的伺服器只知道顯示了哪一項推薦以及您的回應。</li>
      <li><strong>帳戶計數：</strong>每週統計，不含任何識別碼：建立、連結、合併、刪除或清除了多少帳戶，多少登入驗證碼從未被輸入，多少購買是在沒有帳戶的情況下進行的，以及多少進階版被取回。</li>
      <li><strong>追蹤器內容：</strong>您建立的追蹤器、上色的日期、圖例和備註，以及每個追蹤器的設定（上色方式、顏色是否從多到少、提醒、來自哪個模板、統計頁面的節奏卡片跟隨的顏色）。記錄什麼由您決定。為了把模板的設定賦予在設定出現之前建立的追蹤器，伺服器會將其圖例的標籤與模板比對一次。</li>
      <li><strong>健康資料（「生理期」追蹤器）：</strong>「生理期」追蹤器記錄您的經期日子和經量：這是健康資料。我們只在您明確同意後才儲存這些資料——建立追蹤器之前會徵求您的同意——並將同意的日期與追蹤器一起儲存。這些資料只用於在您的裝置上向您顯示，以及在您的手機上計算統計頁面（它自己的，以及它與您其他追蹤器之間的關聯）和對下次經期的估算。它們絕不會被分享，也絕不會用於廣告，「生理期」追蹤器也絕不會計入我們的統計；唯一的例外是一項不關聯帳戶的技術檢查，用於確認沒有追蹤器在未經您同意的情況下被建立。您刪除該追蹤器即撤回同意：其資料隨即被刪除，30 天後也會從我們的備份中消失。該刪除不會影響其他帳戶持有的該追蹤器副本：從備份還原的副本所來自的帳戶（第 9 節），或透過購買取得副本的帳戶（上文的「未使用帳戶進行的購買」）。如果您未滿 15 歲，請在同意前先詢問父母。</li>
      <li><strong>提醒：</strong>如果您開啟提醒，由您的手機自己顯示，每天最多兩次。提醒的設定（是否開啟、時間、是否顯示追蹤器名稱）和已安排的內容都只保存在您的手機上；除了第 7 節的計數之外，不會傳送到我們的伺服器。只有當您選擇「顯示追蹤器名稱」時，提醒才會顯示您的追蹤器名稱，鎖定畫面上也會顯示。</li>
      <li><strong>小工具：</strong>在您登入期間，應用程式會在您的手機上為小工具寫入一份摘要，包括您未鎖定的追蹤器（名稱、顏色及其標籤、從去年12月25日到明年1月31日的日子，以及今天和昨天是否有評論，從不包括評論本身）、您的主題、應用程式語言和您帳號的識別碼；如果您使用提醒，還會寫入提醒的安排（每則提醒何時到來、針對哪些追蹤器，從不包括提醒的文字），讓小工具取消它使其變得多餘的提醒。您登出時，摘要和提醒安排會被刪除。您透過小工具上色的日子會留在您的手機上（追蹤器、日期、顏色），直到應用程式開啟，並像在應用程式裡上色的日子一樣接收它；它會隨手機上的追蹤器副本一起被刪除。在 Android 上，小工具讀取的內容和等待應用程式接收的日子不在應用程式的 Google 備份中，但應用程式接收之後保留的內容與其他資料一樣在備份中；在 iPhone 上，這些都可能與應用程式的其他資料一樣包含在您的 iCloud 備份中。除了第 7 節的計數和應用程式像自己的資料一樣接收的日子之外，不會傳送到我們的伺服器。小工具會在主畫面上向看到您已解鎖手機的人顯示您的追蹤器；在 iPhone 上，系統也可以依您的設定在鎖定的畫面上（「今天概覽」、「待機模式」）顯示您的小工具，應用程式會要求先解鎖手機，才能在那裡透過小工具上色；鎖定畫面小工具只顯示已上色的數量。「生理期」追蹤器只會出現在您選擇了它的小工具中。</li>
      <li><strong>設定：</strong>您選擇的主題、語言和游標。</li>
      <li><strong>購買：</strong>所購方案、應用程式商店、日期、價格和商店所在的國家/地區，是否為試用或測試購買，訂閱結束的原因，該購買在商店和 RevenueCat 的識別碼，以及進行購買的帳戶。我們無法取得您的付款資訊。</li>
      <li><strong>未使用帳戶進行的購買：</strong>我們會記住哪些沒有地址的帳戶承載過每一筆購買，以及由哪個帳戶進行了購買。如果這筆購買之後出現在另一支手機上（透過恢復同一 Apple 或 Google 帳號的購買），那支手機可以取得這些沒有地址的帳戶中追蹤器的副本，但不能修改或刪除它們。這份紀錄會隨沒有地址的帳戶一同刪除，也會在該帳戶取得地址或 Apple、Google 登入方式時刪除。透過 Apple 家人共享分享的購買絕不會提供副本。</li>
      <li><strong>產品事件：</strong>見第 7 節。</li>
      <li><strong>技術資料：</strong>您的 IP 位址用於限制濫用（在記憶體中統計 15 分鐘），並在登入或工作階段權杖被拒絕時寫入伺服器日誌。</li>
      <li><strong>訊息：</strong>您透過聯絡表單或電子郵件寫給我們的內容。</li>
    </ul>
    <h2>3. 處理目的與依據</h2>
    <ul>
      <li><strong>提供服務</strong>（履行契約）：建立帳戶、登入、儲存您的追蹤器並在您的裝置間同步、在您購買後提供進階版，以及寄送服務郵件（重設驗證碼、刪除確認）。</li>
      <li><strong>儲存「生理期」追蹤器</strong>（您的明確同意，GDPR 第 9 條第 2 項 (a) 款）：第 2 節所述的健康資料，只為您所用。</li>
      <li><strong>保護服務</strong>（正當利益）：限制濫用並能夠發現攻擊。</li>
      <li><strong>改進應用程式</strong>（正當利益）：第 7 節所述的產品事件和使用統計、第 6 節所述的網站流量統計，以及銷售統計。</li>
      <li><strong>回覆您</strong>（正當利益）：當您寫信給我們時。</li>
      <li><strong>不時向您推薦進階版</strong>（正當利益）：第 2 節所述的進階版推薦。寫信給我們（第 13 節），我們就不再向您顯示。</li>
      <li><strong>為免費版提供資金</strong>（在需要時，基於您的同意）：第 8 節所述的橫幅廣告。Google 的廣告合作夥伴也可能基於其正當利益處理某些用途；Google 的表單會列出這些用途，您可以逐項拒絕。</li>
    </ul>
    <p>我們<strong>不會</strong>出售您的資料，不會據此建立廣告側寫，也不會對您做出任何自動化決定；只有進階版推薦出現的時機取決於您使用應用程式的情況，而這在您的手機上計算（第 2 節）。我們不寄送任何廣告郵件。</p>
    <h2>4. 資料交給誰保管</h2>
    <p>除我們之外，沒有人會查看您的資料。以下公司代我們託管或傳輸資料：</p>
    <ul>
      <li><strong>Vultr：</strong>伺服器，位於法國。</li>
      <li><strong>Cloudflare：</strong>資料庫備份（離開我們的伺服器前已加密，儲存在歐盟境內）；以及轉寄您寫給我們的電子郵件。</li>
      <li><strong>Resend：</strong>寄送我們的電子郵件。Resend 會收到您的郵件地址和郵件內容，並保留 30 天。</li>
      <li><strong>RevenueCat：</strong>追蹤購買狀態。RevenueCat 會收到您的帳戶識別碼、購買憑證以及您裝置的技術資訊，絕不會收到您的電子郵件。我們的伺服器也會向它查詢您的帳戶持有哪些購買，以便為您開通進階版、在您於另一個帳戶恢復購買時轉移它，或把它還給您；當您的帳戶被刪除或清除時，我們會要求 RevenueCat 刪除對應的客戶紀錄。</li>
      <li><strong>Microsoft：</strong>接收您寫給我們的訊息的信箱。</li>
    </ul>
    <p>Resend 和 RevenueCat 位於美國：這些資料傳輸受歐盟執委會標準契約條款的約束。</p>
    <p><strong>Apple 和 Google</strong> 自行負責處理您交給它們的資料：透過它們登入（如果您選擇這樣做）、您的購買（App Store 或 Google Play，取決於您的裝置），以及您已開啟的 iCloud 鑰匙圈和手機備份（第 2 節和第 9 節），還有 Android 為 App 建立的還原金鑰（第 2 節）。請參閱 <a href="https://www.apple.com/legal/privacy/" target="_blank">Apple 隱私權政策</a>和 <a href="https://policies.google.com/privacy" target="_blank">Google 隱私權政策</a>。</p>
    <p>我們<strong>不使用任何第三方分析工具</strong>或追蹤指令碼。除上述公司和第 8 節所述的廣告外，您的資料不會提供給任何人。</p>
    <h2>5. Cookie</h2>
    <p>我們僅將 Cookie 用於兩個用途：<strong>身分驗證</strong>（工作階段權杖），以及在您拒絕網站流量統計時記住該選擇（<code>dd_noaudience</code>，保留 13 個月）。網站上不使用追蹤或廣告 Cookie。</p>
    <h2>6. 網站流量統計</h2>
    <p>我們自行統計本網站的造訪次數，以了解有多少人造訪、來自哪個網站，以及有多少人點擊了應用程式商店按鈕。此統計<strong>不使用任何 Cookie 或第三方工具</strong>。本網站不從任何第三方載入內容：字型和圖片均來自我們自己的伺服器。</p>
    <ul>
      <li><strong>統計內容：</strong>每天的頁面瀏覽次數和應用程式商店按鈕點擊次數，以及來源網站（僅網域名稱，由您的瀏覽器提供或由您點擊的連結指明）、該連結是否帶有推廣標記（不記錄標記本身）、裝置和瀏覽器類型、頁面語言和國家/地區。</li>
      <li><strong>不保留的內容：</strong>您的 IP 位址和瀏覽器的完整識別資訊不會被寫入任何地方。它們用於判斷國家/地區，並與一個每天更換的隨機值混合後，用於區分同一天的訪客；該混合值最遲在當天結束時從伺服器記憶體中清除。任何資料都不會與帳號關聯，也無法跨天追蹤任何訪客。</li>
      <li><strong>保留期限：</strong>每日統計最多保留 25 個月，之後僅保留每月總數。</li>
      <li><strong>儲存位置：</strong>我們位於法國的伺服器，以及其資料庫的加密備份。這些資料僅供點點使用，絕不與他人分享。</li>
    </ul>
    <p>您可以<a href="/privacy/audience?lang=zh-TW">拒絕被統計</a>。如果您的瀏覽器傳送「Global Privacy Control」或「Do Not Track」訊號，您將完全不被統計。國家/地區查詢使用 <a href="https://db-ip.com" target="_blank" rel="noopener">IP Geolocation by DB-IP</a> 資料庫。</p>
    <h2 id="events">7. 產品事件與使用統計</h2>
    <p>為了解應用程式在哪些地方讓使用者受阻，應用程式會向我們回報少量與您帳戶關聯的事件。</p>
    <ul>
      <li><strong>回報的內容：</strong>某個畫面或操作的名稱（例如：顯示免費版的某項限制、開啟進階版頁面、在進階版頁面選擇的方案、發起的購買及其結果（完成、取消、待確認或失敗）、購買或恢復後應用程式顯示的內容、建立帳戶的邀請、偶爾的進階版推薦（顯示、點按、以後再說）、開啟應用程式（每天一次）、對提醒的回應（提出、接受、點開）、小提示（顯示、完成、收起）、主畫面上的小工具（哪幾種，每天一次）、從小工具開啟應用程式以及透過小工具上色的日期（只有日期，絕不包含顏色）、開啟統計頁面（免費版或進階版）或對其問題的回答（追蹤器如何塗色、顏色的順序、空格的含義））、平台（iOS、Android）、應用程式版本和日期。絕不包含您追蹤器的內容。</li>
      <li><strong>目的：</strong>調整免費版的限制和進階版頁面，並修正造成阻礙的問題。</li>
      <li><strong>保留期限：</strong>最多 13 個月，之後刪除。如果您刪除帳戶，它們會隨帳戶一併刪除。</li>
      <li><strong>接收方：</strong>僅限點點，絕不與他人分享。</li>
      <li><strong>提出反對：</strong>請寫信至 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>。我們將停止為您的帳戶記錄這些事件，並刪除已收到的事件。</li>
    </ul>
    <p>我們還會對全體帳戶進行統計（帳戶數、追蹤器數、已填寫的天數、最常見的追蹤器標題、由每個模板建立的追蹤器數量，統計時不關聯帳戶），以決定應用程式的發展方向。這些統計不描述任何特定個人，也絕不計入「生理期」追蹤器。</p>
    <h2>8. 廣告</h2>
    <p>免費版應用程式透過 <strong>Google AdMob</strong> 顯示橫幅廣告。在歐洲經濟區、英國和瑞士，應用程式會在第一則橫幅廣告出現之前，透過 Google 的表單徵求您的同意：您可以接受、拒絕，或依用途逐項選擇。如果您拒絕，Google 只會依您接受的內容顯示有限廣告或非個人化廣告。您可以隨時在應用程式設定的「廣告隱私選擇」中改變主意。您的選擇保存在您的手機上，而不是我們的伺服器上。在需要徵求同意的地區，以您的選擇為限，AdMob 可能收集您的 IP 位址（可據此推斷大致位置）、裝置識別碼、使用資料（看過的廣告、您與應用程式的互動）和診斷資料（當機記錄、效能），由 Google 根據 <a href="https://policies.google.com/privacy" target="_blank">Google 隱私權政策</a>自行處理。在 iPhone 和 iPad 上，應用程式不會請求 Apple 的追蹤授權：裝置的廣告識別碼不會被讀取。進階使用者不會看到廣告，應用程式也不會為他們向 Google 發出任何廣告請求。</p>
    <h2>9. 資料儲存與安全</h2>
    <p>您的資料儲存在我們位於法國、由 Vultr 託管的伺服器上。密碼使用 Argon2 進行雜湊處理。所有連線透過 HTTPS 加密。資料庫每天備份；備份經過加密，儲存在歐盟境內，保留 30 天。應用程式還會在您的手機上儲存您帳戶的完整副本（所有年份的全部追蹤器、上色的日期、圖例和備註），以及離線時所做、尚未送達我們伺服器的變更。您登出時它會被刪除；如果我們的伺服器關閉了您的工作階段，它會隱藏保留在手機上，直到您重新登入該帳戶（登入其他帳戶則會刪除它）。與應用程式的其他資料一樣，它可能包含在您手機的備份中（iCloud、Google）；在 Android 上，Google 備份只包含應用程式的資料庫（其中有這份副本）和偏好設定，絕不包含金鑰和工作階段。Android 的還原金鑰（第 2 節）不在應用程式的這份備份中：它由 Google Play 服務另行攜帶。如果應用程式找到這樣一份副本卻沒有其帳戶的金鑰（從備份復原的手機），它會把副本傳送到我們的伺服器，由伺服器用它重新建立一個無電子郵件的帳戶；該帳戶會記住它來自哪個帳戶，以便回到那個帳戶時不產生任何重複。如果它的帳戶在此期間有了登入身分，只有在您提出要求時，這份副本才會成為一個無電子郵件的帳戶。應您的要求刪除的資料絕不會以這種方式復原：這份副本會隨即從手機上刪除。</p>
    <h2>10. 資料保留與刪除</h2>
    <ul>
      <li><strong>帳戶和內容：</strong>帳戶存在期間一直保留。您可以隨時從應用程式中<strong>刪除帳戶和所有資料</strong>（未使用電子郵件建立的帳戶為「刪除我的資料」，其他為「刪除我的帳號和資料」），刪除立即生效。刪除後，已刪除帳戶的識別碼（僅此而已）保留 24 個月，以免手機上的金鑰或還原的副本讓它重新出現。</li>
      <li><strong>未使用的無地址帳戶：</strong>在沒有地址也沒有 Apple 或 Google 登入方式的情況下建立的帳戶，如果 12 個月未開啟應用程式，會連同其追蹤器一起被清除；如果一個著色的日子都沒有，則在 30 天後清除。期限從最後一次開啟和它承載過的最後一筆購買結束這兩者中較晚的那天開始計算，只要這樣的購買仍在進行中就不會開始計算。</li>
      <li><strong>備份：</strong>30 天。因此，已刪除的帳戶會在 30 天後從備份中消失。</li>
      <li><strong>離線同步：</strong>手機傳送的變更及我們的答覆保留 90 天（以免同一變更被套用兩次）；已刪除的追蹤器、圖例或日期的痕跡（僅其識別碼，不含任何內容）保留 24 個月；兩者都會隨帳戶一起刪除。帳戶刪除、與另一個帳戶合併或在另一台裝置上獲得登入方式、密碼變更或其他裝置被登出時，被關閉工作階段的權杖指紋連同原因（不與任何帳戶關聯）保留 548 天，以便這些手機得知原因。</li>
      <li><strong>登入驗證碼：</strong>電子郵件、驗證碼的指紋及其嘗試次數，在最後一次寄送後保留 24 小時；每個電子郵件的登入失敗次數，在最後一次失敗後保留 24 小時；電子郵件變更及其撤銷連結，保留 7 天。</li>
      <li><strong>身分證明：</strong>15 分鐘，一小時後刪除；「另一台裝置加入了追蹤器」的通知，90 天。</li>
      <li><strong>產品事件：</strong>最多 13 個月。</li>
      <li><strong>網站流量統計：</strong>每日統計最多保留 25 個月，之後僅保留每月總數。</li>
      <li><strong>伺服器日誌：</strong>登入或工作階段權杖被拒絕時記錄的 IP 位址最多保留 6 個月。</li>
      <li><strong>您寫給我們的訊息：</strong>最後一次往來後最多 3 年。</li>
      <li><strong>購買：</strong>帳戶存在期間一直保留。即使您刪除了帳戶，應用程式商店的訂閱仍會續訂，直到您在 Apple 或 Google 處取消：屆時我們收到的購買事件最多保留 13 個月，不與任何帳戶關聯。Apple 和 Google 會按各自的規則保留它們自己的購買紀錄；當您的帳戶被刪除或清除時，我們會要求 RevenueCat 刪除對應的客戶紀錄。</li>
    </ul>
    <h2>11. 您的權利</h2>
    <p>您可以查閱、更正或刪除您的資料，取得其副本，要求限制處理，並反對基於我們正當利益的處理（第 6 節和第 7 節）。請寫信至 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>：我們會在一個月內答覆。如果您對我們的答覆不滿意，可以向法國資料保護機關 <a href="https://www.cnil.fr/fr/plaintes" target="_blank" rel="noopener">CNIL</a> 或您所在國家/地區的資料保護機關申訴。</p>
    <h2>12. 變更</h2>
    <p>我們可能會更新本政策。重大變更將透過電子郵件通知。</p>
    <h2>13. 聯繫</h2>
    <p>有問題？<a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
};

// --- Audience measurement: the right to object -----------------------------
// The site counts its visits without a cookie (src/audience). Whoever does not
// want to be counted says so here: a cookie then records the choice, and the
// counter leaves its bearer out. A browser that sends Global Privacy Control
// or Do Not Track is left out already, with nothing to do.
const optOut = {
  title: { en: 'Audience measurement', fr: "Mesure d'audience", 'zh-CN': '访问统计', 'zh-TW': '流量統計' },
  intro: {
    en: 'This website counts its visits without cookies and without keeping your IP address (see the <a href="/privacy?lang=en">privacy policy</a>). You can ask not to be counted at all.',
    fr: 'Ce site compte ses visites sans cookie et sans garder votre adresse IP (voir la <a href="/privacy?lang=fr">politique de confidentialité</a>). Vous pouvez demander à ne pas être compté du tout.',
    'zh-CN': '本网站统计访问量时不使用 Cookie，也不保留您的 IP 地址（参见<a href="/privacy?lang=zh-CN">隐私政策</a>）。您可以要求完全不被统计。',
    'zh-TW': '本網站統計造訪次數時不使用 Cookie，也不保留您的 IP 位址（參見<a href="/privacy?lang=zh-TW">隱私權政策</a>）。您可以要求完全不被統計。',
  },
  counted: { en: 'Your visits are counted.', fr: 'Vos visites sont comptées.', 'zh-CN': '目前您的访问会被统计。', 'zh-TW': '目前您的造訪會被統計。' },
  notCounted: {
    en: 'Your visits are not counted. A cookie on this device remembers your choice for 13 months.',
    fr: 'Vos visites ne sont pas comptées. Un cookie sur cet appareil retient votre choix pendant 13 mois.',
    'zh-CN': '您的访问不会被统计。本设备上的一个 Cookie 会将您的选择保留 13 个月。',
    'zh-TW': '您的造訪不會被統計。本裝置上的一個 Cookie 會將您的選擇保留 13 個月。',
  },
  signal: {
    en: 'Your browser asks not to be tracked (Global Privacy Control or Do Not Track): your visits are not counted, and there is nothing to do.',
    fr: "Votre navigateur demande à ne pas être suivi (Global Privacy Control ou Do Not Track) : vos visites ne sont pas comptées, et il n'y a rien à faire.",
    'zh-CN': '您的浏览器已要求不被追踪（Global Privacy Control 或 Do Not Track）：您的访问不会被统计，无需任何操作。',
    'zh-TW': '您的瀏覽器已要求不被追蹤（Global Privacy Control 或 Do Not Track）：您的造訪不會被統計，無需任何操作。',
  },
  stop: { en: 'Do not count my visits', fr: 'Ne plus compter mes visites', 'zh-CN': '不再统计我的访问', 'zh-TW': '不再統計我的造訪' },
  resume: { en: 'Count my visits again', fr: 'Compter à nouveau mes visites', 'zh-CN': '重新统计我的访问', 'zh-TW': '重新統計我的造訪' },
};

// 13 months: the lifetime the CNIL's guidelines give an audience tracker. The
// refusal is remembered as long.
const OPT_OUT_MAX_AGE_MS = 395 * 24 * 60 * 60 * 1000;
const optOutCookie = (req: Request) => ({ httpOnly: true, sameSite: 'lax' as const, secure: req.secure, path: '/' });

export function fromThisSite(req: Request): boolean {
  const fetchSite = req.get('sec-fetch-site');
  if (fetchSite !== undefined) return fetchSite === 'same-origin';
  const origin = req.get('origin');
  if (origin === undefined) return true; // neither header: not a browser a page could have steered
  try {
    return new URL(origin).host === req.get('host');
  } catch {
    return false; // `null`, or anything that is not an origin
  }
}

router.get('/privacy/audience', (req, res) => {
  const lang = detectLang(req);
  const why = objection(req);
  const button = (choice: 'out' | 'in', label: string) => `
    <form method="post" action="/privacy/audience?lang=${lang}" style="margin-top:20px;text-align:center;">
      <input type="hidden" name="choice" value="${choice}" />
      <button type="submit" style="padding:12px 28px;background:#d8e8c8;border:2px solid #b0c8a0;border-radius:10px;color:#708060;font:inherit;font-weight:600;cursor:pointer;">${label}</button>
    </form>`;
  const state = why === 'signal'
    ? `<p><strong>${optOut.signal[lang]}</strong></p>`
    : why === 'cookie'
      ? `<p><strong>${optOut.notCounted[lang]}</strong></p>${button('in', optOut.resume[lang])}`
      : `<p><strong>${optOut.counted[lang]}</strong></p>${button('out', optOut.stop[lang])}`;
  // The page depends on the visitor's cookie and browser: never cached.
  res.set('Cache-Control', 'no-store');
  // Under the site's `no-referrer`, a browser sends `Origin: null` with the
  // form below, and the handler could not know the request is this page's.
  res.set('Referrer-Policy', 'same-origin');
  res.type('html').send(layout(optOut.title[lang], `<h1>${optOut.title[lang]}</h1>
    <p>${optOut.intro[lang]}</p>
    ${state}`, lang));
});

router.post('/privacy/audience', express.urlencoded({ extended: false, limit: '1kb' }), (req, res) => {
  // Only this site's own page may make the choice: a form on another site
  // must not be able to opt a visitor back in, or out. Browsers say where a
  // request comes from in Sec-Fetch-Site, which a page cannot forge: when it
  // is there it is what is believed (Origin may be `null` even for our own
  // form). A browser too old to send it has its Origin compared instead.
  if (!fromThisSite(req)) {
    res.status(403).type('text').send('Forbidden');
    return;
  }
  const choice = (req.body as { choice?: unknown } | undefined)?.choice;
  if (choice === 'out') res.cookie(OPT_OUT_COOKIE, '1', { ...optOutCookie(req), maxAge: OPT_OUT_MAX_AGE_MS });
  else if (choice === 'in') res.clearCookie(OPT_OUT_COOKIE, optOutCookie(req));
  else {
    res.status(400).type('text').send('Bad request');
    return;
  }
  res.redirect(303, `/privacy/audience?lang=${detectLang(req)}`);
});

router.get('/privacy', (req, res) => {
  const lang = detectLang(req);
  res.type('html').send(layout(titles.privacy[lang], privacy[lang], lang));
});

// ── Terms of Use ──

const terms: Record<Lang, string> = {
  en: `
    <h1>Terms of Use</h1>
    <p class="subtitle">Last updated: March 26, 2026</p>
    <h2>1. Acceptance</h2>
    <p>By using Dian Dian ("the Service"), you agree to these Terms. If you do not agree, please do not use the Service.</p>
    <h2>2. Your Account</h2>
    <ul>
      <li>You are responsible for keeping your credentials secure.</li>
      <li>You are responsible for all activity under your account.</li>
      <li>Notify us immediately if you suspect unauthorized access.</li>
    </ul>
    <h2>3. Your Content</h2>
    <p>All tracker data and content you create <strong>belongs to you</strong>. We do not claim ownership.</p>
    <h2>4. Acceptable Use</h2>
    <p>You agree <strong>not</strong> to: use the Service unlawfully, attempt unauthorized access, disrupt the Service, automate access without permission, or harass others.</p>
    <h2>5. Service Availability</h2>
    <p>The Service is provided <strong>"as is"</strong> without warranties. We do not guarantee uninterrupted or error-free access.</p>
    <h2>6. Limitation of Liability</h2>
    <p>To the fullest extent permitted by law, we shall not be liable for any indirect, incidental, or consequential damages.</p>
    <h2>7. Account Termination</h2>
    <p>You may delete your account at any time. We may suspend accounts that violate these Terms.</p>
    <h2>8. Changes</h2>
    <p>We may update these Terms. Material changes will be communicated via email.</p>
    <h2>9. Contact</h2>
    <p>Questions? <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
  fr: `
    <h1>Conditions d'utilisation</h1>
    <p class="subtitle">Dernière mise à jour : 26 mars 2026</p>
    <h2>1. Acceptation</h2>
    <p>En utilisant Dian Dian (« le Service »), vous acceptez ces Conditions. Si vous n'êtes pas d'accord, veuillez ne pas utiliser le Service.</p>
    <h2>2. Votre compte</h2>
    <ul>
      <li>Vous êtes responsable de la sécurité de vos identifiants.</li>
      <li>Vous êtes responsable de toute activité sur votre compte.</li>
      <li>Prévenez-nous immédiatement en cas d'accès non autorisé.</li>
    </ul>
    <h2>3. Votre contenu</h2>
    <p>Toutes les données et le contenu que vous créez <strong>vous appartiennent</strong>. Nous ne revendiquons aucun droit de propriété.</p>
    <h2>4. Utilisation acceptable</h2>
    <p>Vous vous engagez à <strong>ne pas</strong> : utiliser le Service illégalement, tenter un accès non autorisé, perturber le Service, automatiser l'accès sans permission, ou harceler d'autres utilisateurs.</p>
    <h2>5. Disponibilité du service</h2>
    <p>Le Service est fourni <strong>« tel quel »</strong> sans garantie. Nous ne garantissons pas un accès ininterrompu ou sans erreur.</p>
    <h2>6. Limitation de responsabilité</h2>
    <p>Dans les limites permises par la loi, nous ne serons pas responsables des dommages indirects, accessoires ou consécutifs.</p>
    <h2>7. Résiliation de compte</h2>
    <p>Vous pouvez supprimer votre compte à tout moment. Nous pouvons suspendre les comptes qui violent ces Conditions.</p>
    <h2>8. Modifications</h2>
    <p>Nous pouvons mettre à jour ces Conditions. Les changements importants seront communiqués par email.</p>
    <h2>9. Contact</h2>
    <p>Questions ? <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
  'zh-CN': `
    <h1>使用条款</h1>
    <p class="subtitle">最后更新：2026年3月26日</p>
    <h2>1. 接受条款</h2>
    <p>使用点点（"本服务"）即表示您同意这些条款。如不同意，请勿使用本服务。</p>
    <h2>2. 您的账户</h2>
    <ul>
      <li>您有责任保管好登录凭证的安全。</li>
      <li>您对账户下的所有活动负责。</li>
      <li>如怀疑未经授权的访问，请立即通知我们。</li>
    </ul>
    <h2>3. 您的内容</h2>
    <p>您创建的所有追踪数据和内容<strong>归您所有</strong>。我们不主张所有权。</p>
    <h2>4. 合理使用</h2>
    <p>您同意<strong>不会</strong>：非法使用服务、尝试未经授权的访问、干扰服务、未经许可自动化访问或骚扰他人。</p>
    <h2>5. 服务可用性</h2>
    <p>服务按<strong>"现状"</strong>提供，不附带任何保证。我们不保证服务不间断或无错误。</p>
    <h2>6. 责任限制</h2>
    <p>在法律允许的最大范围内，我们不对任何间接、附带或后果性损害承担责任。</p>
    <h2>7. 账户终止</h2>
    <p>您可以随时删除账户。我们可能会暂停违反这些条款的账户。</p>
    <h2>8. 变更</h2>
    <p>我们可能会更新这些条款。重大变更将通过电子邮件通知。</p>
    <h2>9. 联系</h2>
    <p>有问题？<a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
  'zh-TW': `
    <h1>使用條款</h1>
    <p class="subtitle">最後更新：2026年3月26日</p>
    <h2>1. 接受條款</h2>
    <p>使用點點（「本服務」）即表示您同意這些條款。如不同意，請勿使用本服務。</p>
    <h2>2. 您的帳戶</h2>
    <ul>
      <li>您有責任保管好登入憑證的安全。</li>
      <li>您對帳戶下的所有活動負責。</li>
      <li>如懷疑未經授權的存取，請立即通知我們。</li>
    </ul>
    <h2>3. 您的內容</h2>
    <p>您建立的所有追蹤資料和內容<strong>歸您所有</strong>。我們不主張所有權。</p>
    <h2>4. 合理使用</h2>
    <p>您同意<strong>不會</strong>：非法使用服務、嘗試未經授權的存取、干擾服務、未經許可自動化存取或騷擾他人。</p>
    <h2>5. 服務可用性</h2>
    <p>服務按<strong>「現狀」</strong>提供，不附帶任何保證。我們不保證服務不間斷或無錯誤。</p>
    <h2>6. 責任限制</h2>
    <p>在法律允許的最大範圍內，我們不對任何間接、附帶或後果性損害承擔責任。</p>
    <h2>7. 帳戶終止</h2>
    <p>您可以隨時刪除帳戶。我們可能會暫停違反這些條款的帳戶。</p>
    <h2>8. 變更</h2>
    <p>我們可能會更新這些條款。重大變更將透過電子郵件通知。</p>
    <h2>9. 聯繫</h2>
    <p>有問題？<a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></p>`,
};

router.get('/terms', (req, res) => {
  const lang = detectLang(req);
  res.type('html').send(layout(titles.terms[lang], terms[lang], lang));
});

// ── About ──

const about: Record<Lang, string> = {
  en: `
    <h1>About Dian Dian</h1>
    <p class="subtitle">点点 — dot by dot, day by day</p>
    <h2>What is Dian Dian?</h2>
    <p>Dian Dian is a visual year tracker that lets you <strong>color-code each day</strong> of the year. Create custom pages with your own color legends, then fill in each day to build a beautiful overview of your year.</p>
    <p>Track habits, moods, workouts, reading days, side-project progress — anything you want to see at a glance across 365 days.</p>
    <h2>How It Works</h2>
    <ul>
      <li>Create a page and define your color legend (e.g., green = gym, blue = reading).</li>
      <li>Tap a day to color it.</li>
      <li>Watch your year fill up, one dot at a time.</li>
      <li>Your data syncs across devices in real time.</li>
    </ul>
    <h2>Built by an Indie Developer</h2>
    <p>Dian Dian is designed, built, and maintained by a solo indie developer. No big team, no venture capital — just a love for pixel aesthetics and useful tools.</p>
    <p>Have feedback or ideas? <a href="/contact">Get in touch</a>.</p>
    <hr />
    <p style="text-align:center;font-family:'Silkscreen',monospace;font-size:13px;color:#a0855b;">Made with care — one pixel at a time.</p>`,
  fr: `
    <h1>À propos de Dian Dian</h1>
    <p class="subtitle">点点 — point par point, jour après jour</p>
    <h2>Qu'est-ce que Dian Dian ?</h2>
    <p>Dian Dian est un tracker annuel visuel qui vous permet de <strong>colorier chaque jour</strong> de l'année. Créez des pages avec vos propres légendes de couleurs, puis remplissez chaque jour pour obtenir une vue d'ensemble de votre année.</p>
    <p>Suivez vos habitudes, humeurs, séances de sport, jours de lecture, projets perso — tout ce que vous voulez voir d'un coup d'œil sur 365 jours.</p>
    <h2>Comment ça marche</h2>
    <ul>
      <li>Créez une page et définissez votre légende (ex : vert = sport, bleu = lecture).</li>
      <li>Tapez sur un jour pour le colorier.</li>
      <li>Regardez votre année se remplir, un point à la fois.</li>
      <li>Vos données se synchronisent en temps réel entre vos appareils.</li>
    </ul>
    <h2>Créé par un développeur indépendant</h2>
    <p>Dian Dian est conçu, développé et maintenu par un développeur solo. Pas de grosse équipe, pas de capital-risque — juste une passion pour l'esthétique pixel et les outils utiles.</p>
    <p>Des retours ou des idées ? <a href="/contact">Contactez-nous</a>.</p>
    <hr />
    <p style="text-align:center;font-family:'Silkscreen',monospace;font-size:13px;color:#a0855b;">Fait avec soin — un pixel à la fois.</p>`,
  'zh-CN': `
    <h1>关于点点</h1>
    <p class="subtitle">点点 — 一点一点，一天一天</p>
    <h2>什么是点点？</h2>
    <p>点点是一个可视化年度追踪器，让您<strong>为每一天涂上颜色</strong>。创建自定义页面和颜色图例，逐日填充，构建一年的美丽总览。</p>
    <p>追踪习惯、心情、锻炼、阅读、个人项目——一切您想在 365 天中一目了然的事情。</p>
    <h2>如何使用</h2>
    <ul>
      <li>创建页面并定义颜色图例（例如：绿色 = 健身，蓝色 = 阅读）。</li>
      <li>点击某一天为其涂色。</li>
      <li>看着您的年度一个点一个点地填满。</li>
      <li>数据在设备间实时同步。</li>
    </ul>
    <h2>独立开发者作品</h2>
    <p>点点由一位独立开发者设计、开发和维护。没有大团队，没有风险投资——只有对像素美学和实用工具的热爱。</p>
    <p>有反馈或想法？<a href="/contact">联系我们</a>。</p>
    <hr />
    <p style="text-align:center;font-family:'Silkscreen',monospace;font-size:13px;color:#a0855b;">用心制作——一次一个像素。</p>`,
  'zh-TW': `
    <h1>關於點點</h1>
    <p class="subtitle">點點 — 一點一點，一天一天</p>
    <h2>什麼是點點？</h2>
    <p>點點是一個視覺化年度追蹤器，讓您<strong>為每一天塗上顏色</strong>。建立自訂頁面和顏色圖例，逐日填充，構建一年的美麗總覽。</p>
    <p>追蹤習慣、心情、鍛鍊、閱讀、個人專案——一切您想在 365 天中一目了然的事情。</p>
    <h2>如何使用</h2>
    <ul>
      <li>建立頁面並定義顏色圖例（例如：綠色 = 健身，藍色 = 閱讀）。</li>
      <li>點選某一天為其上色。</li>
      <li>看著您的年度一個點一個點地填滿。</li>
      <li>資料在裝置間即時同步。</li>
    </ul>
    <h2>獨立開發者作品</h2>
    <p>點點由一位獨立開發者設計、開發和維護。沒有大團隊，沒有風險投資——只有對像素美學和實用工具的熱愛。</p>
    <p>有回饋或想法？<a href="/contact">聯繫我們</a>。</p>
    <hr />
    <p style="text-align:center;font-family:'Silkscreen',monospace;font-size:13px;color:#a0855b;">用心製作——一次一個像素。</p>`,
};

router.get('/about', (req, res) => {
  const lang = detectLang(req);
  res.type('html').send(layout(titles.about[lang], about[lang], lang));
});

// ── Contact ──

function contactContent(lang: Lang): string {
  const t = {
    en: { title: 'Contact', sub: "An idea, a bug, a question? We'd love to hear from you.", name: 'Name', email: 'Email', message: 'Message', send: 'Send', sending: 'Sending…', sent: 'Thanks, your message is sent. We reply by email.', error: 'Could not send. Please try again, or write to', delay: 'As a solo indie project, please allow up to <strong>48 hours</strong> for a response.' },
    fr: { title: 'Contact', sub: 'Une idée, un bug, une question ? Nous serions ravis de vous lire.', name: 'Nom', email: 'Email', message: 'Message', send: 'Envoyer', sending: 'Envoi…', sent: 'Merci, votre message est envoyé. Nous répondons par email.', error: "Envoi impossible. Réessayez, ou écrivez à", delay: 'En tant que projet indépendant, veuillez prévoir jusqu\'à <strong>48 heures</strong> pour une réponse.' },
    'zh-CN': { title: '联系我们', sub: '有想法、问题或遇到 bug？我们很想听到您的意见。', name: '姓名', email: '邮箱', message: '留言', send: '发送', sending: '发送中…', sent: '已发送，谢谢。我们会通过邮件回复。', error: '发送失败。请重试，或写信至', delay: '作为独立开发项目，请允许最多 <strong>48 小时</strong> 的回复时间。' },
    'zh-TW': { title: '聯繫我們', sub: '有想法、問題或遇到 bug？我們很想聽到您的意見。', name: '姓名', email: '信箱', message: '留言', send: '傳送', sending: '傳送中…', sent: '已傳送，謝謝。我們會透過電子郵件回覆。', error: '傳送失敗。請重試，或寫信至', delay: '作為獨立開發專案，請允許最多 <strong>48 小時</strong> 的回覆時間。' },
  }[lang];
  const field = 'width:100%;box-sizing:border-box;padding:10px 12px;border:1px solid #d0c8b0;border-radius:8px;background:#fffdf8;font:inherit;color:#4e4c60;';
  return `
    <h1>${t.title}</h1>
    <p class="subtitle">${t.sub}</p>

    <form id="contact-form" style="max-width:520px;margin:24px auto 0;display:grid;gap:12px;" data-sent="${t.sent}" data-error="${t.error}" data-sending="${t.sending}" data-send="${t.send}">
      <label style="display:grid;gap:4px;font-size:14px;">${t.name}<input name="name" required maxlength="80" autocomplete="name" style="${field}"></label>
      <label style="display:grid;gap:4px;font-size:14px;">${t.email}<input name="email" type="email" required maxlength="120" autocomplete="email" autocapitalize="off" spellcheck="false" style="${field}"></label>
      <label style="display:grid;gap:4px;font-size:14px;">${t.message}<textarea name="message" required maxlength="2000" rows="6" style="${field}resize:vertical;"></textarea></label>
      <button type="submit" style="justify-self:center;padding:12px 28px;background:#d8e8c8;border:2px solid #b0c8a0;border-radius:10px;color:#708060;font:inherit;font-weight:600;cursor:pointer;">${t.send}</button>
      <p id="contact-status" role="status" aria-live="polite" style="text-align:center;min-height:1.4em;margin:0;font-size:14px;"></p>
    </form>

    <p style="text-align:center;margin-top:16px;font-size:14px;">
      <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>
    </p>
    <p style="font-size:13px;color:#a0855b;margin-top:12px;text-align:center;">${t.delay}</p>

    <script>
      (function () {
        var form = document.getElementById('contact-form');
        var status = document.getElementById('contact-status');
        var button = form.querySelector('button');
        form.addEventListener('submit', function (e) {
          e.preventDefault();
          status.textContent = form.dataset.sending;
          button.disabled = true;
          fetch('/api/contact', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ name: form.name.value, email: form.email.value, message: form.message.value }),
          }).then(function (r) {
            if (!r.ok) throw new Error(String(r.status));
            status.textContent = form.dataset.sent;
            form.reset();
          }).catch(function () {
            status.textContent = form.dataset.error + ' contact@diandian.overridedev.com';
          }).then(function () { button.disabled = false; });
        });
      })();
    </script>`;
}

router.get('/contact', (req, res) => {
  const lang = detectLang(req);
  res.type('html').send(layout(titles.contact[lang], contactContent(lang), lang));
});

// ── Legal Notice (Mentions légales) ──

const legal: Record<Lang, string> = {
  en: `
    <h1>Legal Notice</h1>
    <h2>Publisher</h2>
    <ul>
      <li><strong>Company:</strong> OVERRIDE</li>
      <li><strong>Legal form:</strong> SASU (Société par Actions Simplifiée Unipersonnelle)</li>
      <li><strong>Share capital:</strong> 1 euro</li>
      <li><strong>SIREN:</strong> 953 122 868</li>
      <li><strong>Registered office:</strong> 12 Rue de Porspol, 29660 Carantec, France</li>
      <li><strong>Publication director:</strong> Charles Polart</li>
      <li><strong>Contact:</strong> <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></li>
    </ul>
    <h2>Hosting</h2>
    <ul>
      <li><strong>Provider:</strong> Vultr Holdings LLC</li>
      <li><strong>Address:</strong> 14 Cliffwood Ave, Suite 300, Matawan, NJ 07747, USA</li>
      <li><strong>Website:</strong> <a href="https://www.vultr.com" target="_blank">vultr.com</a></li>
    </ul>`,
  fr: `
    <h1>Mentions légales</h1>
    <h2>Éditeur</h2>
    <ul>
      <li><strong>Société :</strong> OVERRIDE</li>
      <li><strong>Forme juridique :</strong> SASU (Société par Actions Simplifiée Unipersonnelle)</li>
      <li><strong>Capital social :</strong> 1 euro</li>
      <li><strong>SIREN :</strong> 953 122 868</li>
      <li><strong>Siège social :</strong> 12 Rue de Porspol, 29660 Carantec, France</li>
      <li><strong>Directeur de la publication :</strong> Charles Polart</li>
      <li><strong>Contact :</strong> <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></li>
    </ul>
    <h2>Hébergement</h2>
    <ul>
      <li><strong>Prestataire :</strong> Vultr Holdings LLC</li>
      <li><strong>Adresse :</strong> 14 Cliffwood Ave, Suite 300, Matawan, NJ 07747, USA</li>
      <li><strong>Site web :</strong> <a href="https://www.vultr.com" target="_blank">vultr.com</a></li>
    </ul>`,
  'zh-CN': `
    <h1>法律声明</h1>
    <h2>发布者</h2>
    <ul>
      <li><strong>公司：</strong>OVERRIDE</li>
      <li><strong>法律形式：</strong>SASU（简易股份有限公司）</li>
      <li><strong>注册资本：</strong>1 欧元</li>
      <li><strong>SIREN：</strong>953 122 868</li>
      <li><strong>注册地址：</strong>12 Rue de Porspol, 29660 Carantec, France</li>
      <li><strong>出版总监：</strong>Charles Polart</li>
      <li><strong>联系方式：</strong><a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></li>
    </ul>
    <h2>托管服务</h2>
    <ul>
      <li><strong>服务商：</strong>Vultr Holdings LLC</li>
      <li><strong>地址：</strong>14 Cliffwood Ave, Suite 300, Matawan, NJ 07747, USA</li>
      <li><strong>网站：</strong><a href="https://www.vultr.com" target="_blank">vultr.com</a></li>
    </ul>`,
  'zh-TW': `
    <h1>法律聲明</h1>
    <h2>發布者</h2>
    <ul>
      <li><strong>公司：</strong>OVERRIDE</li>
      <li><strong>法律形式：</strong>SASU（簡易股份有限公司）</li>
      <li><strong>註冊資本：</strong>1 歐元</li>
      <li><strong>SIREN：</strong>953 122 868</li>
      <li><strong>註冊地址：</strong>12 Rue de Porspol, 29660 Carantec, France</li>
      <li><strong>出版總監：</strong>Charles Polart</li>
      <li><strong>聯繫方式：</strong><a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a></li>
    </ul>
    <h2>託管服務</h2>
    <ul>
      <li><strong>服務商：</strong>Vultr Holdings LLC</li>
      <li><strong>地址：</strong>14 Cliffwood Ave, Suite 300, Matawan, NJ 07747, USA</li>
      <li><strong>網站：</strong><a href="https://www.vultr.com" target="_blank">vultr.com</a></li>
    </ul>`,
};

router.get('/legal', (req, res) => {
  const lang = detectLang(req);
  res.type('html').send(layout(titles.legal[lang], legal[lang], lang));
});

// ── Account & data deletion (required by Google Play) ──

const deleteAccount: Record<Lang, string> = {
  en: `
    <h1>Delete your account &amp; data</h1>
    <p class="subtitle">Dian Dian (点点) — published by OVERRIDE</p>
    <h2>1. Delete your entire account</h2>
    <p>You can permanently delete your account and all associated data directly in the app:</p>
    <ul>
      <li>Open <strong>Settings</strong> (the gear icon at the top-right of the home screen).</li>
      <li>Under <strong>Account</strong>, tap <strong>Delete my data</strong> — or <strong>Delete my account and my data</strong> when your account has an email address or an Apple or Google sign-in.</li>
      <li>Confirm by typing what the app asks: your email address, or DELETE.</li>
    </ul>
    <p>Deletion is immediate and permanent.</p>
    <p><strong>Deleting your account does not cancel a subscription.</strong> Cancel it first in your App Store or Google Play subscription settings, or it will keep renewing.</p>
    <h2>2. Delete only part of your data</h2>
    <p>You do not have to delete your whole account to remove data:</p>
    <ul>
      <li>Delete any single tracker, day cell or legend at any time from within the app.</li>
      <li>Or email us at <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a> and we will handle your request.</li>
    </ul>
    <h2>3. What is deleted</h2>
    <p>Deleting your account <strong>immediately and permanently</strong> removes:</p>
    <ul>
      <li>Your account, and its email address if it has one</li>
      <li>All of your trackers, day cells, colors, legends and comments</li>
      <li>Your subscription records stored on our servers</li>
    </ul>
    <p>The deletion reaches our entire database at once.</p>
    <h2>4. What may be retained</h2>
    <ul>
      <li><strong>Backups:</strong> the encrypted backups of our database are kept 30 days. Your data is gone from them 30 days after the deletion.</li>
      <li><strong>Server log:</strong> it may hold the IP address of a refused sign-in or session token for 6 months at most. That line does not name your account.</li>
      <li><strong>Purchases:</strong> the record of your purchases stays with Apple or Google, under their own rules; we ask RevenueCat to delete its customer, the service that keeps track of purchases for us (under your account's identifier, never your email address).</li>
      <li><strong>Purchase events:</strong> if a subscription keeps renewing after the deletion, the events the store sends us are kept 13 months at most, linked to no account.</li>
      <li><strong>Emails:</strong> the emails we sent you (reset codes, the deletion confirmation) stay 30 days with Resend, our email service.</li>
    </ul>
    <h2>5. Need help?</h2>
    <p>If you cannot access the app, contact <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a> and we will delete your account for you.</p>
    <p>An account without an email address or an Apple or Google sign-in names no one we could find: delete it from the app, on a device that holds it. Unused, it is erased on its own after 12 months (after 30 days if not a single day was coloured).</p>`,
  fr: `
    <h1>Supprimer votre compte et vos données</h1>
    <p class="subtitle">Dian Dian (点点) — édité par OVERRIDE</p>
    <h2>1. Supprimer entièrement votre compte</h2>
    <p>Vous pouvez supprimer définitivement votre compte et toutes les données associées directement dans l'application :</p>
    <ul>
      <li>Ouvrez les <strong>Réglages</strong> (icône engrenage, en haut à droite de l'écran d'accueil).</li>
      <li>Dans <strong>Compte</strong>, touchez <strong>Supprimer mes données</strong> — ou <strong>Supprimer mon compte et mes données</strong> si votre compte a une adresse e-mail ou une connexion Apple ou Google.</li>
      <li>Confirmez en tapant ce que l'application demande : votre adresse e-mail, ou DELETE.</li>
    </ul>
    <p>La suppression est immédiate et définitive.</p>
    <p><strong>Supprimer votre compte n'annule pas un abonnement.</strong> Annulez-le d'abord dans les réglages d'abonnement de l'App Store ou de Google Play, sinon il continuera de se renouveler.</p>
    <h2>2. Supprimer seulement une partie de vos données</h2>
    <p>Vous n'êtes pas obligé de supprimer tout votre compte pour effacer des données :</p>
    <ul>
      <li>Supprimez à tout moment un tracker, une journée ou une légende depuis l'application.</li>
      <li>Ou écrivez-nous à <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a> et nous traiterons votre demande.</li>
    </ul>
    <h2>3. Ce qui est supprimé</h2>
    <p>La suppression de votre compte efface <strong>immédiatement et définitivement</strong> :</p>
    <ul>
      <li>Votre compte, et son adresse e-mail s'il en a une</li>
      <li>Tous vos trackers, cellules, couleurs, légendes et commentaires</li>
      <li>Vos enregistrements d'abonnement stockés sur nos serveurs</li>
    </ul>
    <p>La suppression se propage aussitôt à toute notre base de données.</p>
    <h2>4. Ce qui peut être conservé</h2>
    <ul>
      <li><strong>Sauvegardes :</strong> les sauvegardes chiffrées de notre base sont gardées 30 jours. Vos données en ont disparu 30 jours après la suppression.</li>
      <li><strong>Journal du serveur :</strong> il peut garder l'adresse IP d'une connexion ou d'un jeton de session refusés 6 mois au plus. Cette ligne ne nomme pas votre compte.</li>
      <li><strong>Achats :</strong> l'historique de vos achats reste chez Apple ou Google, selon leurs propres règles ; nous demandons à RevenueCat d'effacer le client correspondant, chez ce service qui suit les achats pour nous (sous l'identifiant de votre compte, jamais votre adresse e-mail).</li>
      <li><strong>Événements d'achat :</strong> si un abonnement continue de se renouveler après la suppression, les événements que le store nous envoie sont gardés 13 mois au plus, sans lien avec un compte.</li>
      <li><strong>E-mails :</strong> les e-mails que nous vous avons envoyés (codes de réinitialisation, confirmation de suppression) restent 30 jours chez Resend, notre service d'envoi.</li>
    </ul>
    <h2>5. Besoin d'aide ?</h2>
    <p>Si vous ne pouvez pas accéder à l'application, contactez <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a> et nous supprimerons votre compte pour vous.</p>
    <p>Un compte sans adresse e-mail ni connexion Apple ou Google ne nomme personne que nous pourrions retrouver : supprimez-le depuis l'application, sur un appareil qui l'a. Inutilisé, il est effacé de lui-même au bout de 12 mois (au bout de 30 jours si aucun jour n'a été colorié).</p>`,
  'zh-CN': `
    <h1>删除您的账户和数据</h1>
    <p class="subtitle">点点 (Dian Dian) — 由 OVERRIDE 发布</p>
    <h2>1. 删除整个账户</h2>
    <p>您可以直接在应用中永久删除您的账户及所有相关数据：</p>
    <ul>
      <li>打开<strong>设置</strong>（主屏幕右上角的齿轮图标）。</li>
      <li>在<strong>账户</strong>中点击<strong>删除我的数据</strong>；如果您的账户有电子邮箱或 Apple、Google 登录方式，则点击<strong>删除我的账号和数据</strong>。</li>
      <li>按应用的要求输入您的电子邮箱或 DELETE 以确认。</li>
    </ul>
    <p>删除是即时且永久的。</p>
    <p><strong>删除账户不会取消订阅。</strong>请先在 App Store 或 Google Play 的订阅设置中取消，否则订阅会继续续订。</p>
    <h2>2. 仅删除部分数据</h2>
    <p>您无需删除整个账户即可移除数据：</p>
    <ul>
      <li>随时在应用中删除任意单个追踪器、某一天或图例。</li>
      <li>或发送邮件至 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>，我们将处理您的请求。</li>
    </ul>
    <h2>3. 删除的内容</h2>
    <p>删除账户会<strong>即时且永久</strong>移除：</p>
    <ul>
      <li>您的账户及其电子邮箱（如有）</li>
      <li>您所有的追踪器、格子、颜色、图例和备注</li>
      <li>存储在我们服务器上的订阅记录</li>
    </ul>
    <p>删除操作会立即级联至整个数据库。</p>
    <h2>4. 可能保留的内容</h2>
    <ul>
      <li><strong>备份：</strong>数据库的加密备份保留 30 天。删除 30 天后，您的数据将从备份中消失。</li>
      <li><strong>服务器日志：</strong>可能会保留登录或会话令牌被拒绝时的 IP 地址，最多 6 个月。该记录不会指明您的账户。</li>
      <li><strong>购买：</strong>您的购买记录由 Apple 或 Google 按各自的规则保留；我们会要求 RevenueCat 删除对应的客户记录（这是代我们跟踪购买状态的服务，仅使用您的账户标识符，绝不使用您的电子邮箱）。</li>
      <li><strong>购买事件：</strong>如果删除后订阅仍在续订，应用商店发给我们的事件最多保留 13 个月，不与任何账户关联。</li>
      <li><strong>电子邮件：</strong>我们发给您的电子邮件（重置验证码、删除确认）会在我们的邮件服务 Resend 处保留 30 天。</li>
    </ul>
    <h2>5. 需要帮助？</h2>
    <p>如果您无法访问应用，请联系 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>，我们将为您删除账户。</p>
    <p>没有电子邮箱、也没有 Apple 或 Google 登录方式的账户不指向任何我们能找到的人：请在持有该账户的设备上通过应用删除它。如果未被使用，它会在 12 个月后自动清除（如果一个着色的日子都没有，则在 30 天后清除）。</p>`,
  'zh-TW': `
    <h1>刪除您的帳戶和資料</h1>
    <p class="subtitle">點點 (Dian Dian) — 由 OVERRIDE 發布</p>
    <h2>1. 刪除整個帳戶</h2>
    <p>您可以直接在應用程式中永久刪除您的帳戶及所有相關資料：</p>
    <ul>
      <li>開啟<strong>設定</strong>（主畫面右上角的齒輪圖示）。</li>
      <li>在<strong>帳戶</strong>中點擊<strong>刪除我的資料</strong>；如果您的帳戶有電子郵件或 Apple、Google 登入方式，則點擊<strong>刪除我的帳號和資料</strong>。</li>
      <li>按應用程式的要求輸入您的電子郵件或 DELETE 以確認。</li>
    </ul>
    <p>刪除是即時且永久的。</p>
    <p><strong>刪除帳戶不會取消訂閱。</strong>請先在 App Store 或 Google Play 的訂閱設定中取消，否則訂閱會繼續續訂。</p>
    <h2>2. 僅刪除部分資料</h2>
    <p>您無需刪除整個帳戶即可移除資料：</p>
    <ul>
      <li>隨時在應用程式中刪除任意單個追蹤器、某一天或圖例。</li>
      <li>或發送郵件至 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>，我們將處理您的請求。</li>
    </ul>
    <h2>3. 刪除的內容</h2>
    <p>刪除帳戶會<strong>即時且永久</strong>移除：</p>
    <ul>
      <li>您的帳戶及其電子郵件（如有）</li>
      <li>您所有的追蹤器、格子、顏色、圖例和備註</li>
      <li>儲存在我們伺服器上的訂閱紀錄</li>
    </ul>
    <p>刪除操作會立即級聯至整個資料庫。</p>
    <h2>4. 可能保留的內容</h2>
    <ul>
      <li><strong>備份：</strong>資料庫的加密備份保留 30 天。刪除 30 天後，您的資料將從備份中消失。</li>
      <li><strong>伺服器日誌：</strong>可能會保留登入或工作階段權杖被拒絕時的 IP 位址，最多 6 個月。該紀錄不會指明您的帳戶。</li>
      <li><strong>購買：</strong>您的購買紀錄由 Apple 或 Google 按各自的規則保留；我們會要求 RevenueCat 刪除對應的客戶紀錄（這是代我們追蹤購買狀態的服務，僅使用您的帳戶識別碼，絕不使用您的電子郵件）。</li>
      <li><strong>購買事件：</strong>如果刪除後訂閱仍在續訂，應用程式商店寄給我們的事件最多保留 13 個月，不與任何帳戶關聯。</li>
      <li><strong>電子郵件：</strong>我們寄給您的電子郵件（重設驗證碼、刪除確認）會在我們的郵件服務 Resend 處保留 30 天。</li>
    </ul>
    <h2>5. 需要協助？</h2>
    <p>如果您無法存取應用程式，請聯繫 <a href="mailto:contact@diandian.overridedev.com">contact@diandian.overridedev.com</a>，我們將為您刪除帳戶。</p>
    <p>沒有電子郵件、也沒有 Apple 或 Google 登入方式的帳戶不指向任何我們能找到的人：請在持有該帳戶的裝置上透過應用程式刪除它。如果未被使用，它會在 12 個月後自動清除（如果一個著色的日子都沒有，則在 30 天後清除）。</p>`,
};

router.get('/delete-account', (req, res) => {
  const lang = detectLang(req);
  res.type('html').send(layout(titles.deleteAccount[lang], deleteAccount[lang], lang));
});

export default router;
