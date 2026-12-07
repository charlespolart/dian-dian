import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fold, recognize } from './recognize.js';

// The catalogue shared with the app (chantier 5): every form of every template, in each language.
const catalogue = JSON.parse(readFileSync(new URL('./trackerTemplates.json', import.meta.url), 'utf8'));
const LANGS = ['en', 'fr', 'zh-CN', 'zh-TW'];

// The legends app 1.4.0 made (its first-tracker flow): the only ones a tracker
// without settings can carry. Any other match would be an accident — a
// person's own Heavy / Medium / Light read as a Cycle (final review, I2).
const MADE_BY_1_4_0: Record<string, string> = { mood: 'new', sleep: 'old', exercise: 'old', reading: 'old', habits: 'old' };

test('the legends app 1.4.0 made are recognised, in each of the four languages', () => {
  for (const [id, form] of Object.entries(MADE_BY_1_4_0)) {
    const legends = catalogue.templates.find((t: { id: string }) => t.id === id).forms[form] as { labels: Record<string, string> }[];
    for (const lang of LANGS) {
      assert.deepEqual(recognize(legends.map((l) => l.labels[lang])), { template: id, form }, `${id} ${form} ${lang}`);
    }
  }
});

test('a legend 1.4.0 never made is never recognised: the new templates, the new forms', () => {
  for (const t of catalogue.templates) {
    for (const [form, legends] of Object.entries(t.forms) as [string, { labels: Record<string, string> }[]][]) {
      if (MADE_BY_1_4_0[t.id] === form) continue;
      for (const lang of LANGS) {
        assert.equal(recognize(legends.map((l) => l.labels[lang])), null, `${t.id} ${form} ${lang}`);
      }
    }
  }
  assert.equal(recognize(['Heavy', 'Medium', 'Light']), null, 'a person\'s own scale, never a Cycle');
});

test('the labels count, in their order; case, accents and spaces aside', () => {
  assert.deepEqual(recognize(['GÉNIAL', 'super', ' Bien ', 'bof', 'Mou']), { template: 'mood', form: 'new' });
  assert.deepEqual(recognize(['Genial', 'Super', 'Bien', 'Bof', 'Mou']), { template: 'mood', form: 'new' });
  assert.equal(recognize(['Super', 'Génial', 'Bien', 'Bof', 'Mou']), null, 'another order');
  assert.equal(recognize(['Génial', 'Super', 'Bien', 'Bof']), null, 'one colour less');
  assert.equal(recognize(['Génial', 'Super', 'Bien', 'Bof', 'Triste']), null, 'one label changed');
  assert.equal(recognize(['Great', 'Super', 'Bien', 'Bof', 'Mou']), null, 'two languages mixed');
  assert.equal(recognize([]), null);
});

test('« Autre… » of the first-tracker flow: a scale, every day, no template', () => {
  for (const lang of LANGS) assert.deepEqual(recognize(catalogue.other.labels.map((l: Record<string, string>) => l[lang])), { other: true }, lang);
});

test('folding: what a person may type differently', () => {
  assert.equal(fold('  À   Moitié '), 'a moitie');
  assert.equal(fold('5 h et −'), '5 h et −');
});
