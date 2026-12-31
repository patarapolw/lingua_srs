// The word editor (lib/views/vocab/vocab_edit_dialog.dart).

import { expect, fill } from '../../../support/app.mjs';
import { readingLesson } from '../../../support/lessons.mjs';
import { out } from '../../../support/profiles.mjs';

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

/// The lessons of [readingSystemsEditor]: a Mandarin word with its pinyin,
/// Jyutping and Zhuyin, and a Cantonese word with its Jyutping and pinyin
/// (#566).
const readingSystemLessons = {
  mandarin: {
    name: 'web-check-mandarin-readings.md',
    title: 'Web check Mandarin readings',
    word: '學生',
    text:
      '---\ntarget: zh-TW\nmeaning: en\nvocabulary:\n  nouns:\n' +
      '    - target: 學生\n      pinyin: xue2sheng5\n      jyutping: hok6 saang1\n' +
      '      zhuyin: ㄒㄩㄝˊ ㄕㄥ˙\n      simplified: 学生\n      meaning: blorpstudent\n' +
      '---\n\n# Web check Mandarin readings\n',
    search: 'blorpstudent',
    // Its last reading field, down to which the editor is scrolled.
    field: /^Zhuyin \(Bopomofo\)/,
    labels: [/^Pinyin/, /^Jyutping/, /^Zhuyin \(Bopomofo\)/],
  },
  cantonese: {
    name: 'web-check-cantonese-readings.md',
    title: 'Web check Cantonese readings',
    word: '老師',
    text:
      '---\ntarget: zh-HK\nmeaning: en\nvocabulary:\n  nouns:\n' +
      '    - target: 老師\n      jyutping: lou5 si1\n      pinyin: lao3shi1\n' +
      '      meaning: blorpteacher\n---\n\n# Web check Cantonese readings\n',
    search: 'blorpteacher',
    field: /^Pinyin/,
    labels: [/^Jyutping/, /^Pinyin/],
  },
  // A Mandarin word with only its pinyin: Jyutping and Zhuyin wait, empty,
  // in Other forms, which is opened.
  'mandarin-empty': {
    name: 'web-check-mandarin-pinyin.md',
    title: 'Web check Mandarin pinyin',
    word: '老師',
    text:
      '---\ntarget: zh-TW\nmeaning: en\nvocabulary:\n  nouns:\n' +
      '    - target: 老師\n      pinyin: lao3shi1\n      meaning: blorpteacher\n' +
      '---\n\n# Web check Mandarin pinyin\n',
    search: 'blorpteacher',
    field: /^Other forms/,
    folded: /Jyutping, Zhuyin/,
    labels: [/^Pinyin/],
    opened: [/^Jyutping/, /^Zhuyin \(Bopomofo\)/],
  },
};

/// #566: the word editor labels a reading by its system: a Mandarin word's
/// Pinyin, with its Jyutping and Zhuyin (Bopomofo) below; a Cantonese word's
/// Jyutping, with its Pinyin below, and Other forms naming the empty ones.
/// Screenshots the reading fields and fails if one is missing or anything
/// reaches past the window's edge.
function readingSystemsEditor(kind) {
  return async (app) => {
    const lesson = readingSystemLessons[kind];
    await app.importLessons([lesson]);
    await app.button(lesson.title).waitFor();
    await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
    await app.page.getByRole('textbox', { name: 'Search words or meanings' }).focus();
    await app.page.waitForTimeout(300);
    await app.page.keyboard.type(lesson.search);
    await app.page.waitForTimeout(700);
    const row = app.page.getByRole('button', { name: new RegExp(lesson.word) });
    if (app.touch && (await row.count())) {
      await row.first().tap();
    } else {
      await app.page.getByLabel(new RegExp(lesson.word)).first().click();
    }
    await app.page.waitForTimeout(1200);
    const inView = async (pattern) =>
      app.page.evaluate((source) => {
        const re = new RegExp(source);
        const height = window.innerHeight;
        return [...document.querySelectorAll('flt-semantics, input, textarea')].some((e) => {
          const r = e.getBoundingClientRect();
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return re.test(label.trim()) && r.height > 0 && r.top >= 0 && r.bottom <= height;
        });
      }, pattern.source);
    // Down until the last reading field is in view, as little as that
    // takes, so the reading above it stays in view too.
    for (let i = 0; i < 60 && !(await inView(lesson.field)); i++) await app.scroll(40);
    expect(await inView(lesson.field), `not shown: ${lesson.field}`);
    await app.scroll(40);
    await app.shot('fields');
    const cut = await app.overflowing();
    const hasField = async (label) =>
      (await app.page.getByRole('textbox', { name: label }).count()) > 0;
    for (const label of lesson.labels) expect(await hasField(label), `no field ${label}`);
    if (lesson.folded) {
      // The empty readings are named in Other forms, folded, and shown once
      // it is opened.
      expect(await inView(lesson.folded), `Other forms doesn't name ${lesson.folded}`);
      for (const label of lesson.opened) expect(!(await hasField(label)), `${label} not folded`);
      await app.tap(/^Other forms/, { settle: 900 });
      await app.scroll(200);
      await app.shot('other-forms');
      cut.push(...(await app.overflowing()));
      for (const label of lesson.opened) expect(await hasField(label), `no field ${label}`);
    }
    expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
  };
}

