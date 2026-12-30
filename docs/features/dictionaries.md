# Lessons from dictionaries

Dictionaries the app can make lessons from, from **Import from** in [Add
Lessons](adding-lessons.md).

| Dictionary | Lessons in | Download |
| --- | --- | --- |
| [JMdict](#jmdict) | Japanese | about 10 MB |
| [Korean Basic Dictionary](#korean-basic-dictionary) | Korean | about 12 MB |
| [Wiktionary](#wiktionary-for-mandarin) | Mandarin | about 7 MB |
| [Wiktionary](#wiktionary-for-other-languages) | Spanish, French, German, Italian, Portuguese, Russian, Vietnamese and Cantonese | 1 to 5 MB for each |

Lessons can also be made from [Pleco flashcards](../lesson-format/pleco.md).

## Making lessons

Open the dictionary, and tap **Download** the first time. It stays on the device and works offline.
**Update** and **Remove** are on the same page. It is not synced or backed up.

<p>
  <img src="../images/phone-dictionary-tags.png" alt="JMdict’s page on a phone, with “food” typed in the search box, the tag “food, cooking” picked, and the number of words and lessons it makes" width="31%">
</p>

1. **Pick tags**, such as *noun* or *food, cooking*. Type in the search box to find one.
   Tags of one kind add words, and tags of another kind narrow them down.
2. **Choose how many words** a lesson has, up to 100, and tap **Create**.
3. **Choose the lessons to add.** All are checked at first.

The lessons go in a folder named after the tags, and are named by the place of their words: *1–100*,
*101–200* and so on. A folder can have 50 lessons. If the tags have more words than fit, add a tag
of another kind.

Words that your lessons already have are left out. Make lessons from the same tags again to add what
is missing.

## Rules for every dictionary

- **Meaning:** the first senses of the definition, up to about 80 characters. The whole definition
  is in the word's notes.
- **Notes:** what the dictionary says is in a [block of its own](#the-dictionarys-block-in-notes).
- **Part of speech:** the dictionary's, or `words` if it has none.
- **No meaning:** if the dictionary has none for a word, the word is imported without it, for you to
  fill in. The app names these words before you import.
- **Example sentences** have the word in bold as the sentence writes it, conjugated or not. That
  form is what a card then asks for. The meaning is in bold in the translation too, if the
  translation has it, also in another form: "I **ate** sushi" for "to eat".
- **Cards:** as for every import (see [Imported words](cards.md#imported-words)).

### The dictionary's block in notes

A card shows the notes formatted, with the source first. If you edit them, or export the lesson, the
dictionary's part is text in a block that starts with three backticks and the dictionary's name
(`wiktionary`, `jmdict` or `krdict`):

````markdown
```wiktionary maison
tags: noun
grammar: maison f (plural maisons)
ipa: /mɛ.zɔ̃/
source: https://en.wiktionary.org/wiki/maison#French
license: CC BY-SA 4.0
```

My own note.
````

- **Your own notes** go above or below the block, so that the app can tell them from the
  dictionary's.
- **Each line** has a label and its text. Delete a line to hide that part, and keep the labels as
  they are. A line without a label is shown as it is.
- **Words made before the app had these blocks** keep their notes as they were. Importing the same
  lesson again gives them the block, unless you edited the notes.

## JMdict

JMdict is a free Japanese–English dictionary.

- **Tags** say how common a word is, its part of speech, subject, usage (such as *polite language*)
  and dialect. The lesson gives the meaning that the tags fit. *Common words* is ticked at the
  start.
- **Order:** the most common words come first.
- **Example sentences** are from the Tatoeba Project. About one meaning in seven has one. The notes
  of a sentence link to its page there, with its author and license.

## Korean Basic Dictionary

The Korean Basic Dictionary (한국어기초사전, or krdict) is a free dictionary for learners, by the National
Institute of Korean Language.

- **Tags** say the level, part of speech, meaning (such as *food and drink*), topic, origin
  (Sino-Korean or a loanword) and kind of entry, such as an idiom or a proverb. *Beginner* is ticked
  at the start.
- **Names of tags** are in English, translated by AI ([AI-made content](../ai-content.md)), with the
  Korean name in brackets. You can search for either.
- **Order:** beginner words come first, then intermediate and advanced. In each level, the words that
  the dictionary's own example sentences use most come first, in any form. Affixes such as *-들* are
  last in their level.
- **Meaning:** a word has its first meaning, which is the main one. The others are in its notes,
  with the Korean definition. Words have their Hanja if the dictionary gives it.
- **Example sentences:** up to three for a word, in Korean only, without a translation.

## Wiktionary for Mandarin

Wiktionary is a free dictionary that anyone can edit.

- **Characters** are simplified for the Mainland and traditional for Taiwan, with the other form on
  the card. Taiwan has its own reading of a word if Wiktionary gives one, such as 垃圾 *lèsè*.
- **Readings:** Wiktionary lists all the readings of a character with several words, such as 的 *dì*
  and *de*. Each word gets the one its own examples have. Without examples, or on a page that doesn't
  tell its words apart, it gets the first, which can be wrong.
- **Tags** say the level in the old HSK, part of speech, subject, usage (such as *chengyu* or
  *slang*), region, and whether there is an example sentence. No tag is ticked at the start, since
  few words have a level.
- **Order:** words with a level come first, the easiest leading. In each level, and among the words
  without one, the common words come first. Wiktionary doesn't say how common a word is, so the app
  counts how many of its sentences use the word, by their pinyin: 行 *xíng* and 行 *háng* are counted
  apart. Words with an example are moved up. It is a guess, so a rare word can still come early.
- **Example sentences:** up to three for a word, with their pinyin in the notes. Quotations from
  books are left out, since they have their own copyright.
- **Left out:** meanings of other kinds of Chinese only, such as Cantonese, and entries that only
  point to another spelling.

If a tag has too many words, such as *noun*, tick *with an example sentence* too.

## Wiktionary for other languages

Each language is a download of its own.

- **Tags** say the part of speech, the subject, and whether there is an example sentence.
- **Order:** the words you are likely to need first, first. Wiktionary doesn't say how common a word
  is, so the app counts how often its sentences use the word, in any form, and how many words are
  made from it. Words with an example are moved up. It is a guess, so a rare word can still come
  early.
- **Notes** have the whole meaning, with labels such as *colloquial* or *Mexico*, and the word's
  gender and forms. The back of a card and the lesson's
  word list also show [the gender](languages.md#gender-of-nouns). French, German, Italian and Russian
  words have [how they sound](languages.md#how-a-word-sounds) too, when Wiktionary gives it.
- **Left out:** inflected forms, proper names (except in Cantonese), parts of words, and entries
  that only point to another spelling.

Two languages have more:

- **Russian:** the reading shows the stress, as in *за́мок* and *замо́к*, both written замок. In
  sentences, the stress is in the notes.
- **Cantonese:** words are in traditional characters with Jyutping, and have the simplified form on
  the card. Most words are shared with Mandarin. The tag *marked Cantonese* picks those with a
  meaning of their own in Cantonese. Readings are chosen as for Mandarin. For the order, only
  sentences in Cantonese count, by how many use the word.
