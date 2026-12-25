// The Korean Basic Dictionary's page (lib/languages/korean/krdict/krdict_view.dart).

import { expect } from '../../../support/app.mjs';

/// The page before a download: whose dictionary it is, and that its tags'
/// English names are AI's (docs/ai-content.md). Screenshots it, and fails if
/// that isn't said or anything reaches past the window's edge.
async function krdictCredit(app) {
  await app.page.route('**/dictionaries/krdict-1.json', (route) =>
    route.fulfill({
      json: { format: 1, date: '2026-12-19', bytes: 11000000, sha256: '0'.repeat(64) },
    }));
  await app.tap('Add Lessons');
  await app.tap(/^Language/, { settle: 800 });
  await app.tap(/^Korean/, { role: 'menuitem', settle: 800 });
  await app.tap('Import from', { settle: 800 });
  await app.tap('Korean Basic Dictionary', { exact: true, settle: 1000 });
  await app.button(/^Download \(/).waitFor();
  // With a link in it, the text is a label, or plain text.
  const said = /translated by AI/;
  await app.page.getByLabel(said).or(app.page.getByText(said)).first()
    .waitFor({ state: 'attached', timeout: 10000 });
  await app.shot('credit');
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

export const checks = {
  'phone-krdict-credit': krdictCredit,
  'phone-dark-krdict-credit': krdictCredit,
  'fold-krdict-credit': krdictCredit,
  'desktop-krdict-credit': krdictCredit,
  'desktop-dark-krdict-credit': krdictCredit,
};

/// None: widget tests check the text.
export const ci = [];