/// Deleting a word, from the word editor and (with a mouse) the Vocab Pool,
/// and a lesson offers to remove the sentences only it used, ticked.
/// Screenshots each dialog and fails if its box is missing or unticked, or
/// anything reaches past the window's edge.
async function deleteWithSentences(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([readingLesson]);
  const cut = [];
  const dialog = async (owner, shot) => {
    const box = app.button(new RegExp(`sentences? used only by ${owner}`), { role: 'checkbox' });
    await box.waitFor();
    expect(await box.isChecked(), `the sentence box for ${owner} is not ticked`);
    await app.shot(shot);
    cut.push(...(await app.overflowing()));
    await app.tap('Cancel', { exact: true });
  };
  // The imported lesson is the list's last, and so is its menu.
  for (let i = 0; i < 6; i++) await app.scroll(400);
  await app.page.getByRole('button', { name: 'Show menu' }).last().click();
  await app.page.waitForTimeout(700);
  await app.tap(/^Delete Lesson/, { role: 'menuitem' });
  await dialog('this lesson', 'lesson');
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  await app.page.getByRole('textbox', { name: 'Search words or meanings' }).focus();
  await app.page.waitForTimeout(300);
  await app.page.keyboard.type('to eat');
  await app.page.waitForTimeout(700);
  const poolMenu = app.button('More', { exact: true });
  if (await poolMenu.count()) {
    await app.tap('More', { exact: true });
    await app.tap(/^Delete/, { role: 'menuitem' });
    await dialog('this word', 'pool');
  }
  const row = app.page.getByRole('button', { name: /食べる/ });
  if (app.touch && (await row.count())) {
    await row.first().tap();
  } else {
    await app.page.getByLabel(/食べる/).first().click();
  }
  await app.page.waitForTimeout(1200);
  await app.tap('More word actions');
  await app.tap(/^Delete/, { role: 'menuitem' });
  await dialog('this word', 'word');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A word per language for characterCard, with the character to pick and what
/// the words say of it. In Chinese and Korean, its other character has a card.
const characterLessons = {
  japanese: {
    language: /Japanese/,
    text:
      '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n    - target: 書く\n' +
      '      reading: かく\n      meaning: blorp to write\n---\n\n# Web check characters\n',
    word: '書く',
    action: 'Add kanji card',
    pick: /か\.く/,
    field: "Kun'yomi",
  },
  mandarin: {
    language: /Mandarin|Chinese/,
    text:
      '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  nouns:\n    - target: 银行\n' +
      '      pinyin: yínháng\n      traditional: 銀行\n      meaning: blorp bank\n' +
      '    - target: 行人\n      pinyin: xíngrén\n      meaning: pedestrian\n' +
      '  hanzi:\n    - target: 银\n      pinyin: yín\n      meaning: silver\n' +
      '---\n\n# Web check characters\n',
    word: '银行',
    action: 'Add character card',
    pick: /háng \/ xíng/,
    field: 'Pinyin',
  },
  korean: {
    language: /Korean/,
    text:
      '---\ntarget: ko\nmeaning: en\nvocabulary:\n  nouns:\n    - target: 학교\n' +
      '      hanja: 學校\n      meaning: blorp school\n' +
      '  hanja:\n    - target: 校\n      reading: 교\n      meaning: school\n' +
      '---\n\n# Web check characters\n',
    word: '학교',
    action: 'Add Hanja card',
    pick: /학/,
    field: 'Reading',
  },
};

/// *Add kanji card…* from a word's ⋮ menu, with AI off: the menu, the list
/// of its characters and the new card. Fails if the character isn't filled
/// in, or anything reaches past the window's edge.
function characterCard(kind) {
  return async (app) => {
    const lesson = characterLessons[kind];
    await app.tap('Language:');
    await app.tap(lesson.language, { role: 'menuitem', settle: 1500 });
    await app.importLessons([{ name: 'web-check-characters.md', text: lesson.text }]);
    await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
    await app.page.getByRole('textbox', { name: 'Search words or meanings' }).focus();
    await app.page.waitForTimeout(300);
    await app.page.keyboard.type('blorp');
    await app.page.waitForTimeout(700);
    const row = app.page.getByRole('button', { name: new RegExp(lesson.word) });
    if (app.touch && (await row.count())) await row.first().tap();
    else await app.page.getByLabel(new RegExp(lesson.word)).first().click();
    await app.page.waitForTimeout(1200);
    await app.tap('More word actions', { settle: 700 });
    await app.shot('menu');
    const cut = await app.overflowing();
    await app.tap(new RegExp(lesson.action), { role: 'menuitem', settle: 900 });
    await app.shot('characters');
    cut.push(...(await app.overflowing()));
    await app.tap(lesson.pick, { settle: 1500 });
    await app.shot('new-card');
    cut.push(...(await app.overflowing()));
    const field = app.page.getByRole('textbox', { name: lesson.field });
    expect((await field.count()) > 0, `no field ${lesson.field}`);
    expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
  };
}

export const checks = {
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

  'phone-dark-reading-editor': readingEditor,
  'phone-reading-editor': readingEditor,
  'fold-reading-editor': readingEditor,
  'desktop-reading-editor': readingEditor,
  // Every size, light and dark, for both languages (#566).
  ...Object.fromEntries(
    ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
      ['', 'dark-'].flatMap((dark) =>
        ['mandarin', 'cantonese', 'mandarin-empty'].map((kind) => [
          `${size}-${dark}reading-systems-${kind}`,
          readingSystemsEditor(kind),
        ]),
      ),
    ),
  ),
  ...Object.fromEntries(
    ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
      ['', 'dark-'].map((dark) => [`${size}-${dark}delete-with-sentences`, deleteWithSentences]),
    ),
  ),
  ...Object.fromEntries(
    ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
      ['', 'dark-'].flatMap((dark) =>
        Object.keys(characterLessons).map((kind) => [
          `${size}-${dark}character-card-${kind}`,
          characterCard(kind),
        ]),
      ),
    ),
  ),
  'phone-word-lessons': wordLessons,
  'fold-word-lessons': wordLessons,
  'fold-side-word-lessons': wordLessons,
  'desktop-word-lessons': wordLessons,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
