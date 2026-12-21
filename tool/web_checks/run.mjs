// The web demo's checks (#277), run in a real browser on the built demo.
//
//   flutter build web --release --no-web-resources-cdn --base-href /
//   cd tool/web_checks && npm ci && node run.mjs [check ...]
//
// Each check gets a fresh browser profile, so it starts as a first visit,
// with the sample lessons. Three checks run at once (WEB_CHECK_JOBS), after
// the ones that time the page, which run alone. "Phone" checks run at a phone's size, with touch
// and an Android Chrome user agent, so Flutter lays out and behaves as on
// Android: it draws its own text with CanvasKit and the same fonts, so the
// layout matches a phone's; "fold" and "fold-side" checks do the same on a
// foldable unfolded, upright and on its side. Screenshots go to
// build/web_checks/. It uses the installed Chrome (CHROME_CHANNEL to pick
// another, such as msedge, or CHROME_PATH for a browser binary, such as a
// cloud session's /opt/pw-browsers Chromium).
// See docs/web-demo.md.

import { chromium } from 'playwright-core';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const root = path.join(repo, 'build/web');
const out = path.join(repo, 'build/web_checks');

/// A touch screen with Android Chrome's user agent, [width] × [height].
const android = (width, height, deviceScaleFactor) => ({
  viewport: { width, height },
  deviceScaleFactor,
  isMobile: true,
  hasTouch: true,
  userAgent:
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 ' +
    '(KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36',
});

/// The browser each kind of check runs in, by the start of its name: a
/// phone, the person's foldable unfolded (under the rail's 800 dp, so with
/// the bottom bar) and on its side (with the rail), and a desktop window.
const profiles = {
  phone: android(360, 740, 3),
  'fold-side': android(832, 750, 2),
  fold: android(750, 832, 2),
  desktop: { viewport: { width: 1440, height: 900 } },
};

/// The kind of the check [name]: the profile its name starts with.
const kindOf = (name) =>
  Object.keys(profiles).find((kind) => name.startsWith(`${kind}-`)) ?? 'desktop';

/// Find duplicates' collection size, and the longest freeze it may cause.
const duplicateWords = Number(process.env.WEB_CHECK_WORDS ?? 3000);
const freezeLimit = Number(process.env.WEB_CHECK_FREEZE_MS ?? 1000);

/// A real backup to time Find duplicates on instead of generated words. It
/// is restored into a throwaway browser profile only. Its screenshots show
/// its words: they stay in build/web_checks/, which git ignores.
const realBackup = process.env.WEB_CHECK_BACKUP;

// ---------------------------------------------------------------- server

const types = {
  '.html': 'text/html',
  '.js': 'text/javascript',
  '.wasm': 'application/wasm',
  '.json': 'application/json',
  '.png': 'image/png',
};

function serve() {
  const server = http.createServer((req, res) => {
    const name = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    let file = path.join(root, name.endsWith('/') ? `${name}index.html` : name);
    if (!file.startsWith(root) || !fs.existsSync(file)) {
      res.writeHead(404).end();
      return;
    }
    res.writeHead(200, {
      'content-type': types[path.extname(file)] ?? 'application/octet-stream',
    });
    fs.createReadStream(file).pipe(res);
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve(server)));
}

// ---------------------------------------------------------------- helpers

class App {
  constructor(page, kind) {
    this.page = page;
    this.kind = kind;
    this.touch = profiles[kind].hasTouch === true;
    this.shots = 0;
  }

  /// Opens the demo and turns on Flutter's semantics, which put a DOM
  /// element with a role and a name over each widget.
  async open(url) {
    const { page } = this;
    await page.goto(url);
    const placeholder = page.locator('flt-semantics-placeholder');
    await placeholder.waitFor({ state: 'attached', timeout: 60000 });
    if (this.touch) {
      // On mobile, Flutter turns semantics on only for a real tap on it.
      await placeholder.evaluate((e) =>
        Object.assign(e.style, {
          left: '0px',
          top: '0px',
          width: '40px',
          height: '40px',
        }),
      );
      await page.touchscreen.tap(20, 20);
    } else {
      await placeholder.evaluate((e) => e.click());
    }
    await page.locator('flt-semantics').first().waitFor({ timeout: 20000 });
    await this.button('Study (').waitFor({ timeout: 20000 });
  }

  button(name, options = {}) {
    return this.page
      .getByRole(options.role ?? 'button', { name, exact: options.exact })
      .first();
  }

  async tap(name, options) {
    const target = this.button(name, options);
    await target.waitFor({ timeout: 10000 });
    if (this.touch) await target.tap();
    else await target.click();
    await this.page.waitForTimeout(options?.settle ?? 700);
  }

  async text(text, timeout = 10000) {
    await this.page.getByText(text).first().waitFor({ timeout });
  }

  /// Waits for the review's counter to show card [n] of 10: "1 / 10" on a
  /// phone, "Greetings (1/10)" on a desktop.
  async card(n, timeout = 10000) {
    await this.text(new RegExp(String.raw`(^|\D)${n} ?/ ?10(\D|$)`), timeout);
  }

  /// The box of [locator] once it has stopped moving: the same in two reads
  /// 150 ms apart. A screen that opens zooms in on Android, so the review
  /// screen's title is drawn smaller until its transition ends, and with
  /// three checks at a time on CI that can outlast a tap's settle time.
  /// Flutter's semantics follow the transition, so their box shows it.
  async settled(locator, timeout = 5000) {
    const same = (a, b) =>
      a && b && ['x', 'y', 'width', 'height'].every((k) => Math.abs(a[k] - b[k]) < 0.5);
    const end = Date.now() + timeout;
    let box = await locator.boundingBox();
    while (Date.now() < end) {
      await this.page.waitForTimeout(150);
      const next = await locator.boundingBox();
      if (same(box, next)) return next;
      box = next;
    }
    return box;
  }

  /// #448: the phone's review counter, such as "1 / 10", is drawn whole,
  /// beside the ✓/✗ chips, at [least] of its size or more. The edge check misses a cut counter, which
  /// stays on screen, faded or covered. The counter and chips share one
  /// semantics label, so this reads the screenshot: in the title, the dark
  /// text before the green ✓ chip must be as wide as Roboto draws the
  /// counter at the app bar title's 22 px (a digit is 0.5625 em, a space
  /// 0.248 em and a slash 0.412 em wide), less its side bearings.
  async counterWhole(counter, least = 1) {
    const pattern = counter.replace(/[/]/g, '\\/');
    const title = this.page.getByText(new RegExp(String.raw`(^|\D)${pattern}(\D|$)`)).first();
    const box = await this.settled(title);
    expect(box, `no "${counter}" on screen`);
    const png = await this.page.screenshot({ clip: box });
    const { textWidth, chipFound } = await this.page.evaluate(async (data) => {
      const bytes = Uint8Array.from(atob(data), (c) => c.charCodeAt(0));
      const image = await createImageBitmap(new Blob([bytes], { type: 'image/png' }));
      const canvas = new OffscreenCanvas(image.width, image.height);
      const context = canvas.getContext('2d');
      context.drawImage(image, 0, 0);
      const { data: px, width, height } = context.getImageData(0, 0, image.width, image.height);
      const at = (x, y) => px.subarray((y * width + x) * 4, (y * width + x) * 4 + 3);
      const column = (x, test) => {
        for (let y = 0; y < height; y++) if (test(...at(x, y))) return true;
        return false;
      };
      const dark = (r, g, b) => r < 110 && g < 110 && b < 110;
      const chip = (r, g, b) => g > r + 8 && g > b + 8 && r > 150;
      let chipX = width;
      for (let x = 0; x < width; x++) if (column(x, chip)) { chipX = x; break; }
      let first = -1, last = -1;
      for (let x = 0; x < chipX; x++) {
        if (column(x, dark)) { if (first < 0) first = x; last = x; }
      }
      return {
        textWidth: (last - first + 1) / devicePixelRatio,
        chipFound: chipX < width,
      };
    }, png.toString('base64'));
    expect(chipFound, `no ✓ chip beside "${counter}"`);
    const em = { ' ': 0.248, '/': 0.412 };
    const needed = [...counter].reduce((sum, c) => sum + (em[c] ?? 0.5625) * 22, 0);
    // Ink is a little narrower than the text's advance: its side bearings.
    expect(
      textWidth >= needed * least * 0.88,
      `"${counter}" is cut off or shrunk: drawn ${Math.round(textWidth)} px wide, ` +
        `needs about ${Math.round(needed * least)}`,
    );
    return textWidth;
  }

  /// Fails if the screen changes over the next [ms] milliseconds while
  /// nothing happens: a font arriving and redrawing tofu, say. Saves the
  /// screen as it first was, and as it became if it changed.
  async steady(name, ms = 3000) {
    const first = await this.shot(name);
    await this.page.waitForTimeout(ms);
    const later = await this.page.screenshot();
    if (!later.equals(fs.readFileSync(first))) {
      const file = first.replace(/\.png$/, '-later.png');
      fs.writeFileSync(file, later);
      throw new Error(`"${name}" changed after it was shown: compare ${first} and ${file}`);
    }
  }

  async shot(name) {
    const file = path.join(out, `${this.check}-${++this.shots}-${name}.png`);
    await this.page.screenshot({ path: file });
    return file;
  }

  /// Every on-screen semantics node that reaches past the window's left or
  /// right edge: text or controls cut off, or a row too wide for a phone.
  async overflowing() {
    return this.page.evaluate(() => {
      const width = window.innerWidth;
      return [...document.querySelectorAll('flt-semantics')]
        .map((e) => ({ e, r: e.getBoundingClientRect() }))
        .filter(({ r }) => r.width > 0 && (r.left < -1 || r.right > width + 1))
        .map(
          ({ e, r }) =>
            `"${(e.getAttribute('aria-label') ?? e.textContent).trim().slice(0, 50)}" ` +
            `${Math.round(r.left)}..${Math.round(r.right)} of ${width}`,
        );
    });
  }

  /// Scrolls the page under the pointer by [dy] pixels. Flutter divides a
  /// wheel's distance by the square of the device pixel ratio, so the wheel
  /// moves by that much more: a phone at 3× would otherwise scroll a ninth.
  async scroll(dy) {
    const { width, height } = this.page.viewportSize();
    const ratio = profiles[this.kind].deviceScaleFactor ?? 1;
    await this.page.mouse.move(width / 2, height / 2);
    await this.page.mouse.wheel(0, dy * ratio * ratio);
    await this.page.waitForTimeout(500);
  }

