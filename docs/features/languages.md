# Languages

How lessons say which language they teach, and what the app does for each one.

## Languages of a lesson

- A lesson names its language with `target:` and the language of its meanings with `meaning:` (optional), and its words and examples are written with `target:` and `meaning:` keys, for any pair of languages ([Vocabulary YAML](../lesson-format/vocabulary.md)). Korean is the best supported. Mandarin Chinese (`target: zh-CN` or `zh-TW`) has readings, character forms, voices and AI follow-up questions of its own; the editors, cloze blanks and search are still written for Korean.
- **Readings and character forms**: a word can have a reading (`pinyin` in Mandarin, `jyutping` in
  Cantonese, or `reading`), its `simplified` and `traditional` forms, for Korean its `hanja`, and
  for Chinese its reading in the other system (a Mandarin word's Jyutping, a Cantonese word's
  pinyin) and a Mandarin word's Zhuyin (#566) (see [lesson-format.md](../lesson-format.md)).
  - **On cards and in lists.** They are shown under the word on the answer side of its cards and in
    the lesson's vocabulary list: the reading first, then a small tag for each form that differs
    from the word itself (*Traditional: 學生*, *Hanja: 學生*). Pinyin written with tone numbers is shown
    with tone marks: `xue2sheng5` as *xuésheng*.
  - **Characters shown large.** Tapping the word or a tag shows its Han characters large in a
    dialog, which can be pinched or scrolled to zoom further: the word and its simplified,
    traditional or Hanja forms, leaving out a Hangul word (a Korean word shows its Hanja, or the
    word itself when it is already written in Hanja).
    - In a Japanese lesson only the kanji are drawn, each apart (食べる as 食, 落ち着く as 落 and 着), with
      the word and its reading above them; a word in kana alone has no zoom.
    - A word with no Han characters has no zoom, and neither has the front of a card, since it would
      show the other forms.
  - **Editing.** The vocabulary editor has a *Hanja* field for a Korean word; *Pinyin*, *Simplified*
    and *Traditional* for a Mandarin one, with *Jyutping* and *Zhuyin (Bopomofo)* under *Other
    forms*; *Jyutping*, *Simplified* and *Traditional* for a Cantonese one, with *Pinyin* under
    *Other forms*; and *Reading* for other languages.
  - **Kept with the word.** They are exported, backed up and synced with the word.
- **Kanji cards** (#357): a Japanese lesson's `kanji` section studies kanji on their own, each with its meaning, `onyomi` and `kunyomi` (see [Kanji](../lesson-format/readings.md#kanji)). A kanji's card goes from the kanji to its meaning, and its back lists its readings and the words of the same language written with it.
- **One language at a time**: once lessons of two or more languages are saved, a language dropdown
  appears in the app bar of every tab (Lessons, Vocab Pool, Sentence Pool, Recent Discussions, Study
  activity), naming the language shown (*Korean*, *Mandarin Chinese (Taiwan)*; its code on a narrow
  screen).
  - **What it changes.** Everything is of that language: the lessons and folders listed, the
    banner's due and new counts, the *Study* and cram sessions started from the Lessons tab, the
    words of the Vocab Pool (and so the words a merge can suggest), the sentences of the Sentence
    Pool, and the chats under Recent Discussions.
  - **Regions and scripts.** A language's regions and scripts are one language here, sharing their
    lessons, words, sentences, study queue and 24-hour limits: `de-AT` is `de` and `sr-Latn` is
    `sr`.
    - Mandarin keeps its region: *Mandarin Chinese (Mainland)* (`zh-cn`), *(Taiwan)* (`zh-tw`),
      *(Singapore)* (`zh-sg`) and so on. Without a region, `zh-Hant` is Taiwan's and plain `zh`,
      `zh-Hans` and `cmn` the Mainland's.
    - Cantonese (`yue`, `zh-yue`, and `zh-HK` and `zh-MO`, whose voices are Cantonese) is a language
      of its own, `yue`.
    - **Regions listed apart.** English, Spanish, Portuguese, French and Arabic keep their regions
      apart, since their variants differ in spelling, words or voice (`en-GB` and `en-US`, `pt-BR`
      and `pt-PT` are listed apart).
    - Limits and activity saved under a key an earlier version used (`zh`, `de-at`) count as the
      merged language's; where two had limit sizes, the stricter is kept.
  - The choice is kept on the device, not synced. Importing a lesson in a language that is not the
    one shown switches to it, so the lesson is not imported out of sight. With one language there is
    no dropdown and nothing changes.
  - **Sentences**: every sentence is in one language's pool, and the regions of a language share a
    pool, so Mainland (`zh-CN`) and Taiwan (`zh-TW`) lessons have one Sentence Pool while their
    lessons and words stay apart.
    - **Its language.** A sentence is in the language of the lessons whose words use it, or else of
      the lesson it came with; once that lesson is deleted, its language is saved on the sentence.
      One added by hand (in the Sentence Pool, or as an example in the vocabulary editor) is in the
      language shown when it was added. A sentence saved before this, with no lesson, goes by its
      script: Hangul is Korean, kana Japanese, Han characters alone Chinese; anything else is in the
      first lesson's language.
    - The same sentence in two languages is two sentences, each with its own notes, recording and
      TTS text: 你好嗎？ (*How are you?*) keeps its Pinyin in Mandarin and its Jyutping in Cantonese
      (#612). A library where they had become one gets a copy for each language at the next start or
      sync, with the same notes; importing the lesson again puts its own notes back.
    - **Where it is searched.** The vocabulary editor's sentence picker searches the same pool, and
      so does a review of a word with no example of its own. A chat whose word or lesson is gone is
      still listed in every language.
  - Deleting, resetting, moving or exporting a folder acts on its lessons of the language shown; lessons of another language in a folder of the same name are left alone.
  - **Study activity and limits**: everything in Study activity is of the language shown: the
    calendar, the streak, today's and the last 30 days' counts, cards by stage, the due forecasts,
    new cards and leeches.
    - **Limits.** Each language also has the 24-hour review limit and the new-card limit to itself,
      so studying Chinese does not use up Korean's reviews or new cards, and each can have its own
      sizes: Settings sets the limits of the language shown, with the same language switch as Study
      activity in its app bar, left of *Save*: switching there shows that language's limits and AI
      instructions, and edits made for each language are kept until *Save*, which saves them all
      (going back asks before discarding any).
    - A language whose sizes were never set uses the ones set while you learned one language (or the
      defaults), so a language added later starts from them.
    - A review is counted for the language of the lesson it was studied from, and synced with it.
      Reviews counted before this (and those from a device with an older app) carry no language:
      they are shown under the language you had reviewed the most when this arrived, which for
      someone who added a second language later is the first one.
    - *Every language* is not a choice: totals across languages are not shown.
  - A lesson's own Study button, and a lesson opened from a link, work whatever language is shown.
- Other languages are read and studied, with neutral rules: no readings or forms of their own, and English AI questions.

## Pronunciation cues for Korean

- In a Korean lesson's review, the ⋮ menu has a *Pronunciation cue* entry with **RR** (Revised Romanization) and **IPA** toggles, set separately for the **Vocabulary** and the **Sentence**. The choice is remembered between sessions and is part of a backup.
- The lines appear under the Korean text on the back of the card only, so they never give the answer away. The toggles stay disabled until the answer is revealed.
- The text is converted by how it sounds, not how it is spelled: sound changes between neighbouring syllables are applied within each run of Hangul. IPA is shown in brackets, with syllables separated by dots.
- **Bold** marks and cloze blanks are skipped, and bracketed text is kept.
