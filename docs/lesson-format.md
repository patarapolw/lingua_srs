# Lesson Format

Lessons are Markdown files with YAML frontmatter (or plain YAML). [lesson-examples.md](lesson-examples.md) shows whole lessons and what the app reads from them, and [vocabulary-section-examples.md](vocabulary-section-examples.md) shows `## Vocabulary` sections and how they move into the frontmatter. Write them in the app via **Add Lessons**, or import files, folders and ZIP archives. To write them on a computer with a live preview, see [Editing lessons outside the app](#editing-lessons-outside-the-app).

## Lesson name and hierarchy

In **Add Lessons**, enter a lesson name in the single-line **Lesson name** field. Use `::` to separate hierarchy levels:

```text
Unit 2::Lesson 1
```

The first part becomes the parent unit; remaining parts form the lesson title and any deeper hierarchy (`Topic::Subtopic::Lesson A`). A single name such as `Greetings` creates a top-level lesson.

## Vocabulary YAML

Use `vocabulary:` as the root, with part-of-speech keys (such as `nouns` and `verbs`) directly beneath it. Each key contains a list of entries; do not insert another grouping key between a part-of-speech key and its entries. `target:` at the top names the language studied, and `meaning:` the language the meanings are written in, so any pair of languages is written the same way. This Dutch lesson has its meanings in French:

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

Each entry needs the word (`target`) and its meaning (`meaning`); in an example, `target` is the sentence and `meaning` its translation. At the top of the file, `target:` and `meaning:` are languages; inside an entry, they are the word and its meaning. `tts`, `audio`, `notes`, `disambiguation`, `id` and `examples` are optional, and so are the reading and character-form fields under [Readings and character forms](#readings-and-character-forms).

- **`meaning:`** at the top is optional. Without it, the lesson's meanings are in the language of its first language-code meaning key (`en:`, below), or in no language in particular: the cards are named `NL` and `Meaning` instead of `NL ➔ FR` and `FR ➔ NL`, and AI chats answer in English. The app never asks for it. Older files name it `native:` (or `native_lang:`), which is still read.
- **Other keys for the word and its meaning.** `term:` and `word:` are read as `target`, and `translation:`, `native:` and `trans:` as `meaning`. A language's code is read too, as older files and exports write it (`ko:` for the word and `en:` for its meaning): a code is the word when it is the lesson's language (`target:`), and the meaning when it is the language of the meanings (`meaning:`). Without `meaning:`, the first of `ko`, `ja`, `zh`, `cmn`, `yue`, `es`, `fr`, `de`, `ru`, `it`, `pt`, `ar` and `en` that is not the lesson's language is the meaning, and names the language of the meanings. Any other key is not the word or the meaning: with `meaning: fr`, an `en:` is left out. Export, AI chats and the app write `target` and `meaning`, and words the app adds to a file use the keys its other words use.
- **`tts`** is alternate text for text-to-speech, used when there is no `audio` file (or its *Use this recording* box is unticked), for example to spell out a number. It also works on entries in `examples`. The older names `ko_text` (`<language>_text`) and `target_text` are still read, and export writes `tts`.
  - **Locale prefix.** Start the `tts` text with a locale and a colon, with no space after the colon, to have it spoken by another voice than the lesson's language: `tts: "zh-TW:垃圾"` is said by a Taiwanese Mandarin voice, `tts: "ko:세 개"` by a Korean one. The locale is a 2–3 letter language with an optional script or region (`zh`, `zh-TW`, `zh-Hant`), with no text in front of it. A colon followed by whitespace is always text, and so is anything before the colon that is not a locale (`10:30`). The prefix is kept as part of the text in the editor, and is not spoken. A prefix with no text after it (`tts: "zh-TW:"`) says the word or sentence itself in that locale. A prefix whose language is unknown (`xx:`) is ignored: the rest, or the word or sentence, is spoken in the lesson's language, and the `tts` text is kept as written. The prefix only picks the voice: how the characters are read is up to that voice, so to force a reading, respell it (`tts: "樂色"` for lè sè). On Android, the editors' *Spoken in …* button picks the prefix from the languages the phone can speak.
  - **Marks that are not read out.** Text-to-speech (of the `tts` text, or of the word or sentence while it is blank) leaves out asides in brackets, with the space before them: `(…)`, `（…）`, `[…]`, `［…］` and `【…】`, so `먹다 (to eat)` is said as `먹다`. A markdown link keeps its text. A `/`, `／`, `|` or `｜` between alternatives, and an arrow (`→`, `←`, `↔`, `⇒`), is said as a short pause: `은/는` as `은, 는`, not "은 slash 는". A slash between digits (`1/2`, `3/14`) is kept, for the voice to read as a number or date. Bold, cloze blanks and the marks `#`, `*`, `_`, `~` and `` ` `` are never spoken. To have a mark read out, or an aside said, write it out in `tts`.
- **Notes** are Markdown (`**bold**`, `*italic*`), written as one string or a list of strings (one paragraph each). Notes on an example are imported as sentence notes, shown on the card back, and editable from the Sentence Pool. Per-card back notes are edited in the vocabulary editor. `<Spoiler>...</Spoiler>` hides its text until tapped, as in lessons, in notes and AI chats too. A notes field is a small *Add … note* button while it is empty, shows the rendered Markdown once it has text (with an *Edit* button), and has a *Preview* button while being edited. Online images in notes are saved on disk the first time they are shown (`image_cache/`, next to the audio cache), so they show again offline and after a restart. Every Markdown editor (notes fields and the lesson editor) converts copied HTML, such as a web page or a Google Docs selection, to Markdown when you paste. Copied text without formatting pastes as it is.
- **Emphasis** is required in the target-language sentence of every example: wrap the word being studied in `**bold**`, or the import fails. The error lists every file (a path inside a zip, or under the chosen folder) with every such sentence in it, so they can be fixed in one pass; other files still import. The app uses it for cloze cards. A sentence can have several emphasized segments, and every one becomes a blank. The translation may be emphasized too, but need not be. Sentences and their translations are shown as plain text apart from `**bold**`, so other Markdown (such as `*italic*`) appears as typed; only notes are rendered as Markdown.
- **Shared sentences.** The Sentence Pool holds each sentence once, as plain text, even when several words list it as an example. The `**` emphasis belongs to the word: two words can mark different parts of the same sentence. Edit the text from the Sentence Pool or from a word's example editor (which warns that the text changes for every word that uses the sentence, and requires `**` in the sentence); edit the emphasis from the word. In the app, the emphasis need not be typed: select a part of the sentence or translation and choose **Emphasize** in the menu over the selection (**Remove emphasis** when it is already emphasized). On a computer, Ctrl+B (⌘B on a Mac) does the same, and with nothing selected toggles the word at the cursor. A pool sentence's example editor opens with its text locked, so only the emphasis can change, until **Edit text** is tapped. When the text of a shared sentence changes, each word keeps its emphasis wherever the surrounding text is unchanged, and otherwise it is suggested again from the word.
- **`disambiguation`** shows an extra cue on the card front. Cards with the same front prompt are flagged even when their example sentences differ.
- **`id`** makes entries explicitly share SRS progress (including across part-of-speech groups) or forces separate identities. Without an `id`, entries with the same target form and meaning share progress; different meanings get separate generated IDs. So an entry is identified by its `id`, or without one by its word and translation together; see [Importing a file again](#importing-a-file-again) for what happens when either is edited.

## Readings and character forms

A word can say how it is read and how else it is written. These fields are optional, are shown on the answer side of the word's cards (never on the front), and can be edited in the vocabulary editor. A reading can also be asked for, by [reading cards](#reading-cards), which are off until turned on.

Mandarin Chinese: `pinyin` (or `reading`), `simplified` and `traditional`; also `jyutping`, its Cantonese reading, and `zhuyin` (or `bopomofo`, `注音`), its Zhuyin.

```yaml
target: zh-CN
meaning: en
vocabulary:
  nouns:
    - target: "学生"
      pinyin: "xuésheng"
      simplified: "学生"
      traditional: "學生"
      zhuyin: "ㄒㄩㄝˊ ㄕㄥ˙"
      meaning: "student"
```

Cantonese (`target: yue`, or Chinese of Hong Kong or Macau: `zh-HK`, `zh-MO`, `zh-yue`): `jyutping` (or `粵拼`, or `reading`), `simplified` and `traditional`; also `pinyin`, its Mandarin reading.

```yaml
target: zh-HK
meaning: en
vocabulary:
  nouns:
    - target: "學生"
      jyutping: "hok6 saang1"
      pinyin: "xuésheng"
      meaning: "student"
```

Korean: `hanja`, for a Sino-Korean word. Japanese: `reading` for a word written in kanji, or `kanji` for a word written in kana. Any language: `variants`, for other ways the word is written.

```yaml
target: ko
meaning: en
vocabulary:
  nouns:
    - target: "학생"
      hanja: "學生"
      meaning: "student"
```

Several alternatives: a reading or form can list more than one, as a YAML list or in one string split by `/`, `;` or `、`. They are alternatives for the same word and meaning (誰 is read shéi or shuí; 台灣 is also written 臺灣). A reading that goes with a different meaning, such as 行 háng (row) and xíng (to walk), belongs in an entry of its own.

```yaml
target: zh-TW
meaning: en
vocabulary:
  pronouns:
    - target: "誰"
      pinyin: ["shéi", "shuí"]
      simplified: "谁"
      meaning: "who"
  nouns:
    - target: "台灣"
      pinyin: "Táiwān"
      traditional: ["臺灣", "台灣"]
      meaning: "Taiwan"
```

The card shows the alternatives with a slash between them (*shéi / shuí*, *Traditional: 臺灣*, leaving out the form the word is already written in), and the character zoom draws each variant on its own. Export, and writing words back to a lesson file, write a list when there is more than one.

- **Importing the file again** treats these like the word and its translation: one edited in the app stays while the file's entry is as it was, and one changed in the file is taken. Writing the app's words back to a folder writes them too, under the key the entry already uses.
- **Tone numbers.** Pinyin written with tone numbers, as Pleco and CC-CEDICT write it (`pinyin: xue2sheng5`, `lu:4`), is shown with tone marks on the card (*xuésheng*, *lǜ*). The file and the editor keep it as written. Jyutping is shown as written, since it is written with tone numbers (`nei5 hou2`).
- **`reading`** is how the word is read, in any language whose writing does not show it, such as kana for a Japanese word. `pinyin` is that reading in a Mandarin lesson, and `jyutping` in a Cantonese one. When an entry has more than one, the first one is used. Export writes `pinyin` in a Mandarin lesson, `jyutping` in a Cantonese one and `reading` in any other.
- **The field's name says how a reading is read; the lesson's language says how it is spoken** (#566). A `pinyin:` field is always pinyin: in a Cantonese lesson it is kept as the word's pinyin, shown as *Pinyin: xuésheng*, with tone marks. A `jyutping:` field is always Jyutping: in a Mandarin lesson it is the word's Jyutping, shown as written (*Jyutping: hok6 saang1*). Each is written back under its own name. Text-to-speech follows the lesson's language, whatever the fields: a Cantonese lesson is spoken in Cantonese. Each can be asked by [reading cards](#reading-cards) of its own (`cards: pinyin`, `jyutping` or `zhuyin`), checked as its system is: a Cantonese word's pinyin is typed with tone numbers and checked as in a Mandarin lesson. A Cantonese lesson that wrote its Jyutping under `pinyin:` (as the app's export did before) should rename the key to `jyutping:` (or `reading:`): otherwise, importing it again reads it as pinyin, and the word's reading is left empty.
- **`zhuyin`** (also `bopomofo` or `注音`) is a Mandarin word's Zhuyin, also called Bopomofo (`ㄒㄩㄝˊ ㄕㄥ˙`), shown as *Zhuyin: ㄒㄩㄝˊ ㄕㄥ˙*. It is not asked by reading cards: those ask for the pinyin.
- **`simplified`** and **`traditional`** record both forms of a Chinese word, whichever one the lesson is written in. The card shows the form that differs from the word itself: a `学生` card shows *Traditional: 學生*.
- **`hanja`** is the Hanja of a Korean word, shown as *Hanja: 學生*. Leave it out for a native Korean word. New words whose Hanja are in words already reviewed come first (see [New and due cards](features/review.md#new-and-due-cards)). A word with more than one Hanja form for the same meaning lists them all, such as a full and an abbreviated character (`target: 국`, `hanja: [國, 国]`).
- **`kanji`** is the kanji of a Japanese word written in kana (`target: すし`, `kanji: 寿司`), shown as *Kanji: 寿司*. A word written in kanji takes a `reading` instead.
- **`onyomi`** and **`kunyomi`** are the readings of a kanji studied on its own, in a `kanji` section (see [Kanji](#kanji) below).
- **`variants`** (or `variant`) is how else the word is written, in any language: another spelling (`color`, `variants: colour`; `짜장면`, `variants: 자장면`) or a variant character (`寿司`, `variants: 鮨`). It is shown as *Also written: colour*.
- **`target:`** names the lesson's language, with its region or script (`zh-CN`, `zh-TW`, `zh-Hant`); it is kept, and picks the text-to-speech voice (Taiwanese for `zh-TW` and `zh-Hant`, Cantonese for `zh-HK` and `zh-MO`, mainland otherwise). Language-code keys are the language alone (`zh:`, not `zh-TW:`). A Cantonese or Mandarin lesson can also be keyed by its own code: `target: yue` with `yue:` entries, or `target: cmn` with `cmn:`. Without `target:`, the language is taken from a language-code key (`zh:`; not `en:`, taken for the meaning). With neither, it is the one the script of the words shows: Korean for Hangul, Japanese for kana, and for Han characters alone Chinese, or Japanese when the lesson has kana elsewhere; for a lesson without words, the script of its text. In **Add Lessons**, Han characters alone are read as the screen's **Language** when that is written in them (Japanese, Mandarin of any region, Cantonese). Latin text alone could be many languages, and neither do words in both Hangul and kana decide, so then the lesson is in the **Language** picked in Add Lessons. Until one is picked, that is the language the app shows, which is taken only if it could be the text's (Spanish, but not Korean, for Latin letters); otherwise the app asks: with a **Choose language** button over the preview, and for files, folders and ZIP archives, once for all the lessons that need it. A file imported before keeps the language its lesson has. Adding `target:` to the file skips the question. A region that says nothing more than the language is dropped: `ko-KR` is `ko`, `ja-JP` is `ja`, `th-TH` is `th`, and likewise `vi-VN`, `id-ID`, `tr-TR`, `de-DE`, `it-IT`, `ru-RU`, `pl-PL`, `uk-UA`, `cs-CZ`, `hu-HU`, `ro-RO`, `el-GR`, `he-IL`, `hi-IN`, `fi-FI` and `da-DK`. A region that tells a variant apart is kept (`pt-BR`, `en-GB`, `de-AT`), and Chinese, English, Spanish, Portuguese, French and Arabic always keep theirs.

## Kanji

A Japanese lesson can study kanji on their own: put them in a `kanji` (or `漢字`) section, each with its meaning and its readings, `onyomi` and `kunyomi` (or `on`/`kun`, `on'yomi`/`kun'yomi`, `音読み`/`訓読み`). Either can list more than one, as other readings do.

```yaml
target: ja
meaning: en
vocabulary:
  kanji:
    - target: "食"
      onyomi: "ショク"
      kunyomi: ["た.べる", "く.う"]
      meaning: "eat, food"
  verbs:
    - target: "食べる"
      reading: "たべる"
      meaning: "to eat"
```

In a `## Vocabulary` list, the same kanji is an entry under `### Kanji`, its on'yomi in katakana and its kun'yomi in hiragana:

```md
### Kanji
- 食 (ショク, た.べる, く.う) - eat, food
```

- A kanji gets one card, from the kanji to its meaning. Its on'yomi and kun'yomi can be asked too, once turned on, each from the kanji and from its meaning (see [Reading cards](#reading-cards)).
- The back of the card shows its readings (*On: ショク*, *Kun: た.べる / く.う*) and the words in your lessons of the same language that are written with it, with their meanings (*食べる to eat*). A word counts when the kanji is in the word, its `kanji` or its `variants`.
- Zooming into a word's characters draws its kanji alone, each apart (食べる as 食; すし with `kanji: [寿司, 鮨]` as 寿 司 and 鮨), with the word and its reading above them. It needs no `kanji` section: a word's zoom shows nothing from it.
- The vocabulary editor has *On'yomi* and *Kun'yomi* fields for an entry in a `kanji` section. They are exported, backed up, synced and written back to the lesson file like other readings.
- Outside a `kanji` section, an entry with `onyomi` or `kunyomi` is a word like any other: they are kept and shown, but no card asks for them, and the import preview warns about it. A word's own reading is its `reading`.

## Reading cards

A card is named by what its front shows and what it asks for; its back always shows the whole word. Every word has a card with the word on the front, asking for its meaning, and one with the meaning on the front (and a sentence with the word blanked out), asking for the word. A word with a reading can also be asked for the reading, from either front (#470):

- **From the word:** 食べる to *たべる*, 学生 to *xuésheng*. In Japanese, a word written in kana with its `kanji` is asked from the kanji (寿司 to *すし*). In Korean, a word with `hanja` is asked from its Hanja, for the word itself (學生 to *학생*).
- **From the meaning:** *to eat* to *たべる*, *student* to *xuésheng*: the front is the meaning card's, and the card asks how the word is read rather than how it is written. Not offered when the reading is the word itself, as for a Korean word's Hangul or a Japanese word written in kana: its meaning card already asks for it.
- **A kanji's readings:** an entry in a `kanji` section has two cards for its on'yomi, from the kanji and from its meaning, and two for its kun'yomi; each asks for a reading of its kind, and any one of them is right.

Any language's word with a `reading` that differs from how it is written can have them, not only Chinese, Japanese and Korean. They are off for every word until turned on, with `cards:` in the lesson file, with the word's switches under *Cards › Reading cards* in the vocabulary editor (collapsed unless one is on), or in a lesson's word list, where a word with a reading has *Reading cards* next to its two card chips, which opens a chip for each. `cards:` at the top of a file is for every word in it, and on a word, for that word alone instead:

```yaml
target: ja
meaning: en
cards: reading
vocabulary:
  kanji:
    - target: "食"
      onyomi: "ショク"
      kunyomi: ["た.べる", "く.う"]
      meaning: "eat, food"
  verbs:
    - target: "食べる"
      reading: "たべる"
      meaning: "to eat"
      cards: [reading, meaning-reading]
  nouns:
    - target: "すし"
      kanji: "寿司"
      meaning: "sushi"
      cards: []
```

- **Names.** `reading` is every card asking for a reading from the word (a kanji's on'yomi and kun'yomi too), `meaning-reading` every one asking for it from the meaning, `onyomi` and `kunyomi` (or `on` and `kun`) one of a kanji's from the kanji, and `meaning-onyomi` and `meaning-kunyomi` one from its meaning. A reading in another system than the lesson's own (#566) has cards of its own, which `reading` doesn't turn on: `pinyin` (a Cantonese word's), `jyutping` (a Mandarin word's) and `zhuyin` (or `bopomofo`), from the word, and `meaning-pinyin`, `meaning-jyutping` and `meaning-zhuyin` from the meaning. Write one name or a list; `cards: []` on a word turns none on. A card the word has no reading for is not made. The two cards every word has are not listed: their own rules decide them.
- **Importing again** turns on a card the file names that the word does not have yet, and leaves the others as they are: a card turned off in the app stays off, with its progress. Taking a name out of the file turns nothing off.
- **Export and writing back** write a word's `cards:` with the reading cards it has on, when they differ from what the file turns on for it.
- **The front** gives nothing away: no reading, no audio before the answer, and its example sentence only with the word blanked out, as on the meaning card: in any language, the sentence could otherwise have the word in it as it is read (a Korean word's Hangul, asked from its Hanja). A kanji's reading cards show no sentence: they ask for the character's readings, not one word's. The *Hints* of the card with the same front are shown on it.
- **Typing the answer.** A reading card's front opens *Your answer* to type in (with the keyboard's focus on a computer and in the web version); Enter or **Show Answer** shows the answer (a tap on the card doesn't while *Your answer* is open), and the back, the same as every card's, checks what was typed. The answer box moves up, right under the word and its meaning, and is outlined in green or red; under its field it says *Right* or *Wrong* and shows what was typed, the wrong parts in red and underlined. The whole box is scrolled into view, and stays in view above the keyboard while its field is focused.
  - **In any language:** case, spaces and punctuation don't count (`Hok6 saang1` is `hok6saang1`). The keyboard doesn't autocorrect what is typed, so romaji, pinyin and Jyutping aren't turned into English words; its suggestions stay on, since on Android turning them off leaves Gboard with Latin letters only (#570).
  - **Several answers:** a reading with alternatives (誰 `shéi / shuí`) takes any one of them. More than one typed, split by `/`, `;`, `,` or `、`, is right when each of them is. On a kanji's on'yomi and kun'yomi cards, any one reading of the kind is enough.
  - **Japanese:** hiragana and katakana alike (`しょく` for ショク). A kun'yomi with a dot before its okurigana is right whole, with or without the dot, or as its stem: た.べる as `たべる`, `た.べる` or `た`.
    - **Romaji turns into kana as it is typed**, as an input method does, so a keyboard without Japanese (or one that offers kanji) isn't needed: `taberu` is `たべる`, `kitte` `きって`, `ra-men` `らーめん`. An on'yomi card turns it into katakana (`shoku` is `ショク`), and so do capitals anywhere (`SHOKU`), though not one capital alone, as a keyboard may make after a space (`Oyogu` is `およぐ`). A letter that doesn't finish a kana yet (`k`, `ky`) waits for the next, and so does an `n` at the end: the next letter makes it `な` or `ん` (`kani` is `かに`, `kanji` `かんじ`). `nn` is `ん` at once, as are `n'` and an `n` before a consonant, so `konnnichiha` is `こんにちは` and `onnna` `おんな`. Showing the answer turns a final `n` into `ん` (`hon` is `ほん`). Punctuation and spaces stay as typed, and kana typed with a Japanese keyboard is left as it is.
    - The **あ** button in the answer box's title row (**ア** on an on'yomi card) turns this off and on. It is kept on the device, on until turned off. Turned on again, it turns what was already typed.
  - **Mandarin:** type the pinyin with tone numbers (`xue2sheng5`); it shows with tone marks under the box as you type (*xuésheng*), and the back shows it so, with the wrong syllables marked. The neutral tone is 5, 0 or no number (`xue2sheng`); a tone 1 to 4 on a neutral syllable is wrong, and so is a missing number on a syllable with a tone. 一 and 不 also take the tones they change to: 一个 is right as `yi1ge4` or `yi2ge4`, 不是 as `bu4shi4` or `bu2shi4`. Apostrophes don't count, `v` or `u:` is `ü` (`nv3`), and tone marks typed are read too.
  - **Cantonese:** Jyutping with its tone numbers, as written (`hok6 saang1`).
  - **Pinyin, Jyutping and Zhuyin cards** check their reading as its system is, whatever the lesson's language: pinyin as in Mandarin, Jyutping as in Cantonese, and Zhuyin as written, with its tone marks (`ㄒㄩㄝˊ ㄕㄥ˙`; spaces don't count).
  - **Grading:** after a wrong answer, Again is the wide button and Enter presses it; after a right one, Good is, as on every card. Any button can still be pressed.
- A reading card turned on whose reading is later cleared keeps its progress, and is left out of reviews until the word has a reading again.

## Markdown frontmatter

Markdown imports must have YAML frontmatter containing a `vocabulary:` key, or no frontmatter and a `## Vocabulary` section (see [Vocabulary sections](#vocabulary-sections)). The key can be empty, and the Markdown body is optional. The first heading supplies the lesson title unless a name is supplied separately:

```markdown
---
target: es
vocabulary:
---

# Lesson 1: Example title

Lesson notes go here.
```

Frontmatter-only Markdown imports the same as equivalent plain YAML. The body is kept for reading from the lesson list and can be edited and saved at any time.

A `## Vocabulary` section in the body is left out when the lesson is imported, from that heading to the next `## ` heading, a `<!-- /Vocabulary -->` line, or the end of the file: the words are in the frontmatter, and the app lists them under **View Vocabulary**. The section and closing comment are not stored, so the reader does not show them and an export does not write them back. If it is the only section after the title, the lesson has no Markdown content. Other headings, such as `## Vocabulary list` or `### Vocabulary`, are not filtered.

To keep a footer without adding a heading to the page or table of contents, put the closing comment on its own line:

```markdown
## Vocabulary
Preview words here.
<!-- /Vocabulary -->

Footer text here.
```

The reader renders `<AudioButton src="...">` and `<TTS>...</TTS>` controls, and `<YouTube id="...">` embeds (also `list`, `src` or `start` attributes). `<TTS>` text is spoken in the lesson's language, region included (`zh-TW`), or in the tag's `lang` (`<TTS lang="ja">こんにちは</TTS>`), which VitePress reads too. A locale prefix in the text (`<TTS>ja:こんにちは</TTS>`) speaks it in that locale instead, before either; VitePress would read the prefix aloud, so `lang` suits a lesson written for both. `<Spoiler>...</Spoiler>` is blurred until hovered on desktop or tapped on touch devices. Markdown inside a spoiler is rendered: `<Spoiler>my **brother**</Spoiler>`. Lessons written with the older `<span class="spoiler">...</span>` still work the same. Scripts and event attributes (`onclick="..."`), and capitalised tags the reader does not know (`<VocabQuiz />`), are left out.

The reader shows the lesson as a web page, so HTML in the Markdown is rendered by the browser engine of the device, not by the app: `<ins>`, `<u>`, `<mark>`, `<sup>`, `<sub>`, `<del>`, `<s>`, `<em>`, `<strong>`, `<br>` (also inside a table cell), `<div>`, `<ul>`, `<table>`, `<img>` and the rest work as they do on the web. Markdown works inside a block once a blank line separates it from the HTML tag, as on GitHub. Styles are the reader's own, and `<style>`, `<script>` and `<iframe>` are removed.

A `<details>` block folds part of a lesson away until its `<summary>` is tapped. Markdown works inside it, headings included; `<details open>` starts unfolded, and a block can sit inside another:

```html
<details>
<summary>Examples</summary>

- 저는 **학생**이에요
- 저는 **선생님**이에요

</details>
```

A YouTube video shows its thumbnail and title; tap it to start the embedded player.

To start a video partway through, give `start` a time: `<YouTube id="..." start="1:30" />`. It takes seconds (`90`), minutes and seconds (`1:30`, `1:02:03` with hours) or YouTube's own `1m30s`. A `src` link that already has a time (`https://youtu.be/...?t=90`) starts there too; `start` wins when both are given. The thumbnail shows the time (*From 1:30*), and **Open on YouTube at 1:30** opens the video there.

If the video cannot play,
use **Open on YouTube** to open the video or playlist outside the player. On Android and iOS, rotating an active player
to landscape opens it fullscreen; rotating back to portrait returns it to the lesson.

The reader shows the whole lesson as one page, so long lessons scroll smoothly, and the text can be selected across sections. The comments `<!-- chunk -->`, `<!-- chunk:start -->` and `<!-- chunk:end -->`, which earlier versions used to cut a lesson into pieces, are no longer needed; they render as nothing, like any HTML comment.

### Links between lessons and to sections

Link to another lesson, or to a section, by its name in double brackets. The link reads as what it names, so the source stays readable as plain text:

```markdown
See [[Lesson 1]] for the vocabulary.
The past tense is in [[Unit 2::Lesson 1#Past tense]].
Review [[#Greetings]] before you start.
[[Lesson 1#Past tense|the past-tense table]]
```

- **`[[Lesson 1]]`** opens the lesson titled *Lesson 1*. When two lessons share a title, add folders in front with `::` (`[[Unit 2::Lesson 1]]`), the same way lesson names are written; otherwise the one nearest in the folder tree to the lesson with the link opens. Case does not matter.
- **`#Heading`** after a lesson name opens that lesson at the heading. On its own (`[[#Greetings]]`) it scrolls to the heading in the same lesson. Write the heading's text as it reads; case and punctuation do not matter, so `[[#Hello, World!]]` and `[[#hello-world]]` find the same heading.
- **`|label`** sets the text shown. Without it, the link shows its target, with `›` between parts: `Unit 2 › Lesson 1 › Past tense`.
- Plain Markdown links to a heading in the same lesson work too: `[greetings](#greetings)` or `[greetings](<#Greetings>)`.

A link to a lesson or heading that does not exist says so when tapped. Brackets inside code (`` `[[...]]` ``) are left as they are.

#### Links to `.md` files

A lesson folder can also be written and previewed outside the app (see [Editing lessons outside the app](#editing-lessons-outside-the-app)), and the same links work in both. Links between lesson files, the way VitePress, Obsidian, VS Code and GitHub write them, open the lesson they point to:

```markdown
[Lesson 1](../unit-2/lesson-1.md#past-tense)
[Lesson 1](../unit-2/lesson-1#past-tense)
[Unit 2](../unit-2/)
[Intro](/intro.md)
```

- **Forms:** a link may name the file (`lesson-1.md`), the page VitePress makes of it (`lesson-1.html`, or `lesson-1` with no extension), or a folder (`unit-2/`), which opens its `index.md`. Links to other files, such as `worksheet.pdf`, and links with a scheme (`https:`) are left alone.
- **Virtual path:** every lesson has one, made of folders and a file name.
  - A lesson imported from a folder or ZIP keeps the names of its file and folders as they were on disk (`/unit-2/past_tense/lesson-1.md`), while the app shows the folders renamed (*Unit 2 › Past Tense*).
  - Any other lesson uses its app folders and its title (`/Unit 2/Lesson 1.md`), with characters a file name cannot hold (`/`, `:`, `?`, …) made `_`.
  - When you move a lesson to another folder, its virtual folder follows the app folders.
- **Seeing it:** the lesson's Markdown editor (**Edit Markdown** in the reader) shows its virtual path, and its link button copies a Markdown link to the lesson to paste into another one.
- **Following a link:** it starts from the folder of the lesson it is in. `..` goes up a folder, and a leading `/` starts at the top: the folder that was picked, or the ZIP's top level, which is the same place as in the VitePress preview when you pick the folder VitePress serves. Folder and file names compare ignoring case and punctuation, so `unit-2/lesson-1` also finds a lesson in the folder *Unit 2*. If no lesson is at that path, for example when only part of a course was imported, the nearest lesson with that file name or title opens.
- **Korean names** are kept as whole syllables. macOS can store a name such as `한국어` as separate jamo, which looks the same but would not match, so the app composes it when the lesson is imported, loaded or synced.
- **Export** writes each lesson to its virtual path, so links still work after exporting and importing again.
- **Older lessons:** a lesson imported before file and folder names were kept takes them the next time you import its folder or ZIP, even if its file has not changed and is skipped. It takes them when the file is the only lesson in that app folder it matches by name; until then it uses its title and app folders. Virtual paths follow the real files: there is nothing to rename by hand.
- **Editor vs app:** `[[...]]` links are understood by the app, and by Obsidian for file names, but not by VitePress, VS Code or GitHub. In files you also preview there, use links like the ones above. Heading ids in braces (`{#past-polite}`, below) work in the app and in VitePress.

#### Heading ids and repeated headings

When a heading's text repeats, its anchor gets `-1`, `-2`, … in order, as on GitHub: under `## Present` and `## Past`, two `### Polite` headings are `#polite` and `#polite-1`. To give a heading an anchor of its own, end it with an id in braces, as in markdown-it-attrs:

```markdown
## Past

### Polite {#past-polite}
```

`{#past-polite}` is not shown, and `[[#past-polite|polite past]]` or `[polite past](#past-polite)` links to that heading (from another lesson, `[[Lesson 1#past-polite]]`). Classes and other attributes (`{#id .note lang=ko}`) are allowed and ignored. A link looks for a heading with that id or anchor first, then for one with that text, then for one with the same letters and digits, so an anchor copied from another tool (VitePress writes `1. Intro` as `#_1-intro`) finds its heading too.

## Vocabulary sections

A `## Vocabulary` section lists a lesson's words in its Markdown, as a list or a table, the way you might write them in any notes. You don't need YAML, frontmatter or any other tool to use it:

- **In Add Lessons**, type or paste a title and a `## Vocabulary` section, and the words are read from it ([Lessons without frontmatter](#lessons-without-frontmatter)). The preview shows them before you import, and **Move words to frontmatter** turns them into YAML if you want to edit them that way ([below](#moving-a-vocabulary-section-into-the-frontmatter)).
- **Not in the lesson editor.** **Edit Markdown** in the reader edits the lesson's text only. A `## Vocabulary` section written there is saved as text and shown in the reader, but its words are not added to the lesson and are not studied; the editor says so while the text has one. Add words to an existing lesson in **View Vocabulary** with **Add vocabulary** (+): *Add manually*, or *Add from YAML*.

Only a `## Vocabulary` heading, spelled and capitalised that way, starts a section. `## Vocabularies` or `## vocabulary` is read as ordinary lesson text, so Add Lessons warns about it and suggests renaming it, and the lesson editor warns about it as about `## Vocabulary`.

[vocabulary-section-examples.md](vocabulary-section-examples.md) has an example of every rule below, with the frontmatter each one moves into.

A lesson file imported from a folder or ZIP is read the same way. Whether its words come from the section depends on its frontmatter:

| The file has | It is | Its words come from |
| --- | --- | --- |
| frontmatter with `vocabulary:` | a lesson | the frontmatter; the section is left out of the lesson's text |
| frontmatter without `vocabulary:` | not a lesson (skipped in folders and ZIPs) | — |
| no frontmatter, and a `## Vocabulary` section | a lesson | the section, by the [rules below](#reading-a-vocabulary-section) |
| no frontmatter, and no `## Vocabulary` section | not a lesson (skipped in folders and ZIPs) | — |

So a folder or ZIP can hold a `README.md` or other pages that are not lessons: they have no `## Vocabulary` section. The import screen names the files it skipped this way, so a lesson left out by mistake is easy to spot. To keep a page that has one from being imported, give it frontmatter without `vocabulary:`, such as `title:`. (A file with frontmatter may have the section as well, for example to show the words in a preview such as [VitePress](vitepress.md), which does not show frontmatter.)

### Lessons without frontmatter

A Markdown lesson with no frontmatter, typed into **Add Lessons** or imported from a file, has its words read from its `## Vocabulary` section. Its title is the first `#` heading, as usual. With no `target:` to say its language, the language is guessed from the section: Korean if it has Hangul, Japanese if it has kana (and no Hangul), Chinese if it has Han characters only (Japanese if the rest of the lesson has kana). A section in Latin script doesn't show its language, so the app asks for it, as for [`target:`](#readings-and-character-forms). The lesson's language is the one guessed, without a region (`zh` for a Chinese lesson), so a Traditional Chinese lesson read this way is spoken by a mainland voice, and its meanings are in no language in particular. To choose the language, or to edit the words as YAML, move them into a frontmatter (below) and set `target:`.

The section is not shown in the reader. Its text that is not about one word is kept in the lesson under `## Vocabulary notes`, as when the words are moved. Writing the app's words back to the files skips a lesson without frontmatter.

### Markdown with no words yet

Markdown typed or pasted into **Add Lessons** with no `## Vocabulary` section and no `vocabulary:` in YAML frontmatter, such as an article copied from a web page, has no words for the app to study. Instead of an error, the preview says so and offers:

- **Generate vocabulary list with AI** (with a DeepSeek key in settings): the AI lists the words the text teaches, with their meanings, parts of speech and readings (and in a Japanese lesson, the kanji of a word usually written in kana), and takes their examples from the lesson's own sentences. They are written into a new frontmatter, each with a note saying it was suggested by AI. Check them in the preview, and edit or remove them before importing. If the AI can't be reached or its answer can't be read, the lesson gets an empty `vocabulary:` instead, as below, and a message says why.
- **Continue without words**: adds a frontmatter with a `target:` guessed from the text (as for [lessons without frontmatter](#lessons-without-frontmatter)) and an empty `vocabulary:`, so the lesson imports with its text and no words. Add words later in **View Vocabulary**.

A frontmatter the text already has (for example with only `title:`) is kept as written; only `vocabulary:`, and `target:` when it has none, are added to it.

### Moving a Vocabulary section into the frontmatter

When Markdown typed or pasted into **Add Lessons** has a `## Vocabulary` section, the preview shows a banner. With frontmatter, it warns that the section will be removed; without, it says the words are read from it and which language was guessed. It says how many of its words and example sentences are not in the frontmatter yet.

- **Move words to frontmatter** adds those words to `vocabulary:`, skipping words the frontmatter already has. A file without frontmatter gets one, with `target:` set to the guessed language. The words are written with `target` and `meaning`, or with the keys the frontmatter's words already use (`ko:` and `en:`, say). The section is removed and the rest of the file stays as it is. Section text that is not about one word is kept under a new `## Vocabulary notes` heading in place of the section, with the `###` headings it was under, so nothing is lost.
- With a DeepSeek key in settings, **Move with AI** reads the section instead, for prose or other layouts. Check the words it gives in the preview before importing.

A file or folder being imported is listed with a note when it has the section. To move its words, paste the file into **Add Lessons**.

### Words without a meaning

A lesson can list words alone, and leave the rest to a dictionary the app can download:

```markdown
# 食事

## Vocabulary

- 食べる
- すし
- 水 - water
```

In frontmatter, the same words are entries with no `meaning:`, or the words themselves:

```yaml
target: ja
vocabulary:
  words:
    - 食べる
    - target: すし
```

| Lesson's language | Dictionary |
| --- | --- |
| Japanese | JMdict |
| Korean | Korean Basic Dictionary |
| Mandarin, Cantonese, Spanish, French, German, Italian, Portuguese, Russian, Vietnamese | Wiktionary, a download for each |
| any other | none |

- **What is filled in.** The meaning, the reading, the other written forms, the part of speech (for a word under no heading, or under `words:`), a note naming the dictionary, and its example sentences. What the lesson says about the word stays: its own reading and forms are kept, and its notes and examples come before the dictionary's.
- **When.** While the lesson is previewed in **Add Lessons**, typed or from files. If the dictionary isn't on the device yet, the preview offers to download it.
- **Words with several meanings** get the likeliest. **Change meaning** under the word in the preview lists the others. A reading or form in brackets narrows them down: `行 (háng)`, `배 (倍)`, `はし (箸)`. Picked files list no words, so the preview names those with other meanings; paste the file into the editor to choose.
- **する verbs.** A Japanese verb such as `勉強する` that JMdict has no entry for gets the meaning of its noun, when JMdict marks that meaning as taking する, and the example sentences that use it as a verb.
- **Skipped words.** A word the dictionary doesn't have is not imported, nor is any word without a meaning when there is no dictionary for the lesson's language, when its `meaning:` is a language other than English, or when the dictionary isn't downloaded. The preview names each one. Those of a lesson without frontmatter stay in its text, under `## Vocabulary notes`. To import such a word, write its meaning.
- **Importing the file again** keeps the meaning the word has in the saved lesson. A file imported before its dictionary was downloaded is offered again. A meaning written in the file later replaces the dictionary's.
- **Writing the app's words back to the files** leaves these entries as short as they are.

An entry with an `id:` is imported as it is, even with no meaning.

[Kanji](#kanji) listed alone in a `kanji` section are skipped and named: these dictionaries have words, and 食 the character is not 食 the word. A kanji with `onyomi:` or `kunyomi:` is imported without a meaning.

### Reading a Vocabulary section

- **Parts of speech.** A `###` heading names the frontmatter section of the words under it, in lowercase: `### Nouns` gives `nouns:`, `### 名词` gives `名词:`. Words above any heading go in `words:`.
- **Words.** A top-level list item (`-`, `*`, `+` or `1.`) is a word: `WORD — MEANING`. The separator can be `—` or `–` (with or without spaces), ` - ` or ` = ` (with spaces), `: `, a full-width `：` (with or without spaces) or a tab; separators inside brackets don't count. `**` and backticks around the word are dropped. A word alone (`- 食べる`, `- 行 (háng)`), with no meaning, is [filled in from a dictionary](#words-without-a-meaning). Other list items with no separator, such as a sentence, are not words: they are kept under `## Vocabulary notes`, and the warning counts them.
- **Readings and forms.** Bracketed groups right after the word, `(…)`, `（…）`, `[…]` or `【…】`, say more about it:
  - In a Mandarin lesson, Latin text with tone marks or tone numbers (`xuésheng`, `xue2sheng`) is the `pinyin`; in a Cantonese one, Latin text with Jyutping's tone numbers (`hok6 saang1`) is the `jyutping`. In a Markdown section these name the reading alone: a reading in the other system needs the frontmatter's `pinyin:` or `jyutping:`. Han characters are the other script: `traditional` in a Simplified lesson, `simplified` when `target:` is `zh-TW`, `zh-HK`, `zh-MO` or `zh-Hant`.
  - In a Korean lesson, Han characters are the `hanja` (`선생님 (先生님)`).
  - In a Japanese lesson, kana is the `reading` of a word written in kanji, and Han characters are the `kanji` of a word written in kana (`すし (寿司)`).
  - Under a `### Kanji` (or `### 漢字`) heading in a Japanese lesson, kana is the kanji's [readings](#kanji), told apart by their script as dictionaries write them: katakana is `onyomi`, hiragana is `kunyomi`. They go in one group or several, separated by `,`, `、`, `/` or `;`: `食 (ショク, た.べる, く.う) - eat, food`.
  - A label picks the field in any lesson: `pinyin:`/`拼音:`/`jyutping:`/`粵拼:`/`reading:` for the reading, `trad:`/`繁:`, `simp:`/`简:`, `hanja:`/`한자:`, `kanji:` (and `漢字:` in a Japanese lesson; in any other it is `hanja`), and `also:`/`variant:` for `variants`, which needs its colon: `(also used in …)` stays a note.
  - Any other group, such as `(formal)`, becomes a note of the word.
- **Notes and examples.** List items or lines indented under a word belong to it:
  - `Note:`, `Usage:`, `注:`, `注意:`, `备注:` or `참고:` starts a note.
  - `Example:`, `e.g.`, `例:`, `例句:` or `예문:` starts an example sentence. So does a line with `**`, or a line with a separator that has the word in it (`我是学生。 — I am a student.`).
  - An example's translation follows a separator (` — `, ` – `, ` - `, ` = ` or a tab; not `:`, which sentences have), or is Latin text in brackets at the end of a sentence that is not Latin (`我是学生。(I am a student.)`). The first list item indented under an example is its translation when it has none yet. A `Note:` item indented under an example is a sentence note, shown on the card back and editable from the Sentence Pool; a `Note:` item at the word's level is a note of the word.
  - The word is marked in `**` in an example that has no `**`: its first place in the sentence, or of its other form (`學生` for `学生`), or for a Korean `-다` word its stem (`먹다` in `먹어요`, `공부하다` in `공부해요`), or a Japanese verb or い-adjective conjugated, marked whole (`食べる` in `**食べました**`, `飲む` in `**飲んだ**`, `高い` in `**高かった**`; its kana reading too, `たべる` in `**たべた**`). A form the rules miss is left for you to mark. A labelled example in which the word can't be found becomes a note starting `Example:`.
  - Any other indented line is a note. Each note is a paragraph of the word's `notes`.
- **Tables.** A table with a header row (a `|---|` line under it) is read by its column names. Matching ignores case and looks for the name anywhere in the header:
  - word: `word`, `term`, `vocab`, `Korean`, `Chinese`, `hanzi`, `汉字`, `词`, `단어` or the language code
  - `pinyin`/`拼音`/`jyutping`/`粵拼`/`reading`/`kana`
  - a kanji's readings: `on`/`on'yomi`/`音読み` and `kun`/`kun'yomi`/`訓読み`. When no column is named for the word and the first is `kanji`, that is the word
  - `traditional`/`繁`, `simplified`/`简`, `hanja`/`한자`, `kanji` (`漢字` in a Japanese lesson), `variants`/`also written`
  - meaning: `meaning`, `translation`, `English`, `definition`, `意思`, `뜻`
  - an example: `example`, `sentence`, `例句`, `예문`
  - the example's translation: `example translation`, `sentence meaning`, `例句翻译`
  - notes: `notes`, `usage`, `备注`
  - the part of speech: `part of speech`, `POS`, `词性`, `품사`

  Without a word or meaning column, the first unnamed columns are taken as those. Other columns become notes headed by their name. A table without a header row is read as word and meaning. `<br>` in a cell is a line break.

For example, this section in a lesson with `target: zh-CN` has a word with its pinyin, Traditional form and a note, and an example sentence with a translation and a note of its own:

```markdown
## Vocabulary

Words for the classroom.

### Nouns
- 学生 (xuésheng) [學生] — student
  - 注：Also used for pupils.
  - 我是学生。 — I am a student.
    - Note: 是 links two nouns.
```

Its words move into the frontmatter as

```yaml
vocabulary:
  nouns:
    - target: 学生
      pinyin: xuésheng
      traditional: 學生
      meaning: student
      notes: Also used for pupils.
      examples:
        - target: 我是**学生**。
          meaning: I am a student.
          notes: 是 links two nouns.
```

and the section becomes `## Vocabulary notes` holding *Words for the classroom.* The note on the sentence is a sentence note: it is shown on the card back and can be edited from the Sentence Pool. The same sentence and note can be written on one line, `例句：我是学生。 — I am a student.`, with the note as an item under it; or with the translation as an item under it too:

```markdown
- 学生 — student
  - 例句：我是学生。
    - I am a student.
    - Note: 是 links two nouns.
```

## Editing lessons outside the app

Lessons are plain Markdown files, so a folder of them can be written in any editor and then imported. [VitePress](https://vitepress.dev) is used here as an editing tool: its dev server shows each lesson as a page while you write it, and updates the page when the file is saved. The app does not need it, and nothing has to be published; the app reads the same `.md` files, not the pages VitePress builds.

```bash
npx vitepress dev lessons   # preview the folder `lessons` in a browser
```

- **Write** in the folder VitePress serves, then bring the lessons into the app with **Pick Folder**, or a ZIP of the folder on Android (see [Importing](#importing)). Importing again after more edits updates the lessons in place and skips unchanged files.
- **The file is the source for the lesson text; words are edited in the app.** Importing a file again replaces the lesson's text with the file's, and leaves alone the words, translations and examples you edited in the app. The app can write those edits into the file's frontmatter, so the folder stays a full copy; see [Importing a file again](#importing-a-file-again).
- **Links** written as [links to `.md` files](#links-to-md-files) open the same lesson and heading in the preview and in the app. A link starting with `/` does too when the folder you import is the one VitePress serves.
- **Headings** take `{#id}` in both (see [Heading ids and repeated headings](#heading-ids-and-repeated-headings)).
- **Frontmatter** (`vocabulary:` and the rest) is read by the app only; VitePress does not show it.
- **A `## Vocabulary` section** is shown by VitePress and left out by the app (see [Markdown frontmatter](#markdown-frontmatter)), so it can hold a word list for the preview alone.
- **App-only syntax:** `[[...]]` links and the `<!-- chunk -->` comments (no longer needed) mean nothing to VitePress. `<AudioButton>`, `<TTS>` and `<YouTube>` are rendered by the app's reader; VitePress shows them once its theme has components with those names. [vitepress.md](vitepress.md) has a theme that adds them.
- **Edits made to the lesson text in the app** (**Edit Markdown**) stay in the app until you export, and are replaced the next time the file is imported with changes. Export writes each lesson back to its virtual path, so an exported ZIP unpacks over the original folder.

Obsidian, VS Code's Markdown preview and GitHub work for the same files, without VitePress's `{#id}` headings.

## Importing

The import button stays disabled until the input can be previewed. Fix any displayed parse errors, review the preview, then import.

- **Pick File** loads a YAML/YML/TXT/Markdown file, a ZIP archive (the way to batch-import on Android, where directory import is restricted), or a [Pleco flashcard export](#importing-pleco-flashcards). Dragging files onto the import screen is no longer supported; pick them instead.
- **Pick Folder** (desktop only, for VitePress-compatible folders; not shown on mobile) scans Markdown files recursively. Multiple folders can be selected together on macOS; other platforms select one at a time. Nested folder and archive paths preserve lesson hierarchy.
- **Order.** Folder and ZIP lessons are listed, and added to the lesson list, in natural order of their paths: folder by folder, ignoring case, with numbers compared as numbers (`lesson-2`, `lesson-9`, `lesson-10`; `lesson-02` sorts with `lesson-2`). Folders and files are not separated. VitePress has no sort of its own (its sidebar is whatever the folder's config lists), so this is the usual natural file-name order rather than a VitePress rule; list the lessons in the sidebar in the same order to keep the preview and the app alike.
- Lessons of picked files, folders and ZIPs start unchecked, and those of **Import from** start checked; select lessons individually or use **Check all** / **Uncheck all**.
- Only lesson files are imported: Markdown with a `vocabulary:` key in its frontmatter, or with no frontmatter and a `## Vocabulary` section (see [Vocabulary sections](#vocabulary-sections)). Other Markdown, such as a `README.md` or a page whose frontmatter has no `vocabulary:`, is skipped, and the import screen lists the files it skipped by name.
- A folder or ZIP is not looked into under `node_modules`, `__MACOSX`, or any folder whose name starts with a dot (`.vitepress`, `.git`); files whose names start with a dot are left out too. So the folder a VitePress or Git project lives in can be picked as it is. The folder you pick is always looked into, whatever its name.
- A file in a ZIP that is not UTF-8 text is listed as an error, and the rest of the ZIP is still read.
- **Duplicate words** (#501). Before anything is saved, pressing Import looks for words to import that are words you have in that language, or each other, in three ways: the same **word** (written the same, or as one of its other forms: simplified or traditional, kanji, Hanja), the same **reading** (pinyin with tone numbers or tone marks alike; a word with no reading doesn't tell them apart), and a **meaning** in common. So 行 *xíng* and 行 *háng* are two words, and so are two words that only share a meaning. If it finds any, it lists them, each pair ticked: **Import and merge** imports the lessons and makes each ticked pair one word, with one card. Untick a pair to keep both words, or press **Back** to return to the preview with nothing imported. A merge keeps the progress of the word with reviews, or of the word you had when neither has any, and asks only when both have reviews; *Undo last merge* in *Find duplicates* takes one back. Words the import links to a saved word anyway (the same word and meaning, or the same `id`), words split apart, and the words of a lesson the same file updates (whose changes are edits) are not listed. For a [Pleco export](#importing-pleco-flashcards), a card's Pleco reviews count as its word's reviews. A merged word stays merged when its file is imported again: the word it was merged into remembers its `id` (a Pleco card's too), so a later export neither lists it nor brings it back, and the card's Pleco reviews go to the word it was merged into, where the newer progress wins. This holds for merges made in *Find duplicates* too.
- Re-importing updates matching lessons and vocabulary in place, keeping SRS progress and any entries not present in the import. A lesson matches when it is at the same virtual path (see [Links to `.md` files](#links-to-md-files)): the same file in the same folder, or, for a lesson with no file, the same title. [Importing a file again](#importing-a-file-again) says what is taken from the file.
- **One name per folder.** No two lessons in a folder share a name (ignoring case). When an import brings a lesson whose name is taken in its folder by a lesson at another path, you are asked which one is primary; the other is overwritten by it:
  - **Saved lesson**: the imported file is skipped.
  - **Imported file**: the saved lesson takes the file's name, text and words; its words keep their study progress, and words not in the file stay.
  - **Keep both**: the imported lesson is named with a suffix, `Lesson 1 (2)`, and keeps that name when its file is imported again.

  Overwriting never deletes words: the dialog warns how many words of the saved lesson are not in the file, and they stay in the lesson with their study progress. Delete them from the lesson's vocabulary if you no longer want them. *Do the same for any other clash in this import* answers the rest at once. A lesson saved before file names were kept takes the file's name whichever lesson is primary, so the next import of that file updates it without asking; one whose title starts with the same `Lesson <number>` as the file's is asked about too, as such lessons used to be merged.
- Lessons that share a name or a file in a folder can still arrive by sync or from a backup, such as one file imported on two devices before they synced.
  - **Same file, nothing lost by merging:** lessons in the same folder from the same file are merged into one when the app starts or syncs, if their text is the same or one of them has none. Words only one has are kept, with their study progress, and AI chats are joined, oldest message first.
  - **Anything else:** the lesson list shows a banner: same file with different text, or the same name. **Sort out** asks which lesson of each pair is primary, and says what would be lost. Overwriting removes the other lesson, after moving any words only it has to the primary one (with their study progress) and joining its AI chat into the primary one's. **Keep both** renames the second lesson if the names match; if the two share a file, the second one lets go of it, so the next import of the file updates the first.
- Folder and ZIP import skip Markdown files that have not changed since you last imported them, and report how many they skipped. A file whose lesson is no longer saved (it was deleted, here or on another device, or moved to another folder in the app) is offered again even when it has not changed. A ZIP's files are recognised by their path inside the ZIP, so this works however the ZIP is named or wherever it is picked from (Android copies a picked file somewhere new every time).

### Importing a file again

A lesson file is where the lesson's text is written; its words are expected to be edited in the app. So importing a file again takes the text from the file, and for each word only what was changed in the file since the last import. The app remembers what the file said about each word, and compares.

- **Text:** the file's text replaces the lesson's.
- **A word edited in the app** (its word, translation, part of speech, or which examples it has) stays as edited, when its entry in the file is as it was.
- **An entry edited in the file** updates its word, when the word was not edited in the app. If both were edited, the app's edit stays.
- **Examples** are compared one by one: an example added to the entry is added to the word, one removed from the entry is removed from the word, and one marked another way (`**...**`) is marked that way. Examples you added or edited in the app stay.
- **`audio`, `notes`, `disambiguation` and `tts`** typed in the app stay; the file's value is kept as an alternate.
- **An entry removed from the file** leaves its word in the lesson, with its progress. Delete the word in the app if you no longer want it.
- **Which word an entry is:** the one with its `id`; without an `id`, the one with the same word and translation, now or when the file was last imported. So an entry still finds a word you renamed in the app.
- **Correcting an entry in the file** keeps it the same word, with its progress, when the app can tell what it used to be: the same word with a new translation, or the same translation with a typo fixed in the word (one character in three at most), and no other entry or word that could be meant. Anything else is a new word, and the old one stays: change the word and the translation at once, or replace a word with a synonym, and you get a second word. An entry with an `id` can be changed freely.
- **A lesson imported before the app kept what its file said** has nothing to compare with the first time. A word still stays as edited when its entry reads as it did, which the app can tell for entries without an `id`, also when the word shares its progress with the same word in another lesson. An entry with an `id` follows the file once more. Examples are not removed that time: the file's are added to the word's.

### Writing the app's words back to the files

After **Pick Folder**, tick **Write words from the app back to the files** to bring the folder up to date with the app. It says how many unchanged files no longer match. The files you import are written too, after they are merged, and with nothing to import the button reads **Update N Files**.

- **What is written:** words and translations edited in the app; `audio`, `notes`, `disambiguation` and `tts` typed in the app; examples added, removed or marked another way; and words added in the app, at the end of their section (a new section is made if there is none), with the keys the file's other words use most, or `target` and `meaning` in a file with none. A word the file already has an entry for, with its `id` or with its word and translation, is not added again, even when the lesson in the app holds it twice.
- **What is not touched:** the lesson text, other frontmatter keys (`title`, `outline`, …), comments, and entries that did not change.
- **Small diffs, for a folder kept in Git.** Nothing is written unless the box is ticked, and then only to files whose words differ from the app's. A changed value changes its line, in the quotes the old value had; a key added to an entry (a `pinyin` the entry had none of) takes the quotes of the entry's word. An example added or removed adds or removes its own lines; a new word is added after the last entry of its section. Quotes, comments, key order and line endings elsewhere stay as they are. New entries and examples are written with their values in double quotes. Writing twice changes nothing the second time, and importing a file the app wrote changes nothing in the app.
- **What is not written, so that files do not change back and forth:** a difference in letter case or spacing only in an example sentence (sentences are shared between lessons, and two files may write one differently); `audio`, `notes`, `disambiguation` and `tts` that came from another lesson's file; and a marking removed from an example in the app.
- **Nothing is removed from a file except examples you removed from a word.** A word deleted in the app stays in the file, and is added again if that file is imported after a change. A word that came from a file and is no longer in it is not put back.
- **A file edited after the folder was scanned** is skipped. A file that cannot be updated safely is left as it is and listed: the app reads its own result back before it writes.
- **Only folders, so only on a computer.** A ZIP, and a file picked or dropped by itself, cannot be written to, and Android cannot pick a folder. Words edited on a phone reach the folder through sync: once the computer has synced, import the folder there with the box ticked. An exported ZIP is not a substitute for a folder kept in Git: export writes every file again in its own layout.

### Importing Pleco flashcards

Pleco's flashcards come in as Mandarin or Cantonese lessons, from either of its export formats:

| | Text (`.txt`) | XML (`.xml`) |
| --- | --- | --- |
| Words, pinyin, definitions with their examples, categories | yes | yes |
| Review progress | no | yes, with **Statistics** on |
| Which dictionary entry a card is from | no | yes |
| Documented by Pleco | [yes](https://android.pleco.com/manual/310/flash.html) | no: its manual says the format will probably change |

Both make the same lessons, in either order, and are the same words: importing one after the other updates them and keeps their progress. So import the XML when you want your progress from Pleco, and the text otherwise.

A card's reading is read as pinyin, and the lessons are Simplified Chinese (`target: zh-CN`), or Traditional (`target: zh-TW`) when **Language** in Add Lessons is Mandarin Chinese (Taiwan). When it is Cantonese, the lessons are [Cantonese](#pleco-cantonese) (`target: yue`). The file button's tooltip names Pleco whatever language you study, and while **Language** is Mandarin or Cantonese, **Import from** beside it lists Pleco. In Pleco, export the cards as an XML file (*Export Cards*), then pick the `.xml` file with **Pick File**. For the text, set **File format** to *Text File*, **Text encoding** to *UTF-8* and **Character set** to *Both*, which writes the simplified and the traditional form, and pick the `.txt` file. Under *Include Data*, turn on **Card definitions** (your own cards' definitions, such as those from a user dictionary), **Dictionary definitions** with **(remap if unexportable)**, **Categories** and **Statistics** (the cards' scores, which bring their progress). Each card exports the definition of the one dictionary entry it is linked to, and its examples are those in that definition: the other dictionaries Pleco shows for the word are not exported. Pleco's backup file (`.pqb`) cannot be read: most of its cards have no definition of their own.

- **Lessons.** Each Pleco category is a lesson in the folder *Pleco*, under the category's own folders: *HSK 3.0 (2026)/Level 1* is the lesson *Level 1* in *Pleco › HSK 3.0 (2026)*. Cards in no category are the lesson *Uncategorized*. A category of more than 100 cards is split into lessons of 100 in a folder of its own (*Level 7-9 (1–100)*, *Level 7-9 (101–200)*, …), in the order of the export. That is the order Pleco lists the category in, often by pinyin, so a part is a run of words that only share their first letters, and a card added to the category later can move the cards of every part after it. Within a part, new words whose characters you already know come first (see [New and due cards](features/review.md#new-and-due-cards)). A Pleco lesson has a title and words, and no text of its own, like a lesson *Regroup words* makes: *View Vocabulary* lists its words. A card in two categories is in both lessons, and shares its progress.
- **The text format.** A card a line: the word with its traditional form in brackets, a tab, its pinyin with tone numbers, a tab, and its definition. A line starting with `//` is the category of the cards under it, with `/` between levels. The traditional form, the pinyin and the definition can be left out, and the pinyin can have tone marks. A Cantonese reading, which Pleco writes in braces after the pinyin (`xue2sheng5{hok6 saang1}`), is the word's Jyutping. English to Chinese cards (a word, a tab and a definition) are skipped. Pleco writes the lines of a definition as one, and the import splits it again where a part of speech starts.

  ```text
  // HSK 3.0 (2026)/Level 1
  学生[學生]	xue2sheng5	noun student
  看见[看見]	kan4//jian5	verb see
  ```
- **The same word from both formats.** A word is the one saved from the other format when it is written the same, simplified and traditional, and read the same. Its meaning can differ, as when Pleco's dictionary has changed since.
- **Taiwan.** Imported for Taiwan, the lessons go in the folder *Pleco (Taiwan)* and their words are apart from those of the Mainland lessons, progress included: importing for one never changes the other.
- <a id="pleco-cantonese"></a>**Cantonese** (#12). A card can have a Cantonese reading beside its pinyin. Pleco exports it in Jyutping, even when it is set to show Yale: in the text when **Cantonese** is on under *Include Data*, and in the XML always. What it becomes depends on **Language**:
  - **Mandarin:** the word is the same as without it, with the reading in its `jyutping` field. No card asks for it unless you turn one on.
  - **Cantonese:** the word is the traditional headword, with the Jyutping as its reading and the pinyin beside it, in the folder *Pleco (Cantonese)*. It is apart from the Mandarin word, progress included. Cards without a Cantonese reading are left out, and the import screen says how many. Pleco's progress comes in too, but it doesn't say which language a card was reviewed in, so reviews made in Mandarin count. Examples are as Pleco has them, often standard Chinese.
  - **Getting the readings.** Turning on **Enable Cantonese** in Pleco's *Language* settings adds no reading to the cards you already have, only to those added afterwards.
  - **If Pleco's XML changes.** It is undocumented, and Pleco says it will probably change. A Cantonese reading the app doesn't recognize counts as none: Mandarin imports go on as before, and a Cantonese one leaves the card out.
- **Words.** The word is the simplified headword, with its pinyin in tone marks and its traditional form when that differs; for Taiwan it is the traditional headword, with its simplified form. Example sentences stay in the characters the export has them in. Its meaning is the senses of the first part of speech of Pleco's definition, as many as fit in about 80 characters, and the word goes in that part of speech's section (`nouns`, `verbs`, `idioms`, …; `words` for a dictionary without parts of speech). The whole definition is in its notes, kept as text in a block that starts ` ```pleco ` and the word, laid out to read in the editor (each part of speech, sense and example on its own line, with empty lines between them), and shown formatted: each part of speech in bold with its labels in italics, its senses numbered, and each example under its sense, the word in bold and the pinyin in italics before the English. Since the notes are formatted when they are shown, a later version of the app that shows them better changes them without importing the words again. Editing the notes shows the block as it is stored; text outside it is shown as usual. The example sentences in the definition become its examples, with the word in `**` and their English; an example without the word in it stays in the notes only. Each entry has an `id` made from the Pleco dictionary entry, so it stays the same word when imported again.
- **Progress** (XML only). A card Pleco has reviewed brings its progress to the word's Chinese → English card: when it was last reviewed and when it is due (Pleco's score is the interval, in hundredths of a day), its ease (Pleco's difficulty), the right answers in a row since the last mistake, and how many times it was answered wrong. The last grade decides whether the card was last answered right; Pleco writes the grades newest first. Importing a later export takes reviews made in Pleco since, for cards not reviewed in the app since; a card reviewed in the app keeps its progress. A card not reviewed in the app since the last import is set up again from the same export when it is picked again, so a version that reads the export better corrects it: versions before #426 read the grades oldest first, took a right last answer for a wrong one when the first grade was wrong, and put the card back to learning with no right answers in a row and in Recent Mistakes.
- **Cards.** (The rule for a word with no meaning or no sentence is [every import's](features/cards.md#directions), for new words.) A new word comes in studied in exactly one direction. It has the card its part of speech gives it (Chinese → English, or the English → Chinese cloze card for verbs and adjectives), with two changes for what the export has:
  - A word Pleco has reviewed has its Chinese → English card on, where its progress is, whatever its part of speech, and its English → Chinese card off.
  - A word with no meaning or no sentence to show (no example, and no sentence in the Sentence Pool with the word in it) has its English → Chinese card off, since its front would be Pleco's definition alone, and its Chinese → English card on. Once it has one, turn the cloze card on in the word's editor.

  Importing an export again keeps the cards you turned on and off: it turns no card on, and turns an English → Chinese card off only while it is new and the word keeps another card on. A word without any card on stays in its lesson, to read.
- **Missing meanings.** A card the export has no definition for (a user dictionary's card when *Card definitions* was off, say) is imported with its pinyin and an empty meaning, to fill in later. The import screen counts these words and names them, and each lesson's line says how many it has.
- **Regrouping.** A category's parts can be replaced by lessons sorted by the sentences you have seen on review cards and the characters you know, with *Regroup words…* in the folder's menu (see [Regroup words](features/adding-lessons.md#units-and-folders)). A later export then updates each word where it is, and its new cards go into the folder's lesson *Added*, whatever the parts' boundaries have become.
- **Importing again.** The lessons are matched by their path, as for a ZIP. A lesson whose words and progress have not changed since the last import is skipped, unless a newer version of the app imports it differently: the lessons of an export imported before the cards were set up as above are offered once again. So are lessons imported while Pleco lessons had text (a note and, for a part, a table of its words): importing them keeps that text.

### Adding vocabulary to an existing lesson

Open the lesson and choose **Add → Add from YAML**. The **Add Vocabulary** screen opens for that lesson. Write only the new entries, as plain YAML starting with `vocabulary:`; they are added to the lesson, and its other vocabulary, its text and SRS progress are left untouched. Markdown (a `---` frontmatter block and lesson text) is refused there, since importing it would replace the lesson's text; to change the text, edit the lesson. The lesson name cannot be changed, and files and folders cannot be picked or dropped there: use **Add Lessons** for whole lessons. The same screen opens from *Edit and add to lesson* in a lesson's AI chat.

```yaml
vocabulary:
  nouns:
    - target: "새 단어"
      meaning: "new word"
```

For a single word, choose **Add → Add manually** instead; it asks for the word, its meaning and part of speech, and offers its reading (*Reading*, or *Pinyin* for Mandarin and *Jyutping* for Cantonese) and, folded under *Other forms*, the language's other forms (kanji, Hanja, simplified and traditional) (#514). Everything else can be filled in later by editing the word. Its *TTS text* field gives an example in the lesson's language: `みっつ` for `3つ`, `세 개` for `3개`, `三个` for `3个`.
