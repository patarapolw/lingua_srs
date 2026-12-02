# AGENTS.md

Flutter app (Dart, `provider` state management). See [README.md](README.md) for an overview and [docs/architecture.md](docs/architecture.md) for the source layout, folder by folder.

## Commands

- `flutter pub get`: install dependencies
- `flutter test`: run all tests (`flutter test test/<folder>/<file>.dart` for one)
- `dart format lib test`: format (the same folders `ci.yml` checks; the repo formats on save)
- `flutter analyze`: must stay free of warnings
- `flutter test integration_test -d macos` (or `-d linux`): keychain and network checks on a real desktop build; CI runs them in `.github/workflows/desktop.yml` when platform code changes
- `flutter test --platform chrome test/services/web_smoke_test.dart test/services/storage/indexed_db_preferences_store_test.dart`: the web demo's smoke test and its IndexedDB store in Chrome; CI's `check` job runs it and builds the demo; like `flutter test`, it needs `pkg-config` and `libgtk-3-dev` (docs/web-demo.md)
- `cd worker; npm test`: run the sync Worker tests (run from `worker/`; `npm run typecheck` type-checks it)

## Conventions

- 2-space indentation, Dart defaults.
- Lesson/vocabulary parsing lives only in `lib/services/yaml_parser_service.dart` and its part files in `lib/services/yaml_parser_service/`. Do not parse lesson syntax elsewhere. `YamlParserService` is a class of statics, which Dart can't spread over files: each public static there forwards to a private function in a part file, where the code is; add new parsing code to the part for its topic, with a forwarder only if code outside the parser calls it.
- SRS scheduling lives in `lib/services/study/srs_service.dart`.
- `AppProvider` and the study screen's `State` (`lib/views/study_view.dart`) are each one class built from mixins in part files, in a folder named for the main file and a file named for each area (`lib/providers/app_provider/sync.dart`, `lib/views/study_view/rating.dart`). Split another large file the same way. Add a member to the mixin of its area, and fields to the folder's `state.dart`. A member one area calls on another is declared there too, abstract. Keep members instance methods, not extensions: tests subclass `AppProvider` and override them.
- Code about one language goes in `lib/languages/<language>/` (e.g. `lib/languages/korean/`), whatever its layer, widgets included. Shared code stays language-neutral: instead of checking `language == 'zh'`, it asks `LanguageSupport.of(language)` (`lib/languages/language_support.dart`), and a language's own rules go in its subclass there (`korean/korean_support.dart`). An unknown language gets the neutral defaults, never Korean's. This covers the language a word's meaning is written in too: pass the lesson's native language, as the duplicate check does for English senses (`EnglishSupport.senseCore`).
- Group services by feature in `lib/services/<feature>/`: `sync/`, `ai/` (AI chats, prompts and suggestions, the DeepSeek client), `search/` (language-neutral search) and `audio/` (playback and TTS). Put a file in the feature it serves, even if its name doesn't match the folder's other files. Only general services stay directly in `lib/services/`.
- Tests follow the `lib/` folders: a test goes in the `test/` folder that matches the `lib/` file it tests (`test/languages/korean/` for `lib/languages/korean/`, `test/services/sync/` for `lib/services/sync/`). Shared helpers (mocks, fakes) go in `test/support/`, and tests that check repo files rather than app code (docs, platform config) go in `test/repo/`. Only `main_test.dart` sits directly in `test/`, for `lib/main.dart`. Name a test file after the file it tests, or after its subject when one file has several, and don't start catch-all files. Tests of a class split into part files go in a folder named like the parts' folder, a file per area (`test/providers/app_provider/merge_test.dart` for `lib/providers/app_provider/merge.dart`, `sync_now_test.dart` and `sync_tracking_test.dart` for its `sync.dart`); inside it, names don't repeat the class (`test/views/study_view/undo_test.dart`, not `study_undo_test.dart`). When you move a `lib/` file, move all its tests with it, including those named by subject rather than after the file: search `test/` for the files that import it. Widget tests of the whole app use `test/support/app_harness.dart` (`setUpAppHarness`, `pumpApp`, `pumpWith`).
- Make commits using a conventional commit message with a scope and a detailed body, e.g. `feat(study): …` or `fix(sync): …`. The scope is the area of the app; `git log` shows the ones in use.
- Name branches `<type>-<issue>-<what-it-does>`: the conventional commit type, the issue number when there is one, and a few lowercase hyphenated words, e.g. `fix-92-undo-review-count` or `docs-agents-branch-naming`. Claude agents prefix the name with `claude/` (`claude/fix-92-undo-review-count`). A session may start on, or be told to push to, a generated name such as `ccr-…`: rename the branch to a meaningful one (`git branch -m <name>`) before the first push to `origin` and before opening a PR. If the generated branch was already pushed, still rename it before opening the PR and push it under the new name (`git push -u origin <name>`). A PR can't change its branch later. Use one branch per PR; after a merge, start a new branch. The person may merge or close a PR without telling you, so before pushing to a PR's branch or editing its description, check the PR's state: if it was merged, start a new branch from the latest `main` for the follow-up; if it was closed, ask before going on.
- Start a branch from the latest `main` with `git fetch origin` and `git switch --no-track -c <name> origin/main`. Without `--no-track` the branch tracks `origin/main`, so a plain `git push` from it goes to `main` instead of a new branch. Push the first time with `git push -u origin <name>`.

