// The screenshots of the README and the website (docs/images/), taken from
// the sample lessons (docs/website.md, Screenshots).

import fs from 'node:fs';
import path from 'node:path';
import { expect } from '../../support/app.mjs';
import { out, repo, root } from '../../support/profiles.mjs';

/// Saves the screen as `build/web_checks/docs/<size>-<name>.png`, the name
/// it has in docs/images/.
async function save(app, name) {
  const dir = path.join(out, 'docs');
  fs.mkdirSync(dir, { recursive: true });
  // What is under the pointer is highlighted, and may show its tooltip.
  await app.page.mouse.move(0, 0);
  await app.page.waitForTimeout(1500);
  const windows = app.kind === 'windows';
  const file = path.join(dir, `${windows ? 'desktop' : app.kind}-${name}.png`);
  const png = await app.page.screenshot(windows ? {} : { path: file });
  if (windows) await windowsFrame(app, png, file);
}

/// Saves [png] under a drawn title bar like that of Windows 11 in dark
/// mode, since the web demo has no window of its own.
async function windowsFrame(app, png, file) {
  const { width, height } = app.page.viewportSize();
  const icon = fs.readFileSync(path.join(repo, 'web/icons/Icon-192.png')).toString('base64');
  const button = (shape) =>
    `<svg width="46" height="32" fill="none" stroke="#fff"><path d="${shape}"/></svg>`;
  const page = await app.page.context().newPage();
  await page.setViewportSize({ width, height: height + 32 });
  await page.setContent(
    `<style>body{margin:0}div{display:flex;align-items:center;height:32px;background:#202020;
      color:#fff;font:12px "Segoe UI",Selawik,"Open Sans",Roboto,sans-serif}
      div img{width:16px;margin:0 8px 0 10px}span{flex:1}body>img{display:block;width:100%}</style>
    <div><img src="data:image/png;base64,${icon}"><span>LinguaSRS</span>
      ${button('M18 16.5h10')}${button('M18.5 11.5h9v9h-9z')}${button('M18 11l10 10M28 11l-10 10')}
    </div><img src="data:image/png;base64,${png.toString('base64')}">`,
  );
  await page.screenshot({ path: file });
  await page.close();
}

/// Has the Windows window's page say that it runs on Windows. Flutter reads
/// this rather than the user agent.
const onWindows = (context) =>
  context.addInitScript(() => {
    Object.defineProperty(Navigator.prototype, 'platform', { get: () => 'Win32' });
  });

/// Closes the web demo's link to the app, which the app itself doesn't
/// have, and shows the samples of [language]: Japanese, whose words fill in
/// the most fields, unless another is asked for.
async function start(app, language = /Japanese/) {
  await app.button('Get the app for Android or Windows').waitFor();
  await app.tap('Close', { exact: true });
  expect(
    (await app.button('Get the app for Android or Windows').count()) === 0,
    "the web demo's link to the app is still shown",
  );
  if (language.test('Korean')) return; // Shown first.
  await app.tap('Language:');
  await app.tap(language, { role: 'menuitem', settle: 2500 });
}

const labels = (app) =>
  app.page.evaluate(() =>
    [...document.querySelectorAll('flt-semantics')]
      .filter((e) => e.getBoundingClientRect().height > 0)
      .map((e) => e.getAttribute('aria-label') ?? e.textContent ?? '')
      .join('\n'),
  );

/// Presses the study keys until a card's front matches [wanted].
async function reviewTo(app, wanted) {
  for (let i = 0; i < 10; i++) {
    await app.page.waitForTimeout(900);
    if (wanted.test(await labels(app))) return;
    await app.tap(/^Show Answer/);
    await app.page.keyboard.press('Digit3');
  }
  expect(false, `no card in the review matches ${wanted}`);
}

