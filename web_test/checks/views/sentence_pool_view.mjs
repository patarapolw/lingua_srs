// The Sentence Pool (lib/views/sentence_pool_view.dart).

import { expect } from '../../support/app.mjs';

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

export const checks = {
  'phone-sentence-words': sentenceWords,
  'fold-sentence-words': sentenceWords,
  'fold-side-sentence-words': sentenceWords,
  'desktop-sentence-words': sentenceWords,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