## Rules

- Run `dart format lib test` before every commit and commit everything it changes, including files you didn't edit. Cloud agents often can't run the formatter, so unformatted code can reach `main`; the next local commit cleans it up.
- Every behavior change or bug fix needs a test in `test/`.
- When the lesson syntax changes, update `docs/lesson-format.md`. `test/repo/docs_test.dart` parses its examples and will fail if they break.
- Start a new Dart file under `lib/` with a doc comment saying what it is for: on its first class or function, or as a library comment (`/// …` then `library;`). `docs/architecture.md` describes folders, not files: when you add, rename or remove a folder under `lib/`, `test/`, `worker/` or `tool/`, update its line there. `test/repo/docs_test.dart` fails if a folder is missing from it or listed after it is gone.
- Keep `README.md` short; put detail in `docs/`.
- Don't commit machine-specific paths or personal study data.
- Never edit files in the pub cache (`~/.pub-cache`, or `%LOCALAPPDATA%\Pub\Cache` on Windows). Nothing in git shows the edit, CI and other machines don't have it, and it can break builds in ways that are hard to trace. For example, a `[lib] name` added to super_native_extensions' `Cargo.toml` misnamed its Android library (#255). Fix dependency problems in `pubspec.yaml` instead (a version constraint or `dependency_overrides`, with a comment saying why), and restore an edited cache with `dart pub cache repair`.
- Don't commit secrets. Real values go in the git-ignored `env.json`, `worker/.dev.vars` and `worker/wrangler.jsonc`, or in `wrangler secret put`; commit only the `*.example*` files. GitGuardian scans every PR as a GitHub App, outside `ci.yml`. If it flags a real secret, revoke the secret at its provider; removing it from the branch is not enough.
- Track bugs and planned work in GitHub Issues, not in the repo. Reference the issue in PRs (e.g. "Fixes #12")
- Manual checks are done on Android for every PR; Windows, Linux, the web demo, the VitePress theme (`docs/vitepress-theme/`) and sync between devices are checked in batches, not per PR. In a PR description, give unticked boxes only for checks on Android (or on no particular platform). Add the PR's checks for Windows or Linux to the desktop batch issue, #300, checks of the web demo to its section in #277, checks of the VitePress theme to #306, and checks that need two devices syncing to #330, each as an unticked box that starts with the PR number. Keep each batch in that one issue; don't open sub-issues for it unless the person asks. In the PR, say in one line that its desktop, web, VitePress or sync checks are there. macOS and iOS are not planned: list a macOS check under #300's *macOS (not planned)* heading, and an iOS check in #303, not in #300, since iOS isn't desktop.
- When a manual check of a UI change can come out differently on desktop and on mobile (layout at narrow widths, touch targets, hover, keyboard shortcuts, the ⋮ menu that holds toolbar buttons on narrow screens), write each version for its platform: the mobile one in the PR, the desktop one in #300.
- In `testWidgets`, wrap real async work (`Future.delayed`, timers, storage I/O) in `tester.runAsync`; the fake-async zone otherwise hangs the test. A loop that waits in real time for something on screen must also move the test clock (`tester.pump(const Duration(milliseconds: 50))`, not a bare `tester.pump()`): a transition or animation only ends on the test clock, so without it the loop runs to its cap and the test just gets slower.

## Debug sessions and hot restart

- If the person has a Flutter debug session running and the Dart MCP server is connected to it, hot reload after your change passes `flutter analyze` (hot restart after changing state or `main`). Don't start a second session for an app that is already running; if you start one, end it before you finish.
- A Dart MCP server that is missing or fails to start is expected, not a failure to report. Don't write it into commit messages or PR descriptions (for example "The Dart MCP server failed to start, so hot restart was never done"), and don't list hot restart as unverified. Verify with `flutter analyze` and `flutter test`; checking the running app is left to the person.

## Local sessions

- Before starting work on an issue or PR, say in a line or two whether it can or should be done in a cloud session instead, and let the person choose.
  - **Fits a cloud session:** anything whose checks CI covers. A cloud session pushes a PR, and CI runs on it: `ci.yml`, plus `desktop.yml` when platform code changes. So not having Flutter doesn't rule a task out.
  - **Needs a local session:** the running app, profiling, a device, the person's data, or problems with the local SDK or pub cache.
  - When a task is mixed, say which part fits where.
- Don't commit and push on every turn. Each one costs time, and each push starts CI again. Run the whole `flutter analyze` and `flutter test` once, when the change is done, not after every step. They are slow, but they catch before a push what CI would otherwise report after one. Then commit, and push only when the person asks. Before a push, check `git status -sb` to see where it goes.

## Cloud sessions

- Before making a code change that changes the UI in a way someone has to decide (which controls appear and where, their size and order, on-screen wording, what fits on a narrow phone), warn the person first, before writing the code. Name the UI choices, give your recommendation, and let them choose: decide now, or move that part to a local session, where the change can be seen on a device. A cloud session can't show the running app, so a layout it picks alone is often redone locally, as the No limit switch and limit chips of #331 were.
- No warning is needed when there is no UI choice to make: logic, tests, docs, or a UI change whose look the issue or the person already settled.

## Flutter in a cloud session (optional)

A cloud session can download the full Flutter SDK from the same host as the Dart SDK. This has been run end to end in a cloud session (Flutter 3.50.1): the download and extraction, `flutter pub get`, `flutter analyze` and `flutter test`.

- Install it with `tool/install_flutter_sdk.sh`, which prints the path of `flutter` (latest stable, like CI; pass a channel to pick another). It downloads the release's archive (about 1.5 GB) from `storage.googleapis.com`, checks its SHA-256 and extracts it into `~/.flutter-sdk`, outside the repository, so `"$(tool/install_flutter_sdk.sh)" analyze` works. Don't commit the SDK or its path. It extracts with `--no-same-owner`: as root, git would otherwise reject the SDK with "detected dubious ownership" and `flutter` would not start.
- Rough cost: about 2 minutes to install, 45 s for `flutter pub get`, 20 s for `flutter analyze`, and about 2 minutes for the first `flutter test` file, most of it the Rust build below. Later test files skip that build. Nothing is kept between sessions.
- `flutter test` needs more than the SDK. As in `ci.yml`, super_clipboard's build hook compiles Rust: it needs `pkg-config` and `libgtk-3-dev` (`apt-get update`, then `apt-get install -y --no-install-recommends pkg-config libgtk-3-dev`; the environment's setup script may have installed them already) and downloads a Rust toolchain. If that step fails or is blocked, run `flutter analyze` and leave the tests to CI.
- Use it only when it will pay off, such as a change with new or changed tests. Then run `flutter analyze` and only the test files you changed (`flutter test test/<folder>/<file>.dart`), not the whole suite, which CI runs anyway. For a small change, the rules below (push and let CI run it) are cheaper.
- If the person says not to download Flutter, don't.

