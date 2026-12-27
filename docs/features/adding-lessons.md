# Adding lessons

Writing lessons in the app, importing files, and the folders they go in. What a lesson file holds is in [Lesson format](../lesson-format.md); lessons made from a dictionary are in [Lessons from dictionaries](dictionaries.md).

## Add Lessons

- Create lessons from the **Import Lessons** screen (**Add Lessons** in the section header) with a
  lesson-name field and a Markdown editor, which converts pasted HTML (a web page, a Google Docs
  selection) to Markdown like the lesson editor does.
  - **The editor.** Both Markdown editors are a text box in a WebView, so the browser lays out the
    text (CJK included), with an **Edit** / **Preview** switch; Preview shows the text as the lesson
    reader does (in Add Lessons, without the frontmatter).
  - On a phone, Add Lessons has two tabs, **Editor** and **Words**: Words shows the lesson and the
    words read from it, as the right-hand side of a wider window does, and is not called Preview so
    as not to be mistaken for the editor's switch.
    - While Words has a dot (a parse filled or changed it since it was last open), **Save** (or
      **Add**) opens it instead of importing, with a note to check the words and tap again; text
      that no longer parses shows its error there.
  - The words of a typed or pasted lesson scroll as one page, at every size: a summary (its
    languages, how many words and example sentences, how many words are **new** and how many
    **already in the app**, which keep their progress, the count per section, and warnings such as a
    word with no meaning or a word listed twice), then the words under their section headings.
    - Each word shows its reading or kanji, its meaning, a *New* or *In app* badge, its other forms,
      a kanji's on'yomi and kun'yomi, its example sentences and the cards it gets; a word already in
      the app keeps its cards, and gets the reading cards the lesson turns on.
    - Picked files, a parse error and an empty editor show as before.
  - **Opening and saving.** The WebView starts only once there is text or you tap the editor to
    write. The lesson editor (**Edit Markdown** in the reader) opens on Edit; Ctrl/Cmd+S or
    Ctrl/Cmd+Enter in it saves.
  - **What to write.** Both start empty; the editor's placeholder is a lesson in the **Language**
    picked (Korean, Japanese, Mandarin in Simplified or Traditional characters, Cantonese; for other
    languages it says what goes where), written in Markdown alone: a title, some text and a
    `## Vocabulary` list with a word note, example sentences and a sentence note, which is all a
    lesson needs (see [Vocabulary sections](../lesson-format/vocabulary-sections.md)). YAML
    frontmatter works too.
- Use `::` in the lesson name to separate hierarchy levels. For example, `Unit 2::Lesson 1` groups the lesson under `Unit 2`; `Topic::Subtopic::Lesson A` creates a deeper hierarchy.
- **Language**, over the lesson name, is the language of lessons that don't state theirs, typed or in picked files; a file's own `target:` always wins, and a file imported before keeps its lesson's language. It starts on the language the app shows. Its menu always lists the officially supported languages first (Korean, Japanese, Mandarin of the Mainland and of Taiwan), whether or not you study them, then any other language you study, then the others with something to import from (Spanish, French, German, Italian, Portuguese, Russian, Vietnamese and Cantonese, #12), and *Other languages…* for any code. The question about a lesson's language, asked when nothing in it shows it, names the same ones. Picking one reads the text or files again; it is for this screen only, so the app's language stays as it is until a lesson is imported.
- **Import from**, beside it, lists the other formats the language can be imported from: for Mandarin Chinese, *Pleco flashcards (.txt)*, and *Pleco flashcards with progress (.xml)*, which brings the reviews made in Pleco too; for Taiwan both say *Traditional*, as their words are the traditional headwords. Cantonese lists the same two, for the cards that have a Cantonese reading. Both list *Wiktionary* too, and it is the only entry for Spanish, French, German, Italian, Portuguese, Russian and Vietnamese. For Japanese, it lists *JMdict*, and for Korean the *Korean Basic Dictionary*. A language with none has no menu. Its lessons all start checked, whichever entry is used. A new format goes in its language's `LanguageSupport.importFormats`.

## Importing files

