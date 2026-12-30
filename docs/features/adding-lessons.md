# Adding lessons

Writing lessons in the app, importing files, and the folders they go in. What a lesson file holds is
in [Lesson format](../lesson-format.md); lessons made from a dictionary are in
[Lessons from dictionaries](dictionaries.md).

## Add Lessons

**Add Lessons**, above the lesson list, opens a screen with a Markdown editor. Write or paste a
lesson there, or [import files](#importing-files).

<p>
  <img src="../images/phone-add-lessons-words.png" alt="The Words tab of Add Lessons, with two new words and one already in the app" width="31%">
</p>

### Writing a lesson

- **What to write:** a title, some text and a `## Vocabulary` list are all a lesson needs (see
  [Vocabulary sections](../lesson-format/vocabulary-sections.md)). The empty editor shows an
  example. YAML frontmatter works too.
- **Pasting:** text copied from a web page or Google Docs is converted to Markdown.
- **Edit** and **Preview** switch between the Markdown and the text as the lesson reader shows it.
- **Lesson name:** `::` puts the lesson in folders. `Unit 2::Lesson 1` goes in the folder `Unit 2`,
  and `Topic::Subtopic::Lesson A` one level deeper.

### Checking the words

The words read from the lesson are listed beside the editor, or in the **Words** tab on a phone:

- **At the top**, how many words are **new** and how many are **already in the app**, and warnings,
  such as a word with no meaning or listed twice.
- **For each word**, its reading, meaning, other forms, example sentences and the cards it gets.

Words already in the app keep their progress and their cards. They also get the reading cards the
lesson turns on.

On a phone, a dot on **Words** means the list has changed since you last opened it. **Save** then
opens the list instead of importing: check the words, and tap **Save** again. If the text can't be
read, the error is shown there.

### Language

**Language** is for lessons that don't state theirs, typed or in files. A file's own `target:`
always wins, and a file imported before keeps its lesson's language.

It starts on the language the app shows. Picking another one here doesn't change the app's language
until a lesson is imported.

The menu lists the officially supported languages first: Korean, Japanese, and Mandarin of the
Mainland and of Taiwan. Then come the others you study, and those with a dictionary. *Other
languages…* takes the code of any language.

### Import from

**Import from**, beside **Language**, lists what else that language can be imported from:

| Language | Import from |
| --- | --- |
| Mandarin, Cantonese | Pleco flashcards, Wiktionary |
| Japanese | JMdict |
| Korean | Korean Basic Dictionary |
| Spanish, French, German, Italian, Portuguese, Russian, Vietnamese | Wiktionary |

Other languages don't have this menu. The dictionaries are described in
[Lessons from dictionaries](dictionaries.md).

[Pleco flashcards](../lesson-format/pleco.md) come as a `.txt` file, or as an `.xml` file that also
brings the reviews made in Pleco. For Taiwan and Cantonese, the words are the traditional headwords.
For Cantonese, only cards with a Cantonese reading are imported.

## Importing files

- **Files** picks Markdown files, YAML files or ZIP archives.
- **Folder**, only in the desktop app, imports a folder of lessons. On Android, import a ZIP of the
  folder instead.
- Folders inside a folder or ZIP are kept as folders in the lesson list.
- **Choosing lessons:** check the ones to import, or use **Check all**. Lessons from **Import from**
  are all checked at the start; those from files are not.

### Words without a meaning

A word listed alone, such as `- 食べる` under `## Vocabulary`, is filled in from the language's
dictionary: its meaning, reading, other forms, part of speech and example sentences.

- **Download:** if the dictionary isn't on the device, the import screen offers to download it.
- **Change meaning**, under a word in the editor's word list, shows the word's other meanings.
- **Skipped words** are named before you import. They are the ones the dictionary doesn't have, or
  all of them if the language has no dictionary.

More is in [Words without a meaning](../lesson-format/vocabulary-sections.md#words-without-a-meaning).

### Words already in the app

- **Importing a lesson again** updates it and its words. Progress is kept, and so are words that are
  not in the new file (see [Importing a file again](../lesson-format/importing.md#importing-a-file-again)).
- **Words with the same form and meaning** share their progress, even under different parts of
  speech. With different meanings, they are separate words. An `id` on a word can decide this
  instead.

### A lesson with no words

Markdown with no word list can be imported in two ways:

- **Generate vocabulary list with AI** lists the words that the text teaches. It needs a
  [DeepSeek API key](settings.md). If the request fails, the lesson stays as it was, and **Retry**
  asks again.
- **Continue without words** imports the text alone. Add words later in **View Vocabulary**.

### Reading a lesson

An imported lesson keeps its text, which opens from the lesson list. HTML in the Markdown works.

- **Table of contents** lists the lesson's headings, and goes to the one you tap.
- **Edit Markdown** changes the text. Ctrl/Cmd+S or Ctrl/Cmd+Enter saves it.
- **View Vocabulary** opens the word list. There, tap the lesson's title to go back to the text.
- **Your place** in the text is kept until the app closes or the text changes. A link to a heading
  opens at that heading instead.

## Units and folders

- **Order:** drag lessons and folders to reorder them.
- **Moving:** use the ⋮ menu of a lesson or folder to move it to another folder.
- **Opening and closing:** folders start open. The app remembers which ones you close.

### Regroup words

*Regroup words…*, in a folder's ⋮ menu, replaces the lessons directly in the folder with new ones,
sorted by how ready their words are to learn. Lessons in other languages than the one shown are left
alone.

A word goes in the first of these groups that fits:

1. *Reviewed*: a card of the word has been reviewed.
2. *Seen*: the word is new, but was in a sentence that a review card has shown (see
   [Seen sentences](review.md#seen-sentences)).
3. The rest depends on the language:
   - **Chinese** goes by the characters you know: all of them (*Ready*), some (*Some known*) or none
     (*New characters*). You know a character once a word with it has been reviewed, in any lesson
     of the language or in progress imported from Pleco.
   - **Korean** goes by Hanja in the same way: *Ready*, *Some known* or *New*. A reviewed 학생 (學生)
     makes 學 known for 학교 (學校). Words without Hanja go in *New*.
   - **Other languages** have only *New*. The same goes for a Korean folder without any Hanja. For
     these, *Regroup words…* is there only when the folder has new words in seen sentences.

Within a group, the words with the largest share of known characters or Hanja come first, then those
with a sentence that has no other new character. Of words equal in that, or in a language without
them, **the common ones come first**. The app guesses which they are from the sentences in your
lessons of the language: a word is probably common if the sentences of many other words use it, or if
it has many of its own. A rare word can still come early.

The new lessons have 20 to 100 words. A larger group is split (*Ready 1/3*, *Ready 2/3*), and a
smaller one joins the next group.

- **Before anything changes**, a dialog says how many words and lessons each group gets.
- **What is kept:** the words' progress and sentences, and the old lessons' AI chats. The old
  lessons' text is not kept.
- **Undo**, in the message shown afterwards, brings back the old lessons with their text, and keeps
  progress made since. *Undo regroup: …* in the lesson list's ⋮ menu (Ctrl+Z) does the same. Only
  the latest regroup can be undone, until the app closes or the folder's words change.
- **Regrouping again** later sorts by what you have reviewed, seen and know by then.
- **Importing a file again** into a regrouped folder updates each word in the lesson it is in now.
  Words new to the folder go in a lesson named *Added*.
