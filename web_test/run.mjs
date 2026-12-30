// The web demo's checks (#277), run in a real browser on the built demo.
//
//   flutter build web --release --no-web-resources-cdn --base-href /
//   cd web_test && npm ci && node run.mjs [--all | check ...]
//
// With no arguments it runs the checks CI runs: those of what only a
// browser can show, such as fonts, the browser's storage, links and
// timing (#562). Widget tests in test/ cover the rest of the app's
// behaviour and layout. Every other check, at each size and in dark mode,
// runs by name, to screenshot a screen in a session, or all of them with
// --all.
//
// Checks are in checks/, in files that follow lib/ (checks/views/vocab/
// for lib/views/vocab/), and checks/demo/ for the site itself. Each file
// exports `checks`, by name, and `ci`, the names CI runs; support/ has
// what they share. A check is called with the App of its size and
// `{ newApp, url }`: newApp(kind) opens another browser profile, and url
// is where the demo is served.
//
// Each check gets a fresh browser profile, so it starts as a first visit,
// with the sample lessons. Three checks run at once (WEB_CHECK_JOBS),
// after the ones that time the page, which run alone. "Phone" checks run
// at a phone's size, with touch and an Android Chrome user agent, so
// Flutter lays out and behaves as on Android: it draws its own text with
// CanvasKit and the same fonts, so the layout matches a phone's; "fold"
// and "fold-side" checks do the same on a foldable unfolded, upright and
// on its side. A check named `<size>-dark-…` runs with the system in dark
// mode. Screenshots go to build/web_checks/. It uses the installed Chrome
// (CHROME_CHANNEL to pick another, such as msedge, or CHROME_PATH for a
// browser binary, such as a cloud session's /opt/pw-browsers Chromium).
// See docs/web-demo.md.

import { chromium } from 'playwright-core';
import fs from 'node:fs';
import path from 'node:path';

import { App, expect } from './support/app.mjs';
import { kindOf, out, profiles, root } from './support/profiles.mjs';
import { serve } from './support/server.mjs';

import * as docsImages from './checks/demo/docs_images.mjs';
import * as fonts from './checks/demo/fonts.mjs';
import * as site from './checks/demo/site.mjs';
import * as aiDiscussion from './checks/views/ai/ai_discussion_dialog.mjs';
import * as aiSettings from './checks/views/ai/ai_settings_dialog.mjs';
import * as lessonDetail from './checks/views/lesson/lesson_detail_view.mjs';
import * as lessonList from './checks/views/lesson/lesson_list_view.mjs';
import * as lessonReader from './checks/views/lesson/lesson_reader_view.mjs';
import * as sentencePool from './checks/views/sentence_pool_view.mjs';
import * as settings from './checks/views/settings_view.mjs';
import * as readingCards from './checks/views/study_view/reading_cards.mjs';
import * as review from './checks/views/study_view/review.mjs';
import * as splitUndo from './checks/views/vocab/split_undo.mjs';
import * as splitUpdate from './checks/views/vocab/split_update_dialog.mjs';
import * as vocabEdit from './checks/views/vocab/vocab_edit_dialog.mjs';
import * as vocabMerge from './checks/views/vocab/vocab_merge_dialogs.mjs';
import * as krdict from './checks/languages/korean/krdict_view.mjs';
import * as frenchAiQuestions from './checks/languages/french/french_ai_questions.mjs';
import * as japaneseAiQuestions from './checks/languages/japanese/japanese_ai_questions.mjs';
import * as wordSound from './checks/languages/word_sound.mjs';
import * as readingStyle from './checks/languages/mandarin/reading_style.mjs';
import * as jmdict from './checks/languages/japanese/jmdict_view.mjs';
import * as yamlImport from './checks/views/yaml_import_view.mjs';

const files = {
  'checks/demo/docs_images.mjs': docsImages,
  'checks/demo/fonts.mjs': fonts,
  'checks/demo/site.mjs': site,
  'checks/views/ai/ai_discussion_dialog.mjs': aiDiscussion,
  'checks/views/ai/ai_settings_dialog.mjs': aiSettings,
  'checks/views/lesson/lesson_detail_view.mjs': lessonDetail,
  'checks/views/lesson/lesson_list_view.mjs': lessonList,
  'checks/views/lesson/lesson_reader_view.mjs': lessonReader,
  'checks/views/sentence_pool_view.mjs': sentencePool,
  'checks/views/settings_view.mjs': settings,
  'checks/views/study_view/reading_cards.mjs': readingCards,
  'checks/views/study_view/review.mjs': review,
  'checks/views/vocab/split_undo.mjs': splitUndo,
  'checks/views/vocab/split_update_dialog.mjs': splitUpdate,
  'checks/views/vocab/vocab_edit_dialog.mjs': vocabEdit,
  'checks/views/vocab/vocab_merge_dialogs.mjs': vocabMerge,
  'checks/languages/french/french_ai_questions.mjs': frenchAiQuestions,
  'checks/languages/japanese/japanese_ai_questions.mjs': japaneseAiQuestions,
  'checks/languages/japanese/jmdict_view.mjs': jmdict,
  'checks/languages/korean/krdict_view.mjs': krdict,
  'checks/languages/word_sound.mjs': wordSound,
  'checks/languages/mandarin/reading_style.mjs': readingStyle,
  'checks/views/yaml_import_view.mjs': yamlImport,
};

