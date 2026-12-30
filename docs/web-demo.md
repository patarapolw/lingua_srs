# Web demo

The web demo is LinguaSRS in a browser, to try it without installing anything. It is at
<https://lingua-srs.polv.cc/>.

## What it has

- **Sample lessons** in Korean, Chinese and Japanese, three or four of each, written with AI
  ([AI-made content](ai-content.md)). The last one of each language has
  [reading cards](lesson-format/reading-cards.md). If you delete them, they don't come back.
- **Lessons and study** as in the app: reading, editing, importing files and ZIPs, the pools, Study
  activity, backup and restore.
- **AI chats and suggestions**, with your own DeepSeek API key.

A link can choose the language: <https://lingua-srs.polv.cc/?lang=ja> opens in Japanese, and `ko`
and `zh` in Korean and Chinese. Any language you have lessons in works, and others are ignored.

## What is different

- **No sync and no account.** Your lessons and progress are never sent anywhere.
- **Your data stays in the browser.** If you clear the site's data, it is deleted. Use *Back up* to
  keep a copy, which the app can restore.
- **Your DeepSeek key** is forgotten when the tab closes or reloads, unless you tick *Remember the
  key in this browser*. Then anyone who can use the browser can use the key. It is never in a
  backup.
- **AI requests** go straight from your browser to DeepSeek.
- **Text-to-speech** uses the browser's voices, so the languages depend on the browser and the
  system.
- **Folders** can't be imported. Files and ZIPs can.
- **New characters** can show as boxes for a moment, until their font is loaded.

