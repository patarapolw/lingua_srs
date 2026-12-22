// A lesson's word list (lib/views/lesson/lesson_detail_view.dart).

import { expect } from '../../../support/app.mjs';
import { readingLesson } from '../../../support/lessons.mjs';

/// #470: a lesson's word list turns reading cards on per word, under a
/// collapsed *Reading cards* in the row of each word that has a reading.
/// Screenshots the list collapsed, and 食べる's row open, and fails if
/// anything reaches past the window's edge.
async function readingList(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([readingLesson]);
  await app.lesson('Web check reading');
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

export const checks = {
  'phone-dark-reading-list': readingList,
  'phone-reading-list': readingList,
  'fold-reading-list': readingList,
  'desktop-reading-list': readingList,
  'phone-lesson-text': lessonText,
  'fold-lesson-text': lessonText,
  'fold-side-lesson-text': lessonText,
  'desktop-lesson-text': lessonText,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
