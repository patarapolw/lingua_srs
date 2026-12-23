// The AI settings an AI chat opens (lib/views/ai/ai_settings_dialog.dart).

import { expect } from '../../../support/app.mjs';

/// From a word's chat, with the link to where to get a DeepSeek API key.
async function aiSettings(app) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  const chip = app.page.getByRole('checkbox', { name: 'kanji', exact: true });
  if (app.touch) await chip.tap();
  else await chip.click();
  await app.page.waitForTimeout(800);
  // A button on a phone, only a label beside the rail.
  const word = app.button(/^行/).or(app.page.getByLabel(/^行/)).first();
  await word.waitFor({ timeout: 10000 });
  if (app.touch) await word.tap();
  else await word.click();
  await app.page.waitForTimeout(1200);
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1200 });
  await app.tap('More', { exact: true });
  await app.tap('AI settings', { role: 'menuitem', settle: 1000 });
  // Flutter's <a> for a link in a text has no href, so it has no link role.
  await app.page.locator('a', { hasText: 'DeepSeek API key' }).waitFor({ timeout: 5000 });
  await app.shot('ai-settings');
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

export const checks = Object.fromEntries(
  ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
    ['', 'dark-'].map((dark) => [`${size}-${dark}ai-settings`, aiSettings]),
  ),
);

/// None in CI: widget tests cover the dialog. These are for screenshots.
export const ci = [];
