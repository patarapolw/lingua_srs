// Asking a question again in an AI chat
// (lib/views/ai/ai_discussion_dialog.dart): a question whose request failed,
// and one that was answered. The days a chat's messages were sent. And changes
// to a word that an answer suggests, opened in the dialog that
// updates it.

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

/// Opens the word editor on 行, or on another [word] of the part of speech
/// [pos].
async function openWord(app, { word = '行', pos = 'kanji', language = /Japanese/ } = {}) {
  await app.tap('Language:');
  await app.tap(language, { role: 'menuitem', settle: 1500 });
  await app.tap(/^Vocab/, { role: 'tab', settle: 700 });
  const chip = app.page.getByRole('checkbox', { name: pos, exact: true });
  if (app.touch) await chip.tap();
  else await chip.click();
  await app.page.waitForTimeout(800);
  // A button on a phone, only a label beside the rail.
  const name = new RegExp(`^${word}`);
  const row = app.button(name).or(app.page.getByLabel(name)).first();
  await row.waitFor({ timeout: 10000 });
  if (app.touch) await row.tap();
  else await row.click();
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

/// Asks about 行 on three days, then shows the day lines of its chat, its date
/// among the Earlier and Related discussions of 行く, and in Recent Discussions.
async function days(app) {
  const at = (days, time) => {
    const date = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    date.setHours(...time, 0, 0);
    return date;
  };
  const dates = [at(78, [9, 14]), at(1, [20, 30]), at(0, [0, 5])];
  await fakeDeepSeek(app);
  await saveKey(app);
  await openWord(app);
  await app.page.clock.setFixedTime(dates[0]);
  await ask(app);
  await app.tap('Retry', { settle: 2000 });
  for (const date of dates.slice(1)) {
    await app.page.clock.setFixedTime(date);
    await app.button('Ask again').waitFor({ timeout: 5000 });
    await app.button('Ask again').click();
    await app.page.waitForTimeout(800);
    await app.tap('Send question', { settle: 2500 });
  }
  await app.shot('latest');
  await fits(app);
  await app.scroll(-3000);
  await app.shot('first');
  await fits(app);
  await app.tap('Close', { settle: 1000 });
  await app.tap('Cancel', { settle: 1000 });

  // Later on, so that the lists show a date and not *Today*.
  await app.page.clock.setFixedTime(at(-40, [12, 0]));
  await openWord(app, { word: '行く', pos: 'verbs' });
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1200 });
  await app.shot('earlier');
  await fits(app);
  await app.tap('Related discussions', { settle: 1200 });
  await app.shot('related');
  await fits(app);
  await app.page.keyboard.press('Escape');
  await app.page.waitForTimeout(800);
  await app.tap('Close', { settle: 1000 });
  await app.tap('Cancel', { settle: 1000 });
  await app.tap(/Discussions/, { role: 'tab', settle: 1000 });
  await app.shot('recent');
  await fits(app);
}

/// What an answer suggests for each kind of entry: a word's Hanja and meaning, the
/// kanji of a word in kana, and the readings of a kanji. What is `typed` in the word
/// editor first makes an entry that is wrong, or that was added without readings.
const suggested = {
  hanja: {
    word: '감사합니다',
    pos: 'expressions',
    language: /Korean/,
    asked: /mnemonic/,
    text: '**감사합니다** is built on 감사 (感謝), "gratitude". The entry has no Hanja yet.',
    changes: { meaning: 'thank you (polite)', hanja: '感謝합니다' },
  },
  // An entry whose Hanja is that of another word: typed in first.
  'wrong-hanja': {
    word: '감사합니다',
    pos: 'expressions',
    language: /Korean/,
    asked: /mnemonic/,
    unfold: /Other forms/,
    typed: { Hanja: '監査합니다' },
    text: 'The 감사 of **감사합니다** is 感謝, "gratitude". The saved Hanja, 監査, is "audit".',
    changes: { hanja: '感謝합니다' },
  },
  kanji: {
    word: 'はじめまして',
    pos: 'expressions',
    asked: /mnemonic/,
    text: '**はじめまして** comes from 初め, "the first time". It is also written 初めまして.',
    changes: { kanji: '初めまして' },
  },
  'kanji-entry': {
    word: '行',
    pos: 'kanji',
    asked: /What are the components/,
    typed: { "On'yomi": '', "Kun'yomi": '' },
    text: '**行** is a picture of a crossroads. The entry has no readings yet.',
    changes: { onyomi: 'コウ / ギョウ', kunyomi: 'い.く / おこな.う' },
  },
};

