# Architecture

The source layout, folder by folder. Each Dart file says what it is for in the doc comment at its top. Lesson file syntax lives in [lesson-format.md](lesson-format.md); where new code and tests go is in [AGENTS.md](../AGENTS.md).

```
lingua_srs/
├── lib/                               # The Flutter app; main.dart is its entry point
│   ├── languages/                     # What each language does differently; language_support.dart looks them up by code
│   │   ├── chinese/                   # Pinyin readings, Simplified and Traditional forms
│   │   ├── english/                   # English full-text search over meanings
│   │   ├── japanese/                  # Kana readings, kanji of words written in kana
│   │   └── korean/                    # Hanja, stems for search, romanization and IPA, jamo composition
│   ├── models/                        # Lessons, words, sentences, SRS cards and the other saved data
│   ├── providers/                     # AppProvider (app_provider.dart)
│   │   └── app_provider/              # AppProvider's parts: shared state, and a mixin per area
│   ├── services/                      # Parsing, storage, SRS, import and export, and the rest of the app's logic
│   │   ├── ai/                        # AI chats, prompts and suggestions; the DeepSeek client
│   │   ├── audio/                     # Playback, TTS text and device voices
│   │   ├── search/                    # Language-neutral search: words, the Vocab Pool, the merge picker
│   │   └── sync/                      # Sync account, encryption, records, and the client for the Worker
│   ├── views/                         # Screens and full dialogs
│   │   └── study_view/                # The study screen's parts: session records, shared state, a mixin per part
│   └── widgets/                       # Smaller pieces the screens are built from
├── test/                              # Tests in folders matching lib/
│   ├── support/                       # Shared helpers: the app harness, storage setup, mocks and fakes
│   └── repo/                          # Checks on repo files rather than app code: docs, platform config
├── integration_test/                  # Keychain and network checks on a real desktop build
├── worker/                            # Cloudflare Worker (D1) for sync; see sync.md
│   ├── src/                           # The Worker: accounts, auth, changes, the dictionary inbox, mail, quotas
│   ├── migrations/                    # D1 schema migrations, applied in order
│   ├── scripts/                       # Repair scripts for the database; see admin.md
│   └── test/                          # Vitest tests of the Worker
├── tool/                              # Scripts that install the Dart or Flutter SDK, for sessions without one (AGENTS.md)
├── assets/demo/                       # Sample lessons the web demo starts with; see web-demo.md
├── docs/                              # These documents; vitepress-theme/ previews lessons (vitepress.md)
├── web/                               # Web build (the demo): index.html, manifest and icons
├── android/, ios/, macos/             # Platform projects
├── linux/, windows/                   # Desktop projects; their runners bring an open window forward on a second start
└── .github/workflows/                 # CI: ci.yml on every push, desktop.yml when platform code changes
```
