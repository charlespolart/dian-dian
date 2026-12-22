import assert from 'node:assert/strict';
import { test } from 'node:test';
import { accountDeletedEmail, codeEmail, emailChangedEmail, emailMergedEmail, policyChangedEmail, providerTakenText, registerClosedText, resolveLang, undoPage } from './emailTexts.js';
import { CONTACT_EMAIL, MAIL_SENDER } from './siteHosts.js';

test('the code e-mail exists in the four languages, with the code in its subject and its body', () => {
  for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW'] as const) {
    const mail = codeEmail(lang, '042137');
    assert.ok(mail.subject.includes('042137'), lang);
    assert.ok(mail.html.includes('042137'), lang);
    assert.ok(mail.html.includes('10'), `${lang}: says it lasts 10 minutes`);
  }
  assert.notEqual(codeEmail('fr', '1').subject, codeEmail('en', '1').subject);
});

test('the code e-mail says nothing of an account: one text whether the address has one or not', () => {
  for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW'] as const) {
    assert.ok(!/account|compte|账|帳/.test(codeEmail(lang, '123456').html), lang);
  }
});

test('the deletion e-mail exists in the four languages', () => {
  const subjects = new Set((['en', 'fr', 'zh-CN', 'zh-TW'] as const).map((lang) => accountDeletedEmail(lang).subject));
  assert.equal(subjects.size, 4);
});

test('the refusal of /register, in the language asked, else English (app 1.4.0 sends none)', () => {
  assert.equal(registerClosedText('fr'), 'Mettez l\'app à jour pour créer un compte par e-mail.');
  assert.equal(registerClosedText('en'), 'Update the app to create an account by email.');
});

test('a language: the one asked, else the account\'s, else English', () => {
  assert.equal(resolveLang(null, null), 'en');
  assert.equal(resolveLang(null, 'zh-TW'), 'zh-TW');
  assert.equal(resolveLang('fr', 'zh-TW'), 'fr');
  assert.equal(resolveLang(null, 'xx'), 'en', 'a language the server does not have');
});

test('Apple or Google on an address that has an account, for app 1.4.0 (shown as it is)', () => {
  assert.equal(providerTakenText('fr', 'apple'), 'Cette adresse a déjà un compte. Mettez l\'app à jour pour y relier Apple.');
  assert.equal(providerTakenText('en', 'google'), 'This address already has an account. Update the app to link Google to it.');
});

test('an address change that joined two accounts: the old address is told, with no link, to write to support (case 77)', () => {
  for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW'] as const) {
    const mail = emailMergedEmail(lang, 'n•••@exemple.fr');
    assert.ok(mail.html.includes('n•••@exemple.fr'), lang);
    assert.ok(mail.html.includes(MAIL_SENDER), `${lang}: says where to write, the address the e-mail comes from`);
    assert.ok(!mail.html.includes('diandiantracker.com'), `${lang}: no address of a domain too new for the spam filters`);
    assert.ok(!mail.html.includes('<a '), `${lang}: no link that would then refuse`);
  }
  assert.equal(emailMergedEmail('fr', 'x').html.includes('réuni'), true);
});

// The app records the language as its own name (`Language.name`: zhCN, zhTW),
// never zh-CN: a Chinese account's e-mails fell back to English whenever the
// request said no language (app 1.4.0 says none) — release preparation, 2026-12-09.
test('an account\'s language as the app records it', () => {
  assert.equal(resolveLang(null, 'zhCN'), 'zh-CN');
  assert.equal(resolveLang(null, 'zhTW'), 'zh-TW');
  assert.equal(resolveLang(null, 'zh-TW'), 'zh-TW');
  assert.equal(resolveLang(null, 'fr'), 'fr');
  assert.equal(resolveLang(null, null), 'en');
  assert.equal(resolveLang('fr', 'zhCN'), 'fr', 'the request first');
});

// Found by the device check-list's simulator pass (2026-12-10), as in the
// app: French puts a non-breaking space before « : ; ? ! % » and after « «,
// never a plain one that lets the mark fall alone at the start of a line
// (« Saisissez ce code dans l'app : », the policy e-mail, the address change).
test('the French e-mails and the undo page: no plain space before : ; ? ! % » nor after «', () => {
  const texts = [
    codeEmail('fr', '042137'), accountDeletedEmail('fr'), policyChangedEmail('fr'),
    emailChangedEmail('fr', 'a***@b.fr', 'https://example.test/undo'), emailMergedEmail('fr', 'a***@b.fr'),
  ].flatMap((m) => [m.subject, m.html.replace(/<[^>]*>/g, ' ')]);
  texts.push(providerTakenText('fr', 'apple'), providerTakenText('fr', 'google'), registerClosedText('fr'));
  for (const entry of Object.values(undoPage)) texts.push((entry as Record<string, string>).fr);
  const wrong = texts.filter((t) => /[^\s] [:;?!%»]|« [^\s]/.test(t));
  assert.deepEqual(wrong, []);
});

// A page of the site, not an e-mail: it names the contact address.
test('the undo page, when the old address was taken meanwhile, says to write to the contact address', () => {
  for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW'] as const) {
    assert.ok(undoPage.taken[lang].includes(CONTACT_EMAIL), lang);
    assert.ok(!undoPage.taken[lang].includes('overridedev'), lang);
  }
});
