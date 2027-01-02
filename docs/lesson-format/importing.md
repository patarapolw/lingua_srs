# Importing

**Add Lessons** imports files, folders and ZIP archives. It shows what it read first, and you choose
which lessons to import.

- **Files** picks Markdown, YAML and text files, ZIP archives, or a
  [Pleco flashcard export](pleco.md). On Android, use a ZIP to import many lessons at once.
- **Folder**, only in the desktop app, imports a folder and the folders in it.

Lessons from files, folders and ZIPs start unchecked. Folders are kept as folders in the lesson
list. Lessons are in the order of their file names, with numbers in order: `lesson-2`, `lesson-9`,
`lesson-10`.

## What is skipped

- **Files that aren't lessons**, such as a `README.md`. A lesson has `vocabulary:` in its
  frontmatter, or a `## Vocabulary` section and no frontmatter (see
  [Vocabulary sections](vocabulary-sections.md#where-a-files-words-come-from)). The app lists the
  files it skipped.
- **Some folders:** `node_modules`, `__MACOSX`, and files and folders whose names start with a dot,
  such as `.git`. So you can pick the whole folder of a VitePress or Git project.
- **Files that haven't changed** since you last imported them, from a folder or ZIP. If you have
  deleted or moved the lesson in the app, its file is offered again.

A file that can't be read is listed as an error, and the others can still be imported.

## Words you already have

Before it imports, the app looks for words that you already have, or that are in the import twice:
the same word, with the same reading and a meaning in common. 行 *xíng* and 行 *háng* are not the same
word, and neither is 学 the [Chinese character](readings.md#kanji) and 学 the word.

- **Import and merge** makes each ticked pair one word, with one card.
- **To keep both words**, untick the pair.
- **Back** goes back without importing.

The word with reviews keeps its progress. If both have reviews, the app asks which to keep. A merged
word stays merged when you import its file again. To undo a merge, use *Undo last merge* in
[Find duplicates](../features/merging.md#undoing-a-merge).

Some words are not listed: those with the same word and meaning, or the same `id`, are linked
without asking, and words that you split apart stay apart.

## Lessons with the same name

Importing a lesson again updates it. The app knows it by its [path](markdown.md#where-a-link-goes),
or by its title if it has no file.

Two lessons in one folder can't have the same name. If a file brings a lesson whose name is taken by
another one, the app asks what to do:

- **Saved lesson** skips the file.
- **Imported file** puts the file's text and words in the saved lesson. Words that aren't in the
  file stay, and all words keep their progress. The app says how many there are.
- **Keep both** gives the new lesson another name, such as `Lesson 1 (2)`.

*Do the same for any other clash in this import* answers the rest at once.

### After a sync or a restore

Two lessons from one file, or with one name, can also come from another device. If nothing would be
lost, the app merges lessons from the same file by itself. If not, the lesson list offers **Sort
out**:

- **Choose the primary lesson**, and the other one is removed. Its words and its AI chat go to the
  primary one, with their progress. The app says what would be lost.
- **Keep both** gives the second lesson another name. If they share a file, importing it again
  updates only the first.

## Importing a file again

The lesson's text is taken from the file. Its words are not simply replaced, since you may have
edited them in the app: only what changed in the file since the last import is taken.

| What | When you import again |
| --- | --- |
| The text | The file's text replaces the lesson's, if the file has any. |
| A word edited in the app | It stays as you edited it, even if the file changed too. |
| A word edited only in the file | It is updated. |
| An example added, removed or marked differently in the file | The same is done in the app. Your own examples stay. |
| `audio`, `notes`, `disambiguation` and `tts` typed in the app | They stay. |
| A word removed from the file | It stays, with its progress. Delete it in the app if you don't want it. |

### Which word an entry is

An entry with an `id` is the word with that `id`, and you can change everything else about it.

Without an `id`, it is the word with the same word and meaning. The app still knows it, with its
progress, after you:

- rename the word in the app;
- write another meaning in the file;
- fix a small typo of the word in the file.

If you change the word and its meaning at once, or write another word instead, it becomes a new
word, and the old one stays.

### Lessons from old versions of the app

Old versions didn't remember what a file said. The first time you import such a file again, your
edits still stay, except for entries with an `id`, which follow the file. Examples are added, and
none is removed.

## Writing the app's words back to the files

The app can also update your files. After you pick a **Folder**, tick **Write words from the app
back to the files**. This works only on a computer, and only for folders, not for a ZIP or a single
file. If there is nothing to import, the button is **Update N Files**.

To write back what you edited on a phone, sync it to the computer first.

### What is written

- **Words** you added in the app, at the end of their section, and words and meanings you edited.
- **Examples** you added, removed or marked differently.
- **`audio`, `notes`, `disambiguation` and `tts`** that you typed in the app.

### What is not written

- **The lesson's text**, comments, and other frontmatter, such as `title`.
- **Words you deleted in the app.** They stay in the file, and come back if the file is imported
  after a change. Only examples are ever removed from a file.
- **Words that are no longer in the file.** They are not put back.
- **Small differences** that would make files change back and forth: upper case or spaces in an
  example, bold you removed from an example, and `audio`, `notes`, `disambiguation` or `tts` that
  came from another lesson's file.

### For folders in Git

Only files whose words differ are changed, and only the lines that differ. Comments, quotes and the
order of the fields stay. Writing twice changes nothing more, and importing a file that the app
wrote changes nothing in the app.

A file that you edited after picking the folder is skipped. One that the app can't update safely is
left as it is, and listed. Don't use an exported ZIP instead: an export writes every file anew, in
its own layout.

## Adding vocabulary to an existing lesson

Open the lesson, and choose **Add → Add from YAML**. Write only the new words, starting with
`vocabulary:`. The lesson's text, its other words and your progress stay as they are.

```yaml
vocabulary:
  nouns:
    - target: "새 단어"
      meaning: "new word"
```

Markdown can't be used here, since it would replace the lesson's text. For whole lessons, use **Add
Lessons**.

For a single word, choose **Add → Add manually**. It asks for the word, its meaning and its part of
speech, and has fields for its reading and other forms. You can add the rest later, in the word's
editor.
