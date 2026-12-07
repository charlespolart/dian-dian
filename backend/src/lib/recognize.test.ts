import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fold, recognize } from './recognize.js';

// The catalogue shared with the app (chantier 5): every form of every template, in each language.
const catalogue = JSON.parse(readFileSync(new URL('./trackerTemplates.json', import.meta.url), 'utf8'));
const LANGS = ['en', 'fr', 'zh-CN', 'zh-TW'];

test('every form of every template is recognised from its labels, in each of the four languages', () => {
  for (const t of catalogue.templates) {
    for (const [form, legends] of Object.entries(t.forms) as [string, { labels: Record<string, string> }[]][]) {
      for (const lang of LANGS) {
        const found = recognize(legends.map((l) => l.labels[lang]));
        assert.deepEqual(found && 'template' in found ? [found.template, found.form] : found, [t.id, form], `${t.id} ${form} ${lang}`);
      }
    }
  }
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