  /// Screenshots the lesson list, the whole of Settings a screen at a time,
  /// and Add Lessons, and fails if anything reaches past the window's edge.
  /// A starting point for a UI change: see how it looks at each size.
  async screens() {
    await this.shot('lessons');
    const cut = await this.overflowing();
    await this.tap('Settings');
    const { height } = this.page.viewportSize();
    let last;
    for (let i = 0; i < 20; i++) {
      const file = await this.shot('settings');
      cut.push(...(await this.overflowing()));
      const image = fs.readFileSync(file);
      if (last && image.equals(last)) {
        fs.rmSync(file); // the end: scrolling no longer moves it
        break;
      }
      last = image;
      await this.scroll(height * 0.8);
    }
    await this.tap('Back');
    await this.tap('Add Lessons');
    await this.shot('add-lessons');
    cut.push(...(await this.overflowing()));
    await this.tap('Back');
    expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
  }

  /// Restores the backup [file] from Settings, and returns to the lessons.
  async restore(file) {
    await this.tap('Settings');
    for (let i = 0; i < 3; i++) await this.scroll(500);
    const [chooser] = await Promise.all([
      this.page.waitForEvent('filechooser'),
      this.tap('Restore'),
    ]);
    await chooser.setFiles(file);
    await this.tap('Restore', { settle: 3000 });
    await this.button('Study (')
      .waitFor({ timeout: 120000 })
      .catch(async () => {
        if (await this.button('Back').count()) await this.tap('Back');
      });
  }

  /// Opens Find duplicates and times it: how long until pairs show, and the
  /// longest the page froze meanwhile.
  async timeFindDuplicates() {
    await this.page.evaluate(() => {
      window.__longTasks = [];
      new PerformanceObserver((list) => {
        for (const e of list.getEntries()) window.__longTasks.push(e.duration);
      }).observe({ type: 'longtask' });
    });
    await this.tap('More options');
    const started = Date.now();
    await this.tap('Find duplicates', { role: 'menuitem', settle: 0 });
    await this.page
      .getByRole('checkbox')
      .or(this.page.getByText(/no likely duplicates/i))
      .first()
      .waitFor({ timeout: 120000 });
    const shown = Date.now() - started;
    const longest = Math.max(0, ...(await this.page.evaluate(() => window.__longTasks)));
    return { shown, longest: Math.round(longest) };
  }

  /// Imports [files] (name and contents) through Add Lessons' file button,
  /// and saves them. A phone has an icon button and Save; a wide window
  /// has Files and Import. Words to import that are words already saved
  /// (the same word, reading and meaning) are listed before anything is
  /// saved (#501): [duplicates], when given, is how many words to import
  /// the list should have. They are merged as imported, as ticked, or kept
  /// apart with [merge] false.
  async importLessons(files, { duplicates, merge = true } = {}) {
    const phone = this.kind === 'phone';
    await this.tap('Add Lessons');
    const [chooser] = await Promise.all([
      this.page.waitForEvent('filechooser'),
      this.tap(phone ? 'Import Markdown, YAML' : 'Files'),
    ]);
    await chooser.setFiles(
      files.map(({ name, text }) => ({
        name,
        mimeType: 'text/markdown',
        buffer: Buffer.from(text),
      })),
    );
    await this.page.waitForTimeout(1500);
    await this.tap('Check all');
    await this.tap(phone ? 'Save' : /^Import (?!Markdown, YAML)/, { settle: 2500 });
    const asked = this.page.getByText('Duplicate words');
    await asked
      .or(this.button('Add Lessons'))
      .first()
      .waitFor({ timeout: 120000 });
    if (duplicates === undefined) {
      expect(!(await asked.count()), 'the import asked about duplicates');
      return;
    }
    expect(await asked.count(), 'the import did not ask about duplicates');
    await this.text(
      duplicates === 1
        ? 'A word to import has the same word, reading and meaning'
        : `${duplicates} words to import have the same word, reading and meaning`,
    );
    await this.shot('import-duplicates');
    const cut = await this.overflowing();
    expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
    if (merge) {
      await this.tap(/^Import and merge/, { settle: 2500 });
    } else {
      for (const box of await this.page.getByRole('checkbox').all()) await box.click();
      await this.tap('Import', { exact: true, settle: 2500 });
    }
    await this.button('Add Lessons').waitFor({ timeout: 120000 });
  }
}

function expect(condition, message) {
  if (!condition) throw new Error(message);
}

// ---------------------------------------------------------------- data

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

// ---------------------------------------------------------------- checks

/// *Regroup words…* in a folder's ⋮ menu: two chunks of a Chinese category,
/// as Pleco import makes them, are regrouped by the characters known from
/// words studied in another lesson, then the snack bar's Undo puts them
/// back. Screenshots the menu, the dialog, the lessons it made and the
/// undo, and fails if anything reaches past the window's edge.
async function regroup(app) {
  const known = ['学生', '老师', '中国', '朋友'];
  const knownChars = [...known.join('')];
  const newChars = [...'猫狗鱼鸟马牛羊猪'];
  const pairs = (chars) =>
    chars.flatMap((a) => chars.filter((b) => b !== a).map((b) => a + b));
  const ready = pairs(knownChars).filter((w) => !known.includes(w)).slice(0, 25);
  const fresh = pairs(newChars).slice(0, 25);
  const words = ready.flatMap((w, i) => [w, fresh[i]]);
  const lesson = (title, list, from) =>
    `---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  nouns:\n` +
    list.map((w, i) => `    - target: ${w}\n      meaning: blorp ${from + i}\n`).join('') +
    `---\n\n# ${title}\n`;
  await app.importLessons([
    { name: 'web-check-known.md', text: lesson('Web check known', known, 0) },
  ]);
  await app.button('Web check known').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.text(/(^|\D)1 ?\/ ?4(\D|$)/);
  for (let i = 0; i < 4; i++) {
    await app.page.keyboard.press('Enter');
    await app.page.waitForTimeout(200);
    await app.page.keyboard.press('Digit3');
    await app.page.waitForTimeout(300);
  }
  await app.page.waitForTimeout(800);
  if (await app.button('Back').count()) await app.tap('Back');
  if (await app.button('Leave').count()) await app.tap('Leave');
  await app.button('Add Lessons').waitFor();
  await app.importLessons([
    {
      name: 'web-check-chunk-1.md',
      text: lesson('Level 7-9::Level 7-9 (1–25)', words.slice(0, 25), 10),
    },
    {
      name: 'web-check-chunk-2.md',
      text: lesson('Level 7-9::Level 7-9 (26–50)', words.slice(25), 35),
    },
  ]);
  const menu = app.button('Manage Level 7-9');
  for (let i = 0; i < 10 && !(await menu.isVisible()); i++) await app.scroll(300);
  await app.shot('folder');
  await app.tap('Manage Level 7-9');
  await app.shot('menu');
  const cut = await app.overflowing();
  await app.tap(/^Regroup words/, { role: 'menuitem' });
  await app.text('Regroup words in "Level 7-9"?');
  await app.text('Ready: 25 words in 1 lesson');
  await app.text('New characters: 25 words in 1 lesson');
  await app.shot('dialog');
  cut.push(...(await app.overflowing()));
  await app.tap('Regroup into 2 lessons', { settle: 2500 });
  // With its Undo button, the snack bar is a group labelled with its text.
  await app
    .button('Regrouped "Level 7-9" into 2 lessons.', { role: 'group' })
    .waitFor();
  await app.button('Ready').waitFor();
  await app.button('New characters').waitFor();
  await app.shot('regrouped');
  cut.push(...(await app.overflowing()));
  // Undo, once: the parts come back.
  await app.tap('Undo', { exact: true, settle: 1500 });
  await app.text('Regroup of "Level 7-9" undone.');
  await app.button('Level 7-9 (1–25)').waitFor();
  await app.button('Level 7-9 (26–50)').waitFor();
  await app.shot('undone');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}


