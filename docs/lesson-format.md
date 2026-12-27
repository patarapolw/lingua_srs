# Lesson Format

Lessons are Markdown files with YAML frontmatter (or plain YAML). Write them in the app via **Add
Lessons**, or import files, folders and ZIP archives.

[Lesson examples](lesson-format/lesson-examples.md) shows whole lessons and what the app reads from
them. To write lessons on a computer with a live preview, see
[Editing lessons outside the app](lesson-format/outside-the-app.md).

## Lesson name and hierarchy

In **Add Lessons**, enter a lesson name in the single-line **Lesson name** field. Use `::` to
separate hierarchy levels:

```text
Unit 2::Lesson 1
```

The first part becomes the parent unit; remaining parts form the lesson title and any deeper
hierarchy (`Topic::Subtopic::Lesson A`). A single name such as `Greetings` creates a top-level
lesson.

## Writing words

- <a id="vocabulary-yaml"></a>[Vocabulary YAML](lesson-format/vocabulary.md): the fields of a word,
  its meaning, notes and example sentences.
- <a id="readings-and-character-forms"></a>[Readings and character forms](lesson-format/readings.md):
  pinyin, Jyutping, kana, Hanja and other ways a word is read or written, and the lesson's language.
  - <a id="kanji"></a>[Kanji](lesson-format/readings.md#kanji) studied on their own
- <a id="reading-cards"></a>[Reading cards](lesson-format/reading-cards.md): cards that ask how a
  word is read, and how a typed answer is checked.
- <a id="vocabulary-sections"></a>[Vocabulary sections](lesson-format/vocabulary-sections.md): words
  as a list or a table under `## Vocabulary`, without YAML.
  - <a id="lessons-without-frontmatter"></a>[Lessons without frontmatter](lesson-format/vocabulary-sections.md#lessons-without-frontmatter)
  - <a id="markdown-with-no-words-yet"></a>[Markdown with no words yet](lesson-format/vocabulary-sections.md#markdown-with-no-words-yet)
  - <a id="moving-a-vocabulary-section-into-the-frontmatter"></a>[Moving a Vocabulary section into the frontmatter](lesson-format/vocabulary-sections.md#moving-a-vocabulary-section-into-the-frontmatter)
  - <a id="words-without-a-meaning"></a>[Words without a meaning](lesson-format/vocabulary-sections.md#words-without-a-meaning), filled in from a dictionary
  - <a id="reading-a-vocabulary-section"></a>[Reading a Vocabulary section](lesson-format/vocabulary-sections.md#reading-a-vocabulary-section): the rules
- [Vocabulary section examples](lesson-format/vocabulary-section-examples.md): an example of each of
  those rules.

## Writing the lesson's text

- [Lesson text in Markdown](lesson-format/markdown.md): what the reader shows, and links.
  - <a id="markdown-frontmatter"></a>[Markdown frontmatter](lesson-format/markdown.md#markdown-frontmatter)
  - [Tags and HTML in the reader](lesson-format/markdown.md#tags-and-html-in-the-reader)
  - [YouTube videos](lesson-format/markdown.md#youtube-videos)
  - <a id="links-between-lessons-and-to-sections"></a>[Links between lessons and to sections](lesson-format/markdown.md#links-between-lessons-and-to-sections)
  - <a id="links-to-md-files"></a>[Links to `.md` files](lesson-format/markdown.md#links-to-md-files)
  - <a id="heading-ids-and-repeated-headings"></a>[Heading ids and repeated headings](lesson-format/markdown.md#heading-ids-and-repeated-headings)
- <a id="editing-lessons-outside-the-app"></a>[Editing lessons outside the app](lesson-format/outside-the-app.md):
  a folder of lessons in any editor, such as with a [VitePress](vitepress.md) preview.

## Bringing lessons in

- <a id="importing"></a>[Importing](lesson-format/importing.md): files, folders and ZIP archives.
  - <a id="importing-a-file-again"></a>[Importing a file again](lesson-format/importing.md#importing-a-file-again)
  - <a id="writing-the-apps-words-back-to-the-files"></a>[Writing the app's words back to the files](lesson-format/importing.md#writing-the-apps-words-back-to-the-files)
  - <a id="adding-vocabulary-to-an-existing-lesson"></a>[Adding vocabulary to an existing lesson](lesson-format/importing.md#adding-vocabulary-to-an-existing-lesson)
- <a id="importing-pleco-flashcards"></a>[Importing Pleco flashcards](lesson-format/pleco.md), with
  their progress.
  - <a id="pleco-cantonese"></a>[Cantonese](lesson-format/pleco.md#pleco-cantonese)
