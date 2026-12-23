// The lesson list (lib/views/lesson/lesson_list_view.dart): regrouping a
// folder's words.

import { expect } from '../../../support/app.mjs';

/// All pairs of two different [chars].
const pairs = (chars) =>
  [...chars].flatMap((a) => [...chars].filter((b) => b !== a).map((b) => a + b));

const chineseKnown = ['学生', '老师', '中国', '朋友'];
const chinese = {
  language: 'zh-CN',
  known: chineseKnown,
  seen: pairs('山水火土风雨云').slice(0, 28),
  rest: [
    pairs(chineseKnown.join('')).filter((w) => !chineseKnown.includes(w)).slice(0, 25),
    pairs('猫狗鱼鸟马牛羊猪').slice(0, 25),
  ],
  tiers: [['Seen', 28], ['Ready', 25], ['New characters', 25]],
  intro: 'then the rest by the characters you know. ',
};

const korean = {
  language: 'ko',
  known: ['사람', '여자', '남자', '아이'],
  seen: (
    '학교 학생 친구 가방 의자 책상 시계 나무 바다 하늘 구름 사과 포도 수박 ' +
    '우유 커피 김치 라면 버스 기차 공항 병원 약국 은행 시장 도서관 공원 극장'
  ).split(' '),
  rest: [
    (
      '사전 연필 지갑 신발 모자 장갑 안경 우산 침대 창문 거울 접시 냄비 비누 ' +
      '수건 칫솔 치약 휴지 이불 베개 전화 신문 잡지 편지 우표'
    ).split(' '),
  ],
  tiers: [['Seen', 28], ['New', 25]],
  intro: 'then the rest. ',
};

/// *Regroup words…* in a folder's ⋮ menu: two chunks of a category, as Pleco
/// import makes them, are regrouped by the sentences seen on the cards of
/// four words studied in another lesson and, in Chinese, by their
/// characters; then the snack bar's Undo puts them back. Screenshots the
/// menu, the dialog, the lessons it made and the undo, and fails if anything
/// reaches past the window's edge.
const regroup = ({ language, known, seen, rest, tiers, intro }) => async (app) => {
  const groups = [seen, ...rest];
  const words = seen.flatMap((_, i) => groups.map((g) => g[i]).filter(Boolean));
  const lesson = (title, list, from, examples = () => '') =>
    `---\ntarget: ${language}\nmeaning: en\nvocabulary:\n  nouns:\n` +
    list
      .map((w, i) => `    - target: ${w}\n      meaning: blorp ${from + i}\n${examples(w, i)}`)
      .join('') +
    `---\n\n# ${title}\n\nText of its own.\n`;
  // Each known word's sentence has seven of the seen words.
  const example = (w, i) =>
    `      examples:\n        - target: "**${w}**: ${seen.slice(i * 7, i * 7 + 7).join(', ')}."\n` +
    `          meaning: "Sentence ${i}."\n`;
  await app.importLessons([
    { name: 'web-check-known.md', text: lesson('Web check known', known, 0, example) },
  ]);
  await app.lesson('Web check known');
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
  await app.text(new RegExp(intro));
  for (const [name, count] of tiers) {
    await app.text(`${name}: ${count} words in 1 lesson`);
  }
  await app.text('The text of the lessons is not kept.');
  await app.shot('dialog');
  cut.push(...(await app.overflowing()));
  await app.tap(`Regroup into ${tiers.length} lessons`, { settle: 2500 });
  // With its Undo button, the snack bar is a group labelled with its text.
  await app
    .button(`Regrouped "Level 7-9" into ${tiers.length} lessons.`, { role: 'group' })
    .waitFor();
  for (const [name] of tiers) await app.button(name).waitFor();
  await app.shot('regrouped');
  cut.push(...(await app.overflowing()));
  // Undo, once: the parts come back.
  await app.tap('Undo', { exact: true, settle: 1500 });
  await app.text('Regroup of "Level 7-9" undone.');
  await app.button('Level 7-9 (1–25)').waitFor();
  await app.button('Level 7-9 (26–50)').waitFor();
  await app.shot('undone');
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
};

export const checks = {
  'phone-regroup': regroup(chinese),
  'phone-regroup-korean': regroup(korean),
  'phone-dark-regroup': regroup(chinese),
  'phone-dark-regroup-korean': regroup(korean),
  'fold-regroup': regroup(chinese),
  'fold-regroup-korean': regroup(korean),
  'fold-dark-regroup': regroup(chinese),
  'fold-dark-regroup-korean': regroup(korean),
  'fold-side-regroup': regroup(chinese),
  'fold-side-regroup-korean': regroup(korean),
  'fold-side-dark-regroup': regroup(chinese),
  'fold-side-dark-regroup-korean': regroup(korean),
  'desktop-regroup': regroup(chinese),
  'desktop-regroup-korean': regroup(korean),
  'desktop-dark-regroup': regroup(chinese),
  'desktop-dark-regroup-korean': regroup(korean),
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [];