/// #478: a word copied as a new word is a split that can be undone. Saving
/// it offers to update the word copied from; the snack bar's Undo shows
/// over the word editor, not under its barrier; the
/// ⋮ menu's *Undo split…* asks first, then removes the copy. Fails if
/// anything reaches past the window's edge.
async function splitUndo(app) {
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  // The word's card: a button on a phone, a labelled group on a desktop.
  if (app.touch) {
    await app.tap(/감사합니다/, { settle: 1200 });
  } else {
    await app.page.getByLabel(/감사합니다/).first().click();
    await app.page.waitForTimeout(1200);
  }
  await app.tap('More word actions');
  await app.tap('Copy as new word', { role: 'menuitem', settle: 1200 });
  // Keys pressed before the field takes focus are lost (#491): typed again
  // if the field doesn't show them.
  const meaning = app.page.getByRole('textbox', { name: 'English *' }).last();
  for (let attempt = 0; attempt < 3; attempt++) {
    await meaning.click();
    for (let i = 0; i < 20 && (await meaning.inputValue()) === ''; i++) {
      await app.page.waitForTimeout(100);
    }
    await app.page.keyboard.press('Control+A');
    await app.page.keyboard.type('hi');
    if ((await meaning.inputValue()) === 'hi') break;
  }
  expect(
    (await meaning.inputValue()) === 'hi',
    `the meaning field shows "${await meaning.inputValue()}", not "hi"`,
  );
  await app.tap('Save', { settle: 1000 });
  // The offer to update the word copied from (#478), skipped here.
  await app.button('Skip', { exact: true }).waitFor();
  await app.shot('update-original');
  const cut = await app.overflowing();
  await app.tap('Skip', { exact: true, settle: 600 });
  // The snack bar, over the editor: its Undo can be tapped.
  await app.button('Undo', { exact: true }).waitFor();
  await app.shot('undo-snack-bar');
  cut.push(...(await app.overflowing()));
  await app.tap('More word actions');
  await app.shot('menu');
  cut.push(...(await app.overflowing()));
  await app.tap(/^Undo split/, { role: 'menuitem', settle: 1000 });
  await app.button('Undo split', { exact: true }).waitFor();
  await app.shot('confirm');
  cut.push(...(await app.overflowing()));
  await app.tap('Undo split', { exact: true, settle: 1200 });
  // The copy is gone, and the editor of the word split from stays open,
  // with the snack bar of the split replaced.
  await app.button('More word actions').waitFor();
  expect(
    (await app.page.getByRole('button', { name: 'Undo', exact: true }).count()) === 0,
    "the split's Undo is still offered",
  );
  await app.shot('undone');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #527: the word editor, from the Vocab Pool, names the lessons of its
/// word on one line under its title (a +N chip with a menu of those that
/// don't fit), and a lesson's chip opens it scrolled to the word. すし is
/// shared by the demo's Eating Out, a lesson where it comes after 40 other
/// nouns, so that the lesson opens far down its list, and a third lesson. Fails if the word
/// isn't on screen there, or anything reaches past the window's edge.
async function wordLessons(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  const fillers = Array.from(
    { length: 40 },
    (_, i) => `    - target: あ${String(i).padStart(2, '0')}\n      meaning: blorp ${i}\n`,
  ).join('');
  await app.importLessons([
    {
      name: 'web-check-food.md',
      text:
        `---\ntarget: ja\nmeaning: en\nvocabulary:\n  nouns:\n${fillers}` +
        '    - target: すし\n      kanji: [寿司, 鮨]\n      meaning: sushi\n' +
        '---\n\n# Web check food\n',
    },
    {
      // A third lesson of すし, so that a phone's line can't hold them all.
      name: 'web-check-sushi-bar.md',
      text:
        '---\ntarget: ja\nmeaning: en\nvocabulary:\n  nouns:\n' +
        '    - target: すし\n      kanji: [寿司, 鮨]\n      meaning: sushi\n' +
        '---\n\n# Web check sushi bar\n',
    },
  ]);
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  await app.page.getByRole('textbox', { name: 'Search words or meanings' }).focus();
  await app.page.waitForTimeout(300);
  await app.page.keyboard.type('sushi');
  await app.page.waitForTimeout(700);
  // The word's card: a button on a phone, a labelled group otherwise.
  const row = app.page.getByRole('button', { name: /すし/ });
  if (app.touch && (await row.count())) {
    await row.first().tap();
  } else {
    await app.page.getByLabel(/すし/).first().click();
  }
  await app.page.waitForTimeout(1200);
  // Flutter's web semantics give a chip the role of a checkbox, named by
  // its tooltip.
  const chip = { role: 'checkbox' };
  await app.button('Open Eating out at this word', chip).waitFor();
  await app.shot('editor');
  const cut = await app.overflowing();
  const food = app.button('Open Web check food at this word', chip);
  if (await food.isVisible()) {
    await app.tap('Open Web check food at this word', { ...chip, settle: 2500 });
  } else {
    // It didn't fit on the line: the +1 chip's menu has it.
    await app.tap('More lessons');
    await app.shot('more-lessons');
    cut.push(...(await app.overflowing()));
    await app.tap(/Web check food/, { role: 'menuitem', settle: 2500 });
  }
  // The lesson, scrolled down to the word: its card is on screen, and the
  // first of the nouns before it is not. A card's texts are one label.
  await app.text('Web check food');
  const onScreen = async (pattern) =>
    app.page.evaluate((source) => {
      const pattern = new RegExp(source);
      const height = window.innerHeight;
      return [...document.querySelectorAll('flt-semantics')].some((e) => {
        const r = e.getBoundingClientRect();
        const label = e.getAttribute('aria-label') ?? e.textContent;
        return pattern.test(label) && r.height > 0 && r.top >= 0 && r.bottom <= height;
      });
    }, pattern.source);
  expect(await onScreen(/\bsushi\b/), 'the lesson did not open at すし');
  expect(!(await onScreen(/\bblorp 0\b/)), 'the lesson opened at its top');
  await app.shot('lesson-at-word');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A Japanese lesson with reading cards turned on by its `cards:` (#470).
/// Whether the checked answer on a reading card's back is in view in full:
/// its *Your answer* title and its Right or Wrong between the top of the
/// window and the rating buttons, which it must not fall under (#470).
async function answerInFull(app) {
  return app.page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')]
      .map((e) => ({ label: e.getAttribute('aria-label') ?? e.textContent ?? '', rect: e.getBoundingClientRect() }))
      .filter((n) => n.rect.height > 0);
    const smallest = (pattern) =>
      nodes
        .filter((n) => pattern.test(n.label))
        .sort((a, b) => a.rect.width * a.rect.height - b.rect.width * b.rect.height)[0];
    const title = smallest(/Your answer/);
    const verdict = smallest(/Right|Wrong/);
    const again = smallest(/^Again/);
    if (!title || !verdict || !again) return false;
    return title.rect.top >= 0 && verdict.rect.bottom <= again.rect.top;
  });
}

const readingLesson = {
  name: 'web-check-reading.md',
  text:
    '---\ntarget: ja\nmeaning: en\ncards: [reading, meaning-reading]\nvocabulary:\n' +
    '  kanji:\n    - target: 飲\n      onyomi: イン / オン\n      kunyomi: の.む\n' +
    '      meaning: drink\n  verbs:\n' +
    '    - target: 食べる\n      reading: たべる\n      meaning: to eat\n' +
    '      examples:\n        - target: パンを**食べる**。\n          meaning: I eat bread.\n' +
    '---\n\n# Web check reading\n',
};

/// #470: reading cards in a review, each kind of them. 食べる has its cloze
/// card and two reading cards, from the word and from the meaning; the
/// kanji 飲, not in the demo, its meaning card and its on'yomi and kun'yomi
/// cards, each from the kanji and from its meaning: eight cards, in an
/// order the review picks. Screenshots each reading
/// card's front and back (the word card's after typing an answer), and
/// fails if a front shows its reading or anything reaches past the window's
/// edge.
async function readingCards(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([readingLesson]);
  await app.button('Web check reading').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  // `1 / 3` on a phone, `(1/3)` in a wider title.
  await app.text(/(^|\D)1 ?\/ ?8(\D|$)/);
  const cut = [];
  // Whether a semantics node on screen is labelled with [pattern]: chips
  // and texts are labels, not DOM text.
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const waitFor = async (pattern) => {
    for (let i = 0; i < 40 && !(await shows(pattern)); i++) {
      await app.page.waitForTimeout(250);
    }
    expect(await shows(pattern), `not shown: ${pattern}`);
  };
  const good = async () => {
    // Tapped where it is on screen, so Flutter hit-tests it, as a finger:
    // the card's scrolled content (an audio button) can lie under the
    // rating bar in the semantics tree, which Playwright takes as covering
    // the button.
    const box = await app.page.getByRole('button', { name: /^Good/ }).first().boundingBox();
    const [x, y] = [box.x + box.width / 2, box.y + box.height / 2];
    if (app.touch) await app.page.touchscreen.tap(x, y);
    else await app.page.mouse.click(x, y);
    // Off the card, so no tooltip shows over the next one's screenshot.
    await app.page.mouse.move(1, 1);
    await app.page.waitForTimeout(900);
  };
  const seen = new Set();
  for (let card = 0; card < 8; card++) {
    await waitFor(/FRONT/);
    if (await shows(/JA ➔ Reading/)) {
      seen.add('word');
      expect(!(await shows(/たべる/)), 'the word card front shows the reading');
      await app.shot('word-front');
      cut.push(...(await app.overflowing()));
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type('たへる');
      await app.page.waitForTimeout(300);
      await app.shot('word-typed');
      await app.page.keyboard.press('Enter');
      await app.page.waitForTimeout(900);
      // Checked in the answer box: たへる is not たべる.
      await waitFor(/Wrong/);
      await app.shot('word-back');
      cut.push(...(await app.overflowing()));
    } else if (await shows(/(JA|EN) ➔ (On|Kun)'yomi/)) {
      const reading = (await shows(/➔ On'yomi/)) ? 'onyomi' : 'kunyomi';
      const kind = `${(await shows(/JA ➔ /)) ? 'kanji' : 'meaning'}-${reading}`;
      seen.add(kind);
      const answer = reading === 'onyomi' ? /イン/ : /の\.む/;
      expect(!(await shows(answer)), `the ${kind} card front shows the reading`);
      // The demo's Sentence Pool has 飲 in お茶を飲みます: no sentence on a
      // kanji's reading card.
      expect(!(await shows(/お茶/)), `the ${kind} card front shows a sentence`);
      await app.shot(`${kind}-front`);
      cut.push(...(await app.overflowing()));
      // Typed and checked: on'yomi in hiragana, one of them enough, but
      // one of two typed wrong (from the kanji) is Wrong; kun'yomi as the
      // stem or the whole word.
      const typed = {
        'kanji-onyomi': ['いん、えん', /Wrong/],
        'meaning-onyomi': ['おん、いん', /Right/],
        'kanji-kunyomi': ['の', /Right/],
        'meaning-kunyomi': ['のむ', /Right/],
      }[kind];
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type(typed[0]);
      await app.page.waitForTimeout(300);
      await app.page.keyboard.press('Enter');
      await waitFor(typed[1]);
      await app.page.waitForTimeout(400);
      expect(await answerInFull(app), `the ${kind} card's checked answer is not in view in full`);
      await app.shot(`${kind}-back`);
      cut.push(...(await app.overflowing()));
    } else if (await shows(/EN ➔ Reading/)) {
      seen.add('meaning');
      expect(!(await shows(/たべる/)), 'the meaning card front shows the reading');
      await app.shot('meaning-front');
      cut.push(...(await app.overflowing()));
      await app.tap(/^Show Answer/, { settle: 900 });
      await app.shot('meaning-back');
      cut.push(...(await app.overflowing()));
    } else {
      await app.tap(/^Show Answer/, { settle: 900 });
    }
    await good();
  }
  expect(seen.size === 6, `reading cards seen: ${[...seen].join(', ')}`);
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A Mandarin reading card's pinyin, typed with tone numbers and checked:
/// the tone marks under the box as it is typed, *Right* on the back of 学生
/// (xue2sheng), and *Wrong* on 誰 (shéi / shuí) typed shui3, with Again the
/// wide button. Enter there must give Again, so 誰 comes back (or, last in
/// the session, is put off to the next), and then shei2, one of its two
/// readings, is right. Fails if anything reaches past
/// the window's edge.
async function readingPinyin(app) {
  await app.tap('Language:');
  await app.tap(/Chinese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([
    {
      name: 'web-check-pinyin.md',
      text:
        '---\ntarget: zh-CN\nmeaning: en\ncards: reading\nvocabulary:\n  nouns:\n' +
        '    - target: 学生\n      pinyin: xuésheng\n      meaning: student\n' +
        '      examples:\n        - target: 他是**学生**。\n          meaning: He is a student.\n' +
        '    - target: 誰\n      pinyin: shéi / shuí\n      meaning: who\n' +
        '---\n\n# Web check pinyin\n',
    },
  ]);
  await app.button('Web check pinyin').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const waitFor = async (pattern) => {
    for (let i = 0; i < 40 && !(await shows(pattern)); i++) {
      await app.page.waitForTimeout(250);
    }
    expect(await shows(pattern), `not shown: ${pattern}`);
  };
  const type = async (text) => {
    const field = app.page.getByRole('textbox').last();
    if (app.touch) await field.tap();
    else await field.click();
    await app.page.waitForTimeout(300);
    await app.page.keyboard.type(text);
    await app.page.waitForTimeout(400);
  };
  const cut = [];
  const seen = [];
  for (let card = 0; card < 8; card++) {
    await app.page.waitForTimeout(500);
    if (await shows(/Session Complete/)) break;
    await waitFor(/FRONT/);
    if (await shows(/ZH-CN ➔ Pinyin/)) {
      const who = await shows(/FRONT\n誰\n/);
      expect(!(await shows(/xuésheng|shéi|shuí/)), 'the front shows the pinyin');
      if (!who) {
        seen.push('学生');
        await type('xue2sheng');
        await waitFor(/xuésheng/);
        await app.shot('typed');
        cut.push(...(await app.overflowing()));
        await app.page.keyboard.press('Enter');
        await waitFor(/Right/);
        await app.shot('right-back');
        cut.push(...(await app.overflowing()));
        await app.page.keyboard.press('Enter');
      } else if (!seen.includes('誰')) {
        seen.push('誰');
        await type('shui3');
        await app.page.keyboard.press('Enter');
        await waitFor(/Wrong/);
        await app.page.waitForTimeout(400);
        expect(await answerInFull(app), 'the checked answer is not in view in full');
        await app.shot('wrong-back');
        cut.push(...(await app.overflowing()));
        // Enter gives Again: 誰's card comes back.
        await app.page.keyboard.press('Enter');
      } else {
        seen.push('誰 again');
        await type('shei2');
        await app.page.keyboard.press('Enter');
        await waitFor(/Right/);
        await app.shot('alternative-back');
        await app.page.keyboard.press('Enter');
      }
    } else {
      await app.tap(/^Show Answer/, { settle: 900 });
      const good = app.page.getByRole('button', { name: /^Good/ }).first();
      if (app.touch) await good.tap();
      else await good.click();
    }
    await app.page.waitForTimeout(900);
  }
  expect(seen.includes('学生') && seen.includes('誰'), `reading cards seen: ${seen.join(', ')}`);
  // Again: 誰 came back, or, as the session's last card, was put off to
  // the next session, which the done screen says.
  expect(
    seen.includes('誰 again') || (await shows(/difficult card was postponed/)),
    'Enter after a wrong answer did not give Again',
  );
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #470: a Korean word's reading card, from its Hanja to the word (學生 to
/// 학생), with its example sentence the word is blanked out of. Its
/// meaning card is turned off by the review: only the reading card is
/// studied. Screenshots its front and back, and fails if the front shows
/// the Hangul or anything reaches past the window's edge.
async function readingKorean(app) {
  await app.tap('Language:');
  await app.tap(/Korean/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([
    {
      name: 'web-check-reading-ko.md',
      text:
        '---\ntarget: ko\nmeaning: en\ncards: reading\nvocabulary:\n  nouns:\n' +
        '    - target: 학생\n      hanja: 學生\n      meaning: student\n' +
        '      examples:\n        - target: 저는 **학생**이에요.\n          meaning: I am a student.\n' +
        '---\n\n# Web check reading ko\n',
    },
  ]);
  await app.button('Web check reading ko').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const cut = [];
  // The meaning card (KO ➔ EN) and the reading card, in either order.
  for (let card = 0; card < 2; card++) {
    await app.page.waitForTimeout(500);
    if (await shows(/KO ➔ Reading/)) {
      expect(!(await shows(/학생/)), 'the front shows the Hangul');
      await app.shot('front');
      cut.push(...(await app.overflowing()));
      // Typed and checked.
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type('학생');
      await app.page.waitForTimeout(300);
      await app.page.keyboard.press('Enter');
      await app.page.waitForTimeout(900);
      expect(await shows(/Right/), '학생 typed is not Right');
      await app.shot('back');
      cut.push(...(await app.overflowing()));
      expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
      return;
    }
    await app.tap(/^Show Answer/, { settle: 900 });
    const good = app.page.getByRole('button', { name: /^Good/ }).first();
    if (app.touch) await good.tap();
    else await good.click();
  }
  throw new Error('the reading card never came up');
}

/// A Cantonese reading card's Jyutping, typed and checked as written, with
/// its tone numbers: hok6 saang3 is Wrong, then, after Again, hok6saang1
/// (spaces don't count) is Right. Fails if anything reaches past the
/// window's edge.
async function readingCantonese(app) {
  await app.tap('Language:');
  await app.tap(/Chinese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([
    {
      name: 'web-check-jyutping.md',
      text:
        '---\ntarget: zh-HK\nmeaning: en\ncards: reading\nvocabulary:\n  nouns:\n' +
        '    - target: 學生\n      reading: hok6 saang1\n      meaning: student\n' +
        '---\n\n# Web check jyutping\n',
    },
  ]);
  await app.button('Web check jyutping').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const cut = [];
  const verdicts = [];
  for (let card = 0; card < 5 && verdicts.length < 2; card++) {
    await app.page.waitForTimeout(600);
    if (await shows(/Session Complete/)) break;
    if (await shows(/ZH-HK ➔ Pinyin/)) {
      expect(!(await shows(/hok6/)), 'the front shows the Jyutping');
      const typed = verdicts.length === 0 ? 'hok6 saang3' : 'hok6saang1';
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type(typed);
      await app.page.waitForTimeout(300);
      await app.page.keyboard.press('Enter');
      await app.page.waitForTimeout(900);
      const verdict = (await shows(/Right/)) ? 'Right' : (await shows(/Wrong/)) ? 'Wrong' : '?';
      verdicts.push(verdict);
      await app.shot(verdict.toLowerCase());
      cut.push(...(await app.overflowing()));
      // Enter: Again after Wrong, so the card comes back; Good after Right.
      await app.page.keyboard.press('Enter');
    } else {
      await app.tap(/^Show Answer/, { settle: 900 });
      const good = app.page.getByRole('button', { name: /^Good/ }).first();
      if (app.touch) await good.tap();
      else await good.click();
    }
  }
  expect(verdicts[0] === 'Wrong', `hok6 saang3: ${verdicts[0]}`);
  expect(
    verdicts[1] === 'Right' || (await shows(/difficult card was postponed/)),
    `hok6saang1: ${verdicts[1]}`,
  );
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #470: a lesson's word list turns reading cards on per word, under a
/// collapsed *Reading cards* in the row of each word that has a reading.
/// Screenshots the list collapsed, and 食べる's row open, and fails if
/// anything reaches past the window's edge.
async function readingList(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([readingLesson]);
  await app.tap('Web check reading', { settle: 1500 });
  await app.tap('View Vocabulary', { settle: 1500 });
  const toggle = app.page.getByRole('button', { name: /^Reading cards/ });
  await toggle.first().waitFor();
  await app.shot('collapsed');
  const cut = await app.overflowing();
  // 食べる comes after 飲: the second row's toggle.
  const row = toggle.nth(1);
  if (app.touch) await row.tap();
  else await row.click();
  await app.page.waitForTimeout(700);
  await app.shot('open');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #470: the word's editor offers its reading cards under Cards, on as the
/// lesson file turned them on. Screenshots the Cards box and fails if
/// anything reaches past the window's edge.
async function readingEditor(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([readingLesson]);
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  await app.page.getByRole('textbox', { name: 'Search words or meanings' }).focus();
  await app.page.waitForTimeout(300);
  await app.page.keyboard.type('to eat');
  await app.page.waitForTimeout(700);
  const row = app.page.getByRole('button', { name: /食べる/ });
  if (app.touch && (await row.count())) {
    await row.first().tap();
  } else {
    await app.page.getByLabel(/食べる/).first().click();
  }
  await app.page.waitForTimeout(1200);
  // Down to the Cards box, the reading cards' switches at its end.
  const inView = async (text) =>
    app.page.evaluate((source) => {
      const pattern = new RegExp(source);
      const height = window.innerHeight;
      return [...document.querySelectorAll('flt-semantics')].some((e) => {
        const r = e.getBoundingClientRect();
        const label = e.getAttribute('aria-label') ?? e.textContent;
        return pattern.test(label) && r.height > 0 && r.top >= 0 && r.bottom <= height;
      });
    }, text.source);
  for (let i = 0; i < 30 && !(await inView(/EN ➔ Reading/)); i++) await app.scroll(150);
  expect(await inView(/EN ➔ Reading/), 'the meaning reading card switch is not shown');
  await app.scroll(120);
  await app.shot('cards');
  const cut = await app.overflowing();
  // The lesson file turned them on, so they opened; closed, the Cards box
  // keeps the two cards every word has and the section's line.
  // Its header, just above its first switch: a window merges the header's
  // label into the whole Cards box's.
  const header = await app.page.evaluate(() => {
    const e = [...document.querySelectorAll('flt-semantics')].find((e) =>
      /^JA ➔ Reading/.test((e.getAttribute('aria-label') ?? e.textContent ?? '').trim()),
    );
    const r = e?.getBoundingClientRect();
    return r && { x: r.left + r.width / 3, y: r.top - 30 };
  });
  expect(header, 'no Reading cards header');
  if (app.touch) await app.page.touchscreen.tap(header.x, header.y);
  else await app.page.mouse.click(header.x, header.y);
  await app.page.waitForTimeout(700);
  expect(!(await inView(/EN ➔ Reading/)), 'Reading cards did not collapse');
  await app.shot('cards-collapsed');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #539: a lesson's word list opens its text from its title. The word list
/// is opened from the reader's View Vocabulary, so its title goes back to
/// that reader, and Back from the reader returns to the lesson list rather
/// than to another word list. Fails if anything reaches past the window's
/// edge.
async function lessonText(app) {
  await app.tap('Greetings', { settle: 1500 });
  await app.tap('View Vocabulary', { settle: 1500 });
  await app.button(/Read lesson/).waitFor();
  await app.shot('word-list');
  const cut = await app.overflowing();
  await app.tap(/Read lesson/, { settle: 1500 });
  await app.button('View Vocabulary').waitFor();
  expect(
    (await app.page.getByRole('button', { name: /Read lesson/ }).count()) === 0,
    'the word list is still open under the reader',
  );
  await app.shot('reader');
  cut.push(...(await app.overflowing()));
  await app.tap('Back', { settle: 1500 });
  await app.button('Study (').waitFor();
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #526: the Sentence Pool's sentence editor lists the words that use the
/// sentence in a menu under its *Used by N words* button, each with its lesson, and one opens the
/// word in the word editor on top of it; closing that returns to the
/// sentence. Two lessons' words, not in the demo, share 刺身に醤油をつけます,
/// and so do 30 words of a third, so the menu must scroll in the window. Fails if anything
/// reaches past the window's edge.
async function sentenceWords(app) {
  // The editor's *Used by N words* button, which opens the menu.
  const usedBy = /Used by \d+ words|Open a word that uses this sentence/;
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  const lesson = (title, pos, word, reading, meaning, sentence) => ({
    name: `web-check-${title.toLowerCase().replaceAll(' ', '-')}.md`,
    text:
      `---\ntarget: ja\nmeaning: en\nvocabulary:\n  ${pos}:\n` +
      `    - target: ${word}\n      reading: ${reading}\n      meaning: ${meaning}\n` +
      `      examples:\n        - target: "${sentence}"\n          meaning: I put soy sauce on sashimi\n` +
      `---\n\n# ${title}\n`,
  });
  await app.importLessons([
    lesson('Web check fish', 'nouns', '刺身', 'さしみ', 'sashimi', '**刺身**に醤油をつけます'),
    lesson('Web check sauces', 'nouns', '醤油', 'しょうゆ', 'soy sauce', '刺身に**醤油**をつけます'),
    {
      // 30 more words with the sentence, so that the menu is taller than
      // the window and must scroll inside it.
      name: 'web-check-many.md',
      text:
        '---\ntarget: ja\nmeaning: en\nvocabulary:\n  nouns:\n' +
        Array.from(
          { length: 30 },
          (_, i) =>
            `    - target: い${String(i).padStart(2, '0')}\n      meaning: blorp ${i}\n` +
            '      examples:\n        - target: "刺身に醤油を**つけ**ます"\n' +
            '          meaning: I put soy sauce on sashimi\n',
        ).join('') +
        '---\n\n# Web check many\n',
    },
  ]);
  await app.tap(/^Sentence/, { role: 'tab', settle: 700 });
  await app.page.getByRole('textbox', { name: 'Search sentences' }).focus();
  await app.page.waitForTimeout(300);
  await app.page.keyboard.type('soy sauce on sashimi');
  await app.page.waitForTimeout(700);
  // The card's text: its own node on a phone, part of a labelled group on
  // a wide screen, where the card has a ⋮ button beside it.
  const card = app.page
    .getByText(/刺身に醤油をつけます/)
    .or(app.page.getByLabel(/刺身に醤油をつけます/))
    .first();
  await card.waitFor({ timeout: 10000 });
  if (app.touch) await card.tap();
  else await card.click();
  await app.page.waitForTimeout(1000);
  await app.button(usedBy).waitFor();
  await app.shot('editor');
  const cut = await app.overflowing();
  await app.tap(usedBy);
  await app.button(/醤油/, { role: 'menuitem' }).waitFor();
  await app.shot('words');
  cut.push(...(await app.overflowing()));
  await app.tap(/醤油/, { role: 'menuitem', settle: 1500 });
  // The word editor names its lesson in a chip (#527), which Flutter's web
  // semantics give the role of a checkbox.
  await app
    .button('Open Web check sauces at this word', { role: 'checkbox' })
    .waitFor();
  await app.shot('word-editor');
  cut.push(...(await app.overflowing()));
  await app.tap('Close', { settle: 1000 });
  // Back in the sentence editor, whose menu still lists the word.
  await app.tap(usedBy);
  await app.button(/醤油/, { role: 'menuitem' }).waitFor();
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// Types [text] into the last textbox named [name], replacing what it has.
/// Keys pressed before the field takes focus are lost (#491), so this
/// retries until the field holds the text.
async function fill(app, name, text) {
  const box = app.page
    .getByRole('textbox', { name })
    .locator('visible=true')
    .last();
  for (let attempt = 0; attempt < 3; attempt++) {
    await box.click();
    await app.page.waitForTimeout(300);
    await app.page.keyboard.press('Control+A');
    await app.page.keyboard.type(text);
    if ((await box.inputValue()) === text) return;
  }
  expect(false, `could not type "${text}" in ${name}`);
}

/// #478: the offer to update the word split from, for a Chinese word: the
/// fields either word has text in (pinyin, traditional, part of speech)
/// are offered with its meaning, and a ticked example leaves it.
/// Fails if anything reaches past the window's edge.
async function splitUpdateChinese(app) {
  await app.tap('Language:');
  await app.tap(/Chinese/, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  if (app.touch) {
    await app.tap(/不客气/, { settle: 1200 });
  } else {
    await app.page.getByLabel(/不客气/).first().click();
    await app.page.waitForTimeout(1200);
  }
  await app.tap('More word actions');
  await app.tap('Copy as new word', { role: 'menuitem', settle: 1200 });
  // 不客气 read bù kèqi is "impolite", a sense of its own.
  await fill(app, 'English *', 'impolite');
  await fill(app, 'Pinyin', 'bù kèqi');
  await app.tap('Save', { settle: 1000 });
  await app.button('Skip', { exact: true }).waitFor();
  await app.shot('update-original');
  const cut = await app.overflowing();
  await app.page.getByRole('checkbox').last().click();
  await app.page.waitForTimeout(500);
  await app.shot('ticked');
  cut.push(...(await app.overflowing()));
  await app.tap('Save', { exact: true, settle: 1200 });
  await app.button('Undo', { exact: true }).waitFor();
  await app.shot('saved');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #478: the same for a Japanese word written in kana, with its kanji:
/// すし split into the Edo-style sense written 鮨, and the Kanji and Also
/// written fields of the original changed to match.
async function splitUpdateJapanese(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  if (app.touch) {
    await app.tap(/すし/, { settle: 1200 });
  } else {
    await app.page.getByLabel(/すし/).first().click();
    await app.page.waitForTimeout(1200);
  }
  await app.tap('More word actions');
  await app.tap('Copy as new word', { role: 'menuitem', settle: 1200 });
  await fill(app, 'English *', 'Edo-style sushi');
  await fill(app, 'Kanji', '鮨');
  await app.tap('Other forms', { settle: 500 });
  await fill(app, 'Also written', '鮓');
  await app.tap('Save', { settle: 1000 });
  await app.button('Skip', { exact: true }).waitFor();
  await fill(app, 'Kanji', '寿司');
  await fill(app, 'Also written', '寿し');
  await app.shot('update-original');
  const cut = await app.overflowing();
  await app.page.getByRole('checkbox').last().click();
  await app.page.waitForTimeout(500);
  await app.shot('ticked');
  cut.push(...(await app.overflowing()));
  await app.tap('Save', { exact: true, settle: 1200 });
  await app.button('Undo', { exact: true }).waitFor();
  await app.shot('saved');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #478: the same for a kanji card: 行 "go, carry out" split into
/// "carry out", read ギョウ and おこな.う, and the original's on'yomi and
/// kun'yomi narrowed to コウ and い.く.
async function splitUpdateKanji(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  // The kanji chip: 行 is below the fold among all the words.
  const chip = app.page.getByRole('checkbox', { name: 'kanji', exact: true });
  if (app.touch) await chip.tap();
  else await chip.click();
  await app.page.waitForTimeout(800);
  if (app.touch) {
    await app.tap(/^行/, { settle: 1200 });
  } else {
    await app.page.getByLabel(/^行/).first().click();
    await app.page.waitForTimeout(1200);
  }
  await app.tap('More word actions');
  await app.tap('Copy as new word', { role: 'menuitem', settle: 1200 });
  await fill(app, 'English *', 'carry out');
  await fill(app, "On'yomi", 'ギョウ');
  await fill(app, "Kun'yomi", 'おこな.う');
  await app.tap('Save', { settle: 1000 });
  await app.button('Skip', { exact: true }).waitFor();
  await fill(app, 'Meaning', 'go');
  await fill(app, "On'yomi", 'コウ');
  await fill(app, "Kun'yomi", 'い.く');
  await app.shot('update-original');
  const cut = await app.overflowing();
  await app.page.getByRole('checkbox').last().click();
  await app.page.waitForTimeout(500);
  await app.shot('ticked');
  cut.push(...(await app.overflowing()));
  await app.tap('Save', { exact: true, settle: 1200 });
  await app.button('Undo', { exact: true }).waitFor();
  await app.shot('saved');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A Japanese lesson to import: several sections, a kanji with its
/// readings, words with a reading or their kanji, examples, reading cards
/// for the lesson and for single words (`cards:`), and words the demo
/// already has (食, 水, すし and 食べる with their meanings, 行く with
/// another).
const previewLesson = `---
target: ja
meaning: en
cards: reading
vocabulary:
  kanji:
    - target: 食
      onyomi: ショク
      kunyomi: [た.べる, く.う]
      meaning: eat, food
  nouns:
    - target: 水
      reading: みず
      meaning: water
      examples:
        - target: "**水**をください。"
          meaning: "**Water**, please."
    - target: 食べ物
      reading: たべもの
      meaning: food
      examples:
        - target: "好きな**食べ物**は何ですか。"
          meaning: "What is your favourite **food**?"
    - target: すし
      kanji: 寿司
      meaning: sushi
      cards: []
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      cards: [reading, meaning-reading]
    - target: 行く
      reading: いく
      meaning: to head for
  adjectives:
    - target: 高い
      reading: たかい
      meaning: expensive
      examples:
        - target: "この店は**高い**です。"
          meaning: "This shop is **expensive**."
---

# At the restaurant

Ordering food and drink.
`;

/// Whether the Words tab of the import screen has its dot, which
/// has no semantics, so this looks for its colour (the theme's error
/// colour, reddish in light and dark) in the tab's box.
async function wordsDot(app) {
  const box = await app.page.getByRole('tab', { name: 'Words', exact: true }).boundingBox();
  const png = await app.page.screenshot({ clip: box });
  return app.page.evaluate(async (data) => {
    const bytes = Uint8Array.from(atob(data), (c) => c.charCodeAt(0));
    const image = await createImageBitmap(new Blob([bytes], { type: 'image/png' }));
    const canvas = new OffscreenCanvas(image.width, image.height);
    const context = canvas.getContext('2d');
    context.drawImage(image, 0, 0);
    const px = context.getImageData(0, 0, image.width, image.height).data;
    let red = 0;
    for (let i = 0; i < px.length; i += 4) {
      if (px[i] - px[i + 1] > 60 && px[i] - px[i + 2] > 50) red++;
    }
    return red > 10;
  }, png.toString('base64'));
}

/// The import screen with [previewLesson] typed into Add Lessons. On a
/// narrow window its tabs are Editor and Words: Words, not Preview, since
/// the editor's own Edit | Preview switch shows the lesson's text rendered.
/// Screenshots the Editor tab with its switch and the dot that says the
/// Words tab was filled, Save opening the Words tab instead of importing
/// the words not looked at yet, and the dot again once the text is
/// edited. Wider,
/// the editor and the words are side by side, without tabs. At every size,
/// the words scroll as one page: a summary (how many are new and how many
/// already in the app, by section), then the words under their sections,
/// each with its forms, readings, examples and cards. Screenshots a word
/// of each kind and the page scrolled to its end, and fails if one never
/// shows or anything reaches past the window's edge.
async function importPreview(app) {
  await app.tap('Add Lessons');
  // The editor opens where its button was, and is named by no label:
  // click there to type in it.
  const opener = app.button('Tap to write Markdown');
  const at = await opener.boundingBox();
  await app.tap('Tap to write Markdown');
  if (app.touch) await app.page.touchscreen.tap(at.x + 40, at.y + 40);
  else await app.page.mouse.click(at.x + 40, at.y + 40);
  await app.page.waitForTimeout(300);
  await app.page.keyboard.insertText(previewLesson);
  await app.page.waitForTimeout(1500);
  const cut = await app.overflowing();
  const narrow = app.page.viewportSize().width < 700;
  const tab = (name) => app.page.getByRole('tab', { name, exact: true });
  if (narrow) {
    expect(await tab('Editor').count(), 'no Editor tab');
    expect(!(await tab('Preview').count()), 'a tab is still named Preview');
    // The switch's Preview is the only one.
    await app.button('Preview').waitFor();
    // The parse filled the Words tab while the Editor was shown: a dot on
    // it says so, until it is opened.
    expect(await wordsDot(app), 'no dot on the Words tab once it was filled');
    await app.shot('editor-words-filled');
    // Save opens the words not looked at yet, rather than importing them:
    // a second tap would.
    await app.tap('Save', { exact: true, settle: 1000 });
    await app.text('Check the words, then tap Save again to import.');
    expect(
      (await tab('Words').getAttribute('aria-selected')) === 'true',
      'Save did not open the Words tab',
    );
    expect(!(await wordsDot(app)), 'the dot stayed with the Words tab open');
    await app.shot('save-opens-words');
  } else {
    expect(!(await app.page.getByRole('tab').count()), 'tabs on a wide window');
    await app.page.waitForTimeout(1000);
  }
  // One page: a summary, then the words by section, each with its
  // details. 食, 水, すし and 食べる are the demo's, with the same meanings;
  // 行く has another, so it is new.
  await app.text('3 new');
  await app.text('4 already in the app');
  await app.text('Kanji 1 · Nouns 3 · Verbs 2 · Adjectives 1');
  await app.shot('words');
  cut.push(...(await app.overflowing()));
  const { width, height } = app.page.viewportSize();
  // Wheel over the words, which a wide window shows on its right: the
  // middle of the window is the editor there. As App.scroll does, by the
  // square of the device pixel ratio, which Flutter divides the wheel by.
  const ratio = profiles[app.kind].deviceScaleFactor ?? 1;
  const scrollWords = async (dy) => {
    await app.page.mouse.move(narrow ? width / 2 : width * 0.78, height / 2);
    await app.page.mouse.wheel(0, dy * ratio * ratio);
    await app.page.waitForTimeout(500);
  };
  // A word of each kind, scrolled into view: a kanji's readings and cards,
  // a word already in the app with its example, a kana word's kanji, and
  // a word's reading cards.
  for (const [shows, name] of [
    ["JA ➔ On'yomi, JA ➔ Kun'yomi", 'kanji'],
    ['Water, please.', 'in-app'],
    ['Kanji: 寿司', 'kana-with-kanji'],
    ['JA ➔ Reading', 'reading-cards'],
  ]) {
    // Flutter scrolls itself and builds rows as they come into view:
    // wheel down until the text is on screen.
    const target = app.page.getByText(shows).first();
    for (let i = 0; i < 12; i++) {
      const box = (await target.count()) ? await target.boundingBox() : null;
      if (box && box.y > 0 && box.y + box.height < height) break;
      await scrollWords(height * 0.3);
    }
    const box = await target.boundingBox();
    expect(box && box.y + box.height < height, `"${shows}" never showed`);
    await app.shot(`word-${name}`);
    cut.push(...(await app.overflowing()));
  }
  let last;
  for (let i = 0; i < 8; i++) {
    await scrollWords(height * 0.6);
    const file = await app.shot('words-scrolled');
    cut.push(...(await app.overflowing()));
    const image = fs.readFileSync(file);
    if (last && image.equals(last)) {
      fs.rmSync(file);
      break;
    }
    last = image;
  }
  if (narrow) {
    // Edited on the Editor tab, the words change: the dot is back.
    await app.tap('Editor', { role: 'tab', exact: true, settle: 1000 });
    expect(!(await wordsDot(app)), 'a dot on the Words tab with nothing new');
    if (app.touch) await app.page.touchscreen.tap(at.x + 40, at.y + 40);
    else await app.page.mouse.click(at.x + 40, at.y + 40);
    await app.page.waitForTimeout(300);
    await app.page.keyboard.press('Control+End');
    await app.page.keyboard.insertText('\nMore text.');
    await app.page.waitForTimeout(1500);
    expect(await wordsDot(app), 'no dot on the Words tab once it was updated');
    await app.shot('editor-words-updated');
  }
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// The import screen's other states, which the new layout of a typed
/// lesson's words leaves as they were: a lesson that doesn't parse shows
/// its error in the red box, and picked files list their lessons with
/// Check all and Uncheck all. Screenshots both, and fails if the files'
/// list never shows or anything reaches past the window's edge.
async function importOtherStates(app) {
  const narrow = app.page.viewportSize().width < 700;
  await app.tap('Add Lessons');
  const opener = app.button('Tap to write Markdown');
  const at = await opener.boundingBox();
  await app.tap('Tap to write Markdown');
  if (app.touch) await app.page.touchscreen.tap(at.x + 40, at.y + 40);
  else await app.page.mouse.click(at.x + 40, at.y + 40);
  await app.page.waitForTimeout(300);
  // An example without its **emphasis**, which every example needs.
  await app.page.keyboard.insertText(
    '---\ntarget: ja\nvocabulary:\n  nouns:\n    - target: 水\n' +
      '      meaning: water\n      examples:\n' +
      '        - target: 水をください。\n          meaning: Water, please.\n' +
      '---\n# Broken\n',
  );
  await app.page.waitForTimeout(1500);
  if (narrow) await app.tap('Words', { role: 'tab', exact: true, settle: 1000 });
  // The error is selectable text, which gives the page no text to find.
  await app.page.waitForTimeout(1000);
  await app.shot('parse-error');
  const cut = await app.overflowing();

  const [chooser] = await Promise.all([
    app.page.waitForEvent('filechooser'),
    app.tap(narrow ? 'Import Markdown, YAML' : 'Files'),
  ]);
  await chooser.setFiles(
    [
      { name: 'restaurant.md', text: previewLesson },
      { name: 'drinks.md', text: '---\ntarget: ja\nvocabulary:\n  nouns:\n    - target: お茶\n      reading: おちゃ\n      meaning: tea\n---\n# Drinks\n' },
    ].map(({ name, text }) => ({ name, mimeType: 'text/markdown', buffer: Buffer.from(text) })),
  );
  await app.page.waitForTimeout(1500);
  await app.button('Check all').waitFor();
  await app.button('Uncheck all').waitFor();
  await app.text('Selected files ready');
  await app.shot('files');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

const checks = {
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

  /// The sample lessons' Korean and Chinese text is drawn in its own font
  /// from the first frame that shows it, after each page load: never as
  /// boxes (tofu) while Flutter downloads the fonts for it. Google Fonts is
  /// slowed down here, so tofu would last long enough to be caught.
  async 'phone-no-tofu'(_, { newApp }) {
    const app = await newApp('phone', {
      setup: (context) =>
        context.route('https://fonts.gstatic.com/**', async (route) => {
          await new Promise((resolve) => setTimeout(resolve, 1500));
          await route.continue();
        }),
    });
    await app.steady('lessons');
    await app.tap(/^Vocab/, { role: 'tab', settle: 300 });
    await app.steady('vocab');
    await app.tap(/^Lessons/, { role: 'tab', settle: 300 });
    await app.tap('Study (', { settle: 300 });
    await app.steady('card');
  },

  /// #448: the hard case on a phone, a three-digit counter beside two-digit
  /// counts: "100 / 120" with ✓ and ✗ both past 9 is whole, beside the
  /// chips, and shrunk to no less than 70%. Raises the new-card limit so
  /// one session holds a 120-word lesson. Slow: it rates 99 cards.
  async 'phone-long-counter'(app) {
    // #491: the session once opened at 1 / 10, the default limit. Each step
    // waits for its own result, so a slow or lost one fails as itself.
    const limit = app.page.getByRole('textbox', { name: 'Max new cards per 24 hours' });
    // Whether the field shows [value] within 2 s.
    const limitShows = async (value) => {
      for (let i = 0; i < 20; i++) {
        if ((await limit.inputValue()) === value) return true;
        await app.page.waitForTimeout(100);
      }
      return false;
    };
    // Focuses the field and waits for its text. Flutter fills in the
    // field's DOM input only once it has focus, a moment after the click:
    // keys pressed before then were lost, and the field kept 10, or landed
    // before its text (#491).
    const focusLimit = async () => {
      await limit.click();
      for (let i = 0; i < 20 && (await limit.inputValue()) === ''; i++) {
        await app.page.waitForTimeout(100);
      }
    };
    await app.tap('Settings');
    for (let i = 0; i < 8 && (await limit.count()) === 0; i++) await app.scroll(400);
    // Settings zooms in as it opens: a click before it ends can miss.
    await app.settled(limit);
    // Typed again if the field doesn't show 200: keys can be dropped.
    for (let attempt = 0; attempt < 3; attempt++) {
      await focusLimit();
      await app.page.keyboard.press('Control+A');
      await app.page.keyboard.type('200');
      if (await limitShows('200')) break;
    }
    expect(
      await limitShows('200'),
      `the new-card limit field shows "${await limit.inputValue()}", not 200`,
    );
    // Saving closes Settings.
    await app.tap('Save', { settle: 300 });
    await app.button('Add Lessons').waitFor();
    const words = Array.from(
      { length: 120 },
      (_, i) => `    - ko: 단어${i + 1}\n      en: word${i + 1}`,
    ).join('\n');
    await app.importLessons([
      {
        name: 'web-check-long.md',
        text: `---\ntarget: ko\nvocabulary:\n  nouns:\n${words}\n---\n\n# Web check long\n`,
      },
    ]);
    await app.button('Web check long').waitFor();
    // The new lesson is last, so its Study button is the last one.
    await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
    await app.text(/(^|\D)1 \/ 120(\D|$)/);
    // Good, with an Again now and then, so both counts reach two digits,
    // until the counter has three digits: any of 100-119 / 120 is the hard
    // case. With the study shortcuts (Enter shows the answer, 1 is Again and
    // 3 Good), in bursts: tapping the buttons, each found through the
    // accessibility tree and followed by a pause, took 75 s on CI (#457).
    // Keys pressed back to back are sometimes dropped, so each burst is the
    // ratings still missing to reach 100, and the counter is read again
    // after it. A rating moves the counter at most one, so a burst can't
    // pass 100 unless the counter was read late, by a few cards at most.
    const counterNow = async () => {
      await app.page.waitForTimeout(300);
      const title = app.page.getByText(/(^|\D)\d+ \/ 120(\D|$)/).first();
      return Number((await title.textContent()).match(/(\d+) \/ 120/)[1]);
    };
    let ratings = 0;
    for (let burst = 0; burst < 20; burst++) {
      const shown = await counterNow();
      if (shown >= 100) break;
      for (let i = shown; i < 100; i++, ratings++) {
        await app.page.keyboard.press('Enter');
        await app.page.keyboard.press(ratings % 8 === 3 ? 'Digit1' : 'Digit3');
      }
    }
    await app.page.waitForTimeout(500);
    const shown = await counterNow();
    console.log(`    phone-long-counter: ${shown} / 120 after ${ratings} ratings pressed`);
    expect(shown >= 100 && shown < 120, `the counter shows ${shown} / 120, not 100-119`);
    await app.shot('card-100');
    await app.counterWhole(`${shown} / 120`, 0.7);
    expect(
      (await app.page.getByText(/✗ \d\d/).count()) > 0,
      'the ✗ count has not reached two digits',
    );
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

  /// #501: on a phone, a lesson with a saved word (the same word, reading
  /// and meaning) lists it before anything is saved; the list fits the
  /// screen, and the pair, ticked, is one word once imported.
  async 'phone-import-duplicates'(app) {
    const lesson = (title, meaning) => ({
      name: `web-check-${title.toLowerCase()}.md`,
      text:
        '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n' +
        '    - target: 召し上がる\n      reading: めしあがる\n' +
        `      meaning: ${meaning}\n---\n\n# Web check ${title}\n`,
    });
    // Meanings no sample word has, so only these two are alike.
    await app.importLessons([lesson('Polite', 'quorble (honorific)')]);
    await app.button('Web check Polite').waitFor();
    await app.importLessons([lesson('Honorific', 'quorble; frindle (honorific)')], {
      duplicates: 1,
    });
    // The new lesson is past the end of the list built so far: the snack
    // bar says it was imported, and merged.
    await app.text(/Imported 1 lessons.*Merged 1 word with its duplicate/);
    await app.shot('imported');
  },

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
    await app.button('Web check badges').waitFor();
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

  /// #514: adding a word by hand to a Japanese lesson on a phone offers its
  /// reading, and a TTS example in Japanese, not Korean; the word is saved
  /// with its reading.
  async 'phone-add-word-japanese'(app) {
    await app.tap('Language:');
    await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
    await app.tap('Eating out', { settle: 1500 });
    if (await app.button('View Vocabulary').count()) {
      await app.tap('View Vocabulary', { settle: 1500 });
    }
    const studyCount = async () =>
      Number(
        /Study \((\d+)\)/.exec(
          await app.button(/^Study \(/).evaluate((e) => e.getAttribute('aria-label') ?? e.textContent),
        )?.[1],
      );
    const before = await studyCount();
    await app.tap('Add vocabulary');
    await app.tap('Add manually', { role: 'menuitem', settle: 1200 });
    // A word the samples don't have, so no duplicate is asked about.
    await fill(app, 'Japanese *', '海苔');
    await fill(app, 'Reading', 'のり');
    await fill(app, 'English *', 'quorble');
    await fill(app, 'Part of speech *', 'nouns');
    // Opened by its title, at the left: its play button is at the right.
    await app.page
      .getByRole('group', { name: /^Text-to-speech/ })
      .first()
      .click({ position: { x: 24, y: 24 } });
    await app.page.waitForTimeout(800);
    // The example is the field's hint, shown while it has focus (in the
    // screenshot; widget tests check its text).
    await app.page
      .getByRole('textbox', { name: 'TTS text (optional)' })
      .locator('visible=true')
      .last()
      .click();
    await app.page.waitForTimeout(500);
    const korean = await app.page
      .locator('[aria-label]')
      .evaluateAll((all) =>
        all
          .map((e) => e.getAttribute('aria-label'))
          .filter((label) => /Korean|세 개/.test(label)),
      );
    expect(korean.length === 0, `the dialog still speaks of Korean: ${korean}`);
    await app.shot('add');
    const cut = await app.overflowing();
    await app.tap('Save', { exact: true, settle: 1500 });
    // Saved, as one more card to study: the list puts it past the fold.
    expect(
      (await studyCount()) === before + 1,
      `Study shows ${await studyCount()} cards, not ${before + 1}`,
    );
    await app.shot('added');
    expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
  },

  /// #285: a backup made on a phone restores into a browser with no data.
  async 'phone-backup-restore'(app, { newApp }) {
    await app.importLessons([
      {
        name: 'web-check-restore.md',
        text:
          '---\ntarget: ko\nvocabulary:\n  nouns:\n    - ko: 복원\n' +
          '      en: restore\n      examples:\n        - ko: "**복원**했어요."\n' +
          '          en: "I **restored** it."\n---\n\n# Web check restore\n',
      },
    ]);
    await app.button('Web check restore').waitFor();
    await app.tap('Settings');
    for (let i = 0; i < 2; i++) await app.scroll(500);
    const [download] = await Promise.all([app.page.waitForEvent('download'), app.tap('Back up')]);
    const backup = path.join(out, 'web-check-backup.json');
    await download.saveAs(backup);
    expect(fs.statSync(backup).size > 0, 'the backup is empty');

    const fresh = await newApp('phone');
    expect(
      (await fresh.page.getByRole('button', { name: 'Web check restore' }).count()) === 0,
      'a fresh browser already has the lesson',
    );
    await fresh.restore(backup);
    await fresh.button('Web check restore').waitFor({ timeout: 15000 });
    await fresh.shot('lessons');
  },

  /// #299: on a desktop browser, Ctrl+Z on the lesson list reopens a review
  /// that was left, where it was left, instead of the browser's undo.
  async 'desktop-undo-reopens-review'(app) {
    await app.tap('Study (');
    await app.card(1);
    await app.page.keyboard.press('Space');
    await app.page.waitForTimeout(500);
    await app.page.keyboard.press('Enter');
    await app.card(2);
    await app.tap('Back');
    await app.tap('Leave');
    await app.button('Study (9)').waitFor();
    await app.page.keyboard.press('Control+z');
    await app.page.waitForTimeout(1500);
    await app.shot('after-undo');
    await app.card(2, 5000);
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
    await app.button('Web check again').waitFor();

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

  /// #357: a first visit has the Japanese samples, which study in the
  /// browser. A visitor from before them, whose browser kept only that the
  /// first samples were added (`web_demo_seeded`), gets the Japanese unit
  /// and not the Korean and Chinese samples again.
  async 'phone-japanese-samples'(app, { newApp }) {
    await app.tap('Language:');
    await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
    for (const title of ['Meeting people', 'Eating out', 'Kanji']) {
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
      'the Korean samples were added again',
    );
    await earlier.shot('returning');
  },

  /// #486: the library moved from its preferences to a database of its
  /// own. A visitor from before, whose lessons are in the preference
  /// record that held all of them, keeps them: the first load moves them to
  /// the database and removes the preference, and a review made then is
  /// there after a reload.
  async 'phone-library-moved'(_, { newApp }) {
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

  /// #357: a kanji's card shows its readings and the words of the
  /// Japanese lessons written with it, and zooming into a word draws its
  /// kanji alone.
  async 'phone-kanji-card'(app) {
    await app.tap('Language:');
    await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
    // A lesson opens in the reader; its words and Study are under View
    // Vocabulary.
    await app.tap('Kanji', { settle: 1500 });
    await app.tap('View Vocabulary', { settle: 1500 });
    await app.tap('Study (');
    await app.text(/(^|\D)1 ?\/ ?5(\D|$)/);
    await app.shot('kanji-front');
    await app.tap('Show Answer');
    // The card's text is in its group's label; the readings are tags.
    const shown = (re) => app.page.getByText(re).or(app.page.getByLabel(re)).first();
    await shown(/Words with ./).waitFor();
    await app.button(/^On: /).waitFor();
    await app.button(/^Kun: /).waitFor();
    await app.shot('kanji-back');
    await app.tap('Back');
    if (await app.button('Leave').count()) await app.tap('Leave');
    await app.tap('Back');
    await app.tap('Back');

    // A word's zoom draws its kanji alone, each apart: 学生 as 学 生, and
    // すし (kanji 寿司 / 鮨) as 寿 司 and 鮨. The words are found by
    // searching the lesson's vocabulary, so the list needn't be scrolled.
    const zoom = async (lesson, search, word, drawn, shot) => {
      await app.tap(lesson, { settle: 1500 });
      await app.tap('View Vocabulary', { settle: 1500 });
      await app.tap('Search vocab');
      // Taps the field, left of its close button: its text box is Flutter's
      // hidden input, which Playwright doesn't count as visible.
      const close = await app.settled(app.button('Close search'));
      await app.page.touchscreen.tap(close.x - 60, close.y + close.height / 2);
      // Keys pressed before the field takes focus are lost (#491).
      const field = app.page.locator('input[data-semantics-role="text-field"]:focus');
      await field.waitFor({ state: 'attached' });
      await app.page.keyboard.type(search);
      expect(
        (await field.inputValue()) === search,
        `the search field shows "${await field.inputValue()}", not "${search}"`,
      );
      await app.page.waitForTimeout(700);
      // The word's zoom is a button, or a tappable group whose label goes
      // on with the rest of its entry.
      const name = new RegExp(String.raw`^Zoom characters\s+${word}(\s|$)`);
      const target = app.button(name).or(app.page.getByLabel(name)).first();
      await target.waitFor();
      await target.tap();
      await app.page.waitForTimeout(1000);
      for (const text of drawn) await app.text(text);
      await app.shot(shot);
      await app.tap('Close');
      await app.tap('Back');
      await app.tap('Back');
    };
    await zoom('Meeting people', 'student', '学生', ['学 生'], 'zoom-gakusei');
    await zoom('Eating out', 'sushi', 'すし', ['寿 司', '鮨'], 'zoom-sushi');
  },

  /// #474: Japanese, Simplified and Traditional Chinese and Korean are each
  /// drawn with their own shapes of the Han characters: the page loads each
  /// language's Noto font from Google Fonts, the demo's as it opens and an
  /// imported lesson's as it is added, and the zoom of 直骨角今 is drawn
  /// with each.
  async 'phone-han-fonts'(_, { newApp }) {
    const requested = new Set();
    const app = await newApp('phone', {
      setup: (context) =>
        context.on('request', (request) => {
          const url = new URL(request.url());
          if (url.host === 'fonts.googleapis.com' && url.pathname === '/css2') {
            requested.add(url.searchParams.get('family'));
          }
        }),
    });
    const languages = [
      ['ja', /Japanese/],
      ['zh-CN', /Mainland/],
      ['zh-TW', /Taiwan/],
      ['ko', /Korean/],
    ];
    await app.importLessons(
      languages.map(([language]) => ({
        name: `shapes-${language}.md`,
        text:
          `---\ntarget: ${language}\nmeaning: en\nvocabulary:\n  nouns:\n` +
          `    - target: 直骨角今\n      meaning: shapes\n---\n\n# Shapes ${language}\n`,
      })),
    );
    await app.page.waitForTimeout(2000);
    for (const font of ['Noto Sans JP', 'Noto Sans SC', 'Noto Sans TC', 'Noto Sans KR']) {
      expect(requested.has(font), `${font} was not loaded; loaded: ${[...requested].join(', ')}`);
    }
    for (const [language, name] of languages) {
      await app.tap('Language:');
      await app.tap(name, { role: 'menuitem', settle: 1500 });
      await app.tap(`Shapes ${language}`, { settle: 1500 });
      if (await app.button('View Vocabulary').count()) {
        await app.tap('View Vocabulary', { settle: 1500 });
      }
      const zoom = /^Zoom characters\s+直骨角今(\s|$)/;
      const target = app.button(zoom).or(app.page.getByLabel(zoom)).first();
      await target.waitFor();
      await target.tap();
      await app.page.waitForTimeout(1500);
      await app.shot(`zoom-${language}`);
      await app.tap('Close');
      await app.tap('Back');
      if (await app.button('Back').count()) await app.tap('Back');
    }
  },

  /// #421: in the reader, a spoiler is blurred until tapped.
  async 'phone-reader-spoiler'(app) {
    await app.tap('Greetings', { settle: 3000 });
    const frame = app.page.frameLocator('iframe').first();
    const spoiler = frame.locator('.spoiler, [class*=spoiler]').last();
    await spoiler.waitFor({ timeout: 15000 });
    await spoiler.scrollIntoViewIfNeeded();
    const filter = () => spoiler.evaluate((e) => getComputedStyle(e).filter);
    expect((await filter()).includes('blur'), `not blurred: ${await filter()}`);
    await app.shot('blurred');
    await spoiler.tap();
    await app.page.waitForTimeout(800);
    expect(!(await filter()).includes('blur'), `still blurred: ${await filter()}`);
    await app.shot('revealed');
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

  /// #432: the tab's favicon and the installed app's icons are the app's,
  /// and a maskable icon keeps its design inside the circle Android crops
  /// home-screen icons to.
  'phone-regroup': regroup,
  'fold-regroup': regroup,
  'fold-side-regroup': regroup,
  'desktop-regroup': regroup,
  'phone-split-undo': splitUndo,
  'fold-split-undo': splitUndo,
  'desktop-split-undo': splitUndo,
  'phone-split-update-chinese': splitUpdateChinese,
  'fold-split-update-chinese': splitUpdateChinese,
  'phone-split-update-japanese': splitUpdateJapanese,
  'fold-split-update-japanese': splitUpdateJapanese,
  'desktop-split-update-japanese': splitUpdateJapanese,
  'phone-split-update-kanji': splitUpdateKanji,
  'fold-split-update-kanji': splitUpdateKanji,
  'desktop-split-update-kanji': splitUpdateKanji,
  'desktop-split-update-chinese': splitUpdateChinese,
  'phone-import-preview': importPreview,
  'phone-dark-import-preview': importPreview,
  'fold-import-preview': importPreview,
  'fold-dark-import-preview': importPreview,
  'fold-side-import-preview': importPreview,
  'desktop-import-preview': importPreview,
  'desktop-dark-import-preview': importPreview,
  'phone-import-states': importOtherStates,
  'phone-dark-import-states': importOtherStates,
  'desktop-import-states': importOtherStates,
  'desktop-dark-import-states': importOtherStates,
  'phone-reading-cards': readingCards,
  'fold-reading-cards': readingCards,
  'fold-side-reading-cards': readingCards,
  'desktop-reading-cards': readingCards,
  'phone-dark-reading-cards': readingCards,
  'fold-dark-reading-cards': readingCards,
  'fold-side-dark-reading-cards': readingCards,
  'desktop-dark-reading-cards': readingCards,
  'phone-dark-reading-list': readingList,
  'phone-dark-reading-editor': readingEditor,
  'phone-reading-pinyin': readingPinyin,
  'fold-reading-pinyin': readingPinyin,
  'fold-side-reading-pinyin': readingPinyin,
  'desktop-reading-pinyin': readingPinyin,
  'phone-dark-reading-pinyin': readingPinyin,
  'fold-dark-reading-pinyin': readingPinyin,
  'fold-side-dark-reading-pinyin': readingPinyin,
  'desktop-dark-reading-pinyin': readingPinyin,
  'phone-reading-cantonese': readingCantonese,
  'desktop-reading-cantonese': readingCantonese,
  'phone-dark-reading-cantonese': readingCantonese,
  'desktop-dark-reading-cantonese': readingCantonese,
  'phone-reading-korean': readingKorean,
  'desktop-reading-korean': readingKorean,
  'phone-dark-reading-korean': readingKorean,
  'desktop-dark-reading-korean': readingKorean,
  'phone-reading-list': readingList,
  'fold-reading-list': readingList,
  'desktop-reading-list': readingList,
  'phone-reading-editor': readingEditor,
  'fold-reading-editor': readingEditor,
  'desktop-reading-editor': readingEditor,
  'phone-word-lessons': wordLessons,
  'fold-word-lessons': wordLessons,
  'fold-side-word-lessons': wordLessons,
  'desktop-word-lessons': wordLessons,
  'phone-lesson-text': lessonText,
  'fold-lesson-text': lessonText,
  'fold-side-lesson-text': lessonText,
  'desktop-lesson-text': lessonText,
  'phone-sentence-words': sentenceWords,
  'fold-sentence-words': sentenceWords,
  'fold-side-sentence-words': sentenceWords,
  'desktop-sentence-words': sentenceWords,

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

// ---------------------------------------------------------------- runner

const wanted = process.argv.slice(2);
const unknown = wanted.filter((name) => !(name in checks));
if (unknown.length) {
  console.error(`No such check: ${unknown.join(', ')}. Checks: ${Object.keys(checks).join(', ')}`);
  process.exit(2);
}
if (!fs.existsSync(path.join(root, 'index.html'))) {
  console.error(`No build in ${root}: run flutter build web first (see the top of this file).`);
  process.exit(2);
}
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });

const server = await serve();
const url = `http://127.0.0.1:${server.address().port}/`;
const browser = await chromium.launch(
  process.env.CHROME_PATH
    ? { executablePath: process.env.CHROME_PATH }
    : { channel: process.env.CHROME_CHANNEL ?? 'chrome' },
);
/// Checks that time the page run alone, so others don't slow it down: Find
/// duplicates' freeze limit, and fonts that must arrive before text shows.
const alone = new Set(['phone-no-tofu', 'desktop-find-duplicates']);
/// How many of the other checks run at once, each in its own browser
/// profile (#457).
const jobs = Math.max(1, Number(process.env.WEB_CHECK_JOBS ?? 3));

let failed = 0;
async function run(name, check) {
  const contexts = [];
  const errors = [];
  /// [setup] runs on the new context before the page opens: to route its
  /// requests, say.
  const newApp = async (kind, { setup } = {}) => {
    // A check named `<size>-dark-…` runs with the system in dark mode, which
    // the app follows.
    const context = await browser.newContext({
      ...profiles[kind],
      ...(name.includes('-dark-') ? { colorScheme: 'dark' } : {}),
    });
    contexts.push(context);
    await setup?.(context);
    context.setDefaultTimeout(10000);
    const page = await context.newPage();
    page.on('pageerror', (e) => errors.push(e.message));
    const app = new App(page, kind);
    app.check = name;
    await app.open(url);
    return app;
  };
  const started = Date.now();
  try {
    await check(await newApp(kindOf(name)), { newApp });
    expect(errors.length === 0, `uncaught errors:\n  ${errors.join('\n  ')}`);
    console.log(`PASS ${name} (${((Date.now() - started) / 1000).toFixed(1)} s)`);
  } catch (error) {
    failed++;
    console.log(`FAIL ${name}: ${error.message.split('\n').slice(0, 6).join('\n  ')}`);
    for (const context of contexts) {
      for (const page of context.pages()) {
        await page.screenshot({ path: path.join(out, `${name}-failed.png`) }).catch(() => {});
      }
    }
  } finally {
    for (const context of contexts) await context.close();
  }
}

const selected = Object.entries(checks).filter(
  ([name]) => !wanted.length || wanted.includes(name),
);
for (const [name, check] of selected.filter(([name]) => alone.has(name))) {
  await run(name, check);
}
const queue = selected.filter(([name]) => !alone.has(name));
await Promise.all(
  Array.from({ length: jobs }, async () => {
    for (let next = queue.shift(); next; next = queue.shift()) await run(...next);
  }),
);
await browser.close();
server.close();
console.log(
  failed ? `${failed} failed; screenshots in ${out}` : `All passed; screenshots in ${out}`,
);
process.exit(failed ? 1 : 0);
