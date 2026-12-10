/**
 * The texts of the e-mails the server sends, in the four languages of the
 * app (chantier 9, lot 2): a code, a deleted account. Pure: what is sent is
 * decided in `email.ts`.
 */
export type MailLang = 'en' | 'fr' | 'zh-CN' | 'zh-TW';
const LANGS: MailLang[] = ['en', 'fr', 'zh-CN', 'zh-TW'];

/**
 * An account's language as the app records it — its own names, `zhCN` and
 * `zhTW`, for the two Chinese —, or null when the person never chose one.
 */
export function accountMailLang(accountLang: string | null): MailLang | null {
  if (accountLang === 'zhCN') return 'zh-CN';
  if (accountLang === 'zhTW') return 'zh-TW';
  return LANGS.includes(accountLang as MailLang) ? (accountLang as MailLang) : null;
}

/** The language asked by the request, else the account's, else English. */
export function resolveLang(asked: MailLang | null, accountLang: string | null): MailLang {
  return asked ?? accountMailLang(accountLang) ?? 'en';
}

const escape = (text: string) => text.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

function layout(paragraphs: string): string {
  return `
      <div style="font-family:sans-serif;max-width:480px;margin:0 auto;padding:24px;">
        <h2 style="color:#9090b0;">Dian Dian (点点)</h2>
        ${paragraphs}
      </div>
    `;
}

const code = {
  subject: { en: '{code} is your Dian Dian code', fr: '{code} est votre code Dian Dian', 'zh-CN': '{code} 是你的点点验证码', 'zh-TW': '{code} 是你的點點驗證碼' },
  intro: { en: 'Enter this code in the app:', fr: 'Saisissez ce code dans l\'app\u00A0:', 'zh-CN': '请在应用中输入此验证码：', 'zh-TW': '請在 App 中輸入此驗證碼：' },
  outro: {
    en: 'It expires in 10 minutes. If you did not ask for it, ignore this e-mail.',
    fr: 'Il expire dans 10 minutes. Si vous ne l\'avez pas demandé, ignorez cet e-mail.',
    'zh-CN': '验证码 10 分钟后失效。如果不是你本人请求的，请忽略此邮件。',
    'zh-TW': '驗證碼 10 分鐘後失效。如果不是你本人要求的，請忽略此郵件。',
  },
} as const;

/** The code e-mail: one text, whether the address has an account or not (case 70). */
export function codeEmail(lang: MailLang, digits: string): { subject: string; html: string } {
  return {
    subject: code.subject[lang].replace('{code}', digits),
    html: layout(`<p>${escape(code.intro[lang])}</p>
        <p style="text-align:center;margin:24px 0;">
          <span style="display:inline-block;padding:16px 24px;background:#d8e8c8;border-radius:8px;color:#708060;font-size:32px;font-weight:bold;letter-spacing:8px;font-family:monospace;">${escape(digits)}</span>
        </p>
        <p style="color:#999;font-size:13px;">${escape(code.outro[lang])}</p>`),
  };
}

const deleted = {
  subject: { en: 'Account deleted — Dian Dian', fr: 'Compte supprimé — Dian Dian', 'zh-CN': '账户已删除 — 点点', 'zh-TW': '帳戶已刪除 — 點點' },
  body: {
    en: 'Your account and all its data have been permanently deleted. If you ever want to come back, you can create a new account at any time.',
    fr: 'Votre compte et toutes ses données ont été supprimés définitivement. Si vous voulez revenir un jour, vous pouvez créer un nouveau compte à tout moment.',
    'zh-CN': '你的账户及其所有数据已被永久删除。如果你想回来，随时可以创建新账户。',
    'zh-TW': '你的帳戶及其所有資料已被永久刪除。如果你想回來，隨時可以建立新帳戶。',
  },
} as const;

export function accountDeletedEmail(lang: MailLang): { subject: string; html: string } {
  return { subject: deleted.subject[lang], html: layout(`<p>${escape(deleted.body[lang])}</p>`) };
}

