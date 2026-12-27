# Vocabulary sections

A `## Vocabulary` section lists a lesson's words in its Markdown, as a list or a table, the way you
might write them in any notes. You don't need YAML, frontmatter or any other tool to use it:

- **In Add Lessons**, type or paste a title and a `## Vocabulary` section, and the words are read
  from it ([Lessons without frontmatter](#lessons-without-frontmatter)). The preview shows them
  before you import, and **Move words to frontmatter** turns them into YAML if you want to edit them
  that way ([below](#moving-a-vocabulary-section-into-the-frontmatter)).
- **Not in the lesson editor.** **Edit Markdown** in the reader edits the lesson's text only. A
  `## Vocabulary` section written there is saved as text and shown in the reader, but its words are
  not added to the lesson and are not studied; the editor says so while the text has one. Add words
  to an existing lesson in **View Vocabulary** with **Add vocabulary** (+): *Add manually*, or *Add
  from YAML*.

Only a `## Vocabulary` heading, spelled and capitalised that way, starts a section.
`## Vocabularies` or `## vocabulary` is read as ordinary lesson text, so Add Lessons warns about it
and suggests renaming it, and the lesson editor warns about it as about `## Vocabulary`.

[Vocabulary section examples](vocabulary-section-examples.md) has an example of every rule below,
with the frontmatter each one moves into.

A lesson file imported from a folder or ZIP is read the same way. Whether its words come from the
section depends on its frontmatter:

| The file has | It is | Its words come from |
| --- | --- | --- |
| frontmatter with `vocabulary:` | a lesson | the frontmatter; the section is left out of the lesson's text |
| frontmatter without `vocabulary:` | not a lesson (skipped in folders and ZIPs) | — |
| no frontmatter, and a `## Vocabulary` section | a lesson | the section, by the [rules below](#reading-a-vocabulary-section) |
| no frontmatter, and no `## Vocabulary` section | not a lesson (skipped in folders and ZIPs) | — |

So a folder or ZIP can hold a `README.md` or other pages that are not lessons: they have no
`## Vocabulary` section. The import screen names the files it skipped this way, so a lesson left out
by mistake is easy to spot. To keep a page that has one from being imported, give it frontmatter
without `vocabulary:`, such as `title:`. (A file with frontmatter may have the section as well, for
example to show the words in a preview such as [VitePress](../vitepress.md), which does not show
frontmatter.)

## Lessons without frontmatter

A Markdown lesson with no frontmatter, typed into **Add Lessons** or imported from a file, has its
words read from its `## Vocabulary` section. Its title is the first `#` heading, as usual. With no
`target:` to say its language, the language is guessed from the section: Korean if it has Hangul,
Japanese if it has kana (and no Hangul), Chinese if it has Han characters only (Japanese if the rest
of the lesson has kana). A section in Latin script doesn't show its language, so the app asks for
it, as for [`target:`](readings.md). The lesson's language is the one guessed, without a region
(`zh` for a Chinese lesson), so a Traditional Chinese lesson read this way is spoken by a mainland
voice, and its meanings are in no language in particular. To choose the language, or to edit the
words as YAML, move them into a frontmatter (below) and set `target:`.

The section is not shown in the reader. Its text that is not about one word is kept in the lesson
under `## Vocabulary notes`, as when the words are moved. Writing the app's words back to the files
skips a lesson without frontmatter.

## Markdown with no words yet

Markdown typed or pasted into **Add Lessons** with no `## Vocabulary` section and no `vocabulary:`
in YAML frontmatter, such as an article copied from a web page, has no words for the app to study.
Instead of an error, the preview says so and offers:

- **Generate vocabulary list with AI** (with a DeepSeek key in settings): the AI lists the words the
  text teaches, with their meanings, parts of speech and readings (and in a Japanese lesson, the
  kanji of a word usually written in kana), and takes their examples from the lesson's own
  sentences. They are written into a new frontmatter, each with a note saying it was suggested by
  AI. Check them in the preview, and edit or remove them before importing. If the AI can't be
  reached or its answer can't be read, the lesson gets an empty `vocabulary:` instead, as below, and
  a message says why.
- **Continue without words**: adds a frontmatter with a `target:` guessed from the text (as for
  [lessons without frontmatter](#lessons-without-frontmatter)) and an empty `vocabulary:`, so the
  lesson imports with its text and no words. Add words later in **View Vocabulary**.

A frontmatter the text already has (for example with only `title:`) is kept as written; only
`vocabulary:`, and `target:` when it has none, are added to it.

## Moving a Vocabulary section into the frontmatter

When Markdown typed or pasted into **Add Lessons** has a `## Vocabulary` section, the preview shows
a banner. With frontmatter, it warns that the section will be removed; without, it says the words
are read from it and which language was guessed. It says how many of its words and example sentences
are not in the frontmatter yet.

- **Move words to frontmatter** adds those words to `vocabulary:`, skipping words the frontmatter
  already has. A file without frontmatter gets one, with `target:` set to the guessed language. The
  words are written with `target` and `meaning`, or with the keys the frontmatter's words already
  use (`ko:` and `en:`, say). The section is removed and the rest of the file stays as it is.
  Section text that is not about one word is kept under a new `## Vocabulary notes` heading in place
  of the section, with the `###` headings it was under, so nothing is lost.
- With a DeepSeek key in settings, **Move with AI** reads the section instead, for prose or other
  layouts. Check the words it gives in the preview before importing.

A file or folder being imported is listed with a note when it has the section. To move its words,
paste the file into **Add Lessons**.

## Words without a meaning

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

- **What is filled in.** The meaning, the reading, the other written forms, the part of speech (for
  a word under no heading, or under `words:`), a note naming the dictionary, and its example
  sentences. What the lesson says about the word stays: its own reading and forms are kept, and its
  notes and examples come before the dictionary's.
- **When.** While the lesson is previewed in **Add Lessons**, typed or from files. If the dictionary
  isn't on the device yet, the preview offers to download it.
- **Words with several meanings** get the likeliest. **Change meaning** under the word in the
  preview lists the others. A reading or form in brackets narrows them down: `行 (háng)`, `배 (倍)`,
  `はし (箸)`. Picked files list no words, so the preview names those with other meanings; paste the
  file into the editor to choose.
- **する verbs.** A Japanese verb such as `勉強する` that JMdict has no entry for gets the meaning of its
  noun, when JMdict marks that meaning as taking する, and the example sentences that use it as a
  verb.
- **Skipped words.** A word the dictionary doesn't have is not imported, nor is any word without a
  meaning when there is no dictionary for the lesson's language, when its `meaning:` is a language
  other than English, or when the dictionary isn't downloaded. The preview names each one. Those of
  a lesson without frontmatter stay in its text, under `## Vocabulary notes`. To import such a word,
  write its meaning.
- **Importing the file again** keeps the meaning the word has in the saved lesson. A file imported
  before its dictionary was downloaded is offered again. A meaning written in the file later
  replaces the dictionary's.
- **Writing the app's words back to the files** leaves these entries as short as they are.

An entry with an `id:` is imported as it is, even with no meaning.

[Kanji](readings.md#kanji) listed alone in a `kanji` section are skipped and named: these
dictionaries have words, and 食 the character is not 食 the word. A kanji with `onyomi:` or `kunyomi:`
is imported without a meaning.

## Reading a Vocabulary section

- **Parts of speech.** A `###` heading names the frontmatter section of the words under it, in
  lowercase: `### Nouns` gives `nouns:`, `### 名词` gives `名词:`. Words above any heading go in
  `words:`.
- **Words.** A top-level list item (`-`, `*`, `+` or `1.`) is a word: `WORD — MEANING`. The
  separator can be `—` or `–` (with or without spaces), ` - ` or ` = ` (with spaces), `: `, a
  full-width `：` (with or without spaces) or a tab; separators inside brackets don't count. `**` and
  backticks around the word are dropped. A word alone (`- 食べる`, `- 行 (háng)`), with no meaning, is
  [filled in from a dictionary](#words-without-a-meaning). Other list items with no separator, such
  as a sentence, are not words: they are kept under `## Vocabulary notes`, and the warning counts
  them.
- **Readings and forms.** Bracketed groups right after the word, `(…)`, `（…）`, `[…]` or `【…】`, say
  more about it:
  - In a Mandarin lesson, Latin text with tone marks or tone numbers (`xuésheng`, `xue2sheng`) is
    the `pinyin`; in a Cantonese one, Latin text with Jyutping's tone numbers (`hok6 saang1`) is the
    `jyutping`. In a Markdown section these name the reading alone: a reading in the other system
    needs the frontmatter's `pinyin:` or `jyutping:`. Han characters are the other script:
    `traditional` in a Simplified lesson, `simplified` when `target:` is `zh-TW`, `zh-HK`, `zh-MO`
    or `zh-Hant`.
  - In a Korean lesson, Han characters are the `hanja` (`선생님 (先生님)`).
  - In a Japanese lesson, kana is the `reading` of a word written in kanji, and Han characters are
    the `kanji` of a word written in kana (`すし (寿司)`).
  - Under a `### Kanji` (or `### 漢字`) heading in a Japanese lesson, kana is the kanji's
    [readings](readings.md#kanji), told apart by their script as dictionaries write them: katakana
    is `onyomi`, hiragana is `kunyomi`. They go in one group or several, separated by `,`, `、`, `/`
    or `;`: `食 (ショク, た.べる, く.う) - eat, food`.
  - A label picks the field in any lesson: `pinyin:`/`拼音:`/`jyutping:`/`粵拼:`/`reading:` for the
    reading, `trad:`/`繁:`, `simp:`/`简:`, `hanja:`/`한자:`, `kanji:` (and `漢字:` in a Japanese lesson;
    in any other it is `hanja`), and `also:`/`variant:` for `variants`, which needs its colon:
    `(also used in …)` stays a note.
  - Any other group, such as `(formal)`, becomes a note of the word.
- **Notes and examples.** List items or lines indented under a word belong to it:
  - `Note:`, `Usage:`, `注:`, `注意:`, `备注:` or `참고:` starts a note.
  - `Example:`, `e.g.`, `例:`, `例句:` or `예문:` starts an example sentence. So does a line with `**`,
    or a line with a separator that has the word in it (`我是学生。 — I am a student.`).
  - An example's translation follows a separator (` — `, ` – `, ` - `, ` = ` or a tab; not `:`,
    which sentences have), or is Latin text in brackets at the end of a sentence that is not Latin
    (`我是学生。(I am a student.)`). The first list item indented under an example is its translation
    when it has none yet. A `Note:` item indented under an example is a sentence note, shown on the
    card back and editable from the Sentence Pool; a `Note:` item at the word's level is a note of
    the word.
  - The word is marked in `**` in an example that has no `**`: its first place in the sentence, or
    of its other form (`學生` for `学生`), or for a Korean `-다` word its stem (`먹다` in `먹어요`, `공부하다` in
    `공부해요`), or a Japanese verb or い-adjective conjugated, marked whole (`食べる` in `**食べました**`, `飲む`
    in `**飲んだ**`, `高い` in `**高かった**`; its kana reading too, `たべる` in `**たべた**`). A form the rules
    miss is left for you to mark. A labelled example in which the word can't be found becomes a note
    starting `Example:`.
  - Any other indented line is a note. Each note is a paragraph of the word's `notes`.
- **Tables.** A table with a header row (a `|---|` line under it) is read by its column names.
  Matching ignores case and looks for the name anywhere in the header:
  - word: `word`, `term`, `vocab`, `Korean`, `Chinese`, `hanzi`, `汉字`, `词`, `단어` or the language
    code
  - `pinyin`/`拼音`/`jyutping`/`粵拼`/`reading`/`kana`
  - a kanji's readings: `on`/`on'yomi`/`音読み` and `kun`/`kun'yomi`/`訓読み`. When no column is named for
    the word and the first is `kanji`, that is the word
  - `traditional`/`繁`, `simplified`/`简`, `hanja`/`한자`, `kanji` (`漢字` in a Japanese lesson),
    `variants`/`also written`
  - meaning: `meaning`, `translation`, `English`, `definition`, `意思`, `뜻`
  - an example: `example`, `sentence`, `例句`, `예문`
  - the example's translation: `example translation`, `sentence meaning`, `例句翻译`
  - notes: `notes`, `usage`, `备注`
  - the part of speech: `part of speech`, `POS`, `词性`, `품사`

  Without a word or meaning column, the first unnamed columns are taken as those. Other columns
  become notes headed by their name. A table without a header row is read as word and meaning.
  `<br>` in a cell is a line break.

For example, this section in a lesson with `target: zh-CN` has a word with its pinyin, Traditional
form and a note, and an example sentence with a translation and a note of its own:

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

and the section becomes `## Vocabulary notes` holding *Words for the classroom.* The note on the
sentence is a sentence note: it is shown on the card back and can be edited from the Sentence Pool.
The same sentence and note can be written on one line, `例句：我是学生。 — I am a student.`, with the note
as an item under it; or with the translation as an item under it too:

```markdown
- 学生 — student
  - 例句：我是学生。
    - I am a student.
    - Note: 是 links two nouns.
```
