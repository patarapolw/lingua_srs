# Architecture

The source layout, folder by folder. Each Dart file says what it is for in the doc comment at its top. Lesson file syntax lives in [lesson-format.md](lesson-format.md); where new code and tests go is in `AGENTS.md`, at the repository's root.

```text
lingua_srs/
├── lib/                               # The Flutter app; main.dart is its entry point
│   ├── languages/                     # What each language does differently; language_support.dart looks them up by code, note_formats.dart shows notes kept in another app's format
│   │   ├── cantonese/                 # Cantonese (yue, zh-HK, zh-MO): Jyutping readings, on top of Mandarin's support
│   │   │   └── wiktionary/            # How Wiktionary's Cantonese words are read, on top of Mandarin's
│   │   ├── english/                   # English meanings: full-text search, senses compared without "to" or articles, and found in a translation as "went" for "to go"
│   │   ├── french/                    # Forms of a word: verbs in their simple tenses, as participles and with their pronoun (se lever), plurals and feminines; AI chat questions
│   │   ├── japanese/                  # Kana readings, kanji of words written in kana, conjugated verbs and い-adjectives
│   │   │   └── jmdict/                # The JMdict dictionary: its file, its tags and the lessons made from them
│   │   ├── korean/                    # Hanja, stems for search, forms of a word, AI chat questions, romanization and IPA
│   │   │   └── krdict/                # The Korean Basic Dictionary: its file, its tags and their English names, and the lessons made from them
│   │   ├── mandarin/                  # Mandarin: pinyin readings and tone numbers, Simplified and Traditional forms, AI chat questions
│   │   │   └── wiktionary/            # Wiktionary's Mandarin words: how they are read, the names the app gives their tags, and the lessons made from them
│   │   └── pleco/                     # Pleco's flashcard exports, imported as Mandarin or Cantonese
│   ├── models/                        # Lessons, words, sentences, SRS cards and the other saved data
│   ├── providers/                     # AppProvider (app_provider.dart)
│   │   └── app_provider/              # AppProvider's parts: shared state, and a mixin per area
│   ├── services/                      # The lesson parser, and the rest of the app's logic by feature
│   │   ├── yaml_parser_service/       # The lesson parser's parts (yaml_parser_service.dart forwards to them): lesson files, sections, duplicates
│   │   ├── ai/                        # AI chats, prompts and suggestions; the DeepSeek client
│   │   ├── audio/                     # Playback, TTS text and device voices
│   │   ├── dictionary/                # Dictionaries downloaded to make lessons from their tags, and to fill in words a lesson lists without a meaning (JMdict, krdict, Wiktionary): download and storage, the tag index
│   │   │   └── wiktionary/            # Wiktionary's words of every language it is used for: their file, reading them from Kaikki's extracts, their page and lessons
│   │   ├── http/                      # HTTPS for the whole app: on Windows, lets the system fetch a missing root certificate and retries
│   │   ├── lesson/                    # Lesson files: export, writing words back, links, Markdown storage, word matching
│   │   ├── search/                    # Language-neutral search: words, the Vocab Pool, the merge picker
│   │   ├── storage/                   # Saved data: local storage, backups, secrets, preferences stores, image cache
│   │   ├── study/                     # SM-2, the study queue order, daily new-card limits, study stats, the review log (a JSON Lines file of its own, review_log_store.dart)
│   │   ├── sync/                      # Sync account, encryption, records, and the client for the Worker
│   │   └── update/                    # The daily check for a newer release on GitHub (Android)
│   ├── views/                         # Screens and full dialogs
│   │   ├── ai/                        # AI chats, recent and related chats, AI settings
│   │   ├── lesson/                    # The lesson list, a lesson's words, the lesson reader
│   │   ├── sync/                      # Pairing and recovery code dialogs
│   │   ├── vocab/                     # Editing, merging and browsing words; similar-meaning hints
│   │   ├── study_view/                # The study screen's parts: session records, shared state, a mixin per part
│   │   └── yaml_import_view/          # The import screen's parts: reading files, shared state, a mixin per part
│   └── widgets/                       # Smaller pieces the screens are built from
│       ├── ai/                        # Suggested questions and chats, AI settings fields
│       ├── audio/                     # The audio button, audio and TTS fields, the TTS language sheet
│       ├── lesson/                    # The lesson reader's page, the lesson tree, lesson dialogs
│       └── markdown/                  # Markdown rendering and editing, images and YouTube embeds
├── test/                              # Tests in folders matching lib/
│   ├── support/                       # Shared helpers: the app harness, storage setup, mocks and fakes
│   └── repo/                          # Checks on repo files rather than app code: docs, platform config
├── integration_test/                  # Keychain and network checks on a real desktop build
├── web_test/                          # The web demo's checks in a real browser (run.mjs); CI runs those only a browser can show; see web-demo.md
│   ├── support/                       # What the checks share: browser profiles, the server, the App helper, sample lessons
│   └── checks/                        # Checks in files following lib/
│       ├── demo/                      # The site itself: loading, fonts, a returning visitor's data, links, icons
│       ├── languages/french/          # Checks of lib/languages/french/: the questions of AI chats
│       ├── languages/japanese/        # Checks of lib/languages/japanese/: the JMdict page
│       ├── languages/mandarin/        # Checks of lib/languages/mandarin/: how tones are shown
│       └── views/                     # Checks of lib/views/, in its folders (lesson/, study_view/, vocab/)
├── worker/                            # Cloudflare Worker (D1) for sync; see sync.md
│   ├── src/                           # The Worker: accounts, auth, changes, the dictionary inbox, mail, quotas
│   ├── migrations/                    # D1 schema migrations, applied in order
│   ├── scripts/                       # Repair scripts for the database; see admin.md
│   └── test/                          # Vitest tests of the Worker
├── tool/                              # Scripts that install the Dart or Flutter SDK, for sessions without one (AGENTS.md), package the Windows release (docs/release.md), and report on an exported review log
│   ├── app_icon/                      # Generates the app icon for every platform from one design (generate.py)
│   ├── device_checks/                 # Automated checks on the real app and data, with backup and restore (AGENTS.md)
│   ├── jmdict/                        # Downloads JMdict and converts it for the apps, at each deploy; see web-demo.md
│   ├── krdict/                        # Downloads the Korean Basic Dictionary and converts it for the apps, at each deploy; see web-demo.md
│   ├── wiktionary/                    # Converts Wiktionary's words of nine languages for the apps, at a deploy after they change; see web-demo.md
│   └── web_demo/                      # Cloudflare config the web demo deploys with; see web-demo.md
├── assets/demo/                       # Sample lessons the web demo starts with; see web-demo.md
├── docs/                              # These documents, published as a website by Jekyll (website.md); _config.yml has its sidebar
│   ├── features/                      # What the app does, a page per topic; features.md lists them
│   ├── lesson-format/                 # How lessons are written and imported; lesson-format.md lists the pages
│   ├── sync/                          # How sync works; sync.md lists the pages
│   ├── images/                        # Screenshots for the README and the website
│   └── vitepress-theme/               # Previews lessons while writing them (vitepress.md); not part of the website
├── web/                               # Web build (the demo): index.html, manifest and icons
├── android/, ios/, macos/             # Platform projects
├── linux/, windows/                   # Desktop projects; their runners bring an open window forward on a second start
└── .github/workflows/                 # CI: ci.yml on every push, desktop.yml when platform code changes, docs.yml publishes the website
```
