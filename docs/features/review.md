# Reviewing

Which cards a review shows, what you can do in it, and how it ends. The keys are in [Keyboard shortcuts](../hotkeys.md).

## New and due cards

- **New Cards vs Due Cards**: A card that has never been reviewed is *new*, not *due*.
  - **When new cards come.** A review never starts with a new card while it has due cards (already
    seen and scheduled for now or earlier) to show. A day starts with 10 reviews of due cards before
    any new card; reviews already done that day, on any device, count toward the 10. After that, new
    cards are spread through the remaining reviews, in lesson order: the reviews left are shared
    evenly between the new cards left, and the session moves them as it goes by how you answer.
    - **By how you answer.** Once three cards are rated, a first-pass accuracy of 90% or better
      halves the gap, so new cards come sooner; at 80% it stays even; at 60% or worse it doubles, so
      they come later, at the end if need be (only a card's first answer in the session counts, as
      on the done screen). Again copies of missed cards keep their places.
  - **Which lesson they come from.** New cards come from the lesson whose new cards you last started
    in a review opened from that lesson (its own Study, cram or Learn New Words), then the lessons
    below it, then from the top; until you have, from the topmost lesson. Each language keeps its
    own, synced between devices, and new cards started in the review of every lesson or by an
    import's history don't move it (#225). The first start after updating from a version that didn't
    keep it guesses it once: of the lessons with new cards left, the one whose newest card was
    started last.
  - **Order within a lesson.** Within a lesson, words in a sentence you have already seen on a
    review card come first, in every language (#584, see *Seen sentences*), and the rest are
    shuffled.
    - Chinese also orders them by the characters you know (#531), and Korean by the Hanja (#604),
      and shuffles only among equals: after the words of seen sentences come those with the largest
      share of their characters in words already reviewed (安心 after 安静 and 小心); and of the same
      share, those with an example sentence whose other characters are all known.
    - A character is known once any word with it, in any lesson of the language, has a reviewed
      card, including progress imported from Pleco; a Hanja likewise, from the words' `hanja` field,
      and a Korean word without Hanja is shuffled with those whose Hanja are all new; this is worked
      out again each time new cards are picked, so a word learned today counts for the next ones.
    - *Learn New Words* picks its batch the same way.
  - Due cards are shuffled across lessons.
  - The dashboard banner lists the two counts separately (e.g. `12 due • 10 new`) and its button
    shows the total (`Study 22`); a lesson row shows its word count with an amber *Due* and a
    coloured *New* badge, and a lesson's Study button counts the cards the session will hold.
    - On a phone the banner stacks its buttons under the text and a lesson row swaps its Study
      button for an icon and moves *View Vocabulary* into its menu (tapping the row still opens the
      lesson reader).
- **Two Buttons for a First Review**: A new card's first review offers only *Again* (back in 1 hour) and *Good* (next day), since there is nothing yet to judge *Hard* or *Easy* against. The card carries a *NEW* chip, in the same colour as the *New* badge in the lesson list, so the shorter choice is explained. Later reviews of the card offer all four ratings.
- **Unscheduled Answers Are Labelled**: a card whose answer won't change its schedule shows no next-interval times on *Again* and *Good*, and carries a chip (its tooltip explains it): *REPEAT* for a card already rated in this session, back after *Again*; *PRACTICE* for practice-only cram, the seen cards in *Learn New Words* and Recent Mistakes.
- **POS-Category Shuffling**: Cards are shuffled and interleaved across parts of speech (nouns, verbs, adjectives, etc.) rather than displaying oldest-inserted cards first. Due reviews are mixed across all lessons; new cards, Cram Mode and Recent Mistakes keep lessons in order, shuffling within each lesson (new words of seen sentences first, then Chinese ones of known characters and Korean ones of known Hanja, see *New Cards vs Due Cards*).
- **Preview New Cards**: in a lesson's vocabulary list, the *Preview* button by the search box (it counts them; a badged icon on narrow screens) opens the review screen on the new cards of the words shown, so the part-of-speech chip and search narrow it down. Cards are shuffled and spread across parts of speech, as new cards are in study, and *Preview Again* reshuffles them; each carries a *PREVIEW* chip. Tapping a part-of-speech chip shows only that one (tap it again for all); long-press, or Ctrl/⌘/Shift-click, adds or removes one, to preview several together. Ratings offer only *Again* and *Good* and only decide whether a card comes back in the session: the cards stay new, are not added to reviews, and don't count toward the 24-hour new-card limit. As in *Cram (Practice Only)*, a card answered *Again* shows in Recent Mistakes for 48 hours, still new; undoing or re-rating the answer takes that back.
- **Seen sentences** (#584): each time a review card shows its answer, the app records which example sentence it showed: when it was last shown, and on how many cards. A sentence you change to with the answer shown is recorded too; one seen only on the front of a card, or in a preview, is not. New words found in these sentences come first in their lesson, as you have met them in context, and *Regroup words* gives them lessons of their own (*Seen*). Another new card of a word you already reviewed isn't put first this way. The record starts with the version that added it, is kept for each language, and is backed up and synced, so a sentence seen on one device counts on the others. How a word is found depends on the language; the rules would rather miss a word, which then only keeps its place among the others, than find one that isn't there:
  - **Chinese:** by its plain text, in its simplified or traditional form. A word of one character is not looked for, since most of the time it is part of another word (人 in 人民).
  - **Japanese:** by its plain text, in kanji or kana as the word's fields give them, or conjugated (食べる in 食べました). A word of one character is not looked for. A word of two or three kana has to look like a word of its own: いす is found in いすに座る, not in 食べています, and パン not in フライパン.
  - **Korean:** from the start of a spaced word, with the particles or endings the word can take, irregular forms included: 학교 in 학교에서는, 춥다 in 추워요, but 가다 not in 가방. A word of one syllable is found with fewer of them, since 수도 and 잘 are words of their own, not 수 and 자다.
  - **Other languages:** the whole word as it is written, ignoring case: *cat* in *The Cat's*, not in *cats* or *concatenate*. Inflected forms are not found, nor are words in a language written without spaces, such as Thai.

## Mistakes and repeats

- **Top-Level "Recent Mistakes" Review**: Directly review active mistakes across all lessons (or per lesson) from the Daily Review Queue card, which shows a **Recent Mistakes** button with a live count only while mistakes exist.
- **Interleaved Re-queuing**: Cards rated *Again* are automatically re-inserted a few cards ahead in the active session for delayed retrieval practice.
- **Intelligent Session Completion**: Looping continues as long as multiple unmastered cards remain, and concludes when at most 1 *Again*'d card is left to avoid immediate zero-delay 1-card echo loops.
- **Color-Coded Review Progress Bar**: Displays live Wrong (Red) and Right (Green) breakdown indicators directly on the top progress bar and AppBar during study sessions. In a study review a card counts by its first answer: *Good* and *Easy* are right, *Again* and *Hard* are wrong. In Recent Mistakes a card counts by its latest answer, so a mistake answered *Good* on a retry turns green. Both screens show progress as `n / total`. A card fills its part of the bar at its first answer: in a review an *Again* is red at once and its repeats change nothing; in Recent Mistakes a red card turns green once answered right. A card suspended, turned off in Edit card or reset to New during the session leaves the total and the bar until Undo; a suspended or turned-off card switched back on in Edit card comes back at the end of the session to be answered.
- **Sub-24h Repetition for Difficult Cards**: Cards marked *Again* are scheduled to repeat after a
  sensible 1-hour minimum delay (rather than waiting an entire day), while *Hard* always repeats in
  12 hours.
  - *Good* is never sub-24h: it is due after 1 day on a card's first repetition, 6 days on its
    second, and then grows by at least a day each time (*Again* starts the count over).
  - **Lapses.** *Again* on a learned card counts a lapse and lowers its ease; *Again* on a card
    still in its 1-hour relearning step only brings it back in another hour, without another lapse
    or more lost ease, and so does *Again* on a new card the first time it is seen: failing a word
    you have never learned is not forgetting it (#424).
    - Lapses counted that way before this change are kept; the review log's before and after states
      tell them apart.
  - **Hidden intervals.** Hard also keeps a hidden interval in days (shorter than *Good*'s, and 1
    day only when *Good* is 1 day) that the next review builds on, and *Easy* is always longer than
    *Good* and at least 2 days. In debug builds (and builds with `REVIEW_LOG`), the hidden intervals
    of *Again* and *Hard* are kept in the review log (see
    [Logs for developers](backup.md#logs-for-developers)).

## Limits and cramming

- **24-Hour Review Window Limit**: Caps daily review volume to a rolling 24-hour limit (default: 100 due cards), customizable or turned off (*No limit*) in **Settings** (gear icon). At 0, only the short repeats of *Again* and *Hard* cards come up. A card's first review does not use this limit, and neither do cards on a sub-24h interval (the 1-hour *Again* and 12-hour *Hard* repeats): they are always queued when due and do not use up the quota. The dashboard shows cards due today (or, when none are due, how many are due tomorrow), plus the number of reviews in the last 24 hours once it is above zero. Undoing a rating takes its review back off this count and off Study activity, so rating the card again counts it once.
- **Daily New Card Limit**: A separate limit on how many never-seen cards can be started per day
  (default: 10), also set in **Settings**, or turned off with *No limit*. At 0 no new cards start,
  and *Learn New Words* is not offered.
  - **No fixed new day.** There is no fixed "new day" rollover, and a batch does not wait a full 24
    hours either: a card started at 14:00 frees its slot at 6:00 the next morning, 16 hours later,
    so studying a little earlier than the day before still gets a full batch.
  - **Carry-over.** On average it is still at most the limit per day: unused limit carries over for
    up to one day, and each batch started less than 24 hours after the last uses some of it.
    Studying every 16 hours gets four full batches in a row, then only part of one, until the pace
    is back to the limit per day; a later or skipped session earns the carry-over back.
  - Cards started past the limit (*Learn New Words*, or two devices studying at once) hold back the
    next batch but are not paid back over the following days.
  - **Undo.** The limit is derived from each card's first-review time, so undoing or re-rating a
    card's first review gives the slot back.
  - **Other sessions.** Recent Mistakes and Cram Mode ignore both limits, but Cram Mode only starts
    new cards through a lesson's *Learn New Words*, and those still count toward this limit.
- **Cram Mode**: practise beyond the review limit. *Cram (Practice Only)* never changes a card's schedule: ratings offer only *Again* and *Good*, new cards stay new, and nothing counts as a review. A practised card answered *Again* (here, or among the seen cards of *Learn New Words*) still shows in Recent Mistakes for 48 hours, as after a review's *Again*; undoing or re-rating the answer takes that back.
  - **All lessons**: when a limit is reached, the lessons screen's limit dialog offers *Cram (Practice Only)* and *Cram and Update Schedules*, and so does the end of a review of all lessons. Only cards already seen are crammed; new cards never are. *Cram and Update Schedules* rates them as a review would, due or not.
  - **One lesson**: the end of a lesson's review offers two sessions (a lesson's *Study* button opens that screen straight away when nothing is left to review). *Cram (Practice Only)* goes through the lesson's new cards first, then its seen cards. *Learn New Words* starts a batch of the lesson's new cards, as many as the daily new-card limit (all of them while there is no limit; not offered at a limit of 0), spread among up to two of its seen cards each, a seen card first and moved sooner or later by how you answer, as in a review: rating a new card schedules it, while the seen cards are only practised and keep their schedules. This is how to learn more than the daily limit, one lesson at a time: it ignores what is left of the limit, but the cards it starts still count toward it, so normal study brings in no new cards for the next 16 hours, and fewer than the limit until 24 hours have passed. When a batch ends, the next one is offered while the lesson has new cards left.

## During a review

- **Reset Card During Review**: The overflow menu (⋮) of a study session has *Reset to New*, available once the answer is shown. It resets only the card on screen (one direction of the vocabulary item) back to New after a confirmation; the other direction keeps its progress. Like *Suspend*, it then leaves the card out of the rest of the session, unrated, and moves on to the next card; the card comes back as a new card in a later session. Like a rated card it keeps its place: going back (`←`) shows it, marked *Reset to New*, with no rating buttons, and *Undo* (also a button under the card while the reset is the last thing done) restores the card's progress and puts it back on screen, as undoing a rating does. It is unavailable for cards that are already New and for cards you have navigated back to.
- **Change Sentence During Review**: a card shows one of its word's example sentences, picked at random. When the word has more than one, a small swap button (⇄) on the top-left corner of the sentence, *Change sentence* in the ⋮ menu, or `N` shows the next one instead, on the front or the back, for a context that suits better; pressing it again steps through them all and wraps around. It changes only the card on screen and does not change the word's sentences. With autoplay on and the answer shown, the new sentence's audio plays.
- **Send to Back**: *Send to back* in the study session's ⋮ menu (`B`) moves the card on screen to the end of the session queue without rating it, for a card you are not ready to answer yet. Its schedule does not change and it does not count towards ✓ or ✗ until it is answered. *Undo* puts it back where it was.
- **Undo on a Card Gone Back To**: going back (`←`) to a card you rated, suspended, reset to New or turned off shows what was done to it (*Currently GOOD*, *Suspended*, *Turned off*, …) under the card. When that is the last thing done in the session, an *Undo* button sits next to it and takes it back, the same as the toolbar's *Undo* (`Z`).
- **Turning a Direction Off in Review**: a direction turned off in *Edit card* (`E`) during review leaves the rest of the session. When it is the card being answered, the session moves on to the next card, as after *Suspend*: going back (`←`) shows it marked *Turned off*, and *Undo* turns it back on and puts it back on screen. A direction turned back on is studied from the next session. To set aside the card being reviewed without turning its direction off, use *Suspend*.
- **Copy as New Word**: *Copy as new word* in the ⋮ menu (*More word actions*) in the header of the word editor (*Edit card* in review, or a word opened from its lesson or the Vocab Pool) opens a second editor over it, filled in with everything the word has as saved (its reading and other forms, meaning, examples, notes and hints), for another sense or reading of a dictionary entry, say. Save adds it to the lesson as a word of its own, new, with no progress, and goes back to the first editor. It needs a different word or meaning, since the same word and meaning would share the original's progress. Every field can be edited, the word itself included.
- **Suspend During Review**: *Suspend* in the ⋮ menu (`P`) suspends the card on screen after a confirmation: only that direction of the word, like *Reset to New*. The session moves on to the next card, and any re-queued *Again* copy of the card leaves it. Like a rated card, the suspended one keeps its place: going back (`←`) shows it, marked *Suspended*, with no rating buttons, and *Undo* (also a button under the card while the suspend is the last thing done) unsuspends it and puts it back on screen, as undoing a rating does. Send to back and suspend are unavailable for cards you have navigated back to.
- **Suspended Cards**: a suspended card is left out of reviews, counts and Study activity's charts, and keeps its progress. It is one card, one direction of a word, set aside (for example a leech), unlike a hidden direction, which is not studied at all. In the lesson's vocabulary list its chip reads *Suspended*, and tapping the chip unsuspends it. The word editor's *Cards* section says the same under each card's switch (*Suspended*, *New*, *Due* or its interval, with its recent *Again*s, such as *Again 2 of last 8*), with an *Unsuspend* button that applies at once. A card can also be suspended during review, from the study session's ⋮ menu (`P`). The Vocab Pool's *Suspended* filter lists the words with a suspended card, the one suspended most recently first, each with its direction chips to unsuspend it.

## Ending a review

- **Wrap Up Session**: *Wrap up session* in the ⋮ menu (`W`) stops bringing in new cards and most unseen due cards, but lets you clear your mistakes first: every card rated *Again* this session and not yet answered right stays (its re-queued copy, still interleaved; one whose copy was not re-queued is added back at the end), together with the next 5 unseen due reviews. With one *Again* card left the session ends under the rule above; with no *Again* card pending and no reviews left it ends at once. The `n / total` progress shrinks to what is left. Wrap up is a toggle, separate from *Undo*: while it is on, its menu item reads *Cancel wrap up*. Turn it off from the menu (`W` again, or *Cancel Wrap Up* on the finish screen) to bring the dropped cards back after the cards answered so far. *Undo* only takes back ratings, send to back, suspend, reset to New and turning the card off; it leaves wrap up on.
- **Leaving a Started Session**: Back (the app bar arrow, or the system back button) once an answer has been shown, or a card answered, and cards are still left asks first: *Stay*, *Leave* (answers so far are already saved), or *Wrap up* instead, which says how many mistakes are still to clear. Leaving before any answer is shown, or from the finish screen, does not ask.
- **Back to a Left Review**: after leaving a review in which something was rated, sent to back,
  suspended or reset to New (midway, or from the finish screen), *Undo: back to review* in the
  lessons screen's ⋮ menu (`Ctrl+Z` / `⌘Z`; it reads *back to Recent Mistakes*, *back to cram*,
  *back to Learn New Words* or *back to preview* for those sessions) reopens it exactly as it was
  left, with its own undo history, so *Undo* there can then take back its last card.
  - **Which review.** Only the review left last is kept for each language, in memory, and *Undo*
    offers only that of the language shown: a restart drops it, as does a change that replaces its
    cards (a sync, a reload, or merging one of its words). Leaving a review with nothing done keeps
    the earlier one.
  - **Merges.** When a merge is newer than the left review, *Undo* takes back the merge first. When
    it is not, the merge is not offered even after the review can no longer be reopened (after a
    restart, or once its cards changed): *Undo* is then unavailable, since leaving the review was
    the last action. Undoing everything in a reopened review and leaving it makes the merge the last
    action again.
  - Each language keeps its own last action: what was done in another language is not offered.

## Answer pad

- Each card in a review, front and back, has a collapsed *Your answer* button that opens a pad for writing the answer before you reveal it.
- Choose between typing and drawing. Typing is the default on Windows, macOS and Linux, drawing on Android and iOS. Drawing opens a scratchpad with pen colours, an eraser and a clear button.
- A reading card's front opens it to type in, on one line, where Enter shows the answer. The back checks what was typed: the answer box says *Right* or *Wrong* and marks the wrong parts, and after a wrong answer Enter presses Again. Mandarin pinyin is typed with tone numbers and shows with tone marks as it is typed; Japanese takes hiragana and katakana alike, and turns romaji into kana as it is typed (`taberu` is `たべる`; katakana on an on'yomi card), with an **あ** button in the answer box (**ア** on an on'yomi card) to turn that off on the device. See [Reading cards](../lesson-format/reading-cards.md).
- `Ctrl+Enter` in the typed answer reveals the card, or submits **Good** once the answer is shown (**Again** after a reading checked wrong), like the hotkey in [hotkeys.md](../hotkeys.md).
- The pad is a scratch area: nothing is saved or graded, and it starts empty on every card.
