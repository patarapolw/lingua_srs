// Reading cards in a review (lib/views/study_view/), in Japanese, Mandarin,
// Korean and Cantonese.

import { expect } from '../../../support/app.mjs';
import { readingLesson } from '../../../support/lessons.mjs';

/// Whether the checked answer on a reading card's back is in view in full:
/// its *Your answer* title and its Right or Wrong between the top of the
/// window and the rating buttons, which it must not fall under (#470).
async function answerInFull(app) {
  return app.page.evaluate(() => {
    const nodes = [...document.querySelectorAll('flt-semantics')]
      .map((e) => ({ label: e.getAttribute('aria-label') ?? e.textContent ?? '', rect: e.getBoundingClientRect() }))
      .filter((n) => n.rect.height > 0);
    const smallest = (pattern) =>
      nodes
        .filter((n) => pattern.test(n.label))
        .sort((a, b) => a.rect.width * a.rect.height - b.rect.width * b.rect.height)[0];
    const title = smallest(/Your answer/);
    const verdict = smallest(/Right|Wrong/);
    const again = smallest(/^Again/);
    if (!title || !verdict || !again) return false;
    return title.rect.top >= 0 && verdict.rect.bottom <= again.rect.top;
  });
}

/// #470: reading cards in a review, each kind of them. 食べる has its cloze
/// card and two reading cards, from the word and from the meaning; the
/// kanji 飲, not in the demo, its meaning card and its on'yomi and kun'yomi
/// cards, each from the kanji and from its meaning: eight cards, in an
/// order the review picks. Screenshots each reading
/// card's front and back (the word card's after typing an answer), and
/// fails if a front shows its reading or anything reaches past the window's
/// edge.
async function readingCards(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([readingLesson]);
  await app.button('Web check reading').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  // `1 / 3` on a phone, `(1/3)` in a wider title.
  await app.text(/(^|\D)1 ?\/ ?8(\D|$)/);
  const cut = [];
  // Whether a semantics node on screen is labelled with [pattern]: chips
  // and texts are labels, not DOM text.
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const waitFor = async (pattern) => {
    for (let i = 0; i < 40 && !(await shows(pattern)); i++) {
      await app.page.waitForTimeout(250);
    }
    expect(await shows(pattern), `not shown: ${pattern}`);
  };
  const good = async () => {
    // Tapped where it is on screen, so Flutter hit-tests it, as a finger:
    // the card's scrolled content (an audio button) can lie under the
    // rating bar in the semantics tree, which Playwright takes as covering
    // the button.
    const box = await app.page.getByRole('button', { name: /^Good/ }).first().boundingBox();
    const [x, y] = [box.x + box.width / 2, box.y + box.height / 2];
    if (app.touch) await app.page.touchscreen.tap(x, y);
    else await app.page.mouse.click(x, y);
    // Off the card, so no tooltip shows over the next one's screenshot.
    await app.page.mouse.move(1, 1);
    await app.page.waitForTimeout(900);
  };
  const seen = new Set();
  for (let card = 0; card < 8; card++) {
    await waitFor(/FRONT/);
    if (await shows(/JA ➔ Reading/)) {
      seen.add('word');
      expect(!(await shows(/たべる/)), 'the word card front shows the reading');
      await app.shot('word-front');
      cut.push(...(await app.overflowing()));
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type('たへる');
      await app.page.waitForTimeout(300);
      await app.shot('word-typed');
      await app.page.keyboard.press('Enter');
      await app.page.waitForTimeout(900);
      // Checked in the answer box: たへる is not たべる.
      await waitFor(/Wrong/);
      await app.shot('word-back');
      cut.push(...(await app.overflowing()));
    } else if (await shows(/(JA|EN) ➔ (On|Kun)'yomi/)) {
      const reading = (await shows(/➔ On'yomi/)) ? 'onyomi' : 'kunyomi';
      const kind = `${(await shows(/JA ➔ /)) ? 'kanji' : 'meaning'}-${reading}`;
      seen.add(kind);
      const answer = reading === 'onyomi' ? /イン/ : /の\.む/;
      expect(!(await shows(answer)), `the ${kind} card front shows the reading`);
      // The demo's Sentence Pool has 飲 in お茶を飲みます: no sentence on a
      // kanji's reading card.
      expect(!(await shows(/お茶/)), `the ${kind} card front shows a sentence`);
      await app.shot(`${kind}-front`);
      cut.push(...(await app.overflowing()));
      // Typed and checked: on'yomi in hiragana, one of them enough, but
      // one of two typed wrong (from the kanji) is Wrong; kun'yomi as the
      // stem or the whole word.
      const typed = {
        'kanji-onyomi': ['いん、えん', /Wrong/],
        'meaning-onyomi': ['おん、いん', /Right/],
        'kanji-kunyomi': ['の', /Right/],
        'meaning-kunyomi': ['のむ', /Right/],
      }[kind];
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type(typed[0]);
      await app.page.waitForTimeout(300);
      await app.page.keyboard.press('Enter');
      await waitFor(typed[1]);
      await app.page.waitForTimeout(400);
      expect(await answerInFull(app), `the ${kind} card's checked answer is not in view in full`);
      await app.shot(`${kind}-back`);
      cut.push(...(await app.overflowing()));
    } else if (await shows(/EN ➔ Reading/)) {
      seen.add('meaning');
      expect(!(await shows(/たべる/)), 'the meaning card front shows the reading');
      await app.shot('meaning-front');
      cut.push(...(await app.overflowing()));
      await app.tap(/^Show Answer/, { settle: 900 });
      await app.shot('meaning-back');
      cut.push(...(await app.overflowing()));
    } else {
      await app.tap(/^Show Answer/, { settle: 900 });
    }
    await good();
  }
  expect(seen.size === 6, `reading cards seen: ${[...seen].join(', ')}`);
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// A Mandarin reading card's pinyin, typed with tone numbers and checked:
/// the tone marks under the box as it is typed, *Right* on the back of 学生
/// (xue2sheng), and *Wrong* on 誰 (shéi / shuí) typed shui3, with Again the
/// wide button. Enter there must give Again, so 誰 comes back (or, last in
/// the session, is put off to the next), and then shei2, one of its two
/// readings, is right. Fails if anything reaches past
/// the window's edge.
async function readingPinyin(app) {
  await app.tap('Language:');
  await app.tap(/Chinese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([
    {
      name: 'web-check-pinyin.md',
      text:
        '---\ntarget: zh-CN\nmeaning: en\ncards: reading\nvocabulary:\n  nouns:\n' +
        '    - target: 学生\n      pinyin: xuésheng\n      meaning: student\n' +
        '      examples:\n        - target: 他是**学生**。\n          meaning: He is a student.\n' +
        '    - target: 誰\n      pinyin: shéi / shuí\n      meaning: who\n' +
        '---\n\n# Web check pinyin\n',
    },
  ]);
  await app.button('Web check pinyin').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const waitFor = async (pattern) => {
    for (let i = 0; i < 40 && !(await shows(pattern)); i++) {
      await app.page.waitForTimeout(250);
    }
    expect(await shows(pattern), `not shown: ${pattern}`);
  };
  const type = async (text) => {
    const field = app.page.getByRole('textbox').last();
    if (app.touch) await field.tap();
    else await field.click();
    await app.page.waitForTimeout(300);
    await app.page.keyboard.type(text);
    await app.page.waitForTimeout(400);
  };
  const cut = [];
  const seen = [];
  for (let card = 0; card < 8; card++) {
    await app.page.waitForTimeout(500);
    if (await shows(/Session Complete/)) break;
    await waitFor(/FRONT/);
    if (await shows(/ZH-CN ➔ Pinyin/)) {
      const who = await shows(/FRONT\n誰\n/);
      expect(!(await shows(/xuésheng|shéi|shuí/)), 'the front shows the pinyin');
      if (!who) {
        seen.push('学生');
        await type('xue2sheng');
        await waitFor(/xuésheng/);
        await app.shot('typed');
        cut.push(...(await app.overflowing()));
        await app.page.keyboard.press('Enter');
        await waitFor(/Right/);
        await app.shot('right-back');
        cut.push(...(await app.overflowing()));
        await app.page.keyboard.press('Enter');
      } else if (!seen.includes('誰')) {
        seen.push('誰');
        await type('shui3');
        await app.page.keyboard.press('Enter');
        await waitFor(/Wrong/);
        await app.page.waitForTimeout(400);
        expect(await answerInFull(app), 'the checked answer is not in view in full');
        await app.shot('wrong-back');
        cut.push(...(await app.overflowing()));
        // Enter gives Again: 誰's card comes back.
        await app.page.keyboard.press('Enter');
      } else {
        seen.push('誰 again');
        await type('shei2');
        await app.page.keyboard.press('Enter');
        await waitFor(/Right/);
        await app.shot('alternative-back');
        await app.page.keyboard.press('Enter');
      }
    } else {
      await app.tap(/^Show Answer/, { settle: 900 });
      const good = app.page.getByRole('button', { name: /^Good/ }).first();
      if (app.touch) await good.tap();
      else await good.click();
    }
    await app.page.waitForTimeout(900);
  }
  expect(seen.includes('学生') && seen.includes('誰'), `reading cards seen: ${seen.join(', ')}`);
  // Again: 誰 came back, or, as the session's last card, was put off to
  // the next session, which the done screen says.
  expect(
    seen.includes('誰 again') || (await shows(/difficult card was postponed/)),
    'Enter after a wrong answer did not give Again',
  );
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// #470: a Korean word's reading card, from its Hanja to the word (學生 to
/// 학생), with its example sentence the word is blanked out of. Its
/// meaning card is turned off by the review: only the reading card is
/// studied. Screenshots its front and back, and fails if the front shows
/// the Hangul or anything reaches past the window's edge.
async function readingKorean(app) {
  await app.tap('Language:');
  await app.tap(/Korean/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([
    {
      name: 'web-check-reading-ko.md',
      text:
        '---\ntarget: ko\nmeaning: en\ncards: reading\nvocabulary:\n  nouns:\n' +
        '    - target: 학생\n      hanja: 學生\n      meaning: student\n' +
        '      examples:\n        - target: 저는 **학생**이에요.\n          meaning: I am a student.\n' +
        '---\n\n# Web check reading ko\n',
    },
  ]);
  await app.button('Web check reading ko').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const cut = [];
  // The meaning card (KO ➔ EN) and the reading card, in either order.
  for (let card = 0; card < 2; card++) {
    await app.page.waitForTimeout(500);
    if (await shows(/KO ➔ Reading/)) {
      expect(!(await shows(/학생/)), 'the front shows the Hangul');
      await app.shot('front');
      cut.push(...(await app.overflowing()));
      // Typed and checked.
      const field = app.page.getByRole('textbox').last();
      if (app.touch) await field.tap();
      else await field.click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.type('학생');
      await app.page.waitForTimeout(300);
      await app.page.keyboard.press('Enter');
      await app.page.waitForTimeout(900);
      expect(await shows(/Right/), '학생 typed is not Right');
      await app.shot('back');
      cut.push(...(await app.overflowing()));
      expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
      return;
    }
    await app.tap(/^Show Answer/, { settle: 900 });
    const good = app.page.getByRole('button', { name: /^Good/ }).first();
    if (app.touch) await good.tap();
    else await good.click();
  }
  throw new Error('the reading card never came up');
}

/// A Cantonese reading card's Jyutping, typed and checked as written, with
/// its tone numbers: hok6 saang3 is Wrong, then, after Again, hok6saang1
/// (spaces don't count) is Right, and the back shows its pinyin with tone
/// marks. Each word's pinyin card asks for it, checked as pinyin (#566):
/// lao3shi1 for 老師, which has no Jyutping, is Right. Screenshots each card's front and back, and
/// fails if one never comes up, a front gives its reading away, or anything
/// reaches past the window's edge.
async function readingCantonese(app) {
  await app.importLessons([
    {
      name: 'web-check-jyutping.md',
      text:
        '---\ntarget: zh-HK\nmeaning: en\ncards: [reading, pinyin]\nvocabulary:\n  nouns:\n' +
        '    - target: 學生\n      jyutping: hok6 saang1\n      pinyin: xue2sheng5\n' +
        '      meaning: student\n' +
        '    - target: 老師\n      pinyin: lao3shi1\n      meaning: teacher\n' +
        '---\n\n# Web check jyutping\n',
    },
  ]);
  await app.button('Web check jyutping').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const type = async (text) => {
    const field = app.page.getByRole('textbox').last();
    if (app.touch) await field.tap();
    else await field.click();
    await app.page.waitForTimeout(300);
    await app.page.keyboard.type(text);
    await app.page.waitForTimeout(300);
    await app.page.keyboard.press('Enter');
    await app.page.waitForTimeout(900);
    return (await shows(/Right/)) ? 'Right' : (await shows(/Wrong/)) ? 'Wrong' : '?';
  };
  const cut = [];
  const verdicts = [];
  let pinyin = null;
  for (let card = 0; card < 12 && (verdicts.length < 2 || pinyin === null); card++) {
    await app.page.waitForTimeout(600);
    if (await shows(/Session Complete/)) break;
    if (await shows(/ZH-HK ➔ Jyutping/)) {
      expect(!(await shows(/hok6/)), 'the front shows the Jyutping');
      if (verdicts.length === 0) await app.shot('jyutping-front');
      const verdict = await type(verdicts.length === 0 ? 'hok6 saang3' : 'hok6saang1');
      verdicts.push(verdict);
      expect(await shows(/Pinyin: xuésheng/), 'the back has no pinyin with tone marks');
      await app.shot(`jyutping-${verdict.toLowerCase()}`);
      cut.push(...(await app.overflowing()));
      // Enter: Again after Wrong, so the card comes back; Good after Right.
      await app.page.keyboard.press('Enter');
    } else if (await shows(/ZH-HK ➔ Pinyin/)) {
      expect(!(await shows(/lao3|lǎo|xué/)), 'the front shows the pinyin');
      const teacher = await shows(/老師/);
      if (teacher) await app.shot('pinyin-front');
      const verdict = await type(teacher ? 'lao3shi1' : 'xue2sheng5');
      if (teacher) pinyin = verdict;
      await app.shot(`pinyin-${teacher ? 'teacher' : 'student'}-${verdict.toLowerCase()}`);
      cut.push(...(await app.overflowing()));
      await app.page.keyboard.press('Enter');
    } else {
      await app.tap(/^Show Answer/, { settle: 900 });
      const good = app.page.getByRole('button', { name: /^Good/ }).first();
      if (app.touch) await good.tap();
      else await good.click();
    }
  }
  expect(verdicts[0] === 'Wrong', `hok6 saang3: ${verdicts[0]}`);
  expect(
    verdicts[1] === 'Right' || (await shows(/difficult card was postponed/)),
    `hok6saang1: ${verdicts[1]}`,
  );
  expect(pinyin === 'Right', `lao3shi1: ${pinyin}`);
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

/// Romaji typed on a Japanese reading card turns into kana in the box:
/// `oyogu` is およぐ on the word's card, and `ei` エイ on the kanji's
/// on'yomi card. The あ button turns it off (`oyogu` stays as typed) and on
/// again. Screenshots each, and fails if the box shows anything else or
/// anything reaches past the window's edge.
async function kanaInput(app) {
  await app.importLessons([
    {
      name: 'web-check-kana.md',
      text:
        '---\ntarget: ja\nmeaning: en\ncards: [reading, onyomi]\nvocabulary:\n' +
        '  kanji:\n    - target: 泳\n      onyomi: エイ\n      meaning: swim\n' +
        '  verbs:\n    - target: 泳ぐ\n      reading: およぐ\n      meaning: to swim\n' +
        '---\n\n# Web check kana\n',
    },
  ]);
  await app.button('Web check kana').waitFor();
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  await app.page.waitForTimeout(1500);
  const shows = async (pattern) =>
    app.page.evaluate(
      (source) =>
        [...document.querySelectorAll('flt-semantics')].some((e) => {
          const label = e.getAttribute('aria-label') ?? e.textContent ?? '';
          return new RegExp(source).test(label) && e.getBoundingClientRect().height > 0;
        }),
      pattern.source,
    );
  const field = () => app.page.getByRole('textbox').last();
  const type = async (text) => {
    // Tapped where it is on screen, as a finger: a tooltip left by the あ
    // button can lie over it in the semantics tree.
    const box = await field().boundingBox();
    const [x, y] = [box.x + box.width / 3, box.y + box.height / 2];
    if (app.touch) await app.page.touchscreen.tap(x, y);
    else await app.page.mouse.click(x, y);
    await app.page.waitForTimeout(300);
    await app.page.keyboard.press('ControlOrMeta+a');
    await app.page.keyboard.press('Backspace');
    await app.page.keyboard.type(text, { delay: 60 });
    await app.page.waitForTimeout(500);
    return field().inputValue();
  };
  const toggle = async () => {
    await app.page.getByRole('button', { name: /^Romaji to kana/ }).first().click();
    // Off the button, so its tooltip doesn't stay over the next screenshot.
    await app.page.mouse.move(1, 1);
    await app.page.waitForTimeout(1800);
  };
  const cut = [];
  const seen = new Set();
  for (let card = 0; card < 6 && seen.size < 2; card++) {
    await app.page.waitForTimeout(600);
    if (await shows(/Session Complete/)) break;
    if (!seen.has('word') && (await shows(/JA ➔ Reading/))) {
      seen.add('word');
      const on = await type('oyogu');
      expect(on === 'およぐ', `oyogu typed as ${on}`);
      await app.shot('word-kana');
      cut.push(...(await app.overflowing()));
      await toggle();
      const off = await type('oyogu');
      expect(off === 'oyogu', `oyogu typed, turned off, as ${off}`);
      await app.shot('word-off');
      await toggle();
      // The page's input has the field's text once it has focus again.
      const box = await field().boundingBox();
      await app.page.mouse.click(box.x + box.width / 3, box.y + box.height / 2);
      await app.page.waitForTimeout(400);
      const again = await field().inputValue();
      expect(again === 'およぐ', `turned on, oyogu is ${again}`);
    } else if (!seen.has('onyomi') && (await shows(/JA ➔ On'yomi/))) {
      seen.add('onyomi');
      const on = await type('ei');
      expect(on === 'エイ', `ei typed as ${on}`);
      await app.shot('onyomi-katakana');
      cut.push(...(await app.overflowing()));
      // ア, slashed when off.
      await toggle();
      const off = await type('ei');
      expect(off === 'ei', `ei typed, turned off, as ${off}`);
      await app.shot('onyomi-off');
      await toggle();
    }
    await app.tap(/^Show Answer/, { settle: 900 });
    const good = app.page.getByRole('button', { name: /^Good/ }).first();
    if (app.touch) await good.tap();
    else await good.click();
  }
  expect(seen.size === 2, `cards seen: ${[...seen]}`);
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

export const checks = {
  ...Object.fromEntries(
    ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
      ['', 'dark-'].map((dark) => [`${size}-${dark}kana-input`, kanaInput]),
    ),
  ),
  'phone-reading-cards': readingCards,
  'fold-reading-cards': readingCards,
  'fold-side-reading-cards': readingCards,
  'desktop-reading-cards': readingCards,
  'phone-dark-reading-cards': readingCards,
  'fold-dark-reading-cards': readingCards,
  'fold-side-dark-reading-cards': readingCards,
  'desktop-dark-reading-cards': readingCards,
  'phone-reading-pinyin': readingPinyin,
  'fold-reading-pinyin': readingPinyin,
  'fold-side-reading-pinyin': readingPinyin,
  'desktop-reading-pinyin': readingPinyin,
  'phone-dark-reading-pinyin': readingPinyin,
  'fold-dark-reading-pinyin': readingPinyin,
  'fold-side-dark-reading-pinyin': readingPinyin,
  'desktop-dark-reading-pinyin': readingPinyin,
  'phone-reading-cantonese': readingCantonese,
  'fold-reading-cantonese': readingCantonese,
  'fold-side-reading-cantonese': readingCantonese,
  'desktop-reading-cantonese': readingCantonese,
  'phone-dark-reading-cantonese': readingCantonese,
  'fold-dark-reading-cantonese': readingCantonese,
  'fold-side-dark-reading-cantonese': readingCantonese,
  'desktop-dark-reading-cantonese': readingCantonese,
  'phone-reading-korean': readingKorean,
  'desktop-reading-korean': readingKorean,
  'phone-dark-reading-korean': readingKorean,
  'desktop-dark-reading-korean': readingKorean,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