/// The Study button of the lesson [title]: the one nearest it.
async function studyLesson(app, title) {
  const { y } = await (await app.lesson(title)).boundingBox();
  const all = await app.page.getByRole('button', { name: 'Study', exact: true }).all();
  const away = await Promise.all(
    all.map(async (e) => Math.abs(((await e.boundingBox())?.y ?? Infinity) - y)),
  );
  const study = all[away.indexOf(Math.min(...away))];
  if (app.touch) await study.tap();
  else await study.click();
}

async function openWord(app, word) {
  await app.tap(/^Vocab/, { role: 'tab', settle: 1000 });
  const name = new RegExp(`^${word}`);
  const row = app.button(name).or(app.page.getByLabel(name)).first();
  for (let i = 0; i < 20 && !(await row.isVisible()); i++) await app.scroll(250);
  if (app.touch) await row.tap();
  else await row.click();
  await app.page.waitForTimeout(1200);
}

/// A made-up history for Study activity: 40 weeks of reviews in the backup
/// [file], and its Japanese cards partly learned. The dates count back from
/// today, and the numbers are the same each time.
function addHistory(file) {
  const backup = JSON.parse(fs.readFileSync(file, 'utf8'));
  const { preferences } = backup;
  let seed = 7;
  const next = (n) => (seed = (seed * 48271) % 2147483647) % n;
  const at = (days, hour = 9) => {
    const date = new Date();
    date.setDate(date.getDate() + days);
    date.setHours(hour, 0, 0, 0);
    return date;
  };
  const key = (date) =>
    [date.getFullYear(), date.getMonth() + 1, date.getDate()]
      .map((n) => String(n).padStart(2, '0'))
      .join('-');
  const counts = {}, ratings = {}, fresh = {}, japanese = {};
  for (let ago = 280; ago >= 0; ago--) {
    // No day missed in the last 12, for the streak.
    if (ago > 12 && next(6) === 0) continue;
    const count = 15 + next(70);
    const again = Math.round(count * (0.1 + next(12) / 100));
    const hard = next(5);
    const easy = next(8);
    const day = key(at(-ago));
    counts[day] = count;
    ratings[day] = { again, hard, good: count - again - hard - easy, easy };
    fresh[day] = 2 + next(8);
    japanese[day] = { count, ratings: ratings[day], newCards: fresh[day] };
  }
  preferences.lingua_srs_daily_review_counts = JSON.stringify(counts);
  preferences.lingua_srs_daily_rating_counts = JSON.stringify(ratings);
  preferences.lingua_srs_daily_new_card_counts = JSON.stringify(fresh);
  preferences.lingua_srs_language_activity = JSON.stringify({ days: { ja: japanese }, reviews: {} });
  fs.writeFileSync(file, JSON.stringify(backup));
}

async function pages(_, { newApp }) {
  const app = await newApp('phone');
  await start(app);
  await save(app, 'lessons');

  await app.tap(/^Vocab/, { role: 'tab', settle: 1000 });
  await save(app, 'vocab-pool');
  await app.tap(/^Sentence/, { role: 'tab', settle: 1000 });
  await save(app, 'sentences');
  await openWord(app, '食べる');
  // Down to the card switches, which docs/features/cards.md describes: a
  // label near the middle of the screen has them all around it.
  const switches = app.page.getByText(/EN ➔ JA/).or(app.page.getByLabel(/EN ➔ JA/)).first();
  const { height } = app.page.viewportSize();
  const shown = async () => {
    const box = (await switches.count()) ? await switches.boundingBox() : null;
    return box !== null && box.y > 0 && box.y + box.height < height * 0.6;
  };
  for (let i = 0; i < 30 && !(await shown()); i++) await app.scroll(100);
  expect(await shown(), "the word editor's card switches are not shown");
  await save(app, 'word-editor');
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1500 });
  await save(app, 'ai-chat');
}

async function review(_, { newApp }) {
  const study = await newApp('phone');
  await start(study);
  await studyLesson(study, 'Eating out');
  await reviewTo(study, /EN ➔ JA/);
  await save(study, 'review-front');
  await study.tap(/^Show Answer/);
  await save(study, 'review-back');
}

