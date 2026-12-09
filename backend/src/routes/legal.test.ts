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
