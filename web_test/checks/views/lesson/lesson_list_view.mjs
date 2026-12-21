// The lesson list (lib/views/lesson/lesson_list_view.dart): regrouping a
// folder's words.

import { expect } from '../../../support/app.mjs';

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

export const checks = {
  /// #432: the tab's favicon and the installed app's icons are the app's,
  /// and a maskable icon keeps its design inside the circle Android crops
  /// home-screen icons to.
  'phone-regroup': regroup,
  'fold-regroup': regroup,
  'fold-side-regroup': regroup,
  'desktop-regroup': regroup,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
