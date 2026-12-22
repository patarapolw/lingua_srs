// Driving the demo in the browser: App opens it and taps, types, scrolls
// and screenshots; expect() fails a check; fill() types into a field.

import fs from 'node:fs';
import path from 'node:path';
import { out, profiles } from './profiles.mjs';

export class App {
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

  /// Scrolls the lesson list down to the lesson [title], and returns it. An
  /// imported lesson goes below the samples, and Flutter builds only the
  /// part of the list near the window, so on a phone it can be missing.
  async lesson(title) {
    const lesson = this.button(title);
    for (let i = 0; i < 20 && !(await lesson.isVisible()); i++) await this.scroll(300);
    await lesson.waitFor();
    return lesson;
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

export function expect(condition, message) {
  if (!condition) throw new Error(message);
}

/// Types [text] into the last textbox named [name], replacing what it has.
/// Keys pressed before the field takes focus are lost (#491), so this
/// retries until the field holds the text.
export async function fill(app, name, text) {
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
