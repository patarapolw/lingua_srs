// Fonts: text never drawn as boxes while they load, and each Han
// language's own shapes.

import { expect } from '../../support/app.mjs';

async function codeFont(app) {
  const narrow = 'i'.repeat(20);
  const wide = 'W'.repeat(20);
  const notes = [
    '```yaml',
    'examples:',
    '  - target: "선물 주셔서 **감사합니다**."',
    '    meaning: "**Thank you** for the gift."',
    '```',
    '',
    '```',
    narrow,
    '```',
    '',
    '```',
    wide,
    '```',
  ];
  await app.importLessons([
    {
      name: 'code.md',
      text:
        '---\ntarget: ko\nmeaning: en\nvocabulary:\n  nouns:\n' +
        '    - target: 코드\n      meaning: code\n      notes: |\n' +
        notes.map((line) => `        ${line}\n`).join('') +
        '---\n\n# Code font\n',
    },
  ]);
  await app.lesson('Code font');
  await app.tap('Code font', { settle: 1500 });
  if (await app.button('View Vocabulary').count()) {
    await app.tap('View Vocabulary', { settle: 1500 });
  }
  await app.shot('code');
  // Each block is a text field to the page: empty, but as wide as its text.
  const blocks = await app.page.locator('textarea[data-semantics-role="text-field"]').all();
  expect(blocks.length === 3, `${blocks.length} code blocks shown, not 3`);
  const widths = [];
  for (const block of blocks.slice(1)) widths.push((await block.boundingBox()).width);
  expect(
    Math.abs(widths[0] - widths[1]) < 1,
    `code is not in a monospace font: ${narrow} is ${widths[0]} wide, ${wide} ${widths[1]}`,
  );
}

export const checks = {
  /// The sample lessons' Korean and Chinese text is drawn in its own font
  /// from the first frame that shows it, after each page load: never as
  /// boxes (tofu) while Flutter downloads the fonts for it. Google Fonts is
  /// slowed down here, so tofu would last long enough to be caught.
  async 'phone-no-tofu'(_, { newApp }) {
    const app = await newApp('phone', {
      setup: (context) =>
        context.route('https://fonts.gstatic.com/**', async (route) => {
          await new Promise((resolve) => setTimeout(resolve, 1500));
          await route.continue();
        }),
    });
    await app.steady('lessons');
    await app.tap(/^Vocab/, { role: 'tab', settle: 300 });
    await app.steady('vocab');
    await app.tap(/^Lessons/, { role: 'tab', settle: 300 });
    await app.tap('Study (', { settle: 300 });
    await app.steady('card');
  },

  /// #474: Japanese, Simplified and Traditional Chinese and Korean are each
  /// drawn with their own shapes of the Han characters: the page loads each
  /// language's Noto font from Google Fonts, the demo's as it opens and an
  /// imported lesson's as it is added, and the zoom of 直骨角今 is drawn
  /// with each.
  async 'phone-han-fonts'(_, { newApp }) {
    const requested = new Set();
    const app = await newApp('phone', {
      setup: (context) =>
        context.on('request', (request) => {
          const url = new URL(request.url());
          if (url.host === 'fonts.googleapis.com' && url.pathname === '/css2') {
            requested.add(url.searchParams.get('family'));
          }
        }),
    });
    const languages = [
      ['ja', /Japanese/],
      ['zh-CN', /Mainland/],
      ['zh-TW', /Taiwan/],
      ['ko', /Korean/],
    ];
    await app.importLessons(
      languages.map(([language]) => ({
        name: `shapes-${language}.md`,
        text:
          `---\ntarget: ${language}\nmeaning: en\nvocabulary:\n  nouns:\n` +
          `    - target: 直骨角今\n      meaning: shapes\n---\n\n# Shapes ${language}\n`,
      })),
    );
    await app.page.waitForTimeout(2000);
    for (const font of ['Noto Sans JP', 'Noto Sans SC', 'Noto Sans TC', 'Noto Sans KR']) {
      expect(requested.has(font), `${font} was not loaded; loaded: ${[...requested].join(', ')}`);
    }
    for (const [language, name] of languages) {
      await app.tap('Language:');
      await app.tap(name, { role: 'menuitem', settle: 1500 });
      await app.lesson(`Shapes ${language}`);
      await app.tap(`Shapes ${language}`, { settle: 1500 });
      if (await app.button('View Vocabulary').count()) {
        await app.tap('View Vocabulary', { settle: 1500 });
      }
      const zoom = /^Zoom characters\s+直骨角今(\s|$)/;
      const target = app.button(zoom).or(app.page.getByLabel(zoom)).first();
      await target.waitFor();
      await target.tap();
      await app.page.waitForTimeout(1500);
      await app.shot(`zoom-${language}`);
      await app.tap('Close');
      await app.tap('Back');
      if (await app.button('Back').count()) await app.tap('Back');
    }
  },
  /// Code is in a monospace font, as on Android: a block of narrow letters
  /// is as wide as one of as many wide letters. Screenshots a word's notes
  /// with code like an AI answer's.
  'phone-code-font': codeFont,
  'phone-dark-code-font': codeFont,
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'phone-no-tofu',
  'phone-han-fonts',
  'phone-code-font',
];
