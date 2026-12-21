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
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
