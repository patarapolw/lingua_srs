// The JMdict page (lib/languages/japanese/jmdict/jmdict_view.dart).

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { expect } from '../../../support/app.mjs';
import { root } from '../../../support/profiles.mjs';

/// Offers a dictionary of 2,500 made-up words, over three lines of the file,
/// every tenth with an example sentence, where the build has no real one
/// (tool/jmdict/fetch.sh puts it there).
async function offerDictionary(app) {
  if (fs.existsSync(path.join(root, 'dictionaries', 'jmdict-2.json'))) return;
  const tags = [
    ['common', 'commonness', 'common words'],
    ['any-verb', 'partOfSpeech', 'verb (any)'],
    ['n', 'partOfSpeech', 'noun'],
    ['food', 'subject', 'food, cooking'],
    ['med', 'subject', 'medicine'],
    ['pol', 'usage', 'polite language'],
    ['ksb', 'dialect', 'Kansai-ben'],
  ];
  const words = Array.from({ length: 2500 }, (_, i) => [
    i + 1, `食${i}`, 'しょく', i % 200, [
      [0, 2, 3 + (i % 4)], `made-up word ${i}`,
      ...(i % 10 === 0 ? [[i + 1, `食${i}`, `食${i}を食べた。`, `I ate made-up word ${i}.`]] : []),
    ],
  ]);
  // JmdictHeader.format, which also names the version below.
  const lines = [{ format: 2, date: '2026-12-24', entries: words.length, tags }];
  for (let i = 0; i < words.length; i += 1000) lines.push(words.slice(i, i + 1000));
  const file = zlib.gzipSync(lines.map((line) => JSON.stringify(line)).join('\n'));
  await app.page.route('**/dictionaries/jmdict-2.jsonl.gz', (route) =>
    route.fulfill({ body: file, contentType: 'application/gzip' }));
  await app.page.route('**/dictionaries/jmdict-2.json', (route) =>
    route.fulfill({
      json: {
        format: 2,
        date: '2026-12-24',
        bytes: file.length,
        sha256: crypto.createHash('sha256').update(file).digest('hex'),
      },
    }));
}

/// From the lesson list to the page. Screenshots the button that leads there
/// and its menu when [shots].
async function openPage(app, { shots = false } = {}) {
  await app.tap('Add Lessons');
  await app.tap(/^Language/, { settle: 800 });
  await app.tap(/^Japanese/, { role: 'menuitem', settle: 800 });
  if (shots) await app.shot('button');
  await app.tap('Import from', { settle: 800 });
  if (shots) await app.shot('menu');
  // Exact: the editor's placeholder names it too.
  await app.tap('JMdict', { exact: true, settle: 1000 });
}

const tag = (app, name) => app.page.getByRole('checkbox', { name }).first();

async function pick(app, name) {
  for (let i = 0; i < 12 && !(await tag(app, name).isVisible()); i++) await app.scroll(200);
  await app.tap(name, { role: 'checkbox' });
}

/// Downloads JMdict, picks a tag and makes its lessons, then loads the page
/// again: the dictionary must open from the browser's storage, with the
/// network refusing it. Screenshots every state.
async function jmdict(app) {
  await offerDictionary(app);
  await openPage(app, { shots: true });
  const cut = [];
  const shot = async (name) => {
    await app.shot(name);
    cut.push(...(await app.overflowing()));
  };
  await app.button(/^Download \(/).waitFor();
  await shot('before-download');
  const started = Date.now();
  await app.tap(/^Download \(/, { settle: 0 });
  // Shown once the dictionary is kept and read.
  await app.button('Update').waitFor({ timeout: 60000 });
  console.log(`${app.check}: downloaded and read in ${Date.now() - started} ms`);
  await app.page.waitForTimeout(500);
  await shot('downloaded');
  // The biggest tag there is: with the real dictionary, too many words.
  await pick(app, /^noun ·/);
  await app.text(/words/);
  await shot('noun');
  await app.tap(/^noun ·/, { role: 'checkbox' });
  await pick(app, /^food, cooking/);
  await app.text(/words, .*lesson/);
  await shot('picked');
  await app.tap('Create', { settle: 0 });
  await app.button('Check all').waitFor({ timeout: 60000 });
  await app.page.waitForTimeout(500);
  await shot('lessons');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);

  await app.page.route('**/dictionaries/*', (route) => route.abort());
  await app.open(app.page.url());
  await openPage(app);
  await app.button('Update').waitFor({ timeout: 60000 });
}

export const checks = {
  'phone-jmdict': jmdict,
  'phone-dark-jmdict': jmdict,
  'fold-jmdict': jmdict,
  'fold-side-jmdict': jmdict,
  'desktop-jmdict': jmdict,
  'desktop-dark-jmdict': jmdict,
};

/// Only a browser has IndexedDB and its own unzipping.
export const ci = ['phone-jmdict'];