## Environments without Flutter/Dart (e.g. cloud agents)

If `flutter` or `dart` isn't available, you can't run tests or `flutter analyze`. In that case:

- Formatting does not need Flutter. Install the Dart SDK alone with `tool/install_dart_sdk.sh`, which prints the path of `dart` (latest stable, like CI; pass a version to pin one), then run `"$(tool/install_dart_sdk.sh)" format lib test` before committing. It downloads Google's official zip from `storage.googleapis.com`, which cloud sessions can reach. Don't use micromamba or conda: micromamba is not installed in cloud sessions, and its installer hosts (`micro.mamba.pm`, `api.anaconda.org`) and GitHub release downloads are blocked there. Do not run `dart analyze` or `dart test` on the app with it: the app depends on Flutter.
- If the Dart SDK can't be installed either, hand-format to Dart style: 2-space indent, trailing commas on multi-line argument lists and collections, lines ≤ 80 columns, and expect `dart format` to change something.
- Still add or update tests in `test/`, written carefully since they can't be run.
- Keep changes small and focused so they are easy to fix locally.
- In the PR description, state that tests, analyze and format were not run here. CI runs all three; once CI passes, count them as done, with no checkbox.
- Give checkboxes only to checks CI doesn't cover: manual checks (below) and checks that must be run locally, such as `flutter test integration_test -d macos` when `desktop.yml` didn't run it. Desktop, web demo and VitePress checks go in the batch issues instead (see Rules). Leave them unticked for the person; never tick one, or write that a check ran locally, unless the person says so. When told a check passed without being told where it ran, ask rather than guess.
- A box the person ticked counts as done, whether they ticked it on GitHub or told you the check passed; they won't report every check. Before editing a PR description, read the current one and keep the boxes the person ticked. Editing replaces the whole body, so writing it from memory unticks them.
- Open the PR anyway. It's fine for CI to fail on format, analyze or tests; a local agent with Flutter will fix it on the same PR.
- CI runs on your pushes, `flutter test` before the format check. You may fix a failure from here only when the log names its cause: an analyzer warning at a file and line, or a failing test whose expected/actual or stack trace points into the changed code. Push at most one fix per failure. If CI still fails, or finding the cause needs the app or a debugger, stop and leave it for a local session.
- Never push for formatting alone. The next local commit formats.
- In the PR description, list any step that needs a manual check outside CI (for example deploying the Worker, applying a migration, or trying a change in the running app) as unticked boxes too, or say that none does.
