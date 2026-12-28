# LinguaSRS

SRS that puts language learning first: custom lessons, lesson-by-lesson vocabulary review, and a shared sentence pool. It uses an Anki-style SM-2 spaced repetition system. How to use it is in the [documentation](https://patarapolw.github.io/lingua_srs/).

It's made and tested on **Android**, and released for Android and, from v1.1.0, **Windows** ([installing](docs/installing.md)). A [web demo](https://lingua-srs.polv.cc/) without sync ([what differs](docs/web-demo.md)) has only been tried briefly. [Other platforms](docs/features.md#platforms) aren't in the plan.

The Android and Windows releases have no [sync](docs/sync-guide.md) between devices: sync needs a build you make yourself.

A personal project, made for and used in the maintainer's own study of Korean and Mandarin Chinese. [Feedback](https://github.com/patarapolw/lingua_srs/issues/new?template=feedback.yml) and [bug reports](https://github.com/patarapolw/lingua_srs/issues/new?template=bug_report.yml) are welcome, from learners of [any language](docs/your-language.md).

## Screenshots

<table>
  <tr>
    <td align="center" valign="top"><img src="docs/images/phone-lessons.png" alt="Lessons screen on a phone, with the daily review queue and a folder of Japanese lessons" width="140"><br><sub>Lessons</sub></td>
    <td align="center" valign="top"><img src="docs/images/phone-review-front.png" alt="Card front on a phone: an English meaning, and a Japanese sentence with the word blanked out" width="140"><br><sub>Review</sub></td>
    <td align="center" valign="top"><img src="docs/images/phone-review-back.png" alt="Card back on a phone: the Japanese word, its meaning and sentence, and Again and Good buttons" width="140"><br><sub>Answer</sub></td>
    <td align="center" valign="top"><img src="docs/images/phone-vocab-pool.png" alt="Vocab Pool on a phone, with search and part-of-speech filters" width="140"><br><sub>Vocab</sub></td>
    <td align="center" valign="top"><img src="docs/images/phone-sentences.png" alt="Sentence Pool on a phone, with each sentence and its translation" width="140"><br><sub>Sentences</sub></td>
  </tr>
</table>

<details>
<summary>Desktop screenshots</summary>

<p align="center">
  <img src="docs/images/desktop-lessons.png" alt="Lessons screen in a desktop window, with the tabs on the left" width="100%">
</p>
<p align="center">
  <img src="docs/images/desktop-vocab-pool.png" alt="Vocab Pool in a desktop window, with search and part-of-speech filters" width="49%">
  <img src="docs/images/desktop-sentences.png" alt="Sentence Pool in a desktop window" width="49%">
</p>
</details>

## Highlights

- **Lessons as Markdown + YAML**, in any language you learn (see [lesson format](docs/lesson-format.md)):
  - Write lessons in the app, or import files, ZIPs, folders (on desktop) and Chinese flashcards from [Pleco](docs/lesson-format/pleco.md).
  - Group lessons into units and nested folders with `::`.
  - Importing a lesson again updates it and keeps your progress.
- **Smart cards**:
  - Verbs and adjectives are studied from their meaning by default, other words from the word; switch either direction (or both) on or off per word.
  - The front shows one of the word's example sentences at random.
  - Cards from the meaning hide the word in that sentence (cloze deletion).
- **Shared pools**: browse, edit and link sentences across lessons, and search every word and meaning.
- **Merge duplicates**: combine duplicate words into one shared card, by hand or with AI suggestions, with undo.
- **Audio**: text-to-speech, or recordings linked in lessons.
- **Korean and Mandarin Chinese** are the best supported:
  - Korean: Hanja for words, and optional romanization (RR) and IPA lines for words and sentences on the back of the card.
  - Mandarin Chinese: pinyin, where `xue2sheng5` is shown as *xuésheng*, and simplified and traditional forms.
- **Adaptive review**:
  - *Again* brings a card back a few cards later in the same review, and makes it due 1 hour later; *Hard* makes it due 12 hours later.
  - A rolling 24-hour review limit, and a daily new-card limit that refills 16 hours after a batch, each set per language; they never hold back the *Again* and *Hard* repeats.
  - Review recent mistakes from every lesson at any time.
- **Review controls**:
  - Undo a rating, even after leaving the review.
  - Draw or type your answer before revealing it.
- **Study activity**: a one-year review heatmap, cards by stage, and a list of [leeches](docs/leeches.md) (cards you keep getting wrong).
- **AI discussions**: ask DeepSeek (your API key, in Settings) about a word and its sentences, or a whole lesson; chats are saved on the device.
- **Backup and export**:
  - Back up and restore lessons and progress (the DeepSeek key is left out).
  - Export lessons or whole units as a ZIP of Markdown files, which imports again.

## Running

```bash
flutter pub get
flutter devices                   # find your phone's device id
flutter run -d <device id>        # Android; windows; chrome (web demo)
```

## Credits

Japanese lessons can be made from [JMdict](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project), the property of the [Electronic Dictionary Research and Development Group](https://www.edrdg.org/edrdg/licence.html), used under the Group's licence (CC BY-SA 4.0). The example sentences in those lessons are from the [Tatoeba Project](https://tatoeba.org/en/terms_of_use), used under CC BY 2.0 FR; each links to its page there, which names its author. Korean lessons can be made from the [Korean Basic Dictionary](https://krdict.korean.go.kr/) (한국어기초사전) of the National Institute of Korean Language, used under [CC BY-SA 2.0 KR](https://krdict.korean.go.kr/kor/kboardPolicy/copyRightTermsInfo).

Mandarin, Cantonese, Spanish, French, German, Italian, Portuguese, Russian and Vietnamese lessons can be made from [English Wiktionary](https://en.wiktionary.org/), by its contributors, as extracted by [Kaikki](https://kaikki.org/dictionary/) and converted for this app, used under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); each word links to its page there.

The app's own code is under the [MIT License](LICENSE).

## [Docs](https://patarapolw.github.io/lingua_srs/)

- [Getting started](docs/getting-started.md), and all the [features](docs/features.md)
- [Lesson format](docs/lesson-format.md), and [where AI-made content is used](docs/ai-content.md)
- [Keyboard shortcuts](docs/hotkeys.md), and [leeches](docs/leeches.md)
- [Feedback and testing](docs/feedback.md): what helps, and what the app records
- [Privacy policy](docs/privacy-policy.md)
- [Development](docs/development.md): [architecture](docs/architecture.md), [building a release](docs/release.md), the web demo and this website
- [AGENTS.md](AGENTS.md): conventions for contributors and coding agents
