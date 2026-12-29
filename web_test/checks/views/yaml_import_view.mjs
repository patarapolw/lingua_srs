// The import screen (lib/views/yaml_import_view.dart).

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { expect, fill } from '../../support/app.mjs';
import { profiles, root } from '../../support/profiles.mjs';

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

/// The Language field over the lesson name, on the language shown, then its
/// menu, then Mandarin picked, which has Import from beside it
/// with a Pleco export in it. Screenshots each, and fails if one never
/// shows or anything reaches past the window's edge.
async function importLanguage(app) {
  await app.tap('Add Lessons');
  await app.shot('language');
  const cut = await app.overflowing();
  await app.tap(/^Language/, { settle: 800 });
  await app.shot('language-menu');
  cut.push(...(await app.overflowing()));
  // The menu is taller than a phone: its end, then back to the top.
  const { height } = app.page.viewportSize();
  const ratio = profiles[app.kind].deviceScaleFactor ?? 1;
  const scrollMenu = async (dy) => {
    await app.page.mouse.move(120, height / 2);
    await app.page.mouse.wheel(0, dy * ratio * ratio);
    await app.page.waitForTimeout(500);
  };
  await scrollMenu(1000);
  await app.button('Other languages', { role: 'menuitem' }).waitFor();
  await app.shot('language-menu-end');
  cut.push(...(await app.overflowing()));
  await scrollMenu(-1000);
  await app.tap('Mandarin Chinese (Taiwan)', { role: 'menuitem', settle: 800 });
  await app.button('Import from').waitFor();
  await app.shot('mandarin');
  cut.push(...(await app.overflowing()));
  await app.tap('Import from', { settle: 800 });
    await app.button('Pleco flashcards (Traditional, .txt)').waitFor();
    await app.button('Pleco flashcards with progress (Traditional, .xml)').waitFor();
  await app.shot('import-from');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A Pleco export picked with Cantonese as the language: the note that says
/// how many cards have no Cantonese reading, over the lesson of those that
/// do, and the message when none does. Screenshots both, and fails if one
/// never shows or anything reaches past the window's edge.
async function plecoCantonese(app, none) {
  const narrow = app.page.viewportSize().width < 700;
  await app.tap('Add Lessons');
  await app.tap(/^Language/, { settle: 800 });
  await app.tap('Cantonese', { role: 'menuitem', settle: 800 });
  await app.button('Import from').waitFor();
  const without = '老师[老師]\tlao3shi1\tnoun made-up\n朋友[朋友]\tpeng2you5\tnoun made-up\n';
  const text = `${none ? '' : '学校[學校]\txue2xiao4{hok6 haau6}\tnoun made-up\n'}${without}`;
  const [chooser] = await Promise.all([
    app.page.waitForEvent('filechooser'),
    app.tap(narrow ? 'Import Markdown, YAML' : 'Files'),
  ]);
  await chooser.setFiles([
    { name: 'flash.txt', mimeType: 'text/plain', buffer: Buffer.from(text) },
  ]);
  await app.page.waitForTimeout(1500);
  // The message for none can be selected, so the browser gets no text for it.
  if (!none) await app.text('2 cards have no Cantonese reading');
  await app.shot(none ? 'cantonese-none' : 'cantonese-left-out');
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A typed lesson with a verb that has no sentence, whose card is previewed
/// as the import leaves it: word to meaning, not the cloze card. Then a
/// picked dictionary export (Pleco's text, the one a file can be) with words
/// it has no meaning for: the note naming them, and the count on the
/// lesson's line. Screenshots both, and fails if one never shows or
/// anything reaches past the window's edge.
async function dictionaryRules(app) {
  const narrow = app.page.viewportSize().width < 700;
  await app.tap('Add Lessons');
  const opener = app.button('Tap to write Markdown');
  const at = await opener.boundingBox();
  await app.tap('Tap to write Markdown');
  if (app.touch) await app.page.touchscreen.tap(at.x + 40, at.y + 40);
  else await app.page.mouse.click(at.x + 40, at.y + 40);
  await app.page.waitForTimeout(300);
  // Words no sample has, nor any sample's sentence.
  await app.page.keyboard.insertText(
    '---\ntarget: ja\nmeaning: en\nvocabulary:\n  verbs:\n' +
      '    - target: 羽ばたく\n      reading: はばたく\n      meaning: to flap wings\n' +
      '    - target: 囁く\n      reading: ささやく\n      meaning: to whisper\n' +
      '      examples:\n        - target: "耳元で**囁いた**。"\n' +
      '          meaning: "She **whispered** in my ear."\n' +
      '---\n# Cards\n',
  );
  await app.page.waitForTimeout(1500);
  if (narrow) await app.tap('Words', { role: 'tab', exact: true, settle: 1000 });
  await app.text('Card: JA ➔ EN');
  await app.text('Card: EN ➔ JA');
  await app.shot('cards');
  const cut = await app.overflowing();

  const [chooser] = await Promise.all([
    app.page.waitForEvent('filechooser'),
    app.tap(narrow ? 'Import Markdown, YAML' : 'Files'),
  ]);
  await chooser.setFiles([
    {
      name: 'flash.txt',
      mimeType: 'text/plain',
      buffer: Buffer.from(
        '// Verbs\n采取[採取]\tcai3qu3\tverb adopt; take\n' +
          '畅谈[暢談]\tchang4tan2\t\n孕育[孕育]\tyun4yu4\t\n',
      ),
    },
  ]);
  await app.page.waitForTimeout(1500);
  // The note can be selected, so the browser gets no text for it: its words
  // are checked in test/views/yaml_import_view/screen_test.dart.
  await app.page.getByLabel(/2 without a meaning/).first().waitFor();
  await app.shot('note');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// Offers a JMdict of a few words, one of them (はし) three words written
/// alike.
async function offerWords(app) {
  const tags = [['any-verb', 'partOfSpeech', 'verb (any)'], ['v1', 'partOfSpeech', 'Ichidan verb'], ['n', 'partOfSpeech', 'noun'], ['uk', 'usage', 'usually written in kana']];
  const words = [
    [1, '食べる', 'たべる', 25, [[0, 1], 'to eat', [101, '食べた', '昨日、寿司を食べた。', 'I ate sushi yesterday.']], [[0, 1], 'to live on (e.g. a salary); to live off; to subsist on']],
    [2, '寿司', 'すし', 35, [[2, 3], 'sushi']],
    [3, '橋', 'はし', 5, [[2], 'bridge']],
    [4, '箸', 'はし', 19, [[2], 'chopsticks']],
    [5, '端', 'はし', 20, [[2], 'end (e.g. of street)', 'tip', 'point', 'edge', 'margin'], [[2], 'beginning']],
  ];
  const file = zlib.gzipSync(
    [{ format: 2, date: '2026-12-24', entries: words.length, tags }, words].map((line) => JSON.stringify(line)).join('\n'),
  );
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

/// Words listed without a meaning: the placeholder that shows one, the
/// banner offering JMdict, the words it fills in and the one skipped, the
/// list of a word's meanings and another picked; then a file with such
/// words, and a Dutch lesson, which has no dictionary. Screenshots each,
/// and fails if one never shows or anything reaches past the window's edge.
async function dictionaryFill(app) {
  await offerWords(app);
  const narrow = app.page.viewportSize().width < 700;
  const cut = [];
  const shot = async (name) => {
    await app.page.waitForTimeout(500);
    await app.shot(name);
    cut.push(...(await app.overflowing()));
  };
  // Beside its scrolling list of words, the banner's text is a label.
  const says = (text) =>
    app.page.getByLabel(text).or(app.page.getByText(text)).first().waitFor({ timeout: 10000 });
  await app.tap('Add Lessons');
  await app.tap(/^Language/, { settle: 800 });
  await app.tap(/^Japanese/, { role: 'menuitem', settle: 800 });
  await shot('placeholder');
  const opener = app.button('Tap to write Markdown');
  const at = await opener.boundingBox();
  const type = async (text) => {
    if (app.touch) await app.page.touchscreen.tap(at.x + 40, at.y + 40);
    else await app.page.mouse.click(at.x + 40, at.y + 40);
    await app.page.waitForTimeout(500);
    await app.page.keyboard.press('Control+A');
    await app.page.keyboard.insertText(text);
    await app.page.waitForTimeout(1500);
    if (narrow) await app.tap('Words', { role: 'tab', exact: true, settle: 1000 });
  };
  await app.tap('Tap to write Markdown');
  const lesson = '# 食事\n\n## Vocabulary\n\n- はし\n- 食べる\n- すし\n- 食事する\n- 水 - water\n';
  await type(lesson);
  await app.button(/^Download JMdict \(/).waitFor();
  await shot('offered');
  await app.tap(/^Download JMdict/, { settle: 0 });
  await says(/3 words were filled in from JMdict/);
  await shot('filled');
  await app.tap('Change meaning (1 of 4)', { settle: 800 });
  await app.text('Meaning of はし');
  await shot('meanings');
  await app.tap(/chopsticks/, { settle: 1500 });
  await app.button('Change meaning (2 of 4)').waitFor();
  await shot('changed');

  if (narrow) await app.tap('Editor', { role: 'tab', exact: true, settle: 1000 });
  await type('---\ntarget: nl\nvocabulary:\n  nouns:\n    - kat\n    - target: hond\n      meaning: dog\n---\n# Dieren\n');
  await says(/no dictionary of Dutch/);
  await shot('no-dictionary');

  const [chooser] = await Promise.all([
    app.page.waitForEvent('filechooser'),
    app.tap(narrow ? 'Import Markdown, YAML' : 'Files'),
  ]);
  await chooser.setFiles([{ name: 'meal.md', mimeType: 'text/markdown', buffer: Buffer.from(lesson) }]);
  await says(/likeliest meaning was taken/);
  await shot('files');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// Offers a few made-up words of Wiktionary in each of [names] the build has
/// no real file for (tool/wiktionary/fetch.sh puts them there).
async function offerWiktionary(app, names) {
  for (const name of names) {
    // WiktionaryHeader.format is in the name.
    const file = `wiktionary-${name}-1`;
    if (fs.existsSync(path.join(root, 'dictionaries', `${file}.json`))) continue;
    const date = '2026-10-30';
    const tags = [
      ['example:any', 'example', 'with an example sentence'],
      ['partOfSpeech:phrase', 'partOfSpeech', 'phrase'],
      ['subject:Foods', 'subject', 'Foods'],
      ['region:Cantonese', 'region', 'marked Cantonese'],
    ];
    const words = Array.from({ length: 40 }, (_, i) => [
      `word${i}`, '', '', '', 4,
      [[0, 1, 2, 3], `food ${i}`, '', `word${i} m`, '', [`a **word${i}**`, '', '', `a food ${i}`]],
    ]);
    // WiktionaryHeader.format.
    const lines = [{ format: 1, date, entries: words.length, tags }, words];
    const body = zlib.gzipSync(lines.map((line) => JSON.stringify(line)).join('\n'));
    await app.page.route(`**/dictionaries/${file}.jsonl.gz`, (route) =>
      route.fulfill({ body, contentType: 'application/gzip' }));
    await app.page.route(`**/dictionaries/${file}.json`, (route) =>
      route.fulfill({
        json: {
          format: 1,
          date,
          bytes: body.length,
          sha256: crypto.createHash('sha256').update(body).digest('hex'),
        },
      }));
  }
}

/// Wiktionary's page (lib/services/dictionary/wiktionary/) for Spanish,
/// Russian, whose words show their stress, and Cantonese, which has a tag
/// of its own: from Import from to the lessons made. Screenshots each step,
/// and fails if one never shows or anything reaches past the window's edge.
async function wiktionary(app) {
  await offerWiktionary(app, ['spanish', 'russian', 'cantonese']);
  const cut = [];
  const shot = async (name) => {
    await app.shot(name);
    cut.push(...(await app.overflowing()));
  };
  const tag = (name) => app.page.getByRole('checkbox', { name }).first();
  const pick = async (name) => {
    for (let i = 0; i < 20 && !(await tag(name).isVisible()); i++) await app.scroll(200);
    await app.tap(name, { role: 'checkbox' });
  };
  for (const [language, ...tags] of [
    ['Spanish', /^with an example/, /^phrase ·/],
    ['Russian', /^with an example/, /^phrase ·/],
    ['Cantonese', /^with an example/, /^phrase ·/, /^marked Cantonese/],
  ]) {
    const name = language.toLowerCase();
    await app.tap('Add Lessons');
    await app.tap(/^Language/, { settle: 800 });
    await app.tap(new RegExp(`^${language}`), { role: 'menuitem', settle: 800 });
    await app.tap('Import from', { settle: 800 });
    await shot(`${name}-menu`);
    // Exact: the editor's placeholder names it too.
    await app.tap('Wiktionary', { exact: true, settle: 1000 });
    await app.button(/^Download \(/).waitFor();
    await shot(`${name}-before-download`);
    await app.tap(/^Download \(/, { settle: 0 });
    await app.button('Update').waitFor({ timeout: 60000 });
    await app.page.waitForTimeout(500);
    await shot(`${name}-downloaded`);
    for (const wanted of tags) await pick(wanted);
    await app.text(/words?, .*lesson/);
    await shot(`${name}-picked`);
    await app.tap('Create', { settle: 0 });
    await app.button('Check all').waitFor({ timeout: 60000 });
    await app.page.waitForTimeout(500);
    await shot(`${name}-lessons`);
    await app.tap(/^(Save|Import) \d/, { settle: 0 });
    // Two spellings of one word are asked about before the import.
    const asked = app.page.getByText('Duplicate words');
    await asked.or(app.button('Add Lessons')).first().waitFor({ timeout: 60000 });
    if (await asked.count()) {
      await shot(`${name}-duplicates`);
      await app.tap(/^Import and merge/, { settle: 0 });
      await app.button('Add Lessons').waitFor({ timeout: 60000 });
    }
    await shot(`${name}-folder`);
    // Past the snack bar, which covers the list on a phone.
    await app.page.waitForTimeout(4500);
    const lesson = await app.lesson(/^1–\d+/);
    await (app.touch ? lesson.tap() : lesson.click());
    await app.tap('View Vocabulary', { settle: 1500 });
    // Not its width: the row of sections scrolls sideways.
    await app.shot(`${name}-words`);
    await app.open(app.page.url());
  }
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A lesson with no words whose list the AI could not make: the request
/// fails, then the key is rejected. Screenshots the banner after each, and
/// the key field in Settings, which says so too. DeepSeek's answers are
/// made here, so nothing is sent.
async function aiListFails(app) {
  let status = 503;
  await app.page.route('https://api.deepseek.com/**', (route) => {
    const headers = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    return route.fulfill({ status, headers, body: 'Service unavailable' });
  });
  const narrow = app.page.viewportSize().width < 700;
  const key = app.page.getByRole('textbox', { name: 'DeepSeek API key' }).first();
  const showKey = async () => {
    const { height } = app.page.viewportSize();
    for (let i = 0; i < 20; i++) {
      const box = await key.boundingBox({ timeout: 500 }).catch(() => null);
      if (box && box.y > 100 && box.y + box.height < height - 150) break;
      await app.scroll(200);
    }
  };
  await app.tap('Settings');
  await showKey();
  await fill(app, 'DeepSeek API key', 'fake-key');
  await app.tap('Save', { exact: true, settle: 1500 });
  await app.button('Study (').waitFor({ timeout: 20000 });

  await app.tap('Add Lessons');
  const opener = app.button('Tap to write Markdown');
  const at = await opener.boundingBox();
  await app.tap('Tap to write Markdown');
  if (app.touch) await app.page.touchscreen.tap(at.x + 40, at.y + 40);
  else await app.page.mouse.click(at.x + 40, at.y + 40);
  await app.page.waitForTimeout(300);
  await app.page.keyboard.insertText('# あいさつ\n\nHello is **こんにちは**.\n');
  await app.page.waitForTimeout(1500);
  if (narrow) await app.tap('Words', { role: 'tab', exact: true, settle: 1000 });
  await app.tap('Generate vocabulary list with AI', { settle: 1500 });
  // Its button says that it failed: on a phone the banner's text is only in a
  // label, which has no text to find.
  await app.button('Retry').waitFor({ timeout: 5000 });
  await app.shot('failed');
  const cut = await app.overflowing();
  status = 401;
  await app.tap('Retry', { settle: 1500 });
  expect(!(await app.button('Retry').count()), 'Retry shows for a rejected key');
  await app.button('Continue without words').waitFor({ timeout: 5000 });
  await app.shot('key-rejected');
  cut.push(...(await app.overflowing()));
  await app.tap('Enter new API key', { settle: 1000 });
  await app.shot('enter-key');
  cut.push(...(await app.overflowing()));
  await app.tap('Cancel', { settle: 800 });

  await app.page.keyboard.press('Escape');
  await app.tap('Back', { settle: 1000 });
  const discard = app.button('Discard');
  if (await discard.count()) await app.tap('Discard', { settle: 1000 });
  await app.tap('Settings');
  await showKey();
  await app.shot('settings');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

export const checks = {
  'phone-ai-list-fails': aiListFails,
  'phone-dark-ai-list-fails': aiListFails,
  'fold-ai-list-fails': aiListFails,
  'fold-dark-ai-list-fails': aiListFails,
  'fold-side-ai-list-fails': aiListFails,
  'fold-side-dark-ai-list-fails': aiListFails,
  'desktop-ai-list-fails': aiListFails,
  'desktop-dark-ai-list-fails': aiListFails,
  'phone-dictionary-fill': dictionaryFill,
  'phone-dark-dictionary-fill': dictionaryFill,
  'fold-dictionary-fill': dictionaryFill,
  'fold-side-dictionary-fill': dictionaryFill,
  'desktop-dictionary-fill': dictionaryFill,
  'desktop-dark-dictionary-fill': dictionaryFill,
  'phone-wiktionary': wiktionary,
  'phone-dark-wiktionary': wiktionary,
  'fold-wiktionary': wiktionary,
  'fold-side-wiktionary': wiktionary,
  'desktop-wiktionary': wiktionary,
  'desktop-dark-wiktionary': wiktionary,
  'phone-dictionary-rules': dictionaryRules,
  'phone-dark-dictionary-rules': dictionaryRules,
  'fold-dictionary-rules': dictionaryRules,
  'fold-side-dictionary-rules': dictionaryRules,
  'desktop-dictionary-rules': dictionaryRules,
  'desktop-dark-dictionary-rules': dictionaryRules,
  'phone-pleco-cantonese': (app) => plecoCantonese(app, false),
  'phone-dark-pleco-cantonese': (app) => plecoCantonese(app, false),
  'fold-pleco-cantonese': (app) => plecoCantonese(app, false),
  'fold-side-pleco-cantonese': (app) => plecoCantonese(app, false),
  'desktop-pleco-cantonese': (app) => plecoCantonese(app, false),
  'desktop-dark-pleco-cantonese': (app) => plecoCantonese(app, false),
  'phone-pleco-cantonese-none': (app) => plecoCantonese(app, true),
  'phone-dark-pleco-cantonese-none': (app) => plecoCantonese(app, true),
  'desktop-pleco-cantonese-none': (app) => plecoCantonese(app, true),
  'phone-import-language': importLanguage,
  'phone-dark-import-language': importLanguage,
  'fold-import-language': importLanguage,
  'fold-side-import-language': importLanguage,
  'desktop-import-language': importLanguage,
  'desktop-dark-import-language': importLanguage,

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
    await app.lesson('Web check Polite');
    await app.importLessons([lesson('Honorific', 'quorble; frindle (honorific)')], {
      duplicates: 1,
    });
    // The new lesson is past the end of the list built so far: the snack
    // bar says it was imported, and merged.
    await app.text(/Imported 1 lessons.*Merged 1 word with its duplicate/);
    await app.shot('imported');
  },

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
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'phone-import-duplicates',
];
