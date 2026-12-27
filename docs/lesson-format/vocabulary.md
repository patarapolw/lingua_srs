# Vocabulary YAML

Use `vocabulary:` as the root, with part-of-speech keys (such as `nouns` and `verbs`) directly
beneath it. Each key contains a list of entries; do not insert another grouping key between a
part-of-speech key and its entries. `target:` at the top names the language studied, and `meaning:`
the language the meanings are written in, so any pair of languages is written the same way. This
Dutch lesson has its meanings in French:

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

Each entry needs the word (`target`) and its meaning (`meaning`); in an example, `target` is the
sentence and `meaning` its translation. At the top of the file, `target:` and `meaning:` are
languages; inside an entry, they are the word and its meaning. `tts`, `audio`, `notes`,
`disambiguation`, `id` and `examples` are optional, and so are the reading and character-form fields
under [Readings and character forms](readings.md).

- **`meaning:`** at the top is optional. Without it, the lesson's meanings are in the language of
  its first language-code meaning key (`en:`, below), or in no language in particular: the cards are
  named `NL` and `Meaning` instead of `NL ➔ FR` and `FR ➔ NL`, and AI chats answer in English. The
  app never asks for it. Older files name it `native:` (or `native_lang:`), which is still read.
- **Other keys for the word and its meaning.** `term:` and `word:` are read as `target`, and
  `translation:`, `native:` and `trans:` as `meaning`. A language's code is read too, as older files
  and exports write it (`ko:` for the word and `en:` for its meaning): a code is the word when it is
  the lesson's language (`target:`), and the meaning when it is the language of the meanings
  (`meaning:`). Without `meaning:`, the first of `ko`, `ja`, `zh`, `cmn`, `yue`, `es`, `fr`, `de`,
  `ru`, `it`, `pt`, `ar` and `en` that is not the lesson's language is the meaning, and names the
  language of the meanings. Any other key is not the word or the meaning: with `meaning: fr`, an
  `en:` is left out. Export, AI chats and the app write `target` and `meaning`, and words the app
  adds to a file use the keys its other words use.
- **`tts`** is alternate text for text-to-speech, used when there is no `audio` file (or its *Use
  this recording* box is unticked), for example to spell out a number. It also works on entries in
  `examples`. The older names `ko_text` (`<language>_text`) and `target_text` are still read, and
  export writes `tts`.
  - **Locale prefix.** Start the `tts` text with a locale and a colon, with no space after the
    colon, to have it spoken by another voice than the lesson's language: `tts: "zh-TW:垃圾"` is said
    by a Taiwanese Mandarin voice, `tts: "ko:세 개"` by a Korean one.
    - The locale is a 2–3 letter language with an optional script or region (`zh`, `zh-TW`,
      `zh-Hant`), with no text in front of it. A colon followed by whitespace is always text, and so
      is anything before the colon that is not a locale (`10:30`). The prefix is kept as part of the
      text in the editor, and is not spoken.
    - A prefix with no text after it (`tts: "zh-TW:"`) says the word or sentence itself in that
      locale. A prefix whose language is unknown (`xx:`) is ignored: the rest, or the word or
      sentence, is spoken in the lesson's language, and the `tts` text is kept as written.
    - The prefix only picks the voice: how the characters are read is up to that voice, so to force
      a reading, respell it (`tts: "樂色"` for lè sè).
    - On Android, the editors' *Spoken in …* button picks the prefix from the languages the phone
      can speak.
  - **Marks that are not read out.** Text-to-speech (of the `tts` text, or of the word or sentence
    while it is blank) leaves out asides in brackets, with the space before them: `(…)`, `（…）`,
    `[…]`, `［…］` and `【…】`, so `먹다 (to eat)` is said as `먹다`. A markdown link keeps its text. A `/`,
    `／`, `|` or `｜` between alternatives, and an arrow (`→`, `←`, `↔`, `⇒`), is said as a short
    pause: `은/는` as `은, 는`, not "은 slash 는". A slash between digits (`1/2`, `3/14`) is kept, for the
    voice to read as a number or date. Bold, cloze blanks and the marks `#`, `*`, `_`, `~` and
    `` ` `` are never spoken. To have a mark read out, or an aside said, write it out in `tts`.
- **Notes** are Markdown (`**bold**`, `*italic*`), written as one string or a list of strings (one
  paragraph each). Notes on an example are imported as sentence notes, shown on the card back, and
  editable from the Sentence Pool. Per-card back notes are edited in the vocabulary editor.
  - `<Spoiler>...</Spoiler>` hides its text until tapped, as in lessons, in notes and AI chats too.
  - A notes field is a small *Add … note* button while it is empty, shows the rendered Markdown once
    it has text (with an *Edit* button), and has a *Preview* button while being edited. Online
    images in notes are saved on disk the first time they are shown (`image_cache/`, next to the
    audio cache), so they show again offline and after a restart.
  - Every Markdown editor (notes fields and the lesson editor) converts copied HTML, such as a web
    page or a Google Docs selection, to Markdown when you paste. Copied text without formatting
    pastes as it is.
- **Emphasis** is required in the target-language sentence of every example: wrap the word being
  studied in `**bold**`, or the import fails. The error lists every file (a path inside a zip, or
  under the chosen folder) with every such sentence in it, so they can be fixed in one pass; other
  files still import. The app uses it for cloze cards. A sentence can have several emphasized
  segments, and every one becomes a blank. The translation may be emphasized too, but need not be.
  Sentences and their translations are shown as plain text apart from `**bold**`, so other Markdown
  (such as `*italic*`) appears as typed; only notes are rendered as Markdown.
- **Shared sentences.** The Sentence Pool holds each sentence once, as plain text, even when several
  words list it as an example. The `**` emphasis belongs to the word: two words can mark different
  parts of the same sentence.
  - Edit the text from the Sentence Pool or from a word's example editor (which warns that the text
    changes for every word that uses the sentence, and requires `**` in the sentence); edit the
    emphasis from the word.
  - In the app, the emphasis need not be typed: select a part of the sentence or translation and
    choose **Emphasize** in the menu over the selection (**Remove emphasis** when it is already
    emphasized). On a computer, Ctrl+B (⌘B on a Mac) does the same, and with nothing selected
    toggles the word at the cursor. A pool sentence's example editor opens with its text locked, so
    only the emphasis can change, until **Edit text** is tapped.
  - When the text of a shared sentence changes, each word keeps its emphasis wherever the
    surrounding text is unchanged, and otherwise it is suggested again from the word.
- **`disambiguation`** shows an extra cue on the card front. Cards with the same front prompt are
  flagged even when their example sentences differ.
- **`id`** makes entries explicitly share SRS progress (including across part-of-speech groups) or
  forces separate identities. Without an `id`, entries with the same target form and meaning share
  progress; different meanings get separate generated IDs. So an entry is identified by its `id`, or
  without one by its word and translation together; see
  [Importing a file again](importing.md#importing-a-file-again) for what happens when either is
  edited.
