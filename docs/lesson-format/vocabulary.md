# Vocabulary YAML

A lesson's words are listed under `vocabulary:`, grouped by part of speech, such as `nouns` and
`verbs`. This Dutch lesson has its meanings in French:

```yaml
target: nl
meaning: fr
vocabulary:
  nouns:
    - target: "brood"
      meaning: "pain"
      audio: "https://example.com/word-audio.mp3"
      notes: "Optional **Markdown** notes"
      examples:
       - target: "Ik eet **brood**."
         meaning: "Je mange du **pain**."
         notes: "Optional *Markdown* notes for this sentence."
       - target: "Het **brood** is vers."
         audio: "https://example.com/sentence-audio.mp3"
         meaning: "Le **pain** est frais."
  verbs:
    - target: "maken"
      meaning: "faire"
      notes:
        - "First paragraph of **Markdown** notes."
        - "Second paragraph."
  numbers:
    - target: "3 broden"
      tts: "drie broden"
      meaning: "trois pains"
```

- **At the top of the file**, `target:` is the language studied, and `meaning:` the language of the
  meanings.
- **In a word**, `target` is the word, and `meaning` its meaning. Both are needed.
- **In an example**, `target` is the sentence, and `meaning` its translation.

The part of speech comes directly under `vocabulary:`, and the words directly under it, with no
other level between them.

## Optional fields

| Field | What it is |
| --- | --- |
| `examples` | [Example sentences](#example-sentences) |
| `notes` | [Notes](#notes), in Markdown |
| `audio` | A link to a recording, for a word or an example |
| `tts` | [Text to speak](#text-to-speech) instead of what is written, for a word or an example |
| `disambiguation` | A hint on the front of the card, to tell it from cards with the same front |
| `id` | [Which entries are one word](#the-same-word-in-several-places) |

A word can also have [readings and character forms](readings.md), and turn on
[reading cards](reading-cards.md) with `cards`.

## Example sentences

Put the studied word in `**bold**` in every example, or the file isn't imported. The app blanks out
this part on cards. If several parts are bold, each is blanked out.

- **The translation** can have bold too, but doesn't need it.
- **Other Markdown** doesn't work in a sentence: `*italic*` is shown as typed. In notes it does.
- **If bold is missing**, the import lists every such sentence in every file. Other files are still
  imported.

### Sentences shared by several words

The Sentence Pool has each sentence once, even if several words use it. The bold part belongs to the
word, so two words can mark different parts of one sentence.

- **To change the text** in the app, edit the sentence in the Sentence Pool or in the word's editor.
  It changes for every word that uses it. Each word keeps its bold part, or gets a new suggestion if
  the text around it changed.
- **To change the bold part**, open the example in the word's editor. Select a part and choose
  **Emphasize** or **Remove emphasis**, or press Ctrl+B (⌘B on a Mac).
- **An example from the pool** opens with its text locked. **Edit text** unlocks it.

## Notes

Notes are Markdown: one text, or a list with one paragraph each. Notes on an example are shown with
the sentence on the back of the card. A card's own review notes are written in the app.

- **Hidden text:** `<Spoiler>...</Spoiler>` hides its text until you tap it.
- **Images** from the web are saved on the device the first time they are shown, and then work
  offline.
- **Pasting** text from a web page or Google Docs into a Markdown editor of the app converts it to
  Markdown.

## Text-to-speech

`tts` is spoken when there is no recording, or when its *Use this recording* box is unticked. Use it
to spell out a number, for example.

### Another voice

Start the text with a language code and a colon, without a space after it, to use another voice than
the lesson's: `tts: "zh-TW:垃圾"` has a Taiwanese voice, and `tts: "ko:세 개"` a Korean one.

- **The code** is a language of 2 or 3 letters, with a script or region if needed: `zh`, `zh-TW` or
  `zh-Hant`. Anything else before a colon is spoken as text, as in `10:30`, and so is a colon with a
  space after it.
- **With no text after it** (`tts: "zh-TW:"`), the word or sentence itself is spoken in that voice.
- **An unknown code** (`xx:`) is ignored, and the lesson's language is used.
- **How characters are read** is up to the voice. To force a reading, write other characters:
  `tts: "樂色"` for lè sè.

On Android, *Spoken in …* in the editors picks the code from the voices of the phone.

### What is not spoken

These apply to `tts`, and to the word or sentence when there is no `tts`:

- **Text in brackets** is left out: `먹다 (to eat)` is spoken as `먹다`. This goes for `()`, `[]` and
  `【】`, and their full-width forms.
- **`/`, `|` and arrows** are a short pause: `은/는` is spoken as `은, 는`. A slash between digits, as
  in `1/2`, is left for the voice to read.
- **Markdown marks** and blanks are left out. A link is spoken as its text.

To have one of these spoken, write it out in `tts`.

## The same word in several places

Entries with the same word and meaning are one word, and share their progress, even in different
lessons or parts of speech. With another meaning, an entry is another word.

An `id` decides this instead: entries with the same `id` are one word, and those with different ones
are separate. [Importing a file again](importing.md#importing-a-file-again) says what happens when
you change an entry.

## Other names for the fields

The app writes `target` and `meaning`, but also reads other names, such as those of older files:

| Written as | Also read |
| --- | --- |
| `target`, in a word or example | `term`, `word`, or the code of the lesson's language, such as `ko` |
| `meaning`, in a word or example | `translation`, `native`, `trans`, or the code of the meanings' language, such as `en` |
| `meaning:`, at the top | `native:`, `native_lang:` |
| `tts` | `target_text`, or `ko_text` with the code of any language |

### Without `meaning:` at the top

The language of the meanings is then the first of these codes that a word has, other than the
lesson's language: `ko`, `ja`, `zh`, `cmn`, `yue`, `es`, `fr`, `de`, `ru`, `it`, `pt`, `ar`, `en`.

If there is none, the meanings are in no particular language. The cards are then named `NL` and
`Meaning` instead of `NL ➔ FR`, and AI chats answer in English.

### Codes of other languages

A code that is neither the lesson's language nor that of the meanings is left out: with
`meaning: fr`, an `en:` is not read. Words that the app adds to a file use the names its other words
use.
