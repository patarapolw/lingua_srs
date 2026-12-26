// The demo as a site: it loads and studies, its screens fit each size,
// what a returning visitor keeps, its links and icons.

import fs from 'node:fs';
import path from 'node:path';
import { expect } from '../../support/app.mjs';
import { repo } from '../../support/profiles.mjs';

/// The samples with reading cards on, and what to type for each word. A
/// kanji's card asks for a reading of one kind.
const readingKanji = {
  language: /Japanese/,
  title: 'Reading kanji',
  typed: {
    日本: 'nippon', 今日: 'kyou', 電車: 'densha', 駅: 'eki', 読む: 'yomu', 直す: 'naosu',
    'to read': 'yomu',
  },
  kanji: { "On'yomi": 'jitsu', "Kun'yomi": 'hi' },
};
const readingPinyin = {
  language: /Chinese/,
  title: 'Reading pinyin',
  typed: {
    你好: 'ni3hao3', 爸爸: 'ba4ba', 北京: 'Bei3jing1', 女儿: 'nv3er2', 骨头: 'gu3tou',
    喜欢: 'xi3huan', 'to like': 'xi3huan',
  },
};
const readingHanja = {
  language: /Korean/,
  title: 'Reading Hanja',
  typed: { 韓國: '한국', 學校: '학교', 飮食: '음식', 電話: '전화', 時間: '시간', 正直: '정직' },
};

/// Opens and studies a sample with reading cards on, as a first visitor
/// would: its first session must show a reading card, which takes the
/// reading as the lesson says to type it. Screenshots the lesson list, the
/// lesson's text, and the front and back of each kind of reading card.
const readingSample = ({ language, title, typed, kanji }) => async (app) => {
  const labels = () =>
    app.page.evaluate(() =>
      [...document.querySelectorAll('flt-semantics')]
        .filter((e) => e.getBoundingClientRect().height > 0)
        .map((e) => e.getAttribute('aria-label') ?? e.textContent ?? '')
        .join('\n'),
    );
  const waitFor = async (pattern) => {
    for (let i = 0; i < 40; i++) {
      if (pattern.test(await labels())) return;
      await app.page.waitForTimeout(250);
    }
    expect(false, `not shown: ${pattern}`);
  };
  const cut = [];
  await app.tap('Language:');
  await app.tap(language, { role: 'menuitem', settle: 1500 });
  const lesson = await app.lesson(title);
  await app.shot('lessons');
  cut.push(...(await app.overflowing()));

  await app.tap(title, { settle: 3000 });
  await app.page.frameLocator('iframe').first().getByText('Type the').first().waitFor();
  await app.shot('text');
  await app.tap('Back', { settle: 1500 });

  // The lesson's own Study button: the one nearest its title.
  const { y } = await lesson.boundingBox();
  const studies = await app.page.getByRole('button', { name: 'Study', exact: true }).all();
  const away = await Promise.all(
    studies.map(async (e) => Math.abs(((await e.boundingBox())?.y ?? Infinity) - y)),
  );
  const study = studies[away.indexOf(Math.min(...away))];
  if (app.touch) await study.tap();
  else await study.click();
  await waitFor(/FRONT/);

  const seen = new Set();
  for (let card = 0; card < 10; card++) {
    const front = await labels();
    if (!/FRONT/.test(front)) break;
    const kind = front.match(/➔ (Reading|Pinyin|On'yomi|Kun'yomi)/)?.[1];
    if (kind) {
      const word = Object.keys(typed).find((w) => front.split('\n').includes(w));
      const answer = kanji?.[kind] ?? typed[word];
      expect(answer, `an unexpected reading card:\n${front}`);
      const first = !seen.has(kind);
      seen.add(kind);
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type(answer);
      await app.page.waitForTimeout(400);
      const name = kind.replace(/\W/g, '').toLowerCase();
      if (first) await app.shot(`${name}-front`);
      cut.push(...(await app.overflowing()));
      await app.page.keyboard.press('Enter');
      await waitFor(/Right|Wrong/);
      expect(!/Wrong/.test(await labels()), `${answer} is wrong for:\n${front}`);
      await app.page.waitForTimeout(500);
      if (first) await app.shot(`${name}-back`);
      cut.push(...(await app.overflowing()));
    } else {
      await app.tap(/^Show Answer/, { settle: 700 });
    }
    await app.page.keyboard.press('Digit3');
    await app.page.waitForTimeout(900);
  }
  expect(seen.size > 0, `no reading card in the first session of ${title}`);
  if (await app.button('Back').count()) await app.tap('Back');
  if (await app.button('Leave').count()) await app.tap('Leave');
  // Not `Study (`: the session used up the day's new cards.
  await app.button('Language:').waitFor();
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
};

