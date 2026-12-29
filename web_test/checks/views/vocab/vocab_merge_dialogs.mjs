// Find duplicates and merging (lib/views/vocab/vocab_merge_dialogs.dart).

import { expect, fill } from '../../../support/app.mjs';

/// Find duplicates' collection size, and the longest freeze it may cause.
const duplicateWords = Number(process.env.WEB_CHECK_WORDS ?? 3000);

const freezeLimit = Number(process.env.WEB_CHECK_FREEZE_MS ?? 1000);

/// A real backup to time Find duplicates on instead of generated words. It
/// is restored into a throwaway browser profile only. Its screenshots show
/// its words: they stay in build/web_checks/, which git ignores.
const realBackup = process.env.WEB_CHECK_BACKUP;

/// A Korean lesson of [count] made-up words, with [duplicates] of them
/// again in a second lesson under another meaning: likely pairs for
/// Find duplicates, in a collection large enough to time.
function duplicateLessons(count, duplicates) {
  // Any Hangul syllable, so that few words share a first syllable, as in a
  // real collection: Find duplicates compares the words that do, and a
  // handful of syllables would make it compare thousands.
  const syllables = Array.from({ length: 11172 }, (_, i) => String.fromCharCode(0xac00 + i));
  let seed = 7;
  const next = () => (seed = (seed * 48271) % 2147483647);
  const words = new Set();
  while (words.size < count) {
    let word = '';
    const length = 2 + (next() % 3);
    for (let i = 0; i < length; i++) word += syllables[next() % syllables.length];
    words.add(word);
  }
  const list = [...words];
  const entry = (word, meaning) =>
    `    - ko: ${word}\n      en: ${meaning}\n` +
    `      examples:\n        - ko: "**${word}** 있어요."\n` +
    `          en: "There is **${meaning}**."\n`;
  const lesson = (title, entries) =>
    `---\ntarget: ko\nvocabulary:\n  nouns:\n${entries.join('')}---\n\n# ${title}\n`;
  return [
    {
      name: 'web-check-big.md',
      text: lesson(
        'Web check big',
        list.map((word, i) => entry(word, `thing ${i}`)),
      ),
    },
    {
      name: 'web-check-again.md',
      text: lesson(
        'Web check again',
        list.slice(0, duplicates).map((word, i) => entry(word, `item ${i}`)),
      ),
    },
  ];
}