- Import Markdown/YAML files or ZIP archives with one picker (**Files**). Dragging files onto the desktop import screen is no longer supported: the WebView editor would take the drop, so the `desktop_drop` plugin was removed. Markdown containing only YAML frontmatter imports the same as equivalent plain YAML. Desktop only: import folder(s) (for VitePress-compatible folders) with a separate action, which is not shown on mobile. Multiple folders can be selected together on macOS; other platforms select one folder at a time. Nested folder and archive paths preserve lesson hierarchy.
- **Words listed without a meaning** (#471), such as `- 食べる` alone under `## Vocabulary`, are filled in from the language's dictionary (JMdict, the Korean Basic Dictionary, or Wiktionary for Mandarin, Cantonese, Spanish, French, German, Italian, Portuguese, Russian and Vietnamese): meaning, reading, other forms, part of speech and example sentences. The preview offers the dictionary's download when it isn't on the device, and names the words that will be skipped: those the dictionary doesn't have, or all of them for a language without one. **Change meaning** under a word lists its other meanings. The editor's placeholder shows such a word. See [Words without a meaning](../lesson-format/vocabulary-sections.md#words-without-a-meaning).
- Importing ZIP archives provides a batch-import option on Android, where directory import is restricted. Choose which lessons to import: picked files and folders start with none checked, even a file **Import from** also offers. For every import, **Check all** is disabled when all are checked, and **Uncheck all** when none is.
- YAML and Markdown frontmatter are parsed in a background isolate with parse errors and an import preview. Folder import parsing also runs off the UI isolate.
- Imported vocabulary with the same target form and meaning shares SRS progress across part-of-speech groups. Different meanings receive separate generated IDs; an optional `id` on a vocabulary entry can explicitly control sharing.
- Importing Markdown lessons keeps the document body for reading from the lesson list; it can be
  edited and saved at any time. The reader shows the lesson as a web page (a WebView), so HTML in
  the Markdown works, and **View Vocabulary** remains a separate view.
  - A table-of-contents button lists the lesson's headings and scrolls to the chosen one.
  - **Between the text and the words.** The word list leads back to the text: in a lesson with text,
    its title in the word list's app bar is a button, with a book icon after it on a wide screen
    (not on a phone, whose app bar is crowded already), that opens the reader on top of the list,
    wherever the list was opened from (the lesson list, a lesson chip in the word editor, a lesson
    chat); a lesson with no text has a plain title.
    - A word list opened from the reader's *View Vocabulary* goes back to that reader instead, and a
      reader opened from the word list goes back to it with *View Vocabulary*, so the two never
      stack up (#539).
  - Going back to the lesson list and opening the lesson again returns to where you were reading,
    for as long as the app stays open and the lesson's text is unchanged; opening it from a link to
    a heading goes to that heading instead.

## Units and folders

- Unit and nested folder groups in the library are expanded by default; expansion states and sibling order are saved across view changes and app restarts. Drag lessons and folders to reorder them, or use their menus to move them between folders. `::`-separated lesson paths create nested folders. Vocabulary frontmatter uses `vocabulary:` as the root, with part-of-speech keys directly beneath it and vocabulary entries listed under each key. Re-importing updates matching lessons and vocabulary in place while retaining SRS progress and entries not present in the import.
- **Regroup words** (#531): a folder's ⋮ menu has *Regroup words…*, which replaces the lessons directly in the folder with lessons sorted by how ready their words are to learn. It sorts the lessons of the language shown, and leaves those of other languages in the folder alone. *Reviewed* (a card reviewed) comes first, then *Seen*: new words in a sentence a review card has shown (#584, see [Seen sentences](review.md#new-and-due-cards)), and only those, not every sentence of a reviewed word.
  - **In Chinese**, the rest goes by the characters you know: *Ready* (every character in words with a reviewed card, in any lesson of the language, progress imported from Pleco included), *Some known* and *New characters*. A word of a seen sentence is in *Seen* whatever share of its characters is known. Within a tier, words with more of their characters known come first, and of the same share, new words with an example sentence whose other characters are all known.
  - **In Korean**, it goes by the Hanja you know in the same way (#604), from the words' `hanja` field: *Ready*, *Some known* and *New*. A reviewed 학생 (學生) makes 學 known for 학교 (學校). Words without Hanja, native Korean words and loanwords, go in *New* with those of new Hanja, in the folder's order. A folder in which no word has Hanja is regrouped as in other languages.
  - **In other languages**, the rest is *New*, and words of *Seen* and *New* keep the folder's order. *Regroup words…* is there only when the folder has new words in seen sentences, since it would otherwise only split reviewed words from new ones.

   A tier of over 100 words is split into lessons of nearly equal size (*Ready 1/3*, *Ready 2/3*,
   *Ready 3/3*), and one of under 20 goes to the front of the next tier, so lessons have 20 to 100
   words.

   A dialog says how many words and lessons each tier gets before anything changes, and that the old
   lessons' text is not kept. Progress is the words', so none is lost; their sentences and the
   details their lessons gave them move with them, the new lessons take the old ones' place in the
   list, and new cards go on from the first new lesson with new cards if they went on from an old
   one. The old lessons' AI chats stay saved, as for a deleted lesson.

   Regrouping again sorts by what is seen, known and reviewed then. The newest regroup can be undone
   once, while the app stays open: with *Undo* on its snack bar, or *Undo regroup: …* in the lesson
   list's ⋮ menu (Ctrl+Z). That puts the old lessons back with their text, place in the list and
   sentences, and their words as they are then, progress made since included. It is not offered once
   the regrouped lessons' words have changed, as after an import added *Added*.

   Importing a file into a regrouped folder (found by the folder its lessons' files were in, so also
   after the folder is moved) updates each word in the lesson that holds it now, puts words new to
   the folder in its lesson *Added*, and makes no lesson of the file; a file not changed since is
   not offered again. Which tier a lesson is (`regroup`) is saved and synced with it.
