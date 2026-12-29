# Leeches

A leech is a card you keep getting wrong. It may need a new approach rather than more of the same reviews, such as a better hint, a note, another example sentence, or a break from it.

*Study activity* lists your leeches so you can find them. The list only points them out: being a leech doesn't change when a card comes back, and no card is suspended for you.

## The rule now

A card is a leech when both are true:

- at least **3 of its last 8 reviews** were *Again*;
- it hasn't been answered right **4 times** since the last *Again*.

*Right* means *Good* or *Easy*, as everywhere in [Study activity](features/study-activity.md).
*Hard* is a wrong answer there. Here it is one of the 8 reviews, but it neither makes a card a leech
nor adds to the 4 right answers, and it doesn't start them again.

Each direction of a word is its own card, and hidden or suspended cards are never listed. The rule
is the same for every language.

The numbers are `leechAgains`, `recentWindow` and `leechRecovery` in `lib/models/srs_card.dart`.
They may change: see [What could change it](#what-could-change-it).

**What counts:**

- Every review that changes the card's schedule, once the card has been learned: rated *Hard*,
  *Good* or *Easy* for the first time. This includes *Cram and Update Schedules*.
- *Again* in the 1-hour relearning step after another *Again*.

**What doesn't count:**

- A new card's first review, and any *Again* after it until the card is learned.
- *Hard*, *Good* or *Easy* in the 1-hour relearning step.
- *Cram (Practice Only)*, *Recent Mistakes* and previews, which don't change the schedule.
- A rating you undo or replace.

**How a card leaves the list:** by being answered right 4 times without an *Again*, or sooner if its
older *Again*s drop out of its last 8 reviews. It comes back if it starts failing again. *Reset*
clears the count.

**Cards studied before this rule** have no record of their recent reviews, so they start from their
total lapses:

- A card with 8 or more lapses starts with 8 *Again*s, and leaves the list after 4 right answers
  without an *Again*.
- Any other card starts with at most 2, so none is listed before it fails again.

## Why this rule

**Recent reviews, not a total.** The old rule was 8 lapses over the card's whole life. That total never goes down, so a card you had since learned stayed a leech until you suspended it or reset its progress. The list filled with cards that no longer needed help ([#565](https://github.com/patarapolw/lingua_srs/issues/565)).

**Every *Again*, not only lapses.** A lapse is counted once each time a learned card is forgotten, however many times it is then failed while relearning. Counting only recent lapses missed the cards that were failing over and over at the time, which need help most.

**Only *Again* while relearning.** Every *Again* is followed by a *Hard*, *Good* or *Easy* in the
1-hour step sooner or later, and that says little about whether the card will be remembered in a
week. When those counted, they pushed older *Again*s out of the last 8 reviews, and a card forgotten
every 6 days was never listed ([#651](https://github.com/patarapolw/lingua_srs/issues/651)).

**Off the list once it's right again.** A card with 3 *Again*s that has been right 4 times since is
probably learned. Without this, the list was longer, with cards that no longer needed help.

***Hard* is not a sign of recovery.** It brings a card back within a day, so a few of them could
take a card off the list without showing that it is remembered.

**Not while first learning.** Failing a new word a few times is normal. When those *Again*s counted, they put cards on the list that had never been forgotten ([#594](https://github.com/patarapolw/lingua_srs/pull/594)).

**The same meaning for every card.** An imported total can count something else: Pleco's counts every wrong answer, which made imported cards look worse than cards studied in the app. Recent reviews are counted the same way for all cards, once the imported total has worked its way out.

## What could change it

The rule isn't final, and your experience can change it. So far it rests on four weeks of one
person's Korean and Chinese reviews. It lists the cards that person found hard, but it isn't shown
to predict which cards will be failed next. Other languages, and other ways of studying, may need
different numbers or a different rule.

**If you study with the app,** these help most, after a couple of weeks of reviews:

- cards on the list that don't feel like leeches;
- cards you keep forgetting that aren't on it;
- a list that is too long to act on, or always empty.

Say which language you study, and what the list shows for the card, such as *Again 3 of last 8*. Use
the [feedback form](https://github.com/patarapolw/lingua_srs/issues/new?template=feedback.yml), or
comment on [#651](https://github.com/patarapolw/lingua_srs/issues/651).

**If you want to try another rule,** #651 says how rules are compared and chosen. It takes real
reviews, looked at separately for each language, and the person who made them agreeing with the
list. A debug build records your own in the [review log](features/backup.md#review-log). It is
personal data, so share counts and what you found, not the log.

When the rule changes, update this page. The README doesn't give the numbers, and
[Study activity](features/study-activity.md) has only an example of the count (*Again 5 of last 8*).
