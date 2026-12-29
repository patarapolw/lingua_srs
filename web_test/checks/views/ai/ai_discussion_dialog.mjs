// Asking a question again in an AI chat
// (lib/views/ai/ai_discussion_dialog.dart): a question whose request failed,
// and one that was answered.

import { expect, fill } from '../../../support/app.mjs';

const question = /What are the components of "行"/;

/// Answers every request to the AI by rejecting the key.
async function rejectKey(app) {
  await app.page.route('https://api.deepseek.com/**', (route) => {
    const headers = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    return route.fulfill({ status: 401, headers, body: 'Bad key' });
  });
}

/// Answers the AI's requests here, so nothing is sent: the first question
/// fails, and those after it are answered.
async function fakeDeepSeek(app) {
  let asked = 0;
  await app.page.route('https://api.deepseek.com/**', (route) => {
    const headers = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    if (!route.request().postDataJSON().stream || asked++ === 0) {
      return route.fulfill({ status: 503, headers, body: 'Service unavailable' });
    }
    const answer = '行 shows a crossroads, seen from above: a place where people **go**.';
    const chunk = { choices: [{ delta: { content: answer }, finish_reason: 'stop' }] };
    return route.fulfill({
      status: 200,
      contentType: 'text/event-stream; charset=utf-8',
      headers,
      body: `data: ${JSON.stringify(chunk)}\n\ndata: [DONE]\n\n`,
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

/// Fails if anything reaches past the window's edge.
async function fits(app) {
  const cut = await app.overflowing();
  expect(cut.length === 0, `past the screen's edge:\n  ${cut.join('\n  ')}`);
}

/// Opens the word editor on 行.
async function openWord(app) {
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
}

/// Asks about 行 in a new chat.
async function ask(app) {
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1200 });
  await app.tap(question);
  await app.tap('Send question', { settle: 2000 });
}

async function askAgain(app) {
  await fakeDeepSeek(app);
  await saveKey(app);
  await openWord(app);
  await ask(app);
  await app.button('Retry').waitFor({ timeout: 5000 });
  await app.shot('failed');
  await fits(app);
  await app.tap('Retry', { settle: 2000 });
  await app.button('Ask again').waitFor({ timeout: 5000 });
  await app.shot('answered');
  await fits(app);
  await app.tap('Ask again', { settle: 800 });
  await app.shot('in-the-field');
  await fits(app);
}

/// What each AI feature of a word shows when DeepSeek rejects the key: a chat,
/// *Split off another sense…*, and a hint, whose error is a snack bar. Each
/// has a way to enter a new key, which the next one needs.
async function keyRejected(app) {
  const newKey = async (opener, key) => {
    await app.tap(opener, { settle: 1000 });
    await fill(app, 'DeepSeek API key', key);
    await app.button('Save', { exact: true }).last().click();
    await app.page.waitForTimeout(1500);
  };
  await rejectKey(app);
  await saveKey(app);
  await openWord(app);
  await ask(app);
  await app.button('Enter new API key').waitFor({ timeout: 5000 });
  await app.shot('chat');
  await fits(app);
  await newKey('Enter new API key', 'second-key');
  await app.shot('chat-new-key');
  await app.button('Retry').waitFor({ timeout: 5000 });
  await app.tap('Close', { settle: 1000 });

  await app.tap('More word actions');
  await app.tap('Split off another sense…', { role: 'menuitem', settle: 1500 });
  await app.button('Enter new API key').waitFor({ timeout: 5000 });
  await app.shot('split');
  await fits(app);
  await newKey('Enter new API key', 'third-key');
  await app.button('Retry').waitFor({ timeout: 5000 });
  await app.shot('split-new-key');
  await app.tap('Cancel', { settle: 1000 });

  const hint = app.button(/^Suggest hint with AI \(sends vocabulary/).first();
  // Its section is collapsed, and below the fold on a phone.
  const { height } = app.page.viewportSize();
  const reach = async (target) => {
    for (let i = 0; i < 20; i++) {
      const box = await target.boundingBox({ timeout: 500 }).catch(() => null);
      if (box && box.y > 200 && box.y + box.height < height - 150) return;
      await app.scroll(100);
    }
  };
  const section = app.button(/^Hints/).first();
  await reach(section);
  await section.click();
  await app.page.waitForTimeout(700);
  await reach(hint);
  await hint.click();
  await app.button('AI settings').waitFor({ timeout: 8000 });
  await app.shot('hint');
  await fits(app);
}

export const checks = Object.fromEntries(
  ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
    ['', 'dark-'].flatMap((dark) => [
      [`${size}-${dark}ai-ask-again`, askAgain],
      [`${size}-${dark}ai-key-rejected`, keyRejected],
    ]),
  ),
);

/// None in CI: widget tests cover the buttons. These are for screenshots.
export const ci = [];