/// Every check by name, from every file, and the names CI runs. A name in
/// two files, or a `ci` name no file has, stops the run before it starts.
const checks = {};
const ciNames = new Set();
const problems = [];
for (const [file, module] of Object.entries(files)) {
  for (const [name, check] of Object.entries(module.checks)) {
    if (name in checks) problems.push(`${name} is in two files, the second ${file}`);
    checks[name] = check;
  }
  for (const name of module.ci) {
    if (!(name in module.checks)) problems.push(`${file} runs ${name} in CI, which it doesn't have`);
    ciNames.add(name);
  }
}
if (problems.length) {
  console.error(problems.join('\n'));
  process.exit(2);
}

// ---------------------------------------------------------------- runner

const args = process.argv.slice(2);
const all = args.includes('--all');
const wanted = args.filter((arg) => arg !== '--all');
const unknown = wanted.filter((name) => !(name in checks));
if (unknown.length) {
  console.error(`No such check: ${unknown.join(', ')}. Checks: ${Object.keys(checks).join(', ')}`);
  process.exit(2);
}
if (!fs.existsSync(path.join(root, 'index.html'))) {
  console.error(`No build in ${root}: run flutter build web first (see the top of this file).`);
  process.exit(2);
}
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });

const server = await serve();
const url = `http://127.0.0.1:${server.address().port}/`;
const browser = await chromium.launch(
  process.env.CHROME_PATH
    ? { executablePath: process.env.CHROME_PATH }
    : { channel: process.env.CHROME_CHANNEL ?? 'chrome' },
);
/// Checks that time the page run alone, so others don't slow it down: Find
/// duplicates' freeze limit, and fonts that must arrive before text shows.
const alone = new Set(['phone-no-tofu', 'desktop-find-duplicates']);
/// How many of the other checks run at once, each in its own browser
/// profile (#457).
const jobs = Math.max(1, Number(process.env.WEB_CHECK_JOBS ?? 3));

let failed = 0;
async function run(name, check) {
  const contexts = [];
  const errors = [];
  /// [setup] runs on the new context before the page opens: to route its
  /// requests, say. [query] is added to the address, such as `?lang=ja`.
  const newApp = async (kind, { setup, query = '' } = {}) => {
    // A check named `<size>-dark-…` runs with the system in dark mode, which
    // the app follows.
    const context = await browser.newContext({
      ...profiles[kind],
      ...(name.includes('-dark-') ? { colorScheme: 'dark' } : {}),
    });
    contexts.push(context);
    await setup?.(context);
    context.setDefaultTimeout(10000);
    const page = await context.newPage();
    page.on('pageerror', (e) => errors.push(e.message));
    const app = new App(page, kind);
    app.check = name;
    await app.open(`${url}${query}`);
    return app;
  };
  const started = Date.now();
  try {
    await check(await newApp(kindOf(name)), { newApp, url });
    expect(errors.length === 0, `uncaught errors:\n  ${errors.join('\n  ')}`);
    console.log(`PASS ${name} (${((Date.now() - started) / 1000).toFixed(1)} s)`);
  } catch (error) {
    failed++;
    console.log(`FAIL ${name}: ${error.message.split('\n').slice(0, 6).join('\n  ')}`);
    for (const context of contexts) {
      for (const page of context.pages()) {
        await page.screenshot({ path: path.join(out, `${name}-failed.png`) }).catch(() => {});
      }
    }
  } finally {
    for (const context of contexts) await context.close();
  }
}

const selected = Object.entries(checks).filter(([name]) =>
  wanted.length ? wanted.includes(name) : all || ciNames.has(name),
);
for (const [name, check] of selected.filter(([name]) => alone.has(name))) {
  await run(name, check);
}
const queue = selected.filter(([name]) => !alone.has(name));
await Promise.all(
  Array.from({ length: jobs }, async () => {
    for (let next = queue.shift(); next; next = queue.shift()) await run(...next);
  }),
);
await browser.close();
server.close();
console.log(
  failed ? `${failed} failed; screenshots in ${out}` : `All passed; screenshots in ${out}`,
);
process.exit(failed ? 1 : 0);
