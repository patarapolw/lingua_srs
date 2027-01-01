# Merging duplicate words

Turning a word that several lessons have into one shared word.

## What merging does

Merged words become one word in every lesson, with the same progress, audio, notes and front hint.
Each lesson keeps its own wording of the word.

The progress and card hints of only one of the words are kept. If two or more of them have reviews,
the app asks which. Otherwise it keeps the one with reviews, or the first one if none has any.

## Merging one word

Open the word's editor, and go to **Merge duplicates**. Save your other changes to the word first,
since merging discards them.

- **Merge with another word…** searches your other words, by the word, its reading or its English
  meaning. Tick the ones to merge into this word, then **Merge selected**.
- **Suggest merge with AI** looks for duplicates of this word. It needs a DeepSeek API key.

## Finding duplicates

*Find duplicates*, in the ⋮ menu of the lessons screen, lists pairs of words that look like
duplicates, in the language shown. Pairs with reviews come first.

- **To merge pairs**, tick them, then **Merge selected**. Pairs that share a word are merged
  together.
- **To look for one word**, type it in the search box, and tap it to choose what to merge it with.
- **Many choices:** if the app asks about several groups, **Resolve the rest automatically** keeps
  the word with the most reviews in each group you haven't chosen for.
- **Suggest with AI**, in the ⋮ menu of the list, looks through all your words. It needs a DeepSeek
  API key. If it can't check all of them, it lists what it found so far, and **Retry** checks only
  the rest.

### Labels on a pair

- **Same word:** written the same, or as another form of it (学生 and 學生), and read the same. 行
  *xíng* and 行 *háng* are different words. A [kanji, Chinese character or
  Hanja](../lesson-format/readings.md#kanji) entry is never paired with a word, only with another
  entry of its character.
- **Similar word:** another form of the word, by the rules of its language:
  - **Korean:** conjugated forms, such as 아름답고 and 아름답다.
  - **Japanese:** conjugated forms, such as 食べました and 食べる, and the same word in kana and in
    kanji, such as すし and 寿司. Words that only sound the same, such as 橋 and 箸, don't count.
  - **French:** [a word and its forms](languages.md#forms-of-french-words), such as *parlons* and
    *parler*, unless the form is often another word: *livre* (book) isn't matched with *livrer*.
  - **Chinese:** repeated forms, such as 看看, 看一看 and 看了看 for 看.
- **Same meaning** or **similar meaning:** by the English.

## When importing

If you import words that you already have, the app lists them and offers to merge them (see
[Importing](../lesson-format/importing.md)).

## Undoing a merge

*Undo* brings back the words as they were, with their progress and hints. If you merged several
groups at once, use the first way to undo them all together.

- **Right after a merge**, tap **Undo** in the message, shown for 10 seconds.
- **Later**, use *Undo merge: …* in the ⋮ menu of the lessons screen (Ctrl+Z). It undoes the newest
  merge of the language shown. If you left a review after the merge, *Undo* is
  [for that review](review.md#going-back-to-a-review-you-left) instead.
- **Undo last merge**, in the ⋮ menu of *Find duplicates*, works even then.
