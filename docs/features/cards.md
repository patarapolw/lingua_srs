# Cards

What a card shows, which directions of a word are studied, and its hints and notes.

## Directions

- **Target ➔ Native (KO ➔ EN)**: Hidden by default for verbs and adjectives; enabled by default for other parts of speech (e.g., nouns).
- **Native ➔ Target (EN ➔ KO)**: Enabled by default for verbs and adjectives; hidden by default for other cards.
- **Imported words**: a word new to the app, from any import (typed in Add Lessons, a file or ZIP, a dictionary, another app's export), comes in with its **Native ➔ Target** (cloze) card off when it has no meaning, or no sentence to show: no example, and no sentence in the Sentence Pool with the word in it. The card's front would be the meaning alone, or empty. A word left with no card has **Target ➔ Native** on. The Words list in Add Lessons shows the cards each word will get. Once the word has a meaning and a sentence, turn the card on in the word's editor. Words already in the app keep their cards; a Pleco export also sets up those it brought before, while their cloze card is new and not their last ([Importing Pleco flashcards](../lesson-format/pleco.md)).
- **Individual Overrides**: Both directions can be freely toggled on or off per vocabulary item.
- Directions are named after the lesson's languages: KO ➔ EN in a Korean lesson with `meaning: en` (or `en:` keys), ZH-CN ➔ EN in a Mandarin one. A lesson that doesn't name the language of its meanings has *KO* and *Meaning*, and where no single lesson applies, they are *Word* and *Meaning*.

## The front of a card

- Each card dynamically selects a **random example sentence** from the vocabulary's pool to display on the front.
- For **KO ➔ EN** cards: Displays the target word and the Korean example sentence.
- For **EN ➔ KO** cards: Displays the English translation prompt and the random sentence with **Cloze Deletion** (e.g. `저는 (___)를 위해 문을 열었어요`), handling bold tags and conjugated verbs and adjectives: Korean stems (`도착하다` in `도착했어요`), and Japanese verbs and い-adjectives (`食べる` in `食べました`, `飲む` in `飲んだ`, `高い` in `高かった`). A form the rules miss is marked with `**` by hand.
- The user can flip back and forth between front and back anytime (via `Space`, `Enter`, `F`, or tapping the front). While *Your answer* is open, a tap doesn't flip the card, so one that misses the answer box doesn't show the answer; use **Show Answer** or the keys.

## Hints, notes and images

- Detects enabled cards with the same front prompt (without comparing their example sentences) and lets you add a disambiguation cue displayed on the card front.
- A **front hint** can cover both directions or be set per direction; a direction-specific hint wins. On EN ➔ KO, *Find similar English meanings* searches your vocabulary for words with similar meanings (the same type by default) to help you write a hint that tells them apart. With a DeepSeek API key, the sparkle button suggests a hint, sending the vocabulary of the same type (EN ➔ KO) or the words with the same spelling (KO ➔ EN) to DeepSeek.
- Each card direction has editable Markdown notes displayed on its back. Notes fields everywhere work alike: an *Add … note* button while empty, the rendered notes with *Edit* once filled, *Preview* while editing.
- **Image cache**: online images in Markdown are downloaded once into `image_cache/` (next to `audio_cache/`; on Windows under `%LOCALAPPDATA%\\cc.polv\\lingua.srs`) and shown from disk afterwards, including offline. An image that cannot be saved (not a picture, SVG, over 25 MB, offline the first time) is shown from the network as before.

## Resetting and deleting

- **Reset Progress**: Reset SRS progress for an entire lesson or an individual vocabulary item without changing card visibility. A word's *Reset SRS…* and *Delete…* are in its ⋮ menu in the lesson's vocabulary list, and in the ⋮ menu of the word editor wherever it opens, except in a study session.
- Delete a part-of-speech group and its vocabulary, or delete an individual vocabulary entry. Deleting an entry leaves the SRS progress of any other entry sharing its ID, in the same lesson or another, as it is.
- **Deleting a lesson, folder or section** asks first. The sentences only it used are deleted with
  it, and its AI chats are kept, unless you choose otherwise: when the deletion would leave some
  behind, the dialog lists *N sentences used only by this lesson* and *M AI chats on words in no
  other lesson*, with their size, each with a box to remove them too: ticked for the sentences,
  unticked for the chats.
  - Kept sentences stay in the Sentence Pool, in the deleted lesson's language, and re-importing the
    lesson finds them by their text instead of adding copies; kept chats come back with their words.
    Sentences added to the pool by hand are never offered.
  - Deleting a word (from a lesson, the word editor or the Vocab Pool) offers *N sentences used only
    by this word* the same way, ticked, whatever it was imported from, and *M AI chats about this
    word*, unticked, when no other lesson has the word.
  - **Cleaning up later.** **Settings → Storage → Clean up…** finds what deleted lessons left behind
    later: sentences of deleted lessons that no word uses, and chats about words or lessons that are
    gone, with counts and sizes, for you to remove (#353).
    - It also lists the other sentences no word uses, in two rows that start unticked: *unlinked
      sentences of current lessons* and *unlinked sentences added by hand* (#418). They are not left
      over, since a review of a word with no sentences of its own can show any pool sentence that
      contains the word, but they can be removed there too.
    - Clean up looks at every language, not only the one shown.
