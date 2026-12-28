// The lesson reader (lib/views/lesson/lesson_reader_view.dart).

import { expect } from '../../../support/app.mjs';
import { httpMediaLesson } from '../../../support/lessons.mjs';

/// A sample lesson says under its title that it was written with AI
/// (docs/ai-content.md).
async function sampleNote(app) {
  await app.tap('Greetings', { settle: 3000 });
  const frame = app.page.frameLocator('iframe').first();
  await frame.getByText('written with AI').waitFor({ timeout: 15000 });
  await app.shot('note');
}

/// #643: media with an http:// link is asked for over HTTPS, the images the
/// reader's page loads itself included, and a recording that can't be loaded
/// says so in a snack bar: in the reader, then on the back of a review's
/// card. Every request for the media fails. Screenshots both snack bars, and
/// fails if anything reaches past the window's edge.
async function httpMedia(app) {
  const asked = new Set();
  await app.page.context().route(/^https?:\/\/192\.0\.2\.1\//, (route) => {
    asked.add(route.request().url());
    return route.abort();
  });
  const waitForAsked = async (file) => {
    for (let i = 0; i < 40 && ![...asked].some((url) => url.endsWith(file)); i++) {
      await app.page.waitForTimeout(250);
    }
    expect(asked.has(`https://192.0.2.1/${file}`), `${file} not asked for over HTTPS: ${[...asked]}`);
  };
  const failed = "Couldn't play the recording";
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.importLessons([httpMediaLesson]);
  await app.lesson('Web check http media');
  await app.tap('Web check http media', { settle: 2000 });
  const play = app.page.frameLocator('iframe').first().locator('button.audio');
  await play.waitFor({ timeout: 15000 });
  await waitForAsked('markdown.png');
  await waitForAsked('html.png');
  if (app.touch) await play.tap();
  else await play.click();
  await app.text(failed);
  await waitForAsked('reader.mp3');
  await app.page.waitForTimeout(500);
  await app.shot('reader');
  const cut = await app.overflowing();

  await app.tap('Back', { settle: 1500 });
  await app.lesson('Web check http media');
  await app.page.getByRole('button', { name: 'Study', exact: true }).last().click();
  // Past the snack bar of the reader, which stays for 4 seconds.
  await app.page.waitForTimeout(5000);
  await app.tap(/Show Answer/, { settle: 2500 });
  await app.shot('review-autoplay');
  expect((await app.page.getByText(failed).count()) === 0, 'autoplay shows the message');
  await app.tap('Play Audio', { exact: true, settle: 0 });
  await app.text(failed);
  await waitForAsked('word.mp3');
  await app.page.waitForTimeout(500);
  await app.shot('review');
  cut.push(...(await app.overflowing()));
  const plain = [...asked].filter((url) => url.startsWith('http://'));
  expect(plain.length === 0, `asked for without encryption: ${plain}`);
  expect(cut.length === 0, `past the screen's edge:\n  ${[...new Set(cut)].join('\n  ')}`);
}

export const checks = {
  'phone-http-media': httpMedia,
  'phone-dark-http-media': httpMedia,
  'fold-http-media': httpMedia,
  'fold-side-http-media': httpMedia,
  'desktop-http-media': httpMedia,
  'desktop-dark-http-media': httpMedia,

  'phone-sample-ai-note': sampleNote,
  'phone-dark-sample-ai-note': sampleNote,
  'fold-sample-ai-note': sampleNote,
  'desktop-sample-ai-note': sampleNote,
  'desktop-dark-sample-ai-note': sampleNote,

  /// #421: in the reader, a spoiler is blurred until tapped.
  async 'phone-reader-spoiler'(app) {
    await app.tap('Greetings', { settle: 3000 });
    const frame = app.page.frameLocator('iframe').first();
    const spoiler = frame.locator('.spoiler, [class*=spoiler]').last();
    await spoiler.waitFor({ timeout: 15000 });
    await spoiler.scrollIntoViewIfNeeded();
    const filter = () => spoiler.evaluate((e) => getComputedStyle(e).filter);
    expect((await filter()).includes('blur'), `not blurred: ${await filter()}`);
    await app.shot('blurred');
    await spoiler.tap();
    await app.page.waitForTimeout(800);
    expect(!(await filter()).includes('blur'), `still blurred: ${await filter()}`);
    await app.shot('revealed');
  },
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'phone-http-media',
  'phone-reader-spoiler',
];