/** The privacy policy rewritten for the single release: what changes for the person, once, at the release. */
const policy = {
  subject: {
    en: 'Our privacy policy is changing — Dian Dian',
    fr: 'Notre politique de confidentialité change — Dian Dian',
    'zh-CN': '我们的隐私政策有更新 — 点点',
    'zh-TW': '我們的隱私權政策有更新 — 點點',
  },
  intro: {
    en: 'A new version of Dian Dian is on its way, and our privacy policy, rewritten, now says everything the app keeps and why. What changes for you:',
    fr: 'Une nouvelle version de Dian Dian arrive, et notre politique de confidentialité, réécrite, dit maintenant tout ce que l\'app garde et pourquoi. Ce qui change pour vous\u00A0:',
    'zh-CN': '点点的新版本即将推出，我们的隐私政策也已重写，完整说明应用保存了什么、为什么保存。对你来说的变化：',
    'zh-TW': '點點的新版本即將推出，我們的隱私權政策也已重寫，完整說明應用程式保存了什麼、為什麼保存。對你來說的變化：',
  },
  changes: {
    en: [
      'A Cycle tracker keeps health data: the app asks for your consent first, and that data serves only you.',
      'An account becomes optional: you can use the app without one, or sign in with a code sent by email; a copy of your trackers stays on your phone so that the app works offline.',
      'The app notes what you do in it (a screen opened, a button tapped, never the content of your trackers) to get better; you can ask us to stop.',
      'Premium is offered to you now and then; you can ask us not to do it any more.',
      'In Europe, the app asks for your consent to the ads of the free version.',
      'The widgets keep a summary of your trackers on your phone.',
    ],
    fr: [
      'Un tracker Cycle garde des données de santé\u00A0: l\'app vous demande d\'abord votre accord, et ces données ne servent qu\'à vous.',
      'Le compte devient facultatif\u00A0: vous pouvez utiliser l\'app sans compte, ou vous connecter avec un code reçu par e-mail\u00A0; une copie de vos trackers reste sur votre téléphone pour que l\'app marche hors ligne.',
      'L\'app note ce que vous y faites (un écran ouvert, un bouton touché, jamais le contenu de vos trackers) pour s\'améliorer\u00A0; vous pouvez nous demander d\'arrêter.',
      'Premium vous est proposé de temps en temps\u00A0; vous pouvez nous demander de ne plus le faire.',
      'En Europe, l\'app vous demande votre accord pour la publicité de la version gratuite.',
      'Les widgets gardent sur votre téléphone un résumé de vos trackers.',
    ],
    'zh-CN': [
      '“生理期”追踪器会保存健康数据：应用会先征求你的同意，这些数据只为你所用。',
      '账户变为可选：你可以不注册直接使用应用，也可以用邮件收到的验证码登录；你的追踪器会在手机上保留一份副本，离线也能使用。',
      '应用会记录你在其中的操作（打开的页面、点按的按钮，绝不包括追踪器的内容），用来改进应用；你可以要求我们停止。',
      '我们会不时向你推荐高级版；你可以要求我们不再推荐。',
      '在欧洲，应用会就免费版的广告征求你的同意。',
      '小组件会在你的手机上保存一份追踪器摘要。',
    ],
    'zh-TW': [
      '「生理期」追蹤器會保存健康資料：應用程式會先徵求你的同意，這些資料只為你所用。',
      '帳戶變為選用：你可以不註冊直接使用應用程式，也可以用電子郵件收到的驗證碼登入；你的追蹤器會在手機上保留一份副本，離線也能使用。',
      '應用程式會記錄你在其中的操作（開啟的畫面、點按的按鈕，絕不包括追蹤器的內容），用來改進應用程式；你可以要求我們停止。',
      '我們會不時向你推薦進階版；你可以要求我們不再推薦。',
      '在歐洲，應用程式會就免費版的廣告徵求你的同意。',
      '小工具會在你的手機上保存一份追蹤器摘要。',
    ],
  },
  outro: {
    en: ['We do not sell your data. The whole policy:', 'A question, or you object to one of these uses? Reply to this email.'],
    fr: ['Nous ne vendons pas vos données. Toute la politique\u00A0:', 'Une question, ou vous refusez l\'un de ces usages\u00A0? Répondez à cet e-mail.'],
    'zh-CN': ['我们不会出售你的数据。完整政策：', '有疑问，或不同意其中某项用途？直接回复这封邮件即可。'],
    'zh-TW': ['我們不會出售你的資料。完整政策：', '有疑問，或不同意其中某項用途？直接回覆這封郵件即可。'],
  },
} as const;

