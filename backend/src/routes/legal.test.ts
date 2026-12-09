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
