/**
 * The site's French pages (the policy, which the app also opens, the terms,
 * the legal notice, the deletion page, about, contact, the audience opt-out)
 * keep French typography: a non-breaking space before « : ; ? ! % » and after
 * «, never a plain one that lets the mark fall alone at the start of a line.
 * Found by the device check-list's simulator pass (2026-12-10), as in the app.
 */
import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { test } from 'node:test';
import express from 'express';
import { codeEmail, policyChangedEmail } from '../lib/emailTexts.js';
import router, { layout } from './legal.js';

/** The page's words: no tags, no script, no style. */
const words = (html: string) => html.replace(/<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>/g, ' ').replace(/<[^>]*>/g, ' ');
const wrong = (html: string) => (words(html).match(/.{0,30}(?:[^\s] [:;?!%»]|« [^\s]).{0,10}/g) ?? []);

test('the French pages: no plain space before : ; ? ! % » nor after «', async () => {
  const app = express();
  app.use(router);
  const server = app.listen(0);
  try {
    const port = (server.address() as AddressInfo).port;
    for (const path of ['/privacy', '/terms', '/legal', '/delete-account', '/about', '/contact', '/privacy/audience']) {
      const html = await fetch(`http://127.0.0.1:${port}${path}?lang=fr`).then((r) => r.text());
      assert.ok(html.includes('lang="fr"'), path);
      assert.deepEqual(wrong(html), [], path);
    }
  } finally {
    server.close();
  }
});

test('only the words change: tags, attributes and scripts are left as they are, and other languages too', () => {
  const html = layout('T', '<p class="a">Question : <a href="?x=1">oui ?</a></p><script>var a = b ? c : d;</script>', 'fr');
  assert.ok(html.includes('Question : <a href="?x=1">oui ?</a>'));
  assert.ok(html.includes('var a = b ? c : d;'), 'a script is code');
  assert.ok(layout('T', '<p>Question : oui ?</p>', 'en').includes('Question : oui ?'), 'English is not French');
});

// The same pass: Simplified Chinese quotes with “ ” (GB/T 15834), as the app now does; Traditional with 「 」.
test('the Chinese pages and e-mails: “ ” in Simplified Chinese, 「 」 in Traditional', async () => {
  const app = express();
  app.use(router);
  const server = app.listen(0);
  try {
    const port = (server.address() as AddressInfo).port;
    for (const path of ['/privacy', '/terms', '/legal', '/delete-account', '/about', '/contact', '/privacy/audience']) {
      const cn = words(await fetch(`http://127.0.0.1:${port}${path}?lang=zh-CN`).then((r) => r.text()));
      const tw = words(await fetch(`http://127.0.0.1:${port}${path}?lang=zh-TW`).then((r) => r.text()));
      assert.deepEqual(cn.match(/.{0,12}[「」].{0,12}/g) ?? [], [], `${path} zh-CN`);
      assert.deepEqual(tw.match(/.{0,12}[“”].{0,12}/g) ?? [], [], `${path} zh-TW`);
    }
  } finally {
    server.close();
  }
  for (const mail of [policyChangedEmail('zh-CN'), codeEmail('zh-CN', '1')]) assert.ok(!/[「」]/.test(mail.html), mail.subject);
  for (const mail of [policyChangedEmail('zh-TW'), codeEmail('zh-TW', '1')]) assert.ok(!/[“”]/.test(mail.html), mail.subject);
});
