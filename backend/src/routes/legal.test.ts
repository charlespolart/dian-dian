/**
 * The privacy policy's « Widgets » item says what the widgets' summary holds,
 * as docs/REGISTRE.md does (chantier 12, final review m8): the colors' labels
 * are the person's own words, and can say something about their health.
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const source = readFileSync(new URL('./legal.ts', import.meta.url), 'utf8');
const item = (title: string) => {
  const found = source.split('\n').find((line) => line.includes(`<li><strong>${title}`));
  assert.ok(found, title);
  return found;
};

test('the widgets item names the colors\' labels, in the four languages', () => {
  assert.match(item('Widgets:'), /their colors and their labels/);
  assert.match(item('Widgets :'), /leurs couleurs et leurs libellés/);
  assert.match(item('小组件：'), /颜色及其标签/);
  assert.match(item('小工具：'), /顏色及其標籤/);
});

// Chantier 12, lot 2: the days coloured from a widget are counted, by their day.
test('the product events name the days colored from a widget, in the four languages', () => {
  const events = source.split('<h2 id="events">').slice(1).map((part) => part.split('</ul>')[0]);
  assert.equal(events.length, 4);
  assert.match(events[0], /days colored from a widget/);
  assert.match(events[1], /les jours coloriés depuis un widget/);
  assert.match(events[2], /通过小组件上色的日期/);
  assert.match(events[3], /透過小工具上色的日期/);
});

// Chantier 12, lot 2: what widget 5 leaves on the phone, and the locked
// screen where the system can show the widgets (Today View, StandBy) — in
// Apple's own words for each language.
test('the widgets item names the gestures, the reminders\' plan, the comments and the Today View, in the four languages', () => {
  const en = item('Widgets:');
  assert.match(en, /whether today and yesterday have a comment, never the comment/);
  assert.match(en, /when each comes and for which trackers, never its text/);
  assert.match(en, /A day you color from a widget waits on your phone \(the tracker, the day, the color\) until the app opens/);
  assert.match(en, /locked screen \(Today View, StandBy\)/);
  const fr = item('Widgets :');
  assert.match(fr, /si aujourd'hui et hier ont un commentaire, jamais le commentaire/);
  assert.match(fr, /quand chacun arrive et pour quels trackers, jamais son texte/);
  assert.match(fr, /Un jour que vous coloriez depuis un widget attend sur votre téléphone \(le tracker, le jour, la couleur\) jusqu'à ce que l'app s'ouvre/);
  assert.match(fr, /écran verrouillé \(affichage du jour, mode En veille\)/);
  const hans = item('小组件：');
  assert.match(hans, /今天和昨天是否有评论/);
  assert.match(hans, /从不包括提醒的文字/);
  assert.match(hans, /会留在您的手机上（追踪器、日期、颜色），直到应用打开/);
  assert.match(hans, /“今天”视图、“待机显示”/);
  const hant = item('小工具：');
  assert.match(hant, /今天和昨天是否有評論/);
  assert.match(hant, /從不包括提醒的文字/);
  assert.match(hant, /會留在您的手機上（追蹤器、日期、顏色），直到應用程式開啟/);
  assert.match(hant, /「今天概覽」、「待機模式」/);
});

// Final review of lot 2 (M3, M4, M1): the locked screen says what the app asks
// for, true whatever the device does; on Android, what the app keeps of the
// widgets' days is in the Google backup like the rest of its data; the
// summary's days run to the end of January of next year.
test('the widgets item says what the app asks on the locked screen, what Android backs up and the days it holds', () => {
  const en = item('Widgets:');
  assert.match(en, /the app asks for the phone to be unlocked before a day is colored from one there/);
  assert.match(en, /what the widgets read and the days waiting for the app are not in the app's Google backup, but what the app keeps once it has taken them is/);
  assert.match(en, /the days from December 25 of last year to January 31 of next year/);
  assert.doesNotMatch(en, /none of it is in the app's Google backup|first asks to unlock|this year's days/);
  const fr = item('Widgets :');
  assert.match(fr, /l'app demande que le téléphone soit déverrouillé avant qu'un jour y soit colorié depuis un widget/);
  assert.match(fr, /ce que lisent les widgets et les jours qui attendent l'app ne sont pas dans la sauvegarde Google de l'app, mais ce que l'app en garde une fois qu'elle les a pris y est/);
  assert.match(fr, /les jours du 25 décembre de l'an passé au 31 janvier de l'an prochain/);
  assert.doesNotMatch(fr, /rien de cela n'est dans la sauvegarde Google|demande d'abord de déverrouiller|les jours de l'année/);
  const hans = item('小组件：');
  assert.match(hans, /应用会要求先解锁手机，才能在那里通过小组件上色/);
  assert.match(hans, /小组件读取的内容和等待应用接收的日子不在应用的 Google 备份中，但应用接收之后保留的内容/);
  assert.match(hans, /从去年12月25日到明年1月31日的日子/);
  assert.doesNotMatch(hans, /这些都不在应用的 Google 备份中|今年的日子/);
  const hant = item('小工具：');
  assert.match(hant, /應用程式會要求先解鎖手機，才能在那裡透過小工具上色/);
  assert.match(hant, /小工具讀取的內容和等待應用程式接收的日子不在應用程式的 Google 備份中，但應用程式接收之後保留的內容/);
  assert.match(hant, /從去年12月25日到明年1月31日的日子/);
  assert.doesNotMatch(hant, /這些都不在應用程式的 Google 備份中|今年的日子/);
});

// Release preparation (Charles, 2026-12-09): the Premium offer's moment
// depends on how the app is used, so the policy no longer says « no
// profiling » without a word; it says what is not done, and that the
// moment is worked out on the phone.
test('the policy says what it does not do with the data, and that the Premium offer\'s moment is worked out on the phone', () => {
  assert.match(source, /We do <strong>not<\/strong> sell your data, draw no advertising profile from it and make no automated decision about you; only the moment of the Premium offer depends on how you use the app, and that is worked out on your phone \(section 2\)\./);
  assert.match(source, /Nous ne <strong>vendons pas<\/strong> vos données, n'en tirons aucun profil publicitaire et ne prenons aucune décision automatisée qui vous concerne ; seul le moment de la proposition Premium dépend de votre usage de l'app, et ce calcul se fait sur votre téléphone \(section 2\)\./);
  assert.match(source, /我们<strong>不会<\/strong>出售您的数据，不会据此建立广告画像，也不会对您做出任何自动化决定；只有高级版推荐出现的时机取决于您使用应用的情况，而这在您的手机上计算（第 2 节）。/);
  assert.match(source, /我們<strong>不會<\/strong>出售您的資料，不會據此建立廣告側寫，也不會對您做出任何自動化決定；只有進階版推薦出現的時機取決於您使用應用程式的情況，而這在您的手機上計算（第 2 節）。/);
  assert.doesNotMatch(source, /or use it for profiling|à des fins de profilage|用于用户画像|建立您的個人側寫/);
});

// No ads for anyone (Charles, 2026-12-10): the app shows none since 2.0.0.
// The policy says so, keeps what AdMob collects in the versions up to 1.4.0
// still installed, and no longer speaks of a consent form or a settings row
// that never shipped.
test('the policy says the app shows no ads since 2.0.0, and what the versions up to 1.4.0 still do', () => {
  assert.match(source, /export const PRIVACY_UPDATED = '2026-12-22';/);
  assert.match(source, /The app has shown no ads since version 2\.0\.0, and makes no ad request to Google\. Versions up to 1\.4\.0/);
  assert.match(source, /L'application n'affiche plus de publicité depuis la version 2\.0\.0, et ne fait plus aucune demande publicitaire à Google\. Les versions jusqu'à la 1\.4\.0/);
  assert.match(source, /自 2\.0\.0 版起，应用不再显示任何广告，也不再向 Google 发出任何广告请求。尚未更新的手机上仍在使用的 1\.4\.0 及更早版本/);
  assert.match(source, /自 2\.0\.0 版起，應用程式不再顯示任何廣告，也不再向 Google 發出任何廣告請求。尚未更新的手機上仍在使用的 1\.4\.0 及更早版本/);
  // The SDK of those versions starts at the app's opening, whatever the account (no
  // measurement delay before 2.0.0), and asks no consent: the policy says both, and
  // section 3 names that processing instead of a legal basis it does not have.
  assert.match(source, /it starts when the app opens, whatever the account, and those versions display banner ads to accounts that are not Premium/);
  assert.match(source, /il démarre à l'ouverture de l'application, quel que soit le compte, et ces versions affichent des bannières publicitaires aux comptes qui ne sont pas Premium/);
  assert.match(source, /无论是哪个账户，它都会在应用打开时启动；这些版本会向非高级用户显示横幅广告/);
  assert.match(source, /無論是哪個帳戶，它都會在應用程式開啟時啟動；這些版本會向非進階使用者顯示橫幅廣告/);
  assert.match(source, /Those versions ask for no consent first\. Updating the app ends all of this\./);
  assert.match(source, /Ces versions ne demandent aucun consentement au préalable\. Mettre l'application à jour met fin à tout cela\./);
  assert.match(source, /这些版本事先不会征求您的同意。更新应用即可结束这一切。/);
  assert.match(source, /這些版本事先不會徵求您的同意。更新應用程式即可結束這一切。/);
  assert.match(source, /<li><strong>The ads of the app's older versions<\/strong> \(section 8\): versions up to 1\.4\.0 ask for no consent before Google's SDK starts; this ends when you update the app\.<\/li>/);
  assert.match(source, /<li><strong>La publicité des anciennes versions de l'application<\/strong> \(section 8\) : les versions jusqu'à la 1\.4\.0 ne demandent aucun consentement avant le démarrage du SDK de Google ; cela prend fin quand vous mettez l'application à jour\.<\/li>/);
  assert.match(source, /<li><strong>旧版应用中的广告<\/strong>（第 8 节）：1\.4\.0 及更早版本在 Google 的 SDK 启动前不会征求您的同意；更新应用后即告结束。<\/li>/);
  assert.match(source, /<li><strong>舊版應用程式中的廣告<\/strong>（第 8 節）：1\.4\.0 及更早版本在 Google 的 SDK 啟動前不會徵求您的同意；更新應用程式後即告結束。<\/li>/);
  assert.doesNotMatch(source, /To fund the free version|Pour financer la version gratuite|为免费版提供资金|為免費版提供資金/);
  assert.doesNotMatch(source, /Ad privacy choices|Choix publicitaires|广告隐私选择|廣告隱私選擇/);
  assert.doesNotMatch(source, /Google's form|formulaire de Google|Google 的表单|Google 的表單/);
});

// The landing page has an address of its own since 2026-12-22
// (lib/siteHosts.ts): the pages are signed with it, whichever address they
// are read at.
test('the pages are signed with the site\'s public address, in the four languages', () => {
  const footer = source.split('\n').find((line) => line.trimStart().startsWith('footer:'));
  assert.ok(footer);
  assert.equal(footer.split('${LANDING_HOST}').length - 1, 4);
  assert.doesNotMatch(footer, /overridedev/);
});

// Charles, 2026-12-22: the contact address is contact@diandiantracker.com.
// The privacy policy, the terms, the legal notice, the deletion page and the
// contact page all say so; the old address keeps being delivered.
test('every page names the contact address of the landing page\'s domain, and none the old one', () => {
  assert.equal(source.match(/contact@diandian\.overridedev\.com/g), null);
  assert.equal(source.match(/href="mailto:contact@diandiantracker\.com">contact@diandiantracker\.com<\/a>/g)?.length, 33);
  assert.match(source, /form\.dataset\.error \+ ' contact@diandiantracker\.com'/);
});

// The dates move with the texts: the policy's and the terms' name the address.
test('the policy and the terms are dated the day their contact address changed', () => {
  assert.match(source, /export const PRIVACY_UPDATED = '2026-12-22';/);
  assert.match(source, /Last updated: December 22, 2026/);
  assert.match(source, /Dernière mise à jour : 22 décembre 2026/);
  assert.equal(source.match(/2026年12月22日/g)?.length, 2);
  assert.equal(source.match(/March 26, 2026|26 mars 2026|2026年3月26日/g), null);
});