The [privacy policy](privacy-policy.md#web-demo) says what the demo sends where. Settings and the
lesson list link to the app for Android and Windows.

## How it works in a browser

This and the rest of the page are for developers. `lib/services/web_demo.dart` decides what the demo
leaves out and adds, from `kIsWeb`. Tests turn it on with `WebDemo.debugEnabled`.

### Sample lessons

The samples are in `assets/demo/`, and `WebDemo.sampleLessons` lists them.

- **Each is added once** to a browser, which remembers it (`web_demo_seeded_samples`). A sample
  added to the list later also reaches returning visitors, but an edit to an old one doesn't. To
  reach them, add a new lesson.
- **The line saying that AI wrote it** is added to samples from before they had it, and keeps the
  visitor's edits (`WebDemo.addAiNotes`).
- **A word with 直 or 骨** is in one lesson of each language, to show the characters in that
  language's shape (#474).

`?lang=` (`WebDemo.linkedLanguage`) sets the language switch, and is then taken out of the address.
A region without lessons opens another region of the language: `zh-TW` opens the Mainland samples.

### The DeepSeek key

DeepSeek's API accepts requests from any site (checked 2026-12-22), so the page calls it directly, a
local `flutter run -d chrome` included. Answers can stream as in the app.

The key is kept in memory only (#632), because DeepSeek's
[terms](https://cdn.deepseek.com/policies/en-US/deepseek-open-platform-terms-of-service.html) (2.2)
say not to expose a key "in browser or other client-side code". They don't say whether that covers
people entering their own key in a web page. The demo tells visitors about the term beside the
field.

- **The other ways are no better:** a userscript would keep the key in the browser too, and with a
  server, visitors would share their key with us, which 2.2 also forbids.
- **A remembered key** is encrypted by flutter_secure_storage, but the key it is encrypted with is
  beside it in local storage. Unticking the box and saving deletes it.

### Storage

Everything is in the browser's IndexedDB, the lessons' Markdown too. Lessons, words and sentences
are a database of their own, `lingua_srs_library` (#486), with a record for each, so a save writes
only what changed.

- **Not sembast**, which the apps use: sembast_web took about 15 s to save an import of 3,000 words.
  `IndexedDbLibraryRecords` uses IndexedDB's own records.
- **On the page's thread**, as the web has no background isolate. A save compares records in slices
  between frames.
- **Older visitors:** the first load moves their library from the preferences.

### Fonts

Flutter draws the page with Roboto, which has no Korean, Chinese or Japanese. It downloads Noto
fonts from Google Fonts for the characters it lacks, after every page load.

- **No boxes at the start:** `lib/services/fallback_fonts.dart` loads the fonts for the language
  shown, and for the app's symbols (`FallbackFonts.appSymbols`), before the demo opens. It waits 3
  seconds at most.
- **The right shapes of characters** (#474): by itself, Flutter picks one Chinese, Japanese or
  Korean font for the whole page. `lib/services/han_fonts.dart` loads a font for each such language
  in the library, only the parts it needs. `HanLanguageScope` puts it first, and sets the text's
  locale.
- **Fonts decoded once:** Flutter registers all fonts again whenever one is added, which took over a
  second of each page load. `lib/services/typeface_cache_web.dart` keeps the decoded ones. It
  replaces two functions of CanvasKit. If a Flutter update renames them, fonts are slow again, and
  its test fails.
- **Code:** `lib/services/monospace_font.dart` loads Droid Sans Mono as `monospace`, which Flutter
  on the web doesn't know.

### Reader, images and links

- **The reader and the editor** are iframes (webview_all), with the same page and script as the
  app's WebView. YouTube videos are meant to play there, which hasn't been tried yet.
- **Images in notes** are `<img>` elements if their site sends no CORS headers, as most don't. The
  app can't read or save those, so the browser's cache keeps them.
- **Links to the app** (#447) open [GitHub
  Releases](https://github.com/patarapolw/lingua_srs/releases/latest) in a new tab, from Settings
  and from a card on the lesson list. Closing the card is kept in the browser. Once the app is on
  Google Play (#269), link it in the same places.

## Where its data lives

A browser keeps data for each host, not for each path. The demo has a host of its own, so that no
other page can read or clear its data. Serve nothing else from it: the [docs site](website.md) has
its own address.

## Building and running it

```bash
flutter run -d chrome
flutter build web --release --no-web-resources-cdn --base-href /
```

`--no-web-resources-cdn` bundles CanvasKit instead of loading it from Google. A first visit
downloads about 11 MB, or 3.7 MB compressed. `web/index.html` preloads the files that Flutter would
ask for one after another.

## Testing it

| Test | What it checks |
| --- | --- |
| `test/services/web_demo_test.dart` | The demo's own behavior, with the other tests |
| `test/services/web_smoke_test.dart` | Opens the pages that once failed on the web, without the samples |
| `test/services/storage/indexed_db_preferences_store_test.dart` | The preferences in IndexedDB, and the move from localStorage |
| `test/services/storage/library_store_web_test.dart` | The library's database |
| `test/services/typeface_cache_web_test.dart` | That a font is decoded once, and that CanvasKit still has the functions that are replaced |

All but the first run in Chrome, with `flutter test --platform chrome <file>`. CI's `check (chrome)`
job runs them on every pull request. It needs GTK and Rust too, for super_clipboard's build hook.

### Checks in a real browser

`web_test/` opens the built demo in Chrome with Playwright, as a visitor would. Build the demo
first, then run in `web_test/`:

```sh
npm ci
node run.mjs
```

- **Which checks run:** those of CI. `--all` runs every check, and a name runs that one.
- **Where they are:** in `checks/`, in files that follow `lib/`, with `checks/demo/` for the site
  itself. Each file exports its `checks`, and in `ci` the names of those CI runs.
- **How they run:** each in a fresh profile, three at once (`WEB_CHECK_JOBS`). `phone-no-tofu` and
  `desktop-find-duplicates` measure time, so they run alone first.
- **Screenshots** go to `build/web_checks/`. Those of the README and this website come from the demo
  too ([Screenshots](website.md#screenshots)).
- **In a cloud session**, set `CHROME_PATH` (AGENTS.md, *Cloud sessions*).

CI's `web` job runs its checks on every pull request, and keeps the screenshots as `web-checks` if
one fails. The demo is deployed from `main`, so this catches what breaks it.

### What CI checks

Only what a widget test can't show (#562):

- **Studying:** the review counter isn't cut off (`phone-long-counter`), and the Japanese samples
  work and reach older visitors (`phone-japanese-samples`).
- **Data:** backup and restore, importing through the file picker, and moving an old library
  (`phone-library-moved`).
- **Fonts:** each language has its own characters (`phone-han-fonts`), and nothing shows as boxes
  when Google Fonts is slow (`phone-no-tofu`).
- **Pages and links:** `?lang=` (`phone-lang-link`), the links to the app (`phone-app-link`),
  spoilers, Ctrl+Z after a review, and the icons.
- **Speed:** *Find duplicates*, and that preloaded files are downloaded once
  (`phone-startup-requests`).

The other checks step through screens to screenshot them. To look at a change to the UI, run
`phone-study-and-screens`, `fold-screens`, `fold-side-screens` and `desktop-screens`: they have the
lesson list, Settings and Add Lessons at each size.

### Timing Find duplicates

*Find duplicates* runs on the page's thread, so its check measures how long the page freezes. The
limit is 1 s (`WEB_CHECK_FREEZE_MS`), with 3,000 made-up words (`WEB_CHECK_WORDS`).

To time it on real words, give a backup in `WEB_CHECK_BACKUP`. It is restored in a profile that is
thrown away, and each language is timed. About 11,000 words froze the page for 0.4 s at most.

### Phone checks without a phone

Flutter draws the page itself, with its own fonts, so a small window in desktop Chrome looks as it
does on Android.

- **Sizes:** 360 × 740 for a phone, and 750 × 832 and 832 × 750 for an unfolded foldable (`fold` and
  `fold-side`).
- **Touch and an Android user agent** are set too. Otherwise Flutter shows keyboard shortcuts.
- **A real phone is needed** only for what comes from the system: voices, the file picker, the
  keyboard and the icon on the home screen.

The script turns on Flutter's accessibility elements, and finds buttons by name, as a screen reader
would.

## The dictionaries it hosts

The apps and the demo download the dictionaries from `https://lingua-srs.polv.cc/dictionaries/`,
since a browser can't read them from their own sites. Each deploy downloads the source, converts it,
and writes a file with its date, size and SHA-256 beside it.

| | JMdict | Korean Basic Dictionary | Wiktionary |
| --- | --- | --- | --- |
| Source | `www.edrdg.org` | `krdict.korean.go.kr`, about 85 MB | [Kaikki](https://kaikki.org/dictionary/)'s extracts, 660 MB |
| Scripts | `tool/jmdict/` | `tool/krdict/` | `tool/wiktionary/` |
| File | `jmdict-2.jsonl.gz`, about 10 MB | `krdict-1.jsonl.gz`, about 12 MB | One for each language, such as `wiktionary-spanish-1.jsonl.gz`, 35 MB in all |
| License | [CC BY-SA 4.0](https://www.edrdg.org/edrdg/licence.html) | [CC BY-SA 2.0 KR](https://krdict.korean.go.kr/kor/kboardPolicy/copyRightTermsInfo) | [CC BY-SA 4.0](https://en.wiktionary.org/wiki/Wiktionary:Copyrights) |

In each folder, `fetch.sh` downloads and `build.dart` converts.

- **If a source is down**, the copy already deployed is kept. If there is none, a deploy fails
  without JMdict, and goes on without the others.
- **If a download can't be converted**, the deploy fails, so that the bug isn't hidden.
- **A local build** has no dictionaries until the scripts are run on it.

### Licenses

The licenses cover the converted files and the lessons made from them, not the app's code, which is
under the MIT license. Each dictionary is credited on its page, in *Settings → About* and in the
README.

- **JMdict** asks for the newest version at least once a month, so `web-demo.yml` also deploys every
  Monday.
- **Tatoeba**, whose example sentences JMdict has (CC BY 2.0 FR), asks for each author's name. Each
  sentence links to its page there, which has it.
- **Wiktionary** asks for credit, a link and a note of changes. Each word links to its page.
  Quotations from published works have their own copyright, so they are left out.

### The Korean Basic Dictionary

The source is the full export in JSON (*사전 전체 내려받기*), which needs no key. The file keeps English
meanings, definitions in Korean and English, up to three examples a meaning, Hanja, conjugated forms
and tags. Entries that only point to another word are left out. The tags are in Korean only, so
their English names (`krdict_names.dart`) are the app's.

The export is in alphabetical order. The converter puts the common words of each level first
(`krdict_order.dart`), by how many of the examples in the file use them.

GitHub often can't reach krdict's site. The copy already deployed is then kept, and its words are
put in order again, so a change to the order doesn't wait for the site.

### Wiktionary

Kaikki rebuilds its files about once a month. `fetch.sh` downloads one only if it or the converter
has changed since the last deploy, which `key` in the JSON file tells. With four cores, a deploy
takes a minute and a half longer if every file has changed.

Kaikki plans to [remove these files](https://github.com/tatuylonen/wiktextract/issues/1178) in favor
of one with every language, 3 GB compressed. If a deploy warns that a file is gone, the deployed
copy stays, and the script needs the raw file. The converter reads both.

The data needs some care, which the converter takes:

- **Mandarin and Cantonese** are both made from the Chinese file. Their examples are kept only with
  pinyin or Jyutping, since some are in Hokkien or Wu without saying so.
- **Simplified forms** are missing for most characters, so the one most words have is taken. This is
  wrong for a few readings, such as 乾 *qián*, given as 干.
- **Bold in examples** is sometimes inside another word (*in* in *sind*). Those places are left out.
- **Italian and Portuguese** inflected forms, some 38,000, are found by how their meaning is worded,
  since they have no tag.

### When a dictionary's format changes

The number in a file's name is its format (`JmdictHeader.format`, `KrdictHeader.format`,
`WiktionaryHeader.format`). An app reads only the format it was built for. With the number in the
name, the old and the new file can both be on the site.

A deploy replaces the whole site, and makes only the newest format. So if a released app reads the
old one, keep it on the site too:

- have `fetch.sh` go on making it, which keeps it up to date, as JMdict's license asks; or
- have it copy the file from the site, as it does when a source is down.

A format that no release has read can just go. `test/services/dictionary/dictionary_store_test.dart`
names the files, and fails when a number changes.

### Testing on a whole dictionary

After changing how lessons are made, make lessons of every tag of the real files:

```sh
JMDICT_FILE=<jmdict-2.jsonl.gz> flutter test test/languages/japanese/jmdict/jmdict_real_test.dart
KRDICT_FILE=<krdict-1.jsonl.gz> flutter test test/languages/korean/krdict/krdict_real_test.dart
WIKTIONARY_FOLDER=<folder fetch.sh filled> flutter test test/services/dictionary/wiktionary/wiktionary_real_test.dart
```

`WIKTIONARY_LANGUAGES=es,yue` tests only some of Wiktionary's languages.

## Deploying it

The demo is a Cloudflare Worker that only serves the files of `build/web`, and runs no code. It is
set up in `tool/web_demo/wrangler.jsonc`.

- **On every push to `main`**, the `deploy` job of `ci.yml` deploys the build that the web checks
  ran on, once all of CI has passed.
- **When a release is published**, `web-demo.yml` builds `main` again and deploys it, without the
  checks. The commit now has its tag, so *About* shows the version alone. It builds `main`, not the
  tag, so a release of an older commit doesn't take the demo back.
- **By hand**, run the same workflow: *Actions → Web demo → Run workflow*.

Cloudflare's own build isn't used, as it has no Flutter.

### Addresses, logs and statistics

- **`workers.dev` and preview addresses** are off. They would be other hosts, with data apart from
  the demo's.
- **Request logs** are off, as the [privacy policy](privacy-policy.md#web-demo) says.
- **Cloudflare Web Analytics** is on (#625). Cloudflare adds its script to the page, and it is set
  in the dashboard, not in the config. It leaves out visitors in the European Economic Area, the UK
  and Switzerland (*Enable, excluding visitor data in the EU*). The privacy policy says so: change
  the two together.

### Setting it up once

The first deploy creates the Worker, and the DNS record and certificate of its domain.

1. Create an API token from the *Edit Cloudflare Workers* template, for the account and the zone of
   the demo's domain (the custom domain in `wrangler.jsonc`).
2. Add it to the repository's *Settings → Secrets and variables → Actions* as
   `CLOUDFLARE_API_TOKEN`, and the account ID as `CLOUDFLARE_ACCOUNT_ID`. Never commit either.
3. Make sure that the zone has no DNS record for the demo's host yet. A custom domain can't be added
   over a CNAME.
4. Run the workflow by hand, as above.