/// An answer that suggests changes to a word ([suggested]): its button, and the
/// dialog it opens, before saving, after, and opened again.
const entryChanges = (kind) => async (app) => {
  const { word, pos, language, asked, unfold, typed = {}, text, changes } = suggested[kind];
  const fields = Object.entries(changes).map(([name, value]) => `  ${name}: "${value}"\n`);
  const answer = [
    text,
    '<details>\n<summary>Entry changes</summary>',
    `\`\`\`yaml\nentry_changes:\n${fields.join('')}\`\`\``,
    '</details>',
  ].join('\n\n');
  await app.page.route('https://api.deepseek.com/**', (route) => {
    const headers = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    if (!route.request().postDataJSON().stream) {
      return route.fulfill({ status: 503, headers, body: 'Service unavailable' });
    }
    const chunk = { choices: [{ delta: { content: answer }, finish_reason: 'stop' }] };
    return route.fulfill({
      status: 200,
      contentType: 'text/event-stream; charset=utf-8',
      headers,
      body: `data: ${JSON.stringify(chunk)}\n\ndata: [DONE]\n\n`,
    });
  });
  await saveKey(app);
  await openWord(app, { word, pos, language });
  if (Object.keys(typed).length) {
    if (unfold) await app.tap(unfold, { settle: 800 });
    for (const [name, value] of Object.entries(typed)) {
      await app.page.getByRole('textbox', { name }).locator('visible=true').last().click();
      await app.page.waitForTimeout(300);
      await app.page.keyboard.press('Control+A');
      await app.page.keyboard.press('Delete');
      if (value) await app.page.keyboard.type(value);
    }
    await app.button('Save', { exact: true }).last().click();
    await app.page.waitForTimeout(1200);
    const row = app.button(new RegExp(`^${word}`)).or(app.page.getByLabel(new RegExp(`^${word}`)));
    if (app.touch) await row.first().tap();
    else await row.first().click();
    await app.page.waitForTimeout(1200);
  }
  await app.tap('More word actions');
  await app.tap('Ask AI', { role: 'menuitem', settle: 1200 });
  await app.tap(asked);
  await app.tap('Send question', { settle: 2500 });
  const update = `Update "${word}"`;
  await app.button(update).waitFor({ timeout: 5000 });
  await app.shot('answer');
  await fits(app);
  await app.tap(update, { settle: 1200 });
  await app.text(/Filled in by the AI/);
  await app.shot('dialog');
  await fits(app);
  await app.button('Save', { exact: true }).last().click();
  await app.page.waitForTimeout(1200);
  // Saved: the word can still be updated from the answer.
  await app.button(update).waitFor({ timeout: 5000 });
  await app.shot('saved');
  await fits(app);
  await app.tap(update, { settle: 1200 });
  await app.shot('again');
  await fits(app);
};

export const checks = Object.fromEntries(
  ['phone', 'fold', 'fold-side', 'desktop'].flatMap((size) =>
    ['', 'dark-'].flatMap((dark) => [
      [`${size}-${dark}ai-ask-again`, askAgain],
      [`${size}-${dark}ai-key-rejected`, keyRejected],
      [`${size}-${dark}ai-days`, days],
      ...Object.keys(suggested).map((kind) => [
        `${size}-${dark}ai-entry-changes-${kind}`,
        entryChanges(kind),
      ]),
    ]),
  ),
);

/// None in CI: widget tests cover the buttons. These are for screenshots.
export const ci = [];
