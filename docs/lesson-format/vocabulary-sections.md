# Vocabulary sections

A `## Vocabulary` section lists a lesson's words in its Markdown, as a list or a table, the way you
might write them in any notes. It needs no YAML. [Vocabulary section
examples](vocabulary-section-examples.md) shows an example of every rule on this page.

In **Add Lessons**, type or paste a title and a `## Vocabulary` section. The app shows the words it
reads before you import.

- **The heading** must be `## Vocabulary`, spelled that way. For `## Vocabularies` or
  `## vocabulary`, the app warns you, and reads no words.
- **Edit Markdown**, for a lesson you already have, changes only its text. Words in a section there
  are not added, and the app says so. Add words in **View Vocabulary**, with **Add vocabulary** (+).

## Where a file's words come from

| The file has | It is | Its words come from |
| --- | --- | --- |
| frontmatter with `vocabulary:` | a lesson | the frontmatter; the section is left out of the text |
| frontmatter without `vocabulary:` | not a lesson | — |
| no frontmatter, and a `## Vocabulary` section | a lesson | the section |
| no frontmatter, and no section | not a lesson | — |

Files that are not lessons, such as a `README.md`, are skipped in folders and ZIPs, and the app
lists them. To keep a page with a section from being imported, give it frontmatter without
`vocabulary:`, such as `title:`.

A file with `vocabulary:` can have the section too, for example to show the words in a preview such
as [VitePress](../vitepress.md).

## Lessons without frontmatter

The lesson's title is its first `#` heading. The section isn't shown in the reader. Text in it that
isn't about one word is kept in the lesson, under `## Vocabulary notes`.