export const checks = {
  /// #285: the demo loads on a phone, a card can be studied, and Settings
  /// and Add Lessons fit the narrow screen.
  async 'phone-study-and-screens'(app) {
    await app.shot('lessons');
    for (const title of ['Greetings', 'At the café']) {
      await app.button(title).waitFor();
    }
    await app.tap('Study (');
    await app.card(1);
    await app.counterWhole('1 / 10');
    await app.tap('Show Answer');
    await app.shot('card-back');
    await app.tap('Good');
    await app.card(2);
    await app.counterWhole('2 / 10');
    await app.tap('Back');
    await app.tap('Leave');
    await app.button('Study (9)').waitFor();
    await app.screens();
  },

  /// The lesson list, Settings and Add Lessons on the foldable unfolded,
  /// on its side, and in a desktop window: nothing past the edge, and
  /// screenshots to look at (AGENTS.md, Cloud sessions).
  async 'fold-screens'(app) {
    await app.screens();
  },

  async 'fold-side-screens'(app) {
    await app.screens();
  },

  async 'desktop-screens'(app) {
    await app.screens();
  },

  /// #357: a first visit has the Japanese samples, which study in the
  /// browser. A visitor from before them, whose browser kept only that the
  /// first samples were added (`web_demo_seeded`), gets the samples new since
  /// and not the first ones again.
  async 'phone-japanese-samples'(app, { newApp }) {
    await app.tap('Language:');
    await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
    for (const title of ['Meeting people', 'Eating out', 'Kanji', 'Reading kanji']) {
      await app.button(title).waitFor();
    }
    await app.shot('lessons');
    await app.tap('Study (');
    await app.card(1);
    await app.shot('card');

    const earlier = await newApp('phone', {
      // Earlier versions kept preferences in localStorage, which the app
      // moves to IndexedDB on its first start.
      setup: (context) =>
        context.addInitScript(() => {
          if (!sessionStorage.getItem('seeded')) {
            sessionStorage.setItem('seeded', '1');
            localStorage.setItem('flutter.web_demo_seeded', 'true');
          }
        }),
    });
    await earlier.button('Meeting people').waitFor();
    await earlier.button('Eating out').waitFor();
    expect(
      (await earlier.page.getByRole('button', { name: 'Greetings' }).count()) === 0,
      'the first samples were added again',
    );
    await earlier.shot('returning');
  },

  /// A link with `?lang=` opens a first visit on that language, and a later
  /// visit without it stays there. `lang` leaves the address, so a reload
  /// stays on a language picked since. Only a browser has the address.
  async 'phone-lang-link'(_, { newApp, url }) {
    const app = await newApp('phone', { query: '?lang=ja' });
    const japanese = async (visit) => {
      await app.button('Meeting people').waitFor();
      expect(
        (await app.page.getByRole('button', { name: 'Greetings' }).count()) === 0,
        `${visit} shows the Korean samples`,
      );
    };
    await japanese('the link');
    await app.shot('first-visit');
    await app.open(url);
    await japanese('the visit after it');
    await app.open(`${url}?lang=ko`);
    await app.button('Greetings').waitFor();
    await app.tap('Language:');
    await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
    const address = app.page.url();
    expect(!address.includes('lang='), `lang is still in ${address}`);
    // Away first: opening an address with only another # doesn't reload.
    await app.page.goto('about:blank');
    await app.open(address);
    await japanese('a reload after switching');
  },

  /// Each language's sample with reading cards on, studied.
  'phone-sample-reading-kanji': readingSample(readingKanji),
  'phone-sample-reading-pinyin': readingSample(readingPinyin),
  'phone-sample-reading-hanja': readingSample(readingHanja),
  'phone-dark-sample-reading-kanji': readingSample(readingKanji),
  'phone-dark-sample-reading-pinyin': readingSample(readingPinyin),
  'phone-dark-sample-reading-hanja': readingSample(readingHanja),
  'fold-sample-reading-kanji': readingSample(readingKanji),
  'fold-sample-reading-pinyin': readingSample(readingPinyin),
  'fold-sample-reading-hanja': readingSample(readingHanja),
  'desktop-sample-reading-kanji': readingSample(readingKanji),
  'desktop-sample-reading-pinyin': readingSample(readingPinyin),
  'desktop-sample-reading-hanja': readingSample(readingHanja),

  /// #486: the library moved from its preferences to a database of its
  /// own. A visitor from before, whose lessons are in the preference
  /// record that held all of them, keeps them: the first load moves them to
  /// the database and removes the preference, and a review made then is
  /// there after a reload.
  async 'phone-library-moved'(_, { newApp, url }) {
    const lessons = [
      {
        id: 'web-check-moved',
        title: 'Web check moved',
        targetLanguage: 'ko',
        vocabularies: [
          { id: 'web-check-apple', targetWord: '사과', translation: 'apple', pos: 'noun' },
          { id: 'web-check-pear', targetWord: '배', translation: 'pear', pos: 'noun' },
        ],
      },
    ];
    const preference = 'flutter.lingua_srs_lessons';
    // The preferences' IndexedDB database as earlier versions left it
    // (IndexedDbPreferencesStore): a [type, value] record per preference.
    const app = await newApp('phone', {
      setup: async (context) => {
        await context.route(`${url}web-check-seed.html`, (route) =>
          route.fulfill({ contentType: 'text/html', body: '<!doctype html><title>seed</title>' }),
        );
        const page = await context.newPage();
        await page.goto(`${url}web-check-seed.html`);
        await page.evaluate(
          ({ key, value }) =>
            new Promise((resolve, reject) => {
              const open = indexedDB.open('lingua_srs', 1);
              open.onupgradeneeded = () => open.result.createObjectStore('preferences');
              open.onerror = () => reject(open.error);
              open.onsuccess = () => {
                const transaction = open.result.transaction('preferences', 'readwrite');
                transaction.objectStore('preferences').put(['String', value], key);
                transaction.oncomplete = () => {
                  open.result.close();
                  resolve();
                };
                transaction.onerror = () => reject(transaction.error);
              };
            }),
          { key: preference, value: JSON.stringify(lessons) },
        );
        await page.close();
      },
    });
    await app.button('Web check moved').waitFor();
    expect(
      (await app.page.getByRole('button', { name: 'Greetings' }).count()) === 0,
      'the samples were added beside the lessons from before',
    );
    await app.shot('moved');

    const leftInPreferences = () =>
      app.page.evaluate(
        (key) =>
          new Promise((resolve, reject) => {
            const open = indexedDB.open('lingua_srs');
            open.onerror = () => reject(open.error);
            open.onsuccess = () => {
              const get = open.result
                .transaction('preferences', 'readonly')
                .objectStore('preferences')
                .get(key);
              get.onsuccess = () => {
                open.result.close();
                resolve(get.result !== undefined);
              };
              get.onerror = () => reject(get.error);
            };
          }),
        preference,
      );
    expect(!(await leftInPreferences()), 'the lessons were left in their preference');

    const study = app.page.getByRole('button', { name: /^Study \(\d+\)/ }).first();
    const studyName = async () => {
      await study.waitFor();
      return (await study.getAttribute('aria-label')) ?? (await study.textContent());
    };
    const unrated = await studyName();
    await app.tap('Study (');
    await app.text(/(^|\D)1 ?\/ ?\d+(\D|$)/);
    await app.tap('Show Answer');
    await app.tap('Good');
    await app.text(/(^|\D)2 ?\/ ?\d+(\D|$)/);
    await app.tap('Back');
    if (await app.button('Leave').count()) await app.tap('Leave');
    const rated = await studyName();
    expect(rated !== unrated, `rating a card left "${rated}"`);

    await app.open(url);
    await app.button('Web check moved').waitFor();
    const reloaded = await studyName();
    expect(reloaded === rated, `after a reload, "${reloaded}" in place of "${rated}"`);
    await app.shot('reloaded');
  },

  /// #447: on a phone, the lesson list and Settings link to the app for
  /// Android and Windows on GitHub Releases, and Settings to the repo, each in a new tab, and the lesson list's card stays
  /// closed once closed.
  async 'phone-app-link'(app) {
    const releases = 'https://github.com/patarapolw/lingua_srs/releases/latest';
    const context = app.page.context();
    // Answers for GitHub, so the check needs no network.
    await context.route('https://github.com/**', (route) =>
      route.fulfill({ contentType: 'text/html', body: 'Releases' }),
    );
    const opens = async (name, target = releases) => {
      const [tab] = await Promise.all([
        context.waitForEvent('page'),
        app.tap(name),
      ]);
      await tab.waitForURL(target);
      await tab.close();
      // The demo stays open in its own tab.
      expect(!app.page.isClosed(), `${name} replaced the demo`);
    };

    await app.shot('lessons');
    await opens('Get the app for Android or Windows');
    await app.button('Study (').waitFor();
    const cut = await app.overflowing();

    await app.tap('Settings');
    // Scrolls until the buttons are in the window: Flutter keeps semantics
    // nodes a little past the screen's edge, which count as visible.
    const inWindow = async () => {
      const box = await app.button('View on GitHub').boundingBox();
      return box && box.y >= 0 && box.y + box.height <= app.page.viewportSize().height;
    };
    for (let i = 0; i < 60 && !(await inWindow()); i++) await app.scroll(400);
    expect(await inWindow(), 'Settings never scrolled to its links');
    await app.shot('settings');
    cut.push(...(await app.overflowing()));
    await opens('Get the app for Android or Windows');
    await opens('View on GitHub', 'https://github.com/patarapolw/lingua_srs');
    await app.tap('Back');

    await app.tap('Close');
    expect(
      (await app.button('Get the app for Android or Windows').count()) === 0,
      'the card is still there after Close',
    );
    await app.open(app.page.url());
    expect(
      (await app.button('Get the app for Android or Windows').count()) === 0,
      'the card came back after a reload',
    );
    await app.shot('closed');
    expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
  },

  /// What web/index.html preloads is there, and is what Flutter then asks
  /// for: a file a Flutter update renamed would be a 404, and a preload the
  /// browser can't match to Flutter's request is downloaded a second time.
  async 'phone-startup-requests'(_, { newApp, url }) {
    const requests = [];
    const statuses = {};
    const app = await newApp('phone', {
      setup: (context) => {
        context.on('request', (request) => requests.push(request.url()));
        context.on('response', (response) => (statuses[response.url()] = response.status()));
      },
    });
    const preloads = await app.page.evaluate(() =>
      [...document.querySelectorAll('link[rel=preload]')].map((link) => link.href),
    );
    expect(preloads.length > 0, 'index.html preloads nothing');
    for (const file of preloads) {
      const name = file.replace(url, '');
      expect(statuses[file] === 200, `${name} is preloaded but answers ${statuses[file]}`);
      const times = requests.filter((request) => request === file).length;
      expect(times === 1, `${name} was downloaded ${times} times`);
    }
  },

  async 'desktop-icons'(app) {
    const page = app.page;
    const favicon = await page.evaluate(() => document.querySelector('link[rel~=icon]')?.href);
    expect(favicon, 'no favicon link');
    const served = await (await page.request.get(favicon)).body();
    expect(
      served.equals(fs.readFileSync(path.join(repo, 'web/favicon.png'))),
      'the favicon is not web/favicon.png',
    );
    const manifestUrl = await page.evaluate(
      () => document.querySelector('link[rel=manifest]')?.href,
    );
    const manifest = await (await page.request.get(manifestUrl)).json();
    const maskable = manifest.icons.filter((i) => (i.purpose ?? '').includes('maskable'));
    expect(maskable.length > 0, 'no maskable icon: Android would crop the icon');
    for (const icon of maskable) {
      const url = new URL(icon.src, manifestUrl).href;
      // The part of the design (anything unlike the corner's colour) that
      // lies outside the safe zone: a circle of 40% of the size, centred.
      const outside = await page.evaluate(async (src) => {
        const image = new Image();
        image.src = src;
        await image.decode();
        const canvas = new OffscreenCanvas(image.width, image.height);
        const context = canvas.getContext('2d');
        context.drawImage(image, 0, 0);
        const { data, width, height } = context.getImageData(0, 0, image.width, image.height);
        const at = (x, y) => data.slice((y * width + x) * 4, (y * width + x) * 4 + 4);
        const corner = at(0, 0);
        let count = 0;
        for (let y = 0; y < height; y++) {
          for (let x = 0; x < width; x++) {
            const dx = x + 0.5 - width / 2;
            const dy = y + 0.5 - height / 2;
            if (Math.hypot(dx, dy) <= width * 0.4) continue;
            const p = at(x, y);
            if (p.some((v, i) => Math.abs(v - corner[i]) > 24)) count++;
          }
        }
        return count / (width * height);
      }, url);
      expect(
        outside < 0.001,
        `${icon.src}: ${(outside * 100).toFixed(2)}% of it is outside the safe zone`,
      );
    }
    await page.goto(new URL(maskable.at(-1).src, manifestUrl).href);
    await app.shot('maskable-icon');
  },
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'phone-study-and-screens',
  'phone-japanese-samples',
  'phone-lang-link',
  'phone-library-moved',
  'phone-app-link',
  'phone-startup-requests',
  'desktop-icons',
];
