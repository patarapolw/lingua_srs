# LinguaSRS

SRS that puts language learning first: custom lessons, lesson-by-lesson vocabulary review, and a shared sentence pool. It uses an Anki-style SM-2 spaced repetition system. It's made and tested on **Android**. Other platforms aren't released: the project has folders for iOS, macOS and Linux, but the app has never been tried on them; Windows is planned as the next release ([#483](https://github.com/patarapolw/lingua_srs/issues/483)) but isn't released yet; and a [web demo](https://lingua-srs.polv.cc/) without AI or sync ([what differs](docs/web-demo.md)) has only been tried briefly. A personal project, made for and used in the maintainer's own study of Korean and Mandarin Chinese. [Feedback](https://github.com/patarapolw/lingua_srs/issues/new?template=feedback.yml) and [bug reports](https://github.com/patarapolw/lingua_srs/issues/new?template=bug_report.yml) are welcome.

## Screenshots

<table>
  <tr>
    <td align="center" valign="top"><img src="docs/images/android-lessons.png" alt="Lessons dashboard on Android, with the daily review queue and lessons grouped into a unit" width="140"><br><sub>Lessons</sub></td>
    <td align="center" valign="top"><img src="docs/images/android-review-front.png" alt="Card front on Android: English prompt with the Korean word blanked out of an example sentence" width="140"><br><sub>Review</sub></td>
    <td align="center" valign="top"><img src="docs/images/android-review-back.png" alt="Card back on Android: Korean word, example sentence with audio, and Again and Good buttons" width="140"><br><sub>Answer</sub></td>
    <td align="center" valign="top"><img src="docs/images/android-vocab-pool.png" alt="Vocab Pool on Android with search and part-of-speech filters" width="140"><br><sub>Vocab</sub></td>
    <td align="center" valign="top"><img src="docs/images/android-sentences.png" alt="Shared Sentence Pool on Android" width="140"><br><sub>Sentences</sub></td>
  </tr>
</table>

<details>
<summary>Desktop screenshots</summary>

<p align="center">
  <img src="docs/images/desktop-lessons.png" alt="Desktop lessons dashboard with daily review queue" width="100%">
</p>
<p align="center">
  <img src="docs/images/desktop-vocab-pool.png" alt="Desktop vocabulary pool with search and part-of-speech filters" width="49%">
  <img src="docs/images/desktop-sentences.png" alt="Desktop shared sentence pool" width="49%">
</p>
</details>

## Highlights

- **Lessons as Markdown + YAML** in any pair of languages: `target: nl` and `meaning: fr`, then `target:` and `meaning:` on each word (see [lesson format](docs/lesson-format.md)):
  - Write lessons in-app, or import files, folders, ZIPs and Chinese flashcards from [Pleco](docs/lesson-format.md#importing-pleco-flashcards).
  - Group lessons into units and nested folders with `::`.
  - Read the full Markdown lesson in-app.
  - Re-importing updates in place and keeps your progress.
- **Smart cards**:
  - Verbs and adjectives are studied from their meaning by default, other words from the word; switch either direction (or both) on or off per word.
  - The front shows a random example sentence.
  - Cards from the meaning hide the word in that sentence (cloze deletion).
- **Shared pools**: browse, edit and link sentences across lessons; search every word or meaning.
- **Merge duplicates**: combine duplicate words into one shared card, by hand or with AI suggestions, with undo.
- **Audio**: stream-on-first-play with offline caching; system TTS on Android and in the web demo, cached online TTS elsewhere.
- **Pronunciation cues**: optional romanization (RR) and IPA lines for Korean words and sentences, shown on the back of the card.
- **Adaptive review**:
  - *Again* cards return a few cards later, interleaved with new cards. In addition, *Again* is due again after 1 hour and *Hard* after 12 hours.
  - Rolling 24-hour review limit, and a daily new-card limit that refills 16 hours after a batch; the short *Again* and *Hard* repeats are never held back by them.
  - Review recent mistakes across lessons at any time.
  - Reset SRS progress for a lesson or a single word without changing card visibility.
- **Review controls**:
  - Flip cards and navigate back through answered cards.
  - Undo a rating, even after leaving the review.
  - Draw or type your answer before revealing it.
- **Study activity**: a one-year review heatmap, cards by stage, and a list of leeches (8+ lapses).
- **AI discussions**: ask DeepSeek (API key in Settings) about the current card or a whole lesson; chats are saved locally.
- **Backup and export**:
  - Back up and restore lessons and progress as JSON (the DeepSeek key is left out).
  - Export lessons or whole units as ZIP.
- **Keyboard-enabled**: Anki-style [hotkeys](docs/hotkeys.md), with undo.

Korean is the best supported; Mandarin Chinese has pinyin, simplified and traditional forms, and Korean words can carry their Hanja. Full details in [docs/features.md](docs/features.md).

## Running

```bash
flutter pub get
flutter devices                   # find your phone's device id
flutter run -d <device id>        # Android or iOS; or windows, macos, linux, chrome
flutter test
```

## Docs

- [Features](docs/features.md), and [feedback and testing](docs/feedback.md): what helps, and what the app records
- [Lesson format](docs/lesson-format.md), with [lesson examples](docs/lesson-examples.md) and [Vocabulary section examples](docs/vocabulary-section-examples.md), and [previewing lessons with VitePress](docs/vitepress.md) while writing them
- [Keyboard shortcuts](docs/hotkeys.md)
- [Architecture](docs/architecture.md), and [building a release](docs/release.md)
- [Using sync](docs/sync-guide.md) (not in releases; it needs a server you run yourself), its design: [sync and dictionary import](docs/sync.md), and [server administration](docs/admin.md)
- [Privacy policy](docs/privacy-policy.md)
- [Issues](https://github.com/patarapolw/lingua_srs/issues): bugs, ideas and plans, with no dates attached
- [AGENTS.md](AGENTS.md): conventions for contributors and coding agents
