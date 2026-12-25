# Leeches

A leech is a card you keep getting wrong. It may need a new approach rather than more of the same reviews, such as a better hint, a note, another example sentence, or a break from it.

*Study activity* lists your leeches so you can find them. The list only points them out: being a leech doesn't change when a card comes back, and no card is suspended for you.

## The rule now

A card is a leech when at least **4 of its last 8 reviews** were *Again*. Each direction of a word is its own card, and hidden or suspended cards are never listed.

The numbers are `leechAgains` and `recentWindow` in `lib/models/srs_card.dart`. They may change: see [What could change it](#what-could-change-it).

**What counts:**

- Every review that changes the card's schedule, once the card has been answered right for the first time. This includes the 1-hour relearning step after *Again*, and *Cram and Update Schedules*.

**What doesn't count:**

- A new card's first review, and any *Again* after it until the card is first answered right.
- *Cram (Practice Only)*, *Recent Mistakes* and previews, which don't change the schedule.
- A rating you undo or replace.

**How a card leaves the list:** by being answered right, as older *Again*s drop out of its last 8 reviews. It comes back if it starts failing again. *Reset* clears the count.

**Cards studied before this rule** have no record of their recent reviews, so they start from their total lapses:

- A leech under the old rule (8 or more lapses) starts with 8 *Again*s, and leaves the list after 5 right answers in a row.
- Any other card starts with at most 3, so none becomes a leech it wasn't.

## Why this rule

**Recent reviews, not a total.** The old rule was 8 lapses over the card's whole life. That total never goes down, so a card you had since learned stayed a leech until you suspended it or reset its progress. The list filled with cards that no longer needed help ([#565](https://github.com/patarapolw/lingua_srs/issues/565)).

**Every *Again*, not only lapses.** A lapse is counted once each time a learned card is forgotten, however many times it is then failed while relearning. Counting only recent lapses missed the cards that were failing over and over at the time, which need help most.

**Not while first learning.** Failing a new word a few times is normal. When those *Again*s counted, they put cards on the list that had never been forgotten ([#594](https://github.com/patarapolw/lingua_srs/pull/594)).

**The same meaning for every card.** An imported total can count something else: Pleco's counts every wrong answer, which made imported cards look worse than cards studied in the app. Recent reviews are counted the same way for all cards, once the imported total has worked its way out.

**Why 4 of 8.** Half of a short window is a judgement, not a measured optimum. A short window lets a card leave the list soon after it is learned. The cost is that a few *Again*s close together, even within a day, can be enough to put a card on it.

## What could change it

The rule was checked against a small amount of real review data. [#339](https://github.com/patarapolw/lingua_srs/issues/339) is collecting more, to decide between tuning the current scheduler (a modified SM-2) and switching to FSRS. The findings so far are in its comments.

- **More data** could show that another window or threshold finds struggling cards better.
- **A switch to FSRS** wouldn't change the rule by itself: FSRS learns from ratings and the time between reviews, not from a count of lapses. It does estimate how difficult each card is, which could be another way to find leeches.

When the rule changes, update this page. The README doesn't give the numbers, and [Features](features.md) has only an example of the count (*Again 5 of last 8*).
