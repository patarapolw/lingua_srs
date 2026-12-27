# Web demo

The web demo is LinguaSRS in a browser, to try the flashcards and lesson management without installing anything. It is served at <https://lingua-srs.polv.cc/>.

## What it has

- A first visit starts with sample lessons (`assets/demo/`): a Korean unit, a Chinese one and a Japanese one, of three or four lessons each. The last lesson of each unit (*Reading Hanja*, *Reading pinyin*, *Reading kanji*) turns on [reading cards](lesson-format/reading-cards.md) with `cards:`; the others leave them off, as a new lesson does. Each of those lessons also has a word with 直 or 骨 (直す, 骨头, 정직), whose cards show the character in that language's shape (#474). Each says under its title that it was written with AI ([AI-made content](ai-content.md)); samples a browser got before they said so are given the line on the next visit, with the visitor's own edits kept (`WebDemo.addAiNotes`). A sample is added to a browser once, so a later edit to it only reaches new visitors: to reach the others, add a new lesson. Deleting them does not bring them back. The demo remembers which samples it added (`web_demo_seeded_samples`), so a sample added to `WebDemo.sampleLessons` later is added on a returning visitor's next load too, beside their own lessons and without changing the language they had picked: the Japanese unit for visitors from before it, whose browsers only kept that the first four samples were added (`web_demo_seeded`).
- A link can choose the language it opens on with `?lang=`: <https://lingua-srs.polv.cc/?lang=ja> for Japanese, `ko` for Korean, `zh` for Chinese (`WebDemo.linkedLanguage`).
  - It picks the language in the language switch, as the visitor would, so later visits without `lang` stay on it. `lang` is then taken out of the address, so a reload stays on a language the visitor switches to afterwards.
  - Any language the visitor has lessons in works. A region they have no lessons in opens another region of the language (`zh-TW` opens the Mainland Mandarin samples), and a language they have none in is ignored.
- Everything else of the apps' lessons and study: the reader and the lesson editor, import of files and ZIP archives, the Vocab and Sentence Pools, study activity, backup and restore.
- AI chats and suggestions with the visitor's own DeepSeek API key (#443), as in the apps.

## What is different

