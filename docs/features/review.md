# Reviewing

Which cards a review shows, what you can do in it, and how it ends. The keys are in
[Keyboard shortcuts](../hotkeys.md).

## New and due cards

A card is *new* until its first review. After that, it is *due* when it is time to review it again.
The lessons screen counts them apart, such as `12 due • 10 new`.

### Order of the cards

- **Due cards first:** a day starts with 10 reviews of due cards. Those already done that day, on
  any device, count.
- **New cards** are then spread through the rest of the review. They come sooner when you answer
  well, and later when you make mistakes.
- **Mixed up:** due cards of all lessons are shuffled together, with nouns, verbs and so on spread
  out. New cards keep the order of the lessons.

### Cards taken early

A review also takes the cards that are about to come due, so that they don't turn up one by one right
after you finish. *Study* counts them too. When no card is due and no new card can start, they wait,
and the count stays at 0.

| Scheduled wait | Taken early by up to |
| --- | --- |
| 1 hour, after *Again* | 10 minutes |
| 12 hours or more | 1 hour |

They come after the due cards, and count toward the [review limit](#review-limit) like them.

### Which new cards come first

New cards continue from the lesson you last learned new cards in, if you started that review from
the lesson itself. The lessons below it follow, and then the ones at the top.

Within a lesson, they come in this order:

1. Words in a sentence you have [already seen](#seen-sentences) in a review.
2. In Chinese, words whose characters you know: 安心 after 安静 and 小心. In Korean, the same goes for
   Hanja. You know a character once any word with it has been reviewed. Progress imported from Pleco
   counts too.
3. The rest, shuffled.

### Seen sentences

When a review shows a card's answer, the app remembers the sentence on it. New words found in such a
sentence come first, since you have met them in context. *Regroup words* also puts them in lessons
of their own (see [Regroup words](adding-lessons.md#regroup-words)).

How a word is found depends on the language. The app would rather miss a word than find one that
isn't there:

- **Chinese:** in its simplified or traditional form. Words of one character are not looked for: 人
  would be found in 人民.
- **Japanese:** in kanji or kana, and conjugated (食べる in 食べました). Words of one character are not
  looked for, and short words in kana must stand on their own: いす is found in いすに座る, but not in
  食べています.
- **Korean:** at the start of a spaced word, with its particles or endings: 학교 in 학교에서는, and 춥다
  in 추워요.
- **French:** as written or in [another form](languages.md#forms-of-french-words) (*manger* in *nous
  mangeons*). A form that is also another word counts only where the words before it fit: *livrer* is
  found in *il livre*, not in *le livre*.
- **Other languages:** the whole word as written, so *cat* is not found in *cats*. Languages without
  spaces, such as Thai, are not supported.

### Labels on a card

| Label | Meaning |
| --- | --- |
| *NEW* | The card's first review. It has only *Again* and *Good*. |
| *REPEAT* | Back after *Again* in this review. Your answer doesn't change when it is next due. |
| *PRACTICE* | Practice only. Your answer doesn't change when it is next due. |
| *PREVIEW* | A look at a new card, which stays new. |

### Previewing new cards

**Preview**, by the search box in a lesson's word list, goes through the new cards of the words
shown. They stay new, and don't count toward the limit on new cards.

- **To preview only some words**, search first, or tap a part of speech such as *nouns*. Long-press,
  or Ctrl-click, to pick several.
- **Again** brings the card back in the preview. It is also listed in Recent Mistakes for 48 hours.
- **Preview Again**, at the end, shuffles the cards and starts over.

## Mistakes and repeats

### When a card comes back

| Answer | When to use it | Due again |
| --- | --- | --- |
| *Again* | You didn't remember it | A few cards later in the same review, then in 1 hour |
| *Hard* | You remembered it with effort, or it is worth a repeat, but not right away | In 12 hours |
| *Good* | You remembered it | In 1 day at first, then longer each time |
| *Easy* | You knew it at once, and want to see it less often | Later than *Good*, and at least 2 days |

- **Again** starts a card you had learned over, and later waits grow more slowly than before.
  Failing it again before it is relearned doesn't slow it further.
- **Hard** doesn't start the card over. The *Good* after it usually gives a slightly shorter wait
  than *Good* alone, and later waits grow more slowly.
- **Easy** makes later waits grow faster.

If you forgot the word, answer *Again*, not *Hard*. A card you keep forgetting isn't listed as a
[leech](../leeches.md) without its *Again*s.

### Within a review

A card answered *Again* keeps coming back until you answer it right. Only your first answer decides
when it is next due, so it is still due in 1 hour, whatever you answer to these repeats.

- **When it is the only card left**, the review ends, so that you don't see the same card over and
  over. **Retry Remaining Card** shows it once more.
- **Wrap up** keeps the repeats. Leaving the review drops them.

### Recent Mistakes

**Recent Mistakes**, on the lessons screen, goes through cards you got wrong in the last 48 hours.
*Good* takes a card off the list. Your answers don't change when the cards are next due.

### Progress bar

The bar at the top turns green for right answers (*Good* and *Easy*) and red for wrong ones (*Again*
and *Hard*). *Hard* counts as wrong here because the card needs a repeat, even if you
remembered it.

- **In a review**, a card's first answer counts, so a card stays red even if you get it right later.
- **In Recent Mistakes**, the latest answer counts, so a red card turns green.
- **Cards you suspend, turn off or reset** are no longer counted, unless you undo it.

## Limits and cramming

Both limits are set in **Settings**, for each language, or turned off with *No limit*. Recent
Mistakes and cramming go on past them.

### Review limit

At most 100 due cards are reviewed in any 24 hours, unless you change it. These don't count, and
come up even when the limit is reached:

- a card's first review;
- the repeats of *Again* after 1 hour, and of *Hard* after 12 hours.

Reviews made within 2 hours of the first one free their places together, 24 hours after the first
one, not one by one. If you review at 8:00 and at 19:00, places come back at 8:00 and at 19:00 the
next day.

### New card limit

At most 10 new cards are started per day, unless you change it. At 0, no new cards start.

- **Refill:** a batch of new cards refills after 16 hours, not 24. If you study at 14:00, you can
  start a full batch from 6:00 the next morning.
- **All at once:** new cards started within 4 hours of the first one are one batch. They refill
  together, 16 hours after the first one, not one by one.
- **On average**, it is still the limit per day. Up to one day of unused limit is carried over, and
  studying early uses some of it.

### Cram everything

When a limit is reached, or a review of all lessons ends, you can go on with cards you have already
seen. New cards are never started.

- **Cram (Practice Only)** doesn't change when a card is next due, and doesn't count as a review.
  *Again* still puts the card in Recent Mistakes.
- **Cram and Update Schedules** counts like a normal review, for cards that aren't due too.

### Cram one lesson

At the end of a lesson's review, or from its **Study** button when nothing is left to review:

- **Cram (Practice Only)** goes through the lesson's cards, new ones first. New cards stay new.
- **Learn New Words** starts another batch of new cards, as many as the daily limit. Some cards you
  have seen are mixed in, for practice only.

*Learn New Words* can go past the daily limit, but its cards count toward it. Normal reviews then
bring no new cards for 16 hours, and fewer than usual for the next 8.

## During a review

These are in the ⋮ menu, except where another place is given:

- **Undo** takes back the last thing you did: an answer, or any of the actions below that skip a
  card.
- **Going back** with `←` shows earlier cards, and what you answered. You can change the answer
  there.
- **Change sentence** shows another example sentence of the word. The ⇄ button on the sentence does
  the same.
- **Send to back** moves the card to the end of the review, without answering it.
- **Suspend** sets the card aside until you bring it back.
- **Reset to New** makes the card new again, once the answer is shown. It comes back in a later
  review.
- **Edit card** opens the word's editor, once the answer is shown. If you turn the card off there,
  it leaves the review.

*Suspend* and *Reset to New* ask first. They change only the card you see, not the word's other
cards.

### Suspended cards

A suspended card is left out of reviews and counts, and keeps its progress. This suits a card you
keep getting wrong, for example. To bring it back:

- tap its *Suspended* label in the lesson's word list;
- use **Unsuspend** in the word's editor;
- or find it with the *Suspended* filter of the Vocab Pool, where the latest come first.

### Copying a word

**Copy as new word**, in the ⋮ menu of the word's editor, makes a new word filled in with everything
the word has except its progress. Use it for another meaning or reading of the same word. Change the
word or its meaning before you save, or the two would share their progress.

## Ending a review

### Wrapping up

**Wrap up session**, in the ⋮ menu, ends the review soon. It leaves out new cards and most due
cards, and keeps the mistakes you still have to get right and the next 5 due cards. **Cancel wrap
up** brings the others back.

### Leaving

Your answers are saved as you go, so you can leave at any time. If you have started and cards are
left, the app asks first: *Stay*, *Leave* or *Wrap up*.

### Going back to a review you left

*Undo: back to review*, in the ⋮ menu of the lessons screen (Ctrl+Z), opens the last review as you
left it. You can then undo its last answers.

It is there until the app closes, or until something changes the review's cards, such as a sync. If
you merged or regrouped words after the review, *Undo* takes that back first.

## Answer pad

**Your answer**, on each card, opens a box to write your answer in before you see the real one. You
can type, or draw with a finger or pen. It starts with drawing on a phone, and typing on a computer.
Nothing you write is saved or graded.

On a [reading card](../lesson-format/reading-cards.md), the box is open from the start, and the app
checks what you type:

- **Right or wrong:** the back says which, and marks the wrong parts. You still choose the rating.
- **Mandarin:** type pinyin with tone numbers. It is shown with tone marks.
- **Japanese:** type hiragana, katakana or romaji. Romaji turns into kana as you type, and the **あ**
  button turns that off.
