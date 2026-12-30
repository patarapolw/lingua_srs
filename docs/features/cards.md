# Cards

What a card shows, which directions of a word are studied, and its hints and notes.

## Directions

Every word has two cards, named after the lesson's languages. In a Korean lesson with English
meanings:

| Card | Front | On by default for |
| --- | --- | --- |
| KO ➔ EN | The word | Nouns and everything else |
| EN ➔ KO | The meaning, and a sentence with the word blanked out | Verbs and adjectives |

<p>
  <img src="../images/phone-word-editor.png" alt="The word editor on a phone, with a switch for each card of a Japanese verb" width="31%">
</p>

- **Turning cards on or off:** use the switches under *Cards* in the word's editor. Each word has
  its own.
- **Names:** if a lesson doesn't state the language of its meanings, its cards are named *KO* and
  *Meaning*.
- **Reading cards** ask how a word is read. They are off until you turn them on (see
  [Reading cards](../lesson-format/reading-cards.md)).

### Imported words

A new word is imported with its EN ➔ KO card off when it has no meaning, or when no sentence has the
word in it. The front would show the meaning alone, or nothing. If that leaves the word with no
card, KO ➔ EN is turned on.

- **Before you import**, the word list in Add Lessons shows which cards each word gets.
- **Later**, when the word has a meaning and a sentence, turn the card on in the word's editor.
- **Words already in the app** keep their cards. [Pleco flashcards](../lesson-format/pleco.md) can
  be an exception.

## The front of a card

<p>
  <img src="../images/phone-review-front.png" alt="Card front on a phone: an English meaning, and a Japanese sentence with the word blanked out" width="31%">
  <img src="../images/phone-review-back.png" alt="Card back on a phone: the Japanese word, its meaning and sentence, and Again and Good buttons" width="31%">
</p>

- **Sentence:** each time, a random one of the word's example sentences is shown.
- **KO ➔ EN** shows the word and the sentence.
- **EN ➔ KO** shows the meaning, and the sentence with the word blanked out: `저는 (___)를 위해 문을
  열었어요`.
- **Conjugated words** are blanked out too: Korean verbs and adjectives (`도착하다` in `도착했어요`),
  Japanese verbs and い-adjectives (`食べる` in `食べました`), and French verbs in the present
  (`manger` in `nous mangeons`), with plurals and feminines (`beau` in `une belle maison`). If the
  app misses a form, such as [another French tense](languages.md#forms-of-french-words), mark it with
  `**` in the sentence.

Tap the front or **Show Answer** to see the back. On a keyboard, `Space` flips the card both ways,
and `Enter` shows the answer (see [Keyboard shortcuts](../hotkeys.md)). While *Your answer* is open,
tapping the card does nothing, so missing the box doesn't give the answer away.

## Hints, notes and images

### Hints

Two words can have cards with the same front, such as two Korean words that both mean *car*. The
word's editor warns about this, and a **front hint** tells them apart. It is shown on the front of
the card.

- **One hint for both cards**, or one for each. A card's own hint is used first.
- **Find similar English meanings**, for EN ➔ KO, searches your words for ones with a similar
  meaning, to help you write a hint.
- **Suggest hint with AI** needs a DeepSeek API key. It sends DeepSeek your words of the same type
  for EN ➔ KO, or the words with the same spelling for KO ➔ EN.

### Notes

Each card has its own review notes, shown on its back. They are written in Markdown, and **Preview**
shows how they will look. Words and sentences can have notes too.

### Images

Images from the web are downloaded once, and then shown offline too. SVG images and images over
25 MB are not kept, so they need a connection each time.

They are always fetched over HTTPS, also when the link says `http://`. An image on a server without
HTTPS shows as a broken image.

## Resetting and deleting

### Resetting progress

You can reset the progress of a word or a whole lesson. Its cards become new again, and those turned
off stay off. For a word, use *Reset SRS…* in the ⋮ menu of its editor, or *Reset SRS* in the word
list. The editor doesn't offer it during a review.

### Deleting a word

Delete a word from the ⋮ menu in the word list or the editor. If other lessons have the same word,
it stays there with its progress. Deleting it in the Vocab Pool removes it from every lesson.

### Deleting a lesson, folder or section

The app asks first. If sentences or AI chats would be left without a word, it lists how many there
are and their size, and you choose what happens to them. Deleting a word asks the same.

- **Sentences** only used there are deleted, unless you untick them. Kept ones stay in the Sentence
  Pool, and importing the lesson again uses them instead of adding copies. Sentences you added to
  the pool by hand are never listed.
- **AI chats** are kept, unless you tick them. They come back if you import the words again.

### Cleaning up later

**Settings → Storage → Clean up…** finds what is left over, in every language:

- sentences of deleted lessons that no word uses;
- AI chats about words or lessons that are gone;
- other sentences no word uses, from your lessons or added by hand. These start unticked, since a
  review can still show one for a word that has no sentences of its own.