- **AI goes straight from the browser to DeepSeek.** DeepSeek's API answers the browser's CORS preflight for any origin, echoing it back (checked 2026-12-22 for the demo's, localhost and others), so a local `flutter run -d chrome` reaches it too, so the page calls `api.deepseek.com` with `fetch`, as the apps call it, and no server or userscript is in between. `http`'s `BrowserClient` reads the body as a stream, so replies can stream as they do in the apps.
- **The DeepSeek key is kept only until the tab closes or reloads**, in memory (#632), unless the
  visitor ticks *Remember the key in this browser* under the key field.
  - **Why:** DeepSeek's
    [terms](https://cdn.deepseek.com/policies/en-US/deepseek-open-platform-terms-of-service.html)
    (2.2) say not to expose an API key "in browser or other client-side code". They don't say
    whether that covers a person entering their own key in a web page, so the demo keeps it as
    briefly as it can, and tells the visitor about the term beside the field. A userscript would
    keep the key in the browser too, and a server in between would have visitors share it with us,
    which 2.2 also says not to do.
  - **Remembered:** flutter_secure_storage encrypts it with WebCrypto and keeps it in the site's
    local storage, beside the key it is encrypted with, so anyone who can use the browser can use
    it. A key saved before there was a checkbox stays, with the box ticked. Unticking it and saving
    deletes the key from the browser's storage.
  - Back up leaves it out, as in the apps, and a restore doesn't change it.
- **No sync and no sign-in.** The demo has no account and no server of its own, so it needs no Worker and no API guarding, and lessons and progress are never sent anywhere. Settings says so in place of its Sync section.
- **Data stays in the browser**, in its IndexedDB storage for the site: lesson Markdown too, which the apps keep as files. Clearing the site's data deletes it. Use *Back up* to keep a copy; the apps can restore it.
- **The library is a database of its own**, as in the apps (#486): lessons, shared vocab and sentences are kept as a record each, in IndexedDB (`lingua_srs_library`, an object store per kind of record), so a save writes only the records that changed. The apps keep the same records in a sembast database; on the web the records are IndexedDB's own (`IndexedDbLibraryRecords`), as sembast_web, which keeps a log of entries, took about 15 s to save an import of 3000 words. Before, each was one preference holding all of it, written whole on every save. A visitor from before keeps their library: the first load moves it from the preferences. The apps run the database in a background isolate; the web has none, so it runs on the page's thread, and a save compares records in slices between frames.
- **Text-to-speech uses the browser's voices** (Web Speech, through flutter_tts), not Google Translate's online voice. Which languages can be spoken depends on the browser and the system.
- **The reader and editor are iframes.** The apps show them in a WebView; on the web, webview_all draws the same page into an iframe, with the same script and messages. YouTube videos are meant to play in that iframe; this has not been tried yet.
- **Images in notes** are shown by the browser in an `<img>` element when their site sends no CORS headers, which most image sites do not. The app cannot read such an image itself, so it is not cached; the browser's own cache keeps it.
- **Fonts for Korean, Chinese and other scripts come from Google Fonts.** Flutter draws the page with Roboto, which has none of them, and downloads the Noto fonts for the characters it lacks, after every page load. Text drawn before they arrive would show as boxes (tofu), on each screen that first shows it, so while the demo loads, `lib/services/fallback_fonts.dart` lays out every such character of the language shown, and the app's own symbols (`FallbackFonts.appSymbols`, such as the study card's →, ✓ and ✗), and keeps the spinner up until their fonts arrive, 3 seconds at most. The other languages' fonts load once the demo is open; a language switched to before they arrive can show boxes for a moment. Text added later (imported, typed) can still show as boxes for a moment, the first time. Restoring a backup loads the fonts for it the same way.
- **Japanese, Chinese and Korean each get their own shapes of the Han characters (#474).** Flutter's own fallback picks one Noto CJK font for the whole page, by the browser's language, so 直, 骨 or 今 would look Chinese in a Japanese lesson on an English browser. `lib/services/han_fonts.dart` loads, for each such language in the library, its own Noto font from Google Fonts (Noto Sans JP, SC, TC, HK, KR): only the slices of it that have the library's characters, read from the font's Google Fonts stylesheet, each registered as a family of its own. `HanLanguageScope` (in the app's builder, by the language shown) puts that language's slices first among the fallback fonts of its text, and its locale (`ja-JP`, `zh-Hans-CN`, `zh-Hant-TW`, `zh-Hant-HK`, `ko-KR`) on the text, which is what the system goes by on Android, iOS and desktop. They load before the fallback fonts as the demo opens, so Flutter isn't asked for the characters they have, and after an import or edit for new characters. The lesson reader's page has a `lang`, which the browser goes by.
- **Each font is decoded once.** Whenever a font is added, Flutter's web engine registers all of them again, and CanvasKit decompressed each file again to do so: over a second of every page load, with some fifty slices. `lib/services/typeface_cache_web.dart` has CanvasKit keep what it decoded. It replaces two of CanvasKit's own functions, which a Flutter update may rename: then fonts load slowly again, and its test in Chrome fails.
- **Code is in Android's monospace font.** Flutter on the web doesn't know the `monospace` family that code blocks and the lesson editor ask for, and would draw them with Roboto. `lib/services/monospace_font.dart` downloads Droid Sans Mono from Google Fonts as the demo opens, without holding it up, and registers it under that name.
- **Importing a folder** is not available; files and ZIP archives are.
- **It links to the app** (#447) for Android and, from v1.1.0, Windows (#483), the only releases so far: the APK and the Windows zip on [GitHub Releases](https://github.com/patarapolw/lingua_srs/releases/latest). Settings has a *Get the app for Android or Windows* button under its demo note, beside *View on GitHub* for the project's page, and the lesson list a card that does the same, with a download icon, above the review queue, until its × closes it for good (kept in the browser, not in backups). Both open GitHub in a new tab, so the demo stays open. Once the app is on Google Play (#269), link it in the same places.

The [privacy policy](privacy-policy.md#web-demo) says what the demo sends where.

## Where its data lives

The browser keeps the demo's data per *origin*, the scheme and host of its address, not per path. That is why the demo has a subdomain of its own rather than a path on a shared site, where every other page on that site could read and clear its storage. Nothing else is to be served from the demo's host: the [docs site](website.md) has an address of its own.

## Building and running it

```bash
flutter run -d chrome
flutter build web --release --no-web-resources-cdn --base-href /
```

`--no-web-resources-cdn` bundles CanvasKit instead of loading it from Google's CDN. A first visit downloads about 11 MB, 3.7 MB compressed: mostly CanvasKit and the compiled app. `web/index.html` preloads the files Flutter would otherwise ask for one after another (the web check `phone-startup-requests`), and the sample lessons are read side by side. `lib/services/web_demo.dart` decides what is left out (sync) and what the demo adds (the sample lessons, the link to the app), from `kIsWeb`; tests turn it on with `WebDemo.debugEnabled`.

## Testing it

- `test/services/web_demo_test.dart` runs with the other tests, on the VM, with `WebDemo.debugEnabled` on.
- `flutter test --platform chrome test/services/web_smoke_test.dart` runs in Chrome, where `kIsWeb` is true. It opens the pages that once threw on the web. Plain `flutter test` skips it. Browser tests serve no assets, so it leaves out the sample lessons.
- `flutter test --platform chrome test/services/storage/indexed_db_preferences_store_test.dart` checks the IndexedDB store: a value larger than localStorage allows, each value type, and the move from localStorage.
- `flutter test --platform chrome test/services/storage/library_store_web_test.dart` checks the library's database in IndexedDB (#486); its logic is tested on the VM in `library_store_test.dart`.
- `flutter test --platform chrome test/services/typeface_cache_web_test.dart` checks that a font is decoded once, and that Flutter's CanvasKit still has the functions the cache replaces.
- CI's `check (chrome)` job runs the Chrome tests on every pull request, beside the VM tests in `check (views)` and `check (rest)`. The Chrome run needs the same GTK and Rust setup: it runs super_clipboard's build hook too.
- `web_test/` drives the built demo in the installed Chrome with Playwright, as a visitor would. `run.mjs` runs the checks; they are in `checks/`, in files that follow `lib/` (`checks/views/vocab/` for `lib/views/vocab/`), with `checks/demo/` for the site itself, and `support/` has what they share. Each file exports its `checks`, by name, and `ci`, the ones CI runs.
- **What CI runs** (#562): only what a widget test in `test/` can't show. It studies a card on a phone, checking that the review counter isn't cut off at its real width, including the hard case "100 / 120" beside two-digit ✓/✗ counts (`phone-long-counter`, slow: it rates 99 cards). It backs up and restores, presses Ctrl+Z after leaving a review, times *Find duplicates*, taps a spoiler in the reader, and imports files through the file picker. It studies the Japanese samples and checks that a visitor from before them gets just those (`phone-japanese-samples`), that a `?lang=` link opens on its language (`phone-lang-link`), and that a library from before #486 moves to its database (`phone-library-moved`). It checks that each Han language's font is loaded and zooms into 直骨角今 in Japanese, Mainland and Taiwan Mandarin and Korean (`phone-han-fonts`), slows Google Fonts down and fails if text is drawn as boxes (`phone-no-tofu`), follows the links to the app (`phone-app-link`), checks that what the page preloads is downloaded once (`phone-startup-requests`), and checks the icons.
- **The other checks** step through a screen at each size and in dark mode, to screenshot it in a session: the import screen, reading cards, the word editor, splitting words and more. They run by name, or all of them with `--all`. `phone-study-and-screens`, `fold-screens`, `fold-side-screens` and `desktop-screens` screenshot the lesson list, all of Settings and Add Lessons at each size, to look at a UI change. Widget tests cover what they check in CI.
- Each check starts as a first visit, in a fresh profile. Three run at once (`WEB_CHECK_JOBS` for another number), except `phone-no-tofu` and `desktop-find-duplicates`, which time the page and run alone first. Screenshots go to `build/web_checks/`. Build the demo first, then run `npm ci` and `node run.mjs` in `web_test/` (`--all` for every check, or name checks to run only those). It runs locally and in cloud sessions, with `CHROME_PATH` set to the session's Chromium (AGENTS.md, *Cloud sessions*). CI's `web` job builds the demo and runs CI's checks on every pull request, beside the `check` job, in the runner's Chrome, and keeps the screenshots as the `web-checks` artifact when one fails. The demo is deployed from `main`, so this catches what breaks it before it ships.

*Find duplicates* runs on the main thread on the web, so the check times how long it freezes the page, on 3000 generated words by default (`WEB_CHECK_WORDS`), against a limit of 1 s (`WEB_CHECK_FREEZE_MS`). To time it on a real collection, give a backup in `WEB_CHECK_BACKUP`: it is restored into a throwaway browser profile, and each of its languages is timed. A backup of about 11,000 words froze it for at most 0.4 s.

### Phone checks without a phone

Flutter draws the whole page itself with CanvasKit, with its own fonts, so a phone-sized window in desktop Chrome lays out as Android Chrome does. The phone checks use a 360 × 740 window with touch and an Android Chrome user agent, and the `fold` and `fold-side` checks the same at 750 × 832 and 832 × 750, a foldable phone unfolded and on its side: without the user agent, Flutter takes the page for a desktop one and shows keyboard shortcuts. An Android phone is needed only for what the browser gets from the system: its voices, its file picker and keyboard, and the home-screen icon Android draws from the maskable one.

Flutter puts its widgets in the page as elements with a role and a name (its semantics) once asked to: the script clicks its hidden *Enable accessibility* element, or taps it on a phone. Buttons are found by name, as a screen reader would.

## The dictionaries it hosts

The apps and the demo download JMdict from the demo's site, `https://lingua-srs.polv.cc/dictionaries/`: a browser can't read it from JMdict's own, so the apps use the demo's copy too. `tool/jmdict/fetch.sh` downloads the newest from `www.edrdg.org` at each deploy, in the edition with example sentences (`JMdict_e_examp.gz`), and converts it with `tool/jmdict/build.dart` to `jmdict-2.jsonl.gz` (about 10 MB), with its date, size and SHA-256 in `jmdict-2.json`. When JMdict's site is down, it keeps the copy already deployed; with neither, the deploy fails rather than take the dictionary away. A download it can't convert fails the deploy too, rather than keep the old copy and hide the bug. JMdict's [licence](https://www.edrdg.org/edrdg/licence.html) (CC BY-SA 4.0) asks for the newest version at least once a month, so `web-demo.yml` also deploys every Monday. It covers the converted files and the lessons made from them, not the app's code, which stays under the MIT licence. It also asks for the credit on the JMdict page, in *Settings → About* and in the README.

The example sentences are from the Tatoeba Project, under CC BY 2.0 FR, which asks for each sentence's author to be named. They are credited in the same three places, and each sentence in a lesson links to its page on Tatoeba, which names its author.

The Korean Basic Dictionary (krdict) is hosted the same way. `tool/krdict/fetch.sh` downloads its full export at each deploy, the JSON of *사전 전체 내려받기* on `krdict.korean.go.kr` (about 85 MB zipped, no key or sign-in), and converts it with `tool/krdict/build.dart` to `krdict-1.jsonl.gz` (about 11 MB), with `krdict-1.json` beside it. It keeps English meanings, Korean and English definitions, up to three example sentences a meaning, Hanja, conjugated forms and the entry's tags, and leaves out the forms that only point to their word for lookup. When krdict's site can't be read, it keeps the copy already deployed; with neither, it deploys without krdict rather than fail the deploy, since there is nothing to take away, and its page says it can't download. A download it can't convert fails the deploy. Its [licence](https://krdict.korean.go.kr/kor/kboardPolicy/copyRightTermsInfo), CC BY-SA 2.0 KR, asks for its author and source wherever it is used, so it is credited on its page, in *Settings → About* and in the README; it covers the converted files and the lessons made from them. Its tags are in Korean only, even on its English site, so their English names (`krdict_names.dart`) are the app's.

Wiktionary's words are hosted too, for Mandarin, Cantonese, Spanish, French, German, Italian,
Portuguese, Russian and Vietnamese (`WiktionaryLanguage`), from the entries of English Wiktionary as
[Kaikki](https://kaikki.org/dictionary/) extracts them. `tool/wiktionary/build.dart` converts each
language to a file such as `wiktionary-spanish-1.jsonl.gz` (1 to 7 MB, 35 MB together), with
`wiktionary-spanish-1.json` beside it. Mandarin and Cantonese are both made from the Chinese file.

Kaikki's files are 13 to 156 MB, 660 MB together, and rebuilt about once a month, so
`tool/wiktionary/fetch.sh` downloads one only when it or the converter has changed since the copy
deployed, which `key` in the JSON file tells. Otherwise it puts the deployed copy back. It does so
too when Kaikki can't be read, with a warning; with no copy either, it deploys without that
language. A download it can't convert fails the deploy.

It downloads one file at a time and converts as many as there are cores. With four, a deploy takes
about a minute and a half longer when every file has changed, and a few seconds when none has.

Kaikki means to [remove its files of one language](https://github.com/tatuylonen/wiktextract/issues/1178)
in favour of its raw data of every language, 3 GB gzipped. If a deploy warns that a file is gone,
the copy deployed stays, and the script needs the raw file: the converter reads both.

Wiktionary's text is under [CC BY-SA 4.0](https://en.wiktionary.org/wiki/Wiktionary:Copyrights),
which asks for credit, a link and a note of changes, but not for updates as JMdict's does. It is
credited on its page, in *Settings → About* and in the README, and each word links to its own page,
which names its authors. Quotations from published works keep their own copyright, so the converter
leaves them out.

Chinese examples are kept only with a reading of the language: pinyin for Mandarin, Jyutping for
Cantonese. Over a hundred others under Mandarin are Hokkien, Wu and such, and not tagged so.

Most characters have no simplified form in Kaikki's data, so the converter takes the one they have
in most words (馬 from 騎馬, 骑马). It is wrong for a few readings, such as 乾 *qián*, given as 干.

Wiktextract finds the emphasized words of an example by their text, so some places it gives are
inside other words (*in* in *sind*) or past the sentence's end. The converter leaves those out, and
takes the word as it is written when what is left isn't it. It also leaves out some 38,000 Italian
and Portuguese inflected forms by how their meaning is worded, as they aren't tagged as such.

### When a dictionary's format changes

The number in a file's name is its format (`JmdictHeader.format`, `KrdictHeader.format`,
`WiktionaryHeader.format`). An app reads only the format it was built for, and every push to `main`
deploys the site, so a released app would lose its downloads if a new format replaced the file it
asks for. With the number in the name, both can be there.

A deploy replaces the whole site, and the scripts make only the format of the code they run from. So
a change that raises the number of a format some release reads must also keep the old files on the
site: have `fetch.sh` go on making them, or copy them from the site as it does when a source is down.
A copy is no longer updated, which JMdict's licence asks for. A format no release has read can just go.
`test/services/dictionary/dictionary_store_test.dart` names the files, and fails when a number changes.

A local build has none of them until the scripts are run on it.

`JMDICT_FILE=<jmdict-2.jsonl.gz> flutter test test/languages/japanese/jmdict/jmdict_real_test.dart` makes lessons of every tag of the whole dictionary, and `KRDICT_FILE=<krdict-1.jsonl.gz> flutter test test/languages/korean/krdict/krdict_real_test.dart` does the same for krdict, as `WIKTIONARY_FOLDER=<folder fetch.sh filled> flutter test test/services/dictionary/wiktionary/wiktionary_real_test.dart` does for Wiktionary, in every language (`WIKTIONARY_LANGUAGES=es,yue` for some). Run them after changing how lessons are made.

## Deploying it

The demo is a Cloudflare Worker with static assets only, configured in `tool/web_demo/wrangler.jsonc`: Cloudflare serves the files of `build/web` and runs no code. On every push to `main`, the `deploy` job of `.github/workflows/ci.yml` deploys it with Wrangler, once every CI job has passed, with the very build the `web` job ran the checks on: a red CI never reaches the demo. `.github/workflows/web-demo.yml` builds `main` and deploys it without the checks: when a release is published, and by hand (*Actions → Web demo → Run workflow*), as for the first deploy. The release's commit has usually been deployed already, but by a build from before its tag existed, so *About* showed the commit after the previous release (`LinguaSRS 1.1.0 (v1.0.0-73-gbe90eb8)`); the build on publishing finds the tag and shows the version alone. It builds `main`, not the tag, so a release of an older commit never rolls the demo back. Cloudflare's own build, which has no Flutter, is not used.

The config turns off the `workers.dev` and preview addresses, which would be other origins with storage apart from the demo's, and request logs, which the [privacy policy](privacy-policy.md#web-demo) says are off.

Cloudflare Web Analytics is on (#625). Cloudflare adds its script to the page as it serves it, so it is in neither `web/index.html` nor the build, and it is turned on and off in the Cloudflare dashboard, not in the config. It is set to *Enable, excluding visitor data in the EU* (*Web Analytics → Manage site*), Cloudflare's default for free accounts, which leaves out the European Economic Area, the UK and Switzerland. The privacy policy says so, and what the script reports: change the two together.

Set up once, in Cloudflare and GitHub. Nothing needs creating in the dashboard: the first deploy creates the Worker, and the DNS record and certificate of its custom domain.

1. Create an API token from the *Edit Cloudflare Workers* template, scoped to the account and the zone of the demo's domain (the custom domain in `wrangler.jsonc`).
2. Add it to the repository's *Settings → Secrets and variables → Actions* as `CLOUDFLARE_API_TOKEN`, with the account ID as `CLOUDFLARE_ACCOUNT_ID`. Never commit either.
3. Make sure that zone has no DNS record for the demo's host yet: a custom domain can't be added over an existing CNAME.
4. Run the workflow (*Actions → Web demo → Run workflow*).