The app guesses the language from the writing, and asks if it can't tell (see
[The lesson's language](readings.md#the-lessons-language)). The guess has no region, so a lesson in
Traditional Chinese is spoken by a Mainland voice. To set the language yourself, move the words into
a frontmatter, as below, and write `target:`.

The app can't write its words back to a file without frontmatter.

## Markdown with no words yet

Text without words, such as an article copied from a web page, can become a lesson too. Paste it
into **Add Lessons**, and choose one of these:

- **Generate vocabulary list with AI** lists the words the text teaches, with examples from the
  text. Each gets a note that it was suggested by AI. Check them before you import. This needs a
  DeepSeek API key.
- **Continue without words** imports the text alone. You can add words later in **View Vocabulary**.

Both add `vocabulary:`, and `target:` if it is missing, to the frontmatter. The rest of the
frontmatter stays as it is. If the AI fails, the list is left empty, and a message says why.

## Moving a Vocabulary section into the frontmatter

When the text in **Add Lessons** has a section, the app says how many of its words and examples are
not in the frontmatter yet, and offers to move them:

- **Move words to frontmatter** adds those words to `vocabulary:`, and removes the section. If there
  is no frontmatter, one is made, with the language that was guessed.
- **Move with AI** does the same for prose and other layouts the app can't read. It needs a DeepSeek
  API key. Check the words before you import.

Text that isn't about one word is kept, under `## Vocabulary notes`. To move the words of a file,
paste it into **Add Lessons**.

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

The dictionary fills in the meaning, reading, other forms, part of speech and example sentences, and
adds a note with its name. What you wrote about the word is kept. If the dictionary isn't on the
device yet, the app offers to download it before you import.

### Words with several meanings

The app takes the most likely one. **Change meaning**, under the word, lists the others. A reading
or form in brackets also narrows it down: `行 (háng)`, `배 (倍)` or `はし (箸)`.

**Change meaning** isn't there for files you pick. The app names their words with other meanings;
paste the file into the editor to choose.

### Words that are skipped

The app names these before you import, and doesn't import them. To import one, write its meaning.

- Words the dictionary doesn't have. A Japanese verb such as `勉強する` can still be filled in from its
  noun.
- All words without a meaning, if the language has no dictionary, the dictionary isn't downloaded,
  or `meaning:` is a language other than English.
- [Kanji](readings.md#kanji) in the `character` section, since these are dictionaries of words. With
  `onyomi:` or `kunyomi:`, a kanji is imported without a meaning.

In a lesson without frontmatter, skipped words stay in the text, under `## Vocabulary notes`. An
entry with an `id:` is always imported, even without a meaning.

### When you import the file again

- **The word keeps** the meaning it has in the app, unless you write one in the file.
- **If the dictionary was missing** the first time, the file is offered again.
- **Writing words back to the file** leaves these entries as short as they are.

## Reading a Vocabulary section

For example, this section in a lesson with `target: zh-CN` has a word with its pinyin, its
Traditional form and a note, and an example sentence with a translation and a note:

```markdown
## Vocabulary

Words for the classroom.

### Nouns
- 学生 (xuésheng) [學生] — student
  - 注：Also used for pupils.
  - 我是学生。 — I am a student.
    - Note: 是 links two nouns.
```

It is read as this frontmatter, and *Words for the classroom.* is kept under `## Vocabulary notes`:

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

### Words

Each list item is a word and its meaning: `WORD — MEANING`.

- **Between them** goes `—`, `–`, `：`, a tab, `:` with a space after it, or `-` or `=` with a space on
  each side.
- **A word alone**, as in `- 食べる`, is [filled in from a dictionary](#words-without-a-meaning).
- **Other items**, such as a sentence, are not words. They are kept under `## Vocabulary notes`.
- **`###` headings** are the parts of speech: `### Nouns` gives `nouns:`. Words above any heading go
  in `words:`.

### Readings and forms

Brackets right after the word give its reading or another form. The app tells which by the writing:

| Lesson | In brackets | Read as |
| --- | --- | --- |
| Mandarin | `xuésheng`, `xue2sheng` | `pinyin` |
| Cantonese | `hok6 saang1` | `jyutping` |
| Mandarin and Cantonese | Chinese characters | `traditional`, or `simplified` in a Traditional lesson |
| Korean | Chinese characters | `hanja` |
| Japanese | kana, after a word in kanji | `reading` |
| Japanese | kanji, after a word in kana | `kanji` |
| Japanese, under `### Kanji` or `### 漢字` | katakana, hiragana | `onyomi`, `kunyomi` |

- **Several** can go in one pair of brackets or more: `食 (ショク, た.べる, く.う) - eat, food`. Round and
  square brackets both work, and so do `（）` and `【】`.
- **A label** says which it is, in any lesson: `pinyin:`, `jyutping:`, `reading:`, `trad:`, `simp:`,
  `hanja:`, `kanji:`, or `also:` for another spelling. Labels in Chinese and Korean, such as `拼音:`,
  `粵拼:`, `繁:`, `简:` and `한자:`, work too.
- **Anything else**, such as `(formal)`, becomes a note.

A Mandarin word's Jyutping, or a Cantonese word's pinyin, can only be written in frontmatter.

### Notes and examples

Lines indented under a word belong to it.

- **Notes** start with `Note:`, `Usage:`, `注:`, `注意:`, `备注:` or `참고:`. Any other line that isn't an
  example is a note too.
- **Examples** start with `Example:`, `e.g.`, `例:`, `例句:` or `예문:`. A line with `**`, or one that
  has the word and a translation, is also an example.
- **The translation** follows ` — `, ` – `, ` - `, ` = ` or a tab, or is in brackets at the end:
  `我是学生。(I am a student.)`. It can also be the first item indented under the example.
- **A `Note:` under an example** is a note on the sentence.

The word is marked in bold in an example that has no `**`, also in its other form or conjugated:
`먹다` in `먹어요`, or `食べる` in `食べました`. If the app misses a form, mark it yourself. An example with a
label that doesn't have the word becomes a note.

In languages such as French, English and Russian, the word is not marked inside another one: `an` is
marked in `un an`, but not in `dans`. A word of three letters or more is also marked at the start of
a longer one, such as `maison` in `maisons`.

The example above can also be written this way:

```markdown
- 学生 — student
  - 例句：我是学生。
    - I am a student.
    - Note: 是 links two nouns.
```

### Tables

A table is read by the names of its columns. Upper case doesn't matter, and the name can be part of
a longer one.

| Column | Names |
| --- | --- |
| The word | `word`, `term`, `vocab`, `Korean`, `Chinese`, `hanzi`, `汉字`, `词`, `단어`, or the language's code |
| Its reading | `pinyin`, `拼音`, `jyutping`, `粵拼`, `reading`, `kana` |
| A kanji's readings | `on`, `on'yomi`, `音読み`; `kun`, `kun'yomi`, `訓読み` |
| Other forms | `traditional`, `繁`, `simplified`, `简`, `hanja`, `한자`, `kanji`, `variants`, `also written` |
| The meaning | `meaning`, `translation`, `English`, `definition`, `意思`, `뜻` |
| An example | `example`, `sentence`, `例句`, `예문` |
| Its translation | `example translation`, `sentence meaning`, `例句翻译` |
| Notes | `notes`, `usage`, `备注` |
| Part of speech | `part of speech`, `POS`, `词性`, `품사` |

- **Without these names**, the first columns are taken as the word and its meaning. So are those of
  a table without a header.
- **Other columns** become notes, with their name.
- **`漢字`** is `kanji` in a Japanese lesson. A first column named `kanji` is the word itself, if no
  other column is.
- **`<br>`** in a cell starts a new line.
