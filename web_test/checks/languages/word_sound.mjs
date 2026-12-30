// How a word sounds (IPA) on the back of its card, off until switched on in a
// review's ⋮ menu (lib/languages/word_sound.dart,
// lib/widgets/pronunciation_toggle.dart).

import { expect } from '../../support/app.mjs';

/// Taps the toggle whose label matches [pattern], by where it is on screen: a
/// toggle has another role than a button, and its tooltip in its label.
async function toggle(app, pattern) {
  const at = await app.page.evaluate((source) => {
    const [found] = [...document.querySelectorAll('flt-semantics')]
      .filter((e) => new RegExp(source).test((e.getAttribute('aria-label') ?? e.textContent ?? '').trim()))
      .map((e) => e.getBoundingClientRect())
      .filter((r) => r.width > 0 && r.height > 0)
      .sort((a, b) => a.width * a.height - b.width * b.height);
    return found && { x: found.x + found.width / 2, y: found.y + found.height / 2 };
  }, pattern.source);
  expect(at, `no toggle ${pattern}`);
  if (app.touch) await app.page.touchscreen.tap(at.x, at.y);
  else await app.page.mouse.click(at.x, at.y);
  await app.page.waitForTimeout(500);
}

/// Studies a French word whose notes say how it sounds, then screenshots its
/// card and the menu with the IPA off and on, and fails if anything reaches
/// past the window's edge.
const sound = async (app) => {
  const shot = async (name) => {
    await app.shot(name);
    const cut = await app.overflowing();
    expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
  };
  const lesson = 'Web check IPA';
  await app.importLessons([
    {
      name: 'web-check-ipa.md',
      text:
        '---\ntarget: fr\nmeaning: en\nvocabulary:\n  nouns:\n' +
        '    - target: maison\n      meaning: house\n      notes: |-\n' +
        '        ```wiktionary maison\n        tags: noun; Housing\n        grammar: maison f (plural maisons)\n' +
        '        ipa: /mɛ.zɔ̃/\n        source: https://en.wiktionary.org/wiki/maison#French\n' +
        '        license: CC BY-SA 4.0\n        ```\n\n        A building to live in.\n' +
        `---\n\n# ${lesson}\n`,
    },
  ]);
  if (!(await app.button(lesson).isVisible().catch(() => false))) {
    await app.tap('Language:');
    await app.tap(/French/, { role: 'menuitem', settle: 1500 });
  }
  await app.lesson(lesson);
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.tap(/^Show Answer/, { settle: 1000 });
  await shot('card-off');
  await app.tap(/More|Show menu/, { settle: 800 });
  await shot('menu-off');
  await toggle(app, /IPA$/);
  await shot('menu-on');
  await app.page.keyboard.press('Escape');
  await app.page.waitForTimeout(800);
  await shot('card-on');
};

export const checks = Object.fromEntries(
  ['phone', 'phone-dark', 'fold', 'fold-dark', 'fold-side', 'fold-side-dark', 'desktop', 'desktop-dark'].map(
    (size) => [`${size}-word-sound`, sound],
  ),
);

/// None in CI: widget tests cover the switch. These are for screenshots.
export const ci = [];
