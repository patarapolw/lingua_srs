// The review screen (lib/views/study_view/): its counter, Ctrl+Z after
// leaving it, a kanji's card.

import { expect } from '../../../support/app.mjs';

export const checks = {
  /// #448: the hard case on a phone, a three-digit counter beside two-digit
  /// counts: "100 / 120" with ✓ and ✗ both past 9 is whole, beside the
  /// chips, and shrunk to no less than 70%. Raises the new-card limit so
  /// one session holds a 120-word lesson. Slow: it rates 99 cards.
  async 'phone-long-counter'(app) {
    // #491: the session once opened at 1 / 10, the default limit. Each step
    // waits for its own result, so a slow or lost one fails as itself.
    const limit = app.page.getByRole('textbox', { name: 'Max new cards per 24 hours' });
    // Whether the field shows [value] within 2 s.
    const limitShows = async (value) => {
      for (let i = 0; i < 20; i++) {
        if ((await limit.inputValue()) === value) return true;
        await app.page.waitForTimeout(100);
      }
      return false;
    };
    // Focuses the field and waits for its text. Flutter fills in the
    // field's DOM input only once it has focus, a moment after the click:
    // keys pressed before then were lost, and the field kept 10, or landed
    // before its text (#491).
    const focusLimit = async () => {
      await limit.click();
      for (let i = 0; i < 20 && (await limit.inputValue()) === ''; i++) {
        await app.page.waitForTimeout(100);
      }
    };
    await app.tap('Settings');
    for (let i = 0; i < 8 && (await limit.count()) === 0; i++) await app.scroll(400);
    // Settings zooms in as it opens: a click before it ends can miss.
    await app.settled(limit);
    // Typed again if the field doesn't show 200: keys can be dropped.
    for (let attempt = 0; attempt < 3; attempt++) {
      await focusLimit();
      await app.page.keyboard.press('Control+A');
      await app.page.keyboard.type('200');
      if (await limitShows('200')) break;
    }
    expect(
      await limitShows('200'),
      `the new-card limit field shows "${await limit.inputValue()}", not 200`,
    );
    // Saving closes Settings.
    await app.tap('Save', { settle: 300 });
    await app.button('Add Lessons').waitFor();
    const words = Array.from(
      { length: 120 },
      (_, i) => `    - ko: 단어${i + 1}\n      en: word${i + 1}`,
    ).join('\n');
    await app.importLessons([
      {
        name: 'web-check-long.md',
        text: `---\ntarget: ko\nvocabulary:\n  nouns:\n${words}\n---\n\n# Web check long\n`,
      },
    ]);
    await app.button('Web check long').waitFor();
    // The new lesson is last, so its Study button is the last one.
    await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
    await app.text(/(^|\D)1 \/ 120(\D|$)/);
    // Good, with an Again now and then, so both counts reach two digits,
    // until the counter has three digits: any of 100-119 / 120 is the hard
    // case. With the study shortcuts (Enter shows the answer, 1 is Again and
    // 3 Good), in bursts: tapping the buttons, each found through the
    // accessibility tree and followed by a pause, took 75 s on CI (#457).
    // Keys pressed back to back are sometimes dropped, so each burst is the
    // ratings still missing to reach 100, and the counter is read again
    // after it. A rating moves the counter at most one, so a burst can't
    // pass 100 unless the counter was read late, by a few cards at most.
    const counterNow = async () => {
      await app.page.waitForTimeout(300);
      const title = app.page.getByText(/(^|\D)\d+ \/ 120(\D|$)/).first();
      return Number((await title.textContent()).match(/(\d+) \/ 120/)[1]);
    };
    let ratings = 0;
    for (let burst = 0; burst < 20; burst++) {
      const shown = await counterNow();
      if (shown >= 100) break;
      for (let i = shown; i < 100; i++, ratings++) {
        await app.page.keyboard.press('Enter');
        await app.page.keyboard.press(ratings % 8 === 3 ? 'Digit1' : 'Digit3');
      }
    }
    await app.page.waitForTimeout(500);
    const shown = await counterNow();
    console.log(`    phone-long-counter: ${shown} / 120 after ${ratings} ratings pressed`);
    expect(shown >= 100 && shown < 120, `the counter shows ${shown} / 120, not 100-119`);
    await app.shot('card-100');
    await app.counterWhole(`${shown} / 120`, 0.7);
    expect(
      (await app.page.getByText(/✗ \d\d/).count()) > 0,
      'the ✗ count has not reached two digits',
    );
  },

  /// #299: on a desktop browser, Ctrl+Z on the lesson list reopens a review
  /// that was left, where it was left, instead of the browser's undo.
  async 'desktop-undo-reopens-review'(app) {
    await app.tap('Study (');
    await app.card(1);
    await app.page.keyboard.press('Space');
    await app.page.waitForTimeout(500);
    await app.page.keyboard.press('Enter');
    await app.card(2);
    await app.tap('Back');
    await app.tap('Leave');
    await app.button('Study (9)').waitFor();
    await app.page.keyboard.press('Control+z');
    await app.page.waitForTimeout(1500);
    await app.shot('after-undo');
    await app.card(2, 5000);
  },

  /// #357: a kanji's card shows its readings and the words of the
  /// Japanese lessons written with it, and zooming into a word draws its
  /// kanji alone.
  async 'phone-kanji-card'(app) {
    await app.tap('Language:');
    await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
    // A lesson opens in the reader; its words and Study are under View
    // Vocabulary.
    await app.tap('Kanji', { settle: 1500 });
    await app.tap('View Vocabulary', { settle: 1500 });
    await app.tap('Study (');
    await app.text(/(^|\D)1 ?\/ ?5(\D|$)/);
    await app.shot('kanji-front');
    await app.tap('Show Answer');
    // The card's text is in its group's label; the readings are tags.
    const shown = (re) => app.page.getByText(re).or(app.page.getByLabel(re)).first();
    await shown(/Words with ./).waitFor();
    await app.button(/^On: /).waitFor();
    await app.button(/^Kun: /).waitFor();
    await app.shot('kanji-back');
    await app.tap('Back');
    if (await app.button('Leave').count()) await app.tap('Leave');
    await app.tap('Back');
    await app.tap('Back');

    // A word's zoom draws its kanji alone, each apart: 学生 as 学 生, and
    // すし (kanji 寿司 / 鮨) as 寿 司 and 鮨. The words are found by
    // searching the lesson's vocabulary, so the list needn't be scrolled.
    const zoom = async (lesson, search, word, drawn, shot) => {
      await app.tap(lesson, { settle: 1500 });
      await app.tap('View Vocabulary', { settle: 1500 });
      await app.tap('Search vocab');
      // Taps the field, left of its close button: its text box is Flutter's
      // hidden input, which Playwright doesn't count as visible.
      const close = await app.settled(app.button('Close search'));
      await app.page.touchscreen.tap(close.x - 60, close.y + close.height / 2);
      // Keys pressed before the field takes focus are lost (#491).
      const field = app.page.locator('input[data-semantics-role="text-field"]:focus');
      await field.waitFor({ state: 'attached' });
      await app.page.keyboard.type(search);
      expect(
        (await field.inputValue()) === search,
        `the search field shows "${await field.inputValue()}", not "${search}"`,
      );
      await app.page.waitForTimeout(700);
      // The word's zoom is a button, or a tappable group whose label goes
      // on with the rest of its entry.
      const name = new RegExp(String.raw`^Zoom characters\s+${word}(\s|$)`);
      const target = app.button(name).or(app.page.getByLabel(name)).first();
      await target.waitFor();
      await target.tap();
      await app.page.waitForTimeout(1000);
      for (const text of drawn) await app.text(text);
      await app.shot(shot);
      await app.tap('Close');
      await app.tap('Back');
      await app.tap('Back');
    };
    await zoom('Meeting people', 'student', '学生', ['学 生'], 'zoom-gakusei');
    await zoom('Eating out', 'sushi', 'すし', ['寿 司', '鮨'], 'zoom-sushi');
  },
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'phone-long-counter',
  'desktop-undo-reopens-review',
];
