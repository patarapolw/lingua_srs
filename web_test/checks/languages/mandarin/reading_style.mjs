// How tones are shown in Pinyin and Jyutping, chosen in a review's ⋮ menu
// (lib/widgets/reading_style_toggle.dart, lib/widgets/vocab_forms.dart), on a
// word with every tone.

import { expect } from '../../../support/app.mjs';

const languages = {
  pinyin: {
    lesson: 'Web check pinyin',
    code: 'zh-CN',
    menu: /Mandarin.*(China|Mainland|CN|Simplified)|Chinese.*(China|Mainland|CN|Simplified)/i,
    word: '谢谢你的中国茶',
    reading: 'xièxie nǐ de Zhōngguó chá',
    other: /xue2$/,
  },
  jyutping: {
    lesson: 'Web check Jyutping',
    code: 'yue',
    menu: /Cantonese/,
    word: '我去香港食茶',
    reading: 'ngo5 heoi3 hoeng1 gong2 sik6 caa4',
    other: /hok⁶$/,
  },
};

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

/// Studies the word, then screenshots the menu as it opens, the menu and the
/// card with the tones written the other way and coloured, and fails if anything reaches past the window's edge.
const styles = (kind) => async (app) => {
  const { lesson, code, menu, word, reading, other } = languages[kind];
  const fits = async () => {
    const cut = await app.overflowing();
    expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
  };
  await app.importLessons([
    {
      name: `web-check-${kind}.md`,
      text:
        `---\ntarget: ${code}\nmeaning: en\nvocabulary:\n  nouns:\n` +
        `    - target: ${word}\n      ${kind}: ${reading}\n      meaning: every tone\n` +
        `---\n\n# ${lesson}\n`,
    },
  ]);
  if (!(await app.button(lesson).isVisible().catch(() => false))) {
    await app.tap('Language:');
    await app.tap(menu, { role: 'menuitem', settle: 1500 });
  }
  await app.lesson(lesson);
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.tap(/^Show Answer/, { settle: 1000 });
  await app.shot('card-before');
  await app.tap(/More|Show menu/, { settle: 800 });
  await app.shot('menu-before');
  await fits();
  await toggle(app, other);
  await toggle(app, /1 2 3 4 5( 6)?$/);
  await app.shot('menu');
  await fits();
  await app.page.keyboard.press('Escape');
  await app.page.waitForTimeout(800);
  await app.shot('card');
  await fits();
};

export const checks = Object.fromEntries(
  ['phone', 'phone-dark', 'fold', 'fold-dark', 'fold-side', 'fold-side-dark', 'desktop', 'desktop-dark'].flatMap(
    (size) => Object.keys(languages).map((kind) => [`${size}-reading-style-${kind}`, styles(kind)]),
  ),
);

/// None in CI: widget tests cover the menu. These are for screenshots.
export const ci = [];