/// *Suggest with AI* over a library that takes three requests (#659): the
/// second fails, then the key is rejected, then all is checked. Screenshots
/// the list after each, with what was found so far. DeepSeek's answers are
/// made here, so nothing is sent.
async function partialSuggestions(app) {
  let calls = 0;
  await app.page.route('https://api.deepseek.com/**', (route) => {
    const headers = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    calls++;
    if (calls === 2) return route.fulfill({ status: 503, headers, body: 'Service unavailable' });
    if (calls === 4) return route.fulfill({ status: 401, headers, body: 'Bad key' });
    const merges = [1, 3].map((keep) => ({
      keep,
      merge: [keep + 1],
      reason: 'Both mean the same thing.',
    }));
    return route.fulfill({
      status: 200,
      contentType: 'application/json; charset=utf-8',
      headers,
      body: JSON.stringify({
        choices: [{ message: { content: JSON.stringify({ merges }) }, finish_reason: 'stop' }],
      }),
    });
  });
  for (const lesson of duplicateLessons(160, 160)) await app.importLessons([lesson]);
  await app.tap('Settings');
  const key = app.page.getByRole('textbox', { name: 'DeepSeek API key' }).first();
  const { height } = app.page.viewportSize();
  for (let i = 0; i < 20; i++) {
    const box = await key.boundingBox({ timeout: 500 }).catch(() => null);
    if (box && box.y > 100 && box.y + box.height < height - 150) break;
    await app.scroll(200);
  }
  await fill(app, 'DeepSeek API key', 'fake-key');
  await app.tap('Save', { exact: true, settle: 1500 });
  await app.button('Study (').waitFor({ timeout: 20000 });

  const cut = [];
  await app.tap('More options');
  await app.tap('Find duplicates', { role: 'menuitem', settle: 1500 });
  await app.tap('More merge options');
  await app.tap('Suggest with AI', { role: 'menuitem', settle: 2000 });
  await app.button('Retry').waitFor({ timeout: 10000 });
  await app.shot('partial');
  cut.push(...(await app.overflowing()));
  await app.tap('Retry', { settle: 2000 });
  await app.button('Enter new API key').waitFor({ timeout: 10000 });
  await app.shot('key-rejected');
  cut.push(...(await app.overflowing()));
  await app.tap('Enter new API key', { settle: 1000 });
  await fill(app, 'DeepSeek API key', 'second-key');
  await app.button('Save', { exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  await app.tap('Retry', { settle: 2000 });
  expect(!(await app.button('Retry').count()), 'some words are still unchecked');
  expect(calls === 5, `${calls} requests, not 5`);
  await app.shot('all-checked');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

export const checks = {
  'phone-merge-partial': partialSuggestions,
  'phone-dark-merge-partial': partialSuggestions,
  'fold-merge-partial': partialSuggestions,
  'fold-dark-merge-partial': partialSuggestions,
  'fold-side-merge-partial': partialSuggestions,
  'fold-side-dark-merge-partial': partialSuggestions,
  'desktop-merge-partial': partialSuggestions,
  'desktop-dark-merge-partial': partialSuggestions,

  /// #512: Find duplicates badges a Korean word's other form as a similar
  /// word, not "similar Korean". Korean, as only a Korean stem has forms
  /// the picker counts as the same word's.
  async 'phone-merge-badges'(app) {
    await app.importLessons([
      {
        name: 'web-check-badges.md',
        text:
          '---\ntarget: ko\nmeaning: en\nvocabulary:\n  adjectives:\n' +
          '    - target: 아름답다\n      meaning: quorbly\n' +
          '    - target: 아름답고\n      meaning: frindly\n' +
          '---\n\n# Web check badges\n',
      },
    ]);
    await app.lesson('Web check badges');
    await app.tap('More options');
    await app.tap('Find duplicates', { role: 'menuitem', settle: 1500 });
    // The pair's row is a checkbox named by its text.
    const pair = app.page.getByRole('checkbox', { name: /아름답고/ });
    await pair.waitFor();
    const name = await pair.evaluate(
      (e) => e.getAttribute('aria-label') ?? e.textContent,
    );
    expect(/similar word/.test(name), `the pair reads "${name}"`);
    expect(!/Korean/.test(name), `the pair reads "${name}"`);
    await app.shot('badges');
  },

  /// #517: Find duplicates on a phone pairs a Japanese verb with its
  /// conjugated form and a Chinese word with its reduplication, as similar
  /// words; words that only sound alike (橋, 箸) or are only written alike
  /// (行 xíng, 行 háng) are not offered.
  async 'phone-find-duplicates-ja-zh'(app) {
    await app.importLessons([
      {
        name: 'web-check-ja.md',
        text:
          '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n' +
          '    - target: 食べる\n      reading: たべる\n      meaning: to quorble\n' +
          '    - target: 食べました\n      reading: たべました\n      meaning: frindled\n' +
          '  nouns:\n' +
          '    - target: 橋\n      reading: はし\n      meaning: a blorp\n' +
          '    - target: 箸\n      reading: はし\n      meaning: a snerk\n' +
          '---\n\n# Web check ja\n',
      },
      {
        name: 'web-check-zh.md',
        text:
          '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  verbs:\n' +
          '    - target: 看\n      pinyin: kan4\n      meaning: to quorble\n' +
          '    - target: 看看\n      pinyin: kan4kan5\n      meaning: to frindle\n' +
          '    - target: 行\n      pinyin: xing2\n      meaning: to blorp\n' +
          '    - target: 行\n      pinyin: hang2\n      meaning: a snerk\n' +
          '---\n\n# Web check zh\n',
      },
    ]);
    const pairNames = async () => {
      await app.page.getByRole('checkbox').first().waitFor();
      return app.page
        .getByRole('checkbox')
        .evaluateAll((all) =>
          all.map((e) => e.getAttribute('aria-label') ?? e.textContent),
        );
    };
    for (const [language, lesson, pair, notPairs, shot] of [
      [/Japanese/, 'Web check ja', /食べました.*similar word/s, [/橋[^\n]*\n[^\n]*箸|箸[^\n]*\n[^\n]*橋/], 'ja'],
      [/Chinese|Mandarin/, 'Web check zh', /看看.*similar word/s, [/blorp[\s\S]*snerk|snerk[\s\S]*blorp/], 'zh'],
    ]) {
      await app.tap('Language:');
      await app.tap(language, { role: 'menuitem', settle: 1500 });
      await app.button(lesson).waitFor();
      await app.tap('More options');
      await app.tap('Find duplicates', { role: 'menuitem', settle: 1500 });
      const names = await pairNames();
      expect(
        names.some((name) => pair.test(name)),
        `${shot}: no similar-word pair in ${JSON.stringify(names)}`,
      );
      for (const notPair of notPairs) {
        expect(
          !names.some((name) => notPair.test(name)),
          `${shot}: an unrelated pair in ${JSON.stringify(names)}`,
        );
      }
      await app.shot(shot);
      await app.page.keyboard.press('Escape');
      await app.page.waitForTimeout(800);
    }
  },

  /// #310: Find duplicates on a large collection lists likely pairs without
  /// a long freeze (it runs on the main thread on the web); a merge, then
  /// Undo last merge, takes it back.
  async 'desktop-find-duplicates'(app) {
    if (realBackup) {
      // A real collection: restore it, and time each of its languages.
      await app.restore(realBackup);
      const menu = await app
        .button('Language:')
        .evaluate((e) => e.getAttribute('aria-label') ?? e.textContent);
      await app.tap('Language:');
      const languages = await app.page
        .getByRole('menuitem')
        .evaluateAll((all) =>
          all.map((e) => (e.getAttribute('aria-label') ?? e.textContent).trim()),
        );
      await app.page.keyboard.press('Escape');
      console.log(`    ${menu.split('\n')[0]}; languages: ${languages.join(', ')}`);
      let worst = 0;
      for (const language of languages) {
        await app.tap('Language:');
        await app.tap(language, { role: 'menuitem', settle: 2000 });
        const { shown, longest } = await app.timeFindDuplicates();
        worst = Math.max(worst, longest);
        console.log(`    ${language}: pairs shown after ${shown} ms; longest freeze ${longest} ms`);
        await app.page.keyboard.press('Escape');
        await app.page.waitForTimeout(800);
      }
      expect(worst < freezeLimit, `the page froze for ${worst} ms (limit ${freezeLimit} ms)`);
      return;
    }
    const lessons = duplicateLessons(duplicateWords, 20);
    await app.importLessons(lessons.slice(0, 1));
    await app.shot('imported-big');
    // The same words with other meanings: not listed by the import (#501).
    await app.importLessons(lessons.slice(1));
    await app.lesson('Web check again');

    const { shown, longest } = await app.timeFindDuplicates();
    await app.shot('pairs');
    console.log(`    pairs shown after ${shown} ms; longest freeze ${Math.round(longest)} ms`);
    expect(
      longest < freezeLimit,
      `the page froze for ${Math.round(longest)} ms (limit ${freezeLimit} ms)`,
    );

    await app.page.getByRole('checkbox').first().click();
    await app.tap(/^Merge selected/, { settle: 1000 });
    await app.shot('confirm');
    await app.tap('I understand', { role: 'checkbox' });
    await app.tap(/^Merge( \d+)?$/, { settle: 1500 });
    await app.tap('More options');
    await app.tap('Find duplicates', { role: 'menuitem', settle: 1500 });
    await app.tap('More merge options');
    await app.tap('Undo last merge', { role: 'menuitem', settle: 1500 });
    await app.text('Merge undone');
    await app.shot('undone');
  },
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'desktop-find-duplicates',
];
