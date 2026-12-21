// Settings (lib/views/settings_view.dart): backup and restore.

import fs from 'node:fs';
import path from 'node:path';
import { expect } from '../../support/app.mjs';
import { out } from '../../support/profiles.mjs';

export const checks = {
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
    await app.button('Web check restore').waitFor();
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