/// The back of a reading card of [kind], answered right.
const readingCard = (kind, name) => async (_, { newApp }) => {
  const reading = await newApp('phone');
  await start(reading);
  await studyLesson(reading, 'Reading kanji');
  await reviewTo(reading, new RegExp(`➔ ${kind}`));
  const typed = {
    日本: 'nihon', 今日: 'kyou', 電車: 'densha', 駅: 'eki', 読む: 'yomu', 直す: 'naosu', 'to read': 'yomu',
    日: 'jitsu', 'day, sun': 'jitsu',
  };
  const front = (await labels(reading)).split('\n');
  const answer = typed[Object.keys(typed).find((word) => front.includes(word))];
  expect(answer, `an unexpected reading card:\n${front.join('\n')}`);
  await reading.page.getByRole('textbox').last().tap();
  await reading.page.waitForTimeout(300);
  await reading.page.keyboard.type(answer);
  await reading.page.waitForTimeout(400);
  await reading.page.keyboard.press('Enter');
  for (let i = 0; i < 20 && !/Right/.test(await labels(reading)); i++) {
    await reading.page.waitForTimeout(250);
  }
  expect(/Right/.test(await labels(reading)), `"${answer}" was not marked right`);
  await save(reading, name);
};

/// The back of a kanji's card, and the kanji of a word in kana zoomed in.
async function kanji(_, { newApp }) {
  const app = await newApp('phone');
  await start(app);
  await studyLesson(app, 'Kanji');
  // 食, since the samples have words written with it.
  await reviewTo(app, /^食$/m);
  await app.tap(/^Show Answer/);
  await app.button(/^Kun: /).waitFor();
  await save(app, 'kanji-card');

  const zoom = await newApp('phone');
  await start(zoom);
  await zoom.tap('Eating out', { settle: 1500 });
  await zoom.tap('View Vocabulary', { settle: 1500 });
  const name = /^Zoom characters\s+すし(\s|$)/;
  const word = zoom.button(name).or(zoom.page.getByLabel(name)).first();
  const { height } = zoom.page.viewportSize();
  const shown = async () => {
    const box = (await word.count()) ? await word.boundingBox() : null;
    return box !== null && box.y > 150 && box.y + box.height < height;
  };
  for (let i = 0; i < 30 && !(await shown()); i++) await zoom.scroll(150);
  await word.tap();
  await zoom.text('寿 司');
  await save(zoom, 'kanji-zoom');
}

