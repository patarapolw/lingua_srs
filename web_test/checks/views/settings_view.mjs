// Settings (lib/views/settings_view.dart): backup and restore, and AI features.

import fs from 'node:fs';
import path from 'node:path';
import { expect } from '../../support/app.mjs';
import { out } from '../../support/profiles.mjs';

/// AI features, with the link to where to get a DeepSeek API key.
async function aiFeatures(app) {
  await app.tap('Settings');
  // Flutter's <a> for a link in a text has no href, so it has no link role.
  const link = app.page.locator('a', { hasText: 'DeepSeek API key' });
  const { height } = app.page.viewportSize();
  const shown = async () => {
    const box = (await link.count()) ? await link.first().boundingBox() : null;
    return box !== null && box.y > 0 && box.y + box.height < height * 0.7;
  };
  for (let i = 0; i < 30 && !(await shown()); i++) await app.scroll(height * 0.3);
  expect(await shown(), 'no link to the DeepSeek platform');
  await app.shot('ai-features');
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

/// About, with its links to the documentation website, and the page of the
/// dictionaries' sources.
async function docsLinks(app) {
  await app.tap('Settings');
  const { height } = app.page.viewportSize();
  // The last row of Settings, so it ends at the bottom.
  const last = app.button('Dictionary sources');
  const shown = async () => {
    const box = (await last.count()) ? await last.boundingBox() : null;
    return box !== null && box.y > 0 && box.y + box.height <= height;
  };
  for (let i = 0; i < 40 && !(await shown()); i++) await app.scroll(height * 0.3);
  expect(await shown(), 'Settings never scrolled to its links');
  await app.button('Learning your language').waitFor();
  await app.shot('docs-links');
  const cut = await app.overflowing();
  await app.tap('Dictionary sources', { settle: 1200 });
  await app.button('Tatoeba').waitFor();
  await app.shot('dictionary-sources');
  cut.push(...(await app.overflowing()));
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

/// The web version's note, with its line on Cloudflare's visit statistics
/// (#625) and the links under it.
async function webVersion(app) {
  await app.tap('Settings');
  const { height } = app.page.viewportSize();
  const links = app.button('View on GitHub');
  const shown = async () => {
    const box = (await links.count()) ? await links.boundingBox() : null;
    return box !== null && box.y > 0 && box.y + box.height < height * 0.9;
  };
  for (let i = 0; i < 40 && !(await shown()); i++) await app.scroll(height * 0.3);
  expect(await shown(), 'Settings never scrolled to the web version');
  await app.text('Cloudflare counts visits');
  await app.shot('web-version');
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

export const checks = {
  ...Object.fromEntries(
    ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
      ['', 'dark-'].flatMap((dark) => [
        [`${size}-${dark}ai-features`, aiFeatures],
        [`${size}-${dark}docs-links`, docsLinks],
        [`${size}-${dark}web-version`, webVersion],
      ]),
    ),
  ),

  /// #285: a backup made on a phone restores into a browser with no data.
  async 'phone-backup-restore'(app, { newApp }) {
    await app.importLessons([
      {
        name: 'web-check-restore.md',
        text:
          '---\ntarget: ko\nvocabulary:\n  nouns:\n    - ko: 복원\n' +
          '      en: restore\n      examples:\n        - ko: "**복원**했어요."\n' +
          '          en: "I **restored** it."\n---\n\n# Web check restore\n',
      },
    ]);
    await app.lesson('Web check restore');
    await app.tap('Settings');
    for (let i = 0; i < 2; i++) await app.scroll(500);
    const [download] = await Promise.all([app.page.waitForEvent('download'), app.tap('Back up')]);
    const backup = path.join(out, 'web-check-backup.json');
    await download.saveAs(backup);
    expect(fs.statSync(backup).size > 0, 'the backup is empty');

    const fresh = await newApp('phone');
    expect(
      (await fresh.page.getByRole('button', { name: 'Web check restore' }).count()) === 0,
      'a fresh browser already has the lesson',
    );
    await fresh.restore(backup);
    await fresh.button('Web check restore').waitFor({ timeout: 15000 });
    await fresh.shot('lessons');
  },
};

/// The checks CI runs: what only a browser can show (#562). The others
/// run by name, or with --all.
export const ci = [
  'phone-backup-restore',
];
