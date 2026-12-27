# AI chats

Asking DeepSeek about a word or a lesson, with your own API key. What is sent is in the [privacy policy](../privacy-policy.md#deepseek-ai-features-optional).

## Asking about a word

- Configure a DeepSeek API key in **Settings** (gear icon), then ask questions about the current vocabulary and example sentence during a quiz. Answers stream into the chat and render as Markdown.
- A word's chat also opens from *Ask AI* in the ⋮ menu of its word editor (from a lesson's word list, the Vocab Pool or a leech), without a sentence; in review the editor leaves it out, since the study screen's own *Ask AI* opens the same chat with the card's sentence; the item says *Continue the saved chat* when the word has one. What the chat saves to the word (examples it adds, an update after a split) shows in the editor when the chat closes, and stays when the editor saves: a form without unsaved edits is filled in again from the word, and one with edits keeps them and takes the examples added.
- **The sentence's sense first** (#340). A word chat tells the AI that the saved meaning may be the wrong sense: in any language, a meaning that was imported, picked from a dictionary or typed in can be a sense the word's sentences don't use. A Pleco import, for one, keeps the first part of speech's senses while its examples come from any sense. The AI answers about the sense the word has in the card's sentence (without one, in most of the saved sentences) and, when that isn't the saved meaning, says so in a line near the start, with a gloss. It suggests correcting such a meaning rather than adding the sentence's sense as a new word. A chat without a sentence also tells the AI that no saved sentence is "this sentence".
- **More example sentences for a word** (#195). A word chat's answer only has sentences when the
  question calls for them (you ask for more examples in your own words, or a sentence helps
  explain); most answers have none.
  - **What the AI writes.** When it has sentences that use the word, the AI writes them in the
    answer as usual, with their translations, and then repeats the same sentences at the end in a
    collapsed *New sentences* block, which the app reads. It is YAML: an `examples:` list where each
    example has the sentence and its translation under the same keys as a word's examples in the
    [lesson format](../lesson-format.md) (`ko` and `en`; `target` and `translation` for a language
    the format has no key for), with the word in `**bold**`. It never has a sentence the answer
    doesn't; the sentence already on the card, and sentences that don't use the word, are left out
    of it.
  - **Adding them.** An answer with such a block has an *Add examples to "…"* button, which lists
    the sentences with a checkbox each, all ticked. The ticked ones are linked to the word with the
    AI's bold (or, when it bolded nothing, the bold the word editor would suggest), and the button
    then says how many were added.
  - **Sentences you already have.** A sentence not in your Sentence Pool yet joins it with a note
    saying it was suggested by AI and should be checked; one you already have is linked as it is,
    with its own notes. Sentences the word already has are not offered, and how many were left out
    is said under the button; when all of them are, the button reads *Already examples of this word*
    and is disabled.
  - Edit the sentences afterwards in the word's editor.
  - **Where the button is.** The button is only in a chat opened with its word (from the study
    screen or Recent Discussions), not in one whose word is gone.
- Press Enter to send a chat message and Shift+Enter or Ctrl+Enter to add a new line.

## Suggested questions

- A new chat starts with up to 4 fixed suggested questions, the same in every language (#308): a
  mnemonic for the word based on its etymology, and for a card with a sentence a breakdown of the
  sentence's grammar (*grammar and particles* in Korean, *word order and grammar* in Mandarin) and
  the useful phrases it has to reuse, then other words that express a similar idea, words that sound
  like the word and how to tell them apart, and other ways to use it.
  - **Order.** That is the order until you tap them: then the ones you tapped most often in that
    language in the last 7 days come first (#481), by the counts below, so a favourite isn't cut off
    by the limit of 4, and a question you stopped using drops back within a week.
  - **What counts as a tap.** Only taps on a new chat's first questions count for this: tapping a
    question as a follow-up after an answer doesn't move it up the first ones (#340). The 7 days run
    back from your latest such tap in that language, not from today, so after a break the order is
    the one you left. A tie goes to the one tapped last, and those not tapped in that time keep
    their order after the others.
  - Questions that need a sentence are still shown only for a card with one. There is no question
    for more example sentences: a word with few gets new ones suggested in its answers (#288).
- After each answer, up to 4 follow-up questions are offered under *Suggested next questions*: 2 to
  3 fixed ones that have not been asked yet and up to 2 the AI suggests from the last answer and the
  card's sentence. The fixed ones are the questions every language has, first, then the language's
  own.
  - Korean adds the sentence's speech level, whether the word is Sino-Korean (Hanja) or native
    Korean, and a quiz; a verb or adjective is asked whether it is irregular, the sound rules when
    it conjugates and its speech levels, because the card has its dictionary form, and any other
    word its register (a more polite word) and its pronunciation.
  - A word counts as a verb or adjective when its part of speech or one of its sections says so
    (`verbs`, `passive verbs`, `adjectives`); when they name another part of speech (`nouns`,
    `adverbs`) it does not; and when they are only categories such as `food`, it does if a Korean
    word ends in 다 (in other languages it does not).
  - Mandarin (`zh`, any region) adds what the word's characters mean, its pinyin and tone changes,
    its measure word (or, for a verb or adjective, how it takes 了, 过 and complements), its
    simplified and traditional forms, and a quiz.
  - Every other language (Japanese, Spanish, …) gets the shared questions alone, and the AI's
    suggestions with advice that fits any language.
  - The AI's questions arrive a moment later, after the fixed ones, and are not saved; if they
    cannot be fetched, 3 fixed questions are shown. Lesson chats work the same way with lesson
    questions.
- Questions you type yourself are offered again in later chats, before the others: up to 2, the one
  you have sent most often and the one you sent last (#80).
  - **Which ones are kept.** The word or lesson title in a question is swapped for the current one,
    so "How is 먹다 used in polite speech?" is offered for every word. A question that still names
    other Korean text or quotes something (a phrase from the sentence) is about that one card and is
    not kept, nor is one over 120 characters or on several lines. Questions that differ only in
    case, spacing or punctuation count as one.
  - **Where they are offered.** Word-chat questions are only offered in word chats and lesson-chat
    questions only in lesson chats, per language, by the same rule as the AI instructions: a
    question typed in a Mandarin (Taiwan) chat is offered in Mandarin (Mainland) chats too, but not
    in Cantonese ones, and the regions the language switch keeps apart (`en-gb`, `en-us`) keep
    theirs.
  - **Taps on suggested questions.** Tapping a fixed or AI question and sending it unchanged does
    not count as typing it; editing it first does. Such a tap is counted instead, to learn which
    suggestions are used (#340): each fixed question per language and chat kind, with the word or
    lesson title as a placeholder, and the AI's questions as one count per language and chat kind,
    as their wording varies.
    - Taps on a new chat's first questions and on the follow-ups after an answer are counted apart
      (#340); counts saved before that are read as first-question taps.
    - Each count keeps its total and its taps per day for the last 90 days, the last 7 of which
      order the fixed questions of a new word chat (above); counts saved before that have no days
      yet and start them at their next tap.
    - They are kept on the device and in backups, not synced.
  - **Removing one.** Each typed question has a remove button (×), so a one-off does not keep coming
    back; typing it again brings it back.
  - **How many are kept.** The 100 most recently used per language and chat kind are kept. They are
    backed up and synced.
- A *More…* chip after the suggested questions, in a new chat and after an answer, opens *All questions* (#482): every question that fits the chat and has not been asked in it, in a list (a bottom sheet). Questions you typed before come first, most sent first, then the fixed ones and the language's own (the follow-ups above), those you tapped most on a new chat's first questions in the last 7 days first (#481), then the AI's. Tapping one puts it in the question field, as tapping a chip does; a typed one has a remove button (×) there too. The chip is shown only when the list has a question the chips do not.

## Splitting off another sense

- **Another sense as a new word** (#377). A word chat lists the word's saved example sentences to
  the AI, numbered (up to 20), and lets it suggest one new word when the question or the answer is
  about a sense the saved meaning doesn't cover and that is different enough to learn on its own
  (another meaning, often with another reading or part of speech; not a nuance).
  - **What the AI writes.** It says so in the answer and ends it with a collapsed *New word* block:
    a `new_word:` map with the word and its meaning under the lesson format's keys, `reading` when
    it differs, in a Japanese lesson `kanji` for a new word written in kana, optional `notes`,
    `examples_of_this_word` (the numbers of the saved sentences that use the new sense) and
    `examples` (new sentences for it).
  - **Adding it.** The answer then has an *Add "…" (…) as a new word* button, which opens the word
    editor's *Copy of …* editor (see [Copy as New Word](review.md#during-a-review)) on a copy of the
    word with the suggested word, meaning, reading and notes (and a note that an AI suggested it),
    only the saved examples the AI picked, and its new sentences, which join the Sentence Pool on
    Save with a note that an AI suggested them.
  - **What the copy leaves out.** The copy's card hints, back notes and disambiguation are cleared,
    since they tell the original's sense apart; a different word also drops the original's other
    forms (simplified, traditional, Hanja, kanji, variants) and text-to-speech text.
  - Nothing is added until Save, which adds it to the word's lesson; the line under the button then
    says it was added. The original word is left as it is: narrow its meaning in its own editor.
  - **Where the button is.** The button is only in a chat opened with its word, while the word is in
    a lesson.
- **Split off another sense** (#377): *Split off another sense…* in the same ⋮ menu of the word
  editor asks the AI, without a chat, for up to four senses of the word that its saved meaning
  doesn't cover and that are different enough to learn as words of their own, most useful first. It
  reads the word, its reading and its saved example sentences (numbered, up to 20).
  - **Picking a sense.** The senses are listed with their reading, meaning and notes; picking one
    and *Copy as new word* opens it in the word editor as a copy of the word, as the chat's button
    does: with the new meaning, reading and note, only the saved examples of that sense, and the
    AI's new sentences, to edit and save in the word's lesson.
  - **Splitting off more.** When that editor closes, saved or not, the same list opens again without
    asking the AI, with the senses saved marked *Added as a new word* and no longer pickable, so
    another sense can be split off; *Close* ends it, as does adding every sense. When the AI finds
    none, it says so; an error offers *Retry*.
  - A Korean word in Hangul gets no reading, here or from a chat's new word: Hangul is its reading,
    so the AI isn't asked for one, and a romanization it gives anyway is dropped (#586). Romanized
    readings already saved on Korean words are cleared once, when the updated app first opens (and
    after restoring a backup from before it); their progress stays.
  - **When it is there.** The item is hidden when AI features are off, and off without a DeepSeek
    key.
- **Split history and Undo split** (#478). Each word saved as a copy of another (a sense split off
  with *Split off another sense…*, a new word an AI chat suggests, or *Copy as new word*) keeps a
  record of the split: both words, the sense as the AI suggested it and as saved (word, meaning and
  reading), whether an AI suggested it or it was typed in by hand, when, and the example sentences
  the split added to the Sentence Pool. The record syncs and is kept in backups.
  - **Undo right away.** The snack bar after the save offers *Undo*, which removes the new words at
    once; it shows over the word editor.
  - Later, *Undo split…* in the ⋮ menu of either word's editor (one item; a list to pick from when
    the word has several splits) asks first, saying whether the new word's progress is lost (with
    its number of reviews), whether it was edited since, and which examples go: those the split
    added leave the Sentence Pool unless another word uses them, and those it got since stay there.
  - Undoing removes the new word from every lesson that has it and closes its editor; the word split
    from keeps its meaning and examples.
  - *Find duplicates* and AI merge suggestions leave out words split apart, so they never offer to
    merge them back.
- **Update the original after a split** (#478). Once the new word is saved, *Update "…" too?* opens
  over the editor of the word split from (from an AI chat, over the chat), for you to change it by
  hand so the two don't overlap.
  - **Fields.** You can change its meaning (required, with the new word's under it) and each field
    of the word editor that either word has text in: its reading, a kanji card's On'yomi and
    Kun'yomi, Kanji, Simplified, Traditional, Hanja and Also written, the front hints, part of
    speech and TTS text, with the new word's under each field. Fields empty on both are left out,
    with nothing collapsed; the word's editor has the rest.
  - Under *Examples to remove*, the examples both words have are listed with a tick: ticked ones are
    removed from the original; the new word keeps them all. After *Split off another sense…* or a
    chat's new word, the examples the AI gave the new sense start ticked; after *Copy as new word*,
    none do.
  - When the two words are written alike, a front hint for each is offered too, for cards that show
    the same word.
  - **Skipping, and doing it later.** *Skip* changes nothing. Later, *Update after split…* in the ⋮
    menu of the original's editor opens it again (a list to pick from after several splits). Saving
    keeps the editor's form in step and leaves nothing unsaved there.
  - Undoing the split gives back the examples moved off the original, and the fields the update
    changed where they are still as it left them; the confirm dialog says so.
- **Suggest changes after a split** (#478). With AI features on and a DeepSeek key, *Suggest changes* in *Update "…" too?* asks the AI once, sending both words and up to 20 of the examples both have. It fills in the original's meaning without the split-off sense, the reading and forms of the sense it keeps, a TTS text when the two are written alike but read differently, and a front hint for each word that has none. It ticks the examples that use only the new sense, by what the word means and how it is read in each. Under a changed field, *Was: …* says what it had. Fields and ticks you changed first are left alone, and nothing is saved until *Save*. A recording is not changed.
- **Senses already split off** (#478) are named to the AI in a word's chat and in *Split off another sense…*, so it doesn't suggest them again, from the original or from a word split off it. A chat's new word that was split off earlier says *Added "…" as a new word.* when the chat is opened again.

## Asking about a lesson

- **Ask AI about lesson** in the lesson reader opens a discussion grounded in the lesson's Markdown
  and vocabulary. Lesson chats are saved with the others under Recent Discussions.
  - **Asking for words.** A lesson chat offers *List more vocabulary for this lesson.* For it, and
    for any other request for words to learn (a word list, words on a topic), the AI answers with a
    `vocabulary:` YAML block in the [lesson format](../lesson-format.md), with words that fit the
    lesson and are not in it yet.
    - **Examples.** The AI is asked to reuse the lesson's own sentences that contain a suggested
      word as its examples, as written and with the lesson's translation, and to write a new example
      only when the lesson has none. In each example the Korean word is in `**bold**`, as import
      requires, and the AI also bolds the words that translate it in the English sentence when there
      are any; an English sentence without bold (where the word is left out or reworded) is fine.
    - **Readings and forms.** When the AI lists vocabulary, it is asked to give `pinyin` for a
      Chinese lesson (in simplified or traditional characters, by the lesson's region) `hanja` for
      Sino-Korean words, and in a Japanese lesson to write each word as it is usually written: in
      kanji with its kana `reading`, or in kana with its most common kanji form as `kanji`.
  - **Adding them.** An answer with such a block has an *Edit and add to lesson* button, which opens
    it in the **Add Vocabulary** screen for the lesson, already previewed; like **Add → Add from
    YAML**, it takes plain vocabulary YAML only, not Markdown, so the lesson's text cannot be
    replaced.
    - **Notes.** When the words are added, each one gets a note saying it was suggested by AI and
      should be checked, and so does each example sentence that is not in your Sentence Pool yet; a
      sentence you already have keeps its notes as they are. The notes can be edited or removed like
      any other.
  - Words that are already in any of your lessons, or that the list has twice, are left out of what
    opens, and named under the button (matched by the Korean word, ignoring case and spacing; their
    examples and notes go with them, and a part of speech with no words left goes too).
    - **Same spelling, another meaning.** A word written the same as one you have (or one earlier in
      the list) is only left out when the English meanings have one in common, ignoring case,
      punctuation, notes in parentheses and a leading *to*, *be* or *a*; a missing meaning counts as
      in common. Otherwise it may be another word spelled and read alike (배 *pear* and 배 *ship*), so
      it is kept and listed under *Possible duplicates*.
    - **Same spelling, another form or reading.** Words are also told apart by how they are written
      and how they are read.
      - A Korean word is read as its Hangul and written as its Hanja: `hangul` or `reading` is
        always its reading, `hanja` its form, and `ko` its reading unless it has Hanja in it, when
        it is its form. Korean words are compared by their reading (or their form if no reading is
        known), so `ko: 士氣` with `hangul: 사기` is compared with 사기.
      - In other languages the word is its form and `reading` or `pinyin` its reading.
      - Two words with different forms (사기 詐欺 *fraud* and 사기 士氣 *morale*), or different readings (行
        *xíng* and 行 *háng*), are different words. Your own words are compared with their `hanja`
        and `pinyin`/`reading` when they have them.
    - **Kept up to date.** Only words in lessons of the same language are compared, since the same
      characters can be another word in another language (工夫). All of this is worked out again
      whenever your words change, so a word you add, edit or delete later, in this lesson or
      another, is taken into account straight away. The button then says how many new words it adds,
      and when none is new it reads *Already in your lessons* and is disabled.
  - Korean words that are another form of one you have, or of one earlier in the list, are kept but
    listed under *Consider editing out*, for you to remove in the editor if you don't want them.
    - Forms share a root, ignoring spaces: a noun and its 하다/되다/시키다 verbs (공부, 공부하다), -스럽다/-롭다/-답다
      and -있다/-없다 words (자유롭다, 맛있다), and -적 and -히 (경제적, 조용히) or -이 against 하다 (깨끗이).
    - Only the Korean is compared: not the translations, and not spellings that differ by
      punctuation or a note in parentheses, which can be different words. Edit, remove or add words
      there; nothing is added until you import it, and importing adds the words to the lesson as
      **Add → Add from YAML** does.

## Saved chats

- Discussions are saved locally per vocabulary, shared by all of its example sentences (the sentence on the card is only context for the AI; it is sent in the system prompt and again in front of each new question, so the AI follows you when you ask about another sentence of the same word), restored when revisiting that card, and can be deleted from the **More** menu inside the discussion, or by swiping its tile in Recent Discussions. Merging vocabulary moves the saved discussions of the merged words to the word they were merged into and joins them into one conversation. Discussions saved per sentence by earlier versions are joined into their word's single discussion on startup. They also follow a word whose id changes (its ID edited, or the lesson re-imported after the word's text was edited), unless another word still has the old id.
- **Earlier discussions**: When you open a discussion that has no messages yet, the dialog lists your other discussions about the same word, then the latest one for each related word (same spelling, another form of the word, or the same meaning), each labelled with why it is shown. Tap one to open it in place of the empty chat.
- **Related discussions**: every word chat, empty or not, has a *Related discussions* button in its header (lesson chats do not). It opens a panel whose search box already holds the word, so the suggestions need no typing: other chats about the same word and about related words, each labelled, then any other chat that mentions the word. Edit the box to turn the list into a plain search, or clear it to browse every other chat. Picking one opens it on top of the current chat, so closing it comes back to where you were.
- **Back to the word or lesson** (#528): a chat opened from Recent Discussions or Related discussions has an item at the top of its More ⋮ menu that opens what it is about, on top of the chat, so closing it comes back to the chat. A word chat's *Edit vocab* opens the word in the word editor (whose lesson chips then lead on to its lessons); a lesson chat's *Edit lesson* opens the lesson's word list. A chat opened from its own word's editor, from the lesson reader or in a study session has no such item, and neither does a chat whose word or lesson is gone; the item also goes if the word or lesson is deleted while the chat is open.
- The **Recent Discussions** tab lists every saved discussion, most recently active first, with the
  vocabulary and the latest question. Tap one to reopen it. Discussions saved before timestamps were
  added are listed last.
  - **Search.** A search box above the list finds discussions by the word (including other forms of
    it, by the rules of its lesson's language, and a Japanese word's reading in kana), its meaning
    in English, the lesson title of a lesson chat, and anything said in the conversation; the best
    match comes first and a word or meaning ranks above a passing mention.
  - **Chats without their word or lesson.** A chat whose word or lesson no longer exists (deleted,
    or merged or renamed before ids were followed) is titled *Word not found* or *Lesson not found*
    and stays searchable by what was said. Opening one shows the conversation read-only, with a
    *Continue without the word/lesson* button; continuing tells the AI the word or lesson is gone,
    so it works from the conversation alone and asks for the text instead of guessing, and the
    suggested questions and Related discussions button are hidden. It can be deleted from the list
    or from inside the chat (which then closes).
  - **Deleting.** Each row has a delete button that asks first.
    - Deleting a word or a lesson never deletes its chats unless you tick the box for them when
      deleting it, or remove them later with **Settings → Storage → Clean up…**.
