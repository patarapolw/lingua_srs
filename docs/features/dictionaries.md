# Lessons from dictionaries

Dictionaries the app can make lessons from, from **Import from** in [Add Lessons](adding-lessons.md).

## Rules for every dictionary

- **Lessons made from a dictionary** follow the same rules whatever the dictionary; Pleco's export is the first, and its exact format is in [lesson-format.md](../lesson-format.md#importing-pleco-flashcards). For developers, the shared limits are in `DictionaryLessons` (`lib/services/lesson/dictionary_lessons.dart`), and lessons the app makes are marked with `PickedMarkdownSource.fromDictionary`.
  - **Size**: a lesson holds at most 100 words; more are split into parts.
  - **Meaning**: the definition's senses that fit in about 80 characters, and at least the first. The whole definition is in the word's notes.
  - **Section**: the word's part of speech, or `words` when the dictionary doesn't say it.
  - **Missing meanings**: a word the dictionary has no meaning for is imported with an empty one, to fill in later. The import screen counts these words and names them, and each lesson's line says how many it has.
  - **Cards**: as for every import (*Imported words*, under [Directions](cards.md#directions)).

## JMdict

- **JMdict** (#471), a free Japanese–English dictionary, makes Japanese lessons from its tags. Its page downloads it once (about 10 MB) and keeps it on the device, so later visits work offline; **Update** and **Remove** are there too. It is not synced or backed up.
  - **Tags** say how common a word is, its part of speech, subject (*food, cooking*), usage (*polite language*) and dialect. Tags of one kind add words and tags of another kind narrow them down, all within one meaning of a word, and that meaning is the one the lesson gives, kept short as for every dictionary, with the rest of its English meanings in the notes. *Common words* is ticked to start with; untick it for all the words of a tag.
  - **Lessons** go in a folder named for the tags, the most common first by JMdict's own marks. A folder holds at most 50 lessons of at most 100 words. Tags with more words than that, such as *noun* alone, can't be made into lessons until tags of another kind narrow them down. The import preview asks which lessons to add, all checked at first. Words your Japanese lessons already have are left out, and making lessons from the same tags again adds what is missing, up to 50 lessons in the folder. A lesson is named for the places its words have in the folder (*1–100*, *101–200*), as the parts of a Pleco category are, and later ones count on from there.
  - **Example sentences** come with a word when JMdict has them for its meaning (about one meaning in seven), from the Tatoeba Project. The word is emphasized as the sentence writes it, conjugated or not, so a verb's or adjective's cloze card asks for that form. Each sentence's notes link to its page on Tatoeba, which names its author, with its licence (CC BY 2.0 FR).

## Korean Basic Dictionary

- **The Korean Basic Dictionary** (한국어기초사전, krdict, #471), a free learner's dictionary of the National Institute of Korean Language, makes Korean lessons from its tags, on a page that works as JMdict's does: downloaded once (about 11 MB), kept on the device, **Update** and **Remove**, not synced or backed up. For developers, the page and the download are shared by both (`DictionaryTagsView`, `lib/services/dictionary/`).
  - **Tags** say the learner level (beginner, intermediate, advanced), part of speech, meaning (16 groups such as *food and drink*, and 144 categories in them such as *dishes*), topic and situation (*ordering food*), origin (Sino-Korean with Hanja, or a loanword) and kind of entry (word, phrase, idiom, proverb, grammar pattern). krdict names them in Korean only, so each shows an English name, translated by AI for the app ([AI-made content](../ai-content.md)), with krdict's Korean in brackets, and a search finds either. krdict tags an entry, not one of its meanings, so a word gives its first meaning, krdict's main one. *Beginner* is ticked to start with, as JMdict's common words are.
  - **Lessons** go in a folder named for the tags, beginner words first, then intermediate, advanced and the rest, with the limits of JMdict's. A word has its Hanja when krdict gives them (`學生`, or `첫印象` with its Hangul part). Its notes name the dictionary and its tags, and keep the whole meaning, krdict's English and Korean definitions and its other meanings. An idiom or proverb listed under a word has an id of its own.
  - **Example sentences** come with a word, up to three, from krdict's own: sentences first, then lines of dialogue, then phrases, all in Korean without a translation. The word is emphasized as the sentence writes it, conjugated or not (`갔어요` for `가다`, `추워` for `춥다`); a sentence it can't be found in is left out, so a grammar pattern gets none.

## Wiktionary for Mandarin

- **Wiktionary** (#471), the free dictionary anyone can edit, makes Mandarin lessons from the
  tags of its Chinese entries, on the page JMdict and krdict have: downloaded once (about 7 MB),
  kept on the device, not synced or backed up.
  - **Characters and readings** follow the region of the language picked: simplified for the
    Mainland, traditional for Taiwan, each with the other script on the card. Taiwan gets its own
    reading where Wiktionary has one (垃圾 *lèsè*).
  - **Tags** say the old HSK's level, whether a meaning has an example sentence, part of speech,
    subject (*Foods*, *Medicine*, 867 in all), usage (*chengyu*, *literary*, *slang*) and region.
    A subject needs at least 20 words. None is ticked to start with, since only 4,873 words have
    a level, from a list retired in 2010. Tags too big for a folder, such as *noun* or *chengyu*,
    fit once *with an example sentence* is ticked too.
  - **Lessons** have words with a level first, the easiest level leading, then those with an
    example sentence, then the rest: Wiktionary has nothing else to rank by. The limits are
    JMdict's. A word's notes link to its page, and keep its tags, whole meaning and measure
    words.
  - **Left out:** meanings that only other varieties of Chinese have, such as Cantonese, and
    entries that only point to another way to write a word.
  - **Example sentences** come with a word, up to three, with their pinyin in the notes. Only
    those Wiktionary's editors wrote: quotations from published works keep their own copyright.

## Wiktionary for other languages

- **Wiktionary in other languages** (#12) makes lessons of Spanish, French, German, Italian,
  Portuguese, Russian, Vietnamese and Cantonese words, on the same page. Each language is a
  download of its own (1 to 5 MB, 26,000 to 106,000 words).
  - **Folders** are each language's own, such as *Wiktionary Spanish*, Mandarin's regions too:
    lessons in the same folder with the same name are one lesson.
  - **Tags** say whether a meaning has an example sentence, part of speech and subject. Wiktionary
    has no levels or frequency for these languages, so words with an example come first, then the
    rest in no useful order.
  - **Left out:** inflected forms, proper names, parts of words, names of letters, and entries
    that only point to another way to write a word. Cantonese has names, as Mandarin does.
  - **Example sentences** have the word emphasized where Wiktionary does, conjugated or split
    (*fangen* and *an* in *Morgen fangen wir an*, for *anfangen*), so a cloze card asks for that form. A
    sentence the word can't be found in goes in the word's notes instead.
  - **Notes** keep the word's whole meaning with its labels (*colloquial*, *Mexico*), and its
    gender and forms, or a Vietnamese word's classifiers.
  - **Russian** words and sentences are written plain. The word with its stress marked is its
    reading (замок, *за́мок* or *замо́к*), and a sentence's is in its notes.
  - **Cantonese** has traditional characters with Jyutping, and the simplified ones on the card.
    Most of its 103,484 words are shared with Mandarin; the tag *marked Cantonese* picks the 8,473
    that Wiktionary has a Cantonese meaning for. Its sentences are only those in Cantonese.
