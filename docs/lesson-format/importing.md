# Importing

The import button stays disabled until the input can be previewed. Fix any displayed parse errors,
review the preview, then import.

- **Pick File** loads a YAML/YML/TXT/Markdown file, a ZIP archive (the way to batch-import on
  Android, where directory import is restricted), or a [Pleco flashcard export](pleco.md). Dragging
  files onto the import screen is no longer supported; pick them instead.
- **Pick Folder** (desktop only, for VitePress-compatible folders; not shown on mobile) scans
  Markdown files recursively. Multiple folders can be selected together on macOS; other platforms
  select one at a time. Nested folder and archive paths preserve lesson hierarchy.
- **Order.** Folder and ZIP lessons are listed, and added to the lesson list, in natural order of
  their paths: folder by folder, ignoring case, with numbers compared as numbers (`lesson-2`,
  `lesson-9`, `lesson-10`; `lesson-02` sorts with `lesson-2`). Folders and files are not separated.
  VitePress has no sort of its own (its sidebar is whatever the folder's config lists), so this is
  the usual natural file-name order rather than a VitePress rule; list the lessons in the sidebar in
  the same order to keep the preview and the app alike.
- Lessons of picked files, folders and ZIPs start unchecked, and those of **Import from** start
  checked; select lessons individually or use **Check all** / **Uncheck all**.
- Only lesson files are imported: Markdown with a `vocabulary:` key in its frontmatter, or with no
  frontmatter and a `## Vocabulary` section (see [Vocabulary sections](vocabulary-sections.md)).
  Other Markdown, such as a `README.md` or a page whose frontmatter has no `vocabulary:`, is
  skipped, and the import screen lists the files it skipped by name.
- A folder or ZIP is not looked into under `node_modules`, `__MACOSX`, or any folder whose name
  starts with a dot (`.vitepress`, `.git`); files whose names start with a dot are left out too. So
  the folder a VitePress or Git project lives in can be picked as it is. The folder you pick is
  always looked into, whatever its name.
- A file in a ZIP that is not UTF-8 text is listed as an error, and the rest of the ZIP is still
  read.
- **Duplicate words** (#501). Before anything is saved, pressing Import looks for words to import
  that are words you have in that language, or each other, in three ways: the same **word** (written
  the same, or as one of its other forms: simplified or traditional, kanji, Hanja), the same
  **reading** (pinyin with tone numbers or tone marks alike; a word with no reading doesn't tell
  them apart), and a **meaning** in common. So 行 *xíng* and 行 *háng* are two words, and so are two
  words that only share a meaning.
  - **Choosing.** If it finds any, it lists them, each pair ticked: **Import and merge** imports the
    lessons and makes each ticked pair one word, with one card. Untick a pair to keep both words, or
    press **Back** to return to the preview with nothing imported.
  - **Progress.** A merge keeps the progress of the word with reviews, or of the word you had when
    neither has any, and asks only when both have reviews; *Undo last merge* in *Find duplicates*
    takes one back.
  - **Not listed.** Words the import links to a saved word anyway (the same word and meaning, or the
    same `id`), words split apart, and the words of a lesson the same file updates (whose changes
    are edits) are not listed. For a [Pleco export](pleco.md), a card's Pleco reviews count as its
    word's reviews.
  - **Importing again.** A merged word stays merged when its file is imported again: the word it was
    merged into remembers its `id` (a Pleco card's too), so a later export neither lists it nor
    brings it back, and the card's Pleco reviews go to the word it was merged into, where the newer
    progress wins. This holds for merges made in *Find duplicates* too.
- Re-importing updates matching lessons and vocabulary in place, keeping SRS progress and any
  entries not present in the import. A lesson matches when it is at the same virtual path (see
  [Links to `.md` files](markdown.md#links-to-md-files)): the same file in the same folder, or, for
  a lesson with no file, the same title. [Importing a file again](#importing-a-file-again) says what
  is taken from the file.
- **One name per folder.** No two lessons in a folder share a name (ignoring case). When an import
  brings a lesson whose name is taken in its folder by a lesson at another path, you are asked which
  one is primary; the other is overwritten by it:
  - **Saved lesson**: the imported file is skipped.
  - **Imported file**: the saved lesson takes the file's name, text and words; its words keep their
    study progress, and words not in the file stay.
  - **Keep both**: the imported lesson is named with a suffix, `Lesson 1 (2)`, and keeps that name
    when its file is imported again.

  Overwriting never deletes words: the dialog warns how many words of the saved lesson are not in
  the file, and they stay in the lesson with their study progress. Delete them from the lesson's
  vocabulary if you no longer want them. *Do the same for any other clash in this import* answers
  the rest at once. A lesson saved before file names were kept takes the file's name whichever
  lesson is primary, so the next import of that file updates it without asking; one whose title
  starts with the same `Lesson <number>` as the file's is asked about too, as such lessons used to
  be merged.
- Lessons that share a name or a file in a folder can still arrive by sync or from a backup, such as
  one file imported on two devices before they synced.
  - **Same file, nothing lost by merging:** lessons in the same folder from the same file are merged
    into one when the app starts or syncs, if their text is the same or one of them has none. Words
    only one has are kept, with their study progress, and AI chats are joined, oldest message first.
  - **Anything else:** the lesson list shows a banner: same file with different text, or the same
    name. **Sort out** asks which lesson of each pair is primary, and says what would be lost.
    Overwriting removes the other lesson, after moving any words only it has to the primary one
    (with their study progress) and joining its AI chat into the primary one's. **Keep both**
    renames the second lesson if the names match; if the two share a file, the second one lets go of
    it, so the next import of the file updates the first.
- Folder and ZIP import skip Markdown files that have not changed since you last imported them, and
  report how many they skipped. A file whose lesson is no longer saved (it was deleted, here or on
  another device, or moved to another folder in the app) is offered again even when it has not
  changed. A ZIP's files are recognised by their path inside the ZIP, so this works however the ZIP
  is named or wherever it is picked from (Android copies a picked file somewhere new every time).

## Importing a file again

A lesson file is where the lesson's text is written; its words are expected to be edited in the app.
So importing a file again takes the text from the file, and for each word only what was changed in
the file since the last import. The app remembers what the file said about each word, and compares.

- **Text:** the file's text replaces the lesson's.
- **A word edited in the app** (its word, translation, part of speech, or which examples it has)
  stays as edited, when its entry in the file is as it was.
- **An entry edited in the file** updates its word, when the word was not edited in the app. If both
  were edited, the app's edit stays.
- **Examples** are compared one by one: an example added to the entry is added to the word, one
  removed from the entry is removed from the word, and one marked another way (`**...**`) is marked
  that way. Examples you added or edited in the app stay.
- **`audio`, `notes`, `disambiguation` and `tts`** typed in the app stay; the file's value is kept
  as an alternate.
- **An entry removed from the file** leaves its word in the lesson, with its progress. Delete the
  word in the app if you no longer want it.
- **Which word an entry is:** the one with its `id`; without an `id`, the one with the same word and
  translation, now or when the file was last imported. So an entry still finds a word you renamed in
  the app.
- **Correcting an entry in the file** keeps it the same word, with its progress, when the app can
  tell what it used to be: the same word with a new translation, or the same translation with a typo
  fixed in the word (one character in three at most), and no other entry or word that could be
  meant. Anything else is a new word, and the old one stays: change the word and the translation at
  once, or replace a word with a synonym, and you get a second word. An entry with an `id` can be
  changed freely.
- **A lesson imported before the app kept what its file said** has nothing to compare with the first
  time. A word still stays as edited when its entry reads as it did, which the app can tell for
  entries without an `id`, also when the word shares its progress with the same word in another
  lesson. An entry with an `id` follows the file once more. Examples are not removed that time: the
  file's are added to the word's.

## Writing the app's words back to the files

After **Pick Folder**, tick **Write words from the app back to the files** to bring the folder up to
date with the app. It says how many unchanged files no longer match. The files you import are
written too, after they are merged, and with nothing to import the button reads **Update N Files**.

- **What is written:** words and translations edited in the app; `audio`, `notes`, `disambiguation`
  and `tts` typed in the app; examples added, removed or marked another way; and words added in the
  app, at the end of their section (a new section is made if there is none), with the keys the
  file's other words use most, or `target` and `meaning` in a file with none. A word the file
  already has an entry for, with its `id` or with its word and translation, is not added again, even
  when the lesson in the app holds it twice.
- **What is not touched:** the lesson text, other frontmatter keys (`title`, `outline`, …),
  comments, and entries that did not change.
- **Small diffs, for a folder kept in Git.** Nothing is written unless the box is ticked, and then
  only to files whose words differ from the app's. A changed value changes its line, in the quotes
  the old value had; a key added to an entry (a `pinyin` the entry had none of) takes the quotes of
  the entry's word. An example added or removed adds or removes its own lines; a new word is added
  after the last entry of its section. Quotes, comments, key order and line endings elsewhere stay
  as they are. New entries and examples are written with their values in double quotes. Writing
  twice changes nothing the second time, and importing a file the app wrote changes nothing in the
  app.
- **What is not written, so that files do not change back and forth:** a difference in letter case
  or spacing only in an example sentence (sentences are shared between lessons, and two files may
  write one differently); `audio`, `notes`, `disambiguation` and `tts` that came from another
  lesson's file; and a marking removed from an example in the app.
- **Nothing is removed from a file except examples you removed from a word.** A word deleted in the
  app stays in the file, and is added again if that file is imported after a change. A word that
  came from a file and is no longer in it is not put back.
- **A file edited after the folder was scanned** is skipped. A file that cannot be updated safely is
  left as it is and listed: the app reads its own result back before it writes.
- **Only folders, so only on a computer.** A ZIP, and a file picked or dropped by itself, cannot be
  written to, and Android cannot pick a folder. Words edited on a phone reach the folder through
  sync: once the computer has synced, import the folder there with the box ticked. An exported ZIP
  is not a substitute for a folder kept in Git: export writes every file again in its own layout.

## Adding vocabulary to an existing lesson

Open the lesson and choose **Add → Add from YAML**. The **Add Vocabulary** screen opens for that
lesson. Write only the new entries, as plain YAML starting with `vocabulary:`; they are added to the
lesson, and its other vocabulary, its text and SRS progress are left untouched. Markdown (a `---`
frontmatter block and lesson text) is refused there, since importing it would replace the lesson's
text; to change the text, edit the lesson. The lesson name cannot be changed, and files and folders
cannot be picked or dropped there: use **Add Lessons** for whole lessons. The same screen opens from
*Edit and add to lesson* in a lesson's AI chat.

```yaml
vocabulary:
  nouns:
    - target: "새 단어"
      meaning: "new word"
```

For a single word, choose **Add → Add manually** instead; it asks for the word, its meaning and part
of speech, and offers its reading (*Reading*, or *Pinyin* for Mandarin and *Jyutping* for Cantonese)
and, folded under *Other forms*, the language's other forms (kanji, Hanja, simplified and
traditional) (#514). Everything else can be filled in later by editing the word. Its *TTS text*
field gives an example in the lesson's language: `みっつ` for `3つ`, `세 개` for `3개`, `三个` for `3个`.
