# AI chats

Asking DeepSeek about a word or a lesson, with your own API key. What is sent is in the
[privacy policy](../privacy-policy.md#deepseek-ai-features-optional).

To start, enter a DeepSeek API key in **Settings**. AI answers can be wrong, so check what you add
to your lessons.

## Asking about a word

Open a word's chat with *Ask AI* in one of two places:

- **In a review**, in the ⋮ menu, once the answer is shown. The chat then knows the sentence on the
  card.
- **In the word's editor**, in its ⋮ menu. This chat has no sentence.

`Enter` sends a message, and `Shift+Enter` or `Ctrl+Enter` starts a new line.

### Asking a question again

Each question in a chat has a ↻ button beside it.

- **If the question has no answer**, because the request failed or the app was closed, ↻ sends it
  again at once. It is not added to the chat a second time.
- **If it was answered**, ↻ puts it in the message box, to edit or send as it is. The new answer
  comes at the end of the chat, and the earlier one stays.

An answer that stops halfway, such as when the connection is lost, is not saved. One that is too
long for DeepSeek is saved as far as it came, and the chat says so.

### If the word needs a fix

When the AI sees that something in the word is wrong, or that a common field is empty, its answer
ends with *Update "…"*. This opens only the fields it suggests, filled in. Under each one it says
what was there: *Was: …* when the text was replaced, *Was empty*, or *Same as before*. Check and edit
them there. Nothing is changed until you save. The button stays, so you can update them again.

- **What it can change:** the meaning, the reading and the other forms, such as the Hanja of a Korean
  word, the kanji of a Japanese word in kana, the readings of a kanji, or the Traditional form of a
  Chinese word. The same word in your other lessons changes too, where it was the same.
- **What it leaves out:** rare forms, fields the word doesn't have, and a Simplified, Traditional or
  other written form that the word already has. It doesn't try to fill in everything.
- **It can be wrong or miss a mistake.** It may take a wrong reading that is saved as right, or give
  a native Korean word Hanja it doesn't have. Check with a dictionary when unsure.

### If the saved meaning is wrong

A saved meaning may not fit the word's sentences. An imported word, for example, can have the
meaning of another sense. The AI goes by the sense in the card's sentence, or in most of your saved
ones. If that isn't the saved meaning, it says so and suggests a correction, as above.

### Adding example sentences

When an answer has new sentences for the word, *Add examples to "…"* lists them for you to choose
from. The ones you tick become examples of the word.

- **New sentences** also go to the Sentence Pool, with a note that they were suggested by AI.
- **Sentences the word already has** are not offered again.
- **To change them later**, use the word's editor.

## Suggested questions

### In a new chat

<p>
  <img src="../images/phone-ai-chat.png" alt="A new AI chat about a Japanese word, with suggested questions" width="31%">
</p>

A new chat offers up to 4 questions:

- a mnemonic for the word;
- the grammar of the sentence, and its useful phrases, if the card has a sentence;
- words with a similar idea, and words that sound alike;
- other ways to use the word.

A kanji of a Japanese lesson's `character` section gets questions about the kanji instead: its components
and how to remember it, words that use its on'yomi and its kun'yomi, kanji that look like it, and a
quiz.

The ones you tapped most in the last 7 days come first, for each language.

### After an answer

Up to 4 questions are offered under *Suggested next questions*. Up to 2 of them are written by the
AI from its last answer. The others are the ones above that you haven't asked yet, and those of the
language:

- **Korean:** speech levels, Hanja or native Korean, irregular forms, politeness, pronunciation and
  a quiz.
- **Japanese:** what each kanji means and how it is read, other words with the same kanji, whether a
  word in hiragana has kanji, conjugation, politeness and a quiz.
- **Mandarin:** what each character means, pinyin and tone changes, measure words, 了 and 过,
  simplified and traditional forms, and a quiz.
- **French:** how to remember a noun's gender and which article it takes; *avoir* or *être*, tenses,
  prepositions and *se* for a verb; the place and feminine of an adjective; false friends, silent
  letters, how formal a sentence is, and a quiz.
- **Other languages** have none of their own yet.

### Your own questions

Questions you type are offered again in later chats of the same language, up to 2 at a time: the one
you ask most, and the latest. The word in them is replaced, so *How is 먹다 used in polite speech?*
is offered for every word.

- **Not offered again:** questions about one card only, such as one that quotes its sentence, and
  long ones.
- **To remove one**, tap its ×. It comes back if you type it again.

### All questions

*More…*, after the suggested questions, lists every question that fits the chat and hasn't been
asked in it. Tap one to put it in the message box.

## Splitting off another sense

When a word has a second meaning worth learning on its own, you can make it a separate word. The
saved word then keeps one meaning.

### Making the new word

- **From a chat:** if the AI finds such a sense, its answer ends with *Add "…" as a new word*.
- **Without a chat:** *Split off another sense…*, in the ⋮ menu of the word's editor, lists up to
  four senses to choose from.
- **By hand:** use [Copy as new word](review.md#copying-a-word).

The new word opens in an editor, filled in with its meaning, reading and examples. Nothing is added
until you save it. It starts as a new card, and has a note that it was suggested by AI.

### Updating the original word

After you save, *Update "…" too?* opens, so that the two words don't overlap. There you can narrow
the original's meaning, change its other fields, and add hints that tell the two apart.

- **Examples to remove** lists the examples both words have. The ticked ones are removed from the
  original.
- **Suggest changes** lets the AI fill this in. What you changed yourself is left alone, and nothing
  is saved until **Save**.
- **Skip** leaves the original as it is. *Update after split…*, in the ⋮ menu of its editor, opens
  this again later.

### Undoing a split

Tap **Undo** in the message after saving, or use *Undo split…* later, in the ⋮ menu of either word's
editor.

- **The new word** is removed from every lesson, with its progress. The app tells you what is lost
  before you confirm.
- **The original** gets back its examples, and the fields that you haven't changed since.

Words you split apart are not listed as duplicates in
[Find duplicates](merging.md#finding-duplicates).

## Asking about a lesson

*Ask AI about lesson*, in the lesson reader, starts a chat about the lesson's text and words.

### Adding words to a lesson

Ask *List more vocabulary for this lesson.*, or for words on a topic. **Edit and add to lesson**,
under the answer, opens the words in **Add Vocabulary**. Edit or remove them there, then add them.
The new words, and their new example sentences, get a note that they were suggested by AI.

The app compares the list with the words you have in that language:

- **Words you already have** are left out, and named under the button.
- **Possible duplicates** are written like a word you have, but have another meaning, such as 배
  *pear* and 배 *ship*. They are kept.
- **Consider editing out** names Korean words related to one you have, such as 공부하다 when you have
  공부. They are kept unless you remove them.

Words that differ in reading or in characters are different words, such as 行 *xíng* and 行 *háng*,
or 사기 (詐欺) *fraud* and 사기 (士氣) *morale*.

## Saved chats

Each word and each lesson has one chat, saved on the device. A word's chat is the same for all of
its sentences. If you [merge words](merging.md), their chats are joined.

A line in a chat names the day its messages were sent: *Today*, *Yesterday* or a date such as
*12 Oct 2026*. The lists of chats below show the day of each chat's last message.

### Recent Discussions

The **Recent Discussions** tab (*Discussions* on a phone) lists every chat, the latest first. Search
it by word, meaning, lesson, or anything said in a chat. Swipe a chat left to delete it.

To open the word or lesson that a chat is about, use *Edit vocab* or *Edit lesson* in the chat's ⋮
menu.

### Related chats

- **Earlier discussions:** a chat with no messages yet lists your chats about the same word and
  related words. Tap one to open it instead.
- **Related discussions**, at the top of a word's chat, lists them at any time. You can also search
  all your other chats there.

### Chats without a word or lesson

Deleting a word or lesson keeps its chats, unless you choose otherwise. They are then titled *Word
not found* or *Lesson not found*, and you can still read and search them. **Continue without the
word** lets you go on, but the AI then knows only what was said in the chat.

To delete a chat, use *Delete discussion* in its ⋮ menu. **Settings → Storage → Clean up…** finds
all those left behind.