function policyVersion(lang: MailLang): string {
  const url = `https://diandian.overridedev.com/privacy?lang=${lang}`;
  const [policyLine, replyLine] = policy.outro[lang];
  return `<p>${escape(policy.intro[lang])}</p>
        <ul>${policy.changes[lang].map((change) => `<li>${escape(change)}</li>`).join('')}</ul>
        <p>${escape(policyLine)} <a href="${url}">${url}</a></p>
        <p>${escape(replyLine)}</p>`;
}

/** In the account's language; null (never chosen in the app): the four versions, English first. */
export function policyChangedEmail(lang: MailLang | null): { subject: string; html: string } {
  if (lang) return { subject: policy.subject[lang], html: layout(policyVersion(lang)) };
  return { subject: policy.subject.en, html: layout(LANGS.map(policyVersion).join('\n        <hr>\n        ')) };
}

const changed = {
  subject: {
    en: 'The address of your Dian Dian account was replaced',
    fr: 'L\'adresse de votre compte Dian Dian a été remplacée',
    'zh-CN': '你的点点账户邮箱已被更换',
    'zh-TW': '你的點點帳戶電子郵件已被更換',
  },
  body: {
    en: 'The address of your account was replaced by {masked}. If it was not you, undo this change.',
    fr: 'L\'adresse de votre compte a été remplacée par {masked}. Si ce n\'est pas vous, annulez ce changement.',
    'zh-CN': '你的账户邮箱已被更换为 {masked}。如果不是你本人操作，请撤销此更改。',
    'zh-TW': '你的帳戶電子郵件已被更換為 {masked}。如果不是你本人操作，請撤銷此變更。',
  },
  button: { en: 'Undo this change', fr: 'Annuler ce changement', 'zh-CN': '撤销此更改', 'zh-TW': '撤銷此變更' },
  validity: {
    en: 'This link works for 7 days.',
    fr: 'Ce lien vaut 7 jours.',
    'zh-CN': '此链接 7 天内有效。',
    'zh-TW': '此連結 7 天內有效。',
  },
} as const;

/** To the old, proved address of an account whose address was replaced (case 77). */
export function emailChangedEmail(lang: MailLang, masked: string, link: string): { subject: string; html: string } {
  return {
    subject: changed.subject[lang],
    html: layout(`<p>${escape(changed.body[lang].replace('{masked}', masked))}</p>
        <p style="text-align:center;margin:24px 0;">
          <a href="${escape(link)}" style="display:inline-block;padding:12px 24px;background:#d8e8c8;border-radius:8px;color:#708060;text-decoration:none;font-weight:bold;">${escape(changed.button[lang])}</a>
        </p>
        <p style="color:#999;font-size:13px;">${escape(changed.validity[lang])}</p>`),
  };
}

const merged = {
  body: {
    en: 'The address of your account was replaced by {masked}, and your account was joined with the account that had this address. If it was not you, write to us at contact@diandian.overridedev.com.',
    fr: 'L\'adresse de votre compte a été remplacée par {masked}, et votre compte a été réuni avec le compte qui avait cette adresse. Si ce n\'est pas vous, écrivez-nous à contact@diandian.overridedev.com.',
    'zh-CN': '你的账户邮箱已被更换为 {masked}，并且你的账户已与使用该邮箱的账户合并。如果不是你本人操作，请写信至 contact@diandian.overridedev.com。',
    'zh-TW': '你的帳戶電子郵件已被更換為 {masked}，並且你的帳戶已與使用該電子郵件的帳戶合併。如果不是你本人操作，請寫信至 contact@diandian.overridedev.com。',
  },
} as const;

