// Updating the word split from (lib/views/vocab/split_update_dialog.dart).

import { expect, fill } from '../../../support/app.mjs';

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

/// #478: *Suggest changes*, for the kanji card 行 split into "carry out".
/// DeepSeek is faked: its requests are answered here, so nothing is sent.
/// Screenshots the button, then the form filled in, top to bottom.
/// Fails if anything reaches past the window's edge.
async function splitUpdateSuggest(app) {
  let asked = 0;
  await app.page.route('https://api.deepseek.com/**', (route) => {
    asked++;
    const reply = {
      meaning: 'go',
      reading: 'コウ',
      forms: { onyomi: 'コウ', kunyomi: 'い.く' },
      tts: 'いく',
      hint: 'movement',
      new_word_hint: 'a task',
      examples_of_new_word_only: [],
    };
    return route.fulfill({
      status: 200,
      contentType: 'application/json; charset=utf-8',
      headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' },
      body: JSON.stringify({
        choices: [{ message: { content: JSON.stringify(reply) }, finish_reason: 'stop' }],
      }),
    });
  });
  await app.tap('Settings');
  const key = app.page.getByRole('textbox', { name: 'DeepSeek API key' }).first();
  // Well inside the window: a click on one at its edge can miss it.
  const { height } = app.page.viewportSize();
  for (let i = 0; i < 20; i++) {
    const box = await key.boundingBox({ timeout: 500 }).catch(() => null);
    if (box && box.y > 100 && box.y + box.height < height - 100) break;
    await app.scroll(200);
  }
  await fill(app, 'DeepSeek API key', 'fake-key');
  await app.tap('Save', { exact: true, settle: 1500 });
  // Save closes Settings.
  await app.button('Study (').waitFor({ timeout: 20000 });
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  const chip = app.page.getByRole('checkbox', { name: 'kanji', exact: true });
  if (app.touch) await chip.tap();
  else await chip.click();
  await app.page.waitForTimeout(800);
  // A button on a phone, only a label beside the rail.
  const word = app.button(/^行/).or(app.page.getByLabel(/^行/)).first();
  await word.waitFor({ timeout: 10000 });
  if (app.touch) await word.tap();
  else await word.click();
  await app.page.waitForTimeout(1200);
  await app.tap('More word actions');
  await app.tap('Copy as new word', { role: 'menuitem', settle: 1200 });
  await fill(app, 'English *', 'carry out');
  await fill(app, "On'yomi", 'ギョウ');
  await fill(app, "Kun'yomi", 'おこな.う');
  await app.tap('Save', { settle: 1000 });
  await app.button('Skip', { exact: true }).waitFor();
  await app.shot('button');
  const cut = await app.overflowing();
  await app.tap('Suggest changes', { settle: 1500 });
  await app.text(/Filled in by the AI/);
  expect(asked === 1, `asked the AI ${asked} times`);
  for (let i = 0; i < 4; i++) {
    await app.shot('suggested');
    cut.push(...(await app.overflowing()));
    await app.scroll(350);
  }
  await app.tap('Save', { exact: true, settle: 1200 });
  await app.button('Undo', { exact: true }).waitFor();
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

export const checks = {
  'phone-split-update-chinese': splitUpdateChinese,
  'fold-split-update-chinese': splitUpdateChinese,
  'phone-split-update-japanese': splitUpdateJapanese,
  'fold-split-update-japanese': splitUpdateJapanese,
  'desktop-split-update-japanese': splitUpdateJapanese,
  'phone-split-update-kanji': splitUpdateKanji,
  'fold-split-update-kanji': splitUpdateKanji,
  'desktop-split-update-kanji': splitUpdateKanji,
  'desktop-split-update-chinese': splitUpdateChinese,
  'phone-split-update-suggest': splitUpdateSuggest,
  'phone-dark-split-update-suggest': splitUpdateSuggest,
  'fold-split-update-suggest': splitUpdateSuggest,
  'fold-side-split-update-suggest': splitUpdateSuggest,
  'desktop-split-update-suggest': splitUpdateSuggest,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
