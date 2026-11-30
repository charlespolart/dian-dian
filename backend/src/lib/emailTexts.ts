/**
 * The texts of the e-mails the server sends, in the four languages of the
 * app (chantier 9, lot 2): a code, a deleted account. Pure: what is sent is
 * decided in `email.ts`.
 */
export type MailLang = 'en' | 'fr' | 'zh-CN' | 'zh-TW';
const LANGS: MailLang[] = ['en', 'fr', 'zh-CN', 'zh-TW'];

/** The language asked by the request, else the account's, else English. */
export function resolveLang(asked: MailLang | null, accountLang: string | null): MailLang {
  if (asked) return asked;
  return LANGS.includes(accountLang as MailLang) ? (accountLang as MailLang) : 'en';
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
  intro: { en: 'Enter this code in the app:', fr: 'Saisissez ce code dans l\'app :', 'zh-CN': '请在应用中输入此验证码：', 'zh-TW': '請在 App 中輸入此驗證碼：' },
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
    fr: 'L\'adresse de votre compte a été remplacée par {masked}. Si ce n\'est pas vous, annulez ce changement : votre ancienne adresse sera rétablie, et tous les appareils connectés à ce compte seront déconnectés.',
    'zh-CN': '你的账户邮箱已被更换为 {masked}。如果不是你本人操作，请撤销此更改：旧邮箱将被恢复，登录此账户的所有设备都会被退出。',
    'zh-TW': '你的帳戶電子郵件已被更換為 {masked}。如果不是你本人操作，請撤銷此變更：舊電子郵件將被恢復，登入此帳戶的所有裝置都會被登出。',
  },
  button: changed.button,
  done: {
    en: 'Your old address is back. Every device was signed out: sign in again with a code sent to this address.',
    fr: 'Votre ancienne adresse est rétablie. Tous les appareils ont été déconnectés : reconnectez-vous avec un code envoyé à cette adresse.',
    'zh-CN': '你的旧邮箱已恢复。所有设备都已退出登录：请用发送到此邮箱的验证码重新登录。',
    'zh-TW': '你的舊電子郵件已恢復。所有裝置都已登出：請用寄到此電子郵件的驗證碼重新登入。',
  },
  invalid: { en: 'This link no longer works.', fr: 'Ce lien ne vaut plus.', 'zh-CN': '此链接已失效。', 'zh-TW': '此連結已失效。' },
  taken: {
    en: 'Your old address was taken meanwhile: this link can no longer bring it back. Write to us at contact@diandian.overridedev.com.',
    fr: 'Votre ancienne adresse a été reprise entre-temps : ce lien ne peut plus la rétablir. Écrivez-nous à contact@diandian.overridedev.com.',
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