/// Picking tags in JMdict: the real one, which must be in the build.
async function dictionary(_, { newApp }) {
  expect(
    fs.existsSync(path.join(root, 'dictionaries', 'jmdict-2.json')),
    'no JMdict in the build: run tool/jmdict/fetch.sh build/web/dictionaries',
  );
  const app = await newApp('phone');
  await start(app);
  await app.tap('Add Lessons');
  await app.tap('Import from', { settle: 800 });
  await app.tap('JMdict', { exact: true, settle: 1000 });
  await app.tap(/^Download \(/, { settle: 0 });
  await app.button('Update').waitFor({ timeout: 60000 });
  // The tags' search box, well inside the window.
  const search = app.page.getByRole('textbox').first();
  const { height } = app.page.viewportSize();
  for (let i = 0; i < 10; i++) {
    const box = await search.boundingBox();
    if (box && box.y > 0 && box.y < height * 0.4) break;
    await app.scroll(100);
  }
  const box = await app.settled(search);
  await app.page.touchscreen.tap(box.x + 60, box.y + box.height / 2);
  await app.page.waitForTimeout(500);
  await app.page.keyboard.type('food');
  await app.page.waitForTimeout(1000);
  await app.tap(/^food, cooking/, { role: 'checkbox' });
  await save(app, 'dictionary-tags');
}

/// Two new words, and one that the samples have.
const schoolLesson = `---
target: ja
meaning: en
vocabulary:
  nouns:
    - target: 図書館
      reading: としょかん
      meaning: library
      examples:
        - target: "**図書館**で勉強します。"
          meaning: "I study at the **library**."
    - target: 本
      reading: ほん
      meaning: book
      examples:
        - target: "この**本**は面白いです。"
          meaning: "This **book** is interesting."
  verbs:
    - target: 読む
      reading: よむ
      meaning: to read
---

# At school
`;

/// The lesson of docs/getting-started.md, so that its pictures match it.
async function addLessons(_, { newApp }) {
  const adding = await newApp('phone');
  await start(adding, /Korean/);
  const guide = fs.readFileSync(path.join(repo, 'docs/getting-started.md'), 'utf8');
  const lesson = guide.match(/```markdown\n([\s\S]*?)```/)[1].replace(/^ {3}/gm, '');
  await adding.tap('Add Lessons');
  // Tapped by its place on this size of phone: the lesson name's text box is
  // hidden, and its label isn't in the semantics.
  await adding.page.touchscreen.tap(100, 235);
  const field = adding.page.locator('input[data-semantics-role="text-field"]:focus');
  await field.waitFor({ state: 'attached' });
  await adding.page.keyboard.type('Unit 1::At school');
  expect((await field.inputValue()) === 'Unit 1::At school', 'the lesson name was not typed');
  const opener = adding.button('Tap to write Markdown');
  const at = await opener.boundingBox();
  await adding.tap('Tap to write Markdown');
  await adding.page.touchscreen.tap(at.x + 40, at.y + 40);
  await adding.page.waitForTimeout(300);
  await adding.page.keyboard.insertText(lesson);
  await adding.page.waitForTimeout(1500);
  await save(adding, 'add-lessons');

  // Words of each kind for the Words tab: 読む is in the samples.
  await adding.page.touchscreen.tap(at.x + 40, at.y + 40);
  await adding.page.keyboard.press('Control+A');
  await adding.page.keyboard.insertText(schoolLesson);
  await adding.page.waitForTimeout(1500);
  await adding.tap('Words', { role: 'tab', exact: true, settle: 1000 });
  await save(adding, 'add-lessons-words');
}

async function activity(_, { newApp }) {
  const app = await newApp('phone');
  await start(app);
  await app.tap('Settings');
  for (let i = 0; i < 2; i++) await app.scroll(500);
  const [download] = await Promise.all([
    app.page.waitForEvent('download'),
    app.tap('Back up'),
  ]);
  const backup = path.join(out, 'docs-history.json');
  await download.saveAs(backup);
  addHistory(backup);
  await app.tap('Back');
  await app.restore(backup);
  // Its message would cover the bottom of the screen.
  await app.page.getByText('Backup restored.').first().waitFor({ state: 'detached' });
  await app.tap('More options');
  await app.tap('Study activity', { role: 'menuitem', settle: 1500 });
  await save(app, 'study-activity');
}

async function windows(_, { newApp }) {
  const app = await newApp('windows', { setup: onWindows });
  await start(app);
  await save(app, 'lessons');
  await app.tap(/^Vocab/, { role: 'tab', settle: 1000 });
  await save(app, 'vocab-pool');
  await app.tap(/^Sentence/, { role: 'tab', settle: 1000 });
  await save(app, 'sentences');
  await app.tap(/^Lessons/, { role: 'tab', settle: 1000 });
  await studyLesson(app, 'Eating out');
  await reviewTo(app, /EN ➔ JA/);
  await app.tap(/^Show Answer/);
  await save(app, 'review');
}

export const checks = {
  'phone-docs-pages': pages,
  'phone-docs-review': review,
  'phone-docs-reading-card': readingCard('Reading', 'reading-card'),
  'phone-docs-onyomi-card': readingCard("On'yomi", 'onyomi-card'),
  'phone-docs-kanji': kanji,
  'phone-docs-dictionary': dictionary,
  'phone-docs-add-lessons': addLessons,
  'phone-docs-activity': activity,
  // Dark, so that the README shows both themes, as the window's frame is.
  'windows-dark-docs': windows,
};

/// None in CI: these only take the screenshots.
export const ci = [];
