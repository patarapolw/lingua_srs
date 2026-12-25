// The lesson reader (lib/views/lesson/lesson_reader_view.dart).

import { expect } from '../../../support/app.mjs';

/// A sample lesson says under its title that it was written with AI
/// (docs/ai-content.md).
async function sampleNote(app) {
  await app.tap('Greetings', { settle: 3000 });
  const frame = app.page.frameLocator('iframe').first();
  await frame.getByText('written with AI').waitFor({ timeout: 15000 });
  await app.shot('note');
}

export const checks = {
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
  'phone-reader-spoiler',
];
