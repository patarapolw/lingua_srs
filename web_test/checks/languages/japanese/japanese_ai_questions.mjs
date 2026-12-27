// The questions suggested in AI chats about Japanese
// (lib/languages/japanese/japanese_ai_questions.dart, #639): a kanji on its
// own, a verb in kanji and a word in kana, from the sample lessons.

import { expect, fill } from '../../../support/app.mjs';

const components = /What are the components of "行"/;

/// Answers the AI's requests here, so nothing is sent: a chat's answer is
/// streamed, and the questions it suggests come as JSON.
async function fakeDeepSeek(app) {
  await app.page.route('https://api.deepseek.com/**', (route) => {
    const headers = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    if (route.request().postDataJSON().stream) {
      const answer = '行 shows a crossroads, seen from above: a place where people **go**.';
      const chunk = { choices: [{ delta: { content: answer }, finish_reason: 'stop' }] };
      return route.fulfill({
        status: 200,
        contentType: 'text/event-stream; charset=utf-8',
        headers,
        body: `data: ${JSON.stringify(chunk)}\n\ndata: [DONE]\n\n`,
      });
    }
    const content = JSON.stringify({
      questions: ['Which reading of 行 is more common?', 'What does its radical mean?'],
    });
    return route.fulfill({
      status: 200,
      contentType: 'application/json; charset=utf-8',
      headers,
      body: JSON.stringify({ choices: [{ message: { content }, finish_reason: 'stop' }] }),
    });
  });
}

/// Saves a made-up key in Settings, so that a chat can be asked.
async function saveKey(app) {
  await app.tap('Settings');
  const key = app.page.getByRole('textbox', { name: 'DeepSeek API key' }).first();
  // Well inside the window: a click on one at its edge can miss it.
  const { height } = app.page.viewportSize();
  for (let i = 0; i < 20; i++) {
    const box = await key.boundingBox({ timeout: 500 }).catch(() => null);
    if (box && box.y > 100 && box.y + box.height < height - 100) break;
    await app.scroll(200);
  }
  await fill(app, 'DeepSeek API key', 'fake-key');
  await app.tap('Save', { exact: true, settle: 1500 });
  await app.button('Study (').waitFor({ timeout: 20000 });
}

/// Opens the AI chat about [word], found in the Vocab Pool by the chip of its
/// [section].
async function openChat(app, word, section) {
  await app.tap('Language:');
  await app.tap(/Japanese/, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  const chip = app.page.getByRole('checkbox', { name: section, exact: true });
  if (app.touch) await chip.tap();
  else await chip.click();
  await app.page.waitForTimeout(800);
  const name = new RegExp(`^${word}`);
  // A button on a phone, only a label beside the rail.
  const row = app.button(name).or(app.page.getByLabel(name)).first();
  for (let i = 0; i < 10 && !(await row.isVisible()); i++) await app.scroll(250);
  await row.waitFor({ timeout: 10000 });
  if (app.touch) await row.tap();
  else await row.click();
  await app.page.waitForTimeout(1200);
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1200 });
}

/// Fails if anything reaches past the window's edge.
async function fits(app) {
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

/// A kanji: a new chat, which calls it a kanji and shows all its questions, and
/// the questions after an answer.
async function kanji(app) {
  await fakeDeepSeek(app);
  await saveKey(app);
  await openChat(app, '行', 'kanji');
  await app.text(components);
  await app.text('Ask a question about this kanji or sentence.');
  await app.shot('new-chat');
  await fits(app);
  await app.tap(components);
  await app.tap('Send question', { settle: 2500 });
  // Open on a wide window, collapsed on a phone.
  const suggested = app.page.getByText(/What does its radical mean/).first();
  if (!(await suggested.isVisible())) await app.tap('Suggested next questions', { settle: 1000 });
  await suggested.waitFor({ timeout: 5000 });
  await app.shot('after-answer');
  await fits(app);
}

/// A word: a new chat, which has the shared questions, and *More…* with
/// Japanese's own after them, to the last one.
const wordChat = (word, section, own) => async (app) => {
  await openChat(app, word, section);
  await app.shot('new-chat');
  await app.tap('More…', { settle: 1000 });
  await app.shot('more');
  await fits(app);
  await app.scroll(600);
  await app.text(own);
  await app.shot('more-end');
  await fits(app);
};

const kinds = {
  kanji,
  verb: wordChat('食べる', 'verbs', /How does "食べる" conjugate/),
  kana: wordChat('すし', 'nouns', /Is "すし" also written in kanji/),
};

export const checks = Object.fromEntries(
  ['phone', 'phone-dark', 'fold', 'fold-dark', 'fold-side', 'fold-side-dark', 'desktop', 'desktop-dark'].flatMap(
    (size) =>
      Object.entries(kinds).map(([kind, check]) => [`${size}-ai-questions-${kind}`, check]),
  ),
);

/// None in CI: widget tests cover the questions. These are for screenshots.
export const ci = [];