/**
 * To the old, proved address of an account whose new address belonged to
 * another account, the two joined (case 77): no undo link, since a join is
 * not undone by a link — write to support.
 */
export function emailMergedEmail(lang: MailLang, masked: string): { subject: string; html: string } {
  return { subject: changed.subject[lang], html: layout(`<p>${escape(merged.body[lang].replace('{masked}', masked))}</p>`) };
}

/** The undo page's texts (case 77), in the four languages. */
export const undoPage = {
  title: { en: 'Undo an address change', fr: 'Annuler un changement d\'adresse', 'zh-CN': '撤销邮箱更改', 'zh-TW': '撤銷電子郵件變更' },
  ask: {
    en: 'The address of your account was replaced by {masked}. If it was not you, undo this change: your old address comes back, and every device signed in to this account is signed out.',
    fr: 'L\'adresse de votre compte a été remplacée par {masked}. Si ce n\'est pas vous, annulez ce changement\u00A0: votre ancienne adresse sera rétablie, et tous les appareils connectés à ce compte seront déconnectés.',
    'zh-CN': '你的账户邮箱已被更换为 {masked}。如果不是你本人操作，请撤销此更改：旧邮箱将被恢复，登录此账户的所有设备都会被退出。',
    'zh-TW': '你的帳戶電子郵件已被更換為 {masked}。如果不是你本人操作，請撤銷此變更：舊電子郵件將被恢復，登入此帳戶的所有裝置都會被登出。',
  },
  button: changed.button,
  done: {
    en: 'Your old address is back. Every device was signed out: sign in again with a code sent to this address.',
    fr: 'Votre ancienne adresse est rétablie. Tous les appareils ont été déconnectés\u00A0: reconnectez-vous avec un code envoyé à cette adresse.',
    'zh-CN': '你的旧邮箱已恢复。所有设备都已退出登录：请用发送到此邮箱的验证码重新登录。',
    'zh-TW': '你的舊電子郵件已恢復。所有裝置都已登出：請用寄到此電子郵件的驗證碼重新登入。',
  },
  invalid: { en: 'This link no longer works.', fr: 'Ce lien ne vaut plus.', 'zh-CN': '此链接已失效。', 'zh-TW': '此連結已失效。' },
  taken: {
    en: 'Your old address was taken meanwhile: this link can no longer bring it back. Write to us at contact@diandian.overridedev.com.',
    fr: 'Votre ancienne adresse a été reprise entre-temps\u00A0: ce lien ne peut plus la rétablir. Écrivez-nous à contact@diandian.overridedev.com.',
    'zh-CN': '你的旧邮箱已被他人使用：此链接无法再恢复它。请写信至 contact@diandian.overridedev.com。',
    'zh-TW': '你的舊電子郵件已被他人使用：此連結無法再恢復它。請寫信至 contact@diandian.overridedev.com。',
  },
} as const;

const registerClosed = {
  en: 'Update the app to create an account by email.',
  fr: 'Mettez l\'app à jour pour créer un compte par e-mail.',
  'zh-CN': '请更新应用后再通过邮箱创建账户。',
  'zh-TW': '請更新 App 後再透過電子郵件建立帳戶。',
} as const;

const providerTaken = {
  en: 'This address already has an account. Update the app to link {provider} to it.',
  fr: 'Cette adresse a déjà un compte. Mettez l\'app à jour pour y relier {provider}.',
  'zh-CN': '此邮箱已有账户。请更新应用后再关联 {provider}。',
  'zh-TW': '此電子郵件已有帳戶。請更新 App 後再連結 {provider}。',
} as const;

/** Apple or Google on an address that has an account, for an app that cannot link it (1.4.0). */
export function providerTakenText(lang: MailLang, provider: 'apple' | 'google'): string {
  return providerTaken[lang].replace('{provider}', provider === 'apple' ? 'Apple' : 'Google');
}

/** What `/register` answers every version since lot 2 (shown as it is by app 1.4.0). */
export function registerClosedText(lang: MailLang): string {
  return registerClosed[lang];
}
