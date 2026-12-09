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
