// Undoing a split word (lib/views/vocab/split_undo.dart).

import { expect } from '../../../support/app.mjs';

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

export const checks = {
  'phone-split-undo': splitUndo,
  'fold-split-undo': splitUndo,
  'desktop-split-undo': splitUndo,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
