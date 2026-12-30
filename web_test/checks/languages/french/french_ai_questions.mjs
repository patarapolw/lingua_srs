// The questions suggested in AI chats about French
// (lib/languages/french/french_ai_questions.dart): a noun, a verb with its
// pronoun and an adjective, from a lesson imported here.

import { expect } from '../../../support/app.mjs';

const lesson = {
  name: 'web-check-french.md',
  text:
    '---\ntarget: fr\nmeaning: en\nvocabulary:\n' +
    '  nouns:\n    - target: maison\n      meaning: house\n' +
    '      examples:\n        - target: Une belle **maison**.\n          meaning: A beautiful house.\n' +
    '  verbs:\n    - target: se lever\n      meaning: to get up\n' +
    '      examples:\n        - target: Je **me lève** tôt.\n          meaning: I get up early.\n' +
    '  adjectives:\n    - target: grand\n      meaning: big, tall\n' +
    '      examples:\n        - target: Un **grand** homme.\n          meaning: A great man.\n' +
    '---\n\n# Web check French\n',
};

/// Opens the AI chat about [word], found in the Vocab Pool by the chip of its
/// [section].
async function openChat(app, word, section) {
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  const chip = app.page.getByRole('checkbox', { name: section, exact: true });
  if (app.touch) await chip.tap();
  else await chip.click();
  await app.page.waitForTimeout(800);
  const name = new RegExp(`^${word}`);
  // A button on a phone, only a label beside the rail.
  const row = app.button(name).or(app.page.getByLabel(name)).first();
  for (let i = 0; i < 10 && !(await row.isVisible()); i++) await app.scroll(250);
  await row.waitFor({ timeout: 10000 });
  if (app.touch) await row.tap();
  else await row.click();
  await app.page.waitForTimeout(1200);
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1200 });
}

/// Fails if anything reaches past the window's edge.
async function fits(app) {
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

/// A new chat, which has the shared questions, and *More…* with French's own
/// after them, to the last one.
const wordChat = (word, section, own) => async (app) => {
  await app.importLessons([lesson]);
  await openChat(app, word, section);
  await app.shot('new-chat');
  await app.tap('More…', { settle: 1000 });
  await app.shot('more');
  await fits(app);
  await app.scroll(600);
  await app.text(own);
  await app.shot('more-end');
  await fits(app);
};

const kinds = {
  noun: wordChat('maison', 'nouns', /remember the gender of "maison"/),
  verb: wordChat('se lever', 'verbs', /take avoir or être/),
  adjective: wordChat('grand', 'adjectives', /before or after the noun/),
};

export const checks = Object.fromEntries(
  ['phone', 'phone-dark', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
    Object.entries(kinds).map(([kind, check]) => [`${size}-french-ai-questions-${kind}`, check]),
  ),
);

/// None in CI: widget tests cover the questions. These are for screenshots.
export const ci = [];
